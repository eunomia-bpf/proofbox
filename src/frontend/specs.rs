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

pub fn inspect(cmd: &str, args: &[Word]) -> Result<Option<Python>> {
    match cmd {
        name if super::native::supports(name) => return check_globs(cmd, args),
        "printf" | "head" | "tail" | "cut" | "tr" | "pwd" | "ls" | "sort" | "uniq" => {
            return check_globs(cmd, args);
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
        "du" | "diff" | "cmp" | "comm" | "sha256sum" | "md5sum" | "sha1sum" | "rg" => {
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

/// Unquoted pathname expansion is modelled only for commands whose
/// operands are read-only files. The checker evaluates a glob word
/// as a read of its literal directory prefix plus `/*`, so a glob
/// with no slash before its first magic character, in a flag value,
/// or in `grep`'s pattern position stays opaque. Globs in any other
/// command (including writers and `python3 -c` program text, which
/// never reaches this check) are refused by the callers that
/// require literal arguments or by their own grammars.
fn check_globs(cmd: &str, args: &[Word]) -> Result<Option<Python>> {
    // Text output, not file operands: any expansion changes the text.
    if matches!(cmd, "echo" | "printf" | "true" | "false" | "pwd") {
        ensure!(args.iter().all(|a| !a.has_glob()), "glob in text output");
        return Ok(None);
    }
    let value_flags: &[&str] = match cmd {
        "sort" => &["-k", "-t", "-o", "-S", "-T", "--key", "--field-separator"],
        "head" | "tail" => &["-n", "-c"],
        "cut" => &["-d", "-b", "-c", "-f", "--output-delimiter"],
        "uniq" => &["-f", "-s", "-w"],
        "grep" => &["-e", "-f", "-m", "-A", "-B", "-C"],
        _ => &[],
    };
    let has_pattern_flag = args.iter().any(|a| {
        a.literal().is_ok_and(|s| s == "-e" || s == "-f")
            || a.literal()
                .is_ok_and(|s| s.starts_with("-e") && s.len() > 2)
    });
    let mut i = 0;
    let mut first_operand = true;
    while i < args.len() {
        match args[i].literal() {
            Ok(flag) if value_flags.contains(&flag) => {
                ensure!(
                    args.get(i + 1).is_some_and(|v| !v.has_glob()),
                    "glob as option value"
                );
                i += 2;
            }
            Ok(flag) if flag.starts_with('-') && flag != "-" => {
                i += 1;
            }
            _ => {
                // For grep without -e/-f the first operand is the
                // pattern, not a file.
                let is_pattern = cmd == "grep" && first_operand && !has_pattern_flag;
                ensure!(
                    !args[i].has_glob() || (!is_pattern && args[i].glob_prefix().is_some()),
                    "glob without a literal directory prefix"
                );
                first_operand = false;
                i += 1;
            }
        }
    }
    Ok(None)
}
