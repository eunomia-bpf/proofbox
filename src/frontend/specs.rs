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

/// Literal `read` options and variable names: the valueless flags
/// `-a`, `-d`, `-e`, `-n`, `-N`, `-p`, `-r`, `-s`, `-t`, `-u` take
/// one following value except `-r` and `-s` and `-e`, and the
/// remaining words are plain identifiers. `read` consumes stdin and
/// binds variables, which the checker does not track, so the
/// builtin reports no effects; a `<` redirect records the input
/// read through the redirect rules. An `-a` array, `-d` delimiter,
/// `-e` interactive use, `-n`/`-N` character counts, `-p` prompt,
/// `-t` timeout, `-u` descriptor or an unknown flag names state
/// that is not modeled here and stays opaque, as do dynamic words.
fn read_ok(args: &[Word]) -> Result<()> {
    ensure!(!args.is_empty(), "unsupported read arguments");
    let mut rest = args;
    let mut names = 0;
    while let Some(word) = rest.first() {
        let flag = word.literal()?;
        match flag {
            "-r" | "-s" => rest = &rest[1..],
            "-a" | "-d" | "-e" | "-n" | "-N" | "-p" | "-t" | "-u" => {
                bail!("unsupported read arguments")
            }
            _ if flag.starts_with('-') => bail!("unsupported read arguments"),
            _ => {
                ensure!(
                    super::sh_lex::identifier(flag),
                    "unsupported read arguments"
                );
                names += 1;
                rest = &rest[1..];
            }
        }
    }
    ensure!(names > 0, "unsupported read arguments");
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

/// Literal `umask` arguments: none (print the mask) or one nonempty
/// octal word. A symbolic mode names the same shell state but is a
/// different spelling, and any second argument is refused.
fn umask_ok(args: &[Word]) -> Result<()> {
    ensure!(args.len() <= 1, "unsupported umask arguments");
    if let Some(word) = args.first() {
        let value = word.literal()?;
        ensure!(
            !value.is_empty() && value.bytes().all(|c| (b'0'..=b'7').contains(&c)),
            "unsupported umask arguments"
        );
    }
    Ok(())
}

/// `ulimit` forms the checker accepts (`ulimitOk`): mode flags
/// `-H`/`-S`/`-h` in any number, at most one `-x` resource flag and
/// at most one numeric, `unlimited`, `hard` or `soft` value. A bare
/// `ulimit` prints every limit. Unknown letters, clustered forms,
/// other flags, a negative or non-numeric value and extra operands
/// stay opaque.
fn ulimit_ok(args: &[Word]) -> Result<()> {
    let mut rest = args;
    while let Some(word) = rest.first() {
        match word.literal()? {
            "-H" | "-S" | "-h" => rest = &rest[1..],
            flag if flag.len() == 2
                && flag.starts_with('-')
                && "abcdefilmnpqrstuvx".contains(flag.as_bytes()[1] as char) =>
            {
                rest = &rest[1..];
                match rest {
                    [] => return Ok(()),
                    [value] => {
                        let value = value.literal()?;
                        ensure!(
                            (!value.is_empty() && value.bytes().all(|b| b.is_ascii_digit()))
                                || matches!(value, "unlimited" | "hard" | "soft"),
                            "unsupported ulimit arguments"
                        );
                        return Ok(());
                    }
                    _ => bail!("unsupported ulimit arguments"),
                }
            }
            value
                if !value.is_empty()
                    && value.bytes().all(|b| b.is_ascii_digit())
                    && rest.len() == 1 =>
            {
                return Ok(());
            }
            _ => bail!("unsupported ulimit arguments"),
        }
    }
    Ok(())
}

/// Literal report-only `shopt`, `enable` and `trap` query forms,
/// mirroring the checker's `shoptOk`/`enableOk`/`trapOk`: `shopt -q
/// name`, `shopt -p` and `shopt -o` print or test options;
/// `enable -p`/`-a` and `trap -p`/`-l` clusters only list state.
/// Setting an option (`shopt -s`/`-u`, a bare name), enabling or
/// disabling a builtin, and installing a handler stay opaque.
fn query_cluster(word: &Word, letters: &[u8]) -> Result<bool> {
    let value = word.literal()?;
    Ok(value.len() > 1
        && value.starts_with('-')
        && value.bytes().skip(1).all(|c| letters.contains(&c)))
}

fn shopt_ok(args: &[Word]) -> Result<()> {
    ensure!(!args.is_empty(), "unsupported shopt arguments");
    let mut rest = args;
    while let Some(word) = rest.first() {
        match word.literal()? {
            "-q" => {
                let name = rest
                    .get(1)
                    .ok_or_else(|| anyhow::anyhow!("unsupported shopt arguments"))?
                    .literal()?;
                let mut chars = name.chars();
                ensure!(
                    chars
                        .next()
                        .is_some_and(|c| c.is_ascii_alphabetic() || c == '_')
                        && chars.all(|c| c.is_ascii_alphanumeric() || c == '_'),
                    "unsupported shopt arguments"
                );
                rest = &rest[2..];
            }
            "-p" | "-o" => rest = &rest[1..],
            _ => bail!("unsupported shopt arguments"),
        }
    }
    Ok(())
}

fn enable_ok(args: &[Word]) -> Result<()> {
    ensure!(!args.is_empty(), "unsupported enable arguments");
    for a in args {
        ensure!(query_cluster(a, b"pa")?, "unsupported enable arguments");
    }
    Ok(())
}

fn trap_ok(args: &[Word]) -> Result<()> {
    ensure!(!args.is_empty(), "unsupported trap arguments");
    for a in args {
        ensure!(query_cluster(a, b"pl")?, "unsupported trap arguments");
    }
    Ok(())
}

/// `dirs` with no argument or only `-v`/`-l` clusters, mirroring
/// the checker's `dirsOk`: report-only listings of the directory
/// stack. `-c`, `-p`, `-n`, indices and any other word stay opaque,
/// as do `pushd` and `popd`, which are not listed here.
fn dirs_ok(args: &[Word]) -> Result<()> {
    for a in args {
        ensure!(query_cluster(a, b"vl")?, "unsupported dirs arguments");
    }
    Ok(())
}

/// Literal `curl` fetch forms only: http(s) URLs and value-free short
/// flag clusters, mirroring the checker's `fetchOptionsOk`. Options
/// that name a file or a body (`-o`, `-d`, `-K`, …), long options and
/// non-URL words stay opaque, as does a bare `curl` (stdin).
fn curl_ok(args: &[Word]) -> Result<bool> {
    let mut seen_url = false;
    let mut rest = args;
    if rest.first().map(Word::literal).transpose()? == Some("--") {
        rest = &rest[1..];
        for word in rest {
            if word.literal()?.starts_with("http://") || word.literal()?.starts_with("https://") {
                seen_url = true;
            } else {
                return Ok(false);
            }
        }
        return Ok(seen_url);
    }
    for word in rest {
        let value = word.literal()?;
        if value.starts_with("http://") || value.starts_with("https://") {
            seen_url = true;
        } else if !value.starts_with('-')
            || value.len() == 1
            || !value
                .bytes()
                .skip(1)
                .all(|c| "sSkiIjvq46#N".as_bytes().contains(&c))
        {
            return Ok(false);
        }
    }
    Ok(seen_url)
}

pub fn inspect(cmd: &str, args: &[Word]) -> Result<Option<Python>> {
    match cmd {
        name if super::native::supports(name) => return Ok(None),
        // `printf -v NAME` sets a variable, and it evaluates a subscript
        // in the name, which can run a command.
        "printf"
            if args.first().is_some_and(|a| match a.literal() {
                Ok(text) => text.starts_with("-v"),
                Err(_) => args.len() > 2,
            }) =>
        {
            bail!("unsupported printf arguments")
        }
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
        // `unset` only drops shell variable bindings, which the
        // checker does not track: no file effect. It is analysis-only
        // and has no native lowering.
        "unset" => {
            unset_ok(args)?;
            return Ok(None);
        }
        // `read` consumes stdin and binds variables, which the
        // checker does not track: no file effect of its own. A `<`
        // redirect records the input read through the redirect rules,
        // and a herestring names no file. It is analysis-only and
        // has no native lowering.
        "read" => {
            read_ok(args)?;
            return Ok(None);
        }
        // `wait`, `jobs`, `disown`, `fg` and `bg` only inspect,
        // detach or bring forward the shell's own job table: they
        // spawn nothing and open no file. `jobs -x` runs a command
        // and `wait -p` sets a variable, so the checker accepts
        // only job ids and the other options. `shift` only
        // discards positional parameters the checker does not
        // track, so a count is all it needs. `suspend` only stops
        // the current shell. A dynamic word stays opaque, as for
        // the other analysis-only builtins.
        "wait" | "jobs" | "disown" | "shift" | "fg" | "bg" => {
            for a in args {
                a.literal()?;
            }
            return Ok(None);
        }
        "suspend" => {
            ensure!(
                args.len() <= 1 && args.iter().all(|a| a.literal().is_ok()),
                "unsupported suspend arguments"
            );
            return Ok(None);
        }
        // `umask` only prints or sets the file creation mask, and
        // `ulimit` only prints or sets process limits: neither
        // opens a file. Both are analysis-only and have no
        // native lowering.
        "umask" => {
            umask_ok(args)?;
            return Ok(None);
        }
        "ulimit" => {
            ulimit_ok(args)?;
            return Ok(None);
        }
        // `shopt`, `enable` and `trap` query forms and `dirs`
        // listings only print shell state: they open no file and
        // change nothing. Mutating forms stay opaque. All are
        // analysis-only and have no native lowering.
        "shopt" => {
            shopt_ok(args)?;
            return Ok(None);
        }
        "enable" => {
            enable_ok(args)?;
            return Ok(None);
        }
        "trap" => {
            trap_ok(args)?;
            return Ok(None);
        }
        "dirs" => {
            dirs_ok(args)?;
            return Ok(None);
        }
        // `type` only reports where a name would be found, and
        // `hash` only prints or forgets the command table: neither
        // opens a file. `type` without a name lists aliases, and
        // `hash -d`/`-p` change later resolution, so the checker
        // gates their options and operands; the frontend only
        // requires literal arguments. Both are analysis-only and
        // have no native lowering.
        "type" | "hash" => {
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
        // The checker gates `curl` to http(s) URLs and value-free
        // short flags (`fetchOptionsOk`) and reports one net event
        // per URL; the frontend mirrors that gate on literal words.
        // Options naming a file or body stay opaque, and `curl` has
        // no native lowering, so `run` still refuses it.
        "curl" => {
            ensure!(curl_ok(args)?, "unsupported curl arguments");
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
            // Repeated `-n` / `-i` / `-e` flags before the file
            // operands: each script is checked by the same
            // `lines::sed_script` as a bare positional script, and
            // the checker validates every `-e` script and reads (and,
            // under a bare `-i`, writes) every file operand. A bare
            // positional script mixed with `-e`, a missing script, a
            // backup suffix on `-i`, stdin, or an option after the
            // files stays opaque.
            let mut rest = args.as_slice();
            let mut scripts = 0;
            let mut in_place = false;
            while let Some((flag, tail)) = rest.split_first() {
                if matches!(*flag, "-n") {
                    rest = tail;
                } else if *flag == "-i" {
                    in_place = true;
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
            // An in-place edit needs at least one named file; `-`
            // names stdin, which has no file to edit.
            ensure!(
                !in_place || (!paths.is_empty() && !paths.contains(&"-")),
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
