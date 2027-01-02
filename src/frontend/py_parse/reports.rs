use super::{
    Bindings, Value, empty_bindings, generators, name, positive_integer, read_open, report_text,
    value,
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

fn bytes(expr: &Expr) -> Result<Value> {
    let Some(file) = receiver(expr, "read") else {
        bail!("expected a full binary file read")
    };
    read_open(&empty_bindings(), file, &["rb"])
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

// The only use of the handle must be the operation on the opened file.
// A literal path and a named or literal payload have no nested effects.
pub(super) fn file_context(bindings: &Bindings, block: &ast::StmtWith) -> Result<(Value, String)> {
    let ([item], [ast::Stmt::Expr(body)]) = (block.items.as_slice(), block.body.as_slice()) else {
        bail!("expected one file and one operation")
    };
    let (Some(target), Expr::Call(file), Expr::Call(call)) =
        (&item.optional_vars, &item.context_expr, body.value.as_ref())
    else {
        bail!("expected a named file and a call")
    };
    let handle = name(target)?;
    ensure!(name(&file.func)? == "open", "expected a direct file open");
    let Value::Open { path, mode } = super::function(bindings, file)? else {
        bail!("expected a direct file open")
    };
    ensure!(
        matches!(*path, Value::LitStr { .. }),
        "expected a literal file path"
    );
    if mode == "r" {
        let [read] = call.args.as_slice() else {
            bail!("expected a single printed read")
        };
        let Some(source) = receiver(read, "readline") else {
            bail!("expected a first-line read")
        };
        ensure!(
            name(&call.func)? == "print" && call.keywords.is_empty() && name(source)? == handle,
            "expected a printed read from the opened file"
        );
        return Ok((
            Value::Stdout {
                val: Box::new(Value::Open { path, mode }),
            },
            handle.to_owned(),
        ));
    }
    ensure!(matches!(mode.as_str(), "w" | "a"), "expected a text output");
    Ok((
        Value::PathWrite {
            path,
            val: Box::new(written_value(bindings, handle, call)?),
        },
        handle.to_owned(),
    ))
}

fn written_value(bindings: &Bindings, handle: &str, call: &ast::ExprCall) -> Result<Value> {
    let Expr::Attribute(attr) = call.func.as_ref() else {
        bail!("expected a file write")
    };
    match (attr.attr.as_str(), call.args.as_slice()) {
        ("write", [text]) if name(&attr.value)? == handle && call.keywords.is_empty() => {
            let text = value(bindings, text)?;
            ensure!(
                matches!(&text, Value::LitStr { .. })
                    || matches!(&text, Value::Var { name } if name != handle),
                "expected a text literal or name"
            );
            Ok(text)
        }
        ("dump", [data, dest])
            if name(&attr.value)? == "json" && name(dest)? == handle && name(data)? != handle =>
        {
            json_format(data, &call.keywords)
        }
        _ => bail!("expected a write to the opened file"),
    }
}

pub(super) fn json_format(data: &Expr, keywords: &[ast::Keyword]) -> Result<Value> {
    let mut args = vec![value(&empty_bindings(), data)?];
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
