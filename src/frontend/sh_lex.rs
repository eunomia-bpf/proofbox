use super::sh_parse::Word;
use anyhow::{Result, bail, ensure};
use std::iter::Peekable;
use std::str::Chars;

#[derive(Debug, PartialEq)]
pub enum Token {
    Word(Word),
    Op(&'static str),
    /// A heredoc body captured at lex time, with its delimiter and
    /// whether the delimiter was quoted (an unquoted body may expand
    /// `$`, backticks and backslashes, so only quoted bodies are data).
    /// The body never reaches the parser as shell syntax; a second
    /// heredoc for one command stays opaque, like a second input.
    Heredoc {
        delimiter: String,
        quoted: bool,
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

fn variable(chars: &mut Peekable<Chars<'_>>) -> Result<Word> {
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

fn word(chars: &mut Peekable<Chars<'_>>) -> Result<Word> {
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

/// Read a heredoc delimiter after `<<` (or `<<-`): a bare word or a
/// quoted word. Returns the unquoted delimiter and whether it was quoted.
fn heredoc_delimiter(chars: &mut Peekable<Chars<'_>>) -> Result<(String, bool)> {
    let mut delim = String::new();
    let mut quoted = false;
    while let Some(&c) = chars.peek() {
        if " \t\n;|&<>".contains(c) {
            break;
        }
        chars.next();
        match c {
            '\'' | '"' => {
                quoted = true;
                let q = c;
                loop {
                    match chars.next() {
                        Some(ch) if ch == q => break,
                        Some(ch) => delim.push(ch),
                        None => bail!("unterminated quote"),
                    }
                }
            }
            '$' | '`' | '\\' => bail!("unsupported heredoc delimiter"),
            _ => delim.push(c),
        }
    }
    ensure!(!delim.is_empty(), "expected heredoc delimiter");
    Ok((delim, quoted))
}

/// Collect one pending heredoc body: lines until a line that is exactly
/// the delimiter (after stripping leading tabs for `<<-`). The body keeps
/// its trailing newline, as stdin would.
/// Collect one pending heredoc body. Returns the token and whether the
/// terminator line ended with a newline (the caller then needs a `;`
/// separator before the next command).
fn heredoc_body(
    chars: &mut Peekable<Chars<'_>>,
    delimiter: &str,
    quoted: bool,
    strip_tabs: bool,
) -> Result<(Token, bool)> {
    let mut body = String::new();
    loop {
        let mut line = String::new();
        let mut at_eof = false;
        loop {
            match chars.next() {
                Some('\n') => break,
                Some(ch) => line.push(ch),
                // A terminator on the final line counts even without a
                // trailing newline; any other EOF leaves it unterminated.
                None => {
                    at_eof = true;
                    break;
                }
            }
        }
        let trimmed = if strip_tabs {
            line.trim_start_matches('\t')
        } else {
            &line[..]
        };
        if trimmed == delimiter {
            return Ok((
                Token::Heredoc {
                    delimiter: delimiter.to_owned(),
                    quoted,
                    body,
                },
                !at_eof,
            ));
        }
        ensure!(!at_eof, "unterminated heredoc");
        body.push_str(trimmed);
        body.push('\n');
    }
}

pub fn lex(source: &str) -> Result<Vec<Token>> {
    ensure!(
        source.len() <= 65536 && !source.contains('\0'),
        "invalid shell source"
    );
    let mut chars = source.chars().peekable();
    let mut tokens = Vec::new();
    let mut operators = 0;
    // Each pending heredoc records where its body token belongs: the
    // position in `tokens` when `<<` was seen, so a separator or a
    // following command on the same line does not push the body after it.
    let mut pending: Vec<(String, bool, bool, usize)> = Vec::new();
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
        // `<<` and `<<-` open a heredoc: record the delimiter now and
        // collect its body when the line ends, so body text is data,
        // never shell syntax. `<<-` strips leading tabs; a tab-indented
        // terminator is handled by the body collector below. Fall through
        // to the operator match so a newline on this line still collects
        // the pending body.
        if c == '<' && {
            let mut probe = chars.clone();
            probe.next();
            probe.next_if_eq(&'<').is_some()
        } {
            chars.next();
            chars.next();
            let strip_tabs = chars.next_if_eq(&'-').is_some();
            let (delim, quoted) = heredoc_delimiter(&mut chars)?;
            pending.push((delim, quoted, strip_tabs, tokens.len()));
            // Only a newline can follow on this line; consume it here
            // and collect the body now, then keep lexing.
            if chars.next_if_eq(&'\n').is_some() {
                let mut inserted = 0;
                let mut terminated = false;
                while let Some((delim, quoted, strip_tabs, at)) = pending.first().cloned() {
                    pending.remove(0);
                    let (token, ended) = heredoc_body(&mut chars, &delim, quoted, strip_tabs)?;
                    tokens.insert(at + inserted, token);
                    inserted += 1;
                    terminated = terminated || ended;
                }
                // The newline after the terminator separates the next
                // command, exactly as a newline after a plain command.
                if terminated
                    && !tokens.is_empty()
                    && !matches!(tokens.last(), Some(Token::Op(";")))
                {
                    tokens.push(Token::Op(";"));
                    operators += 1;
                }
            }
            continue;
        }
        chars.next();
        let op = match c {
            '\n' => {
                // Heredoc bodies are collected when the `<<` line ends,
                // so a newline here is an ordinary separator. A pending
                // body left over means the command line ended with a
                // non-newline operator; collect it now regardless. The
                // separator still follows a collected body, so the next
                // command starts a new sequence element.
                let mut inserted = 0;
                while let Some((delim, quoted, strip_tabs, at)) = pending.first().cloned() {
                    pending.remove(0);
                    let (token, _) = heredoc_body(&mut chars, &delim, quoted, strip_tabs)?;
                    tokens.insert(at + inserted, token);
                    inserted += 1;
                }
                if tokens.is_empty() || matches!(tokens.last(), Some(Token::Op(";"))) {
                    continue;
                }
                ";"
            }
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
