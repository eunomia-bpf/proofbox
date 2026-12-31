use super::{Value, name, value};
use anyhow::{Result, bail, ensure};
use rustpython_parser::ast::{Expr, ExprCall};

// A fixed callback has no inputs beyond the item. Keep the iterable's
// entire expression, even when map defers iteration until a later statement.
pub(super) fn transform(source: &Expr) -> Result<Value> {
    let input = match source {
        Expr::Name(_) => value(source)?,
        Expr::Call(call) => match name(&call.func)? {
            "open" => {
                let file = value(source)?;
                ensure!(
                    matches!(&file, Value::Open { mode, .. } if mode == "r"),
                    "expected a read-only text file"
                );
                file
            }
            "map" | "list" => value(source)?,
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

pub(super) fn keyed(call: &ExprCall) -> Result<Value> {
    let ([source], [key]) = (call.args.as_slice(), call.keywords.as_slice()) else {
        bail!("unsupported Python expression")
    };
    ensure!(
        matches!(name(&call.func), Ok("max" | "sorted"))
            && key.arg.as_deref() == Some("key")
            && matches!(name(&key.value), Ok("int" | "len")),
        "unsupported Python expression"
    );
    transform(source)
}
