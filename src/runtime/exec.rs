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
    /// Inline stdin bytes for the first stage, from a quoted
    /// heredoc. Unquoted heredocs are checker-only: their bodies
    /// may expand, so native execution never feeds them.
    stdin_data: Option<&'a str>,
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
            if redir.kind == "heredoc" {
                // A heredoc is the pipeline's first-stage stdin, like
                // `<FILE`. Only a quoted delimiter gives literal
                // bytes; an unquoted body may expand, so it stays
                // checker-only.
                ensure!(
                    self.commands.is_empty()
                        && self.input.is_none()
                        && self.stdin_data.is_none()
                        && redir.data.as_ref().is_some_and(|d| d.quoted),
                    "unsupported heredoc",
                );
                let Some(data) = redir.data.as_ref() else {
                    bail!("unsupported heredoc");
                };
                self.stdin_data = Some(data.body.as_str());
                continue;
            }
            let path = redir.target.literal()?;
            match redir.kind {
                "in" => {
                    ensure!(self.stdin_data.is_none(), "ambiguous input");
                    self.input(path)?
                }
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
        input: Stdio,
        output: Stdio,
        stdin_data: Option<&str>,
    ) -> Result<()> {
        // A heredoc feeds the first stage's stdin as bytes through a
        // pipe, written after spawn so a large body cannot deadlock
        // against a full pipe buffer.
        let stdin_pipe = stdin_data
            .map(|data| {
                let (r, mut w) = std::io::pipe()?;
                let data = data.to_owned();
                std::thread::spawn(move || {
                    use std::io::Write as _;
                    let _ = w.write_all(data.as_bytes());
                });
                Ok::<_, anyhow::Error>(Stdio::from(r))
            })
            .transpose()?;
        let mut input = stdin_pipe.unwrap_or(input);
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
            if let Some((path, append)) = stage.stderr_file {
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
            let path = policy.authorize(cwd, path, true)?;
            ensure!(
                self.input
                    .is_none_or(|input| cwd.join(input) != cwd.join(&path)),
                "shared input and output"
            );
            env.check_output(&cwd.join(&path))?;
            Stdio::from(open_file(&root, &path, true, append)?)
        } else {
            Stdio::inherit()
        };

        let mut children = Vec::new();
        let started = Pipeline::spawn(
            &mut commands,
            stderr_files,
            &mut children,
            input,
            output,
            self.stdin_data,
        );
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
