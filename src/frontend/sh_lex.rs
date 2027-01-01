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

fn flush(lit: &mut String, parts: &mut Vec<Word>, glob: bool) {
    if !lit.is_empty() {
        parts.push(if glob {
            Word::Glob(std::mem::take(lit))
        } else {
            Word::Lit(std::mem::take(lit))
        });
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
    let mut glob = false;
    let mut any_glob = false;
    while let Some(&c) = chars.peek() {
        if quote.is_none() && " \t\n;|&<>".contains(c) {
            break;
        }
        chars.next();
        match (quote, c) {
            (Some(q), _) if q == c => quote = None,
            (None, '\'' | '"') => quote = Some(c),
            (Some('\''), _) => lit.push(c),
            (_, '$') => {
                flush(&mut lit, &mut parts, glob);
                glob = false;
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
            (None, '*') | (None, '?') | (None, '[') => {
                // Unquoted pathname magic. The word is kept as a glob;
                // whether a glob is acceptable is decided per command
                // in `specs::inspect`, not here.
                glob = true;
                any_glob = true;
                lit.push(c);
            }
            (Some(_), '*') | (Some(_), '?') | (Some(_), '[') => {
                // Quoted magic characters stay literal.
                lit.push(c);
            }
            (None, ']') => {
                // A `]` only closes an unquoted bracket class, whose
                // `[` already marked the word as a glob.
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
            (None, _) if !c.is_ascii_alphanumeric() && !"_./,:@%+=-~^]".contains(c) => {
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
        return Ok(if any_glob {
            Word::Glob(lit)
        } else {
            Word::Lit(lit)
        });
    }
    flush(&mut lit, &mut parts, glob);
    if parts.len() == 1 {
        Ok(parts.remove(0))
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
        if !"\n;|&<>".contains(c) {
            tokens.push(Token::Word(word(&mut chars)?));
            continue;
        }
        chars.next();
        let op = match c {
            '\n' if tokens.is_empty() || matches!(tokens.last(), Some(Token::Op(";"))) => continue,
            ';' | '\n' => ";",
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
