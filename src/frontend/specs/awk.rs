use super::lines;

// A leading `-F` separator, attached (`-F,`) or separate (`-F ,`),
// takes exactly one non-whitespace character. The separator text is
// never interpreted; only the program grammar and file reads matter.
fn separator<'a>(args: &'a [&'a str]) -> Option<(&'a str, &'a [&'a str])> {
    match args.first() {
        Some(flag) if flag.len() > 2 && flag.starts_with("-F") => {
            let value = &flag[2..];
            (value.chars().count() == 1 && !value.chars().next().is_some_and(char::is_whitespace))
                .then_some((value, &args[1..]))
        }
        Some(&"-F") => match args.get(1) {
            Some(value)
                if value.chars().count() == 1
                    && !value.chars().next().is_some_and(char::is_whitespace) =>
            {
                Some((value, &args[2..]))
            }
            _ => None,
        },
        _ => None,
    }
}

// Parse a single record action and, for aggregates, one final print.
// One `-F` separator may precede the program; every subsequent word
// after the program is an input.
fn block(source: &str) -> Option<(&str, &str, &str)> {
    let (guard, rest) = source.split_once('{')?;
    let (action, rest) = rest.split_once('}')?;
    Some((guard.trim(), action.trim(), rest.trim()))
}

fn decimal(text: &str) -> bool {
    !text.is_empty() && text.bytes().all(|c| c.is_ascii_digit())
}

fn field(text: &str) -> bool {
    text.strip_prefix('$').is_some_and(decimal)
}

fn above(guard: &str, name: &str) -> bool {
    matches!(guard.split_once('>'), Some((lhs, rhs)) if lhs.trim() == name && decimal(rhs.trim()))
}

fn filter(guard: &str) -> bool {
    matches!(guard, "" | "NF") || above(guard, "NR")
}

fn field_equals(guard: &str) -> bool {
    let Some((lhs, rhs)) = guard.split_once("==") else {
        return false;
    };
    let Some(label) = rhs
        .trim()
        .strip_prefix('"')
        .and_then(|s| s.strip_suffix('"'))
    else {
        return false;
    };
    field(lhs.trim())
        && !label.is_empty()
        && label
            .bytes()
            .all(|c| c.is_ascii_alphanumeric() || c == b'_')
}

fn metrics(values: &str) -> bool {
    let metric = |value: &str| matches!(value.trim(), "NF" | "NR" | "FNR" | "length");
    match values.split_once(',') {
        Some((a, b)) => metric(a) && metric(b),
        None => metric(values),
    }
}

fn print_values(action: &str) -> Option<&str> {
    let ("print", values) = action.split_once(char::is_whitespace)? else {
        return None;
    };
    Some(values.trim())
}

fn print_action(guard: &str, action: &str) -> bool {
    if field_equals(guard) {
        return print_values(action).is_some_and(field);
    }
    if !(filter(guard) || lines::pattern(guard) || above(guard, "length")) {
        return false;
    }
    let Some(values) = print_values(action) else {
        return action == "print";
    };
    // A field can be printed for every record. Metric reports require
    // an explicit selection and one or two complete metric names.
    field(values) || (!guard.is_empty() && metrics(values))
}

fn accumulator(name: &str) -> bool {
    matches!(name, "n" | "count" | "sum" | "total" | "max")
}

fn field_sum(action: &str, result: &str) -> bool {
    let Some((name, value)) = action.split_once("+=") else {
        return false;
    };
    (accumulator(result) || matches!(result, "new" | "old"))
        && name.trim() == result
        && field(value.trim())
}

fn aggregate(guard: &str, action: &str, result: &str) -> bool {
    if let Some((first, second)) = result.split_once(',') {
        let Some((left, right)) = action.split_once(';') else {
            return false;
        };
        let (first, second) = (first.trim(), second.trim());
        return filter(guard)
            && first != second
            && field_sum(left, first)
            && field_sum(right, second);
    }
    if filter(guard) && field_sum(action, result) {
        return true;
    }
    // Use ordinary scalar names only. The update and final print must
    // refer to the same accumulator.
    if !accumulator(result) {
        return false;
    }
    let Some(update) = action.strip_prefix(result).map(str::trim_start) else {
        return false;
    };
    if filter(guard) {
        return update == "++";
    }
    matches!(guard.split_once('>'), Some((lhs, rhs)) if lhs.trim() == "length" && rhs.trim() == result)
        && update
            .strip_prefix('=')
            .is_some_and(|v| v.trim() == "length")
}

fn program(source: &str) -> bool {
    if !source
        .bytes()
        .all(|c| c.is_ascii_graphic() || matches!(c, b' ' | b'\t'))
    {
        return false;
    }
    // Two patterns alone select a range with the default print action.
    if lines::range(source) {
        return true;
    }
    let Some((guard, action, rest)) = block(source) else {
        return false;
    };
    if rest.is_empty() {
        return print_action(guard, action);
    }
    let Some(("END", output, "")) = block(rest) else {
        return false;
    };
    print_values(output).is_some_and(|result| aggregate(guard, action, result))
}

pub(super) fn report(args: &[&str]) -> bool {
    // A `-F` separator may precede the program, but no other option may.
    let args = match separator(args) {
        Some((_, rest)) => rest,
        None if args.first().is_some_and(|a| a.starts_with('-')) => return false,
        None => args,
    };
    matches!(args, [source, paths @ ..] if program(source) &&
        paths.iter().all(|p| !p.is_empty() && !p.starts_with('-') && !p.contains('=')))
}
