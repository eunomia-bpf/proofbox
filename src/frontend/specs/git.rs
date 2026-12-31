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
        ["status"]
        | ["status", "--short" | "--porcelain"]
        | ["ls-files"]
        | ["rev-parse", "HEAD" | "--show-toplevel"] => true,
        ["log", rest @ ..] => log(rest),
        ["diff", rest @ ..] => diff(rest),
        ["show", "-s", format, "HEAD"] => format_arg(format),
        ["show", "--stat", "--oneline", "HEAD"] => true,
        _ => false,
    }
}
