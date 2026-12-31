use super::{Expr, Value, ast, name, value};
use anyhow::{Result, bail, ensure};

fn is_reader(call: &ast::ExprCall) -> bool {
    matches!(call.func.as_ref(), Expr::Attribute(attr)
        if matches!(attr.attr.as_str(), "reader" | "DictReader")
            && name(&attr.value).ok() == Some("csv"))
}

fn reader(call: &ast::ExprCall) -> Result<Value> {
    let [input @ Expr::Call(file)] = call.args.as_slice() else {
        bail!("expected one CSV file")
    };
    // Check the syntax too, since open(...).read() lowers to the same value.
    ensure!(name(&file.func)? == "open", "expected a direct CSV open");
    let file = value(input)?;
    ensure!(
        matches!(&file, Value::Open { mode, .. } if mode == "r"),
        "expected a read-only text file"
    );
    let mut args = vec![file];
    match call.keywords.as_slice() {
        [] => (),
        [kw] if kw.arg.as_deref() == Some("delimiter") => {
            let sep = value(&kw.value)?;
            ensure!(
                matches!(&sep, Value::LitStr { v } if v.chars().count() == 1),
                "expected one literal delimiter character"
            );
            args.push(sep);
        }
        _ => bail!("unsupported CSV reader option"),
    }
    Ok(Value::CallPure { args })
}

// Only int(row["field"]) is closed over the local row. Neither the
// conversion nor the literal field selection adds another dependency.
fn numeric_field(body: &Expr, row: &str, rows: &Expr) -> Result<Value> {
    if row != "int"
        && let Expr::Call(convert) = body
        && name(&convert.func)? == "int"
        && convert.keywords.is_empty()
        && let [Expr::Subscript(field)] = convert.args.as_slice()
        && name(&field.value)? == row
        && let Expr::Constant(key) = field.slice.as_ref()
        && matches!(key.value, ast::Constant::Str(_))
    {
        let input = Value::Var {
            name: name(rows)?.to_owned(),
        };
        return Ok(Value::CallPure { args: vec![input] });
    }
    bail!("expected a numeric field of the local row")
}

fn sum(generator: &ast::ExprGeneratorExp) -> Result<Value> {
    let [clause] = generator.generators.as_slice() else {
        bail!("expected one row clause")
    };
    ensure!(
        !clause.is_async && clause.ifs.is_empty(),
        "unsupported row clause"
    );
    numeric_field(&generator.elt, name(&clause.target)?, &clause.iter)
}

fn maximum(rows: &Expr, key: &ast::ExprLambda) -> Result<Value> {
    let args = &key.args;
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
    numeric_field(&key.body, param.def.arg.as_str(), rows)
}

pub(super) fn report(call: &ast::ExprCall) -> Option<Result<Value>> {
    if is_reader(call) {
        return Some(reader(call));
    }
    let [input] = call.args.as_slice() else {
        return None;
    };
    match (name(&call.func).ok()?, input, call.keywords.as_slice()) {
        ("list", Expr::Call(inner), []) if is_reader(inner) => {
            Some(reader(inner).map(|file| Value::CallPure { args: vec![file] }))
        }
        ("sum", Expr::GeneratorExp(generator), [])
            if let Expr::Call(c) = generator.elt.as_ref()
                && name(&c.func).ok() == Some("int") =>
        {
            Some(sum(generator))
        }
        ("max", rows, [kw])
            if kw.arg.as_deref() == Some("key")
                && let Expr::Lambda(key) = &kw.value =>
        {
            Some(maximum(rows, key))
        }
        _ => None,
    }
}
