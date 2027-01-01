use super::{
    py_parse::Python,
    sh_lex::{Token, identifier, lex},
    specs,
};
use anyhow::{Result, bail, ensure};
use serde::Serialize;
use std::{iter::Peekable, vec::IntoIter};

#[derive(Debug, PartialEq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Word {
    Lit(String),
    Var(String),
    Concat(Vec<Word>),
    /// Unquoted pathname expansion. The payload is the whole word;
    /// only its literal directory prefix is modelled, and only for
    /// read-only commands (see `specs::inspect`).
    Glob(String),
}

impl Word {
    /// Whether the word contains an unquoted pathname expansion.
    pub fn has_glob(&self) -> bool {
        match self {
            Word::Glob(_) => true,
            Word::Concat(parts) => parts.iter().any(Word::has_glob),
            _ => false,
        }
    }

    /// The literal directory prefix of a glob word: every fixed part
    /// before the first magic character, cut at the last slash before
    /// it. A variable, or a magic character with no slash before it,
    /// makes the prefix unknown.
    pub fn glob_prefix(&self) -> Option<String> {
        match self {
            Word::Glob(text) => single_prefix(text),
            Word::Concat(parts) => {
                let mut prefix = String::new();
                for part in parts {
                    match part {
                        Word::Lit(text) => prefix.push_str(text),
                        Word::Glob(text) => {
                            let magic = text.find(['*', '?', '['])?;
                            prefix.push_str(&text[..magic]);
                            return prefix.rsplit_once('/').map(|(d, _)| d.to_owned());
                        }
                        _ => return None,
                    }
                }
                None
            }
            _ => None,
        }
    }
}

fn single_prefix(text: &str) -> Option<String> {
    let magic = text.find(['*', '?', '[']);
    magic.and_then(|m| text[..m].rsplit_once('/').map(|(d, _)| d.to_owned()))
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
    Opaque {
        reason: String,
    },
}

pub fn parse(source: &str) -> Sh {
    fn program(source: &str) -> Result<Sh> {
        let mut parser = Parser {
            tokens: lex(source)?.into_iter().peekable(),
            depth: 0,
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

    fn word(&mut self) -> Result<Word> {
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
            let body = Box::new(self.sequence(&["done"])?);
            ensure!(self.keyword("done"), "expected done");
            return Ok(Sh::ForIn { var, items, body });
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
