use super::{Value, csv, empty_bindings, name, read_open, value};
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

pub(super) fn keyed(op: &str, input: &Expr, key: &Expr) -> Result<Value> {
    if matches!(op, "min" | "max")
        && let Expr::Lambda(selector) = key
    {
        return csv::extremum(input, selector);
    }
    ensure!(
        matches!(name(key)?, "int" | "len"),
        "unsupported ordering key"
    );
    transform(input)
}
