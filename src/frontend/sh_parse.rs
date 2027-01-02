use super::{
    py_parse::Python,
    sh_lex::{Token, identifier, lex},
    specs,
};
use anyhow::{Result, bail, ensure};
use serde::Serialize;
use std::{iter::Peekable, vec::IntoIter};

#[derive(Clone, Debug, PartialEq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Word {
    Lit(String),
    Var(String),
    Concat(Vec<Word>),
    /// An unquoted `*` or `?` in a literal. Only `case` patterns
    /// accept this; every other position rejects it.
    Glob(String),
    /// A `${name:-word}`, `${name-word}`, `${name:+word}` or
    /// `${name+word}` parameter expansion. `use_default` is true
    /// for `-`, false for `+`; `colon` records the `:` form, which
    /// treats an empty value as unset.
    Default {
        name: String,
        use_default: bool,
        colon: bool,
        replacement: Box<Word>,
    },
}

impl Word {
    pub fn literal(&self) -> Result<&str> {
        match self {
            Word::Lit(text) => Ok(text),
            _ => bail!("dynamic word"),
        }
    }
}

#[derive(Serialize)]
pub struct Redir {
    pub kind: &'static str,
    pub target: Word,
}

#[derive(Serialize)]
#[serde(tag = "op", rename_all = "snake_case")]
pub enum Sh {
    Simple {
        cmd: Word,
        args: Vec<Word>,
        redirects: Vec<Redir>,
        env_assigns: Vec<(String, Word)>,
        #[serde(skip_serializing_if = "Option::is_none")]
        embedded_py: Option<Python>,
    },
    Pipe {
        left: Box<Sh>,
        right: Box<Sh>,
    },
    And {
        left: Box<Sh>,
        right: Box<Sh>,
    },
    Subshell {
        child: Box<Sh>,
    },
    Neg {
        child: Box<Sh>,
    },
    Or {
        left: Box<Sh>,
        right: Box<Sh>,
    },
    Seq {
        left: Box<Sh>,
        right: Box<Sh>,
    },
    ForIn {
        var: String,
        items: Vec<Word>,
        body: Box<Sh>,
    },
    IfElse {
        cond: Box<Sh>,
        then_branch: Box<Sh>,
        else_branch: Box<Sh>,
    },
    WhileDo {
        cond: Box<Sh>,
        body: Box<Sh>,
    },
    Opaque {
        reason: String,
    },
}

pub fn parse(source: &str) -> Sh {
    fn program(source: &str) -> Result<Sh> {
        let mut parser = Parser {
            tokens: lex(source)?.into_iter().peekable(),
            depth: 0,
            loops: Vec::new(),
        };
        let tree = parser.sequence(&[])?;
        ensure!(parser.tokens.next().is_none(), "unexpected trailing syntax");
        Ok(tree)
    }
    program(source).unwrap_or_else(|e| Sh::Opaque {
        reason: e.to_string(),
    })
}

struct Parser {
    tokens: Peekable<IntoIter<Token>>,
    depth: usize,
    /// Names bound by enclosing `for` loops, innermost last. The
    /// checker binds a loop variable for each item, so a
    /// `${name-op}` word for one of these names is decided by the
    /// checker from the bound value.
    loops: Vec<String>,
}

impl Parser {
    fn take(&mut self, op: &str) -> bool {
        self.tokens
            .next_if(|t| matches!(t, Token::Op(s) if *s == op))
            .is_some()
    }

    fn keyword(&mut self, name: &str) -> bool {
        self.tokens
            .next_if(|t| matches!(t, Token::Word(Word::Lit(s)) if s == name))
            .is_some()
    }
}

impl Parser {
    fn arith_token(&mut self) -> Option<String> {
        match self.tokens.next_if(|t| matches!(t, Token::Arith(_))) {
            Some(Token::Arith(expr)) => Some(expr),
            _ => None,
        }
    }

    fn arith_redirects(&mut self) -> Result<Vec<Redir>> {
        let mut redirects = Vec::new();
        while let Some(token) = self.tokens.peek() {
            let kind = match token {
                Token::Op("<") => "in",
                Token::Op(">") => "out",
                Token::Op(">>") => "append",
                Token::Op("2>") => "err_out",
                Token::Op("2>>") => "err_append",
                Token::Op("2>&1") => "err_merge",
                _ => break,
            };
            self.tokens.next();
            ensure!(
                !kind.starts_with("err_")
                    || !redirects.iter().any(|r: &Redir| r.kind.starts_with("err_")),
                "duplicate stderr redirection"
            );
            let target = if kind == "err_merge" {
                Word::Lit("1".to_owned())
            } else {
                self.word()?
            };
            redirects.push(Redir { kind, target });
        }
        Ok(redirects)
    }
}

/// The inert command an arithmetic command lowers to: it opens no
/// files, so a bare `(( expr ))` needs no checker rule of its own.
fn inert_true() -> Sh {
    Sh::Simple {
        cmd: Word::Lit("true".to_owned()),
        args: Vec::new(),
        redirects: Vec::new(),
        env_assigns: Vec::new(),
        embedded_py: None,
    }
}

/// Validate an arithmetic expression without evaluating it: names,
/// numeric literals, operators and balanced parentheses only. The
/// checker never sees the value, so every well-formed expression —
/// assignment, increment, comparison, ternary — is one generic rule,
/// and a malformed one stays opaque. Quotes, expansions and command
/// substitution never reach here; the lexer rejects them.
fn valid_arith(expr: &str) -> bool {
    let chars: Vec<char> = expr.chars().collect();
    let mut i = 0;
    let mut depth: i32 = 0;
    let mut expect_operand = true;
    while i < chars.len() {
        let c = chars[i];
        if c.is_whitespace() {
            i += 1;
            continue;
        }
        if c.is_ascii_alphabetic() || c == '_' {
            if !expect_operand {
                return false;
            }
            while i < chars.len() && (chars[i].is_ascii_alphanumeric() || chars[i] == '_') {
                i += 1;
            }
            expect_operand = false;
            continue;
        }
        if c.is_ascii_digit() {
            if !expect_operand {
                return false;
            }
            if c == '0'
                && i + 1 < chars.len()
                && (chars[i + 1] == 'x' || chars[i + 1] == 'X')
                && i + 2 < chars.len()
                && chars[i + 2].is_ascii_hexdigit()
            {
                i += 2;
                while i < chars.len() && chars[i].is_ascii_hexdigit() {
                    i += 1;
                }
            } else if c == '0'
                && i + 1 < chars.len()
                && (chars[i + 1] == 'b' || chars[i + 1] == 'B')
                && i + 2 < chars.len()
                && (chars[i + 2] == '0' || chars[i + 2] == '1')
            {
                i += 2;
                while i < chars.len() && (chars[i] == '0' || chars[i] == '1') {
                    i += 1;
                }
            } else {
                while i < chars.len() && chars[i].is_ascii_digit() {
                    i += 1;
                }
                if i < chars.len() && (chars[i] == 'e' || chars[i] == 'E') {
                    let mut j = i + 1;
                    if j < chars.len() && (chars[j] == '+' || chars[j] == '-') {
                        j += 1;
                    }
                    if j < chars.len() && chars[j].is_ascii_digit() {
                        i = j;
                        while i < chars.len() && chars[i].is_ascii_digit() {
                            i += 1;
                        }
                    }
                }
            }
            expect_operand = false;
            continue;
        }
        let pair = |n: &str| chars[i..].iter().take(n.len()).collect::<String>() == n;
        if pair("<<=") || pair(">>=") || pair("**=") {
            i += 3;
            expect_operand = true;
            continue;
        }
        if pair("++") || pair("--") {
            i += 2;
            expect_operand = false;
            continue;
        }
        if [
            "<<", ">>", "<=", ">=", "==", "!=", "&&", "||", "+=", "-=", "*=", "/=", "%=", "&=",
            "|=", "^=", "**",
        ]
        .iter()
        .any(|op| pair(op))
        {
            i += 2;
            expect_operand = true;
            continue;
        }
        match c {
            '(' => {
                if !expect_operand {
                    return false;
                }
                depth += 1;
                expect_operand = true;
            }
            ')' => {
                if expect_operand || depth == 0 {
                    return false;
                }
                depth -= 1;
                expect_operand = false;
            }
            '+' | '-' | '*' | '/' | '%' | '<' | '>' | '=' | '&' | '|' | '^' | '!' | '~' | '?'
            | ':' | ',' => expect_operand = true,
            _ => return false,
        }
        i += 1;
    }
    depth == 0 && !expect_operand
}

impl Parser {
    /// A word outside a `case` pattern. Bash expands an unquoted `*` or `?`
    /// there to file names, which the checker does not model.
    fn word(&mut self) -> Result<Word> {
        let word = self.pattern_or_word()?;
        ensure!(!matches!(word, Word::Glob(_)), "glob outside case pattern");
        self.resolve(word)
    }

    /// A `${name:-word}` and its siblings stay in the IR: the
    /// checker evaluates them from the environment it binds, so
    /// loop variables and caller values take the same rule.
    fn resolve(&mut self, word: Word) -> Result<Word> {
        match word {
            Word::Concat(parts) => Ok(Word::Concat(
                parts
                    .into_iter()
                    .map(|part| self.resolve(part))
                    .collect::<Result<Vec<_>>>()?,
            )),
            other => Ok(other),
        }
    }

    fn pattern_or_word(&mut self) -> Result<Word> {
        match self.tokens.next() {
            Some(Token::Word(word)) => Ok(word),
            _ => bail!("expected shell word"),
        }
    }

    fn sequence(&mut self, stops: &[&str]) -> Result<Sh> {
        ensure!(self.depth < 16, "shell nesting too deep");
        self.depth += 1;
        let mut tree = self.logical()?;
        while self.take(";") {
            if self.tokens.peek().is_none()
                || matches!(self.tokens.peek(), Some(Token::Word(Word::Lit(s))) if stops.contains(&s.as_str()))
                || matches!(self.tokens.peek(), Some(Token::Op(s)) if stops.contains(s))
            {
                break;
            }
            tree = Sh::Seq {
                left: Box::new(tree),
                right: Box::new(self.logical()?),
            };
        }
        self.depth -= 1;
        Ok(tree)
    }

    fn logical(&mut self) -> Result<Sh> {
        let mut tree = self.pipeline()?;
        loop {
            tree = if self.take("&&") {
                Sh::And {
                    left: Box::new(tree),
                    right: Box::new(self.pipeline()?),
                }
            } else if self.take("||") {
                Sh::Or {
                    left: Box::new(tree),
                    right: Box::new(self.pipeline()?),
                }
            } else {
                return Ok(tree);
            };
        }
    }

    fn pipeline(&mut self) -> Result<Sh> {
        // A leading whole-word `!` negates the pipeline that follows it
        // (POSIX). It changes only the exit status, never the effects,
        // so the checker evaluates the operand unchanged. A lone `!`
        // falls through to `command`, which finds no word and fails.
        if self
            .tokens
            .next_if(|t| matches!(t, Token::Word(Word::Lit(s)) if s == "!"))
            .is_some()
        {
            return Ok(Sh::Neg {
                child: Box::new(self.pipeline()?),
            });
        }
        // `time`, `command` and `builtin` only change how the pipeline
        // that follows is launched or timed, never what it does, so
        // they desugar to the wrapped pipeline and the checker decides
        // its effects unchanged. `time` takes only its `-p` and `-v`
        // format flags here; `command` and `builtin` take none, so a
        // `-p` PATH override (which can resolve a different binary)
        // stays opaque. The wrappers repeat and compose with `!`,
        // and a bare wrapper falls through to `command`, which finds
        // no word and fails. `exec` is not a wrapper in this sense: it
        // replaces the shell process, so it stays opaque.
        if self.keyword("time") {
            while self.keyword("-p") || self.keyword("-v") {}
            return self.pipeline();
        }
        if self.keyword("command") || self.keyword("builtin") {
            return self.pipeline();
        }
        let mut tree = self.command()?;
        while self.take("|") {
            tree = Sh::Pipe {
                left: Box::new(tree),
                right: Box::new(self.command()?),
            };
        }
        Ok(tree)
    }

    fn command(&mut self) -> Result<Sh> {
        // `{ …; }` runs in the current shell, so it is the inner
        // sequence. `( … )` needs a node, because a `cd` in a subshell
        // must not move the commands that follow it.
        // A redirection on the group itself is not modeled:
        // the next token after the closing delimiter is left to the
        // enclosing context, which refuses a stray operator.
        if self.take("(") {
            let child = Box::new(self.sequence(&[")"])?);
            ensure!(self.take(")"), "expected )");
            return Ok(Sh::Subshell { child });
        }
        if self.take("{") {
            let tree = self.sequence(&["}"])?;
            ensure!(self.take("}"), "expected }}");
            return Ok(tree);
        }
        if self.keyword("for") {
            // `for ((init; cond; incr))` is a `while` whose condition
            // never opens a file: lower it to `whileDo` with an inert
            // condition, so the checker evaluates the body once, exactly
            // as for `while`. Empty clauses are allowed, as in bash.
            if let Some(expr) = self.arith_token() {
                let clauses: Vec<&str> = expr.split(';').collect();
                ensure!(clauses.len() == 3, "expected three arithmetic clauses");
                for clause in &clauses {
                    if !clause.trim().is_empty() {
                        ensure!(valid_arith(clause), "unsupported arithmetic");
                    }
                }
                self.take(";");
                ensure!(self.keyword("do"), "expected do");
                self.take(";");
                let body = Box::new(self.sequence(&["done"])?);
                ensure!(self.keyword("done"), "expected done");
                return Ok(Sh::WhileDo {
                    cond: Box::new(inert_true()),
                    body,
                });
            }
            let var = self.word()?.literal()?.to_owned();
            ensure!(
                identifier(&var) && self.keyword("in"),
                "expected for name in"
            );
            let mut items = Vec::new();
            while !self.take(";") {
                items.push(self.word()?);
            }
            ensure!(self.keyword("do"), "expected do");
            self.take(";");
            self.loops.push(var.clone());
            let body = Box::new(self.sequence(&["done"])?);
            self.loops.pop();
            ensure!(self.keyword("done"), "expected done");
            return Ok(Sh::ForIn { var, items, body });
        }
        if self.keyword("case") {
            // A `case` item runs when one of its literal patterns matches
            // the subject. Desugar to nested `ifElse` nodes whose
            // conditions are `test "$subject" = pattern` chains joined
            // by `-o`, so the checker's existing `ifElse`
            // over-approximation evaluates every arm in order. The
            // subject word is reused verbatim; a `cd` in any arm stays
            // refused by the existing `cdOk` rule. `;;` ends an arm,
            // `;;&` falls through to the next arm and `;&` to the next
            // arm's body: both re-dispatch on the same subject, so a
            // fall-through arm is modeled by re-testing its patterns.
            // A `*)` default is just a literal pattern, and an arm
            // with no `;;` runs into the next arm, which the same
            // nesting models. Dynamic subjects, `|` inside a pattern
            // list handled as separate patterns, and missing `esac`
            // stay opaque.
            let subject = self.word()?;
            ensure!(self.keyword("in"), "expected case in");
            self.take(";");
            // Collect arms until `esac`. A pattern is a literal word,
            // optionally with unquoted `*`/`?` glob characters; a
            // variable or concatenation pattern stays opaque.
            fn pattern_word(parser: &mut Parser) -> Result<Word> {
                match parser.pattern_or_word()? {
                    Word::Lit(s) => Ok(Word::Lit(s)),
                    Word::Glob(s) => Ok(Word::Glob(s)),
                    _ => bail!("unsupported case pattern"),
                }
            }
            let mut arms: Vec<(Vec<Word>, Sh)> = Vec::new();
            loop {
                if self.keyword("esac") {
                    break;
                }
                let mut patterns = Vec::new();
                loop {
                    patterns.push(pattern_word(self)?);
                    if self.take("|") {
                        continue;
                    }
                    break;
                }
                ensure!(self.take(")"), "expected )");
                let body = self.sequence(&["esac"])?;
                // A fall-through terminator re-dispatches on the same
                // subject; the nested chain below re-tests the
                // remaining arms, so no arm's effects drop. A body
                // that runs straight into `esac` has no terminator.
                if !(self.take(";;&") || self.take(";&") || self.take(";;")) {
                    ensure!(
                        matches!(self.tokens.peek(), Some(Token::Word(Word::Lit(s))) if s == "esac"),
                        "expected case terminator"
                    );
                }
                arms.push((patterns, body));
            }
            // Fold the arms into nested `ifElse` nodes, last first.
            // A `;;` arm leaves the rest of the chain as the else
            // branch, exactly like `elif`; a `;;&` or `;&` arm is
            // approximated by evaluating the remaining arms in the
            // else branch too, so no arm's effects are dropped.
            let mut chain: Sh = Sh::Simple {
                cmd: Word::Lit("true".to_owned()),
                args: Vec::new(),
                redirects: Vec::new(),
                env_assigns: Vec::new(),
                embedded_py: None,
            };
            for (patterns, body) in arms.into_iter().rev() {
                let mut cond_args: Vec<Word> = Vec::new();
                for (i, pat) in patterns.iter().enumerate() {
                    if i > 0 {
                        cond_args.push(Word::Lit("-o".to_owned()));
                    }
                    cond_args.push(subject.clone());
                    cond_args.push(Word::Lit("=".to_owned()));
                    cond_args.push(pat.clone());
                }
                // Convert a `Glob` pattern to its literal text for the
                // `test` condition; the pattern is never matched by
                // the checker, only its literal form is recorded.
                let cond_args: Vec<Word> = cond_args
                    .into_iter()
                    .map(|w| match w {
                        Word::Glob(s) => Word::Lit(s),
                        other => other,
                    })
                    .collect();
                let cond = Box::new(Sh::Simple {
                    cmd: Word::Lit("test".to_owned()),
                    args: cond_args,
                    redirects: Vec::new(),
                    env_assigns: Vec::new(),
                    embedded_py: None,
                });
                chain = Sh::IfElse {
                    cond,
                    then_branch: Box::new(body),
                    else_branch: Box::new(chain),
                };
            }
            return Ok(chain);
        }
        if self.keyword("if") {
            // `elif` and an omitted `else` desugar to nested `ifElse`
            // nodes; an omitted `else` becomes the inert `true` command,
            // whose checker events are empty, so the trace is unchanged.
            // Only the outermost call consumes the closing `fi`; a
            // nested `elif` leaves it for the caller.
            fn parse_if(parser: &mut Parser, outermost: bool) -> Result<Sh> {
                let cond = Box::new(parser.sequence(&["then"])?);
                ensure!(parser.keyword("then"), "expected then");
                parser.take(";");
                let then_branch = Box::new(parser.sequence(&["else", "elif", "fi"])?);
                parser.take(";");
                let else_branch = if parser.keyword("else") {
                    parser.take(";");
                    Box::new(parser.sequence(&["fi"])?)
                } else if parser.keyword("elif") {
                    Box::new(parse_if(parser, false)?)
                } else {
                    Box::new(Sh::Simple {
                        cmd: Word::Lit("true".to_owned()),
                        args: Vec::new(),
                        redirects: Vec::new(),
                        env_assigns: Vec::new(),
                        embedded_py: None,
                    })
                };
                if outermost {
                    ensure!(parser.keyword("fi"), "expected fi");
                }
                Ok(Sh::IfElse {
                    cond,
                    then_branch,
                    else_branch,
                })
            }
            return parse_if(self, true);
        }
        // `while`/`until` are both a condition followed by a body.
        // `until` runs the body while the condition fails, so it is the
        // same node with the condition negated: `!` changes only the
        // exit status, never the effects the checker reports.
        if self.keyword("until") {
            let cond = Box::new(self.sequence(&["do"])?);
            ensure!(self.keyword("do"), "expected do");
            self.take(";");
            let body = Box::new(self.sequence(&["done"])?);
            ensure!(self.keyword("done"), "expected done");
            return Ok(Sh::WhileDo {
                cond: Box::new(Sh::Neg { child: cond }),
                body,
            });
        }
        if self.keyword("while") {
            let cond = Box::new(self.sequence(&["do"])?);
            ensure!(self.keyword("do"), "expected do");
            self.take(";");
            let body = Box::new(self.sequence(&["done"])?);
            ensure!(self.keyword("done"), "expected done");
            return Ok(Sh::WhileDo { cond, body });
        }
        // `(( expr ))` only updates shell variables, which the checker
        // does not track, and opens no files: lower it to the inert
        // `true` command, keeping any redirects so a redirected
        // arithmetic command still records its write.
        if let Some(expr) = self.arith_token() {
            ensure!(valid_arith(&expr), "unsupported arithmetic");
            let redirects = self.arith_redirects()?;
            return Ok(Sh::Simple {
                cmd: Word::Lit("true".to_owned()),
                args: Vec::new(),
                redirects,
                env_assigns: Vec::new(),
                embedded_py: None,
            });
        }

        let mut env_assigns = Vec::new();
        let mut cmd = self.word()?;
        while let Some((name, val)) = cmd.literal()?.split_once('=') {
            ensure!(identifier(name), "invalid assignment");
            env_assigns.push((name.to_owned(), Word::Lit(val.to_owned())));
            cmd = self.word()?;
        }
        let mut args = Vec::new();
        let mut redirects = Vec::new();
        while let Some(token) = self.tokens.peek() {
            let kind = match token {
                Token::Op("<") => "in",
                Token::Op(">") => "out",
                Token::Op(">>") => "append",
                Token::Op("2>") => "err_out",
                Token::Op("2>>") => "err_append",
                Token::Op("2>&1") => "err_merge",
                Token::Op(_) | Token::Arith(_) => break,
                Token::Word(_) => {
                    args.push(self.word()?);
                    continue;
                }
            };
            self.tokens.next();
            ensure!(
                !kind.starts_with("err_")
                    || !redirects.iter().any(|r: &Redir| r.kind.starts_with("err_")),
                "duplicate stderr redirection"
            );
            let target = if kind == "err_merge" {
                Word::Lit("1".to_owned())
            } else {
                self.word()?
            };
            redirects.push(Redir { kind, target });
        }
        // The checker threads `cd`'s directory and drops its redirections,
        // so a redirected `cd` must never reach it.
        ensure!(
            cmd.literal()? != "cd" || redirects.is_empty(),
            "redirected cd"
        );
        let embedded_py = specs::inspect(cmd.literal()?, &args)?;
        Ok(Sh::Simple {
            cmd,
            args,
            redirects,
            env_assigns,
            embedded_py,
        })
    }
}
