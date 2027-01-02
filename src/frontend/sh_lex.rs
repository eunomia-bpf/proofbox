use super::sh_parse::Word;
use anyhow::{Result, bail, ensure};
use std::iter::Peekable;
use std::str::Chars;

// `Word` carries a parsed `Sh`, which has no `Debug`/`PartialEq`
// derive, so `Token` cannot either; nothing formats or compares
// whole tokens.
#[derive(Clone)]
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
/// decimal literal. Only decimal integer literals, parentheses,
/// unary `+`/`-`, and `+ - * / %` fold, with the usual precedence.
/// Division and modulo truncate toward zero, as in bash. A variable,
/// base, assignment, `++`/`--`, shift, comparison, a zero divisor
/// or an overflow is opaque: the fold must be exactly the value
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
    let value = parse_add(chars)?;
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
    let mut value = parse_unary(chars)?;
    loop {
        skip_ws(chars);
        match chars.next_if(|c| *c == '*' || *c == '/' || *c == '%') {
            Some('*') => {
                value = value
                    .checked_mul(parse_unary(chars)?)
                    .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))?
            }
            Some('/') => {
                let divisor = parse_unary(chars)?;
                ensure!(divisor != 0, "unsupported expansion");
                value = value
                    .checked_div(divisor)
                    .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))?;
            }
            Some('%') => {
                let divisor = parse_unary(chars)?;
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

fn parse_unary(chars: &mut Peekable<Chars<'_>>) -> Result<i64> {
    skip_ws(chars);
    match chars.next() {
        Some('+') => parse_unary(chars),
        Some('-') => parse_unary(chars).and_then(|value| {
            value
                .checked_neg()
                .ok_or_else(|| anyhow::anyhow!("unsupported expansion"))
        }),
        Some('(') => {
            let value = parse_add(chars)?;
            skip_ws(chars);
            ensure!(chars.next_if_eq(&')').is_some(), "unsupported expansion");
            Ok(value)
        }
        Some(c) if c.is_ascii_digit() => {
            let mut digits = String::from(c);
            while let Some(d) = chars.next_if(|c| c.is_ascii_digit()) {
                digits.push(d);
            }
            // A leading zero makes the number octal in Bash.
            ensure!(c != '0' || digits == "0", "unsupported expansion");
            digits
                .parse::<i64>()
                .map_err(|_| anyhow::anyhow!("unsupported expansion"))
        }
        _ => bail!("unsupported expansion"),
    }
}

/// Capture the body of a `$(...)` substitution, with balanced
/// parentheses and quotes. The body is returned raw for the parser
/// to lex as a shell program. A backslash escapes the next character
/// outside quotes; single quotes are literal, and double quotes and
/// backticks may nest further substitutions.
fn subst_body(chars: &mut Peekable<Chars<'_>>) -> Result<String> {
    let mut depth: i32 = 1;
    let mut body = String::new();
    while let Some(&c) = chars.peek() {
        match c {
            '\'' => {
                chars.next();
                body.push(c);
                while let Some(&q) = chars.peek() {
                    chars.next();
                    body.push(q);
                    if q == '\'' {
                        break;
                    }
                }
                ensure!(body.ends_with('\''), "unterminated command substitution");
            }
            '"' => {
                chars.next();
                body.push(c);
                while let Some(&q) = chars.peek() {
                    match q {
                        '"' => {
                            chars.next();
                            body.push(q);
                            break;
                        }
                        '\\' => {
                            chars.next();
                            body.push(q);
                            if let Some(n) = chars.next() {
                                body.push(n);
                            }
                        }
                        '$' if chars.clone().nth(1) == Some('(') => {
                            chars.next();
                            chars.next();
                            body.push_str("$( ");
                            let inner = subst_body(chars)?;
                            body.push_str(&inner);
                            body.push(')');
                        }
                        '`' => {
                            chars.next();
                            body.push(q);
                            while let Some(&b) = chars.peek() {
                                chars.next();
                                body.push(b);
                                if b == '\\'
                                    && let Some(n) = chars.next()
                                {
                                    body.push(n);
                                } else if b == '`' {
                                    break;
                                }
                            }
                        }
                        _ => {
                            chars.next();
                            body.push(q);
                        }
                    }
                }
            }
            '`' => {
                chars.next();
                body.push(c);
                while let Some(&b) = chars.peek() {
                    chars.next();
                    body.push(b);
                    if b == '\\'
                        && let Some(n) = chars.next()
                    {
                        body.push(n);
                    } else if b == '`' {
                        break;
                    }
                }
            }
            '\\' => {
                chars.next();
                body.push(c);
                if let Some(n) = chars.next() {
                    body.push(n);
                }
            }
            '(' => {
                depth += 1;
                chars.next();
                body.push(c);
            }
            ')' => {
                chars.next();
                depth -= 1;
                if depth == 0 {
                    return Ok(body);
                }
                body.push(c);
            }
            _ => {
                chars.next();
                body.push(c);
            }
        }
    }
    bail!("unterminated command substitution")
}

/// Capture a backtick body. A backslash inside backticks is special
/// in Bash, so any escape stays opaque; the body is returned raw for
/// the parser to lex as a shell program.
fn backtick_body(chars: &mut Peekable<Chars<'_>>) -> Result<String> {
    let mut body = String::new();
    while let Some(&c) = chars.peek() {
        chars.next();
        match c {
            '`' => return Ok(body),
            '\\' => bail!("command substitution"),
            _ => body.push(c),
        }
    }
    bail!("unterminated command substitution")
}

fn variable(chars: &mut Peekable<Chars<'_>>) -> Result<Word> {
    if chars.next_if_eq(&'(').is_some() {
        // `$((` opens an arithmetic expansion, not a command
        // substitution: `$(` followed by anything else captures the
        // inner program as a substitution word.
        if chars.next_if_eq(&'(').is_some() {
            return arithmetic(chars);
        }
        return Ok(Word::SubstRaw(subst_body(chars)?));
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
            (_, '`') => {
                flush(&mut lit, &mut parts);
                parts.push(Word::SubstRaw(backtick_body(chars)?));
            }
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
