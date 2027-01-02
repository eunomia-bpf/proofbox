pub mod native;
pub mod policy;
pub mod py_parse;
mod sh_lex;
pub mod sh_parse;
mod specs;

use clap::ValueEnum;
use serde::{Deserialize, Serialize};

#[derive(Clone, Copy, Deserialize, ValueEnum)]
#[serde(rename_all = "lowercase")]
pub enum Kind {
    Sh,
    Py,
}

#[derive(Serialize)]
#[serde(tag = "kind", content = "ast", rename_all = "lowercase")]
pub enum Program {
    Sh(sh_parse::Sh),
    Py(py_parse::Python),
}

impl Program {
    pub fn parse(kind: Kind, source: &str) -> Self {
        match kind {
            Kind::Sh => Self::Sh(sh_parse::parse(source)),
            Kind::Py => Self::Py(py_parse::parse(source)),
        }
    }

    pub fn rejection(&self) -> Option<&str> {
        match self {
            Self::Sh(sh_parse::Sh::Opaque { reason }) => Some(reason),
            Self::Py(py) => py.rejection(),
            _ => None,
        }
    }

    /// The program as `check` and `replay` send it to the checker:
    /// glob file operands of read-only commands lower to the
    /// directory their matches come from. `run` keeps `parse`, so
    /// a native plan still rejects a glob instead of running on
    /// the lowered directory.
    pub fn for_check(kind: Kind, source: &str) -> Self {
        match kind {
            Kind::Sh => Self::Sh(sh_parse::lower_globs(sh_parse::parse(source))),
            Kind::Py => Self::Py(py_parse::parse(source)),
        }
    }
}
