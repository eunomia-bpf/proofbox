use super::{
    Value, csv, empty_bindings, has_walrus, identifier, is_fixed_call_name, name, read_open, value,
};
use anyhow::{Result, bail, ensure};
use rustpython_parser::ast::{Constant, Expr, ExprContext, ExprLambda, Keyword};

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
            Expr::Name(n) if matches!(n.id.as_str(), "map" | "filter" | "list") => {
                value(&empty_bindings(), source)
            }
            _ => bail!("unsupported data source"),
        },
        _ => bail!("unsupported data source"),
    }
}

// A `map` or `filter` callback has no inputs beyond the item. Keep
// the iterable's entire expression, even when either defers
// iteration until a later statement.
pub(super) fn mapped(callback: &Expr, source: &Expr) -> Result<Value> {
    let fixed = match callback {
        Expr::Attribute(attr) => name(&attr.value)? == "json" && attr.attr.as_str() == "loads",
        _ => matches!(name(callback)?, "int" | "len"),
    };
    ensure!(fixed, "unsupported map or filter callback");
    transform(source)
}

pub(super) fn keyed(
    bindings: &super::Bindings,
    op: &str,
    input: &Expr,
    kws: &[Keyword],
) -> Result<Value> {
    // `reverse` flips only the order of the result, never an effect,
    // so its value decides through the one generic `call_pure` rule
    // alongside the input, exactly as a positional argument. `min`
    // and `max` take no `reverse`, so one there stays opaque.
    let mut key: Option<&Expr> = None;
    let mut reverse: Option<&Expr> = None;
    for kw in kws {
        match kw.arg.as_deref() {
            Some("key") => ensure!(key.is_none(), "duplicate key"),
            Some("reverse") => ensure!(reverse.is_none(), "duplicate reverse"),
            _ => bail!("unsupported reduction keyword"),
        }
        if kw.arg.as_deref() == Some("key") {
            key = Some(&kw.value);
        } else {
            reverse = Some(&kw.value);
        }
    }
    if reverse.is_some() && op != "sorted" {
        bail!("reverse applies to sorted only");
    }
    let base = match key {
        Some(key) => keyed_with_key(op, input, key)?,
        // A bare `reverse=` keeps the narrow data-source shape when
        // the input is one; any other input (a method call on a
        // file, a conversion) decides through the generic rule.
        None => match transform(input) {
            Ok(value) => value,
            Err(_) => Value::CallPure {
                args: vec![value(bindings, input)?],
            },
        },
    };
    match reverse {
        Some(reverse) => Ok(Value::CallPure {
            args: vec![base, value(bindings, reverse)?],
        }),
        None => Ok(base),
    }
}

fn keyed_with_key(op: &str, input: &Expr, key: &Expr) -> Result<Value> {
    if matches!(op, "min" | "max")
        && let Expr::Lambda(selector) = key
        && let Ok(value) = csv::extremum(input, selector)
    {
        return Ok(value);
    }
    if matches!(op, "min" | "max" | "sorted")
        && let Expr::Lambda(selector) = key
        && let Ok(value) = lambda_key(input, selector)
    {
        return Ok(value);
    }
    ensure!(
        matches!(name(key)?, "int" | "len"),
        "unsupported ordering key"
    );
    transform(input)
}

/// A lambda `key` for `min`/`max`/`sorted`: the key is applied to
/// each item of the input, so lowering the input and the body
/// through the generic `call_pure` rule decides every effect either
/// could carry — a read in the iterable or in the body reaches the
/// checker, as for a plain `key=int`. The single parameter is a
/// fresh, non-reserved name, bound by no enclosing comprehension;
/// the body is lowered against a scope with no bindings, so a free
/// name in the body (including a shadowed reserved name) stays
/// unbound rather than resolving to a stale value. Defaults,
/// positional-only, keyword-only and variadic parameters stay
/// opaque, as do bodies carrying an effect on a name the parameter
/// does not bind.
fn lambda_key(input: &Expr, lambda: &ExprLambda) -> Result<Value> {
    let args = &lambda.args;
    let [param] = args.args.as_slice() else {
        bail!("expected a single row parameter")
    };
    ensure!(
        args.posonlyargs.is_empty()
            && args.kwonlyargs.is_empty()
            && args.vararg.is_none()
            && args.kwarg.is_none()
            && param.default.is_none(),
        "unsupported row parameter"
    );
    let param = identifier(param.def.arg.as_str(), true)?;
    ensure!(!param.contains("__"), "unsupported row parameter");
    // The body may read the parameter and pure data only: a call to
    // a fixed conversion or a pure method, a field of the parameter,
    // or any other expression whose own effects decide through
    // `value`. An `open` or `print` in the body is refused by
    // `value` itself, and a walrus rebinds the parameter.
    ensure!(!has_walrus(&lambda.body), "unsupported lambda key");
    // The body is lowered against the empty scope: the parameter
    // resolves to a plain variable and any other name stays a
    // plain variable too, which the checker treats as data, so
    // the only sound use is the parameter itself. A free name
    // that is a reserved builtin or a module is refused by
    // `identifier`, and a free name that is not the parameter
    // would read a stale value, so reject those here.
    // A call whose function is a reserved builtin or a module
    // name is decided by `value` through its fixed gate; only
    // the parameter itself may appear as a plain free name.
    ensure!(
        lambda_body_names(&lambda.body)
            .iter()
            .all(|name| *name == param || is_fixed_call_name(name)),
        "free name in lambda key"
    );
    let body = value(&empty_bindings(), &lambda.body)?;
    let input_value = value(&empty_bindings(), input)?;
    Ok(Value::CallPure {
        args: vec![input_value, body],
    })
}

/// The free `Name` loads of an expression, without descending into
/// a nested lambda or comprehension target.
fn lambda_body_names(expr: &Expr) -> Vec<&str> {
    match expr {
        Expr::Name(n) if n.ctx == ExprContext::Load => vec![n.id.as_str()],
        Expr::Lambda(_) => Vec::new(),
        Expr::ListComp(_) | Expr::SetComp(_) | Expr::DictComp(_) | Expr::GeneratorExp(_) => {
            Vec::new()
        }
        _ => children(expr)
            .into_iter()
            .flat_map(lambda_body_names)
            .collect(),
    }
}

fn children(expr: &Expr) -> Vec<&Expr> {
    use rustpython_parser::ast::*;
    match expr {
        Expr::BoolOp(o) => o.values.iter().collect(),
        Expr::NamedExpr(o) => vec![&o.value],
        Expr::BinOp(o) => vec![&o.left, &o.right],
        Expr::UnaryOp(o) => vec![&o.operand],
        Expr::IfExp(o) => vec![&o.test, &o.body, &o.orelse],
        Expr::Dict(o) => o
            .keys
            .iter()
            .filter_map(|k| k.as_ref())
            .chain(o.values.iter())
            .collect(),
        Expr::Set(o) => o.elts.iter().collect(),
        Expr::List(o) => o.elts.iter().collect(),
        Expr::Tuple(o) => o.elts.iter().collect(),
        Expr::Call(o) => std::iter::once(&*o.func)
            .chain(o.args.iter())
            .chain(o.keywords.iter().map(|k| &k.value))
            .collect(),
        Expr::Attribute(o) => vec![&*o.value],
        Expr::Subscript(o) => vec![&*o.value, &*o.slice],
        Expr::Starred(o) => vec![&*o.value],
        Expr::Compare(o) => std::iter::once(&*o.left)
            .chain(o.comparators.iter())
            .collect(),
        Expr::FormattedValue(o) => std::iter::once(&*o.value)
            .chain(o.format_spec.as_deref())
            .collect(),
        Expr::JoinedStr(o) => o.values.iter().collect(),
        Expr::Await(o) => vec![&*o.value],
        Expr::Yield(o) => o.value.as_deref().into_iter().collect(),
        Expr::YieldFrom(o) => vec![&*o.value],
        Expr::Slice(o) => o
            .lower
            .as_deref()
            .into_iter()
            .chain(o.upper.as_deref())
            .chain(o.step.as_deref())
            .collect(),
        Expr::Constant(_) | Expr::Name(_) => Vec::new(),
        Expr::ListComp(_)
        | Expr::SetComp(_)
        | Expr::DictComp(_)
        | Expr::GeneratorExp(_)
        | Expr::Lambda(_) => Vec::new(),
    }
}
