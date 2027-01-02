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

/// An octal `umask` mode: 1–4 octal digits, all octal, and at most
/// `7777` — Bash rejects a longer or wider value outright, and the
/// mode is one number only.
fn umask_octal(mode: &str) -> bool {
    !mode.is_empty()
        && mode.len() <= 4
        && mode.bytes().all(|b| b.is_ascii_digit() && b < b'8')
        && mode
            .bytes()
            .fold(0u32, |acc, b| acc * 8 + (b - b'0') as u32)
            <= 0o7777
}

/// A symbolic `umask` mode: comma-separated `class` groups, each a
/// run of `u`/`g`/`o`/`a` classes (possibly empty, meaning all
/// classes, as in `-u+x`), one of `+`/`-`/`=`, and a run of
/// permission letters `rwxXstugo`. Bash accepts an empty permission
/// run (`u=`), but no empty group. The mode only sets the creation
/// mask, which no accepted command's file effect depends on, so a
/// well-formed mode reports no effects.
fn umask_symbolic(mode: &str) -> bool {
    !mode.is_empty()
        && mode.split(',').all(|group| {
            let (classes, rest) =
                group.split_at(group.find(['+', '-', '=']).unwrap_or(group.len()));
            classes
                .bytes()
                .all(|b| matches!(b, b'u' | b'g' | b'o' | b'a'))
                && !rest.is_empty()
                && matches!(rest.as_bytes()[0], b'+' | b'-' | b'=')
                && rest[1..].bytes().all(|b| {
                    matches!(
                        b,
                        b'r' | b'w' | b'x' | b'X' | b's' | b't' | b'u' | b'g' | b'o'
                    )
                })
        })
}

/// Literal `umask` forms: any order of `-S`/`-p`, one optional
/// `--`, then at most one mode — an octal number or a symbolic
/// mode. A mode starting with `-` (a symbolic mode after `--`) is
/// the only mode form that can follow `--`; anything else, a second
/// mode, or a dynamic word stays opaque.
fn umask_ok(args: &[Word]) -> Result<()> {
    let mut rest = args;
    let mut saw_dashdash = false;
    while let Some(word) = rest.first() {
        match word.literal()? {
            "-S" | "-p" => rest = &rest[1..],
            "--" => {
                saw_dashdash = true;
                rest = &rest[1..];
                break;
            }
            _ => break,
        }
    }
    ensure!(rest.len() <= 1, "unsupported umask arguments");
    if let Some(word) = rest.first() {
        let mode = word.literal()?;
        // Without `--` a leading `-` names an unknown option, not a
        // mode; after `--` a symbolic mode may start with `-`.
        ensure!(
            (saw_dashdash || !mode.starts_with('-')) && (umask_octal(mode) || umask_symbolic(mode)),
            "unsupported umask arguments"
        );
    }
    Ok(())
}

/// A `ulimit` limit word: a bare decimal number, or `hard`, `soft`
/// or `unlimited`. A sign, empty word or other name stays opaque,
/// as Bash rejects those outright.
fn ulimit_limit(word: &str) -> bool {
    !word.is_empty()
        && (word.bytes().all(|b| b.is_ascii_digit())
            || matches!(word, "hard" | "soft" | "unlimited"))
}

/// Literal `ulimit` forms: `-H`/`-S` mode flags and at most one
/// resource letter in a single short cluster (`-n`, `-Hn`, `-nH`),
/// then at most one limit word. `-a` reports every limit and may
/// appear alone or with mode flags, with no limit word. `-h` is
/// not a mode flag in Bash and stays refused, as do long options,
/// a second cluster and a dynamic word.
fn ulimit_ok(args: &[Word]) -> Result<()> {
    ensure!(!args.is_empty(), "unsupported ulimit arguments");
    let mut rest = args;
    let mut saw_cluster = false;
    let mut saw_resource = false;
    let mut saw_all = false;
    while let Some(word) = rest.first() {
        let flag = word.literal()?;
        if !flag.starts_with('-') || flag.starts_with("--") || flag.len() < 2 {
            break;
        }
        ensure!(!saw_cluster, "unsupported ulimit arguments");
        saw_cluster = true;
        for c in flag[1..].chars() {
            match c {
                'H' | 'S' => {}
                'a' => {
                    ensure!(!saw_resource && !saw_all, "unsupported ulimit arguments");
                    saw_all = true;
                }
                c if "bcdefiklmnpqrstuvxPRT".contains(c) => {
                    ensure!(!saw_resource && !saw_all, "unsupported ulimit arguments");
                    saw_resource = true;
                }
                _ => bail!("unsupported ulimit arguments"),
            }
        }
        rest = &rest[1..];
    }
    ensure!(saw_cluster, "unsupported ulimit arguments");
    if saw_all {
        ensure!(rest.is_empty(), "unsupported ulimit arguments");
        return Ok(());
    }
    ensure!(rest.len() <= 1, "unsupported ulimit arguments");
    if let Some(word) = rest.first() {
        ensure!(
            ulimit_limit(word.literal()?),
            "unsupported ulimit arguments"
        );
    }
    Ok(())
}

/// A literal `alias` name: a nonempty word with no `=` or space
/// and no leading flag. Bash accepts names that are not
/// identifiers (`1x`, `-`), but a word with a space would split
/// into separate arguments, so only the single-word shape is
/// modelled.
fn alias_name(word: &str) -> bool {
    !word.is_empty()
        && !word.starts_with('-')
        && !word.contains('=')
        && !word.chars().any(char::is_whitespace)
}

/// Literal `alias` forms: no arguments, `-p` (print), or
/// `name=value` definitions. `alias` only writes the shell's
/// alias table, which the checker does not track, so definitions
/// report no effects. `-s`, `-d`, `-r`, `-v` and other flags stay
/// refused, as does a bare name (a lookup), and a dynamic word.
fn alias_ok(args: &[Word]) -> Result<()> {
    let mut rest = args;
    while let Some(word) = rest.first() {
        match word.literal()? {
            "-p" => rest = &rest[1..],
            "--" => {
                rest = &rest[1..];
                break;
            }
            _ => break,
        }
    }
    for word in rest {
        let def = word.literal()?;
        ensure!(
            alias_name(def.split('=').next().unwrap_or("")) && def.contains('='),
            "unsupported alias arguments"
        );
    }
    Ok(())
}

/// Literal `unalias` forms: names, `-a` (all), or one optional
/// leading `--` before names. `unalias` only drops entries from
/// the alias table, which the checker does not track, so it
/// reports no effects. `-f` and other flags stay refused, as do
/// extra arguments after `-a` only when they name nothing, and a
/// dynamic word.
fn unalias_ok(args: &[Word]) -> Result<()> {
    ensure!(!args.is_empty(), "unsupported unalias arguments");
    let mut rest = args;
    let mut saw_all = false;
    while let Some(word) = rest.first() {
        match word.literal()? {
            "-a" if !saw_all => {
                saw_all = true;
                rest = &rest[1..];
            }
            "--" => {
                rest = &rest[1..];
                break;
            }
            _ => break,
        }
    }
    ensure!(saw_all || !rest.is_empty(), "unsupported unalias arguments");
    for word in rest {
        let name = word.literal()?;
        ensure!(alias_name(name), "unsupported unalias arguments");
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
        // `umask`, `ulimit`, `alias` and `unalias` only change
        // shell-local state (the creation mask, resource limits and
        // the alias table) that no accepted command's file effect
        // depends on, so they report no effects. They are
        // analysis-only and have no native lowering. The gates
        // mirror the checker's `umaskOk`, `ulimitOk`, `aliasOk`
        // and `unaliasOk`; a dynamic word stays opaque.
        "umask" => {
            umask_ok(args)?;
            return Ok(None);
        }
        "ulimit" => {
            ulimit_ok(args)?;
            return Ok(None);
        }
        "alias" => {
            alias_ok(args)?;
            return Ok(None);
        }
        "unalias" => {
            unalias_ok(args)?;
            return Ok(None);
        }
        "suspend" => {
            ensure!(
                args.len() <= 1 && args.iter().all(|a| a.literal().is_ok()),
                "unsupported suspend arguments"
            );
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
