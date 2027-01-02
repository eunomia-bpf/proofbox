mod awk;
mod find;
mod git;
mod lines;
mod test;

use super::{
    py_parse::{self, Python},
    sh_parse::Word,
};
use anyhow::{Result, bail, ensure};

/// Inspect a simple command. `heredoc` is the constant stdin body of
/// a `<<`/`<<-` redirection, when present. `python3`/`python` with a
/// heredoc read their program from stdin, so the body is parsed as
/// embedded Python exactly as a `-c` argument is. Every other
/// command keeps the body as opaque stdin data: it names no file,
/// so the checker needs no effect for it.
pub fn inspect(cmd: &str, args: &[Word], heredoc: Option<&str>) -> Result<Option<Python>> {
    if (cmd == "python3" || cmd == "python")
        && let Some(body) = heredoc
    {
        let lits = args.iter().map(Word::literal).collect::<Result<Vec<_>>>()?;
        ensure!(
            lits.iter().all(|a| *a == "-"),
            "unsupported python heredoc arguments"
        );
        let py = py_parse::parse(body);
        if let Some(reason) = py.rejection() {
            bail!("embedded Python: {reason}")
        }
        return Ok(Some(py));
    }
    if heredoc.is_some() {
        // A heredoc on `cd` would be discarded by the checker, which
        // drops `cd`'s redirections; refuse it like a file redirect.
        ensure!(cmd != "cd", "unsupported heredoc");
    }
    match cmd {
        name if super::native::supports(name) => return Ok(None),
        "printf" | "head" | "tail" | "cut" | "tr" | "pwd" | "ls" | "sort" | "uniq" => {
            return Ok(None);
        }
        // The checker threads the directory into later commands
        // (evalShCwd), so one nonempty literal argument is all it needs.
        // `cd` has no native lowering, so `run` still refuses it.
        "cd" => {
            ensure!(
                matches!(args, [dir] if !dir.literal()?.is_empty()),
                "unsupported cd arguments"
            );
            return Ok(None);
        }
        // The checker gates these tools' options and operand counts
        // (`toolOptionsOk`), so the frontend only requires literal
        // arguments. None has a native lowering, so `run` still refuses.
        "cp" | "mv" | "rm" | "mkdir" => {
            for a in args {
                a.literal()?;
            }
            return Ok(None);
        }
        // The checker gates these tools' options (`toolOptionsOk`), so
        // the frontend only requires literal arguments. None has a
        // native lowering, so `run` still refuses.
        "du" | "diff" | "cmp" | "comm" | "sha256sum" | "md5sum" | "sha1sum" | "rg" | "tee"
        | "touch" | "base64" | "od" | "xxd" | "nl"
        // Path/name inspection: `basename`/`dirname` are pure string
        // operations, the rest read their operands. The checker gates
        // their options (`toolOptionsOk`). None has a native lowering,
        // so `run` still refuses.
        | "basename" | "dirname" | "realpath" | "readlink" | "stat" | "file" => {
            for a in args {
                a.literal()?;
            }
            return Ok(None);
        }
        "python3" | "sed" | "awk" | "find" | "git" | "test" | "[" => (),
        _ => bail!("unsupported command"),
    }
    let args = args.iter().map(Word::literal).collect::<Result<Vec<_>>>()?;
    match cmd {
        "python3" | "python" => match args.as_slice() {
            ["-c", source] => {
                let py = py_parse::parse(source);
                if let Some(reason) = py.rejection() {
                    bail!("embedded Python: {reason}")
                }
                return Ok(Some(py));
            }
            ["-m", "json.tool", file] => return Python::json_tool(file).map(Some),
            _ => bail!("unsupported python3 arguments"),
        },
        "sed" => {
            // Repeated `-n` / `-e` pairs before the file operands: each
            // script is checked by the same `lines::sed_script` as a bare
            // positional script, and the checker validates every `-e`
            // script and reads every file operand. A bare positional
            // script mixed with `-e`, a missing script, or an option
            // after the files stays opaque.
            let mut rest = args.as_slice();
            let mut scripts = 0;
            while let Some((flag, tail)) = rest.split_first() {
                if matches!(*flag, "-n") {
                    rest = tail;
                } else if *flag == "-e" {
                    let Some((code, tail)) = tail.split_first() else {
                        bail!("unsupported sed script or flags");
                    };
                    ensure!(lines::sed_script(code), "unsupported sed script or flags");
                    scripts += 1;
                    rest = tail;
                } else {
                    break;
                }
            }
            ensure!(
                scripts > 0 || (!rest.is_empty() && lines::sed_script(rest[0])),
                "unsupported sed script or flags"
            );
            let paths = if scripts > 0 { rest } else { &rest[1..] };
            ensure!(
                paths.iter().all(|p| !p.starts_with('-')),
                "unsupported sed script or flags"
            );
        }
        "awk" => {
            ensure!(awk::report(&args), "unsupported awk program or flags");
        }
        "find" => {
            ensure!(find::report(&args), "unsupported find action");
        }
        "git" => {
            ensure!(git::query(&args), "unsupported git subcommand or flags");
        }
        "test" | "[" => {
            ensure!(test::report(cmd, &args), "unsupported test expression");
        }
        _ => bail!("unsupported command"),
    }
    Ok(None)
}
