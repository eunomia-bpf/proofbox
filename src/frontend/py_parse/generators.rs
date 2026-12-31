use super::{Value, csv, name, read_open, value};
use anyhow::{Result, bail, ensure};
use rustpython_parser::ast::{self, Constant, Expr};

// The generator body and filter must depend only on the local item and
// constants. Only then can one call_pure represent the whole reduction.
pub(super) fn reduction(op: &str, generator: &ast::ExprGeneratorExp) -> Result<Value> {
    let [clause] = generator.generators.as_slice() else {
        bail!("expected one generator clause")
    };
    ensure!(!clause.is_async, "async generator");
    let item = name(&clause.target)?;
    let elt = generator.elt.as_ref();
    let supported = match (op, elt, clause.ifs.as_slice()) {
        ("all" | "any", test, []) => predicate(test, item),
        ("sum", Expr::Call(call), []) if name(&call.func)? == "int" => {
            return csv::numeric_field(elt, item, &clause.iter);
        }
        ("sum", Expr::Call(call), []) => {
            call.keywords.is_empty()
                && name(&call.func)? == "bool"
                && matches!(call.args.as_slice(), [test] if predicate(test, item))
        }
        ("sum", Expr::Constant(c), filters) => {
            matches!(&c.value, Constant::Int(n) if *n == 1.into())
                && (filters.is_empty() || matches!(filters, [test] if predicate(test, item)))
        }
        _ => false,
    };
    ensure!(supported, "unsupported line reduction");

    Ok(Value::CallPure {
        args: vec![lines(&clause.iter)?],
    })
}

fn lines(expr: &Expr) -> Result<Value> {
    match expr {
        Expr::Name(_) => value(expr),
        Expr::Call(call) => match call.func.as_ref() {
            Expr::Attribute(attr) if attr.attr.as_str() == "splitlines" => value(expr),
            Expr::Name(_) => read_open(expr, &["r"]),
            _ => bail!("unsupported line source"),
        },
        _ => bail!("unsupported line source"),
    }
}

fn predicate(expr: &Expr, item: &str) -> bool {
    match expr {
        Expr::Call(call) => {
            call.args.is_empty()
                && call.keywords.is_empty()
                && matches!(call.func.as_ref(), Expr::Attribute(attr)
                    if attr.attr.as_str() == "strip" && name(&attr.value).ok() == Some(item))
        }
        Expr::Compare(cmp) => {
            matches!(cmp.left.as_ref(), Expr::Constant(c) if matches!(c.value, Constant::Str(_)))
                && cmp.ops == [ast::CmpOp::In]
                && matches!(cmp.comparators.as_slice(), [target] if name(target).ok() == Some(item))
        }
        _ => false,
    }
}

// The item is local to the comprehension. Only erase the body when it
// depends exclusively on that item and introduces no further effects.
pub(super) fn projection(list: &ast::ExprListComp) -> Result<Value> {
    let [clause] = list.generators.as_slice() else {
        bail!("expected one projection clause")
    };
    ensure!(
        !clause.is_async && clause.ifs.is_empty(),
        "unsupported projection clause"
    );
    let item = name(&clause.target)?;
    let subject = match list.elt.as_ref() {
        Expr::Subscript(field)
            if let Expr::Constant(key) = field.slice.as_ref()
                && matches!(key.value, Constant::Str(_)) =>
        {
            field.value.as_ref()
        }
        Expr::Call(call)
            if let Expr::Attribute(attr) = call.func.as_ref()
                && name(&attr.value)? == "json"
                && attr.attr.as_str() == "loads"
                && call.keywords.is_empty()
                && let [line] = call.args.as_slice() =>
        {
            line
        }
        _ => bail!("unsupported projection body"),
    };
    ensure!(name(subject)? == item, "expected the local projection item");
    let input = value(&clause.iter)?;
    ensure!(
        matches!(input, Value::Var { .. } | Value::CallPure { .. })
            || matches!(&input, Value::Open { mode, .. } if matches!(mode.as_str(), "r" | "rb")),
        "unsupported projection input"
    );
    Ok(Value::CallPure { args: vec![input] })
}
