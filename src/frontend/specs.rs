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
/// read-only file tools take glob operands; write and delete tools
/// keep `Word::literal` so a glob never names their target.
fn literal_or_glob(w: &Word) -> Result<String> {
    match w {
        Word::Glob(dir) => Ok(dir.clone()),
        _ => w.literal().map(str::to_owned),
    }
}

pub fn inspect(cmd: &str, args: &[Word]) -> Result<Option<Python>> {
    match cmd {
        // `grep` is native-supported, but its pattern position must
        // stay literal: a glob there expands to files, the first of
        // which grep reads as the pattern. Its file operands take
        // globs, which the checker reads as directory reads.
        "grep" => {
            for a in args {
                literal_or_glob(a)?;
            }
            // A glob in the pattern position names no directory the
            // checker should read. With `-e` the pattern comes from
            // the flag value, so every later glob is a file; without
            // it, the first non-flag word is the pattern. A dynamic
            // pattern stays opaque.
            let mut pattern_seen = false;
            let mut idx = 0;
            while idx < args.len() {
                let Some(text) = args[idx].literal().ok() else {
                    ensure!(pattern_seen, "unsupported glob");
                    idx += 1;
                    continue;
                };
                if text == "-e" {
                    ensure!(
                        args.get(idx + 1).is_some_and(|a| a.literal().is_ok()),
                        "unsupported glob"
                    );
                    pattern_seen = true;
                    idx += 2;
                    continue;
                }
                if !pattern_seen && !text.starts_with('-') {
                    pattern_seen = true;
                }
                idx += 1;
            }
            return Ok(None);
        }
        "sed" | "awk" => {
            // Validate the script/program first: `sed` scripts are
            // checked by the same `lines::sed_script` as a bare
            // positional script, `awk` by its program parser. A
            // glob in the script or pattern position expands to
            // files, the first of which is read as the script, so
            // the script must be literal; file operands after it
            // take globs, whose directories the checker reads.
            if cmd == "awk" {
                // `awk::report` validates the program and requires
                // every operand to be a literal file. Substitute a
                // sentinel for each glob operand so the program
                // check runs unchanged; the checker reads the
                // glob directories instead.
                let probe: Vec<&str> = args
                    .iter()
                    .map(|a| match a {
                        Word::Glob(_) => "data",
                        _ => a.literal().unwrap_or(""),
                    })
                    .collect();
                ensure!(awk::report(&probe), "unsupported awk program or flags");
                return Ok(None);
            }
            // `sed`: each `-e` script must pass `lines::sed_script`,
            // as must a bare positional script. A glob before the
            // script expands to files, so the script must be
            // literal; file operands after it take globs.
            // `-n` is the only flag before the script; `-e` scripts
            // may follow it, but once a bare positional script or a
            // file operand is seen no `-e` or flag may appear.
            let mut idx = 0;
            while args
                .get(idx)
                .is_some_and(|a| a.literal().is_ok_and(|t| t == "-n"))
            {
                idx += 1;
            }
            let mut scripts = 0;
            while args
                .get(idx)
                .is_some_and(|a| a.literal().is_ok_and(|t| t == "-e"))
            {
                let Some(next) = args.get(idx + 1) else {
                    bail!("unsupported sed script or flags");
                };
                ensure!(
                    next.literal().is_ok_and(lines::sed_script),
                    "unsupported sed script or flags"
                );
                scripts += 1;
                idx += 2;
            }
            if scripts == 0 {
                // A bare positional script, then only file operands.
                let Some(script) = args.get(idx) else {
                    bail!("unsupported sed script or flags");
                };
                ensure!(
                    script.literal().is_ok_and(lines::sed_script),
                    "unsupported sed script or flags"
                );
                idx += 1;
            }
            for a in &args[idx..] {
                if let Ok(text) = a.literal() {
                    ensure!(!text.starts_with('-'), "unsupported sed script or flags")
                }
            }
            return Ok(None);
        }
        name if super::native::supports(name) => return Ok(None),
        // `printf`/`pwd` name no file; `head`/`tail`/`cut`/`tr`/`ls`/
        // `sort`/`uniq` take only literal operands here: a glob in a
        // flag value or text position would name a file the checker
        // does not model. Read-only tools above take glob operands
        // as directory reads.
        "printf" | "head" | "tail" | "cut" | "tr" | "pwd" | "ls" | "sort" | "uniq" => {
            for a in args {
                a.literal()?;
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
        // Read-only file tools: a glob operand names the directory
        // containing every match, which the checker reads. The checker
        // gates their options (`toolOptionsOk`). None has a native
        // lowering, so `run` still refuses.
        "du" | "diff" | "cmp" | "comm" | "sha256sum" | "md5sum" | "sha1sum" | "rg" | "base64"
        | "od" | "xxd" | "nl" | "realpath" | "readlink" | "stat" | "file" => {
            for a in args {
                literal_or_glob(a)?;
            }
            return Ok(None);
        }
        // `tee` writes and `touch` creates its operands, so a glob
        // never names a target. `basename`/`dirname` are pure string
        // operations; keep them literal too. The checker gates their
        // options (`toolOptionsOk`). None has a native lowering, so
        // `run` still refuses.
        "tee" | "touch" | "basename" | "dirname" => {
            for a in args {
                a.literal()?;
            }
            return Ok(None);
        }
        "python3" | "find" | "git" | "test" | "[" => (),
        _ => bail!("unsupported command"),
    }
    let args = args.iter().map(Word::literal).collect::<Result<Vec<_>>>()?;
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
