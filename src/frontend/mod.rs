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
}
