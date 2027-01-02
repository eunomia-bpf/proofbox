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

/// Literal text of a word, or the directory of a glob word. Only
/// read-only tools take glob operands: the checker reads that
/// directory instead of enumerating the matches. Write, delete,
/// and native tools keep `Word::literal`, so a glob never names
/// their target or argv.
fn literal_or_glob(w: &Word) -> Result<String> {
    match w {
        Word::Glob(dir) => Ok(dir.clone()),
        _ => w.literal().map(str::to_owned),
    }
}

pub fn inspect(cmd: &str, args: &[Word]) -> Result<Option<Python>> {
    match cmd {
        name if super::native::supports(name) => return Ok(None),
        "printf" | "head" | "tail" | "cut" | "tr" | "pwd" | "ls" | "sort" | "uniq"
        | "base64" | "od" | "xxd" | "nl" => {
            // Read-only filters: a glob operand reads its directory.
            for a in args {
                literal_or_glob(a)?;
            }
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
        // `tee` writes and `touch` updates each named file, so a glob
        // never names their target.
        "tee" | "touch" => {
            for a in args {
                a.literal()?;
            }
            return Ok(None);
        }
        "du" | "diff" | "cmp" | "comm" | "sha256sum" | "md5sum" | "sha1sum" | "rg"
        // Path/name inspection: `basename`/`dirname` are pure string
        // operations, the rest read their operands. The checker gates
        // their options (`toolOptionsOk`). None has a native lowering,
        // so `run` still refuses.
        | "basename" | "dirname" | "realpath" | "readlink" | "stat" | "file" => {
            for a in args {
                literal_or_glob(a)?;
            }
            return Ok(None);
        }
        "python3" | "sed" | "awk" | "find" | "git" | "test" | "[" => (),
        _ => bail!("unsupported command"),
    }
    // `sed`, `awk` and `find`: a glob word is seen by their specs as
    // its directory, and the specs reject a directory that does not
    // fit their grammar (a script, a program, a predicate value), so
    // only a file-operand position accepts one. `git`, `test` and
    // `[` keep literal words: their operand positions are patterns
    // or primaries, not file lists.
    let args: Vec<String> = if matches!(cmd, "python3" | "git" | "test" | "[") {
        args.iter()
            .map(|a| a.literal().map(str::to_owned))
            .collect::<Result<Vec<_>>>()?
    } else {
        args.iter()
            .map(literal_or_glob)
            .collect::<Result<Vec<_>>>()?
    };
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    match cmd {
        "python3" => match args.as_slice() {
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
