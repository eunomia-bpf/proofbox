use super::sh_parse::Word;
use anyhow::{Result, bail, ensure};
use std::iter::Peekable;
use std::str::Chars;

#[derive(Clone, Debug, PartialEq)]
pub enum Token {
    Word(Word),
    /// One or more words from an unquoted brace expansion
    /// (`{a,b}`, `{1..n}`, nested or glued to literal text). The
    /// expansion is resolved here, before parsing, so every word
    /// the shell sees is an ordinary word; a position that takes
    /// exactly one word refuses the token. Two or more words
    /// therefore mark the expansion as ambiguous there.
    WordList(Vec<Word>),
    Op(&'static str),
    /// The raw inner text of a `(( ... ))` arithmetic command or
    /// C-style `for` header. The lexer rejects quotes, expansions,
    /// command substitution and unbalanced parentheses; the parser
    /// splits and validates each clause.
    Arith(String),
    /// The raw inner text of a `<(...)` (producer, `input`) or
    /// `>(...)` (consumer, `output`) process substitution. The
    /// lexer captures the body balanced over parentheses, quotes,
    /// escapes and backticks; the parser lexes the body as a shell
    /// program through the same pipeline as a top-level program and
    /// desugars it around the enclosing simple command. A
    /// substitution glued to other word text, inside a quoted word,
    /// or inside another substitution body stays opaque.
    ProcSubst {
        input: bool,
        body: String,
    },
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
/// decimal literal, using Bash's C-like precedence: comma, ternary
/// `?:`, `||`, `&&`, `|`, `^`, `&`, equality, relational, shift,
/// additive, multiplicative, `**` (right-associative), unary
/// `!`/`~`/`+`/`-`, and primaries. Unary binds tighter than `**`,
/// so `-2**2` is `4`. Overflow wraps in the 64-bit signed word,
/// division and modulo truncate toward zero, and shifts are
/// arithmetic on signed values. Integer literals may be decimal,
/// leading-zero octal, `0x` hex, `0b` binary, or `base#digits`
/// with base 2..=36. A variable, assignment, `++`/`--`, nested
/// expansion, a zero divisor, a negative exponent, an invalid
/// based literal or a bad literal is opaque: the fold must be
/// exactly the value bash computes, never a guess.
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
    let value = parse_comma(chars)?;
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

/// Comma: the lowest-precedence operator, evaluates every operand
/// left to right and yields the last one.
fn parse_comma(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_ternary(chars)?;
    loop {
        skip_ws(chars);
        if chars.next_if_eq(&',').is_some() {
            value = parse_ternary(chars)?;
        } else {
            return Ok(value);
        }
    }
}

/// Ternary `cond ? then : else`: both arms are full comma-level
/// expressions (so `1 ? 2, 3 : 4` picks `3`), and the else arm is
/// itself a ternary, making chains nest to the right.
fn parse_ternary(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let cond = parse_or(chars)?;
    skip_ws(chars);
    if chars.next_if_eq(&'?').is_none() {
        return Ok(cond);
    }
    let then_value = parse_comma(chars)?;
    skip_ws(chars);
    ensure!(chars.next_if_eq(&':').is_some(), "unsupported expansion");
    let else_value = parse_ternary(chars)?;
    Ok(if cond != 0 { then_value } else { else_value })
}

/// `||`: both operands fold, the result is 1 when either is
/// nonzero. Constant folding is exact here because no operand can
/// have an effect.
fn parse_or(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_and(chars)?;
    loop {
        skip_ws(chars);
        if take_pair(chars, "||") {
            let rhs = parse_and(chars)?;
            value = if value != 0 || rhs != 0 { 1 } else { 0 };
        } else {
            return Ok(value);
        }
    }
}

/// `&&`: the result is 1 when both operands are nonzero.
fn parse_and(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_bitor(chars)?;
    loop {
        skip_ws(chars);
        if take_pair(chars, "&&") {
            let rhs = parse_bitor(chars)?;
            value = if value != 0 && rhs != 0 { 1 } else { 0 };
        } else {
            return Ok(value);
        }
    }
}

fn parse_bitor(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_bitxor(chars)?;
    loop {
        skip_ws(chars);
        // `||` belongs to the level above, so a pair is left for it.
        if chars.peek() == Some(&'|') && chars.clone().nth(1) == Some('|') {
            return Ok(value);
        }
        if take_single(chars, '|') {
            value |= parse_bitxor(chars)?;
        } else {
            return Ok(value);
        }
    }
}

fn parse_bitxor(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_bitand(chars)?;
    loop {
        skip_ws(chars);
        if take_single(chars, '^') {
            value ^= parse_bitand(chars)?;
        } else {
            return Ok(value);
        }
    }
}

fn parse_bitand(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_equality(chars)?;
    loop {
        skip_ws(chars);
        // `&&` belongs to the level above, so a pair is left for it.
        if chars.peek() == Some(&'&') && chars.clone().nth(1) == Some('&') {
            return Ok(value);
        }
        if take_single(chars, '&') {
            value &= parse_equality(chars)?;
        } else {
            return Ok(value);
        }
    }
}

fn parse_equality(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_relational(chars)?;
    loop {
        skip_ws(chars);
        if take_pair(chars, "==") {
            value = if value == parse_relational(chars)? {
                1
            } else {
                0
            };
        } else if take_pair(chars, "!=") {
            value = if value != parse_relational(chars)? {
                1
            } else {
                0
            };
        } else {
            return Ok(value);
        }
    }
}

fn parse_relational(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_shift(chars)?;
    loop {
        skip_ws(chars);
        if take_pair(chars, "<=") {
            value = if value <= parse_shift(chars)? { 1 } else { 0 };
        } else if take_pair(chars, ">=") {
            value = if value >= parse_shift(chars)? { 1 } else { 0 };
        } else if take_single(chars, '<') {
            value = if value < parse_shift(chars)? { 1 } else { 0 };
        } else if take_single(chars, '>') {
            value = if value > parse_shift(chars)? { 1 } else { 0 };
        } else {
            return Ok(value);
        }
    }
}

fn parse_shift(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_add(chars)?;
    loop {
        skip_ws(chars);
        if take_pair(chars, "<<") {
            // Bash wraps the shift count modulo the word size and
            // keeps the 64-bit signed result.
            value = value.wrapping_shl(parse_add(chars)? as u32);
        } else if take_pair(chars, ">>") {
            value = value.wrapping_shr(parse_add(chars)? as u32);
        } else {
            return Ok(value);
        }
    }
}

fn parse_add(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_mul(chars)?;
    loop {
        skip_ws(chars);
        match chars.next_if(|c| *c == '+' || *c == '-') {
            Some('+') => value = value.wrapping_add(parse_mul(chars)?),
            Some('-') => value = value.wrapping_sub(parse_mul(chars)?),
            _ => break,
        }
    }
    Ok(value)
}

fn parse_mul(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let mut value = parse_pow(chars)?;
    loop {
        skip_ws(chars);
        match chars.next_if(|c| *c == '*' || *c == '/' || *c == '%') {
            Some('*') => value = value.wrapping_mul(parse_pow(chars)?),
            Some('/') => {
                let divisor = parse_pow(chars)?;
                ensure!(divisor != 0, "unsupported expansion");
                // i64::MIN / -1 wraps to i64::MIN in bash.
                value = value.wrapping_div(divisor);
            }
            Some('%') => {
                let divisor = parse_pow(chars)?;
                ensure!(divisor != 0, "unsupported expansion");
                value = value.wrapping_rem(divisor);
            }
            _ => break,
        }
    }
    Ok(value)
}

/// `**`: right-associative, and its operands are unary expressions,
/// so `-2**2` parses as `(-2)**2`. A negative exponent is an error
/// in bash; repeated wrapping multiplication keeps the 64-bit
/// signed result (a zero base with a zero exponent is 1).
fn parse_pow(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    let base = parse_unary(chars)?;
    skip_ws(chars);
    if !take_pair(chars, "**") {
        return Ok(base);
    }
    let exponent = parse_pow(chars)?;
    ensure!(exponent >= 0, "unsupported expansion");
    let mut value = 1_i64;
    let mut e = exponent;
    let mut factor = base;
    while e > 0 {
        if e % 2 == 1 {
            value = value.wrapping_mul(factor);
        }
        e /= 2;
        if e > 0 {
            factor = factor.wrapping_mul(factor);
        }
    }
    Ok(value)
}

fn parse_unary(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    skip_ws(chars);
    match chars.next() {
        Some('+') => parse_unary(chars),
        Some('-') => Ok(parse_unary(chars)?.wrapping_neg()),
        Some('!') => Ok(if parse_unary(chars)? == 0 { 1 } else { 0 }),
        Some('~') => Ok(!parse_unary(chars)?),
        Some('(') => {
            let value = parse_comma(chars)?;
            skip_ws(chars);
            ensure!(chars.next_if_eq(&')').is_some(), "unsupported expansion");
            Ok(value)
        }
        Some(c) if c.is_ascii_digit() => literal(chars, c),
        _ => bail!("unsupported expansion"),
    }
}

/// Take a two-character operator when it starts at the current
/// position. A lone `*`, `&`, `|`, `<` or `>` is never taken here,
/// so `1 * *2` and similar malformed forms stay opaque.
fn take_pair(chars: &mut Peekable<Chars<'_>>, op: &str) -> bool {
    let mut probe = chars.clone();
    let mut ok = true;
    for c in op.chars() {
        if probe.next_if_eq(&c).is_none() {
            ok = false;
            break;
        }
    }
    if ok {
        *chars = probe;
    }
    ok
}

/// Take one character when it is the current one.
fn take_single(chars: &mut Peekable<Chars<'_>>, c: char) -> bool {
    chars.next_if_eq(&c).is_some()
}

/// Parse an integer literal whose first digit has been consumed.
/// `0x`/`0X` is hex, `0b`/`0B` is binary (Bash 5.1+), a leading
/// zero makes the rest octal, `base#digits` uses base 2..=36 with
/// digits `0-9a-zA-Z`, and anything else is decimal. Bash errors on
/// a digit outside the base, so such a literal stays opaque rather
/// than folding to a guess.
fn literal(chars: &mut Peekable<Chars<'_>>, first: char) -> Result<i64> {
    // `0x`/`0X` and `0b`/`0B` take a following digit of their base.
    if first == '0' {
        match chars.peek().copied() {
            Some('x' | 'X') => {
                chars.next();
                return based(chars, 16);
            }
            Some('b' | 'B') => {
                chars.next();
                return based(chars, 2);
            }
            _ => {}
        }
    }
    let mut digits = String::from(first);
    while let Some(d) = chars.next_if(|c| c.is_ascii_digit()) {
        digits.push(d);
    }
    if chars.peek() == Some(&'#') {
        chars.next();
        let base: u32 = digits
            .parse()
            .map_err(|_| anyhow::anyhow!("unsupported expansion"))?;
        ensure!((2..=36).contains(&base), "unsupported expansion");
        return based(chars, base);
    }
    if digits.len() > 1 && digits.starts_with('0') {
        // Leading zero: octal, and digits 8/9 are errors.
        ensure!(
            digits.bytes().all(|b| (b'0'..=b'7').contains(&b)),
            "unsupported expansion"
        );
        let mut value: i64 = 0;
        for b in digits.bytes() {
            value = value
                .checked_mul(8)
                .and_then(|v| v.checked_add((b - b'0') as i64))
                .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))?;
        }
        return Ok(value);
    }
    digits
        .parse::<i64>()
        .map_err(|_| anyhow::anyhow!("unsupported expansion"))
}

/// Accumulate a based literal (`0x`, `0b`, or `base#`) with at
/// least one digit valid in `base`.
fn based(chars: &mut Peekable<Chars<'_>>, base: u32) -> Result<i64> {
    let mut value: i64 = 0;
    let mut any = false;
    while let Some(d) = chars.next_if(|c| c.is_ascii_alphanumeric()) {
        let digit = d
            .to_digit(base)
            .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))?;
        value = value
            .checked_mul(base as i64)
            .and_then(|v| v.checked_add(digit as i64))
            .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))?;
        any = true;
    }
    ensure!(any, "unsupported expansion");
    Ok(value)
}

fn variable(chars: &mut Peekable<Chars<'_>>) -> Result<Word> {
    if chars.next_if_eq(&'(').is_some() {
        // `$((` opens an arithmetic expansion, not a command
        // substitution: `$(` followed by anything else is opaque.
        ensure!(chars.next_if_eq(&'(').is_some(), "unsupported expansion");
        return arithmetic(chars);
    }
    if let Some(c) = chars.next_if(|c| *c == '@' || *c == '*') {
        // `$@` and `$*`: every positional parameter. Function-call
        // expansion splices the call arguments in place; outside a
        // function body the parameter stays unbound and is opaque.
        return Ok(if c == '@' { Word::All } else { Word::Star });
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
    if chars.next_if_eq(&'!').is_some() {
        // `${!name}`: the value of the variable named by the value
        // of `name`. A plain identifier only: the `${!prefix*}`
        // and `${!prefix@}` name-listing forms and digit names
        // have no single result the checker can decide.
        let mut name = String::new();
        while let Some(c) = chars.next_if(|c| c.is_ascii_alphanumeric() || *c == '_') {
            name.push(c);
        }
        ensure!(identifier(&name), "unsupported expansion");
        ensure!(chars.next() == Some('}'), "unsupported expansion");
        return Ok(Word::Indirect { name });
    }
    if let Some(c) = chars.next_if(|c| *c == '@' || *c == '*') {
        // `${@}` and `${*}`: the same all-parameter forms as the
        // unbraced spellings. Only the bare form is accepted.
        ensure!(chars.next() == Some('}'), "unsupported expansion");
        return Ok(if c == '@' { Word::All } else { Word::Star });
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

/// Lex one word, expanding an unquoted brace group into a list.
/// A group expands only when it is entirely unquoted and literal:
/// a quoted, escaped or dynamic part keeps the word literal, as
/// in Bash. When nothing in the word expands, the ordinary word
/// scan runs unchanged, so every existing rule keeps its meaning.
/// When it does, each expanded word is re-lexed from its raw
/// text, so quotes and expansions inside the text are interpreted
/// exactly once, and a `WordList` of one or more words is
/// returned for the parser to fan out. The scan runs on a clone;
/// the input is consumed only on success.
/// One word, or a list of words from an unquoted brace
/// expansion. A list of one keeps the single expanded word as a
/// plain `Word` token; a list of two or more is a `WordList`
/// token, which only word-list positions accept.
enum WordOrList {
    One(Word),
    Many(Vec<Word>),
}

/// Lex one word, expanding an unquoted brace group into a list.
/// A group expands only when it is entirely unquoted and literal:
/// a quoted, escaped or dynamic part of a group that would
/// expand is an error, because Bash expands it after removing
/// quotes and evaluating expansions. When nothing in the word
/// expands, the ordinary word scan runs unchanged. When it does,
/// each expanded word is re-lexed from its raw text, so quotes
/// and expansions in the text are interpreted exactly once.
/// The scan runs on a clone; the input is consumed only on
/// success.
fn word_or_list(chars: &mut Peekable<Chars<'_>>) -> Result<WordOrList> {
    let mut probe = chars.clone();
    let mut quote: Option<char> = None;
    while let Some(&c) = probe.peek() {
        if quote.is_none() && (" \t\n;|&<>".contains(c) || c == ')') {
            break;
        }
        // A `${...}` expansion owns its braces: `${f,,}` and
        // `${x:-{a,b}}` are one expansion, not a brace group.
        // Skip over the whole expansion, tracking nested braces
        // and quotes inside it, so a `{` there never starts a
        // group. An unterminated expansion leaves the probe at
        // the end and the ordinary word scan reports it.
        if quote.is_none() && c == '$' && probe.clone().nth(1) == Some('{') {
            let mut depth = 0usize;
            let mut inner_quote: Option<char> = None;
            while let Some(&ch) = probe.peek() {
                probe.next();
                if inner_quote.is_some() {
                    if Some(ch) == inner_quote {
                        inner_quote = None;
                    }
                    continue;
                }
                match ch {
                    '\'' | '"' => inner_quote = Some(ch),
                    '{' => depth += 1,
                    '}' => {
                        depth -= 1;
                        if depth == 0 {
                            break;
                        }
                    }
                    '\\' => {
                        let _ = probe.next();
                    }
                    _ => {}
                }
            }
            continue;
        }
        if quote.is_none() && c == '{' {
            match brace_group(&mut probe)? {
                Some(_) => {
                    let mut scan = chars.clone();
                    let mut running: Vec<String> = vec![String::new()];
                    while let Some(&ch) = scan.peek() {
                        // A `${...}` expansion owns its braces, as
                        // in the probe above: copy it verbatim into
                        // every running piece, so its braces are
                        // never group starts.
                        if ch == '$' && scan.clone().nth(1) == Some('{') {
                            let mut depth = 0usize;
                            let mut inner_quote: Option<char> = None;
                            while let Some(&inner) = scan.peek() {
                                scan.next();
                                if inner_quote.is_some() {
                                    if Some(inner) == inner_quote {
                                        inner_quote = None;
                                    }
                                    for prev in &mut running {
                                        prev.push(inner);
                                    }
                                    continue;
                                }
                                match inner {
                                    '\'' | '"' => inner_quote = Some(inner),
                                    '{' => depth += 1,
                                    '}' => {
                                        depth -= 1;
                                        for prev in &mut running {
                                            prev.push(inner);
                                        }
                                        if depth == 0 {
                                            break;
                                        }
                                        continue;
                                    }
                                    '\\' => {
                                        for prev in &mut running {
                                            prev.push(inner);
                                        }
                                        if let Some(esc) = scan.next() {
                                            for prev in &mut running {
                                                prev.push(esc);
                                            }
                                        }
                                        continue;
                                    }
                                    _ => {}
                                }
                                for prev in &mut running {
                                    prev.push(inner);
                                }
                            }
                            continue;
                        }
                        if ch == '{' {
                            match brace_group(&mut scan)? {
                                Some(alts) => {
                                    let mut next = Vec::new();
                                    for piece in &running {
                                        for alt in &alts {
                                            next.push(format!("{piece}{alt}"));
                                        }
                                    }
                                    running = next;
                                }
                                None => {
                                    scan.next();
                                    for piece in &mut running {
                                        piece.push('{');
                                    }
                                }
                            }
                            continue;
                        }
                        if " \t\n;|&<>".contains(ch) || ch == ')' {
                            break;
                        }
                        // Literal text up to the next brace or
                        // delimiter, keeping quotes and escapes.
                        // A `}` outside a group is literal text.
                        let mut piece = String::new();
                        while let Some(&ch2) = scan.peek() {
                            if ch2 == '{' || " \t\n;|&<>".contains(ch2) || ch2 == ')' {
                                break;
                            }
                            piece.push(ch2);
                            scan.next();
                            if piece.ends_with('\\')
                                && let Some(esc) = scan.next()
                            {
                                piece.push(esc);
                            }
                        }
                        if !piece.is_empty() {
                            for prev in &mut running {
                                prev.push_str(&piece);
                            }
                        }
                    }
                    *chars = scan;
                    let mut words = Vec::new();
                    for text in running {
                        words.push(lex_brace_word(&text)?);
                    }
                    return Ok(if words.len() == 1 {
                        WordOrList::One(
                            words.into_iter().next().unwrap_or(Word::Lit(String::new())),
                        )
                    } else {
                        WordOrList::Many(words)
                    });
                }
                None => {
                    probe.next();
                }
            }
            continue;
        }
        probe.next();
        match (quote, c) {
            (Some(q), _) if q == c => quote = None,
            (None, '\'' | '"') => quote = Some(c),
            (Some('\''), _) => {}
            (Some('"'), '\\') => {
                let _ = probe.next();
            }
            (_, '\\') => {
                let _ = probe.next();
            }
            _ => {}
        }
    }
    Ok(WordOrList::One(word(chars)?))
}

/// Re-lex one expanded brace word from its raw text. The text is
/// a complete word (literal text, quotes, escapes and expansions
/// as they appeared), so the ordinary word scan decides it.
fn lex_brace_word(text: &str) -> Result<Word> {
    let mut chars = text.chars().peekable();
    let parsed = word(&mut chars)?;
    ensure!(chars.peek().is_none(), "brace expansion word");
    Ok(parsed)
}

/// Try to read an expanding brace group at the current `{`.
/// Returns `Some(alternatives)` when the group is entirely
/// unquoted and literal and holds either a top-level comma or a
/// `{start..end[..step]}` sequence, consuming through the closing
/// `}`. Returns `None` without consuming when the group has no
/// expanding form (no top-level comma, no sequence, or an
/// unterminated group), so the caller keeps it as literal text.
/// A group with a top-level comma or a sequence shape but a
/// quoted, escaped or dynamic part is an error, not literal
/// text: Bash expands such a group after removing quotes and
/// evaluating expansions, so keeping it literal would guess a
/// word the shell never produces. A group that looks like a
/// sequence but has a bad bound or step is likewise an error,
/// because Bash leaves it unchanged.
fn brace_group(chars: &mut Peekable<Chars<'_>>) -> Result<Option<Vec<String>>> {
    debug_assert_eq!(chars.peek(), Some(&'{'));
    let mut body = String::new();
    // Depth counts only nested groups: the opening `{` is already
    // consumed, so a `}` at depth zero closes this group.
    let mut depth = 0usize;
    let mut quote: Option<char> = None;
    let mut dynamic = false;
    let mut i = chars.clone();
    i.next(); // `{`
    loop {
        let Some(&c) = i.peek() else {
            return Ok(None);
        };
        if quote.is_none() && (" \t\n;|&<>".contains(c) || c == ')') {
            return Ok(None);
        }
        if quote.is_none() && c == '}' && depth == 0 {
            i.next();
            break;
        }
        if quote.is_some() {
            // Inside quotes only the closing quote matters; a
            // brace here is quoted text, not nesting.
            i.next();
            body.push(c);
            if Some(c) == quote {
                quote = None;
            }
            continue;
        }
        match c {
            '{' => {
                depth += 1;
                body.push(c);
                i.next();
            }
            '}' => {
                depth -= 1;
                body.push(c);
                i.next();
            }
            '\'' | '"' => {
                dynamic = true;
                quote = Some(c);
                body.push(c);
                i.next();
            }
            '\\' => {
                dynamic = true;
                body.push(c);
                i.next();
                if let Some(esc) = i.next() {
                    body.push(esc);
                }
            }
            '$' | '`' => {
                dynamic = true;
                body.push(c);
                i.next();
            }
            _ => {
                body.push(c);
                i.next();
            }
        }
    }
    if dynamic && (has_top_level(&body, ',') || has_top_level(&body, '.')) {
        bail!("unsupported brace expansion");
    }
    let Some(alt) = expand_brace_body(&body)? else {
        return Ok(None);
    };
    *chars = i;
    Ok(Some(alt))
}

/// Whether `body` holds `needle` at brace depth zero.
fn has_top_level(body: &str, needle: char) -> bool {
    let mut depth = 0usize;
    for c in body.chars() {
        match c {
            '{' => depth += 1,
            '}' => depth -= 1,
            _ if depth == 0 && c == needle => return true,
            _ => {}
        }
    }
    false
}

/// Expand the raw body of a brace group. A `{start..end}` or
/// `{start..end..step}` sequence expands to its values; a body
/// with a top-level comma splits into alternatives, each expanded
/// recursively; otherwise a nested group inside the text (as in
/// `x{a,b}y`) expands in place. Anything else is not an expanding
/// group (`None`), which the caller keeps as literal text.
fn expand_brace_body(body: &str) -> Result<Option<Vec<String>>> {
    if let Some(seq) = brace_sequence(body)? {
        return Ok(Some(seq));
    }
    // Split on commas at nesting depth zero.
    let mut parts: Vec<String> = Vec::new();
    let mut depth = 0usize;
    let mut cur = String::new();
    for c in body.chars() {
        match c {
            '{' => {
                depth += 1;
                cur.push(c);
            }
            '}' => {
                depth -= 1;
                cur.push(c);
            }
            ',' if depth == 0 => {
                parts.push(std::mem::take(&mut cur));
            }
            _ => cur.push(c),
        }
    }
    parts.push(cur);
    if parts.len() > 1 {
        let mut out = Vec::new();
        for part in parts {
            match expand_nested(&part)? {
                Some(inner) => out.extend(inner),
                None => out.push(part),
            }
        }
        return Ok(Some(out));
    }
    expand_nested(body)
}

/// Expand the first brace group inside `text`, keeping the text
/// around it. A text that is itself one whole group (`{a,b}`)
/// expands as that group. Returns `None` when the text holds no
/// expanding group, so the caller keeps it literal.
fn expand_nested(text: &str) -> Result<Option<Vec<String>>> {
    // A whole group: `{a,b}` expands to its alternatives.
    if text.starts_with('{')
        && text.ends_with('}')
        && text.len() >= 2
        && let Some(alt) = expand_brace_body(&text[1..text.len() - 1])?
    {
        return Ok(Some(alt));
    }
    let Some(open) = text.find('{') else {
        return Ok(None);
    };
    let mut depth = 0usize;
    let Some(close_rel) = text[open..].char_indices().find_map(|(i, c)| match c {
        '{' => {
            depth += 1;
            None
        }
        '}' => {
            depth -= 1;
            if depth == 0 { Some(i) } else { None }
        }
        _ => None,
    }) else {
        return Ok(None);
    };
    let close = open + close_rel;
    let Some(alts) = expand_brace_body(&text[open + 1..close])? else {
        return Ok(None);
    };
    let prefix = &text[..open];
    let suffixes = match expand_nested(&text[close + 1..])? {
        Some(v) => v,
        None => vec![text[close + 1..].to_owned()],
    };
    let mut out = Vec::new();
    for alt in alts {
        for suffix in &suffixes {
            out.push(format!("{prefix}{alt}{suffix}"));
        }
    }
    Ok(Some(out))
}

/// Expand a `{start..end}` or `{start..end..step}` sequence, or
/// return `Ok(None)` when `body` is not a sequence at all. A
/// sequence-shaped body with a bad bound or step is an error:
/// Bash leaves such a group unchanged, so accepting it as a
/// sequence would guess a value it never computes.
fn brace_sequence(body: &str) -> Result<Option<Vec<String>>> {
    let mut split = body.split("..");
    let (Some(start), Some(end), rest) = (split.next(), split.next(), split.next()) else {
        return Ok(None);
    };
    if split.next().is_some() {
        bail!("unsupported brace sequence");
    }
    let step = match rest {
        None => 1,
        Some("") => return Ok(None),
        Some(step) => {
            let parsed: i64 = step
                .parse()
                .map_err(|_| anyhow::anyhow!("unsupported brace sequence"))?;
            // A zero step counts as one, as in Bash.
            if parsed == 0 { 1 } else { parsed.abs() }
        }
    };
    // Both bounds are the same kind: integers (with an optional
    // sign) or single ASCII letters.
    let (lo, hi, pad) = if let (Ok(a), Ok(b)) = (start.parse::<i64>(), end.parse::<i64>()) {
        (a, b, seq_pad(start, end))
    } else if let (Some(a), Some(b)) = (start.chars().next(), end.chars().next())
        && start.chars().count() == 1
        && end.chars().count() == 1
        && a.is_ascii_alphabetic()
        && b.is_ascii_alphabetic()
    {
        (a as i64, b as i64, 0)
    } else {
        // A `..` body that is not a sequence is literal text.
        return Ok(None);
    };
    let mut values = Vec::new();
    if lo <= hi {
        let mut v = lo;
        while v <= hi {
            values.push(seq_format(v, pad));
            if hi - v < step {
                break;
            }
            v += step;
        }
    } else {
        let mut v = lo;
        while v >= hi {
            values.push(seq_format(v, pad));
            if v - hi < step {
                break;
            }
            v -= step;
        }
    }
    Ok(Some(values))
}

/// The zero-pad width of a sequence: when either bound is
/// zero-padded (a leading zero in more than one digit, after an
/// optional sign), values are padded to the wider bound's total
/// width, sign included. Otherwise zero, for plain values.
fn seq_pad(start: &str, end: &str) -> usize {
    let padded = |s: &str| {
        let digits = s.trim_start_matches(['+', '-']);
        digits.starts_with('0') && digits.len() > 1
    };
    if padded(start) || padded(end) {
        start.len().max(end.len())
    } else {
        0
    }
}

/// Format one sequence value: zero-padded to the bound width
/// when padded (a negative value keeps its sign inside the
/// width), a letter when unpadded and the value is a letter
/// code, else a plain integer.
fn seq_format(value: i64, pad: usize) -> String {
    if pad > 0 {
        if value < 0 {
            format!("-{:0>width$}", value.abs(), width = pad - 1)
        } else {
            format!("{:0>width$}", value, width = pad)
        }
    } else if (65..=90).contains(&value) || (97..=122).contains(&value) {
        (value as u8 as char).to_string()
    } else {
        value.to_string()
    }
}

/// Whether Bash expands a `~` after the unquoted text `lit`, because the
/// word looks like an assignment: directly after `name=`, or after a `:`
/// in the value.
fn assigns_here(lit: &str) -> bool {
    lit.split_once('=')
        .is_some_and(|(name, value)| identifier(name) && (value.is_empty() || value.ends_with(':')))
}

/// Lex one word. When `in_default` is set, an unquoted `}` ends the
/// word without being consumed, so a `${name:-word}` replacement
/// stops at its closing brace.
fn word_inner(chars: &mut Peekable<Chars<'_>>, in_default: bool) -> Result<Word> {
    let mut lit = String::new();
    let mut parts = Vec::new();
    let mut quote = None;
    // Whether the word has no quote or escape so far.
    let mut plain = true;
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
            (None, '\'' | '"') => {
                quote = Some(c);
                plain = false;
            }
            (Some('\''), _) => lit.push(c),
            (_, '$') => {
                flush(&mut lit, &mut parts);
                parts.push(match variable(chars)? {
                    // Without quotes, Bash splits `$*` into words, as it
                    // does for `$@`.
                    Word::Star if quote.is_none() => Word::All,
                    other => other,
                });
            }
            (_, '`') => bail!("command substitution"),
            (_, '\\') => {
                plain = false;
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
            // A leading `~` expands to `$HOME`, and so does one at the
            // start of the value, or after a `:` in the value, of a
            // word that looks like an assignment, such as `a=~/f` or
            // `PATH=/bin:~/bin`. Nothing before it may be quoted. The
            // word becomes a concatenation with the variable, or the
            // bare variable for a lone `~`. The checker decides
            // `HOME` from the environment it binds, exactly as for
            // `$HOME`; unbound, it stays opaque. In `${x:-~}` the
            // result depends on quotes outside the braces.
            (None, '~')
                if plain
                    && !in_default
                    && parts.is_empty()
                    && (lit.is_empty() || assigns_here(&lit))
                    && chars
                        .peek()
                        .is_none_or(|c| *c == '/' || " \t\n;|&<>".contains(*c)) =>
            {
                flush(&mut lit, &mut parts);
                parts.push(Word::Var("HOME".to_owned()));
            }
            // In these places Bash may expand `~` in another way, as in
            // `~user`, or keep it, as in `--a=~/f`, so refuse it. After
            // other characters `~` and `^` are literal, as in `HEAD~1`
            // and `v1^`.
            (None, '~') if (parts.is_empty() && lit.is_empty()) || lit.ends_with(['=', ':']) => {
                bail!("unsupported shell metacharacter")
            }
            (None, '^') if parts.is_empty() && (lit.is_empty() || lit.ends_with(['=', ':'])) => {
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
            // `{` and `}` inside a word are literal text: a brace
            // group that does not expand (`{a}`, `{1..}`, an
            // unterminated `{a,b`) stays as written, and a brace
            // glued to other text never starts a reserved word.
            // The main loop only calls this for a word that is
            // not a whole-token `{` or `}`. Inside a `${name:-…}`
            // replacement, a `{…}` group is literal text too, so
            // consume it balanced: stopping at its first `}` would
            // leave the closing brace of the expansion behind.
            (None, '{') if in_default => {
                lit.push('{');
                let mut depth = 1usize;
                for ch in chars.by_ref() {
                    lit.push(ch);
                    if ch == '{' {
                        depth += 1;
                    } else if ch == '}' {
                        depth -= 1;
                        if depth == 0 {
                            break;
                        }
                    }
                }
                ensure!(depth == 0, "unterminated brace in replacement");
            }
            (None, '{' | '}') => lit.push(c),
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

/// Read a descriptor-numbered redirection at the start of a token.
/// The digits are a descriptor only when unquoted and touching the
/// operator, so this is decided here: the parser no longer sees
/// quotes or spaces. `1<`, `1>`, `1>>`, `1>&M` and `1<&M` keep the
/// plain kinds of the unnumbered forms, since the shell treats the
/// first descriptor as the default one. A leading `2>` keeps its
/// historical spelling, as do `2>>` and `2>&1`. Every other
/// descriptor lowers to one generic `fd` operator carrying `N`, the
/// operator and the dup target; the parser maps a file form to a
/// `fd_in` / `fd_out` kind and a dup form to `fd_dup`. `&>FILE`
/// and `&>>FILE` are the both-streams forms of `1>` and `1>>` and
/// keep the plain output kinds. An empty dup target, a non-digit
/// dup target, or a dup that does not end on a delimiter stays
/// opaque, as does a bare `&`.
fn fd_operator(chars: &mut Peekable<Chars<'_>>) -> Result<Option<String>> {
    // Both-streams forms: `&>` / `&>>` are `1>` / `1>>` in one
    // operator, so they keep the plain output kinds.
    if chars.peek() == Some(&'&') && chars.clone().nth(1) == Some('>') {
        let mut rest = chars.clone();
        rest.next();
        rest.next();
        if rest.next_if_eq(&'>').is_some() {
            *chars = rest;
            return Ok(Some(">>".to_owned()));
        }
        *chars = rest;
        return Ok(Some(">".to_owned()));
    }
    let mut rest = chars.clone();
    let mut digits = String::new();
    while let Some(d) = rest.next_if(|c| c.is_ascii_digit()) {
        digits.push(d);
    }
    if digits.is_empty() {
        return Ok(None);
    }
    let Some(op) = rest.peek().copied() else {
        return Ok(None);
    };
    if op != '<' && op != '>' {
        return Ok(None);
    }
    rest.next();
    let fd: i32 = digits
        .parse()
        .map_err(|_| anyhow::anyhow!("descriptor redirection"))?;
    ensure!(fd <= 9, "descriptor redirection");
    let mut tail = String::from(&digits);
    tail.push(op);
    if op == '>' && rest.next_if_eq(&'>').is_some() {
        // `N>>&M` is not a form Bash accepts, so a `&` after the
        // append marker is refused here rather than read as a dup.
        ensure!(rest.peek() != Some(&'&'), "descriptor redirection");
        tail.push('>');
    } else if op == '<' && rest.next_if_eq(&'<').is_some() {
        // `N<<<` is a herestring on descriptor `N`.
        if rest.next_if_eq(&'<').is_some() {
            tail.push('<');
            tail.push('<');
        } else {
            return Err(anyhow::anyhow!("descriptor redirection"));
        }
    }
    if rest.peek() == Some(&'&') {
        rest.next();
        match rest.next() {
            Some('-') => {
                ensure!(
                    rest.peek().is_none_or(|c| " \t\n;|&".contains(*c)),
                    "descriptor redirection"
                );
                tail.push('&');
                tail.push('-');
            }
            Some(d) if d.is_ascii_digit() => {
                let mut target = String::from(d);
                while let Some(d) = rest.next_if(|c| c.is_ascii_digit()) {
                    target.push(d);
                }
                ensure!(
                    target.parse::<i32>().is_ok_and(|n| n <= 9)
                        && rest.peek().is_none_or(|c| " \t\n;|&".contains(*c)),
                    "descriptor redirection"
                );
                tail.push('&');
                tail.push_str(&target);
            }
            _ => return Err(anyhow::anyhow!("descriptor redirection")),
        }
    }
    *chars = rest;
    // The unnumbered-equivalent spellings stay byte-identical:
    // descriptor 1 is the default for output and descriptor 0
    // for input, so `1>`, `0<`, `1>>` and the `1>&M` / `1<&M`
    // dups keep the plain kinds of their unnumbered forms.
    if tail == "1>" || tail == "1>>" || tail == "0<" || tail == "2>" || tail == "2>>" {
        return Ok(Some(
            tail.replace("1>", ">")
                .replace("1>>", ">>")
                .replace("0<", "<"),
        ));
    }
    if tail == "2>&1" {
        return Ok(Some(tail));
    }
    Ok(Some(format!("fd:{tail}")))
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
        if let Some(op) = fd_operator(&mut chars)? {
            // Leak the one heap string so the token set stays
            // `'static` like the others; a command line has at most
            // 32 operators, so the leak is bounded by the input.
            tokens.push(Token::Op(op.leak()));
            operators += 1;
            continue;
        }
        // `=~` is the `[[ ]]` regex-match operator only as a whole
        // token, so a `=~` glued to a word stays part of the word.
        let mut pair = chars.clone();
        if c == '='
            && pair.next().is_some()
            && pair.next_if_eq(&'~').is_some()
            && pair.peek().is_none_or(|d| " \t\n;|&<>".contains(*d))
        {
            chars = pair;
            tokens.push(Token::Op("=~"));
            operators += 1;
            continue;
        }
        // `[[` and `]]` are condition operators only as whole tokens,
        // so a bracket pair glued to a word stays part of the word.
        let mut pair = chars.clone();
        if (c == '[' || c == ']')
            && pair.next().is_some()
            && pair.next_if_eq(&c).is_some()
            && pair.peek().is_none_or(|d| " \t\n;|&<>".contains(*d))
        {
            chars = pair;
            tokens.push(Token::Op(if c == '[' { "[[" } else { "]]" }));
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
        // Process substitution: `<(...)` feeds the enclosing command
        // from a child program and `>(...)` drains it into one, so
        // the operator is recognised only as a whole token. A
        // `<` or `>` followed by `(` inside a word keeps its previous
        // handling. The body is captured raw, with parentheses,
        // quotes, escapes and backticks balanced, so the parser can
        // lex it as its own program; a nested substitution inside
        // the body is refused there.
        if (c == '<' || c == '>') && chars.clone().nth(1) == Some('(') {
            let input = c == '<';
            chars.next();
            chars.next();
            let mut depth = 1i32;
            let mut body = String::new();
            let mut closed = false;
            while let Some(&ch) = chars.peek() {
                match ch {
                    '\\' => {
                        body.push(ch);
                        chars.next();
                        match chars.next() {
                            Some(esc) => body.push(esc),
                            None => bail!("unterminated process substitution"),
                        }
                    }
                    '\'' | '"' => {
                        let quote = ch;
                        body.push(ch);
                        chars.next();
                        let mut closed_quote = false;
                        while let Some(&qch) = chars.peek() {
                            body.push(qch);
                            chars.next();
                            if qch == quote {
                                closed_quote = true;
                                break;
                            }
                        }
                        ensure!(closed_quote, "unterminated process substitution");
                    }
                    '`' => {
                        body.push(ch);
                        chars.next();
                        let mut closed_tick = false;
                        while let Some(&tch) = chars.peek() {
                            body.push(tch);
                            chars.next();
                            if tch == '`' {
                                closed_tick = true;
                                break;
                            }
                        }
                        ensure!(closed_tick, "unterminated process substitution");
                    }
                    '(' => {
                        depth += 1;
                        body.push(ch);
                        chars.next();
                    }
                    ')' => {
                        depth -= 1;
                        chars.next();
                        if depth == 0 {
                            closed = true;
                            break;
                        }
                        body.push(')');
                    }
                    _ => {
                        body.push(ch);
                        chars.next();
                    }
                }
            }
            ensure!(
                closed && !body.trim().is_empty(),
                "unterminated process substitution"
            );
            tokens.push(Token::ProcSubst { input, body });
            operators += 1;
            continue;
        }
        // A fd operator was not matched above, so a digit word
        // touching `<` or `>` is a descriptor form the fd reader
        // refused (a descriptor over 9, a fourth `<`, a bad dup);
        // never let it fall through to a plain word.
        if c.is_ascii_digit()
            && chars
                .clone()
                .find(|ch| !ch.is_ascii_digit())
                .is_some_and(|ch| ch == '<' || ch == '>')
        {
            bail!("descriptor redirection");
        }
        if c == ')' || c == '(' {
            chars.next();
            tokens.push(Token::Op(if c == ')' { ")" } else { "(" }));
            operators += 1;
            continue;
        }
        // A `{` or `}` as a whole token is a reserved word, but a
        // brace glued to other word text starts a word, which the
        // brace-expansion scan below decides. Only a brace that
        // stands alone (a delimiter, or the end of the input,
        // follows it) becomes an operator.
        // A brace followed by another brace opens a nested group
        // (`{{a,b}}`), which is a word, so `{` and `}` do not
        // count as delimiters for the following character.
        if (c == '{' || c == '}')
            && chars
                .clone()
                .nth(1)
                .is_none_or(|d| " \t\n;|&<>()".contains(d))
        {
            chars.next();
            tokens.push(Token::Op(if c == '{' { "{" } else { "}" }));
            operators += 1;
            continue;
        }
        if !"\n;|&<>".contains(c) {
            match word_or_list(&mut chars)? {
                WordOrList::One(word) => tokens.push(Token::Word(word)),
                WordOrList::Many(words) => {
                    ensure!(words.len() <= 256, "brace expansion too large");
                    tokens.push(Token::WordList(words));
                }
            }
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
