use super::lines;

// Parse a single record action and, for aggregates, one final print.
// No options precede the program, so every subsequent word is an input.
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

fn filter(guard: &str) -> bool {
    matches!(guard, "" | "NF")
        || matches!(guard.split_once('>'), Some((lhs, rhs)) if lhs.trim() == "NR" && decimal(rhs.trim()))
}

fn aggregate(guard: &str, action: &str, result: &str) -> bool {
    // Use ordinary scalar names only. The update and final print must
    // refer to the same accumulator.
    if !matches!(result, "n" | "count" | "sum" | "total" | "max") {
        return false;
    }
    let Some(update) = action.strip_prefix(result).map(str::trim_start) else {
        return false;
    };
    if filter(guard) {
        return update == "++" || update.strip_prefix("+=").is_some_and(|v| field(v.trim()));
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
        let mut words = action.split_ascii_whitespace();
        return (filter(guard) || lines::pattern(guard))
            && words.next() == Some("print")
            && words.next().is_none_or(field)
            && words.next().is_none();
    }
    let Some(("END", output, "")) = block(rest) else {
        return false;
    };
    let mut words = output.split_ascii_whitespace();
    words.next() == Some("print")
        && words
            .next()
            .is_some_and(|result| aggregate(guard, action, result))
        && words.next().is_none()
}

pub(super) fn report(args: &[&str]) -> bool {
    matches!(args, [source, paths @ ..] if program(source) &&
        paths.iter().all(|p| !p.is_empty() && !p.starts_with('-') && !p.contains('=')))
}
