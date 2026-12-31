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
    let args = args.strip_prefix(&["--reverse"]).unwrap_or(args);
    let args = match args {
        [limit, rest @ ..] if count(limit) => rest,
        _ => args,
    };
    match args {
        [format, rest @ ..] if format_arg(format) => paths(rest),
        _ => paths(args),
    }
}

fn diff(args: &[&str]) -> bool {
    // New summaries compare two explicit revisions or the staged index.
    let [mode, rest @ ..] = args else {
        return true;
    };
    match *mode {
        "--cached" => matches!(rest, ["--name-only", more @ ..] if paths(more)),
        "--stat" | "--shortstat" | "--numstat" | "--name-only" => match rest {
            [range, more @ ..] if range.contains("...") => range
                .split_once("...")
                .is_some_and(|(a, b)| revision(a) && revision(b) && paths(more)),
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
        | ["rev-parse", "HEAD" | "--show-toplevel"] => true,
        ["ls-files", rest @ ..] => ls_files(rest),
        ["rev-list", "--count", rev, rest @ ..]
        | ["ls-tree", "-r", "--name-only", rev, rest @ ..] => revision(rev) && paths(rest),
        ["log", rest @ ..] => log(rest),
        ["diff", rest @ ..] => diff(rest),
        ["show", "-s", format, "HEAD"] => format_arg(format),
        ["show", "--stat", "--oneline", "HEAD"] => true,
        _ => false,
    }
}
