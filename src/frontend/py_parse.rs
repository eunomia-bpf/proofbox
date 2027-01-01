use anyhow::{Result, bail, ensure};
use rustpython_parser::{
    Mode, Parse, Tok,
    ast::{self, Constant, Expr, Ranged, Stmt},
    lexer,
};
use serde::Serialize;

mod csv;
mod generators;
mod reductions;
mod reports;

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

#[derive(Clone, Serialize)]
#[serde(tag = "e", rename_all = "snake_case")]
pub enum Value {
    LitStr { v: String },
    LitOther,
    Var { name: String },
    JoinPath { parts: Vec<Value> },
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
        // An f-string is one token, but its expressions are parsed too. Each
        // nesting level takes at least one byte, so bound their length.
        if let Ok((Tok::String { value, kind, .. }, span)) = &token
            && kind.is_any_fstring()
            && let (Some(first), Some(last)) = (value.find('{'), value.rfind('}'))
            && last.saturating_sub(first) > 1024
        {
            return Python::opaque(line(span.start().to_usize()), "formatted string too long");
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
    let mut bindings: Bindings = Vec::new();
    for (i, stmt) in suite.iter().enumerate() {
        match statement(&mut bindings, stmt, i + 1 == suite.len()) {
            Ok(s) => stmts.push(s),
            Err(err) => return Python::opaque(line(stmt.start().to_usize()), &err.to_string()),
        }
    }
    Python { stmts }
}

const MODULES: &[&str] = &[
    "ast",
    "csv",
    "json",
    "os",
    "re",
    "statistics",
    "sys",
    "tomllib",
];

fn name(expr: &Expr) -> Result<&str> {
    if let Expr::Name(n) = expr {
        return identifier(n.id.as_str(), n.ctx == ast::ExprContext::Store);
    }
    bail!("expected simple Python name")
}

fn identifier(id: &str, binding: bool) -> Result<&str> {
    ensure!(
        id.is_ascii()
            && !id.contains("__")
            && !matches!(
                id,
                "eval" | "exec" | "compile" | "ctypes" | "getattr" | "setattr"
            ),
        "expected simple Python name"
    );
    // Keep fixed calls unambiguous in every binding context, including
    // comprehension targets and selector parameters.
    const RESERVED: &[&str] = &[
        "Counter",
        "Path",
        "all",
        "any",
        "bool",
        "float",
        "int",
        "isinstance",
        "len",
        "list",
        "map",
        "max",
        "min",
        "open",
        "print",
        "set",
        "sorted",
        "str",
        "sum",
    ];
    ensure!(
        !binding || (!MODULES.contains(&id) && !RESERVED.contains(&id)),
        "rebinding a reserved name"
    );
    Ok(id)
}

fn statement(bindings: &mut Bindings, stmt: &Stmt, last: bool) -> Result<Statement> {
    match stmt {
        // A with target remains bound after the block. Elide that binding
        // only when there are no later statements that could observe it.
        Stmt::With(block) if last => Ok(Statement::Expr {
            expr: reports::file_context(bindings, block)?,
        }),
        Stmt::Assign(s) => {
            let [target] = s.targets.as_slice() else {
                bail!("multiple targets")
            };
            let var = name(target)?.to_owned();
            let expr = value(bindings, &s.value)?;
            record(bindings, &var, &s.value, &expr);
            Ok(Statement::Assign { var, expr })
        }
        Stmt::Expr(s) => Ok(Statement::Expr {
            expr: value(bindings, &s.value)?,
        }),
        Stmt::Import(s) => {
            let [alias] = s.names.as_slice() else {
                bail!("multiple imports")
            };
            ensure!(
                alias.asname.is_none() && MODULES.contains(&alias.name.as_str()),
                "unsupported module"
            );
            Ok(Statement::Import {
                module: alias.name.to_string(),
                names: vec![],
            })
        }
        Stmt::ImportFrom(s)
            if s.level.is_none_or(|level| level.to_u32() == 0)
                && let Some(module) = s.module.as_deref()
                && let [alias] = s.names.as_slice()
                && alias.asname.is_none()
                && matches!(
                    (module, alias.name.as_str()),
                    ("pathlib", "Path") | ("collections", "Counter")
                ) =>
        {
            Ok(Statement::Import {
                module: module.into(),
                names: vec![alias.name.to_string()],
            })
        }
        _ => bail!("unsupported Python statement"),
    }
}

fn positive_integer(expr: &Expr) -> bool {
    matches!(expr, Expr::Constant(c) if matches!(&c.value, Constant::Int(n) if *n > 0.into()))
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
        Expr::ListComp(list) => generators::projection(list),
        Expr::SetComp(set) => {
            let source = generators::prefix_source(&set.elt, &set.generators)?;
            Ok(Value::CallPure {
                args: vec![Value::Var {
                    name: name(source)?.to_owned(),
                }],
            })
        }
        Expr::Dict(dict) => reports::text_fields(dict),
        Expr::Compare(cmp) if cmp.ops == [ast::CmpOp::Eq] => reports::byte_equality(cmp),
        Expr::BinOp(b) if b.op == ast::Operator::Sub => Ok(Value::CallPure {
            args: vec![reports::line_set(&b.left)?, reports::line_set(&b.right)?],
        }),
        Expr::Call(call) => function(call),
        Expr::BinOp(b) if b.op == ast::Operator::Add => Ok(Value::Binop {
            left: boxed(&b.left)?,
            right: boxed(&b.right)?,
        }),
        // `Path('d') / 'f'` joins path components. The checker folds the
        // parts only when every one is determined, and rejects a part
        // that is absolute or undetermined, so chained joins stay sound.
        Expr::BinOp(b) if b.op == ast::Operator::Div => join_parts(&b.left, &b.right),
        // An f-string with no format spec lowers to a `call_pure` over its
        // parts, exactly as the Lean frontend lowers `JoinedStr`. A
        // `FormattedValue` keeps only its value when it has no format
        // spec; the `!s`/`!r`/`!a` conversions are plain stringification,
        // which the semantics does not model. Only the parts carry reads
        // and taint; the literal pieces have none.
        Expr::JoinedStr(joined) => Ok(Value::CallPure {
            args: joined
                .values
                .iter()
                .map(value)
                .collect::<Result<Vec<_>>>()?,
        }),
        Expr::FormattedValue(fv) if fv.format_spec.is_none() => Ok(value(&fv.value)?),
        // Check the numerator before lowering erases the method name.
        Expr::BinOp(b)
            if b.op == ast::Operator::FloorDiv
                && let Expr::Call(call) = b.left.as_ref()
                && let Expr::Attribute(attr) = call.func.as_ref()
                && attr.attr.as_str() == "count"
                && positive_integer(&b.right) =>
        {
            Ok(Value::CallPure {
                args: vec![value(&b.left)?, Value::LitOther],
            })
        }
        Expr::Subscript(s) => {
            if let Expr::Slice(slice) = s.slice.as_ref() {
                return reports::line_prefix(&s.value, slice);
            }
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
        _ => bail!("unsupported Python expression"),
    }
}

fn function(call: &ast::ExprCall) -> Result<Value> {
    let args = call.args.as_slice();
    let keywords = call.keywords.as_slice();
    if let Expr::Attribute(attr) = call.func.as_ref() {
        if csv::is_reader(&call.func) {
            let [file] = args else {
                bail!("expected one CSV file")
            };
            return csv::reader(file, keywords);
        }
        return method(attr, args, keywords);
    }
    match (name(&call.func)?, args, keywords) {
        ("Counter", [input], []) => reports::counter(input),
        // A `Path` construction in value position lowers to its single
        // argument, so `p = Path('a')` can be recorded as a bound path
        // value and later `p.read_text()` reaches the checker.
        ("Path", [path], []) => value(bindings, path),
        // Interpreter version metadata is independent of workspace inputs.
        // Keep this exception local to print, outside general attribute lookup.
        ("print", [Expr::Attribute(attr)], [])
            if matches!(attr.attr.as_str(), "version" | "version_info")
                && name(&attr.value)? == "sys" =>
        {
            Ok(Value::Stdout {
                val: Box::new(Value::CallPure { args: vec![] }),
            })
        }
        ("print", [v], []) => Ok(Value::Stdout { val: boxed(v)? }),
        ("print", [Expr::Constant(label), _, ..], _) if matches!(label.value, Constant::Str(_)) => {
            labelled_print(args, keywords)
        }
        ("open", [path], []) => Ok(Value::Open {
            path: boxed(path)?,
            mode: "r".into(),
        }),
        ("open", [path, mode], []) => {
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
        ("sorted", [set @ Expr::Call(inner)], [])
            if matches!(&*inner.func, Expr::Name(n) if n.id.as_str() == "set")
                && inner.keywords.is_empty()
                && matches!(inner.args.as_slice(), [Expr::Name(_) | Expr::Call(_)]) =>
        {
            Ok(Value::CallPure {
                args: vec![reports::line_set(set)?],
            })
        }
        ("len" | "str" | "sorted", [v], []) => Ok(Value::CallPure {
            args: vec![value(v)?],
        }),
        (op @ ("sum" | "all" | "any" | "set"), [Expr::GeneratorExp(generator)], []) => {
            generators::reduction(op, generator)
        }
        ("map", [callback, input], []) => reductions::mapped(callback, input),
        ("list", [input @ Expr::Call(inner)], []) if csv::is_reader(&inner.func) => {
            Ok(Value::CallPure {
                args: vec![value(input)?],
            })
        }
        ("list" | "sum", [input], []) => reductions::transform(input),
        (op @ ("min" | "max" | "sorted"), [input], [kw]) if kw.arg.as_deref() == Some("key") => {
            reductions::keyed(op, input, &kw.value)
        }
        _ => bail!("unsupported Python call"),
    }
}

fn labelled_print(columns: &[Expr], keywords: &[ast::Keyword]) -> Result<Value> {
    // Only joining the columns is pure. Each value can carry its own reads.
    let mut args = columns.iter().map(value).collect::<Result<Vec<_>>>()?;
    match keywords {
        [] => (),
        [kw] if kw.arg.as_deref() == Some("sep") => {
            let separator = value(&kw.value)?;
            ensure!(
                matches!(separator, Value::LitStr { .. }),
                "expected a literal print separator"
            );
            args.push(separator);
        }
        _ => bail!("unsupported print keyword"),
    }
    Ok(Value::Stdout {
        val: Box::new(Value::CallPure { args }),
    })
}

// Check the source shape before lowering. A subsequent .read() would
// otherwise be indistinguishable from the file object itself in the IR.
fn read_open(expr: &Expr, modes: &[&str]) -> Result<Value> {
    ensure!(
        matches!(expr, Expr::Call(file) if name(&file.func)? == "open"),
        "expected a direct file open"
    );
    let input = value(expr)?;
    ensure!(
        matches!(&input, Value::Open {mode, ..} if modes.contains(&mode.as_str())),
        "unsupported file input mode"
    );
    Ok(input)
}

// Lower a path join. A leading `Path(...)` receiver or an `os.path.join`
// call is flattened, so `Path('d') / 'f'` and `os.path.join('d', 'f')`
// share the checker's `joinPath` folding. Only a `Path(...)` base is
// accepted, so a plain string division (`x / 2`) never becomes a join.
fn join_parts(left: &Expr, right: &Expr) -> Result<Value> {
    // Walk the left spine, collecting components right-to-left, then
    // reverse once so the `Path(...)` base comes first.
    let mut parts = Vec::new();
    let mut cur = left;
    loop {
        match cur {
            Expr::Call(call) if name(&call.func)? == "Path" && call.keywords.is_empty() => {
                let [single] = call.args.as_slice() else {
                    bail!("unsupported path join")
                };
                parts.push(value(single)?);
                break;
            }
            Expr::BinOp(b) if b.op == ast::Operator::Div => {
                parts.push(value(&b.right)?);
                cur = &b.left;
            }
            _ => bail!("unsupported path join"),
        }
    }
    parts.reverse();
    parts.push(value(right)?);
    Ok(Value::JoinPath { parts })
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

// File size and identity can disclose information about a path. Use the
// same read and taint as for file contents, without consulting the host.
fn metadata_read(expr: &Expr) -> Result<Value> {
    let path = boxed(expr)?;
    ensure!(
        matches!(&*path, Value::LitStr { v } if !v.is_empty() && !v.contains('\0')),
        "expected a literal metadata path"
    );
    Ok(Value::PathRead { path })
}

fn method(attr: &ast::ExprAttribute, args: &[Expr], keywords: &[ast::Keyword]) -> Result<Value> {
    let method = attr.attr.as_str();
    match (method, args, keywords) {
        ("quantiles", [input], [kw])
            if name(&attr.value)? == "statistics"
                && kw.arg.as_deref() == Some("n")
                && positive_integer(&kw.value) =>
        {
            return Ok(Value::CallPure {
                args: vec![reductions::data_source(input)?, Value::LitOther],
            });
        }
        ("most_common", [limit], [])
            if positive_integer(limit)
                && let Expr::Call(call) = attr.value.as_ref()
                && name(&call.func)? == "Counter" =>
        {
            return Ok(Value::CallPure {
                args: vec![function(call)?, Value::LitOther],
            });
        }
        ("dumps", [input], _) if name(&attr.value)? == "json" => {
            return reports::json_format(input, keywords);
        }
        ("getsize", [path], [])
            if let Expr::Attribute(module) = attr.value.as_ref()
                && module.attr.as_str() == "path"
                && name(&module.value)? == "os" =>
        {
            return metadata_read(path);
        }
        (_, _, []) => (),
        _ => bail!("unsupported Python keyword"),
    }
    // A bound name can be a file handle (`f = open(...)`, then `f.read()`)
    // or a `Path` value (`p = Path('d') / 'f'`, then `p.read_text()`).
    // The binding carries the lowered path and mode, so the same
    // read/write/delete decisions as a direct call are emitted. A bound
    // value that does not fit the method stays opaque.
    if let Expr::Name(recv) = attr.value.as_ref()
        && let Some(binding) = lookup(bindings, &recv.id)
    {
        return bound_method(bindings, binding, method, args, keywords);
    }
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
    if method == "count" {
        let [needle] = args else {
            bail!("expected one substring")
        };
        let text = report_text(&attr.value)?;
        let needle = value(needle)?;
        ensure!(
            matches!(&needle, Value::LitStr { v } if !v.is_empty()),
            "expected a nonempty literal substring"
        );
        return Ok(Value::CallPure {
            args: vec![text, needle],
        });
    }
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
    // `os.path.join(...)` joins path components. The checker folds the
    // parts only when every one is determined, and rejects a part that
    // is absolute or undetermined, so an escape through a later absolute
    // part stays opaque instead of discarding the prefix.
    if method == "join"
        && keywords.is_empty()
        && !args.is_empty()
        && let Expr::Attribute(module) = attr.value.as_ref()
        && module.attr.as_str() == "path"
        && name(&module.value)? == "os"
    {
        return Ok(Value::JoinPath {
            parts: args.iter().map(value).collect::<Result<Vec<_>>>()?,
        });
    }
    if let Expr::Call(call) = attr.value.as_ref() {
        ensure!(call.keywords.is_empty(), "unsupported method receiver");
        if name(&call.func)? == "open" && method == "read" && args.is_empty() {
            return value(&attr.value);
        }
        if method == "readline" && args.is_empty() {
            return read_open(&attr.value, &["r"]);
        }
        let [path] = call.args.as_slice() else {
            bail!("unsupported path")
        };
        ensure!(name(&call.func)? == "Path", "unsupported method receiver");
        if let ("samefile", [other]) = (method, args) {
            return Ok(Value::CallPure {
                args: vec![metadata_read(path)?, metadata_read(other)?],
            });
        }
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
        ("statistics", "median" | "stdev", [Expr::GeneratorExp(generator)]) => {
            generators::reduction(method, generator)
        }
        ("statistics", "median" | "stdev", [input]) => reductions::statistic(input),
        ("os", "getenv", [key]) => Ok(Value::EnvRead { key: boxed(key)? }),
        ("json", "load", [input]) => Ok(Value::CallPure {
            args: vec![read_open(input, &["r", "rb"])?],
        }),
        ("tomllib", "load", [input]) => Ok(Value::CallPure {
            args: vec![read_open(input, &["rb"])?],
        }),
        ("ast", "parse", [text]) | ("tomllib", "loads", [text]) => Ok(Value::CallPure {
            args: vec![report_text(text)?],
        }),
        ("re", "findall", [pattern, text, flags @ ..]) => findall(pattern, text, flags),
        ("json", "loads", [v]) => Ok(Value::CallPure {
            args: vec![value(v)?],
        }),
        _ => bail!("unsupported Python method"),
    }
}
