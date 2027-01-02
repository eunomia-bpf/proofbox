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

fn variable(chars: &mut Peekable<Chars<'_>>) -> Result<Vec<Word>> {
    if chars.next_if_eq(&'{').is_none() {
        let mut name = String::new();
        while let Some(c) = chars.next_if(|c| c.is_ascii_alphanumeric() || *c == '_') {
            name.push(c);
        }
        ensure!(identifier(&name), "unsupported expansion");
        return Ok(vec![Word::Var(name)]);
    }
    if chars.next_if_eq(&'#').is_some() {
        // `${#name}`: the length of the value, in bytes.
        let mut name = String::new();
        while let Some(c) = chars.next_if(|c| c.is_ascii_alphanumeric() || *c == '_') {
            name.push(c);
        }
        ensure!(identifier(&name), "unsupported expansion");
        ensure!(chars.next() == Some('}'), "unsupported expansion");
        return Ok(vec![Word::Length { name }]);
    }
    let mut name = String::new();
    while let Some(c) = chars.next_if(|c| c.is_ascii_alphanumeric() || *c == '_') {
        name.push(c);
    }
    ensure!(identifier(&name), "unsupported expansion");
    if chars.next_if_eq(&'}').is_some() {
        return Ok(vec![Word::Var(name)]);
    }
    if let Some('#') = chars.peek() {
        // A prefix trim: `${name#pat}` or `${name##pat}`. The
        // pattern is a literal word only; a glob pattern has many
        // match lengths and stays unsupported.
        chars.next();
        let longest = chars.next_if_eq(&'#').is_some();
        return Ok(vec![trim(chars, name, true, longest)?]);
    }
    if let Some('%') = chars.peek() {
        chars.next();
        let longest = chars.next_if_eq(&'%').is_some();
        return Ok(vec![trim(chars, name, false, longest)?]);
    }
    // Parameter expansion with a default or alternate word:
    // `${name:-word}`, `${name-word}`, `${name:+word}` and
    // `${name+word}`. The replacement word is parsed with the same
    // word rules, so nested expansions keep their structure. A brace
    // expansion inside the replacement fans it out first, exactly
    // as bash expands braces before parameters.
    let colon = chars.next_if_eq(&':').is_some();
    let use_default = match chars.next_if(|c| *c == '-' || *c == '+') {
        Some('-') => true,
        Some('+') => false,
        _ => bail!("unsupported expansion"),
    };
    let replacement = word_inner(chars, true)?;
    ensure!(chars.next() == Some('}'), "unsupported expansion");
    Ok(replacement
        .into_iter()
        .map(|replacement| Word::Default {
            name: name.clone(),
            use_default,
            colon,
            replacement: Box::new(replacement),
        })
        .collect())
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
    let [pattern] = pattern
        .into_iter()
        .collect::<Vec<_>>()
        .try_into()
        .map_err(|_| anyhow::anyhow!("unsupported expansion"))?;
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

fn word(chars: &mut Peekable<Chars<'_>>) -> Result<Vec<Word>> {
    word_inner(chars, false)
}

/// Scan a `{...}` group starting at the peeked `{`. Returns the inner
/// text and the byte offsets of its top-level commas, consuming
/// through the matching `}`. Returns `None` when the group is not a
/// brace expansion (no top-level comma and not a numeric sequence),
/// leaving the input untouched so the caller treats `{` as a literal.
fn brace_group(chars: &mut Peekable<Chars<'_>>) -> Result<Option<(String, Vec<usize>)>> {
    let mut scan = chars.clone();
    ensure!(scan.next() == Some('{'), "brace expansion");
    let mut inner = String::new();
    let mut commas = Vec::new();
    let mut depth = 1usize;
    let mut quote = None;
    while let Some(c) = scan.next() {
        match quote {
            Some('\'') => {
                inner.push(c);
                if c == '\'' {
                    quote = None;
                }
            }
            Some('"') => {
                inner.push(c);
                if c == '\\' {
                    if let Some(e) = scan.next() {
                        inner.push(e);
                    }
                } else if c == '"' {
                    quote = None;
                }
            }
            _ => match c {
                '\\' => {
                    inner.push(c);
                    if let Some(e) = scan.next() {
                        inner.push(e);
                    }
                }
                '\'' | '"' => {
                    quote = Some(c);
                    inner.push(c);
                }
                '{' => {
                    depth += 1;
                    inner.push(c);
                }
                '}' => {
                    depth -= 1;
                    if depth == 0 {
                        if commas.is_empty() && sequence_parts(&inner)?.is_none() {
                            return Ok(None);
                        }
                        *chars = scan;
                        return Ok(Some((inner, commas)));
                    }
                    inner.push(c);
                }
                ',' if depth == 1 => {
                    commas.push(inner.len());
                    inner.push(c);
                }
                _ => inner.push(c),
            },
        }
    }
    Ok(None)
}

/// Whether `s` is a decimal integer literal, with an optional sign.
fn integer_literal(s: &str) -> bool {
    let digits = s.strip_prefix(['+', '-']).unwrap_or(s);
    !digits.is_empty() && digits.bytes().all(|b| b.is_ascii_digit())
}

/// A numeric `{lo..hi[..step]}` sequence as one literal part each, or
/// `None` when `inner` is not a numeric sequence. A single-character
/// range such as `{a..z}` stays unsupported.
fn sequence_parts(inner: &str) -> Result<Option<Vec<Vec<Word>>>> {
    let pieces: Vec<&str> = inner.split("..").collect();
    if pieces.len() != 2 && pieces.len() != 3 {
        return Ok(None);
    }
    // Single-character ranges such as `{a..z}` are not modeled; a
    // single-digit numeric range such as `{1..2}` is.
    if pieces.len() == 2
        && pieces
            .iter()
            .all(|p| p.len() == 1 && !p.bytes().all(|b| b.is_ascii_digit()))
    {
        bail!("unsupported brace expansion");
    }
    if !pieces.iter().all(|p| integer_literal(p)) {
        return Ok(None);
    }
    let lo: i64 = pieces[0]
        .parse()
        .map_err(|_| anyhow::anyhow!("brace expansion"))?;
    let hi: i64 = pieces[1]
        .parse()
        .map_err(|_| anyhow::anyhow!("brace expansion"))?;
    let step: i64 = match pieces.get(2) {
        Some(s) => s.parse().map_err(|_| anyhow::anyhow!("brace expansion"))?,
        None => {
            if hi >= lo {
                1
            } else {
                -1
            }
        }
    };
    ensure!(step != 0, "unsupported brace expansion");
    let gap = hi
        .checked_sub(lo)
        .ok_or_else(|| anyhow::anyhow!("brace expansion"))?;
    let (count, advance) = if step > 0 {
        ensure!(gap >= 0, "unsupported brace expansion");
        (gap / step + 1, step)
    } else {
        ensure!(gap <= 0, "unsupported brace expansion");
        ((gap.unsigned_abs() / step.unsigned_abs() + 1) as i64, step)
    };
    ensure!(count <= 64, "brace expansion too large");
    let width = [pieces[0], pieces[1]]
        .iter()
        .map(|p| p.strip_prefix(['+', '-']).unwrap_or(p).len())
        .max()
        .unwrap_or(0);
    let padded = [pieces[0], pieces[1]].iter().any(|p| {
        let d = p.strip_prefix(['+', '-']).unwrap_or(p);
        d.len() > 1 && d.starts_with('0')
    });
    let mut out = Vec::new();
    let mut value = lo;
    for _ in 0..count {
        let text = if padded {
            let digits = format!("{value}");
            let sign = if digits.starts_with('-') { "-" } else { "" };
            let digits = digits.trim_start_matches(['-', '+']);
            format!(
                "{sign}{:0>width$}",
                digits,
                width = width.saturating_sub(sign.len())
            )
        } else {
            value.to_string()
        };
        out.push(vec![Word::Lit(text)]);
        value += advance;
    }
    Ok(Some(out))
}

/// The parts of a single word, so brace alternatives merge with the
/// literal prefix and suffix around the group.
fn word_to_parts(word: Word) -> Vec<Word> {
    match word {
        Word::Concat(parts) => parts,
        other => vec![other],
    }
}

/// The alternatives of a brace group as part lists. Each alternative
/// is lexed as a word of its own, so quotes, escapes and expansions
/// inside it keep their meaning; a nested group fans out further.
fn brace_alternatives(inner: &str, commas: Vec<usize>) -> Result<Vec<Vec<Word>>> {
    if commas.is_empty() {
        return Ok(sequence_parts(inner)?.unwrap_or_default());
    }
    let mut pieces = Vec::new();
    let mut start = 0;
    for &pos in &commas {
        pieces.push(&inner[start..pos]);
        start = pos + 1;
    }
    pieces.push(&inner[start..]);
    let mut out = Vec::new();
    for piece in pieces {
        if piece.is_empty() {
            out.push(Vec::new());
            continue;
        }
        let mut chars = piece.chars().peekable();
        let words = word_inner(&mut chars, false)?;
        ensure!(chars.next().is_none(), "unsupported brace expansion");
        if words.len() == 1 {
            out.push(word_to_parts(
                words
                    .into_iter()
                    .next()
                    .ok_or_else(|| anyhow::anyhow!("unsupported brace expansion"))?,
            ));
        } else {
            for word in words {
                out.push(word_to_parts(word));
            }
        }
    }
    Ok(out)
}

/// Collapse one accumulated variant into a word, matching the
/// historical single-word rules for globs.
fn finish_word(parts: Vec<Word>, saw_glob: bool) -> Result<Word> {
    if parts.is_empty() {
        return Ok(Word::Lit(String::new()));
    }
    if parts.len() == 1 {
        let [part] = parts
            .into_iter()
            .collect::<Vec<_>>()
            .try_into()
            .map_err(|_| anyhow::anyhow!("word"))?;
        return Ok(if saw_glob {
            match part {
                Word::Lit(s) => Word::Glob(s),
                Word::Default { .. } => bail!("unsupported expansion"),
                other => other,
            }
        } else {
            part
        });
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

/// Lex one word. When `in_default` is set, an unquoted `}` ends the
/// word without being consumed, so a `${name:-word}` replacement
/// stops at its closing brace. A brace expansion fans the word out
/// into one word per alternative, with the literal prefix and suffix
/// kept on each.
fn word_inner(chars: &mut Peekable<Chars<'_>>, in_default: bool) -> Result<Vec<Word>> {
    let mut lit = String::new();
    let mut variants: Vec<Vec<Word>> = vec![Vec::new()];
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
        if quote.is_none()
            && c == '{'
            && let Some((inner, commas)) = brace_group(chars)?
        {
            flush_variants(&mut lit, &mut variants);
            let alternatives = brace_alternatives(&inner, commas)?;
            let mut next = Vec::new();
            for variant in &variants {
                for alternative in &alternatives {
                    let mut expanded = variant.clone();
                    expanded.extend_from_slice(alternative);
                    next.push(expanded);
                }
            }
            ensure!(next.len() <= 64, "brace expansion too large");
            variants = next;
            continue;
        }
        chars.next();
        match (quote, c) {
            (Some(q), _) if q == c => quote = None,
            (None, '\'' | '"') => quote = Some(c),
            (Some('\''), _) => lit.push(c),
            (_, '$') => {
                flush_variants(&mut lit, &mut variants);
                let expanded = variable(chars)?;
                let mut next = Vec::new();
                for variant in &variants {
                    for word in &expanded {
                        let mut expanded_variant = variant.clone();
                        expanded_variant.push(word.clone());
                        next.push(expanded_variant);
                    }
                }
                ensure!(next.len() <= 64, "expansion too large");
                variants = next;
            }
            // `}` outside a default replacement is a literal mid-word,
            // as in `a}b`; a brace group that is not an expansion
            // leaves its `{` and `}` literal too.
            (None, '}') => lit.push(c),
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
            (None, '{' | '*' | '?') => {
                if c != '{' {
                    saw_glob = true;
                }
                lit.push(c);
            }
            // `~` and `^` are literal mid-word, as in `HEAD~1` and `v1^`.
            // Bash expands `~` at the start of a word and in an argument
            // that looks like an assignment, such as `a=~/f`.
            (None, '~' | '^')
                if variants.iter().all(|v| v.is_empty())
                    && (lit.is_empty() || lit.ends_with(['=', ':'])) =>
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
    if variants.iter().all(|v| v.is_empty()) && lit.bytes().all(|c| c.is_ascii_digit()) {
        ensure!(
            !matches!(chars.peek(), Some('<' | '>')) || lit.is_empty(),
            "descriptor redirection"
        );
    }
    flush_variants(&mut lit, &mut variants);
    variants
        .into_iter()
        .map(|parts| finish_word(parts, saw_glob))
        .collect()
}

fn flush_variants(lit: &mut String, variants: &mut [Vec<Word>]) {
    if !lit.is_empty() {
        let text = std::mem::take(lit);
        for variant in variants {
            variant.push(Word::Lit(text.clone()));
        }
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
        if c == '{' || c == '}' {
            let mut after = chars.clone();
            after.next();
            if after.peek().is_none_or(|d| " \t\n;|&<>(){}".contains(*d)) {
                chars.next();
                tokens.push(Token::Op(if c == '{' { "{" } else { "}" }));
                operators += 1;
                continue;
            }
        }
        if !"\n;|&<>".contains(c) {
            for word in word(&mut chars)? {
                tokens.push(Token::Word(word));
            }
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
