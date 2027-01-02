mod awk;
mod find;
mod git;
mod lines;
mod test;

use super::{
    py_parse::{self, Python},
    sh_parse::{GlobWord, Word},
};
use anyhow::{Result, bail, ensure};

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

/// Literal shell variable names for the `unset` builtin: each argument
/// is a plain identifier. `unset` only drops bindings from the shell
/// environment, which the checker does not track, so it reports no
/// effects. `-v` (variable) is the default and is accepted; `-f`
/// (function), `-n` (nameref) and other flags name state that is not
/// modeled here and stay opaque, as do dynamic words.
fn unset_ok(args: &[Word]) -> Result<()> {
    ensure!(!args.is_empty(), "unsupported unset arguments");
    let mut rest = args;
    let mut names = 0;
    while let Some(word) = rest.first() {
        let flag = word.literal()?;
        if flag == "-v" {
            rest = &rest[1..];
            continue;
        }
        ensure!(
            !flag.starts_with('-') && super::sh_lex::identifier(flag),
            "unsupported unset arguments"
        );
        names += 1;
        rest = &rest[1..];
    }
    ensure!(names > 0, "unsupported unset arguments");
    Ok(())
}

/// A `Glob` word is sound as a file operand only when its pattern
/// has no metacharacter in a directory component, no `[` anywhere,
/// and a single directory part: the checker then reads the
/// directory, which covers every match. Anything else is opaque.
fn glob_dir(pat: &str) -> Result<String> {
    ensure!(!pat.contains('['), "unsupported glob pattern");
    let Some((dir, base)) = pat.rsplit_once('/') else {
        return Ok(".".to_owned());
    };
    ensure!(
        !dir.contains(['*', '?', '[']) && !base.is_empty() && !dir.is_empty(),
        "unsupported glob pattern"
    );
    Ok(dir.to_owned())
}

/// Whether every `Glob` word in `args` sits in a file-operand
/// position of `cmd`. The scan mirrors the checker's operand
/// functions: value flags consume the next word, `grep`/`rg`
/// treat the first non-flag word as the pattern (unless `-e`/`-f`
/// names it), `sed` treats it as the script (unless `-e`/`-f`),
/// `awk` treats it as the program, and `find` treats only the
/// first non-flag word as a root. A glob in any other position —
/// a pattern, script, program, option value, or a second root —
/// is not a file operand. Commands outside the read-only set
/// (writers, deleters, `test`, `git`, `python3`, `echo`, …)
/// accept no glob at all. Returns whether a glob was seen.
fn glob_file_operand_ok(cmd: &str, args: &[Word]) -> Result<bool> {
    let value_flags: &[&str] = match cmd {
        "head" | "tail" => &["-n", "-c"],
        "cut" => &["-d", "-b", "-c", "-f", "--output-delimiter"],
        "sort" => &["-k", "-t", "-o", "-S", "-T", "--key", "--field-separator"],
        "uniq" => &["-f", "-s", "-w"],
        "grep" | "rg" => &["-e", "-f", "-m", "-A", "-B", "-C"],
        "sed" => &["-e", "-f"],
        "awk" => &["-F"],
        "find" => &[
            "-name",
            "-iname",
            "-path",
            "-ipath",
            "-regex",
            "-iregex",
            "-type",
            "-maxdepth",
            "-mindepth",
            "-size",
            "-mtime",
            "-atime",
            "-ctime",
            "-newer",
            "-perm",
            "-user",
            "-group",
            "-uid",
            "-gid",
            "-links",
            "-printf",
        ],
        "du" => &[
            "-d",
            "--max-depth",
            "-B",
            "--block-size",
            "-t",
            "--threshold",
        ],
        "base64" => &["-w"],
        "od" => &["-j", "-N", "-A", "-t"],
        "xxd" => &["-s", "-l", "-g", "-c", "-o", "-R"],
        "nl" => &["-b", "-d", "-f", "-h", "-i", "-l", "-n", "-s", "-v", "-w"],
        "basename" => &["-s"],
        "stat" => &["-c"],
        "file" => &["-f", "-m"],
        "cat" | "wc" | "ls" | "tr" | "sha256sum" | "md5sum" | "sha1sum" | "cmp" | "comm"
        | "diff" | "dirname" | "realpath" | "readlink" => &[],
        _ => return Ok(false),
    };
    let texts: Vec<String> = args
        .iter()
        .map(|w| match w {
            Word::Glob(GlobWord { pattern: pat }) => {
                glob_dir(pat)?;
                Ok(pat.clone())
            }
            other => other.literal().map(str::to_owned),
        })
        .collect::<Result<_>>()?;
    let mut glob_seen = false;
    let mut seen_e = false; // `-e`/`-f` named the pattern or script
    let mut seen_nonflag = false; // a non-flag word was consumed
    let mut idx = 0usize;
    while idx < texts.len() {
        let text = texts[idx].as_str();
        if matches!(args[idx], Word::Glob(_)) {
            let is_file = match cmd {
                "grep" | "rg" | "sed" => seen_e || seen_nonflag,
                "awk" => seen_nonflag,
                "find" => !seen_nonflag,
                _ => !text.starts_with('-'),
            };
            ensure!(is_file, "glob outside a file operand");
            glob_seen = true;
        }
        if value_flags.contains(&text) {
            if matches!(cmd, "grep" | "rg" | "sed") && (text == "-e" || text == "-f") {
                seen_e = true;
            }
            idx += 1;
            // The value is a pattern, script, separator or number,
            // never a file operand.
            ensure!(
                idx >= texts.len() || !matches!(args[idx], Word::Glob(_)),
                "glob as an option value"
            );
        } else if !text.starts_with('-') {
            seen_nonflag = true;
        }
        idx += 1;
    }
    Ok(glob_seen)
}

pub fn inspect(cmd: &str, args: &[Word]) -> Result<Option<Python>> {
    match cmd {
        name if super::native::supports(name) => {
            // The native planner binds literal argv only, so a glob
            // refuses native execution at plan build; the checker
            // still reads the pattern's directory.
            ensure!(
                !args.iter().any(|a| matches!(a, Word::Glob(_)))
                    || glob_file_operand_ok(cmd, args)?,
                "glob outside a file operand"
            );
            return Ok(None);
        }
        "printf" | "head" | "tail" | "cut" | "tr" | "pwd" | "ls" | "sort" | "uniq" => {
            ensure!(
                !args.iter().any(|a| matches!(a, Word::Glob(_)))
                    || glob_file_operand_ok(cmd, args)?,
                "glob outside a file operand"
            );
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
        // `unset` only drops shell variable bindings, which the
        // checker does not track: no file effect. It is analysis-only
        // and has no native lowering.
        "unset" => {
            unset_ok(args)?;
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
        // the frontend only requires literal arguments, except that a
        // glob in a file-operand position becomes the checker's
        // directory read. None has a native lowering, so `run`
        // still refuses.
        "du" | "diff" | "cmp" | "comm" | "sha256sum" | "md5sum" | "sha1sum" | "rg"
        | "base64" | "od" | "xxd" | "nl"
        // Path/name inspection: `basename`/`dirname` are pure string
        // operations, the rest read their operands. The checker gates
        // their options (`toolOptionsOk`). None has a native lowering,
        // so `run` still refuses.
        | "basename" | "dirname" | "realpath" | "readlink" | "stat" | "file" => {
            ensure!(
                !args.iter().any(|a| matches!(a, Word::Glob(_)))
                    || glob_file_operand_ok(cmd, args)?,
                "glob outside a file operand"
            );
            for a in args {
                if !matches!(a, Word::Glob(_)) {
                    a.literal()?;
                }
            }
            return Ok(None);
        }
        // Writers and deleters name exact paths; a glob there is a
        // pattern of writes or deletes, which the checker does not
        // model, so it stays opaque.
        "tee" | "touch" => {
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
    // A glob that passed the file-operand gate reaches the checker
    // as its directory: the directory read covers every match.
    // Globs in any other position of these commands are refused.
    ensure!(
        !args.iter().any(|a| matches!(a, Word::Glob(_))) || glob_file_operand_ok(cmd, args)?,
        "glob outside a file operand"
    );
    let args: Vec<String> = args
        .iter()
        .map(|w| match w {
            Word::Glob(GlobWord { pattern }) => glob_dir(pattern),
            other => Ok(other.literal()?.to_owned()),
        })
        .collect::<Result<_>>()?;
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
