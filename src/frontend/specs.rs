use super::{
    py_parse::{self, Python},
    sh_parse::Word,
};
use anyhow::{Result, bail, ensure};

fn sed_script(code: &str) -> bool {
    if matches!(code, "p" | "d" | "1p" | "1d") {
        return true;
    }
    // Accept one literal substitution. No file commands, flags with operands,
    // separators, escaped newlines or additional scripts.
    let parts: Vec<_> = code.split('/').collect();
    matches!(parts.as_slice(), ["s", from, to, "" | "g"]
        if !from.is_empty() && [from, to].iter().all(|s|
            s.chars().all(|c| c.is_ascii_alphanumeric() || " _-".contains(c))))
}

pub fn inspect(cmd: &str, args: &[Word]) -> Result<Option<Python>> {
    match cmd {
        "echo" | "printf" | "cat" | "wc" | "head" | "tail" | "cut" | "tr" | "true" | "false"
        | "pwd" | "ls" | "grep" | "sort" | "uniq" => return Ok(None),
        "python3" | "sed" | "awk" | "find" | "git" => (),
        _ => bail!("unsupported command"),
    }
    let args = args.iter().map(Word::literal).collect::<Result<Vec<_>>>()?;
    match cmd {
        "python3" => {
            let ["-c", source] = args.as_slice() else {
                bail!("expected inline Python")
            };
            let py = py_parse::parse(source);
            if let Some(reason) = py.rejection() {
                bail!("embedded Python: {reason}")
            }
            return Ok(Some(py));
        }
        "sed" => {
            let rest = args.strip_prefix(&["-n"]).unwrap_or(&args);
            let rest = rest.strip_prefix(&["-e"]).unwrap_or(rest);
            ensure!(
                matches!(rest, [code, paths @ ..] if sed_script(code) &&
                paths.iter().all(|p| !p.starts_with('-'))),
                "unsupported sed script or flags"
            );
        }
        "awk" => {
            ensure!(
                matches!(args.as_slice(), ["{print}" | "{print $0}" | "{print $1}" | "{print $2}", paths @ ..]
                if paths.iter().all(|p| !p.starts_with('-') && !p.contains('='))),
                "unsupported awk program or flags"
            );
        }
        "find" => {
            ensure!(
                matches!(args.as_slice(), [dir] | [dir, "-print"] | [dir, "-name", _] |
                [dir, "-type", "f" | "d"] if !dir.starts_with('-')),
                "unsupported find action"
            );
        }
        "git" => {
            ensure!(
                matches!(
                    args.as_slice(),
                    ["status"]
                        | ["status", "--short" | "--porcelain"]
                        | ["diff"]
                        | ["log"]
                        | ["log", "--oneline"]
                        | ["ls-files"]
                        | ["rev-parse", "HEAD"]
                ),
                "unsupported git subcommand or flags"
            );
        }
        _ => bail!("unsupported command"),
    }
    Ok(None)
}
