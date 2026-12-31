// A common subset of sed and awk patterns. Check the entire address,
// including both delimiters. Never split a script at the first match.
fn text(s: &str) -> bool {
    s.chars()
        .all(|c| c.is_ascii_alphanumeric() || " _-:=".contains(c))
}

pub(super) fn pattern(address: &str) -> bool {
    let Some(body) = address.strip_prefix('/').and_then(|s| s.strip_suffix('/')) else {
        return false;
    };
    if body == "^$" {
        return true;
    }
    let body = body.strip_prefix('^').unwrap_or(body);
    let body = body.strip_suffix('$').unwrap_or(body);
    // A closing brace can mark the end of a declaration. Escaped
    // brackets delimit a literal section name, never a character class.
    let body = body
        .strip_prefix(r"\[")
        .and_then(|s| s.strip_suffix(r"\]"))
        .unwrap_or(body);
    // Heading markers belong to the address, not the substitution grammar.
    !body.is_empty() && (body == "}" || text(body.trim_start_matches('#')))
}

pub(super) fn range(addresses: &str) -> bool {
    matches!(addresses.split_once(','), Some((a, b)) if pattern(a) && pattern(b))
}

fn line_number(s: &str) -> bool {
    matches!(s.as_bytes().first(), Some(b'1'..=b'9')) && s.parse::<u64>().is_ok()
}

fn print_address(addresses: &str) -> bool {
    line_number(addresses)
        || pattern(addresses)
        || range(addresses)
        || matches!(addresses.split_once(','), Some((a, b)) if line_number(a) && line_number(b))
}

fn search(from: &str) -> bool {
    // An anchored search can skip leading spaces before a literal prefix.
    let needle = match from.strip_prefix('^') {
        Some(prefix) => prefix.strip_prefix(" *").unwrap_or(prefix),
        None => from,
    };
    !needle.is_empty() && text(needle)
}

pub(super) fn sed_script(code: &str) -> bool {
    if matches!(code, "p" | "d" | "1d") || code.strip_suffix('p').is_some_and(print_address) {
        return true;
    }
    // Keep all remaining text in the flag field so extra commands fail.
    let Some(subst) = code.strip_prefix("s/") else {
        return false;
    };
    let mut parts = subst.splitn(3, '/');
    matches!(
        (parts.next(), parts.next(), parts.next()),
        (Some(from), Some(to), Some("" | "g")) if search(from) && text(to)
    )
}
