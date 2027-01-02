use super::{
    Value, empty_bindings, generators, name, positive_integer, read_open, report_text, value,
};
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
    let [source] = call.args.as_slice() else {
        bail!("expected one line source")
    };
    line_reduction(source)
}

fn line_reduction(source: &Expr) -> Result<Value> {
    let input = match source {
        Expr::Name(_) => value(&empty_bindings(), source)?,
        _ => read_open(&empty_bindings(), source, &["r"])?,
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

pub(super) fn line_prefix(input: &Expr, slice: &ast::ExprSlice) -> Result<Value> {
    let Some(text) = receiver(input, "splitlines") else {
        bail!("expected a splitlines prefix")
    };
    ensure!(
        slice.lower.is_none()
            && slice.step.is_none()
            && slice.upper.as_deref().is_some_and(positive_integer),
        "expected a positive line limit"
    );
    let lines = Value::CallPure {
        args: vec![report_text(&empty_bindings(), text)?],
    };
    Ok(Value::CallPure {
        args: vec![lines, Value::LitOther],
    })
}

pub(super) fn counter(input: &Expr) -> Result<Value> {
    if let Expr::GeneratorExp(generator) = input {
        let source = generators::prefix_source(&generator.elt, &generator.generators)?;
        return line_reduction(source);
    }
    // Recognize the complete word-count chain without admitting arbitrary
    // receivers or dropping any arguments to read, lower or split.
    let Some(file) = receiver(input, "split")
        .and_then(|text| receiver(text, "lower"))
        .and_then(|read| receiver(read, "read"))
    else {
        bail!("expected a prefix generator or lowercased words")
    };
    let pure = |arg| Value::CallPure { args: vec![arg] };
    let lower = pure(read_open(&empty_bindings(), file, &["r"])?);
    let words = pure(lower);
    Ok(pure(words))
}

fn text_field(expr: &Expr) -> Result<Value> {
    let stripped = receiver(expr, "strip");
    let source = stripped.unwrap_or(expr);
    ensure!(
        receiver(source, "read_text").is_some(),
        "expected a text file field"
    );
    let read = value(&empty_bindings(), source)?;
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

pub(super) fn json_format(data: &Expr, keywords: &[ast::Keyword]) -> Result<Value> {
    json_format_excluding(data, keywords, None)
}

pub(super) fn json_format_excluding(
    data: &Expr,
    keywords: &[ast::Keyword],
    exclude: Option<&str>,
) -> Result<Value> {
    let lowered = value(&empty_bindings(), data)?;
    ensure!(
        !matches!(&lowered, Value::Var { name } if Some(name.as_str()) == exclude),
        "dump of the destination handle itself"
    );
    let mut args = vec![lowered];
    match keywords {
        [] => (),
        [kw] if kw.arg.as_deref() == Some("indent")
            && matches!(&kw.value, Expr::Constant(c) if matches!(c.value, Constant::Int(_))) =>
        {
            args.push(Value::LitOther)
        }
        _ => bail!("unsupported Python keyword"),
    }
    Ok(Value::CallPure { args })
}
