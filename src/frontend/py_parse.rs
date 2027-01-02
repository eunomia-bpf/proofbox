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

#[derive(Clone, Serialize)]
pub struct Python {
    pub stmts: Vec<Statement>,
}

#[derive(Clone, Serialize)]
#[serde(tag = "op", rename_all = "snake_case")]
pub enum Statement {
    Assign {
        var: String,
        expr: Value,
    },
    Expr {
        expr: Value,
    },
    Import {
        module: String,
        names: Vec<String>,
    },
    If {
        then_body: Vec<Statement>,
        else_body: Vec<Statement>,
    },
    Loop {
        body: Vec<Statement>,
    },
    Opaque {
        line: usize,
        reason: String,
    },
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

/// What an assigned name is known to hold, mirroring the Lean source
/// frontend's `Bind` scope. Only file handles and `Path` values are
/// resolved; `Data` records that the name has some other value.
#[derive(Clone)]
pub(super) enum Binding {
    File { path: Value, mode: String },
    Path { value: Value },
    Data,
}

/// Most-recent-first statement bindings consulted when lowering a
/// receiver or a path argument.
type Bindings = Vec<(String, Binding)>;

/// No statement bindings: submodules lowering a nested expression have
/// no preceding statements to resolve a bound receiver against.
pub(super) fn empty_bindings() -> Bindings {
    Vec::new()
}

fn lookup<'a>(bindings: &'a Bindings, name: &str) -> Option<&'a Binding> {
    bindings
        .iter()
        .find(|(n, b)| n == name && !matches!(b, Binding::Data))
        .map(|(_, b)| b)
}

impl Binding {
    /// Does assigning `var` change what the lowered path refers to? The
    /// checker evaluates the path at its use, not where it was bound.
    fn depends_on(&self, var: &str) -> bool {
        fn mentions(path: &Value, var: &str) -> bool {
            match path {
                Value::LitStr { .. } => false,
                Value::Var { name } => name == var,
                Value::JoinPath { parts } => parts.iter().any(|part| mentions(part, var)),
                _ => true,
            }
        }
        match self {
            Self::File { path, .. } | Self::Path { value: path } => mentions(path, var),
            Self::Data => false,
        }
    }
}

/// Record what an assignment binds, after its right-hand side has been
/// lowered against the previous bindings. Any other right-hand side
/// is recorded as `Data`, so a rebinding never keeps a stale path.
/// So are bindings whose path uses the assigned name.
fn record(bindings: &mut Bindings, var: &str, rhs: &Expr, lowered: &Value) {
    let propagated = match rhs {
        Expr::Name(n) if n.id.as_str() != var => lookup(bindings, &n.id).cloned(),
        _ => None,
    };
    bindings.retain(|(name, _)| name != var);
    for (_, binding) in bindings.iter_mut() {
        if binding.depends_on(var) {
            *binding = Binding::Data;
        }
    }
    let bound = propagated.or_else(|| match rhs {
        Expr::Call(call) if call.keywords.is_empty() && name(&call.func).ok() == Some("open") => {
            if let Value::Open { path, mode } = lowered {
                Some(Binding::File {
                    path: (**path).clone(),
                    mode: mode.clone(),
                })
            } else {
                None
            }
        }
        Expr::Call(call)
            if call.keywords.is_empty()
                && call.args.len() == 1
                && name(&call.func).ok() == Some("Path") =>
        {
            Some(Binding::Path {
                value: lowered.clone(),
            })
        }
        Expr::BinOp(b)
            if b.op == ast::Operator::Div && matches!(lowered, Value::JoinPath { .. }) =>
        {
            Some(Binding::Path {
                value: lowered.clone(),
            })
        }
        _ => None,
    });
    let bound = bound.filter(|bound| !bound.depends_on(var));
    bindings.insert(0, (var.to_owned(), bound.unwrap_or(Binding::Data)));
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
        // `if` and the loops lower to the checker's over-approximation:
        // both branches of an `if`, and one iteration of a loop, are
        // decided. The condition and iterable must lower to an
        // effect-free value, or a read nested in them would be dropped;
        // a loop `else` is folded into the one decided iteration, so
        // its effects are decided too. Branches are lowered against a
        // copy of the bindings, so a binding made inside a branch never
        // leaks out, and a branch that assigns is rejected, matching
        // the checker's `isAssign` gate.
        Stmt::If(s) => {
            ensure!(pure(&value(bindings, &s.test)?), "effectful condition");
            Ok(Statement::If {
                then_body: branch(bindings, &s.body)?,
                else_body: branch(bindings, &s.orelse)?,
            })
        }
        // A `match` lowers to the same over-approximation as an `if`:
        // every case body is decided, nested as the `else` arm of the
        // preceding case, and an unmatched subject contributes nothing.
        // The subject must lower to an effect-free value, and no case
        // may bind a name or carry a guard, so no binding made by a
        // pattern is ever visible to a body or a later statement.
        Stmt::Match(s) => {
            ensure!(
                pure(&value(bindings, &s.subject)?),
                "effectful match subject"
            );
            match_cases(bindings, &s.cases)
        }
        Stmt::While(s) => {
            ensure!(pure(&value(bindings, &s.test)?), "effectful condition");
            let mut body = s.body.clone();
            body.extend(s.orelse.iter().cloned());
            Ok(Statement::Loop {
                body: branch(bindings, &body)?,
            })
        }
        Stmt::For(s) if s.type_comment.is_none() => {
            // The target gets no binding, so a use of it is unresolved.
            // An earlier value of the same name would be used instead.
            let target = name(s.target.as_ref())?;
            ensure!(
                bindings.iter().all(|(n, _)| n != target),
                "loop target already assigned"
            );
            ensure!(pure(&value(bindings, &s.iter)?), "effectful iterable");
            let mut body = s.body.clone();
            body.extend(s.orelse.iter().cloned());
            Ok(Statement::Loop {
                body: branch(bindings, &body)?,
            })
        }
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

/// Lower the remaining `match` cases to nested `if` statements deciding
/// each case body in turn. A case with a guard, or a pattern that
/// binds a name, is refused: a guard can observe a capture, and a
/// capture would change what a later statement refers to, which the
/// checker's branch handling cannot represent.
fn match_cases(bindings: &Bindings, cases: &[ast::MatchCase]) -> Result<Statement> {
    let Some((first, rest)) = cases.split_first() else {
        return Ok(Statement::Expr {
            expr: Value::LitOther,
        });
    };
    ensure!(first.guard.is_none(), "guarded match case");
    pure_pattern(bindings, &first.pattern)?;
    let else_body = match rest {
        [] => Vec::new(),
        _ => vec![match_cases(bindings, rest)?],
    };
    Ok(Statement::If {
        then_body: branch(bindings, &first.body)?,
        else_body,
    })
}

/// Whether a pattern can match without binding a name and without
/// consulting an effectful value. Value, singleton and nested
/// structural patterns qualify; any capture, wildcard binding or
/// mapping rest is refused.
fn pure_pattern(bindings: &Bindings, pattern: &ast::Pattern) -> Result<()> {
    match pattern {
        ast::Pattern::MatchValue(v) => {
            ensure!(pure(&value(bindings, &v.value)?), "effectful match pattern");
            Ok(())
        }
        ast::Pattern::MatchSingleton(_) => Ok(()),
        ast::Pattern::MatchSequence(s) => {
            for sub in &s.patterns {
                pure_pattern(bindings, sub)?;
            }
            Ok(())
        }
        ast::Pattern::MatchMapping(m) => {
            ensure!(m.rest.is_none(), "binding match pattern");
            for key in &m.keys {
                ensure!(pure(&value(bindings, key)?), "effectful match pattern");
            }
            for sub in &m.patterns {
                pure_pattern(bindings, sub)?;
            }
            Ok(())
        }
        ast::Pattern::MatchClass(c) => {
            ensure!(pure(&value(bindings, &c.cls)?), "effectful match pattern");
            for sub in c.patterns.iter().chain(c.kwd_patterns.iter()) {
                pure_pattern(bindings, sub)?;
            }
            Ok(())
        }
        ast::Pattern::MatchStar(s) => {
            ensure!(s.name.is_none(), "binding match pattern");
            Ok(())
        }
        ast::Pattern::MatchAs(a) => {
            ensure!(a.name.is_none(), "binding match pattern");
            match &a.pattern {
                Some(inner) => pure_pattern(bindings, inner),
                None => Ok(()),
            }
        }
        ast::Pattern::MatchOr(o) => {
            for sub in &o.patterns {
                pure_pattern(bindings, sub)?;
            }
            Ok(())
        }
    }
}

/// Lower a control-flow branch against a copy of the bindings. The copy
/// keeps a binding made inside a branch from leaking out, and the
/// checker's `isAssign` gate rejects an assigning branch, so a branch
/// can only add effects, never change what a later path refers to.
fn branch(bindings: &Bindings, stmts: &[Stmt]) -> Result<Vec<Statement>> {
    let mut local = bindings.clone();
    let mut out = Vec::new();
    for (i, stmt) in stmts.iter().enumerate() {
        // The checker drops bindings across branches and iterations, so
        // an assignment inside a branch would not be seen by a later
        // statement; reject it here rather than emit a branch the
        // checker refuses.
        ensure!(
            !matches!(stmt, Stmt::Assign(_)),
            "assignment inside control flow"
        );
        out.push(statement(&mut local, stmt, i + 1 == stmts.len())?);
    }
    Ok(out)
}

/// Does a lowered value carry no effect of its own? A value holding a
/// file open, a path or environment read, or a print can sit inside a
/// pure-looking wrapper, so the check recurses through every compound.
fn pure(v: &Value) -> bool {
    match v {
        Value::LitStr { .. } | Value::LitOther | Value::Var { .. } => true,
        Value::JoinPath { parts } => parts.iter().all(pure),
        Value::Binop { left, right } => pure(left) && pure(right),
        Value::CallPure { args } => args.iter().all(pure),
        _ => false,
    }
}

fn positive_integer(expr: &Expr) -> bool {
    matches!(expr, Expr::Constant(c) if matches!(&c.value, Constant::Int(n) if *n > 0.into()))
}

fn value(bindings: &Bindings, expr: &Expr) -> Result<Value> {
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
        Expr::Call(call) => function(bindings, call),
        Expr::BinOp(b) if b.op == ast::Operator::Add => Ok(Value::Binop {
            left: boxed(bindings, &b.left)?,
            right: boxed(bindings, &b.right)?,
        }),
        // `Path('d') / 'f'` joins path components. The checker folds the
        // parts only when every one is determined, and rejects a part
        // that is absolute or undetermined, so chained joins stay sound.
        Expr::BinOp(b) if b.op == ast::Operator::Div => join_parts(bindings, &b.left, &b.right),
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
                .map(|v| value(bindings, v))
                .collect::<Result<Vec<_>>>()?,
        }),
        Expr::FormattedValue(fv) if fv.format_spec.is_none() => Ok(value(bindings, &fv.value)?),
        // Check the numerator before lowering erases the method name.
        Expr::BinOp(b)
            if b.op == ast::Operator::FloorDiv
                && let Expr::Call(call) = b.left.as_ref()
                && let Expr::Attribute(attr) = call.func.as_ref()
                && attr.attr.as_str() == "count"
                && positive_integer(&b.right) =>
        {
            Ok(Value::CallPure {
                args: vec![value(bindings, &b.left)?, Value::LitOther],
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
                args: vec![value(bindings, &s.value)?, value(bindings, &s.slice)?],
            })
        }
        _ => bail!("unsupported Python expression"),
    }
}

fn function(bindings: &Bindings, call: &ast::ExprCall) -> Result<Value> {
    let args = call.args.as_slice();
    let keywords = call.keywords.as_slice();
    if let Expr::Attribute(attr) = call.func.as_ref() {
        if csv::is_reader(&call.func) {
            let [file] = args else {
                bail!("expected one CSV file")
            };
            return csv::reader(file, keywords);
        }
        return method(bindings, attr, args, keywords);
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
        ("print", [v], []) => Ok(Value::Stdout {
            val: boxed(bindings, v)?,
        }),
        ("print", [Expr::Constant(label), _, ..], _) if matches!(label.value, Constant::Str(_)) => {
            labelled_print(bindings, args, keywords)
        }
        ("open", [path], []) => Ok(Value::Open {
            path: boxed(bindings, path)?,
            mode: "r".into(),
        }),
        ("open", [path, mode], []) => {
            let Value::LitStr { v } = value(bindings, mode)? else {
                bail!("dynamic open mode")
            };
            ensure!(
                matches!(v.as_str(), "r" | "w" | "a" | "rb" | "wb"),
                "unsupported open mode"
            );
            Ok(Value::Open {
                path: boxed(bindings, path)?,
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
            args: vec![value(bindings, v)?],
        }),
        (op @ ("sum" | "all" | "any" | "set"), [Expr::GeneratorExp(generator)], []) => {
            generators::reduction(op, generator)
        }
        ("map", [callback, input], []) => reductions::mapped(callback, input),
        ("list", [input @ Expr::Call(inner)], []) if csv::is_reader(&inner.func) => {
            Ok(Value::CallPure {
                args: vec![value(bindings, input)?],
            })
        }
        ("list" | "sum", [input], []) => reductions::transform(input),
        (op @ ("min" | "max" | "sorted"), [input], [kw]) if kw.arg.as_deref() == Some("key") => {
            reductions::keyed(op, input, &kw.value)
        }
        _ => bail!("unsupported Python call"),
    }
}

fn labelled_print(
    bindings: &Bindings,
    columns: &[Expr],
    keywords: &[ast::Keyword],
) -> Result<Value> {
    // Only joining the columns is pure. Each value can carry its own reads.
    let mut args = columns
        .iter()
        .map(|c| value(bindings, c))
        .collect::<Result<Vec<_>>>()?;
    match keywords {
        [] => (),
        [kw] if kw.arg.as_deref() == Some("sep") => {
            let separator = value(bindings, &kw.value)?;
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
fn read_open(bindings: &Bindings, expr: &Expr, modes: &[&str]) -> Result<Value> {
    ensure!(
        matches!(expr, Expr::Call(file) if name(&file.func)? == "open"),
        "expected a direct file open"
    );
    let input = value(bindings, expr)?;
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
fn join_parts(bindings: &Bindings, left: &Expr, right: &Expr) -> Result<Value> {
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
                parts.push(value(bindings, single)?);
                break;
            }
            Expr::BinOp(b) if b.op == ast::Operator::Div => {
                parts.push(value(bindings, &b.right)?);
                cur = &b.left;
            }
            _ => bail!("unsupported path join"),
        }
    }
    parts.reverse();
    parts.push(value(bindings, right)?);
    Ok(Value::JoinPath { parts })
}

fn boxed(bindings: &Bindings, expr: &Expr) -> Result<Box<Value>> {
    Ok(Box::new(value(bindings, expr)?))
}

fn report_text(bindings: &Bindings, expr: &Expr) -> Result<Value> {
    // Lowering erases .read() and the distinction between text and bytes.
    let method = if let Expr::Call(call) = expr
        && let Expr::Attribute(attr) = call.func.as_ref()
    {
        Some(attr.attr.as_str())
    } else {
        None
    };
    let input = value(bindings, expr)?;
    match (&input, method) {
        (Value::LitStr { .. } | Value::Var { .. }, None)
        | (Value::EnvRead { .. }, Some("getenv"))
        | (Value::PathRead { .. }, Some("read_text")) => Ok(input),
        (Value::Open { mode, .. }, Some("read")) if mode == "r" => Ok(input),
        _ => bail!("expected a text input"),
    }
}

fn findall(bindings: &Bindings, pattern: &Expr, text: &Expr, flags: &[Expr]) -> Result<Value> {
    let pattern = value(bindings, pattern)?;
    ensure!(
        matches!(pattern, Value::LitStr { .. }),
        "expected a literal pattern"
    );
    let mut args = vec![pattern, report_text(bindings, text)?];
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

/// Lower a method on a bound file handle or `Path` value. Reads and
/// writes require the mode the binding was opened or written in, so a
/// handle opened for reading never becomes a write. A `Path` write keeps
/// the lowered payload, so taint flows through it as in a direct call.
fn bound_method(
    bindings: &Bindings,
    binding: &Binding,
    method: &str,
    args: &[Expr],
    keywords: &[ast::Keyword],
) -> Result<Value> {
    ensure!(keywords.is_empty(), "unsupported Python keyword");
    match (binding, method, args) {
        (Binding::File { path, mode }, "read" | "readline", []) if mode == "r" || mode == "rb" => {
            Ok(Value::PathRead {
                path: Box::new(path.clone()),
            })
        }
        (Binding::File { path, mode }, "write", [v]) if mode == "w" || mode == "a" => {
            Ok(Value::PathWrite {
                path: Box::new(path.clone()),
                val: boxed(bindings, v)?,
            })
        }
        (Binding::File { .. }, "read" | "readline" | "write", _) => {
            bail!("unsupported file handle method")
        }
        (Binding::Path { value }, "exists" | "is_file" | "is_dir" | "is_symlink", []) => {
            Ok(Value::PathRead {
                path: Box::new(value.clone()),
            })
        }
        // Enumerating a directory discloses its entry names, and nothing
        // else; a read of the directory is the same gate `ls` uses.
        // A pattern may not leave the directory (`..`, absolute, NUL).
        (Binding::Path { value }, "iterdir", []) => Ok(Value::PathRead {
            path: Box::new(value.clone()),
        }),
        (Binding::Path { value: bound }, "glob" | "rglob", [pattern]) => {
            let pattern = value(bindings, pattern)?;
            ensure!(
                matches!(&pattern, Value::LitStr { v }
                    if !v.is_empty() && !v.starts_with('/') && !v.contains('\0')
                        && !v.split('/').any(|part| part == "..")),
                "expected a safe literal glob pattern"
            );
            Ok(Value::PathRead {
                path: Box::new(bound.clone()),
            })
        }
        (Binding::Path { value }, "read_text" | "read_bytes", []) => Ok(Value::PathRead {
            path: Box::new(value.clone()),
        }),
        (Binding::Path { value }, "write_text" | "write_bytes", [v]) => Ok(Value::PathWrite {
            path: Box::new(value.clone()),
            val: boxed(bindings, v)?,
        }),
        (Binding::Path { value }, "unlink", []) => Ok(Value::PathDelete {
            path: Box::new(value.clone()),
        }),
        (Binding::Path { value }, "samefile", [other]) => Ok(Value::CallPure {
            args: vec![
                Value::PathRead {
                    path: Box::new(value.clone()),
                },
                metadata_read(bindings, other)?,
            ],
        }),
        _ => bail!("unsupported Python method"),
    }
}

// File size and identity can disclose information about a path. Use the
// same read and taint as for file contents, without consulting the host.
fn metadata_read(bindings: &Bindings, expr: &Expr) -> Result<Value> {
    let path = boxed(bindings, expr)?;
    ensure!(
        matches!(&*path, Value::LitStr { v }
            if !v.is_empty() && !v.contains('\0')
                && !v.split('/').any(|part| part == "..")),
        "expected a literal metadata path"
    );
    Ok(Value::PathRead { path })
}

fn method(
    bindings: &Bindings,
    attr: &ast::ExprAttribute,
    args: &[Expr],
    keywords: &[ast::Keyword],
) -> Result<Value> {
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
                args: vec![function(bindings, call)?, Value::LitOther],
            });
        }
        ("dumps", [input], _) if name(&attr.value)? == "json" => {
            return reports::json_format(input, keywords);
        }
        ("getsize" | "exists" | "isfile" | "isdir" | "lexists" | "islink", [path], [])
            if let Expr::Attribute(module) = attr.value.as_ref()
                && module.attr.as_str() == "path"
                && name(&module.value)? == "os" =>
        {
            // Existence and type are weaker than the size and identity
            // metadata above, so the same read and taint is a sound
            // over-approximation for them too.
            return metadata_read(bindings, path);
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
        let mapping = value(bindings, &attr.value)?;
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
        let text = report_text(bindings, &attr.value)?;
        let needle = value(bindings, needle)?;
        ensure!(
            matches!(&needle, Value::LitStr { v } if !v.is_empty()),
            "expected a nonempty literal substring"
        );
        return Ok(Value::CallPure {
            args: vec![text, needle],
        });
    }
    if matches!(method, "split" | "splitlines") {
        let mut inputs = vec![value(bindings, &attr.value)?];
        match (method, args) {
            (_, []) => (),
            ("split", [separator]) => {
                let sep = value(bindings, separator)?;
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
            parts: args
                .iter()
                .map(|a| value(bindings, a))
                .collect::<Result<Vec<_>>>()?,
        });
    }
    if let Expr::Call(call) = attr.value.as_ref() {
        ensure!(call.keywords.is_empty(), "unsupported method receiver");
        if name(&call.func)? == "open" && method == "read" && args.is_empty() {
            return value(bindings, &attr.value);
        }
        if method == "readline" && args.is_empty() {
            return read_open(bindings, &attr.value, &["r"]);
        }
        let [path] = call.args.as_slice() else {
            bail!("unsupported path")
        };
        ensure!(name(&call.func)? == "Path", "unsupported method receiver");
        if let ("samefile", [other]) = (method, args) {
            return Ok(Value::CallPure {
                args: vec![
                    metadata_read(bindings, path)?,
                    metadata_read(bindings, other)?,
                ],
            });
        }
        let path = boxed(bindings, path)?;
        return match (method, args) {
            ("exists" | "is_file" | "is_dir" | "is_symlink", []) => Ok(Value::PathRead { path }),
            ("iterdir", []) => Ok(Value::PathRead { path }),
            ("glob" | "rglob", [pattern]) => {
                let pattern = value(bindings, pattern)?;
                ensure!(
                    matches!(&pattern, Value::LitStr { v }
                        if !v.is_empty() && !v.starts_with('/') && !v.contains('\0')
                            && !v.split('/').any(|part| part == "..")),
                    "expected a safe literal glob pattern"
                );
                Ok(Value::PathRead { path })
            }
            ("read_text" | "read_bytes", []) => Ok(Value::PathRead { path }),
            ("write_text" | "write_bytes", [v]) => Ok(Value::PathWrite {
                path,
                val: boxed(bindings, v)?,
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
        // Listing a directory discloses its entry names only; a read of
        // the directory is the same gate `ls` uses. No argument reads
        // the current directory, which the checker joins to its cwd.
        ("os", "listdir" | "scandir", []) => Ok(Value::PathRead {
            path: Box::new(Value::LitStr { v: ".".into() }),
        }),
        ("os", "listdir" | "scandir", [dir]) => metadata_read(bindings, dir),
        ("os", "getenv", [key]) => Ok(Value::EnvRead {
            key: boxed(bindings, key)?,
        }),
        ("json", "load", [input]) => Ok(Value::CallPure {
            args: vec![read_open(bindings, input, &["r", "rb"])?],
        }),
        ("tomllib", "load", [input]) => Ok(Value::CallPure {
            args: vec![read_open(bindings, input, &["rb"])?],
        }),
        ("ast", "parse", [text]) | ("tomllib", "loads", [text]) => Ok(Value::CallPure {
            args: vec![report_text(bindings, text)?],
        }),
        ("re", "findall", [pattern, text, flags @ ..]) => findall(bindings, pattern, text, flags),
        ("json", "loads", [v]) => Ok(Value::CallPure {
            args: vec![value(bindings, v)?],
        }),
        _ => bail!("unsupported Python method"),
    }
}
