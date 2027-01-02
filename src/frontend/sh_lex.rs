use super::sh_parse::Word;
use anyhow::{Result, bail, ensure};
use std::iter::Peekable;
use std::str::Chars;

#[derive(Debug, PartialEq)]
pub enum Token {
    Word(Word),
    Op(&'static str),
    /// A heredoc body, attached to its `<<`/`<<-` operator by `lex`.
    Heredoc {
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

/// Read the delimiter word after `<<` or `<<-`. Returns the unquoted
/// delimiter text and whether any quote or escape made it literal.
/// A dynamic delimiter stays opaque: it may name a file the trace
/// does not record.
fn read_delim_word(chars: &mut Peekable<Chars<'_>>) -> Result<(String, bool)> {
    let mut text = String::new();
    let mut quoted = false;
    while let Some(&c) = chars.peek() {
        if " \t\r\n;|&<>()".contains(c) {
            break;
        }
        chars.next();
        match c {
            '\'' => {
                quoted = true;
                let mut closed = false;
                while let Some(&c) = chars.peek() {
                    chars.next();
                    if c == '\'' {
                        closed = true;
                        break;
                    }
                    text.push(c);
                }
                ensure!(closed, "unterminated quote");
            }
            '"' => {
                quoted = true;
                let mut closed = false;
                while let Some(&c) = chars.peek() {
                    chars.next();
                    if c == '"' {
                        closed = true;
                        break;
                    }
                    if c == '\\' {
                        let Some(&e) = chars.peek() else {
                            bail!("unterminated quote");
                        };
                        chars.next();
                        if "$\"\\\n".contains(e) {
                            ensure!(e != '\n', "line continuation");
                            text.push(e);
                        } else {
                            text.push('\\');
                            text.push(e);
                        }
                    } else {
                        text.push(c);
                    }
                }
                ensure!(closed, "unterminated quote");
            }
            '\\' => {
                quoted = true;
                let Some(e) = chars.next() else {
                    bail!("unterminated heredoc");
                };
                ensure!(e != '\n', "line continuation");
                text.push(e);
            }
            '$' | '`' => bail!("unsupported heredoc delimiter"),
            _ => text.push(c),
        }
    }
    ensure!(!text.is_empty(), "unterminated heredoc");
    Ok((text, quoted))
}

/// Whether the body holds an unescaped `$` or backtick, which an
/// unquoted heredoc expands or executes.
fn has_unescaped(body: &str, needle: char) -> bool {
    let mut chars = body.chars();
    while let Some(c) = chars.next() {
        if c == '\\' {
            chars.next();
        } else if c == needle {
            return true;
        }
    }
    false
}

/// Read heredoc bodies at the newline that ends the command line.
/// Each body runs until a line equal to its delimiter (leading tabs
/// stripped for `<<-`). A quoted delimiter makes the body constant
/// data; an unquoted body with an expansion or command substitution
/// stays opaque, since the shell would rewrite it before the
/// command sees it.
fn collect_heredoc_bodies(
    chars: &mut Peekable<Chars<'_>>,
    pending: Vec<(String, bool, bool)>,
    tokens: &mut Vec<Token>,
) -> Result<()> {
    for (delim, strip_tabs, quoted) in pending {
        let mut body = String::new();
        loop {
            let mut line = String::new();
            let mut got_newline = false;
            while let Some(&c) = chars.peek() {
                chars.next();
                if c == '\n' {
                    got_newline = true;
                    break;
                }
                line.push(c);
            }
            if chars.peek().is_none() && line.is_empty() && !got_newline {
                bail!("unterminated heredoc");
            }
            let compare = if strip_tabs {
                line.trim_start_matches('\t').to_owned()
            } else {
                line.clone()
            };
            if compare == delim {
                break;
            }
            body.push_str(&line);
            body.push('\n');
            ensure!(got_newline, "unterminated heredoc");
        }
        ensure!(
            quoted || (!has_unescaped(&body, '$') && !has_unescaped(&body, '`')),
            "unsupported heredoc expansion"
        );
        tokens.push(Token::Heredoc { body });
    }
    Ok(())
}

/// Move each heredoc body token to the `<<`/`<<-` operator that
/// opened it, so the parser sees the body where the redirection is.
fn attach_heredocs(tokens: Vec<Token>) -> Result<Vec<Token>> {
    let mut bodies = Vec::new();
    let mut rest = Vec::with_capacity(tokens.len());
    for token in tokens {
        if let Token::Heredoc { body } = token {
            bodies.push(body);
        } else {
            rest.push(token);
        }
    }
    let mut out = Vec::with_capacity(rest.len());
    let mut next = bodies.into_iter();
    for token in rest {
        if matches!(token, Token::Op("heredoc")) {
            let body = next
                .next()
                .ok_or_else(|| anyhow::anyhow!("unterminated heredoc"))?;
            out.push(Token::Heredoc { body });
        } else {
            out.push(token);
        }
    }
    ensure!(next.next().is_none(), "unterminated heredoc");
    Ok(out)
}

pub fn lex(source: &str) -> Result<Vec<Token>> {
    ensure!(
        source.len() <= 65536 && !source.contains('\0'),
        "invalid shell source"
    );
    let mut chars = source.chars().peekable();
    let mut tokens = Vec::new();
    let mut operators = 0;
    // Heredoc delimiters opened on the current line, in order:
    // (delimiter, strip leading tabs, quoted).
    let mut pending: Vec<(String, bool, bool)> = Vec::new();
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
        if c == '\n' && !pending.is_empty() {
            collect_heredoc_bodies(&mut chars, std::mem::take(&mut pending), &mut tokens)?;
            continue;
        }
        // A `;` after a heredoc delimiter ends the command, so the body
        // follows the newline that ends this line as well.
        if c == ';' && !pending.is_empty() {
            while matches!(chars.peek(), Some(' ' | '\t')) {
                chars.next();
            }
            if matches!(chars.peek(), Some('\n')) {
                chars.next();
                collect_heredoc_bodies(&mut chars, std::mem::take(&mut pending), &mut tokens)?;
            }
            // Fall through to lex the `;` itself below.
            let op = if chars.next_if_eq(&';').is_some() {
                if chars.next_if_eq(&'&').is_some() {
                    ";;&"
                } else {
                    ";;"
                }
            } else if chars.next_if_eq(&'&').is_some() {
                ";&"
            } else {
                ";"
            };
            tokens.push(Token::Op(op));
            operators += 1;
            continue;
        }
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
            '<' if chars.next_if_eq(&'<').is_some() => {
                // A heredoc opens here; its body follows the newline
                // ending this line and is attached by `attach_heredocs`.
                ensure!(chars.next_if_eq(&'<').is_none(), "unsupported heredoc");
                let strip_tabs = chars.next_if_eq(&'-').is_some();
                while matches!(chars.peek(), Some(' ' | '\t')) {
                    chars.next();
                }
                ensure!(
                    matches!(chars.peek(), Some(c) if *c != '\n'),
                    "unterminated heredoc"
                );
                let (delim, quoted) = read_delim_word(&mut chars)?;
                pending.push((delim, strip_tabs, quoted));
                tokens.push(Token::Op("heredoc"));
                operators += 1;
                continue;
            }
            '<' => "<",
            _ => bail!("background execution"),
        };
        tokens.push(Token::Op(op));
        operators += 1;
    }
    ensure!(pending.is_empty(), "unterminated heredoc");
    attach_heredocs(tokens)
}
