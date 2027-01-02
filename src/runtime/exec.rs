use super::env_audit::LiveEnvSnapshot;
use crate::frontend::{Program, native::Invocation, policy::Policy, sh_parse::Sh};
use anyhow::{Context, Result, bail, ensure};
use rustix::fs::{Mode, OFlags, ResolveFlags, openat2};
use std::{
    fs::File,
    os::unix::{fs::MetadataExt, process::CommandExt},
    path::Path,
    process::{Child, Command, ExitStatus, Stdio},
};

fn open_file(root: &File, path: &Path, write: bool, append: bool) -> Result<File> {
    let resolve = ResolveFlags::BENEATH
        | ResolveFlags::NO_MAGICLINKS
        | ResolveFlags::NO_SYMLINKS
        | ResolveFlags::NO_XDEV;
    let (access, mode) = if write {
        let flags = if append {
            OFlags::APPEND
        } else {
            OFlags::empty()
        };
        (
            OFlags::WRONLY | OFlags::CREATE | flags,
            Mode::RUSR | Mode::WUSR,
        )
    } else {
        (OFlags::RDONLY, Mode::empty())
    };
    let flags = access | OFlags::CLOEXEC | OFlags::NONBLOCK | OFlags::NOCTTY;
    let file = File::from(openat2(root, path, flags, mode, resolve).context("openat2")?);
    let meta = file.metadata()?;
    ensure!(
        meta.is_file() && meta.nlink() == 1,
        "expected a regular file with one link"
    );
    if write && !append {
        file.set_len(0)?;
    }
    Ok(file)
}

#[derive(Default)]
pub struct Pipeline<'a> {
    commands: Vec<Invocation<'a>>,
    input: Option<&'a str>,
    output: Option<(&'a str, bool)>,
}

impl<'a> Pipeline<'a> {
    pub fn build(program: &'a Program) -> Result<Self> {
        let mut plan = Self::default();
        match program {
            Program::Sh(sh) => plan.shell(sh)?,
            Program::Py(py) => plan.commands.push(Invocation::python(py)?),
        }
        Ok(plan)
    }

    pub fn snapshot(&self, cwd: &Path, policy: &Policy) -> Result<LiveEnvSnapshot> {
        LiveEnvSnapshot::collect(
            cwd,
            policy,
            self.commands.iter().map(|stage| stage.name),
            self.input
                .into_iter()
                .chain(self.output.map(|(path, _)| path))
                .chain(
                    self.commands
                        .iter()
                        .filter_map(|stage| stage.stderr_file.map(|(path, _)| path)),
                ),
        )
    }

    fn input(&mut self, name: &'a str) -> Result<()> {
        ensure!(
            self.commands.is_empty() && self.input.is_none(),
            "ambiguous input"
        );
        self.input = Some(name);
        Ok(())
    }

    fn shell(&mut self, sh: &'a Sh) -> Result<()> {
        if let Sh::Pipe { left, right } = sh {
            self.shell(left)?;
            return self.shell(right);
        }
        let Sh::Simple {
            cmd,
            args,
            redirects,
            env_assigns,
            embedded_py,
        } = sh
        else {
            bail!("unsupported native control flow")
        };
        ensure!(
            env_assigns.is_empty() && self.output.is_none(),
            "assignment or non-final output"
        );
        // Stderr files are a property of the stage itself. `2>&1` stays
        // checker-only: joining a pipe into the stage's stdout would
        // change what the next stage reads.
        let mut stderr_file: Option<(&str, bool)> = None;
        for redir in redirects {
            let path = redir.target.literal()?;
            match redir.kind {
                "in" => self.input(path)?,
                "out" | "append" if self.output.is_none() => {
                    self.output = Some((path, redir.kind == "append"))
                }
                "err_out" | "err_append" if stderr_file.is_none() => {
                    stderr_file = Some((path, redir.kind == "err_append"));
                }
                _ => bail!("unsupported redirection"),
            }
        }
        let command = match embedded_py {
            Some(py) => Invocation::python(py)?,
            None => Invocation::shell(cmd.literal()?, args)?,
        };
        if let Some(path) = command.input {
            self.input(path)?;
        }
        self.commands.push(command.with_stderr(stderr_file));
        Ok(())
    }

    fn spawn(
        commands: &mut [Command],
        mut stderr_files: Vec<Option<Stdio>>,
        children: &mut Vec<Child>,
        mut input: Stdio,
        output: Stdio,
    ) -> Result<()> {
        let (last, rest) = commands.split_last_mut().context("empty pipeline")?;
        let (last_err, rest_err) = stderr_files.split_last_mut().context("empty pipeline")?;
        for (cmd, err) in rest.iter_mut().zip(rest_err.iter_mut()) {
            let mut child = cmd
                .stdin(input)
                .stdout(Stdio::piped())
                .stderr(err.take().unwrap_or_else(Stdio::inherit))
                .spawn()?;
            input = Stdio::from(child.stdout.take().context("missing pipe")?);
            children.push(child);
        }
        children.push(
            last.stdin(input)
                .stdout(output)
                .stderr(last_err.take().unwrap_or_else(Stdio::inherit))
                .spawn()?,
        );
        Ok(())
    }

    /// Check again before opening output, then use only the approved tool table.
    pub fn run(self, policy: &Policy, cwd: &Path, env: &LiveEnvSnapshot) -> Result<ExitStatus> {
        ensure!(
            &self.snapshot(cwd, policy)? == env,
            "environment changed after approval"
        );
        // An `&>`/`&>>` stage binds stdout and stderr to the same
        // file. Open it once, before any command starts, and clone
        // the descriptor for the two streams, so both share one
        // description and one truncation instead of racing on two
        // opens. Only the final stage can carry `self.output`, and
        // a non-final `&>` stage keeps its own separate stderr open
        // below (its stdout goes to the pipe).
        let shared: Option<File> = match self.output {
            Some((path, append))
                if self
                    .commands
                    .last()
                    .is_some_and(|stage| stage.stderr_file == Some((path, append))) =>
            {
                let path = policy.authorize(cwd, path, true)?;
                let root = File::open(cwd)?;
                env.check_output(&cwd.join(&path))?;
                Some(open_file(&root, &path, true, append)?)
            }
            _ => None,
        };
        let mut commands = Vec::new();
        let mut stderr_files: Vec<Option<Stdio>> = Vec::new();
        for stage in &self.commands {
            let mut command = Command::new(env.launch_path(cwd, stage.name)?);
            // Scripts see the launch path, while binaries receive the original argv[0].
            command
                .arg0(stage.name)
                .current_dir(cwd)
                .args(stage.args.clone());
            commands.push(command);
            if shared.is_some()
                && self
                    .commands
                    .last()
                    .is_some_and(|last| std::ptr::eq(last, stage))
            {
                stderr_files.push(None);
            } else if let Some((path, append)) = stage.stderr_file {
                let path = policy.authorize(cwd, path, true)?;
                let root = File::open(cwd)?;
                stderr_files.push(Some(Stdio::from(open_file(&root, &path, true, append)?)));
            } else {
                stderr_files.push(None);
            }
        }
        let root = File::open(cwd)?;
        let input = if let Some(path) = self.input {
            let path = policy.authorize(cwd, path, false)?;
            Stdio::from(open_file(&root, &path, false, false)?)
        } else {
            Stdio::null()
        };
        let output = if let Some((path, append)) = self.output {
            ensure!(
                self.input
                    .is_none_or(|input| cwd.join(input) != cwd.join(path)),
                "shared input and output"
            );
            if let Some(file) = shared {
                // Hand the stderr clone to the last stage through
                // `stderr_files`; `spawn` sets it as the stage's
                // stderr, while this one becomes its stdout.
                let err = file.try_clone()?;
                *stderr_files.last_mut().context("missing stage")? = Some(Stdio::from(err));
                Stdio::from(file)
            } else {
                let path = policy.authorize(cwd, path, true)?;
                env.check_output(&cwd.join(&path))?;
                Stdio::from(open_file(&root, &path, true, append)?)
            }
        } else {
            Stdio::inherit()
        };

        let mut children = Vec::new();
        let started = Pipeline::spawn(&mut commands, stderr_files, &mut children, input, output);
        drop(commands);
        if started.is_err() {
            for child in &mut children {
                let _ = child.kill();
            }
        }
        let mut status = None;
        for mut child in children {
            status = Some(child.wait());
        }
        started?;
        Ok(status.context("missing command")??)
    }
}
