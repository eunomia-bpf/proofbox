use super::sh_parse::Word;
use anyhow::{Result, bail, ensure};
use std::iter::Peekable;
use std::str::Chars;

#[derive(Clone, Debug, PartialEq)]
pub enum Token {
    Word(Word),
    Op(&'static str),
    /// The raw inner text of a `(( ... ))` arithmetic command or
    /// C-style `for` header. The lexer rejects quotes, expansions,
    /// command substitution and unbalanced parentheses; the parser
    /// splits and validates each clause.
    Arith(String),
}

pub fn identifier(s: &str) -> bool {
    s.starts_with(|c: char| c.is_ascii_alphabetic() || c == '_')
        && s.chars().all(|c| c.is_ascii_alphanumeric() || c == '_')
}

fn flush(lit: &mut String, parts: &mut Vec<Word>) {
    if !lit.is_empty() {
        parts.push(Word::Lit(std::mem::take(lit)));
    }
}

/// Fold a constant integer arithmetic expansion `$(( … ))` to a
/// decimal literal. Pure integer operators fold with bash's
/// precedence, loosest first: the conditional `?:`, `||`, `&&`,
/// `|`, `^`, `&`, comparisons, shifts, `+ -`, `* / %`, and
/// right-associative `**`, with unary `+ - ~ !` binding tighter
/// than `**`. Division and modulo truncate toward zero, shifts
/// mask the count by 64, and comparisons and `&&`/`||` yield 1 or
/// 0, as in bash. Literals may be decimal, leading-zero octal,
/// `0x` hex, or `base#digits` with a base of 2..=64.
///
/// A variable, assignment, `++`/`--`, a zero divisor, a negative
/// exponent, a digit invalid for its base, or an intermediate
/// value outside the signed 64-bit range is opaque: bash wraps
/// or errors on those, so the fold must be exactly the value
/// bash computes, never a guess.
///
/// Skip whitespace between arithmetic tokens. Bash allows spaces,
/// tabs and newlines anywhere inside `$(( … ))`.
fn skip_ws(chars: &mut Peekable<Chars<'_>>) {
    while chars
        .next_if(|c| *c == ' ' || *c == '\t' || *c == '\n')
        .is_some()
    {}
}

fn arithmetic(chars: &mut Peekable<Chars<'_>>) -> Result<Word> {
    let value = parse_conditional(chars)?;
    // The closing `))` is the terminator; a lone `)` stays a
    // closing parenthesis error for the caller, which reports
    // `unsupported expansion` on the leftover character.
    skip_ws(chars);
    ensure!(chars.next_if_eq(&')').is_some(), "unsupported expansion");
    // The two closing parentheses must touch, as in bash: a space
    // between them is not part of the expansion.
    ensure!(chars.next_if_eq(&')').is_some(), "unsupported expansion");
    Ok(Word::Lit(value.to_string()))
}

fn parse_conditional(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let cond = parse_or(chars)?;
    skip_ws(chars);
    if chars.next_if_eq(&'?').is_none() {
        return Ok(cond);
    }
    // The middle expression may itself be a conditional; the
    // `:` is matched by the first conditional level that owns it.
    let then_value = parse_conditional(chars)?;
    skip_ws(chars);
    ensure!(chars.next_if_eq(&':').is_some(), "unsupported expansion");
    let else_value = parse_conditional(chars)?;
    Ok(if cond != 0 { then_value } else { else_value })
}

fn parse_or(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_and(chars)?;
    loop {
        skip_ws(chars);
        if !take_pair(chars, "||") {
            return Ok(value);
        }
        let rhs = parse_and(chars)?;
        value = if value != 0 || rhs != 0 { 1 } else { 0 };
    }
}

fn parse_and(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_bit_or(chars)?;
    loop {
        skip_ws(chars);
        if !take_pair(chars, "&&") {
            return Ok(value);
        }
        let rhs = parse_bit_or(chars)?;
        value = if value != 0 && rhs != 0 { 1 } else { 0 };
    }
}

fn parse_compare(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_shift(chars)?;
    loop {
        skip_ws(chars);
        let op = ["<=", ">=", "==", "!=", "<", ">"]
            .into_iter()
            .find(|op| take_pair(chars, op));
        let Some(op) = op else { return Ok(value) };
        let rhs = parse_shift(chars)?;
        value = match op {
            "<" => i64::from(value < rhs),
            "<=" => i64::from(value <= rhs),
            ">" => i64::from(value > rhs),
            ">=" => i64::from(value >= rhs),
            "==" => i64::from(value == rhs),
            _ => i64::from(value != rhs),
        };
    }
}

fn parse_bit_or(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_bit_xor(chars)?;
    loop {
        skip_ws(chars);
        if chars.peek() != Some(&'|') || chars.clone().nth(1) == Some('|') {
            return Ok(value);
        }
        chars.next();
        value |= parse_bit_xor(chars)?;
    }
}

fn parse_bit_xor(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_bit_and(chars)?;
    loop {
        skip_ws(chars);
        if chars.peek() != Some(&'^') {
            return Ok(value);
        }
        chars.next();
        value ^= parse_bit_and(chars)?;
    }
}

fn parse_bit_and(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_compare(chars)?;
    loop {
        skip_ws(chars);
        if chars.peek() != Some(&'&') || chars.clone().nth(1) == Some('&') {
            return Ok(value);
        }
        chars.next();
        value &= parse_compare(chars)?;
    }
}

fn parse_shift(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_add(chars)?;
    loop {
        skip_ws(chars);
        let op = if take_pair(chars, "<<") {
            Some(true)
        } else if take_pair(chars, ">>") {
            Some(false)
        } else {
            None
        };
        let Some(left) = op else { return Ok(value) };
        // Bash masks the shift count by 64. The count must still
        // be a value the fold can compute exactly.
        let count = parse_add(chars)?.rem_euclid(64);
        value = if left {
            value
                .checked_shl(count as u32)
                .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))?
        } else {
            value >> count
        };
    }
}

fn parse_add(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_mul(chars)?;
    loop {
        skip_ws(chars);
        match chars.next_if(|c| *c == '+' || *c == '-') {
            Some('+') => {
                value = value
                    .checked_add(parse_mul(chars)?)
                    .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))?
            }
            Some('-') => {
                value = value
                    .checked_sub(parse_mul(chars)?)
                    .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))?
            }
            _ => break,
        }
    }
    Ok(value)
}

fn parse_mul(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_power(chars)?;
    loop {
        skip_ws(chars);
        match chars.next_if(|c| *c == '*' || *c == '/' || *c == '%') {
            Some('*') => {
                value = value
                    .checked_mul(parse_power(chars)?)
                    .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))?
            }
            Some('/') => {
                let divisor = parse_power(chars)?;
                ensure!(divisor != 0, "unsupported expansion");
                value = value
                    .checked_div(divisor)
                    .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))?;
            }
            Some('%') => {
                let divisor = parse_power(chars)?;
                ensure!(divisor != 0, "unsupported expansion");
                value = value
                    .checked_rem(divisor)
                    .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))?;
            }
            _ => break,
        }
    }
    Ok(value)
}

/// Right-associative exponentiation. Unary operators bind tighter
/// than `**` in bash, so the base is a unary expression and the
/// exponent is another power expression.
fn parse_power(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let base = parse_unary(chars)?;
    skip_ws(chars);
    if !take_pair(chars, "**") {
        return Ok(base);
    }
    let exponent = parse_power(chars)?;
    ensure!(exponent >= 0, "unsupported expansion");
    // `checked_pow` rejects an exponent that does not fit in `u32`
    // and any overflow; bash errors on a negative exponent and
    // wraps on overflow, so both stay opaque.
    base.checked_pow(exponent as u32)
        .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))
}

fn parse_unary(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    skip_ws(chars);
    match chars.next() {
        Some('+') => parse_unary(chars),
        Some('-') => parse_unary(chars).and_then(|value| {
            value
                .checked_neg()
                .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))
        }),
        Some('~') => Ok(!parse_unary(chars)?),
        Some('!') => Ok(i64::from(parse_unary(chars)? == 0)),
        Some('(') => {
            let value = parse_conditional(chars)?;
            skip_ws(chars);
            ensure!(chars.next_if_eq(&')').is_some(), "unsupported expansion");
            Ok(value)
        }
        Some(c) if c.is_ascii_digit() => parse_number(chars, c),
        _ => bail!("unsupported expansion"),
    }
}

/// Read a numeric literal whose first digit was already consumed.
/// A leading `0` is octal unless followed by `x` (hex) or `#`
/// (base); `base#digits` uses the digit alphabet `0-9a-zA-Z@_`,
/// with `@` and `_` the values 62 and 63.
fn parse_number(chars: &mut Peekable<Chars<'_>>, first: char) -> Result<i64> {
    let mut digits = String::from(first);
    while let Some(d) = chars.next_if(|c| c.is_ascii_digit()) {
        digits.push(d);
    }
    if chars.peek() == Some(&'#') {
        // `base#digits`: the digits before `#` are the base.
        let base: i64 = digits
            .parse()
            .map_err(|_| anyhow::anyhow!("unsupported expansion"))?;
        ensure!((2..=64).contains(&base), "unsupported expansion");
        chars.next();
        let mut value: i64 = 0;
        let mut any = false;
        while let Some(&d) = chars.peek() {
            let digit = match d {
                '@' => 62,
                '_' => 63,
                c if c.is_ascii_digit() => c as i64 - '0' as i64,
                c if c.is_ascii_lowercase() => c as i64 - 'a' as i64 + 10,
                c if c.is_ascii_uppercase() => c as i64 - 'A' as i64 + 10,
                _ => break,
            };
            ensure!(digit < base, "unsupported expansion");
            chars.next();
            any = true;
            value = value
                .checked_mul(base)
                .and_then(|v| v.checked_add(digit))
                .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))?;
        }
        ensure!(any, "unsupported expansion");
        return Ok(value);
    }
    if digits == "0" && matches!(chars.peek(), Some('x') | Some('X')) {
        chars.next();
        let mut value: i64 = 0;
        let mut any = false;
        while let Some(&d) = chars.peek() {
            let Some(digit) = d.to_digit(16) else { break };
            chars.next();
            any = true;
            value = value
                .checked_mul(16)
                .and_then(|v| v.checked_add(digit as i64))
                .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))?;
        }
        // A bare `0x` is zero in bash; a non-hex digit after it
        // (`0xG`) is an error there, so it stays opaque.
        ensure!(
            any || chars.peek().is_none_or(|c| !c.is_ascii_alphanumeric()),
            "unsupported expansion"
        );
        return Ok(value);
    }
    let radix = if digits.len() > 1 && digits.starts_with('0') {
        8
    } else {
        10
    };
    let mut value: i64 = 0;
    for d in digits.bytes() {
        let digit = (d - b'0') as i64;
        ensure!(digit < radix, "unsupported expansion");
        value = value
            .checked_mul(radix)
            .and_then(|v| v.checked_add(digit))
            .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))?;
    }
    Ok(value)
}

/// Consume `pair` if it appears next, without consuming a single
/// character of a longer operator.
fn take_pair(chars: &mut Peekable<Chars<'_>>, pair: &str) -> bool {
    let mut probe = chars.clone();
    for want in pair.chars() {
        if probe.next() != Some(want) {
            return false;
        }
    }
    *chars = probe;
    true
}

fn variable(chars: &mut Peekable<Chars<'_>>) -> Result<Word> {
    if chars.next_if_eq(&'(').is_some() {
        // `$((` opens an arithmetic expansion, not a command
        // substitution: `$(` followed by anything else is opaque.
        ensure!(chars.next_if_eq(&'(').is_some(), "unsupported expansion");
        return arithmetic(chars);
    }
    if chars.next_if_eq(&'{').is_none() {
        let mut name = String::new();
        while let Some(c) = chars.next_if(|c| c.is_ascii_alphanumeric() || *c == '_') {
            name.push(c);
        }
        // A single digit is a positional parameter (`$1`, `$0`). The
        // function expansion in `sh_parse` substitutes it; elsewhere
        // it stays opaque because no binding is known for it.
        if name.len() == 1 && name.as_bytes()[0].is_ascii_digit() {
            return Ok(Word::Var(name));
        }
        ensure!(identifier(&name), "unsupported expansion");
        return Ok(Word::Var(name));
    }
    if chars.next_if_eq(&'#').is_some() {
        // `${#name}`: the length of the value, in bytes.
        let mut name = String::new();
        while let Some(c) = chars.next_if(|c| c.is_ascii_alphanumeric() || *c == '_') {
            name.push(c);
        }
        ensure!(identifier(&name), "unsupported expansion");
        ensure!(chars.next() == Some('}'), "unsupported expansion");
        return Ok(Word::Length { name });
    }
    let mut name = String::new();
    while let Some(c) = chars.next_if(|c| c.is_ascii_alphanumeric() || *c == '_') {
        name.push(c);
    }
    if name.len() == 1 && name.as_bytes()[0].is_ascii_digit() {
        ensure!(chars.next() == Some('}'), "unsupported expansion");
        return Ok(Word::Var(name));
    }
    ensure!(identifier(&name), "unsupported expansion");
    if chars.next_if_eq(&'}').is_some() {
        return Ok(Word::Var(name));
    }
    if let Some('#') = chars.peek() {
        // A prefix trim: `${name#pat}` or `${name##pat}`. The
        // pattern is a literal word only; a glob pattern has many
        // match lengths and stays unsupported.
        chars.next();
        let longest = chars.next_if_eq(&'#').is_some();
        return trim(chars, name, true, longest);
    }
    if let Some('%') = chars.peek() {
        chars.next();
        let longest = chars.next_if_eq(&'%').is_some();
        return trim(chars, name, false, longest);
    }
    if let Some('^' | ',') = chars.peek() {
        // A case conversion: `${name^^}`, `${name^}`, `${name,,}`
        // or `${name,}`. The doubled form converts every
        // character, the single form only the first.
        let upper = chars.next() == Some('^');
        let all = chars.next_if_eq(&if upper { '^' } else { ',' }).is_some();
        ensure!(chars.next() == Some('}'), "unsupported expansion");
        return Ok(Word::Case { name, upper, all });
    }
    if matches!(chars.peek(), Some(':')) && is_substring(chars) {
        // A substring: `${name:offset}` or `${name:offset:length}`,
        // with integer-literal bounds only. A `:` followed by
        // `-` or `+` and a word is a default or alternate form,
        // handled below.
        return substring(chars, name);
    }
    // Parameter expansion with a default or alternate word:
    // `${name:-word}`, `${name-word}`, `${name:+word}` and
    // `${name+word}`. The replacement word is parsed with the same
    // word rules, so nested expansions keep their structure.
    let colon = chars.next_if_eq(&':').is_some();
    let use_default = match chars.next_if(|c| *c == '-' || *c == '+') {
        Some('-') => true,
        Some('+') => false,
        _ => bail!("unsupported expansion"),
    };
    let replacement = word_inner(chars, true)?;
    ensure!(chars.next() == Some('}'), "unsupported expansion");
    Ok(Word::Default {
        name,
        use_default,
        colon,
        replacement: Box::new(replacement),
    })
}

/// Parse the pattern of a `${name#pat}` or `${name%pat}` trim up
/// to the closing brace. Only a literal pattern is accepted: the
/// same `word_inner` rules as a default replacement, but any
/// expansion, glob or concatenation keeps the word opaque.
fn trim(
    chars: &mut Peekable<Chars<'_>>,
    name: String,
    prefix: bool,
    longest: bool,
) -> Result<Word> {
    let pattern = word_inner(chars, true)?;
    ensure!(chars.next() == Some('}'), "unsupported expansion");
    match pattern {
        Word::Lit(text) if !text.is_empty() => Ok(Word::Trim {
            name,
            prefix,
            longest,
            pattern: text,
        }),
        _ => bail!("unsupported expansion"),
    }
}

/// Is this `:` a substring colon? A `:` followed by `-` or `+`
/// and a word is a default or alternate form, never a substring,
/// so a negative offset needs the space bash itself requires:
/// `${name: -2}`. Otherwise the next character must be a digit.
fn is_substring(chars: &Peekable<Chars<'_>>) -> bool {
    let mut rest = chars.clone();
    if rest.next() != Some(':') {
        return false;
    }
    match rest.next() {
        Some(' ') => matches!(rest.next(), Some(c) if c == '-' || c == '+' || c.is_ascii_digit()),
        Some(c) => c.is_ascii_digit(),
        None => false,
    }
}

/// Read one integer-literal bound of a substring, with an optional
/// leading sign and an optional leading space. A negative bound
/// without the space is taken from the next sign instead, so it
/// must be preceded by the space; otherwise the colon form is
/// ambiguous with a default and stays opaque.
fn substring_int(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let _ = chars.next_if_eq(&' ');
    let sign = if chars.next_if_eq(&'-').is_some() {
        -1
    } else {
        let _ = chars.next_if_eq(&'+');
        1
    };
    let mut digits = String::new();
    while let Some(c) = chars.next_if(|c| c.is_ascii_digit()) {
        digits.push(c);
    }
    ensure!(!digits.is_empty(), "unsupported expansion");
    let value: i64 = digits
        .parse()
        .map_err(|_| anyhow::anyhow!("unsupported expansion"))?;
    Ok(sign * value)
}

/// Parse a `${name:offset[:length]}` substring. Both bounds are
/// integer literals; an arithmetic expression stays opaque.
fn substring(chars: &mut Peekable<Chars<'_>>, name: String) -> Result<Word> {
    ensure!(chars.next() == Some(':'), "unsupported expansion");
    let offset = substring_int(chars)?;
    let length = if chars.next_if_eq(&':').is_some() {
        Some(substring_int(chars)?)
    } else {
        None
    };
    ensure!(chars.next() == Some('}'), "unsupported expansion");
    Ok(Word::Sub {
        name,
        offset,
        length,
    })
}

fn word(chars: &mut Peekable<Chars<'_>>) -> Result<Word> {
    word_inner(chars, false)
}

/// Lex one word. When `in_default` is set, an unquoted `}` ends the
/// word without being consumed, so a `${name:-word}` replacement
/// stops at its closing brace.
fn word_inner(chars: &mut Peekable<Chars<'_>>, in_default: bool) -> Result<Word> {
    let mut lit = String::new();
    let mut parts = Vec::new();
    let mut quote = None;
    let mut saw_glob = false;
    while let Some(&c) = chars.peek() {
        if quote.is_none() && " \t\n;|&<>".contains(c) {
            break;
        }
        // `)` closes a `case` pattern list, except when it closes a
        // folded `name()` function header.
        if quote.is_none()
            && c == ')'
            && !(parts.is_empty()
                && lit.ends_with('(')
                && lit[..lit.len() - 1]
                    .chars()
                    .all(|c| c.is_ascii_alphanumeric() || c == '_'))
        {
            break;
        }
        if in_default && quote.is_none() && c == '}' {
            break;
        }
        chars.next();
        match (quote, c) {
            (Some(q), _) if q == c => quote = None,
            (None, '\'' | '"') => quote = Some(c),
            (Some('\''), _) => lit.push(c),
            (_, '$') => {
                flush(&mut lit, &mut parts);
                parts.push(variable(chars)?);
            }
            (_, '`') => bail!("command substitution"),
            (_, '\\') => {
                let escaped = chars
                    .next()
                    .ok_or_else(|| anyhow::anyhow!("unfinished escape"))?;
                ensure!(escaped != '\n', "line continuation");
                if quote.is_some() && !"\\\"$`".contains(escaped) {
                    lit.push('\\');
                }
                lit.push(escaped);
            }
            // `)` closes a `case` pattern list; the peek check above
            // stops before it, so it never reaches this match.
            // `*` and `?` are glob characters in ordinary words, but
            // they are the only pattern syntax a `case` arm accepts
            // here. The lexer flags them so the parser rejects them
            // outside a `case` pattern list.
            (None, '*' | '?') => {
                saw_glob = true;
                lit.push(c);
            }
            // `~` and `^` are literal mid-word, as in `HEAD~1` and `v1^`.
            // Bash expands `~` at the start of a word and in an argument
            // that looks like an assignment, such as `a=~/f`.
            (None, '~' | '^')
                if parts.is_empty() && (lit.is_empty() || lit.ends_with(['=', ':'])) =>
            {
                bail!("unsupported shell metacharacter")
            }
            // `()` after a bare identifier is a function-definition
            // header; the parser decides from the token stream. `()`
            // anywhere else is a metacharacter, as before.
            (None, '(')
                if parts.is_empty()
                    && !lit.is_empty()
                    && lit.chars().all(|c| c.is_ascii_alphanumeric() || c == '_') =>
            {
                lit.push(c);
            }
            (None, ')') if parts.is_empty() && lit.ends_with('(') => {
                lit.push(c);
            }
            (None, _) if !c.is_ascii_alphanumeric() && !"_./,:@%+=-~^".contains(c) => {
                bail!("unsupported shell metacharacter")
            }
            _ => lit.push(c),
        }
    }
    ensure!(quote.is_none(), "unterminated quote");
    if parts.is_empty() {
        ensure!(
            !matches!(chars.peek(), Some('<' | '>'))
                || lit.is_empty()
                || !lit.bytes().all(|c| c.is_ascii_digit()),
            "descriptor redirection"
        );
        return if saw_glob {
            Ok(Word::Glob(lit))
        } else {
            Ok(Word::Lit(lit))
        };
    }
    flush(&mut lit, &mut parts);
    if parts.len() == 1 {
        let part = parts.remove(0);
        return if saw_glob {
            match part {
                Word::Lit(s) => Ok(Word::Glob(s)),
                Word::Default { .. } => bail!("unsupported expansion"),
                other => Ok(other),
            }
        } else {
            Ok(part)
        };
    }
    if saw_glob {
        ensure!(
            !parts.iter().any(|p| matches!(p, Word::Default { .. })),
            "unsupported expansion"
        );
        Ok(Word::Glob(
            parts
                .iter()
                .map(|p| match p {
                    Word::Lit(s) => s.clone(),
                    Word::Glob(s) => s.clone(),
                    _ => String::new(),
                })
                .collect::<Vec<_>>()
                .join(""),
        ))
    } else {
        Ok(Word::Concat(parts))
    }
}

/// Read a stderr redirection at the start of a token. The `2` is a descriptor
/// only when it is unquoted and touches the operator, so this is decided here:
/// the parser no longer sees quotes or spaces.
fn stderr_operator(chars: &mut Peekable<Chars<'_>>) -> Result<Option<&'static str>> {
    let mut rest = chars.clone();
    if rest.next() != Some('2') || rest.next() != Some('>') {
        return Ok(None);
    }
    let op = if rest.next_if_eq(&'>').is_some() {
        "2>>"
    } else if rest.next_if_eq(&'&').is_some() {
        ensure!(
            rest.next() == Some('1') && rest.peek().is_none_or(|c| " \t\n;|&".contains(*c)),
            "descriptor redirection"
        );
        "2>&1"
    } else {
        "2>"
    };
    *chars = rest;
    Ok(Some(op))
}

pub fn lex(source: &str) -> Result<Vec<Token>> {
    ensure!(
        source.len() <= 65536 && !source.contains('\0'),
        "invalid shell source"
    );
    let mut chars = source.chars().peekable();
    let mut tokens = Vec::new();
    let mut operators = 0;
    while let Some(&c) = chars.peek() {
        ensure!(tokens.len() < 512 && operators < 32, "shell plan too large");
        if c == ' ' || c == '\t' {
            chars.next();
            continue;
        }
        if let Some(op) = stderr_operator(&mut chars)? {
            tokens.push(Token::Op(op));
            operators += 1;
            continue;
        }
        // `[`, `]` and `!` are literal as whole words. Within a word they can
        // form a pattern that the shell expands, such as `[s]ecret`.
        let mut rest = chars.clone();
        if "[]!".contains(c)
            && rest.next().is_some()
            && rest.peek().is_none_or(|c| " \t\n;|&<>".contains(*c))
        {
            chars = rest;
            tokens.push(Token::Word(Word::Lit(c.to_string())));
            continue;
        }
        // `(( ... ))` arithmetic: capture the raw expression so the
        // parser can desugar it without giving the checker a command
        // to model. Nested parentheses are tracked so a `))` inside
        // them does not end the command early.
        if c == '(' {
            let mut peek = chars.clone();
            peek.next();
            if peek.next_if_eq(&'(').is_some() {
                chars.next();
                chars.next();
                let mut depth: i32 = 0;
                let mut expr = String::new();
                let mut closed = false;
                while let Some(&ch) = chars.peek() {
                    let mut pair = chars.clone();
                    if depth == 0
                        && pair.next_if_eq(&')').is_some()
                        && pair.next_if_eq(&')').is_some()
                    {
                        chars.next();
                        chars.next();
                        closed = true;
                        break;
                    }
                    match ch {
                        '(' => depth += 1,
                        ')' => {
                            if depth == 0 {
                                bail!("unterminated arithmetic");
                            }
                            depth -= 1;
                        }
                        '"' | '\'' | '$' | '`' | '\\' | '\n' => {
                            bail!("unsupported arithmetic");
                        }
                        _ => {}
                    }
                    expr.push(ch);
                    chars.next();
                }
                ensure!(
                    closed && depth == 0 && !expr.trim().is_empty(),
                    "unsupported arithmetic"
                );
                tokens.push(Token::Arith(expr));
                operators += 1;
                continue;
            }
        }
        if c == ')' || c == '(' {
            chars.next();
            tokens.push(Token::Op(if c == ')' { ")" } else { "(" }));
            operators += 1;
            continue;
        }
        // `{` and `}` are reserved words only as whole tokens, so they
        // become operators only when a delimiter follows. A brace
        // inside a word keeps its previous handling.
        if (c == '{' || c == '}')
            && chars
                .clone()
                .next()
                .is_none_or(|d| " \t\n;|&<>(){}".contains(d))
        {
            chars.next();
            tokens.push(Token::Op(if c == '{' { "{" } else { "}" }));
            operators += 1;
            continue;
        }
        if !"\n;|&<>".contains(c) {
            tokens.push(Token::Word(word(&mut chars)?));
            continue;
        }
        chars.next();
        let op = match c {
            // `<<<` is a herestring: it feeds one word plus a newline on
            // stdin. A fourth `<` has no meaning here, so it stays opaque.
            '<' if chars.next_if_eq(&'<').is_some() => {
                if chars.next_if_eq(&'<').is_some() {
                    "herestring"
                } else {
                    bail!("unsupported shell metacharacter")
                }
            }
            '\n' if tokens.is_empty() || matches!(tokens.last(), Some(Token::Op(";"))) => continue,
            ';' => {
                if chars.next_if_eq(&';').is_some() {
                    if chars.next_if_eq(&'&').is_some() {
                        ";;&"
                    } else {
                        ";;"
                    }
                } else if chars.next_if_eq(&'&').is_some() {
                    ";&"
                } else {
                    ";"
                }
            }
            '\n' => ";",
            '&' if chars.next_if_eq(&'&').is_some() => "&&",
            '|' if chars.next_if_eq(&'|').is_some() => "||",
            '|' => "|",
            '>' if chars.next_if_eq(&'>').is_some() => ">>",
            '>' => ">",
            '<' => "<",
            _ => bail!("background execution"),
        };
        tokens.push(Token::Op(op));
        operators += 1;
    }
    Ok(tokens)
}
