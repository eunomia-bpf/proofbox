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

pub fn inspect(
    cmd: &str,
    args: &[Word],
    heredoc: Option<&(String, bool)>,
) -> Result<Option<Python>> {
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
        "python3" => match args.as_slice() {
            ["-c", source] => {
                ensure!(heredoc.is_none(), "unsupported python3 arguments");
                let py = py_parse::parse(source);
                if let Some(reason) = py.rejection() {
                    bail!("embedded Python: {reason}")
                }
                return Ok(Some(py));
            }
            // `python3 - <<'PY'`: the heredoc body is the program.
            // A quoted delimiter keeps the body literal, so it is
            // parsed as written. An unquoted body is expanded by
            // the shell first, which the frontend does not model.
            ["-"] => {
                let Some((body, quoted)) = heredoc else {
                    bail!("unsupported python3 arguments")
                };
                ensure!(quoted, "unquoted heredoc body");
                let py = py_parse::parse(body);
                if let Some(reason) = py.rejection() {
                    bail!("embedded Python: {reason}")
                }
                return Ok(Some(py));
            }
            ["-m", "json.tool", file] => {
                ensure!(heredoc.is_none(), "unsupported python3 arguments");
                return Python::json_tool(file).map(Some);
            }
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
