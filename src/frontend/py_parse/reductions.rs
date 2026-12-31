use super::{Value, csv, name, read_open, value};
use anyhow::{Result, bail, ensure};
use rustpython_parser::ast::Expr;

// A fixed callback has no inputs beyond the item. Keep the iterable's
// entire expression, even when map defers iteration until a later statement.
pub(super) fn transform(source: &Expr) -> Result<Value> {
    let input = match source {
        Expr::Name(_) => value(source)?,
        Expr::Call(call) => match call.func.as_ref() {
            Expr::Name(n) if n.id.as_str() == "open" => read_open(source, &["r"])?,
            Expr::Name(n) if matches!(n.id.as_str(), "map" | "list") => value(source)?,
            _ => bail!("unsupported data source"),
        },
        _ => bail!("unsupported data source"),
    };
    Ok(Value::CallPure { args: vec![input] })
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
    if op == "max"
        && let Expr::Lambda(selector) = key
    {
        return csv::maximum(input, selector);
    }
    ensure!(
        matches!(name(key)?, "int" | "len"),
        "unsupported ordering key"
    );
    transform(input)
}
