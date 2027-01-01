// These predicates only recognize analysis inputs. Preserve every literal
// argument for the checker, including the separator before path filters.

fn name(value: &str) -> bool {
    !value.starts_with('-')
        && value.split('/').all(|part| {
            !part.is_empty()
                && !matches!(part, "." | "..")
                && part
                    .bytes()
                    .all(|c| c.is_ascii_alphanumeric() || b"_-.".contains(&c))
        })
}

fn revision(value: &str) -> bool {
    name(value)
        && !value.contains("..")
        && !value.ends_with('.')
        && value
            .split('/')
            .all(|part| !part.starts_with('.') && !part.ends_with(".lock"))
}

fn revision_range(value: &str, separator: &str) -> bool {
    value
        .split_once(separator)
        .is_some_and(|(from, to)| revision(from) && revision(to))
}

fn paths(args: &[&str]) -> bool {
    match args {
        [] => true,
        ["--", paths @ ..] => !paths.is_empty() && paths.iter().all(|path| name(path)),
        _ => false,
    }
}

// A shell glob never reaches this parser. A literal extension filter
// selects entries in the Git index and remains one word in the request.
fn index_path(path: &str) -> bool {
    if name(path) {
        return true;
    }
    let leaf = match path.rsplit_once('/') {
        Some((dir, leaf)) if name(dir) => leaf,
        Some(_) => return false,
        None => path,
    };
    leaf.strip_prefix("*.")
        .is_some_and(|ext| !ext.is_empty() && ext.bytes().all(|c| c.is_ascii_alphanumeric()))
}

fn ls_files(args: &[&str]) -> bool {
    let args = match args {
        ["-s" | "--stage", rest @ ..] => rest,
        _ => args,
    };
    let filters = args.strip_prefix(&["--"]).unwrap_or(args);
    args != ["--"] && filters.iter().all(|p| index_path(p))
}

fn format_arg(arg: &str) -> bool {
    arg == "--oneline"
        || arg.strip_prefix("--format=").is_some_and(|format| {
            !format.is_empty()
                && format
                    .split(' ')
                    .all(|field| matches!(field, "%h" | "%H" | "%cs" | "%s"))
        })
}

fn count(arg: &str) -> bool {
    arg.strip_prefix('-').is_some_and(|n| {
        n.bytes().all(|b| b.is_ascii_digit()) && n.parse::<i32>().is_ok_and(|v| v > 0)
    })
}

fn log(args: &[&str]) -> bool {
    let args = match args {
        [
            "--reverse" | "--first-parent" | "--merges" | "--no-merges",
            rest @ ..,
        ] => rest,
        _ => args,
    };
    let args = match args {
        [limit, rest @ ..] if count(limit) => rest,
        _ => args,
    };
    let args = match args {
        [format, rest @ ..] if format_arg(format) => rest,
        _ => args,
    };
    match args {
        ["--follow", "--", path] => name(path),
        _ => paths(args),
    }
}

// A plain `git grep` pattern is a literal query token: no flags, no
// wildcards, and no path separator that would smuggle in a path.  A
// `--` separator may precede paths, as with the other queries.  The
// `-e` form takes the pattern separately and so is accepted too; an
// `-e` without a following value is not.
fn grep_pattern(value: &str) -> bool {
    !value.is_empty()
        && !value.starts_with('-')
        && !value.contains(['*', '?', '[', '\\'])
        && value
            .bytes()
            .all(|c| c.is_ascii_alphanumeric() || b" _-./:!()<>+=@#,.;".contains(&c))
}

fn grep(args: &[&str]) -> bool {
    let mut rest = args;
    // Count, list, line-number and fixed-string forms do not change
    // which paths are read; `-i`/`-w` only affect matching.
    while rest
        .first()
        .is_some_and(|v| matches!(*v, "-l" | "-c" | "-n" | "-F" | "-i" | "-w" | "--cached"))
    {
        rest = &rest[1..];
    }
    let Some(pattern) = rest.first() else {
        return false;
    };
    let rest = match *pattern {
        "-e" => match rest.get(1) {
            Some(value) if grep_pattern(value) => &rest[2..],
            _ => return false,
        },
        _ if grep_pattern(pattern) => &rest[1..],
        _ => return false,
    };
    // Optional revisions, then paths behind `--`.  A revision may be
    // named `HEAD:path` for a single blob; that still names a single
    // revision and reads nothing outside the object store.
    let mut rest = rest;
    while rest.first().is_some_and(|value| {
        revision(value)
            || value
                .split_once(':')
                .is_some_and(|(rev, path)| revision(rev) && name(path))
    }) {
        rest = &rest[1..];
    }
    // Paths may follow directly or behind `--`; both name the same
    // pathspecs and neither may carry a wildcard or escape.
    let paths = match rest {
        [] => &[] as &[&str],
        ["--", paths @ ..] => paths,
        paths => paths,
    };
    paths.is_empty() || paths.iter().all(|path| name(path))
}

// `git describe` names only revisions and reports the nearest tag.
// `--tags`/`--long`/`--always`/`--dirty` do not widen the read set.
fn describe(args: &[&str]) -> bool {
    let mut rest = args;
    while rest.first().is_some_and(|v| {
        matches!(
            *v,
            "--tags" | "--long" | "--always" | "--dirty" | "--abbrev=0"
        )
    }) {
        rest = &rest[1..];
    }
    match rest {
        [] => true,
        [rev] => revision(rev),
        [rev, "--", paths @ ..] => {
            revision(rev) && !paths.is_empty() && paths.iter().all(|path| name(path))
        }
        _ => false,
    }
}

// `git show REV:path` reads one blob from the object store.  A bare
// `git show` reads a commit; `--stat`/`--oneline` only change the
// report, and `-s` suppresses the patch.  Multiple revisions and
// `--` path filters stay unsupported, as for `diff`.
fn show(args: &[&str]) -> bool {
    let mut rest = args;
    let mut stat = false;
    while rest
        .first()
        .is_some_and(|v| matches!(*v, "-s" | "--stat" | "--oneline"))
    {
        if rest.first() == Some(&"--stat") {
            stat = true;
        }
        rest = &rest[1..];
    }
    if stat && !matches!(rest, [rev] if revision(rev)) {
        // `--stat` with no explicit revision prints HEAD; keep the
        // existing accepted form and reject anything else.
        return matches!(rest, [] | ["HEAD"]);
    }
    match rest {
        [] => true,
        [rev] => {
            revision(rev)
                || rev
                    .split_once(':')
                    .is_some_and(|(rev, path)| revision(rev) && name(path))
        }
        [format, rev] => format_arg(format) && revision(rev),
        _ => false,
    }
}
fn diff(args: &[&str]) -> bool {
    // New summaries compare two explicit revisions or the staged index.
    let [mode, rest @ ..] = args else {
        return true;
    };
    match *mode {
        "--cached" => matches!(rest, ["--name-only", more @ ..] if paths(more)),
        "--stat" | "--shortstat" | "--numstat" | "--name-only" | "--name-status" | "--check"
        | "--dirstat=files,0" => match rest {
            [range, more @ ..] if revision_range(range, "...") => paths(more),
            [a, b, more @ ..] => revision(a) && revision(b) && paths(more),
            _ => false,
        },
        _ => false,
    }
}

pub(super) fn query(args: &[&str]) -> bool {
    match args {
        ["--version"]
        | ["status"]
        | ["status", "--short" | "--porcelain"]
        | ["rev-parse", "--short", "HEAD"]
        | ["rev-parse", "HEAD" | "--show-toplevel"] => true,
        ["ls-files", rest @ ..] => ls_files(rest),
        ["rev-list", "--count", rev, rest @ ..] => {
            (revision(rev) || revision_range(rev, "..")) && paths(rest)
        }
        ["ls-tree", "-r", "--name-only" | "-l", rev, rest @ ..] => revision(rev) && paths(rest),
        ["log", rest @ ..] => log(rest),
        ["diff", rest @ ..] => diff(rest),
        ["grep", rest @ ..] => grep(rest),
        ["describe", rest @ ..] => describe(rest),
        ["show", rest @ ..] => show(rest),
        _ => false,
    }
}
