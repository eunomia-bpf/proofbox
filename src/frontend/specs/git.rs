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
    if name(value) {
        return !value.contains("..")
            && !value.ends_with('.')
            && value
                .split('/')
                .all(|part| !part.starts_with('.') && !part.ends_with(".lock"));
    }
    // A revision may carry `~N` / `^` ancestry suffixes, e.g. `HEAD~1`
    // or `v1.0^`. The base must still be a plain name; the suffix is a
    // nonempty chain of `~` with digits and `^` with optional digits.
    let Some(i) = value.find(['~', '^']) else {
        return false;
    };
    if !revision(&value[..i]) {
        return false;
    }
    let mut rest = &value[i..];
    while !rest.is_empty() {
        let (digits, after) = match rest.strip_prefix('~') {
            Some(r) => {
                let end = r.find(|c: char| !c.is_ascii_digit()).unwrap_or(r.len());
                if end == 0 {
                    return false;
                }
                (&r[..end], &r[end..])
            }
            None => match rest.strip_prefix('^') {
                Some(r) => {
                    let end = r.find(|c: char| !c.is_ascii_digit()).unwrap_or(r.len());
                    (&r[..end], &r[end..])
                }
                None => return false,
            },
        };
        let _ = digits;
        rest = after;
    }
    true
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
    // `--format=<field>` takes one or more space-separated fields; the
    // single-field forms (`--format=%h`) are the same predicate.
    arg == "--oneline"
        || arg.strip_prefix("--format=").is_some_and(|format| {
            !format.is_empty()
                && format
                    .split(' ')
                    .all(|field| matches!(field, "%h" | "%H" | "%cs" | "%s"))
        })
}

// A bare revision after the log flags: `git log -1 HEAD` walks one
// revision, which the checker still reports as a `.git` read. Only
// `HEAD` (with `~`/`^` suffixes) or a hex hash counts as a bare
// revision: a plain word such as `src` is a pathspec, and git would
// only treat it as a revision if a branch happened to carry that name.
fn head_revision(value: &str) -> bool {
    revision(value)
        && (value == "HEAD"
            || value.starts_with("HEAD~")
            || value.starts_with("HEAD^")
            || (value.len() >= 4 && value.bytes().all(|c| c.is_ascii_hexdigit())))
}

fn log_revision(args: &[&str]) -> bool {
    match args {
        [] => true,
        [rev, rest @ ..] if head_revision(rev) => paths(rest),
        _ => false,
    }
}

fn count(arg: &str) -> bool {
    arg.strip_prefix('-').is_some_and(|n| {
        n.bytes().all(|b| b.is_ascii_digit()) && n.parse::<i32>().is_ok_and(|v| v > 0)
    })
}

fn log(args: &[&str]) -> bool {
    // Flags may appear in any order before the revision or paths: one
    // `--reverse`/`--first-parent`/`--merges`/`--no-merges` marker, one
    // count, one format, and one `--stat` (which only changes the
    // per-commit report). A second marker or flag stays opaque, as
    // before; `--follow` needs its `-- path` form.
    let mut rest = args;
    let mut seen = 0u8;
    while let Some(first) = rest.first() {
        let bit = match *first {
            "--reverse" | "--first-parent" | "--merges" | "--no-merges" => 1,
            "--stat" => 2,
            _ if format_arg(first) => 4,
            _ if count(first) => 8,
            _ => break,
        };
        if seen & bit != 0 {
            return false;
        }
        seen |= bit;
        rest = &rest[1..];
    }
    match rest {
        ["--follow", "--", path] => name(path),
        _ if log_revision(rest) => true,
        _ => paths(rest),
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

// `git describe` reports the nearest tag. Git rejects a revision together
// with `--dirty`, and has no path filter.
fn describe(args: &[&str]) -> bool {
    let options = args.iter().take_while(|v| v.starts_with("--")).count();
    let (options, rest) = args.split_at(options);
    options.iter().all(|v| {
        matches!(
            *v,
            "--tags" | "--long" | "--always" | "--dirty" | "--abbrev=0"
        )
    }) && match rest {
        [] => true,
        [rev] => revision(rev) && !options.contains(&"--dirty"),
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
    while rest.first().is_some_and(|v| {
        matches!(
            *v,
            "-s" | "--stat" | "--oneline" | "--name-only" | "--name-status"
        )
    }) {
        if rest.first() == Some(&"--stat") {
            stat = true;
        }
        rest = &rest[1..];
    }
    // `--stat` with no explicit revision prints HEAD; `--name-only` and
    // `--name-status` take a revision the same way. A bare
    // `git show --name-only` stays opaque: it would list every file
    // changed in HEAD, which the checker does not distinguish.
    if stat && !matches!(rest, [rev] if revision(rev)) {
        return rest.is_empty() || matches!(rest, [rev] if revision(rev));
    }
    if rest.is_empty()
        && args
            .iter()
            .any(|v| matches!(*v, "--name-only" | "--name-status"))
    {
        return false;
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
// A summary with no revision compares the working tree with the index,
// with one revision it compares that revision with the working tree, and
// with a two-dot range it compares both endpoints. All read `.git` only.
fn diff_summary(rest: &[&str]) -> bool {
    // Two-revision forms first: a single revision with a trailing
    // revision would otherwise be read as a path filter.
    match rest {
        [] => true,
        [a, b, more @ ..] if revision(a) && revision(b) => paths(more),
        [range, more @ ..] if revision_range(range, "..") => paths(more),
        [range, more @ ..] if revision_range(range, "...") => paths(more),
        [rev, more @ ..] if revision(rev) => paths(more),
        _ => false,
    }
}

fn diff(args: &[&str]) -> bool {
    // A bare revision or range diffs it against the working tree, so
    // `git diff HEAD` and `git diff main..HEAD` are summaries too,
    // without a summary mode.
    if let [rev, rest @ ..] = args {
        if (revision(rev) || revision_range(rev, "..") || revision_range(rev, "...")) && paths(rest)
        {
            return true;
        }
        // Two bare revisions: `git diff A B` (and `git diff A B -- paths`).
        if let [a, b, more @ ..] = args
            && revision(a)
            && revision(b)
            && paths(more)
        {
            return true;
        }
    }
    // New summaries compare two explicit revisions or the staged index.
    let [mode, rest @ ..] = args else {
        return true;
    };
    match *mode {
        "--cached" => {
            // The staged form is a summary of the index: `--name-only`
            // plus the other summary modes, or no mode at all. A single
            // revision would diff the index against a commit, which the
            // checker does not model separately, so it stays opaque.
            match rest {
                [] => true,
                ["--name-only", more @ ..] => paths(more),
                [
                    "--stat" | "--shortstat" | "--numstat" | "--name-status" | "--check"
                    | "--dirstat=files,0",
                    more @ ..,
                ] => paths(more),
                _ => false,
            }
        }
        "--stat" | "--shortstat" | "--numstat" | "--name-only" | "--name-status" | "--check"
        | "--dirstat=files,0" => diff_summary(rest),
        _ => false,
    }
}

// A `--list` / `-l` pattern is a ref-name filter: slash-separated
// components of name characters plus `*` / `?` wildcards. It names
// refs only, never a path, so `..` and leading dots stay refused.
fn pattern(value: &str) -> bool {
    !value.is_empty()
        && value.split('/').all(|part| {
            !part.is_empty()
                && !matches!(part, "." | "..")
                && !part.starts_with('.')
                && part
                    .bytes()
                    .all(|c| c.is_ascii_alphanumeric() || b"_-.*?".contains(&c))
        })
}

// Display flags only. `--contains` / `--points-at` name a revision to
// compare against; `--sort=` names an inert key. A positional is a
// branch pattern only with `--list` (a bare name would create a
// branch) and a revision only with `--merged` / `--no-merged`.
fn branch(args: &[&str]) -> bool {
    const SORT_KEYS: &[&str] = &[
        "-committerdate",
        "committerdate",
        "-authordate",
        "authordate",
        "-creatordate",
        "creatordate",
        "-refname",
        "refname",
    ];
    let mut rest = args;
    let mut list = false;
    let mut merged = false;
    while let Some(first) = rest.first() {
        match *first {
            "--list" | "-l" => list = true,
            "--all" | "-a" | "--remotes" | "-r" | "--remote" | "-v" | "--verbose" => {}
            "--merged" => merged = true,
            "--no-merged" => merged = true,
            "--contains" | "--points-at" => match rest.get(1) {
                Some(rev) if revision(rev) => {
                    rest = &rest[2..];
                    continue;
                }
                _ => return false,
            },
            _ if first
                .strip_prefix("--sort=")
                .is_some_and(|key| SORT_KEYS.contains(&key)) => {}
            _ => break,
        }
        rest = &rest[1..];
    }
    match rest {
        // No positional: all branches, or (with `--merged` / `--no-merged`)
        // those merged into HEAD.
        [] => true,
        [glob] if list && pattern(glob) => true,
        [rev] if merged && revision(rev) => true,
        _ => false,
    }
}

// Tag display only. A positional is a tag pattern only with `-l` /
// `--list` (a bare name would create a tag). `--format` fields are
// drawn from a small inert whitelist, like the log formats.
fn tag_format(arg: &str) -> bool {
    arg.strip_prefix("--format=").is_some_and(|format| {
        !format.is_empty()
            && format.split(' ').all(|field| {
                matches!(
                    field,
                    "%{refname}"
                        | "%{refname:short}"
                        | "%{objectname}"
                        | "%{objecttype}"
                        | "%{*objectname}"
                )
            })
    })
}

fn tag(args: &[&str]) -> bool {
    const SORT_KEYS: &[&str] = &[
        "-creatordate",
        "creatordate",
        "-refname",
        "refname",
        "-taggerdate",
        "taggerdate",
    ];
    let mut rest = args;
    let mut list = false;
    while let Some(first) = rest.first() {
        match *first {
            "-l" | "--list" => list = true,
            "--no-column" => {}
            "--contains" | "--points-at" => match rest.get(1) {
                Some(rev) if revision(rev) => {
                    rest = &rest[2..];
                    continue;
                }
                _ => return false,
            },
            _ if first
                .strip_prefix("--sort=")
                .is_some_and(|key| SORT_KEYS.contains(&key)) => {}
            _ if tag_format(first) => {}
            _ => break,
        }
        rest = &rest[1..];
    }
    match rest {
        [] => true,
        patterns if list && patterns.iter().all(|p| pattern(p)) => true,
        _ => false,
    }
}

// Only the listings and the config lookup. `show` contacts the remote
// by default, and `add` / `remove` / `set-url` / `prune` write.
fn remote(args: &[&str]) -> bool {
    match args {
        [] => true,
        ["-v"] | ["--verbose"] => true,
        ["get-url", remote_name] if name(remote_name) => true,
        ["get-url", "--push", remote_name] if name(remote_name) => true,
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
        // Read-only metadata: `--abbrev-ref` names the current branch,
        // `--git-dir` and `--show-prefix` report paths under the caller's
        // own tree. The checker reports every `git` form as a `.git` read.
        [
            "rev-parse",
            "--abbrev-ref" | "--git-dir" | "--show-prefix",
            "HEAD",
        ] => true,
        ["rev-parse", "--git-dir"] => true,
        ["rev-parse", "--show-prefix"] => true,
        ["branch", rest @ ..] => branch(rest),
        ["tag", rest @ ..] => tag(rest),
        ["remote", rest @ ..] => remote(rest),
        ["log", rest @ ..] => log(rest),
        ["diff", rest @ ..] => diff(rest),
        ["grep", rest @ ..] => grep(rest),
        ["describe", rest @ ..] => describe(rest),
        ["show", rest @ ..] => show(rest),
        _ => false,
    }
}
