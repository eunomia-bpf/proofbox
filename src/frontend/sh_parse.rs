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
            let cond = Box::new(self.sequence(&["then"])?);
            ensure!(self.keyword("then"), "expected then");
            self.take(";");
            let then_branch = Box::new(self.sequence(&["else"])?);
            ensure!(self.keyword("else"), "expected else");
            self.take(";");
            let else_branch = Box::new(self.sequence(&["fi"])?);
            ensure!(self.keyword("fi"), "expected fi");
            return Ok(Sh::IfElse {
                cond,
                then_branch,
                else_branch,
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
        let mut saw_descriptor = false;
        while let Some(token) = self.tokens.peek() {
            // `2>` and `2>>` arrive as the word `2` followed by the
            // operator; `2>&1` is `2`, `>`, `&`, `1`.
            if let Token::Word(Word::Lit(d)) = token
                && d == "2"
            {
                self.tokens.next();
                let op = match self.tokens.next() {
                    Some(Token::Op(">")) => "err_out",
                    Some(Token::Op(">>")) => "err_append",
                    _ => bail!("unsupported redirection"),
                };
                ensure!(!saw_descriptor, "duplicate stderr redirection");
                saw_descriptor = true;
                if op == "err_out" && matches!(self.tokens.peek(), Some(Token::Op("&"))) {
                    self.tokens.next();
                    ensure!(
                        matches!(self.tokens.next(), Some(Token::Word(Word::Lit(s))) if s == "1"),
                        "unsupported redirection"
                    );
                    redirects.push(Redir {
                        kind: "err_merge",
                        target: Word::Lit("1".to_owned()),
                    });
                } else {
                    redirects.push(Redir {
                        kind: op,
                        target: self.word()?,
                    });
                }
                continue;
            }
            let kind = match token {
                Token::Op("<") => "in",
                Token::Op(">") => "out",
                Token::Op(">>") => "append",
                Token::Op(_) => break,
                Token::Word(_) => {
                    args.push(self.word()?);
                    continue;
                }
            };
            self.tokens.next();
            redirects.push(Redir {
                kind,
                target: self.word()?,
            });
        }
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
