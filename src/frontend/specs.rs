mod awk;
mod find;
mod git;
mod lines;
mod test;

use super::{
    py_parse::{self, Python},
    sh_lex::identifier,
    sh_parse::Word,
};
use anyhow::{Result, bail, ensure};

/// The `read` builtin. `read` opens no file itself: its only file
/// effect is the stdin (or stdout) redirection, which the checker
/// records for every simple command. The gate therefore checks the
/// option shapes only: `-r`, `-s`, `-e` and `--` take no value;
/// `-d`, `-n`, `-N`, `-t`, `-a`, `-p` and `-i` take one; `-u` takes a
/// file descriptor. `-n`, `-N` and `-u` values must be digits, and
/// every operand must be a variable name. A dynamic word, a missing
/// value, or an unknown option stays opaque. No binding is tracked,
/// so the checker evaluates the command with no events of its own.
fn read_ok(args: &[Word]) -> Result<()> {
    fn digits(word: &Word) -> Result<bool> {
        let s = word.literal()?;
        Ok(!s.is_empty() && s.bytes().all(|b| b.is_ascii_digit()))
    }
    let mut rest = args;
    let mut named_array = false;
    while let Some(word) = rest.first() {
        let flag = word.literal()?;
        if flag == "--" {
            rest = &rest[1..];
            break;
        }
        if !flag.starts_with('-') || flag == "-" {
            break;
        }
        let body = &flag[1..];
        let mut chars = body.chars().peekable();
        let mut consumed = 1;
        while let Some(c) = chars.next() {
            if "rse".contains(c) {
                continue;
            }
            if c == 'a' {
                named_array = true;
            }
            if "dnNtapi".contains(c) {
                let attached: String = chars.clone().collect();
                if !attached.is_empty() {
                    consumed = 1;
                } else {
                    let Some(value) = rest.get(1) else {
                        bail!("unsupported read arguments");
                    };
                    if matches!(c, 'n' | 'N') && !digits(value)? {
                        bail!("unsupported read arguments");
                    }
                    consumed = 2;
                }
                break;
            }
            if c == 'u' {
                let attached: String = chars.clone().collect();
                if attached.is_empty() {
                    let Some(value) = rest.get(1) else {
                        bail!("unsupported read arguments");
                    };
                    if !digits(value)? {
                        bail!("unsupported read arguments");
                    }
                    consumed = 2;
                } else if !attached.bytes().all(|b| b.is_ascii_digit()) {
                    bail!("unsupported read arguments");
                }
                break;
            }
            bail!("unsupported read arguments");
        }
        rest = &rest[consumed..];
    }
    ensure!(
        !rest.is_empty() || named_array,
        "unsupported read arguments"
    );
    for word in rest {
        ensure!(identifier(word.literal()?), "unsupported read arguments");
    }
    Ok(())
}

/// Literal `set` option words only: clusters of `e`, `u`, `f` or `x`
/// under `-` or `+`, and `-o`/`+o` with the `pipefail` name. Anything
/// else (`-a`, `--`, bare words, `-o` with another name) is opaque.
fn set_options(args: &[Word]) -> Result<()> {
    ensure!(!args.is_empty(), "unsupported set arguments");
    let mut rest = args;
    while let Some(word) = rest.first() {
        let flag = word.literal()?;
        let letters = match flag.strip_prefix('-').or_else(|| flag.strip_prefix('+')) {
            Some(letters) => letters,
            None => bail!("unsupported set arguments"),
        };
        if letters == "o" {
            let Some(name) = rest.get(1).and_then(|w| w.literal().ok()) else {
                bail!("unsupported set arguments");
            };
            ensure!(name == "pipefail", "unsupported set arguments");
            rest = &rest[2..];
        } else {
            ensure!(
                !letters.is_empty() && letters.chars().all(|c| "eufx".contains(c)),
                "unsupported set arguments"
            );
            rest = &rest[1..];
        }
    }
    Ok(())
}

pub fn inspect(cmd: &str, args: &[Word]) -> Result<Option<Python>> {
    match cmd {
        name if super::native::supports(name) => return Ok(None),
        "printf" | "head" | "tail" | "cut" | "tr" | "pwd" | "ls" | "sort" | "uniq" => {
            return Ok(None);
        }
        // `:` is the null builtin: it evaluates its words and exits 0,
        // with no other effect. `set` only enables or disables the
        // shell options the checker gates on (`-e`/`+e`, `-u`/`+u`,
        // `-f`/`+f`, `-x`/`+x`, `-o pipefail`/`+o pipefail`): no
        // parameter assignments, `-`, `+` or bare `set` alone read
        // state. Both are analysis-only: `run` has no native plan.
        ":" => {
            for a in args {
                a.literal()?;
            }
            return Ok(None);
        }
        "set" => {
            set_options(args)?;
            return Ok(None);
        }
        "read" => {
            read_ok(args)?;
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
        // `test` and `[` take symbolic operands: the checker's
        // `evalWord` decides each word, so the gate only needs the
        // word shapes (a variable is a distinct operand, a
        // concatenation or glob is not). A `case` subject reaches
        // this gate as such a word, and a plain `test "$f" = a`
        // goes through the same path.
        "test" | "[" if test::report_words(cmd, args) => return Ok(None),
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
