use super::{Value, name, read_open, value};
use anyhow::{Result, bail, ensure};
use rustpython_parser::ast::{self, Constant, Expr};

pub(super) fn line_set(expr: &Expr) -> Result<Value> {
    let Expr::Call(call) = expr else {
        bail!("expected a line set")
    };
    ensure!(
        name(&call.func)? == "set" && call.keywords.is_empty(),
        "expected a line set"
    );
    let input = match call.args.as_slice() {
        [source @ Expr::Name(_)] => value(source)?,
        [source] => read_open(source, &["r"])?,
        _ => bail!("expected one line source"),
    };
    Ok(Value::CallPure { args: vec![input] })
}

// Check the method before lowering erases the distinction between a file
// object and its contents, or between a text and binary path read.
fn receiver<'a>(expr: &'a Expr, method: &str) -> Option<&'a Expr> {
    if let Expr::Call(call) = expr
        && call.args.is_empty()
        && call.keywords.is_empty()
        && let Expr::Attribute(attr) = call.func.as_ref()
        && attr.attr.as_str() == method
    {
        Some(&attr.value)
    } else {
        None
    }
}

fn bytes(expr: &Expr) -> Result<Value> {
    let Some(file) = receiver(expr, "read") else {
        bail!("expected a full binary file read")
    };
    read_open(file, &["rb"])
}

pub(super) fn byte_equality(cmp: &ast::ExprCompare) -> Result<Value> {
    let [right] = cmp.comparators.as_slice() else {
        bail!("expected one comparison")
    };
    Ok(Value::CallPure {
        args: vec![bytes(&cmp.left)?, bytes(right)?],
    })
}

fn text_field(expr: &Expr) -> Result<Value> {
    let stripped = receiver(expr, "strip");
    let source = stripped.unwrap_or(expr);
    ensure!(
        receiver(source, "read_text").is_some(),
        "expected a text file field"
    );
    let read = value(source)?;
    ensure!(
        matches!(read, Value::PathRead { .. }),
        "expected a path read"
    );
    if stripped.is_some() {
        Ok(Value::CallPure { args: vec![read] })
    } else {
        Ok(read)
    }
}

pub(super) fn text_fields(dict: &ast::ExprDict) -> Result<Value> {
    ensure!(!dict.keys.is_empty(), "expected text file fields");
    let mut args = Vec::new();
    // Keep every evaluated value, including earlier reads of duplicate keys.
    for (key, field) in dict.keys.iter().zip(&dict.values) {
        let Some(Expr::Constant(key)) = key else {
            bail!("expected a literal field name")
        };
        let Constant::Str(key) = &key.value else {
            bail!("expected a literal field name")
        };
        args.push(Value::LitStr { v: key.clone() });
        args.push(text_field(field)?);
    }
    Ok(Value::CallPure { args })
}
