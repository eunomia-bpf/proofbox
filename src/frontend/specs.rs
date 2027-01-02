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

/// Literal `mapfile`/`readarray` options and array name: only the
/// valueless flags `-r` (keep backslashes literal) and `-t` (strip
/// the trailing delimiter) and one plain identifier. Every other
/// flag takes a value that changes what is read (`-d` delimiter,
/// `-n` count, `-O` origin, `-s` skip, `-u` descriptor) or names a
/// callback (`-C`/`-c`), which can run commands, so those forms
/// stay opaque. The builtin consumes stdin and binds one array,
/// which the checker does not track, so it reports no effects of
/// its own; a `<` redirect records the input read through the
/// redirect rules. `mapfile` and `readarray` are the same builtin.
fn mapfile_ok(args: &[Word]) -> Result<()> {
    ensure!(!args.is_empty(), "unsupported mapfile arguments");
    let mut rest = args;
    let mut names = 0;
    while let Some(word) = rest.first() {
        let flag = word.literal()?;
        match flag {
            "-r" | "-t" => rest = &rest[1..],
            _ if flag.starts_with('-') => bail!("unsupported mapfile arguments"),
            _ => {
                ensure!(
                    super::sh_lex::identifier(flag),
                    "unsupported mapfile arguments"
                );
                names += 1;
                rest = &rest[1..];
            }
        }
    }
    ensure!(names == 1, "unsupported mapfile arguments");
    Ok(())
}

/// Literal `umask` forms only: no argument (print), `-S` or `-p` to
/// print symbolically or in shell syntax, or one mode word. A mode is
/// a decimal (octal-valued) number, or a symbolic mode of `u`/`g`/`o`/`a`
/// classes with `+`, `-` or `=` operations over `r`, `w`, `x`, `u`, `g`,
/// `o`, `t` and `s` letters, as in `umask 022` or `umask u=rwx,go=rx`.
/// `umask` only changes the shell's file-creation mask, which no
/// command's file effect depends on here, so it reports no effects;
/// a dynamic word or any other shape stays opaque.
fn umask_ok(args: &[Word]) -> Result<()> {
    let mut rest = args;
    while let Some(word) = rest.first() {
        let flag = word.literal()?;
        if flag == "-S" || flag == "-p" {
            rest = &rest[1..];
            continue;
        }
        break;
    }
    // `umask -- mode` drops the separator; a lone `--` prints. A
    // mode starting with `-` is a symbolic mode only after `--`,
    // where the option parser has stopped.
    let mut after_separator = false;
    if let Some(word) = rest.first()
        && word.literal()? == "--"
    {
        after_separator = true;
        rest = &rest[1..];
        if rest.is_empty() {
            return Ok(());
        }
    }
    if rest.is_empty() {
        return Ok(());
    }
    ensure!(rest.len() == 1, "unsupported umask arguments");
    let mode = rest[0].literal()?;
    ensure!(
        !mode.is_empty()
            && (after_separator || !mode.starts_with('-'))
            && (mode.bytes().all(|c| c.is_ascii_digit()) || symbolic_mode_ok(mode)),
        "unsupported umask arguments"
    );
    Ok(())
}

/// One symbolic `umask` mode: comma-separated classes, each an
/// optional run of `ugo a` letters (or none, meaning all classes)
/// followed by one or more `+`/`-`/`=` operations over permission
/// letters. Anything else names no mode the shell would accept.
fn symbolic_mode_ok(mode: &str) -> bool {
    !mode.is_empty()
        && mode.split(',').all(|clause| {
            let bytes = clause.as_bytes();
            let mut i = 0;
            while i < bytes.len() && b"ugoa".contains(&bytes[i]) {
                i += 1;
            }
            let mut ops = 0;
            while i < bytes.len() && b"+-=".contains(&bytes[i]) {
                i += 1;
                ops += 1;
                let mut perms = 0;
                while i < bytes.len() && b"rwxugots".contains(&bytes[i]) {
                    i += 1;
                    perms += 1;
                }
                if perms == 0 {
                    return false;
                }
            }
            ops > 0 && i == bytes.len()
        })
}

/// Literal `ulimit` forms only: zero or more resource options, each
/// `-H`/`-S` (hard/soft) and at most one short resource letter in a
/// single cluster (`-n`, `-Hn`, `-nH`), or a long `--` resource
/// name, followed by at most one limit word. A limit is a decimal
/// number, `unlimited`, `hard` or `soft`; no limit word prints the
/// current limit. `ulimit` only changes the shell's own resource
/// limits, which no file effect depends on here, so it reports no
/// effects; a dynamic word, a limit in the wrong position, or any
/// other shape stays opaque.
fn ulimit_ok(args: &[Word]) -> Result<()> {
    let mut rest = args;
    while let Some(word) = rest.first() {
        let flag = word.literal()?;
        if (flag.starts_with("--")
            && flag.len() > 2
            && flag[2..]
                .chars()
                .all(|c| c.is_ascii_alphabetic() || c == '-'))
            // A short cluster: `-H`/`-S` mode flags and at most one
            // resource letter, in any order (`-n`, `-Hn`, `-nH`).
            || (flag.len() > 1
                && flag.starts_with('-')
                && !flag.starts_with("--")
                && flag[1..].chars().all(|c| c.is_ascii_alphabetic())
                && flag[1..].chars().filter(|c| !matches!(c, 'H' | 'S')).count() <= 1
                && !flag[1..].chars().any(|c| c == 'h'))
        {
            rest = &rest[1..];
            continue;
        }
        break;
    }
    ensure!(rest.len() <= 1, "unsupported ulimit arguments");
    if let Some(word) = rest.first() {
        let limit = word.literal()?;
        ensure!(
            matches!(limit, "unlimited" | "hard" | "soft")
                || (!limit.is_empty() && limit.bytes().all(|c| c.is_ascii_digit())),
            "unsupported ulimit arguments"
        );
    }
    Ok(())
}

/// Literal `alias`/`unalias` forms only. `alias` with no argument
/// prints the table, and `alias name=value` defines one name; the
/// value is inert shell text that no accepted command expands
/// (aliases are not re-parsed here). `unalias` drops names, or the
/// whole table with `-a`. `alias -p` prints, and `-d`/`-r`/`-v`
/// change how definitions are listed or removed, so only the plain
/// forms and `-p` for `alias` / `-a` for `unalias` are accepted;
/// any other flag, an empty name, or a dynamic word stays opaque.
fn alias_ok(cmd: &str, args: &[Word]) -> Result<()> {
    ensure!(
        !args.is_empty() || cmd == "alias",
        "unsupported alias arguments"
    );
    for word in args {
        let flag = word.literal()?;
        if cmd == "alias" && flag == "-p" {
            continue;
        }
        if cmd == "unalias" && flag == "-a" {
            continue;
        }
        ensure!(!flag.starts_with('-'), "unsupported alias arguments");
        ensure!(
            (cmd == "alias" || !flag.contains('='))
                && !flag.is_empty()
                && super::sh_lex::identifier(match flag.split_once('=') {
                    Some((n, _)) => n,
                    None => flag,
                }),
            "unsupported alias arguments"
        );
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
        // `mapfile` and `readarray` consume stdin and bind one array,
        // which the checker does not track: no file effect of their
        // own. A `<` redirect records the input read through the
        // redirect rules, and a herestring names no file. The gate
        // mirrors the checker (`mapfileOk`): only the valueless
        // `-r` and `-t` flags and one literal array name. It is
        // analysis-only and has no native lowering.
        "mapfile" | "readarray" => {
            mapfile_ok(args)?;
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
        // `umask`, `ulimit`, `alias` and `unalias` only change
        // shell-local state (the creation mask, resource limits and
        // the alias table) that no accepted command's file effect
        // depends on, so they report no events. The checker gates
        // their argument shapes (`umaskOk`, `ulimitOk`, `aliasOk`).
        // None has a native lowering, so `run` still refuses them.
        "umask" => {
            umask_ok(args)?;
            return Ok(None);
        }
        "ulimit" => {
            ulimit_ok(args)?;
            return Ok(None);
        }
        "alias" | "unalias" => {
            alias_ok(cmd, args)?;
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
