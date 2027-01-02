use super::sh_parse::Word;
use anyhow::{Result, bail, ensure};
use std::str::Chars;
use std::{collections::VecDeque, iter::Peekable};

#[derive(Debug, PartialEq)]
pub enum Token {
    Word(Word),
    Op(&'static str),
    /// A completed heredoc body, in order after the command line
    /// that named its delimiter. `quoted` records a quoted
    /// delimiter, which disables shell expansion of the body.
    Heredoc {
        body: String,
        quoted: bool,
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

fn variable(chars: &mut Peekable<Chars<'_>>) -> Result<Word> {
    if chars.next_if_eq(&'{').is_none() {
        let mut name = String::new();
        while let Some(c) = chars.next_if(|c| c.is_ascii_alphanumeric() || *c == '_') {
            name.push(c);
        }
        ensure!(identifier(&name), "unsupported expansion");
        return Ok(Word::Var(name));
    }
    let mut name = String::new();
    while let Some(c) = chars.next_if(|c| c.is_ascii_alphanumeric() || *c == '_') {
        name.push(c);
    }
    ensure!(identifier(&name), "unsupported expansion");
    if chars.next_if_eq(&'}').is_some() {
        return Ok(Word::Var(name));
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

/// Parse a heredoc delimiter word at the start of `chars`: bare,
/// single- or double-quoted, or backslash-escaped. Quoting is
/// recorded, since the shell expands an unquoted body but not a
/// quoted one. The delimiter must be a plain identifier.
fn heredoc_delimiter(chars: &mut Peekable<Chars<'_>>) -> Result<(String, bool)> {
    while matches!(chars.peek(), Some(' ' | '\t')) {
        chars.next();
    }
    let mut name = String::new();
    let mut quoted = false;
    loop {
        match chars.peek() {
            Some('\'') | Some('"') => {
                quoted = true;
                let q = chars
                    .next()
                    .ok_or_else(|| anyhow::anyhow!("unsupported heredoc"))?;
                loop {
                    match chars.next() {
                        Some(c) if c == q => break,
                        Some(c) => name.push(c),
                        None => bail!("unsupported heredoc"),
                    }
                }
            }
            Some('\\') => {
                quoted = true;
                chars.next();
                match chars.next() {
                    Some(c) => name.push(c),
                    None => bail!("unsupported heredoc"),
                }
            }
            Some(c) => {
                if c.is_ascii_alphanumeric() || *c == '_' {
                    name.push(*c);
                    chars.next();
                } else {
                    break;
                }
            }
            _ => break,
        }
    }
    ensure!(!name.is_empty() && identifier(&name), "unsupported heredoc");
    Ok((name, quoted))
}

pub fn lex(source: &str) -> Result<Vec<Token>> {
    ensure!(
        source.len() <= 65536 && !source.contains('\0'),
        "invalid shell source"
    );
    // Pass 1: collect heredoc bodies, replacing each body line with
    // a blank line. The rewritten source keeps every other line in
    // place, so the ordinary lexer sees the command line with its
    // `<<` operator intact; pass 2 substitutes the collected body
    // for that operator.
    struct Collected {
        delimiter: String,
        strip_tabs: bool,
        quoted: bool,
        body: String,
    }
    let mut rewritten = String::with_capacity(source.len());
    let mut collected: VecDeque<Collected> = VecDeque::new();
    let mut pending: VecDeque<Collected> = VecDeque::new();
    for raw in source.split_inclusive('\n') {
        let line = raw.strip_suffix('\n').unwrap_or(raw);
        if let Some(head) = pending.front() {
            let probe = if head.strip_tabs {
                line.trim_start_matches('\t')
            } else {
                line
            };
            if probe == head.delimiter {
                let done = pending
                    .pop_front()
                    .ok_or_else(|| anyhow::anyhow!("unterminated heredoc"))?;
                collected.push_back(done);
                rewritten.push('\n');
            } else {
                let head = pending
                    .front_mut()
                    .ok_or_else(|| anyhow::anyhow!("unterminated heredoc"))?;
                head.body.push_str(if head.strip_tabs {
                    line.trim_start_matches('\t')
                } else {
                    line
                });
                head.body.push('\n');
                rewritten.push('\n');
            }
            continue;
        }
        rewritten.push_str(line);
        rewritten.push('\n');
        // Scan this command line for `<<`/`<<-` outside quotes.
        let mut chars = line.chars().peekable();
        while let Some(&c) = chars.peek() {
            if c == '\'' || c == '"' {
                let q = chars
                    .next()
                    .ok_or_else(|| anyhow::anyhow!("unterminated quote"))?;
                for d in chars.by_ref() {
                    if d == q {
                        break;
                    }
                }
                continue;
            }
            if c == '\\' {
                chars.next();
                chars.next();
                continue;
            }
            if c == '<' && chars.clone().nth(1) == Some('<') && chars.clone().nth(2) != Some('<') {
                chars.next();
                chars.next();
                let strip_tabs = chars.next_if_eq(&'-').is_some();
                let (delimiter, quoted) = heredoc_delimiter(&mut chars)?;
                pending.push_back(Collected {
                    delimiter,
                    strip_tabs,
                    quoted,
                    body: String::new(),
                });
                continue;
            }
            chars.next();
        }
    }
    ensure!(pending.is_empty(), "unterminated heredoc");
    // Pass 2: lex the rewritten source, substituting each
    // collected heredoc for its `<<` operator in order.
    let mut tokens = Vec::new();
    let mut operators = 0;
    let mut chars = rewritten.chars().peekable();
    let mut pending: VecDeque<Collected> = collected;
    while let Some(&c) = chars.peek() {
        ensure!(tokens.len() < 512 && operators < 32, "shell plan too large");
        if c == ' ' || c == '\t' {
            chars.next();
            continue;
        }
        if c == '<' && chars.clone().nth(1) == Some('<') && chars.clone().nth(2) != Some('<') {
            ensure!(
                !matches!(tokens.last(), Some(Token::Word(Word::Lit(s)))
                    if !s.is_empty() && s.bytes().all(|b| b.is_ascii_digit())),
                "unsupported heredoc"
            );
            chars.next();
            chars.next();
            chars.next_if_eq(&'-');
            let (_delimiter, _quoted) = heredoc_delimiter(&mut chars)?;
            let body = pending
                .pop_front()
                .ok_or_else(|| anyhow::anyhow!("unsupported heredoc"))?;
            tokens.push(Token::Heredoc {
                body: body.body,
                quoted: body.quoted,
            });
            operators += 1;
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
    ensure!(pending.is_empty(), "unterminated heredoc");
    Ok(tokens)
}
