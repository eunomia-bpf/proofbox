use super::{Expr, Value, ast, identifier, name, read_open, value};
use anyhow::{Result, bail, ensure};

pub(super) fn is_reader(func: &Expr) -> bool {
    matches!(func, Expr::Attribute(attr)
        if matches!(attr.attr.as_str(), "reader" | "DictReader")
            && name(&attr.value).ok() == Some("csv"))
}

pub(super) fn reader(input: &Expr, keywords: &[ast::Keyword]) -> Result<Value> {
    let file = read_open(input, &["r"])?;
    let mut args = vec![file];
    match keywords {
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
pub(super) fn numeric_field(body: &Expr, row: &str, rows: &Expr) -> Result<Value> {
    if let Expr::Call(convert) = body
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

pub(super) fn maximum(rows: &Expr, key: &ast::ExprLambda) -> Result<Value> {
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
    numeric_field(&key.body, identifier(param.def.arg.as_str(), true)?, rows)
}
