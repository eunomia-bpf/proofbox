use crate::frontend::{
    Program,
    policy::Policy,
    py_parse::{Python, Statement, Value},
    sh_parse::{Sh, Word},
};
use anyhow::{Context, Result, bail, ensure};
use rustix::fs::{Mode, OFlags, ResolveFlags, openat2};
use std::{
    fs::File,
    os::unix::fs::MetadataExt,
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
struct Pipeline<'a> {
    commands: Vec<Command>,
    input: Option<&'a str>,
    output: Option<(&'a str, bool)>,
}

impl<'a> Pipeline<'a> {
    fn input(&mut self, name: &'a str) -> Result<()> {
        ensure!(
            self.commands.is_empty() && self.input.is_none(),
            "ambiguous input"
        );
        self.input = Some(name);
        Ok(())
    }

    fn python(&mut self, py: &Python) -> Result<()> {
        // Reconstruct only the checked operation. User strings are data in argv.
        let [
            Statement::Expr {
                expr: Value::Stdout { val },
            },
        ] = py.stmts.as_slice()
        else {
            bail!("unsupported native Python statement")
        };
        let Value::LitStr { v } = val.as_ref() else {
            bail!("expected a literal print argument")
        };
        ensure!(!v.contains('\0'), "NUL argument");
        let mut cmd = Command::new("/usr/bin/python3");
        cmd.args(["-I", "-S", "-c", "import sys; print(sys.argv[1])", v]);
        self.commands.push(cmd);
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
        for redir in redirects {
            let path = redir.target.literal()?;
            match redir.kind {
                "in" => self.input(path)?,
                "out" | "append" if self.output.is_none() => {
                    self.output = Some((path, redir.kind == "append"))
                }
                _ => bail!("unsupported redirection"),
            }
        }
        if let Some(py) = embedded_py {
            return self.python(py);
        }
        let argv = args.iter().map(Word::literal).collect::<Result<Vec<_>>>()?;
        let command = match (cmd.literal()?, argv.as_slice()) {
            ("true", []) => Command::new("/usr/bin/true"),
            ("false", []) => Command::new("/usr/bin/false"),
            ("echo", args) if !args.first().is_some_and(|s| s.starts_with('-')) => {
                let mut command = Command::new("/usr/bin/echo");
                command.args(args);
                command
            }
            ("cat", []) => Command::new("/usr/bin/cat"),
            ("cat", [file]) if !file.starts_with('-') => {
                self.input(file)?;
                Command::new("/usr/bin/cat")
            }
            ("grep", [pattern] | [pattern, _]) if !pattern.starts_with('-') => {
                if let [_, file] = argv.as_slice() {
                    ensure!(!file.starts_with('-'), "unsupported grep option");
                    self.input(file)?;
                }
                let mut command = Command::new("/usr/bin/grep");
                command.args(["-e", pattern]);
                command
            }
            ("wc", [] | ["-l" | "-c" | "-w"]) => {
                let mut command = Command::new("/usr/bin/wc");
                command.args(argv);
                command
            }
            _ => bail!("unsupported native invocation"),
        };
        self.commands.push(command);
        Ok(())
    }

    fn spawn(&mut self, children: &mut Vec<Child>, mut input: Stdio, output: Stdio) -> Result<()> {
        let (last, rest) = self.commands.split_last_mut().context("empty pipeline")?;
        for cmd in rest {
            let mut child = cmd
                .env_clear()
                .stdin(input)
                .stdout(Stdio::piped())
                .spawn()?;
            input = Stdio::from(child.stdout.take().context("missing pipe")?);
            children.push(child);
        }
        children.push(last.env_clear().stdin(input).stdout(output).spawn()?);
        Ok(())
    }
}

pub fn run(program: &Program, policy: &Policy, cwd: &Path) -> Result<ExitStatus> {
    // Validate the entire pipeline before opening any output or starting a process.
    let mut plan = Pipeline::default();
    match program {
        Program::Sh(sh) => plan.shell(sh)?,
        Program::Py(py) => plan.python(py)?,
    }
    let root = File::open(".")?;
    let input = if let Some(path) = plan.input {
        let path = policy.authorize(cwd, path, false)?;
        Stdio::from(open_file(&root, &path, false, false)?)
    } else {
        Stdio::null()
    };
    let output = if let Some((path, append)) = plan.output {
        let path = policy.authorize(cwd, path, true)?;
        ensure!(
            plan.input
                .is_none_or(|input| cwd.join(input) != cwd.join(&path)),
            "shared input and output"
        );
        Stdio::from(open_file(&root, &path, true, append)?)
    } else {
        Stdio::inherit()
    };

    let mut children = Vec::new();
    let started = plan.spawn(&mut children, input, output);
    drop(plan);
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
