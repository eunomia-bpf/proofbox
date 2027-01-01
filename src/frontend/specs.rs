mod awk;
mod git;
mod lines;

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
        "python3" | "sed" | "awk" | "find" | "git" => (),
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
            let rest = args.strip_prefix(&["-n"]).unwrap_or(&args);
            let rest = rest.strip_prefix(&["-e"]).unwrap_or(rest);
            ensure!(
                matches!(rest, [code, paths @ ..] if lines::sed_script(code) &&
                paths.iter().all(|p| !p.starts_with('-'))),
                "unsupported sed script or flags"
            );
        }
        "awk" => {
            ensure!(awk::report(&args), "unsupported awk program or flags");
        }
        "find" => {
            ensure!(
                matches!(args.as_slice(), [dir] | [dir, "-print"] | [dir, "-name", _] |
                [dir, "-type", "f" | "d"] if !dir.starts_with('-')),
                "unsupported find action"
            );
        }
        "git" => {
            ensure!(git::query(&args), "unsupported git subcommand or flags");
        }
        _ => bail!("unsupported command"),
    }
    Ok(None)
}

/// Unquoted pathname expansion is modelled only for commands whose
/// operands are read-only files. A glob in a `sort -o` output, a
/// `sed -i` target, a `find` action or a command substitution stays
/// opaque: the checker cannot bound which files such a word names.
/// The walk mirrors the checker's operand functions: a glob that
/// lands on a value flag, or in `grep`'s pattern position, is
/// refused.
fn check_globs(cmd: &str, args: &[Word]) -> Result<Option<Python>> {
    let value_flags: &[&str] = match cmd {
        "sort" => &["-k", "-t", "-o", "-S", "-T", "--key", "--field-separator"],
        "head" | "tail" => &["-n", "-c"],
        "cut" => &["-d", "-b", "-c", "-f", "--output-delimiter"],
        "uniq" => &["-f", "-s", "-w"],
        "grep" => &["-e", "-f", "-m", "-A", "-B", "-C"],
        _ => &[],
    };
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
                // Operand position. For grep without -e/-f the first
                // operand is the pattern, not a file.
                let is_pattern = cmd == "grep"
                    && first_operand
                    && !args
                        .iter()
                        .any(|a| a.literal().is_ok_and(|s| s == "-e" || s == "-f"));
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
