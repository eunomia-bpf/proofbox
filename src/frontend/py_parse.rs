use anyhow::{Result, bail, ensure};
use rustpython_parser::{
    Parse,
    ast::{self, Constant, Expr, Ranged, Stmt},
};
use serde::Serialize;

#[derive(Serialize)]
pub struct Python {
    pub stmts: Vec<Statement>,
}

#[derive(Serialize)]
#[serde(tag = "op", rename_all = "snake_case")]
pub enum Statement {
    Assign { var: String, expr: Value },
    Expr { expr: Value },
    Import { module: String, names: Vec<String> },
    Opaque { line: usize, reason: String },
}

#[derive(Serialize)]
#[serde(tag = "e", rename_all = "snake_case")]
pub enum Value {
    LitStr { v: String },
    LitOther,
    Var { name: String },
    Binop { left: Box<Value>, right: Box<Value> },
    Open { path: Box<Value>, mode: String },
    PathRead { path: Box<Value> },
    PathWrite { path: Box<Value>, val: Box<Value> },
    PathDelete { path: Box<Value> },
    EnvRead { key: Box<Value> },
    Stdout { val: Box<Value> },
    CallPure { args: Vec<Value> },
}

impl Python {
    fn opaque(line: usize, reason: &str) -> Self {
        Self {
            stmts: vec![Statement::Opaque {
                line,
                reason: reason.to_owned(),
            }],
        }
    }

    pub fn rejection(&self) -> Option<&str> {
        match self.stmts.first() {
            Some(Statement::Opaque { reason, .. }) => Some(reason),
            _ => None,
        }
    }
}

pub fn parse(source: &str) -> Python {
    // Bound nesting before constructing a recursive syntax tree.
    if source.len() > 65536
        || source
            .matches(['(', '[', '{', '.', '+', '-', '*', '/'])
            .count()
            > 128
    {
        return Python::opaque(1, "Python source too complex");
    }
    let line = |offset: usize| {
        1 + source.as_bytes()[..offset]
            .iter()
            .filter(|b| **b == b'\n')
            .count()
    };
    let suite = match ast::Suite::parse(source, "<input>") {
        Ok(suite) => suite,
        Err(err) => {
            return Python::opaque(
                line(err.offset.to_usize().min(source.len())),
                "Python syntax",
            );
        }
    };
    let mut stmts = Vec::new();
    for stmt in suite {
        match statement(&stmt) {
            Ok(s) => stmts.push(s),
            Err(err) => return Python::opaque(line(stmt.start().to_usize()), &err.to_string()),
        }
    }
    Python { stmts }
}

fn name(expr: &Expr) -> Result<&str> {
    if let Expr::Name(n) = expr
        && !n.id.contains("__")
        && n.id.is_ascii()
    {
        return Ok(n.id.as_str());
    }
    bail!("expected simple Python name")
}

fn statement(stmt: &Stmt) -> Result<Statement> {
    match stmt {
        Stmt::Assign(s) => {
            let [target] = s.targets.as_slice() else {
                bail!("multiple targets")
            };
            let var = name(target)?;
            ensure!(
                !matches!(
                    var,
                    "open" | "print" | "Path" | "os" | "json" | "len" | "str"
                ),
                "rebinding a reserved name"
            );
            Ok(Statement::Assign {
                var: var.to_owned(),
                expr: value(&s.value)?,
            })
        }
        Stmt::Expr(s) => Ok(Statement::Expr {
            expr: value(&s.value)?,
        }),
        Stmt::Import(s) => {
            let [alias] = s.names.as_slice() else {
                bail!("multiple imports")
            };
            ensure!(
                alias.asname.is_none() && matches!(alias.name.as_str(), "json" | "os"),
                "unsupported module"
            );
            Ok(Statement::Import {
                module: alias.name.to_string(),
                names: vec![],
            })
        }
        Stmt::ImportFrom(s)
            if s.module.as_deref() == Some("pathlib")
                && s.level.is_none_or(|level| level.to_u32() == 0)
                && matches!(s.names.as_slice(), [alias] if alias.name.as_str() == "Path" && alias.asname.is_none()) =>
        {
            Ok(Statement::Import {
                module: "pathlib".into(),
                names: vec!["Path".into()],
            })
        }
        _ => bail!("unsupported Python statement"),
    }
}

fn value(expr: &Expr) -> Result<Value> {
    match expr {
        Expr::Constant(c) => match &c.value {
            Constant::Str(v) => Ok(Value::LitStr { v: v.clone() }),
            Constant::Int(_) | Constant::Bool(_) | Constant::None => Ok(Value::LitOther),
            _ => bail!("unsupported Python literal"),
        },
        Expr::Name(_) => Ok(Value::Var {
            name: name(expr)?.to_owned(),
        }),
        Expr::BinOp(b) if b.op == ast::Operator::Add => Ok(Value::Binop {
            left: boxed(&b.left)?,
            right: boxed(&b.right)?,
        }),
        Expr::Call(call) if call.keywords.is_empty() => {
            let args = call.args.as_slice();
            if let Expr::Attribute(attr) = call.func.as_ref() {
                return method(attr, args);
            }
            match (name(&call.func)?, args) {
                ("print", [v]) => Ok(Value::Stdout { val: boxed(v)? }),
                ("open", [path]) => Ok(Value::Open {
                    path: boxed(path)?,
                    mode: "r".into(),
                }),
                ("open", [path, mode]) => {
                    let Value::LitStr { v } = value(mode)? else {
                        bail!("dynamic open mode")
                    };
                    ensure!(
                        matches!(v.as_str(), "r" | "w" | "a" | "rb" | "wb"),
                        "unsupported open mode"
                    );
                    Ok(Value::Open {
                        path: boxed(path)?,
                        mode: v,
                    })
                }
                ("len" | "str", [v]) => Ok(Value::CallPure {
                    args: vec![value(v)?],
                }),
                _ => bail!("unsupported Python call"),
            }
        }
        _ => bail!("unsupported Python expression"),
    }
}

fn boxed(expr: &Expr) -> Result<Box<Value>> {
    Ok(Box::new(value(expr)?))
}

fn method(attr: &ast::ExprAttribute, args: &[Expr]) -> Result<Value> {
    let method = attr.attr.as_str();
    if let Expr::Call(call) = attr.value.as_ref() {
        ensure!(call.keywords.is_empty(), "unsupported method receiver");
        if name(&call.func)? == "open" && method == "read" && args.is_empty() {
            return value(&attr.value);
        }
        let [path] = call.args.as_slice() else {
            bail!("unsupported path")
        };
        ensure!(name(&call.func)? == "Path", "unsupported method receiver");
        let path = boxed(path)?;
        return match (method, args) {
            ("read_text" | "read_bytes", []) => Ok(Value::PathRead { path }),
            ("write_text" | "write_bytes", [v]) => Ok(Value::PathWrite {
                path,
                val: boxed(v)?,
            }),
            ("unlink", []) => Ok(Value::PathDelete { path }),
            _ => bail!("unsupported path method"),
        };
    }
    match (name(&attr.value)?, method, args) {
        ("os", "getenv", [key]) => Ok(Value::EnvRead { key: boxed(key)? }),
        ("json", "loads" | "dumps", [v]) => Ok(Value::CallPure {
            args: vec![value(v)?],
        }),
        _ => bail!("unsupported Python method"),
    }
}
