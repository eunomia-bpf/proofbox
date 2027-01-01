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
        name if super::native::supports(name) => return Ok(None),
        "printf" | "head" | "tail" | "cut" | "tr" | "pwd" | "ls" | "sort" | "uniq" => {
            return Ok(None);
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
