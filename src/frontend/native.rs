//! Lower the existing native subset to literal argv and descriptor bindings.
//! Analysis-only forms have no native lowering.
use super::{
    py_parse::{Python, Statement, Value},
    sh_parse::Word,
};
use anyhow::{Result, bail, ensure};

// Argument shapes for the existing native subset. These describe only argv
// and stdin placement. The checker remains responsible for command effects.
enum Shape {
    Empty,
    Text,
    OptionalFlag(&'static [&'static str]),
    OptionalInput { operands: usize },
}

const FORMS: &[(&str, Shape)] = &[
    ("true", Shape::Empty),
    ("false", Shape::Empty),
    ("echo", Shape::Text),
    ("wc", Shape::OptionalFlag(&["-l", "-c", "-w"])),
    ("cat", Shape::OptionalInput { operands: 0 }),
    ("grep", Shape::OptionalInput { operands: 1 }),
];

fn shape(name: &str) -> Option<&'static Shape> {
    FORMS
        .iter()
        .find(|(tool, _)| *tool == name)
        .map(|(_, shape)| shape)
}

pub(super) fn supports(name: &str) -> bool {
    shape(name).is_some()
}

pub struct Invocation<'a> {
    pub name: &'a str,
    pub args: Vec<&'a str>,
    pub input: Option<&'a str>,
    /// `2>`/`2>>` target for this stage, with its append flag. An
    /// `&>`/`&>>` pair records the same target in both `output` and
    /// here, so the executor opens it once and shares the handle.
    pub stderr_file: Option<(&'a str, bool)>,
}

impl<'a> Invocation<'a> {
    pub fn with_stderr(mut self, file: Option<(&'a str, bool)>) -> Self {
        self.stderr_file = file;
        self
    }
}

impl<'a> Invocation<'a> {
    pub fn shell(name: &'a str, words: &'a [Word]) -> Result<Self> {
        let mut args = words
            .iter()
            .map(Word::literal)
            .collect::<Result<Vec<_>>>()?;
        ensure!(args.iter().all(|s| !s.contains('\0')), "NUL argument");
        // File operands become stdin so only the checked descriptor is used.
        let input = match shape(name) {
            Some(Shape::Empty) if args.is_empty() => None,
            Some(Shape::Text) if !args.first().is_some_and(|s| s.starts_with('-')) => None,
            Some(Shape::OptionalFlag(flags)) => {
                ensure!(
                    args.is_empty() || matches!(args.as_slice(), [flag] if flags.contains(flag)),
                    "unsupported native invocation"
                );
                None
            }
            Some(Shape::OptionalInput { operands }) => {
                ensure!(
                    args.iter().all(|s| !s.starts_with('-')),
                    "unsupported native invocation"
                );
                match args.len().checked_sub(*operands) {
                    Some(0) => None,
                    Some(1) => args.pop(),
                    _ => bail!("unsupported native invocation"),
                }
            }
            _ => bail!("unsupported native invocation"),
        };
        Ok(Self {
            name,
            args,
            input,
            stderr_file: None,
        })
    }

    pub fn python(py: &'a Python) -> Result<Self> {
        let [
            Statement::Expr {
                expr: Value::Stdout { val },
            },
        ] = py.stmts.as_slice()
        else {
            bail!("unsupported native Python statement")
        };
        let Value::LitStr { v } = val.as_ref() else {
            bail!("expected a literal print argument")
        };
        ensure!(!v.contains('\0'), "NUL argument");
        Ok(Self {
            name: "python3",
            args: vec!["-I", "-S", "-c", "import sys; print(sys.argv[1])", v],
            input: None,
            stderr_file: None,
        })
    }
}
