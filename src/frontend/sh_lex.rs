use super::sh_parse::Word;
use anyhow::{Result, bail, ensure};
use std::iter::Peekable;
use std::str::Chars;

#[derive(Debug, PartialEq)]
pub enum Token {
    Word(Word),
    Op(&'static str),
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

fn variable(chars: &mut Peekable<Chars<'_>>) -> Result<Word> {
    // `$(( ... ))` arithmetic expansion. Only constant integer
    // expressions fold, to the decimal literal bash computes; the
    // rest stay opaque, so the IR, checker and executor are unchanged.
    if chars.peek() == Some(&'(') {
        let mut peek = chars.clone();
        peek.next();
        if peek.next_if_eq(&'(').is_some() {
            chars.next();
            chars.next();
            return arithmetic(chars);
        }
    }
    if chars.next_if_eq(&'{').is_none() {
        let mut name = String::new();
        while let Some(c) = chars.next_if(|c| c.is_ascii_alphanumeric() || *c == '_') {
            name.push(c);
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

/// Parse a `$(( ... ))` arithmetic expansion up to its closing `))`
/// and fold it when every operand is a decimal integer literal.
/// Variables, bases, assignments, `++`/`--`, shifts, comparisons,
/// division or modulo by zero, and overflow stay opaque.
fn arithmetic(chars: &mut Peekable<Chars<'_>>) -> Result<Word> {
    let mut depth: i32 = 0;
    let mut expr = String::new();
    let mut closed = false;
    while let Some(&ch) = chars.peek() {
        let mut pair = chars.clone();
        if depth == 0 && pair.next_if_eq(&')').is_some() && pair.next_if_eq(&')').is_some() {
            chars.next();
            chars.next();
            closed = true;
            break;
        }
        match ch {
            '(' => depth += 1,
            ')' => {
                if depth == 0 {
                    bail!("unsupported arithmetic");
                }
                depth -= 1;
            }
            '"' | '\'' | '$' | '`' | '\\' | '\n' => bail!("unsupported arithmetic"),
            _ => {}
        }
        expr.push(ch);
        chars.next();
    }
    ensure!(closed && depth == 0, "unsupported arithmetic");
    Ok(Word::Lit(eval_arith(&expr)?.to_string()))
}

/// Evaluate a constant arithmetic expression: decimal integer
/// literals, parentheses, unary `+`/`-`, and `*` `/` `%` then
/// `+` `-`, with division and modulo truncating toward zero, as
/// bash computes. Any other token or shape is an error.
fn eval_arith(source: &str) -> Result<i64> {
    #[derive(Debug, PartialEq)]
    enum Tok {
        Num(i64),
        Plus,
        Minus,
        Star,
        Slash,
        Percent,
        Open,
        Close,
    }
    let mut toks = Vec::new();
    let mut chars = source.chars().peekable();
    while let Some(&c) = chars.peek() {
        match c {
            ' ' | '\t' => {
                chars.next();
            }
            '0'..='9' => {
                let mut text = String::new();
                while let Some(d) = chars.next_if(|d| d.is_ascii_digit()) {
                    text.push(d);
                }
                // Bash reads a leading zero as octal, so only plain
                // decimal literals fold.
                ensure!(
                    text.len() == 1 || !text.starts_with('0'),
                    "unsupported arithmetic"
                );
                toks.push(Tok::Num(
                    text.parse()
                        .map_err(|_| anyhow::anyhow!("arithmetic overflow"))?,
                ));
            }
            '+' => {
                chars.next();
                toks.push(Tok::Plus);
            }
            '-' => {
                chars.next();
                toks.push(Tok::Minus);
            }
            '*' => {
                chars.next();
                toks.push(Tok::Star);
            }
            '/' => {
                chars.next();
                toks.push(Tok::Slash);
            }
            '%' => {
                chars.next();
                toks.push(Tok::Percent);
            }
            '(' => {
                chars.next();
                toks.push(Tok::Open);
            }
            ')' => {
                chars.next();
                toks.push(Tok::Close);
            }
            _ => bail!("unsupported arithmetic"),
        }
    }
    let mut pos = 0usize;
    fn term(toks: &[Tok], pos: &mut usize) -> Result<i64> {
        let mut value = unary(toks, pos)?;
        while let Some(tok) = toks.get(*pos) {
            let (op, next) = match tok {
                Tok::Star => (Tok::Star, *pos + 1),
                Tok::Slash => (Tok::Slash, *pos + 1),
                Tok::Percent => (Tok::Percent, *pos + 1),
                _ => break,
            };
            *pos = next;
            let rhs = unary(toks, pos)?;
            value = match op {
                Tok::Star => value.checked_mul(rhs),
                Tok::Slash => {
                    if rhs == 0 {
                        None
                    } else {
                        value.checked_div(rhs)
                    }
                }
                Tok::Percent => {
                    if rhs == 0 {
                        None
                    } else {
                        value.checked_rem(rhs)
                    }
                }
                _ => bail!("unsupported arithmetic"),
            }
            .ok_or_else(|| anyhow::anyhow!("unsupported arithmetic"))?;
        }
        Ok(value)
    }
    fn unary(toks: &[Tok], pos: &mut usize) -> Result<i64> {
        match toks.get(*pos) {
            Some(Tok::Minus) => {
                *pos += 1;
                unary(toks, pos)?
                    .checked_neg()
                    .ok_or_else(|| anyhow::anyhow!("unsupported arithmetic"))
            }
            Some(Tok::Plus) => {
                *pos += 1;
                unary(toks, pos)
            }
            _ => atom(toks, pos),
        }
    }
    fn atom(toks: &[Tok], pos: &mut usize) -> Result<i64> {
        match toks.get(*pos) {
            Some(Tok::Num(n)) => {
                *pos += 1;
                Ok(*n)
            }
            Some(Tok::Open) => {
                *pos += 1;
                let value = expr(toks, pos)?;
                ensure!(
                    matches!(toks.get(*pos), Some(Tok::Close)),
                    "unsupported arithmetic"
                );
                *pos += 1;
                Ok(value)
            }
            _ => bail!("unsupported arithmetic"),
        }
    }
    fn expr(toks: &[Tok], pos: &mut usize) -> Result<i64> {
        let mut value = term(toks, pos)?;
        while let Some(tok) = toks.get(*pos) {
            let next = *pos + 1;
            match tok {
                Tok::Plus => {
                    *pos = next;
                    value = value
                        .checked_add(term(toks, pos)?)
                        .ok_or_else(|| anyhow::anyhow!("unsupported arithmetic"))?;
                }
                Tok::Minus => {
                    *pos = next;
                    value = value
                        .checked_sub(term(toks, pos)?)
                        .ok_or_else(|| anyhow::anyhow!("unsupported arithmetic"))?;
                }
                _ => break,
            }
        }
        Ok(value)
    }
    let value = expr(&toks, &mut pos)?;
    ensure!(pos == toks.len(), "unsupported arithmetic");
    Ok(value)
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
        if quote.is_none() && c == ')' {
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
