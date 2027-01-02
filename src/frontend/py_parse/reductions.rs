use super::{Binding, Bindings, Value, ast, empty_bindings, identifier, name, read_open, value};
use anyhow::{Result, bail, ensure};
use rustpython_parser::ast::{Constant, Expr};

pub(super) fn statistic(source: &Expr) -> Result<Value> {
    let Expr::Subscript(samples) = source else {
        return transform(source);
    };
    let Expr::Slice(slice) = samples.slice.as_ref() else {
        bail!("expected a sample suffix")
    };
    ensure!(
        matches!(samples.value.as_ref(), Expr::Name(_))
            && slice.upper.is_none()
            && slice.step.is_none(),
        "expected a sample suffix"
    );
    let Some(start) = slice.lower.as_deref() else {
        bail!("expected a sample offset")
    };
    // Allow a literal count or a named value with literal field lookups.
    // value checks each index and keeps the offset's own dependencies.
    if !matches!(start, Expr::Constant(c) if matches!(c.value, Constant::Int(_))) {
        let mut root = start;
        while let Expr::Subscript(field) = root {
            root = &field.value;
        }
        name(root)?;
    }
    let suffix = Value::CallPure {
        args: vec![
            value(&empty_bindings(), &samples.value)?,
            value(&empty_bindings(), start)?,
        ],
    };
    Ok(Value::CallPure { args: vec![suffix] })
}

// A fixed callback has no inputs beyond the item. Keep the iterable's
// entire expression, even when map defers iteration until a later statement.
pub(super) fn transform(source: &Expr) -> Result<Value> {
    Ok(Value::CallPure {
        args: vec![data_source(source)?],
    })
}

pub(super) fn data_source(source: &Expr) -> Result<Value> {
    match source {
        Expr::Name(_) => value(&empty_bindings(), source),
        Expr::Call(call) => match call.func.as_ref() {
            Expr::Name(n) if n.id.as_str() == "open" => {
                read_open(&empty_bindings(), source, &["r"])
            }
            Expr::Name(n) if matches!(n.id.as_str(), "map" | "list") => {
                value(&empty_bindings(), source)
            }
            _ => bail!("unsupported data source"),
        },
        _ => bail!("unsupported data source"),
    }
}

pub(super) fn mapped(callback: &Expr, source: &Expr) -> Result<Value> {
    let fixed = match callback {
        Expr::Attribute(attr) => name(&attr.value)? == "json" && attr.attr.as_str() == "loads",
        _ => matches!(name(callback)?, "int" | "len"),
    };
    ensure!(fixed, "unsupported map callback");
    transform(source)
}

pub(super) fn keyed(bindings: &Bindings, input: &Expr, key: &Expr) -> Result<Value> {
    if let Expr::Lambda(lambda) = key {
        return lambda_key(bindings, input, lambda);
    }
    ensure!(
        matches!(name(key)?, "int" | "len"),
        "unsupported ordering key"
    );
    transform(input)
}

// A `key=` lambda decides the input and the body through the one
// generic `call_pure` rule: the key only repackages values, so the
// effects the checker must see are exactly those of the two parts.
// The body is decided against the parameter alone, so a free name,
// a nested lambda, a walrus or a comprehension in the body stays
// opaque, as do defaults, variadic or keyword-only parameters and a
// parameter shadowing a reserved name.
fn lambda_key(bindings: &Bindings, input: &Expr, lambda: &ast::ExprLambda) -> Result<Value> {
    let args = &lambda.args;
    let [param] = args.args.as_slice() else {
        bail!("expected a single key parameter")
    };
    ensure!(
        args.posonlyargs.is_empty()
            && args.kwonlyargs.is_empty()
            && args.vararg.is_none()
            && args.kwarg.is_none()
            && param.default.is_none()
            && param.def.annotation.is_none(),
        "unsupported key parameter"
    );
    let row = identifier(param.def.arg.as_str(), true)?;
    ensure!(
        body_depends_only_on_param(&lambda.body, row),
        "key body uses a free name"
    );
    let local = vec![(row.to_owned(), Binding::Data)];
    Ok(Value::CallPure {
        args: vec![value(bindings, input)?, value(&local, &lambda.body)?],
    })
}

// Every value name in the body is the parameter. Names in a call
// head are left to the call gate, which decides only fixed pure
// builtins and fixed module functions. A nested lambda, an
// assignment expression or a comprehension rebinds or defers, so
// the body stays opaque.
fn body_depends_only_on_param(expr: &Expr, param: &str) -> bool {
    fn head(expr: &Expr) -> bool {
        match expr {
            Expr::Name(_) => true,
            Expr::Attribute(attr) => head(&attr.value),
            _ => false,
        }
    }
    fn walk(expr: &Expr, param: &str) -> bool {
        match expr {
            Expr::Constant(_) => true,
            Expr::Name(n) => n.id.as_str() == param,
            Expr::Lambda(_)
            | Expr::NamedExpr(_)
            | Expr::ListComp(_)
            | Expr::SetComp(_)
            | Expr::DictComp(_)
            | Expr::GeneratorExp(_) => false,
            Expr::Call(call) => {
                head(&call.func)
                    && call.args.iter().all(|arg| walk(arg, param))
                    && call.keywords.iter().all(|kw| walk(&kw.value, param))
            }
            Expr::BoolOp(op) => op.values.iter().all(|value| walk(value, param)),
            Expr::BinOp(op) => walk(&op.left, param) && walk(&op.right, param),
            Expr::UnaryOp(op) => walk(&op.operand, param),
            Expr::IfExp(op) => {
                walk(&op.test, param) && walk(&op.body, param) && walk(&op.orelse, param)
            }
            Expr::Compare(op) => {
                walk(&op.left, param) && op.comparators.iter().all(|c| walk(c, param))
            }
            Expr::Subscript(op) => walk(&op.value, param) && walk(&op.slice, param),
            Expr::Slice(op) => {
                op.lower.as_deref().is_none_or(|e| walk(e, param))
                    && op.upper.as_deref().is_none_or(|e| walk(e, param))
                    && op.step.as_deref().is_none_or(|e| walk(e, param))
            }
            Expr::List(list) => list.elts.iter().all(|elt| walk(elt, param)),
            Expr::Tuple(list) => list.elts.iter().all(|elt| walk(elt, param)),
            Expr::Set(list) => list.elts.iter().all(|elt| walk(elt, param)),
            Expr::Dict(dict) => dict
                .keys
                .iter()
                .flatten()
                .chain(dict.values.iter())
                .all(|elt| walk(elt, param)),
            Expr::Starred(op) => walk(&op.value, param),
            Expr::JoinedStr(joined) => joined.values.iter().all(|value| walk(value, param)),
            Expr::FormattedValue(value) => {
                walk(&value.value, param)
                    && value
                        .format_spec
                        .as_deref()
                        .is_none_or(|spec| walk(spec, param))
            }
            Expr::Attribute(attr) => walk(&attr.value, param),
            _ => false,
        }
    }
    walk(expr, param)
}
