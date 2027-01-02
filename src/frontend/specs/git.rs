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

// A `git grep` pattern is never interpreted by the frontend or the
// checker: the checker reads only the paths after `--` (or the whole
// working directory when there are none), so regex metacharacters in
// the pattern are harmless.  Only a dash leader is refused, since a
// plain pattern then looks like a flag; `-e` takes it separately.
// A `--` separator may precede paths, as with the other queries.
fn grep_pattern(value: &str) -> bool {
    !value.is_empty() && !value.starts_with('-')
}

// Short flags that only change the report, in any combination: list,
// count, line numbers, fixed strings, case, word match, no filename
// and quiet.  None changes which paths are read.
fn grep_short_flag(value: &str) -> bool {
    value.len() > 1
        && value.starts_with('-')
        && !value.starts_with("--")
        && value
            .bytes()
            .skip(1)
            .all(|c| matches!(c, b'l' | b'c' | b'n' | b'F' | b'i' | b'w' | b'h' | b'q'))
}

fn grep(args: &[&str]) -> bool {
    let mut rest = args;
    // Count, list, line-number, fixed-string, no-filename and quiet
    // forms do not change which paths are read; `-i`/`-w` only affect
    // matching.  Long forms spell the same report choices.
    while rest.first().is_some_and(|v| {
        grep_short_flag(v)
            || matches!(
                *v,
                "--cached"
                    | "--count"
                    | "--files-with-matches"
                    | "--no-filename"
                    | "--quiet"
                    | "--ignore-case"
                    | "--fixed-strings"
                    | "--word-regexp"
            )
    }) {
        rest = &rest[1..];
    }
    let Some(pattern) = rest.first() else {
        return false;
    };
    let rest = match *pattern {
        // `-e` consumes the next word as the pattern, so a dash leader
        // there names no flag or path.
        "-e" => match rest.get(1) {
            Some(value) if !value.is_empty() => &rest[2..],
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

// Does a diff compare only objects in `.git`? With no revision or one,
// Git reads the working tree, which the checker does not report. Git may
// also read the last of two names as a file, unless it is `HEAD` or `--`
// follows.
fn object_diff(args: &[&str]) -> bool {
    match args {
        [range, rest @ ..] if revision_range(range, "..") || revision_range(range, "...") => {
            paths(rest)
        }
        [from, to, rest @ ..] => {
            let is_head = *to == "HEAD" || to.starts_with("HEAD~") || to.starts_with("HEAD^");
            revision(from) && revision(to) && (is_head || !rest.is_empty()) && paths(rest)
        }
        _ => false,
    }
}

fn diff(args: &[&str]) -> bool {
    let (cached, args) = match args {
        ["--cached", rest @ ..] => (true, rest),
        _ => (false, args),
    };
    let args = match args {
        [
            "--stat" | "--shortstat" | "--numstat" | "--name-only" | "--name-status" | "--check"
            | "--dirstat=files,0",
            rest @ ..,
        ] => rest,
        _ => args,
    };
    if cached {
        paths(args)
    } else {
        object_diff(args)
    }
}

// Read-only `git branch` listings. Report flags only change the
// listing; `--merged`/`--no-merged`/`--contains`/`--points-at` take
// a revision, and one trailing pattern filters names. Creation,
// deletion (`-d`, `-D`, `-m`, `-c`) and edit flags stay opaque.
fn branch(args: &[&str]) -> bool {
    let mut rest = args;
    let mut show_current = false;
    while let Some(first) = rest.first() {
        if *first == "--abbrev" {
            let Some(value) = rest.get(1) else {
                return false;
            };
            if !value.bytes().all(|b| b.is_ascii_digit()) || value.is_empty() {
                return false;
            }
            rest = &rest[2..];
            continue;
        }
        if let Some(value) = first.strip_prefix("--abbrev=") {
            if value.is_empty() || !value.bytes().all(|b| b.is_ascii_digit()) {
                return false;
            }
            rest = &rest[1..];
            continue;
        }
        if *first == "--format" {
            let Some(value) = rest.get(1) else {
                return false;
            };
            if value.is_empty() {
                return false;
            }
            rest = &rest[2..];
            continue;
        }
        if first
            .strip_prefix("--format=")
            .is_some_and(|v| !v.is_empty())
        {
            rest = &rest[1..];
            continue;
        }
        if matches!(
            *first,
            "--all" | "--remotes" | "--verbose" | "--list" | "--no-column" | "-q" | "--quiet"
        ) {
            rest = &rest[1..];
            continue;
        }
        if matches!(*first, "--merged" | "--no-merged") {
            // The revision is optional (HEAD by default); a glob
            // pattern after it is not a revision.
            rest = &rest[1..];
            if rest.first().is_some_and(|value| revision(value)) {
                rest = &rest[1..];
            }
            continue;
        }
        if matches!(*first, "--contains" | "--points-at") {
            let Some(value) = rest.get(1) else {
                return false;
            };
            if !revision(value) {
                return false;
            }
            rest = &rest[2..];
            continue;
        }
        if *first == "--show-current" {
            show_current = true;
            rest = &rest[1..];
            continue;
        }
        if first.starts_with('-')
            && !first.starts_with("--")
            && first.len() > 1
            && first[1..]
                .chars()
                .all(|c| matches!(c, 'a' | 'r' | 'v' | 'l' | 'q'))
        {
            rest = &rest[1..];
            continue;
        }
        break;
    }
    if show_current {
        return rest.is_empty();
    }
    match rest {
        [] => true,
        // A bare word creates a branch when it names none, so a
        // trailing pattern must be a glob filter.
        [pattern] => {
            !pattern.is_empty()
                && !pattern.starts_with('-')
                && (pattern.contains('*') || pattern.contains('?'))
        }
        _ => false,
    }
}

// Read-only `git tag` listings. `-l`/`--list` with an optional
// pattern, report-only `--sort`/`--format`, and the revision-taking
// `--contains`/`--merged`/`--points-at` filters. Creation (`-a`,
// `-s`, `-m`, `-F`, `-f`, `--edit`) and deletion (`-d`, `--delete`)
// stay opaque.
fn tag(args: &[&str]) -> bool {
    let mut rest = args;
    while let Some(first) = rest.first() {
        if *first == "--sort" || *first == "--format" {
            let Some(value) = rest.get(1) else {
                return false;
            };
            if value.is_empty() {
                return false;
            }
            rest = &rest[2..];
            continue;
        }
        if first.strip_prefix("--sort=").is_some_and(|v| !v.is_empty())
            || first
                .strip_prefix("--format=")
                .is_some_and(|v| !v.is_empty())
        {
            rest = &rest[1..];
            continue;
        }
        if matches!(*first, "--contains" | "--merged" | "--points-at") {
            let Some(value) = rest.get(1) else {
                return false;
            };
            if !revision(value) {
                return false;
            }
            rest = &rest[2..];
            continue;
        }
        if *first == "--list" {
            // `--list` takes one pattern; accept it here so a bare
            // trailing word is not mistaken for a created tag.
            let Some(pattern) = rest.get(1) else {
                return true;
            };
            if pattern.is_empty() || pattern.starts_with('-') {
                return false;
            }
            return rest.len() == 2;
        }
        if first.starts_with('-')
            && !first.starts_with("--")
            && first.len() > 1
            && first[1..]
                .chars()
                .all(|c| matches!(c, 'l' | 'n') || c.is_ascii_digit())
        {
            // `-n` takes an attached count (`-n5`); a bare `-n` is
            // allowed only as the whole flag, taking no separate value.
            let flags = &first[1..];
            if flags.starts_with(|c: char| c.is_ascii_digit()) {
                return false;
            }
            if flags.starts_with('n') && flags.len() > 1 {
                if !flags[1..].bytes().all(|b| b.is_ascii_digit()) {
                    return false;
                }
                // Attached `-n5` is the whole flag; a separate
                // value is taken only by the bare `-n` form.
                rest = &rest[1..];
                continue;
            }
            // `-l` takes one optional pattern, like `--list`.
            if flags == "l" {
                let Some(pattern) = rest.get(1) else {
                    rest = &rest[1..];
                    continue;
                };
                if pattern.is_empty() || pattern.starts_with('-') {
                    return false;
                }
                return rest.len() == 2;
            }
            rest = &rest[1..];
            continue;
        }
        break;
    }
    match rest {
        [] => true,
        // A bare word creates a tag, so a trailing pattern must be
        // a glob filter; `-l`/`--list` patterns are handled above.
        [pattern] => {
            !pattern.is_empty()
                && !pattern.starts_with('-')
                && (pattern.contains('*') || pattern.contains('?'))
        }
        _ => false,
    }
}

// Read-only `git remote` queries: bare listing, `show` of one named
// remote, and `get-url`. Add, remove, rename, prune, set-url and
// update write the configuration and stay opaque.
fn remote(args: &[&str]) -> bool {
    match args {
        [] | ["-v"] | ["--verbose"] => true,
        ["show"] => true,
        ["show", remote] if name(remote) => true,
        ["show", "-t" | "--tags" | "-n" | "--no-fetch", rest @ ..] => remote_show_tail(rest),
        ["get-url", remote] if name(remote) => true,
        ["get-url", "--push" | "--all", remote] if name(remote) => true,
        _ => false,
    }
}

fn remote_show_tail(args: &[&str]) -> bool {
    match args {
        [] => true,
        [remote] if name(remote) => true,
        ["-t" | "--tags" | "-n" | "--no-fetch", rest @ ..] => remote_show_tail(rest),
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
        ["log", rest @ ..] => log(rest),
        ["branch", rest @ ..] => branch(rest),
        ["tag", rest @ ..] => tag(rest),
        ["remote", rest @ ..] => remote(rest),
        ["diff", rest @ ..] => diff(rest),
        ["grep", rest @ ..] => grep(rest),
        ["describe", rest @ ..] => describe(rest),
        ["show", rest @ ..] => show(rest),
        _ => false,
    }
}
