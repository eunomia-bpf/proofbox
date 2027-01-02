use super::{Binding, Bindings, Value, csv, empty_bindings, identifier, name, read_open, value};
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
        ("set", field, []) => return field_reduction(field, item, &clause.iter),
        ("sum", Expr::Compare(cmp), []) => {
            let Some(field) = membership_target(cmp) else {
                bail!("expected literal field membership")
            };
            return field_reduction(field, item, &clause.iter);
        }
        ("all" | "any", test, []) => predicate(test, item),
        ("sum", Expr::Call(call), []) if name(&call.func)? == "bool" => {
            call.keywords.is_empty()
                && matches!(call.args.as_slice(), [test] if predicate(test, item))
        }
        ("sum" | "median" | "stdev", Expr::Call(_), []) => {
            return csv::numeric_field(elt, item, &clause.iter);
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

// Generic comprehension lowering: decide every iterable, filter and
// output part through the one generic `call_pure` rule, in evaluation
// order. Each target shadows the outer bindings for the parts that
// follow it, so a load of a target name lowers to a plain variable
// rather than resolving to a stale file handle or path bound outside
// the comprehension; a target that shadows a reserved builtin or a
// module, an async clause, or an assignment expression anywhere in
// the comprehension stays opaque. Only the narrow projection and
// prefix shapes above keep their own, tighter lowerings.
pub(super) fn generic(
    bindings: &Bindings,
    generators: &[ast::Comprehension],
    parts: &[&Expr],
) -> Result<Value> {
    ensure!(!generators.is_empty(), "comprehension without a clause");
    let mut scope = bindings.clone();
    let mut lowered: Vec<Value> = Vec::new();
    for clause in generators {
        ensure!(!clause.is_async, "async comprehension");
        let mut targets = Vec::new();
        collect_targets(&clause.target, &mut targets)?;
        // Bind every target to plain data first, so a name repeated
        // within one target or bound again by a later clause shadows
        // the previous binding for the parts that follow.
        for target in &targets {
            scope.retain(|(n, _)| n != target);
            scope.insert(0, (target.clone(), Binding::Data));
        }
        lowered.push(value(&scope, &clause.iter)?);
        for cond in &clause.ifs {
            lowered.push(value(&scope, cond)?);
        }
    }
    for part in parts {
        lowered.push(value(&scope, part)?);
    }
    ensure!(
        !has_walrus_in(generators, parts),
        "assignment expression in comprehension"
    );
    Ok(Value::CallPure { args: lowered })
}

fn collect_targets(target: &Expr, out: &mut Vec<String>) -> Result<()> {
    match target {
        Expr::Name(name) => {
            let id = identifier(name.id.as_str(), true)?;
            ensure!(
                !super::MODULES.contains(&id),
                "comprehension target shadows a module"
            );
            out.push(id.to_owned());
        }
        Expr::Tuple(tuple) => {
            for elt in &tuple.elts {
                collect_targets(elt, out)?;
            }
        }
        Expr::List(list) => {
            for elt in &list.elts {
                collect_targets(elt, out)?;
            }
        }
        Expr::Starred(starred) => collect_targets(&starred.value, out)?,
        _ => bail!("unsupported comprehension target"),
    }
    Ok(())
}

fn has_walrus_in(generators: &[ast::Comprehension], parts: &[&Expr]) -> bool {
    generators.iter().any(|clause| {
        super::has_walrus(&clause.iter)
            || clause.ifs.iter().any(super::has_walrus)
            || super::has_walrus(&clause.target)
    }) || parts.iter().any(|part| super::has_walrus(part))
}

fn field_reduction(field: &Expr, item: &str, rows: &Expr) -> Result<Value> {
    ensure!(
        name(string_field_owner(field)?)? == item,
        "expected a literal string field of the local row"
    );
    Ok(Value::CallPure {
        args: vec![Value::Var {
            name: name(rows)?.to_owned(),
        }],
    })
}

fn string_field_owner(expr: &Expr) -> Result<&Expr> {
    match expr {
        Expr::Subscript(field)
            if let Expr::Constant(key) = field.slice.as_ref()
                && matches!(key.value, Constant::Str(_)) =>
        {
            Ok(&field.value)
        }
        _ => bail!("unsupported projection body"),
    }
}

fn membership_target(cmp: &ast::ExprCompare) -> Option<&Expr> {
    match cmp.comparators.as_slice() {
        [target]
            if cmp.ops == [ast::CmpOp::In]
                && matches!(cmp.left.as_ref(), Expr::Constant(c) if matches!(c.value, Constant::Str(_))) =>
        {
            Some(target)
        }
        _ => None,
    }
}

fn lines(expr: &Expr) -> Result<Value> {
    match expr {
        Expr::Name(_) => value(&empty_bindings(), expr),
        Expr::Call(call) => match call.func.as_ref() {
            Expr::Attribute(attr) if attr.attr.as_str() == "splitlines" => {
                value(&empty_bindings(), expr)
            }
            Expr::Name(_) => read_open(&empty_bindings(), expr, &["r"]),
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
            membership_target(cmp).and_then(|target| name(target).ok()) == Some(item)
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
    ensure!(!clause.is_async, "unsupported projection clause");
    let item = name(&clause.target)?;
    if !clause.ifs.is_empty() {
        return function_names(item, &list.elt, clause);
    }
    let subject = match list.elt.as_ref() {
        Expr::Call(call)
            if let Expr::Attribute(attr) = call.func.as_ref()
                && name(&attr.value)? == "json"
                && attr.attr.as_str() == "loads"
                && call.keywords.is_empty()
                && let [line] = call.args.as_slice() =>
        {
            line
        }
        expr => string_field_owner(expr)?,
    };
    ensure!(name(subject)? == item, "expected the local projection item");
    let input = value(&empty_bindings(), &clause.iter)?;
    ensure!(
        matches!(input, Value::Var { .. } | Value::CallPure { .. })
            || matches!(&input, Value::Open { mode, .. } if matches!(mode.as_str(), "r" | "rb")),
        "unsupported projection input"
    );
    Ok(Value::CallPure { args: vec![input] })
}

fn attribute(expr: &Expr, owner: &str, field: &str) -> bool {
    matches!(expr, Expr::Attribute(attr)
        if attr.attr.as_str() == field && name(&attr.value).ok() == Some(owner))
}

// Only this closed projection may discard its filter. Both uses of the
// node must refer to the comprehension target, leaving one tree dependency.
fn function_names(item: &str, body: &Expr, clause: &ast::Comprehension) -> Result<Value> {
    let [Expr::Call(test)] = clause.ifs.as_slice() else {
        bail!("unsupported projection clause")
    };
    ensure!(
        attribute(body, item, "name")
            && name(&test.func)? == "isinstance"
            && test.keywords.is_empty()
            && matches!(test.args.as_slice(), [node, class]
                if name(node)? == item && attribute(class, "ast", "FunctionDef")),
        "expected a local function name and type test"
    );
    let Expr::Call(walk) = &clause.iter else {
        bail!("expected a syntax tree traversal")
    };
    let [tree] = walk.args.as_slice() else {
        bail!("expected one syntax tree")
    };
    ensure!(
        attribute(&walk.func, "ast", "walk") && walk.keywords.is_empty(),
        "unsupported syntax tree traversal"
    );
    Ok(Value::CallPure {
        args: vec![Value::Var {
            name: name(tree)?.to_owned(),
        }],
    })
}

// A fixed prefix projection depends on the sequence alone. The separator
// and index must be literals and the receiver must be the local item.
pub(super) fn prefix_source<'a>(
    body: &Expr,
    clauses: &'a [ast::Comprehension],
) -> Result<&'a Expr> {
    let [clause] = clauses else {
        bail!("expected one prefix projection clause")
    };
    ensure!(
        !clause.is_async && clause.ifs.is_empty(),
        "unsupported prefix projection clause"
    );
    let item = name(&clause.target)?;
    let Expr::Subscript(field) = body else {
        bail!("expected a prefix field")
    };
    let Expr::Call(split) = field.value.as_ref() else {
        bail!("expected a split")
    };
    let [Expr::Constant(separator)] = split.args.as_slice() else {
        bail!("expected one literal separator")
    };
    ensure!(
        attribute(&split.func, item, "split")
            && split.keywords.is_empty()
            && matches!(&separator.value, Constant::Str(s) if !s.is_empty())
            && matches!(field.slice.as_ref(), Expr::Constant(c)
                if matches!(&c.value, Constant::Int(n) if *n == 0.into())),
        "expected the first field of the local item"
    );
    Ok(&clause.iter)
}
