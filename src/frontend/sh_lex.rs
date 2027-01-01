use super::sh_parse::Word;
use anyhow::{Result, bail, ensure};
use std::iter::Peekable;
use std::str::Chars;

#[derive(Debug, PartialEq)]
pub enum Token {
    Word(Word),
    Op(&'static str),
    /// A `<<` or `<<-` heredoc: the delimiter word has been removed of
    /// quotes, `quoted` records whether any quote or backslash escaped
    /// it, and `body` is the raw text up to the delimiter line (the
    /// delimiter line itself is consumed, not emitted).
    Heredoc {
        strip_tabs: bool,
        delim: String,
        quoted: bool,
        body: String,
    },
    /// Placeholder for a heredoc whose body follows the newline. The
    /// lexer replaces it with the captured `Heredoc` once the body is
    /// read, so the token stays at the operator's position.
    HeredocPending,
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

fn variable<I: Iterator<Item = char>>(chars: &mut Peekable<I>) -> Result<Word> {
    let braced = chars.next_if_eq(&'{').is_some();
    let mut name = String::new();
    while let Some(c) = chars.next_if(|c| c.is_ascii_alphanumeric() || *c == '_') {
        name.push(c);
    }
    ensure!(
        identifier(&name) && (!braced || chars.next() == Some('}')),
        "unsupported expansion"
    );
    Ok(Word::Var(name))
}

fn word<I: Iterator<Item = char>>(chars: &mut Peekable<I>) -> Result<Word> {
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
                other => Ok(other),
            }
        } else {
            Ok(part)
        };
    }
    if saw_glob {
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

/// Read a heredoc operator (`<<` or `<<-`) at the start of a token, with its
/// delimiter word. The delimiter is a word with quotes removed: `<<'EOF'`,
/// `<<"EOF"` and `<<\EOF` are all quoted delimiters, which keep the body
/// literal. A backslash-escaped character in an unquoted delimiter also
/// quotes it. An empty delimiter is refused. The delimiter may touch the
/// operator or follow spaces.
fn heredoc_operator(chars: &mut Peekable<Chars<'_>>) -> Result<Option<(bool, String, bool)>> {
    let mut rest = chars.clone();
    if rest.next() != Some('<') || rest.next() != Some('<') {
        return Ok(None);
    }
    let strip_tabs = rest.next_if_eq(&'-').is_some();
    while matches!(rest.peek(), Some(' ' | '\t')) {
        rest.next();
    }
    let mut delim = String::new();
    let mut quoted = false;
    loop {
        // Peek, do not consume: the newline that ends the command line
        // must stay for the `'\n'` arm to capture the body.
        match rest.peek() {
            None | Some(' ' | '\t' | '\n' | ';' | '|' | '&' | '<' | '>') => break,
            Some('\'') => {
                rest.next();
                quoted = true;
                loop {
                    match rest.next() {
                        None => bail!("unterminated quote"),
                        Some('\'') => break,
                        Some(c) => delim.push(c),
                    }
                }
            }
            Some('"') => {
                rest.next();
                quoted = true;
                loop {
                    match rest.next() {
                        None => bail!("unterminated quote"),
                        Some('"') => break,
                        Some('\\') => {
                            quoted = true;
                            match rest.next() {
                                None => bail!("unterminated escape"),
                                Some(c) => delim.push(c),
                            }
                        }
                        Some(c) => delim.push(c),
                    }
                }
            }
            Some('\\') => {
                rest.next();
                quoted = true;
                match rest.next() {
                    None => bail!("unterminated escape"),
                    Some(c) => delim.push(c),
                }
            }
            Some(_) => {
                if let Some(c) = rest.next() {
                    delim.push(c);
                }
            }
        }
    }
    ensure!(!delim.is_empty(), "missing heredoc delimiter");
    *chars = rest;
    Ok(Some((strip_tabs, delim, quoted)))
}

/// Capture the heredoc body starting at the current position: lines up to
/// the first line that, after optional leading tabs when `strip_tabs` is
/// set, equals the delimiter. The delimiter line is consumed. Leading
/// tabs are stripped from every body line when `strip_tabs` is set. A
/// missing terminator is refused.
fn heredoc_body(
    chars: &mut Peekable<Chars<'_>>,
    strip_tabs: bool,
    delim: &str,
) -> Result<(String, String)> {
    let mut body = String::new();
    loop {
        let mut line = String::new();
        let mut rest = String::new();
        while let Some(&c) = chars.peek() {
            if c == '\n' {
                chars.next();
                break;
            }
            // A separator after the delimiter ends the delimiter line.
            // The separator and everything after it belongs to the next
            // command, so it is returned unconsumed (except the
            // separator itself is included in `rest`).
            if !line.is_empty() && line == delim && " \t;|&<>".contains(c) {
                rest.push(c);
                chars.next();
                break;
            }
            line.push(c);
            chars.next();
        }
        if line.is_empty() && chars.peek().is_none() {
            bail!("unterminated heredoc");
        }
        let stripped = if strip_tabs {
            line.trim_start_matches('\t')
        } else {
            line.as_str()
        };
        if stripped == delim {
            return Ok((body, rest));
        }
        body.push_str(if strip_tabs { stripped } else { &line });
        body.push('\n');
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
    let mut pending_heredocs: Vec<(bool, String, bool)> = Vec::new();
    // Text pushed back by heredoc_body (the tail of a delimiter line
    // that carried the next command) is lexed before `chars`.
    let mut pending_prefix: std::collections::VecDeque<char> = std::collections::VecDeque::new();
    while pending_prefix.front().is_some() || chars.peek().is_some() {
        ensure!(tokens.len() < 512 && operators < 32, "shell plan too large");
        let Some(c) = pending_prefix.front().copied().or_else(|| chars.peek().copied()) else {
            break;
        };
        // Consume the current character: from the prefix stack when
        // one is active, else from the source stream.

        // The next character of the combined stream (prefix stack
        // first), without consuming it.
        macro_rules! peek_next {
            () => {
                match pending_prefix.front().copied().or_else(|| {
                    if pending_prefix.is_empty() {
                        chars.peek().copied()
                    } else {
                        None
                    }
                }) {
                    Some(ch) => Some(ch),
                    None => None,
                }
            };
        }
        // Consume a character equal to `w`, if it is next.
        macro_rules! take_next {
            ($w:expr) => {
                if peek_next!() == Some($w) {
                    if !pending_prefix.is_empty() {
                        pending_prefix.pop_front();
                    } else {
                        chars.next();
                    }
                    true
                } else {
                    false
                }
            };
        }
        macro_rules! advance {
            () => {
                if pending_prefix.pop_front().is_some() {
                } else {
                    chars.next();
                }
            };
        }
        if c == ' ' || c == '\t' {
            advance!();
            continue;
        }
        if let Some(op) = stderr_operator(&mut chars)? {
            tokens.push(Token::Op(op));
            operators += 1;
            continue;
        }
        // A `<<` at a token boundary is a heredoc operator (`<` never
        // starts a word). Its body follows the newline that ends the
        // command line, so only the operator and delimiter are
        // consumed here; the body is captured in the `'\n'` arm.
        if let Some((strip_tabs, delim, quoted)) = heredoc_operator(&mut chars)? {
            pending_heredocs.push((strip_tabs, delim, quoted));
            tokens.push(Token::HeredocPending);
            operators += 1;
            continue;
        }
        // `[`, `]`, `!` are literal as whole words. Within a word they can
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
            advance!();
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
            advance!();
            tokens.push(Token::Op(if c == '{' { "{" } else { "}" }));
            operators += 1;
            continue;
        }
        if !"\n;|&<>".contains(c) {
            if !pending_prefix.is_empty() {
                // The word may straddle the prefix and the source.
                let mut combined: Vec<char> = pending_prefix.iter().copied().collect();
                combined.extend(chars.clone());
                let mut stream = combined.into_iter().peekable();
                let w = word(&mut stream)?;
                pending_prefix = stream.collect();
                tokens.push(Token::Word(w));
            } else {
                tokens.push(Token::Word(word(&mut chars)?));
            }
            continue;
        }
        advance!();
        let op = match c {
            '\n' if tokens.is_empty() || matches!(tokens.last(), Some(Token::Op(";"))) => continue,
            ';' => {
                if take_next!(';') {
                    if take_next!('&') { ";;&" } else { ";;" }
                } else if take_next!('&') {
                    ";&"
                } else {
                    ";"
                }
            }
            '\n' => {
                if !pending_heredocs.is_empty() {
                    // End of the command line: the bodies follow, in the
                    // order their operators appeared. A pending heredoc
                    // with no newline after the command (end of source)
                    // is refused below.
                    let pending = std::mem::take(&mut pending_heredocs);
                    let mut captured = pending
                        .into_iter()
                        .map(|(strip_tabs, delim, quoted)| {
                            let (body, rest) = heredoc_body(&mut chars, strip_tabs, &delim)?;
                            if !rest.is_empty() {
                                pending_prefix = rest.chars().collect();
                            }
                            Ok(Token::Heredoc {
                                strip_tabs,
                                delim,
                                quoted,
                                body,
                            })
                        })
                        .collect::<Result<Vec<_>>>()?;
                    for tok in tokens.iter_mut() {
                        if let Token::HeredocPending = tok {
                            *tok = captured.remove(0);
                        }
                    }
                    ensure!(captured.is_empty(), "heredoc placeholder without operator");
                    // A delimiter-line tail (`EOF; echo done`) supplies
                    // its own separator; only a bare delimiter line
                    // needs the line break emitted here.
                    if pending_prefix.is_empty() {
                        tokens.push(Token::Op(";"));
                        operators += 1;
                    }
                    continue;
                }
                ";"
            }
            '&' if take_next!('&') => "&&",
            '|' if take_next!('|') => "||",
            '|' => "|",
            '>' if take_next!('>') => ">>",
            '>' => ">",
            '<' => "<",
            _ => bail!("background execution"),
        };
        tokens.push(Token::Op(op));
        operators += 1;
    }
    ensure!(pending_heredocs.is_empty(), "unterminated heredoc");
    Ok(tokens)
}
