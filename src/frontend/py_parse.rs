mod reductions;

use anyhow::{Result, bail, ensure};
use rustpython_parser::{
    Mode, Parse, Tok,
    ast::{self, Constant, Expr, Ranged, Stmt},
    lexer,
};
use serde::Serialize;

mod lines;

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
    // Represent the standard library formatter directly. The file name is
    // a string operand, never Python source or a module to load.
    pub(super) fn json_tool(file: &str) -> Result<Self> {
        ensure!(
            !file.starts_with('-')
                && !file.chars().any(char::is_control)
                && file.split('/').all(|part| !matches!(part, "" | "." | "..")),
            "expected a relative JSON input file"
        );
        let input = Value::Open {
            path: Box::new(Value::LitStr { v: file.into() }),
            mode: "r".into(),
        };
        let formatted = Value::CallPure { args: vec![input] };
        Ok(Self {
            stmts: vec![
                Statement::Import {
                    module: "json.tool".into(),
                    names: vec![],
                },
                Statement::Expr {
                    expr: Value::Stdout {
                        val: Box::new(formatted),
                    },
                },
            ],
        })
    }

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
    if source.len() > 65536 || source.contains('\0') {
        return Python::opaque(1, "invalid Python source");
    }
    let line = |offset: usize| {
        1 + source.as_bytes()[..offset]
            .iter()
            .filter(|b| **b == b'\n')
            .count()
    };
    // Bound the tree before parsing. Punctuation in string data is one token.
    let mut tokens = Vec::new();
    for token in lexer::lex(source, Mode::Module) {
        if tokens.len() >= 256 {
            return Python::opaque(1, "Python source too complex");
        }
        if let Ok((Tok::String { kind, .. }, span)) = &token
            && kind.is_any_fstring()
        {
            return Python::opaque(line(span.start().to_usize()), "formatted string");
        }
        tokens.push(token);
    }
    let suite = match ast::Suite::parse_tokens(tokens, "<input>") {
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
        && (n.ctx != ast::ExprContext::Store
            || !matches!(
                n.id.as_str(),
                "map" | "int" | "list" | "sum" | "max" | "sorted" | "statistics"
            ))
        && !n.id.contains("__")
        && n.id.is_ascii()
        && !matches!(
            n.id.as_str(),
            "eval" | "exec" | "compile" | "ctypes" | "getattr" | "setattr"
        )
    {
        // Report symbols must stay fixed in every binding context.
        ensure!(
            n.ctx != ast::ExprContext::Store
                || !matches!(n.id.as_str(), "tomllib" | "re" | "sorted"),
            "rebinding a report name"
        );
        return Ok(n.id.as_str());
    }
    bail!("expected simple Python name")
}

fn binding(target: &Expr) -> Result<&str> {
    const RESERVED: &[&str] = &[
        "open", "print", "Path", "os", "json", "len", "str", "sum", "all", "any", "bool",
    ];
    let var = name(target)?;
    ensure!(!RESERVED.contains(&var), "rebinding a reserved name");
    Ok(var)
}

fn statement(stmt: &Stmt) -> Result<Statement> {
    match stmt {
        Stmt::Assign(s) => {
            let [target] = s.targets.as_slice() else {
                bail!("multiple targets")
            };
            Ok(Statement::Assign {
                var: binding(target)?.to_owned(),
                expr: value(&s.value)?,
            })
        }
        Stmt::Expr(s) => Ok(Statement::Expr {
            expr: value(&s.value)?,
        }),
        Stmt::Import(s)
            if let [module] = s.names.as_slice()
                && module.asname.is_none()
                && module.name.as_str() == "statistics" =>
        {
            Ok(Statement::Import {
                module: module.name.to_string(),
                names: vec![],
            })
        }
        Stmt::Import(s) => {
            let [alias] = s.names.as_slice() else {
                bail!("multiple imports")
            };
            ensure!(
                alias.asname.is_none()
                    && matches!(alias.name.as_str(), "json" | "os" | "tomllib" | "re"),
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
        Expr::ListComp(list) => projection(list),
        Expr::Call(call)
            if let Expr::Attribute(attr) = call.func.as_ref()
                && attr.attr.as_str() == "dumps"
                && name(&attr.value)? == "json"
                && let [input] = call.args.as_slice()
                && let [keyword] = call.keywords.as_slice()
                && keyword.arg.as_deref() == Some("indent")
                && let Expr::Constant(indent) = &keyword.value
                && matches!(indent.value, Constant::Int(_)) =>
        {
            Ok(Value::CallPure {
                args: vec![value(input)?, Value::LitOther],
            })
        }
        Expr::BinOp(b) if b.op == ast::Operator::Add => Ok(Value::Binop {
            left: boxed(&b.left)?,
            right: boxed(&b.right)?,
        }),
        Expr::Subscript(s) => {
            let Expr::Constant(index) = s.slice.as_ref() else {
                bail!("expected literal Python index")
            };
            ensure!(
                matches!(index.value, Constant::Str(_) | Constant::Int(_)),
                "unsupported Python index"
            );
            Ok(Value::CallPure {
                args: vec![value(&s.value)?, value(&s.slice)?],
            })
        }
        Expr::Call(call) if !call.keywords.is_empty() => reductions::keyed(call),
        Expr::Call(call) => {
            let args = call.args.as_slice();
            if let Expr::Attribute(attr) = call.func.as_ref() {
                return method(attr, args);
            }
            match (name(&call.func)?, args) {
                ("map", [callback, input]) => reductions::mapped(callback, input),
                ("list" | "sum", [input @ (Expr::Name(_) | Expr::Call(_))]) => {
                    reductions::transform(input)
                }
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
                ("len" | "str" | "sorted", [v]) => Ok(Value::CallPure {
                    args: vec![value(v)?],
                }),
                (op @ ("sum" | "all" | "any"), [Expr::GeneratorExp(generator)]) => {
                    lines::reduction(op, generator)
                }
                _ => bail!("unsupported Python call"),
            }
        }
        _ => bail!("unsupported Python expression"),
    }
}

// The item is local to the comprehension. Only erase the body when it
// depends exclusively on that item and introduces no further effects.
fn projection(list: &ast::ExprListComp) -> Result<Value> {
    let [clause] = list.generators.as_slice() else {
        bail!("expected one projection clause")
    };
    ensure!(
        !clause.is_async && clause.ifs.is_empty(),
        "unsupported projection clause"
    );
    let item = name(&clause.target)?;
    ensure!(item != "json", "shadowed JSON module");
    let subject = match list.elt.as_ref() {
        Expr::Subscript(field)
            if let Expr::Constant(key) = field.slice.as_ref()
                && matches!(key.value, Constant::Str(_)) =>
        {
            field.value.as_ref()
        }
        Expr::Call(call)
            if let Expr::Attribute(attr) = call.func.as_ref()
                && name(&attr.value)? == "json"
                && attr.attr.as_str() == "loads"
                && call.keywords.is_empty()
                && let [line] = call.args.as_slice() =>
        {
            line
        }
        _ => bail!("unsupported projection body"),
    };
    ensure!(name(subject)? == item, "expected the local projection item");
    let input = value(&clause.iter)?;
    ensure!(
        matches!(input, Value::Var { .. } | Value::CallPure { .. })
            || matches!(&input, Value::Open { mode, .. } if matches!(mode.as_str(), "r" | "rb")),
        "unsupported projection input"
    );
    Ok(Value::CallPure { args: vec![input] })
}

fn boxed(expr: &Expr) -> Result<Box<Value>> {
    Ok(Box::new(value(expr)?))
}

fn report_text(expr: &Expr) -> Result<Value> {
    // Lowering erases .read() and the distinction between text and bytes.
    let method = if let Expr::Call(call) = expr
        && let Expr::Attribute(attr) = call.func.as_ref()
    {
        Some(attr.attr.as_str())
    } else {
        None
    };
    let input = value(expr)?;
    match (&input, method) {
        (Value::LitStr { .. } | Value::Var { .. }, None)
        | (Value::EnvRead { .. }, Some("getenv"))
        | (Value::PathRead { .. }, Some("read_text")) => Ok(input),
        (Value::Open { mode, .. }, Some("read")) if mode == "r" => Ok(input),
        _ => bail!("expected a text input"),
    }
}

fn findall(pattern: &Expr, text: &Expr, flags: &[Expr]) -> Result<Value> {
    let pattern = value(pattern)?;
    ensure!(
        matches!(pattern, Value::LitStr { .. }),
        "expected a literal pattern"
    );
    let mut args = vec![pattern, report_text(text)?];
    match flags {
        [] => (),
        [Expr::Attribute(flag)]
            if name(&flag.value)? == "re" && matches!(flag.attr.as_str(), "M" | "MULTILINE") =>
        {
            args.push(Value::LitOther);
        }
        _ => bail!("unsupported search flags"),
    }
    Ok(Value::CallPure { args })
}

fn method(attr: &ast::ExprAttribute, args: &[Expr]) -> Result<Value> {
    let method = attr.attr.as_str();
    if method == "keys" && args.is_empty() {
        let mapping = value(&attr.value)?;
        ensure!(
            matches!(mapping, Value::Var { .. } | Value::CallPure { .. }),
            "unsupported keys receiver"
        );
        return Ok(Value::CallPure {
            args: vec![mapping],
        });
    }
    // Only the transformation is pure. Keep the receiver's reads and
    // dependencies in the argument list, even for a zero-argument method.
    if matches!(method, "split" | "splitlines") {
        let mut inputs = vec![value(&attr.value)?];
        match (method, args) {
            (_, []) => (),
            ("split", [separator]) => {
                let sep = value(separator)?;
                ensure!(
                    matches!(&sep, Value::LitStr { v } if !v.is_empty()),
                    "expected nonempty literal separator"
                );
                inputs.push(sep);
            }
            _ => bail!("unsupported split arguments"),
        }
        return Ok(Value::CallPure { args: inputs });
    }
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
        ("statistics", "median" | "stdev", [input]) => reductions::transform(input),
        ("os", "getenv", [key]) => Ok(Value::EnvRead { key: boxed(key)? }),
        (module @ ("json" | "tomllib"), "load", [arg @ Expr::Call(file)])
            if name(&file.func)? == "open" =>
        {
            let input = value(arg)?;
            ensure!(
                matches!(&input, Value::Open { mode, .. }
                    if mode == "rb" || (module == "json" && mode == "r")),
                "unsupported {module}.load input mode"
            );
            Ok(Value::CallPure { args: vec![input] })
        }
        ("tomllib", "loads", [text]) => Ok(Value::CallPure {
            args: vec![report_text(text)?],
        }),
        ("re", "findall", [pattern, text, flags @ ..]) => findall(pattern, text, flags),
        ("json", "loads" | "dumps", [v]) => Ok(Value::CallPure {
            args: vec![value(v)?],
        }),
        _ => bail!("unsupported Python method"),
    }
}
