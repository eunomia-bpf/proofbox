use super::{
    py_parse::Python,
    sh_lex::{Token, identifier, lex},
    specs,
};
use anyhow::{Result, bail, ensure};
use serde::Serialize;
use std::{iter::Peekable, vec::IntoIter};

#[derive(Clone, Debug, PartialEq)]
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
    /// A `${name#pattern}` or `${name%pattern}` trim (the `##`/`%%`
    /// forms set `longest`). The pattern is literal text, so the
    /// trim has exactly one result for a given value.
    Trim {
        name: String,
        pattern: String,
        prefix: bool,
        longest: bool,
    },
}

#[derive(Serialize)]
struct DefaultWord<'a> {
    name: &'a str,
    use_default: bool,
    colon: bool,
    replacement: &'a Word,
}

impl Serialize for Word {
    fn serialize<S: serde::Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        use serde::ser::SerializeMap;
        match self {
            Word::Lit(text) => {
                let mut map = serializer.serialize_map(Some(1))?;
                map.serialize_entry("lit", text)?;
                map.end()
            }
            Word::Var(name) => {
                let mut map = serializer.serialize_map(Some(1))?;
                map.serialize_entry("var", name)?;
                map.end()
            }
            Word::Concat(parts) => {
                let mut map = serializer.serialize_map(Some(1))?;
                map.serialize_entry("concat", parts)?;
                map.end()
            }
            Word::Glob(text) => {
                let mut map = serializer.serialize_map(Some(1))?;
                map.serialize_entry("glob", text)?;
                map.end()
            }
            Word::Default {
                name,
                use_default,
                colon,
                replacement,
            } => {
                let mut map = serializer.serialize_map(Some(1))?;
                map.serialize_entry(
                    "default",
                    &DefaultWord {
                        name,
                        use_default: *use_default,
                        colon: *colon,
                        replacement,
                    },
                )?;
                map.end()
            }
            Word::Trim {
                name,
                pattern,
                prefix,
                longest,
            } => {
                let mut map = serializer.serialize_map(Some(4))?;
                map.serialize_entry("trim", name)?;
                map.serialize_entry("pattern", pattern)?;
                map.serialize_entry("prefix", prefix)?;
                map.serialize_entry("longest", longest)?;
                map.end()
            }
        }
    }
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
    /// checker. Any other name may hold a caller value, and the
    /// expansion stays opaque.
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

    /// A word outside a `case` pattern. Bash expands an unquoted `*` or `?`
    /// there to file names, which the checker does not model.
    fn word(&mut self) -> Result<Word> {
        let word = self.pattern_or_word()?;
        ensure!(!matches!(word, Word::Glob(_)), "glob outside case pattern");
        self.resolve(word)
    }

    /// Desugar `${name:-word}` and its siblings when `name` is a
    /// loop variable, which the checker always binds to a literal
    /// item, so the value is never empty: the `-` forms take the
    /// variable and the `+` forms take the replacement. Every
    /// other name may be set by the caller, so the expansion is
    /// opaque. The replacement is itself resolved, so nested
    /// expansions of loop variables keep their structure.
    fn resolve(&mut self, word: Word) -> Result<Word> {
        match word {
            Word::Default {
                name,
                use_default,
                replacement,
                ..
            } => {
                ensure!(
                    self.loops.iter().any(|n| n == &name),
                    "unsupported expansion"
                );
                if use_default {
                    Ok(Word::Var(name))
                } else {
                    self.resolve(*replacement)
                }
            }
            Word::Concat(parts) => Ok(Word::Concat(
                parts
                    .into_iter()
                    .map(|part| self.resolve(part))
                    .collect::<Result<Vec<_>>>()?,
            )),
            // A trim of a loop variable stays a `Trim` word: the
            // checker evaluates it against the literal item bound for
            // that iteration. Any other name may hold a caller value,
            // so the expansion stays opaque.
            Word::Trim {
                name,
                pattern,
                prefix,
                longest,
            } if self.loops.iter().any(|n| n == &name) => Ok(Word::Trim {
                name,
                pattern,
                prefix,
                longest,
            }),
            Word::Trim { .. } => bail!("unsupported expansion"),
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
                Token::Op(_) => break,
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
