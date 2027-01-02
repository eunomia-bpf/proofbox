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

/// The read that covers a glob file operand: the pattern's directory
/// when the pattern is safe, and `None` when it is not.
///
/// A `*` or `?` in an unquoted word is expanded by Bash to every
/// matching name in its directory, so reading that directory covers
/// every possible match. A pattern is safe when it carries no `[`
/// (a bracket class can name a `..` segment or a hidden name that a
/// plain segment split would miss), no backslash escape, no newline
/// and no `..` segment, and when the directory part before the final
/// `/` holds no glob characters either: a nested glob such as
/// `src/*/f.rs` could match in any subdirectory, so no single
/// directory read would cover it. A glob in the leading directory
/// part of an absolute pattern is safe in the same way, since the
/// directory before the final `/` is still literal. The pattern
/// `*.rs` has no directory part and reads the working directory.
/// The caller replaces the glob word with this literal directory, so
/// the checker records exactly that read.
pub fn glob_dir(pat: &str) -> Option<String> {
    if pat.is_empty() || pat.contains(['[', '\\', '\n']) || pat.split('/').any(|seg| seg == "..") {
        return None;
    }
    let (dir, last) = match pat.rfind('/') {
        Some(i) => (&pat[..i], &pat[i + 1..]),
        None => ("", pat),
    };
    if last.is_empty() || !last.contains(['*', '?']) || dir.contains(['*', '?']) {
        return None;
    }
    Some(if dir.is_empty() {
        ".".to_owned()
    } else {
        dir.to_owned()
    })
}

/// Lower the glob file operands of a command for static checking,
/// returning the arguments as the checker should see them. A glob
/// file operand becomes the literal directory its matches must come
/// from; every other word is kept. A glob in a position the command
/// does not read as a file (a `grep` pattern, a `sed` script, an
/// `awk` program, an option value) is left as a `Glob`, which the
/// caller rejects, so it never reaches the checker as a file read.
/// Mutating commands and unknown commands keep their words: the
/// caller rejects any surviving `Glob` there too.
pub fn lower_globs_for(cmd: &str, args: &[Word]) -> Result<Vec<Word>> {
    match cmd {
        "grep" => lower_grep_operands(args),
        "sed" => lower_sed_operands(args),
        "awk" => lower_awk_operands(args),
        "cat" | "wc" | "head" | "tail" | "cut" | "sort" | "uniq" | "tr" | "ls" | "du" | "diff"
        | "cmp" | "comm" | "sha256sum" | "md5sum" | "sha1sum" | "rg" | "tee" | "touch"
        | "base64" | "od" | "xxd" | "nl" | "basename" | "dirname" | "realpath" | "readlink"
        | "stat" | "file" => lower_glob_operands(args),
        _ => Ok(args.to_vec()),
    }
}

/// Lower one argument list of a read-only command, replacing a glob
/// file operand with the literal directory its matches must come
/// from. A glob in a position the command reads as text rather than
/// as a file (a `grep` pattern, a `sed` script, an `awk` program)
/// is refused by the caller, which validates those words before
/// calling this: only positions the caller has already classified
/// as files reach the lowering. A glob in an option position, a
/// `grep` pattern, or a mutating command never gets here.
fn lower_glob_operands(args: &[Word]) -> Result<Vec<Word>> {
    let mut out = Vec::with_capacity(args.len());
    for arg in args {
        match arg {
            Word::Glob(pat) => {
                out.push(Word::Lit(glob_dir(pat).ok_or_else(|| {
                    anyhow::anyhow!("unsupported glob file operand")
                })?));
            }
            _ => out.push(arg.clone()),
        }
    }
    Ok(out)
}

/// Lower a `sed` argument list: only the file operands after the
/// scripts (past leading `-n` and `-e` pairs) may be globs. The
/// scripts stay literal, so a glob in a script position is left as
/// a `Glob` for the caller to reject.
fn lower_sed_operands(args: &[Word]) -> Result<Vec<Word>> {
    let mut rest = args;
    while let Some((flag, tail)) = rest.split_first() {
        if matches!(flag, Word::Lit(s) if s == "-n") {
            rest = tail;
        } else if matches!(flag, Word::Lit(s) if s == "-e") {
            let Some((_, tail)) = tail.split_first() else {
                break;
            };
            rest = tail;
        } else {
            break;
        }
    }
    let mut out = args.to_vec();
    let paths = if out.iter().any(|w| matches!(w, Word::Lit(s) if s == "-e")) {
        rest
    } else if rest.is_empty() {
        &[][..]
    } else {
        &rest[1..]
    };
    for (slot, path) in paths.iter().enumerate() {
        if matches!(path, Word::Glob(_)) {
            out[args.len() - paths.len() + slot] = Word::Lit(
                glob_dir(match path {
                    Word::Glob(pat) => pat,
                    _ => unreachable!(),
                })
                .ok_or_else(|| anyhow::anyhow!("unsupported glob file operand"))?,
            );
        }
    }
    Ok(out)
}

/// Lower a `grep` argument list, keeping flag values and the pattern
/// position literal: only the operands `grepFiles` reads as files
/// (every non-flag after the first, or every non-flag when `-e` or
/// `-f` supplies the pattern) may be globs. A glob in a flag value
/// or the pattern position stays opaque, as does a glob in the
/// first operand when there is no `-e`/`-f`.
fn lower_grep_operands(args: &[Word]) -> Result<Vec<Word>> {
    // Flag values the checker's `grepFiles` skips: the next word
    // after one of these is a value, never a file.
    let value_flags = ["-e", "-f", "-m", "-A", "-B", "-C"];
    let mut out = Vec::with_capacity(args.len());
    let mut seen_nonflag = false;
    let mut skip_next = false;
    for arg in args {
        if skip_next {
            out.push(arg.clone());
            skip_next = false;
            continue;
        }
        match arg {
            Word::Lit(flag) if value_flags.contains(&flag.as_str()) => {
                out.push(arg.clone());
                skip_next = true;
            }
            // A non-flag word: the first one is the pattern unless
            // `-e`/`-f` is present anywhere. A glob in the pattern
            // position stays a `Glob` for the caller to reject.
            Word::Lit(_) if !arg_starts_with_dash(arg) => {
                let has_pattern_flag = args
                    .iter()
                    .any(|w| matches!(w, Word::Lit(f) if f == "-e" || f == "-f"));
                if !has_pattern_flag && !seen_nonflag {
                    out.push(arg.clone());
                } else {
                    out.push(glob_word(arg)?);
                }
                seen_nonflag = true;
            }
            Word::Glob(_) => {
                // A glob is never a flag: the first one is the pattern
                // unless `-e`/`-f` is present anywhere.
                let has_pattern_flag = args
                    .iter()
                    .any(|w| matches!(w, Word::Lit(f) if f == "-e" || f == "-f"));
                if !has_pattern_flag && !seen_nonflag {
                    out.push(arg.clone());
                } else {
                    out.push(glob_word(arg)?);
                }
                seen_nonflag = true;
            }
            other => out.push(glob_word(other)?),
        }
    }
    Ok(out)
}

fn arg_starts_with_dash(arg: &Word) -> bool {
    matches!(arg, Word::Lit(s) if s.starts_with('-'))
}

fn glob_word(arg: &Word) -> Result<Word> {
    match arg {
        Word::Glob(pat) => {
            Ok(Word::Lit(glob_dir(pat).ok_or_else(|| {
                anyhow::anyhow!("unsupported glob file operand")
            })?))
        }
        other => Ok(other.clone()),
    }
}

/// Lower an `awk` argument list: only the file operands after the
/// program (past an optional leading `-F` separator) may be globs.
/// The separator value and the program stay literal.
fn lower_awk_operands(args: &[Word]) -> Result<Vec<Word>> {
    let mut out = Vec::with_capacity(args.len());
    let mut rest = args;
    if let Some(first) = rest.first()
        && let Word::Lit(flag) = first
    {
        if flag == "-F" {
            out.push(first.clone());
            rest = &rest[1..];
            if let Some(value) = rest.first() {
                out.push(value.clone());
                rest = &rest[1..];
            } else {
                return Ok(out);
            }
        } else if flag.starts_with("-F") && flag.len() > 2 {
            out.push(first.clone());
            rest = &rest[1..];
        }
    }
    if let Some(program) = rest.first() {
        out.push(program.clone());
        rest = &rest[1..];
    }
    for arg in rest {
        // A flag-like word after the program is an option, not a file
        // operand: leave a glob there for `awk::report` to reject.
        out.push(match arg {
            Word::Glob(pat) if pat.starts_with('-') => arg.clone(),
            other => glob_word(other)?,
        });
    }
    Ok(out)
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

/// The gate on a simple command's arguments, returning the arguments
/// as the checker should see them: a glob file operand of a read-only
/// command lowers to the literal directory its matches must come
/// from, so the checker records exactly that read. Every other
/// position keeps its word, and a glob anywhere else stays opaque:
/// the caller rejects any `Glob` that survives here, so a glob in a
/// command name, a pattern, a script, a redirect target or a `for`
/// item never reaches the checker as a file read.
pub fn inspect_args(cmd: &str, args: &[Word]) -> Result<(Vec<Word>, Option<Python>)> {
    // A command with a native lowering (`wc`, `cat`, `grep`, `echo`,
    // `true`, `false`) is gated by the same glob lowering as the
    // other read-only commands, so a glob in a non-file position
    // stays a `Glob` and `validate` rejects it. `run` builds its
    // plan from the parsed tree, where a glob stays a `Glob` and
    // `Word::literal` rejects it, so the lowering here is static
    // only.
    if super::native::supports(cmd) {
        let lowered = lower_globs_for(cmd, args)?;
        return Ok((lowered, None));
    }
    // A glob file operand lowers to its directory for static
    // checking. `validate` rejects any `Glob` that survives, so a
    // glob in a pattern, script, option value or other non-file
    // position stays opaque.
    let lowered = lower_globs_for(cmd, args)?;
    match cmd {
        // `printf` and `pwd` take no file operands, so a glob in
        // their arguments is never a file read; `printf`'s words
        // stay literal here and the checker's `printf` rule decides.
        "printf" | "pwd" => {
            return Ok((args.to_vec(), None));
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
            return Ok((args.to_vec(), None));
        }
        // Read-only commands whose every argument is a file operand
        // or a flag: `lower_globs_for` has already lowered a glob
        // operand to its directory. Flag words stay literal; the
        // checker gates their options. None has a native lowering
        // other than the native arm above, so `run` still refuses
        // a glob there.
        "cat" | "wc" | "head" | "tail" | "cut" | "sort" | "uniq" | "tr" | "ls" | "du" | "diff"
        | "cmp" | "comm" | "sha256sum" | "md5sum" | "sha1sum" | "rg" | "tee" | "touch"
        | "base64" | "od" | "xxd" | "nl" | "basename" | "dirname" | "realpath" | "readlink"
        | "stat" | "file" => {
            // A `Concat` is a tilde expansion or a joined word: the
            // checker evaluates its parts, so it is a file operand
            // like a literal. A bare `Var` or `Default` names no
            // operand the checker can ground here, and a surviving
            // `Glob` is not a file operand of this command.
            ensure!(
                lowered
                    .iter()
                    .all(|a| matches!(a, Word::Lit(_) | Word::Concat(_))),
                "unsupported file operand"
            );
            return Ok((lowered, None));
        }
        "set" => {
            set_options(args)?;
            return Ok((args.to_vec(), None));
        }
        // `unset` only drops shell variable bindings, which the
        // checker does not track: no file effect. It is analysis-only
        // and has no native lowering.
        "unset" => {
            unset_ok(args)?;
            return Ok((args.to_vec(), None));
        }
        // The checker threads the directory into later commands
        // (evalShCwd), so one nonempty literal argument is all it needs.
        // `cd` has no native lowering, so `run` still refuses it.
        "cd" => {
            ensure!(
                matches!(args, [dir] if !dir.literal()?.is_empty()),
                "unsupported cd arguments"
            );
            return Ok((args.to_vec(), None));
        }
        // The checker gates these tools' options and operand counts
        // (`toolOptionsOk`), so the frontend only requires literal
        // arguments. None has a native lowering, so `run` still refuses.
        "cp" | "mv" | "rm" | "mkdir" => {
            for a in args {
                a.literal()?;
            }
            return Ok((args.to_vec(), None));
        }
        // The checker gates these tools' options (`toolOptionsOk`), so
        // the frontend only requires literal arguments. None has a
        // native lowering, so `run` still refuses.
        // `test` and `[` take symbolic operands: the checker's
        // `evalWord` decides each word, so the gate only needs the
        // word shapes (a variable is a distinct operand, a
        // concatenation or glob is not). A `case` subject reaches
        // this gate as such a word, and a plain `test "$f" = a`
        // goes through the same path.
        "test" | "[" if test::report_words(cmd, args) => return Ok((args.to_vec(), None)),
        "grep" => {
            // `grep` reads only its file operands: `lower_globs_for`
            // has lowered a glob after the pattern (or after an
            // `-e` pattern) to its directory. A glob in the pattern
            // position, or in an option value, stays a `Glob` and
            // `validate` rejects it.
            for a in &lowered {
                a.literal()?;
            }
            return Ok((lowered, None));
        }
        "sed" => {
            // Repeated `-n` / `-e` pairs before the file operands: each
            // script is checked by the same `lines::sed_script` as a bare
            // positional script, and the checker validates every `-e`
            // script and reads every file operand. A bare positional
            // script mixed with `-e`, a missing script, or an option
            // after the files stays opaque. A glob in a script position
            // stays opaque; a glob file operand lowers to its directory.
            let mut rest = args;
            let mut scripts = 0;
            while let Some((flag, tail)) = rest.split_first() {
                if matches!(flag, Word::Lit(s) if s == "-n") {
                    rest = tail;
                } else if matches!(flag, Word::Lit(s) if s == "-e") {
                    let Some((code, tail)) = tail.split_first() else {
                        bail!("unsupported sed script or flags");
                    };
                    ensure!(
                        lines::sed_script(code.literal()?),
                        "unsupported sed script or flags"
                    );
                    scripts += 1;
                    rest = tail;
                } else {
                    break;
                }
            }
            ensure!(
                scripts > 0 || (!rest.is_empty() && lines::sed_script(rest[0].literal()?)),
                "unsupported sed script or flags"
            );
            let paths = if scripts > 0 { rest } else { &rest[1..] };
            ensure!(
                paths
                    .iter()
                    .all(|p| !matches!(p, Word::Lit(s) if s.starts_with('-'))),
                "unsupported sed script or flags"
            );
            for p in lowered.iter() {
                p.literal()?;
            }
            return Ok((lowered, None));
        }
        "awk" => {
            // A glob in the program position stays opaque; a glob file
            // operand after the program lowers to its directory.
            let lowered_str: Vec<&str> = lowered
                .iter()
                .map(Word::literal)
                .collect::<Result<Vec<_>>>()?;
            ensure!(
                awk::report(&lowered_str),
                "unsupported awk program or flags"
            );
            return Ok((lowered, None));
        }
        "python3" | "find" | "git" => (),
        _ => bail!("unsupported command"),
    }
    // The remaining gates see literal words only; a glob here names
    // no file operand, so it stays opaque.
    for a in args {
        a.literal()?;
    }
    let args = args.iter().map(Word::literal).collect::<Result<Vec<_>>>()?;
    let word_args = args
        .iter()
        .map(|s| Word::Lit((*s).to_owned()))
        .collect::<Vec<_>>();
    match cmd {
        "python3" => match args.as_slice() {
            ["-c", source] => {
                let py = py_parse::parse(source);
                if let Some(reason) = py.rejection() {
                    bail!("embedded Python: {reason}")
                }
                return Ok((word_args, Some(py)));
            }
            ["-m", "json.tool", file] => return Ok((word_args, Some(Python::json_tool(file)?))),
            _ => bail!("unsupported python3 arguments"),
        },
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
    Ok((word_args, None))
}
