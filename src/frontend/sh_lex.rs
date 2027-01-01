use super::sh_parse::Word;
use anyhow::{Result, bail, ensure};
use std::iter::Peekable;
use std::str::Chars;

#[derive(Clone, Debug, PartialEq)]
pub enum Token {
    Word(Word),
    Op(&'static str),
    /// A heredoc redirect `<<DELIM` or `<<-DELIM` with its body.
    /// `strip_tabs` marks `<<-`; `quoted` marks a quoted delimiter,
    /// whose body is literal data. An unquoted body containing `$`
    /// or a backtick stays opaque at lex time.
    Heredoc {
        delimiter: String,
        body: String,
        strip_tabs: bool,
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

/// Read the delimiter word of a heredoc after `<<` or `<<-`. The
/// delimiter may be quoted in whole or in part (`<<'EOF'`,
/// `<<"EOF"`, `<<E'OF'`); a quoted delimiter makes the body literal.
/// An empty delimiter, or one containing a word-expansion character,
/// stays opaque.
fn heredoc_delimiter(chars: &mut Peekable<Chars<'_>>) -> Result<(String, bool)> {
    let mut delim = String::new();
    let mut quoted = false;
    let mut saw = false;
    while let Some(&c) = chars.peek() {
        if " \t\n;|&<>()".contains(c) {
            break;
        }
        saw = true;
        chars.next();
        match c {
            '\'' | '"' => {
                quoted = true;
                let mut closed = false;
                for inner in chars.by_ref() {
                    if inner == c {
                        closed = true;
                        break;
                    }
                    ensure!(!" \t\n;|&<>()".contains(inner), "heredoc delimiter");
                    delim.push(inner);
                }
                ensure!(closed, "unterminated heredoc delimiter");
            }
            '$' | '`' | '\\' => bail!("heredoc delimiter"),
            _ => delim.push(c),
        }
    }
    ensure!(saw && !delim.is_empty(), "heredoc delimiter");
    Ok((delim, quoted))
}

/// Read a heredoc body: lines until a line whose content (after
/// stripping leading tabs for `<<-`) equals the delimiter. The body
/// is the lines joined by `\n` with a trailing `\n`, exactly as the
/// shell feeds stdin. A missing terminator stays opaque, and an
/// unquoted body containing `$` or a backtick stays opaque: those
/// are expansions and command substitutions, not literal data.
fn heredoc_body(
    source: &str,
    start: usize,
    delimiter: &str,
    strip_tabs: bool,
    quoted: bool,
) -> Result<(String, usize)> {
    let mut body = String::new();
    let mut offset = start;
    while offset <= source.len() {
        let rest = &source[offset..];
        let Some(nl) = rest.find('\n') else {
            // The terminator may be the last line, with no trailing
            // newline.
            let content = if strip_tabs {
                rest.trim_start_matches('\t')
            } else {
                rest
            };
            if content == delimiter {
                return Ok((body, source.len()));
            }
            bail!("unterminated heredoc");
        };
        let line = &rest[..nl];
        let content = if strip_tabs {
            line.trim_start_matches('\t')
        } else {
            line
        };
        if content == delimiter {
            return Ok((body, offset + nl + 1));
        }
        if !quoted && (line.contains('$') || line.contains('`')) {
            bail!("dynamic heredoc body");
        }
        body.push_str(line);
        body.push('\n');
        offset += nl + 1;
    }
    bail!("unterminated heredoc")
}

pub fn lex(source: &str) -> Result<Vec<Token>> {
    ensure!(
        source.len() <= 65536 && !source.contains('\0'),
        "invalid shell source"
    );
    let mut chars = source.chars().peekable();
    let mut tokens = Vec::new();
    let mut operators = 0;
    // Heredocs pending: their bodies start at the next newline, in
    // the order the `<<` operators appear on the command line. Each
    // entry records the token index of its `<<`, so the finished
    // heredoc is inserted where the operator appeared and the parser
    // attaches it to the command that declared it, even in a pipe.
    let mut pending: Vec<(usize, String, bool, bool)> = Vec::new();
    while let Some(&c) = chars.peek() {
        ensure!(tokens.len() < 512 && operators < 32, "shell plan too large");
        if c == ' ' || c == '\t' {
            chars.next();
            continue;
        }
        // A heredoc body is data, not syntax: collect every pending
        // body in order once the newline ending the command line is
        // seen, before the next command is lexed.
        if c == '\n' && !pending.is_empty() {
            let mut next_pos =
                source.len() - chars.clone().map(|ch| ch.len_utf8()).sum::<usize>() + 1;
            chars.next();
            let mut built = Vec::with_capacity(pending.len());
            for (at, delimiter, strip_tabs, quoted) in pending.drain(..) {
                let (body, after) = heredoc_body(source, next_pos, &delimiter, strip_tabs, quoted)?;
                built.push((
                    at,
                    Token::Heredoc {
                        delimiter,
                        body,
                        strip_tabs,
                        quoted,
                    },
                ));
                next_pos = after;
            }
            // Insert in reverse index order so earlier insertions do
            // not shift the recorded positions of later ones.
            for (at, token) in built.into_iter().rev() {
                tokens.insert(at, token);
            }
            // The newline after the last terminator ends the command
            // line, exactly as a newline after an ordinary command.
            if next_pos < source.len() {
                tokens.push(Token::Op(";"));
                operators += 1;
            }
            // Resync the char iterator to the byte position after
            // the last terminator line.
            chars = source[next_pos..].chars().peekable();
            continue;
        }
        if let Some(op) = stderr_operator(&mut chars)? {
            tokens.push(Token::Op(op));
            operators += 1;
            continue;
        }
        // A heredoc operator `<<` or `<<-` starts a pending heredoc;
        // `<<<` is a herestring and stays opaque.
        if c == '<' && chars.clone().nth(1) == Some('<') {
            ensure!(chars.clone().nth(2) != Some('<'), "herestring");
            chars.next();
            chars.next();
            let strip_tabs = chars.next_if_eq(&'-').is_some();
            let (delimiter, quoted) = heredoc_delimiter(&mut chars)?;
            pending.push((tokens.len(), delimiter, strip_tabs, quoted));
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
