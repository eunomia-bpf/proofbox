// Read or delete the root of each supported `find` invocation. The scan
// mirrors the checker's `findValueFlags` / `findActionOk` split: predicates
// consume one value, `-print` / `-ls` / `-prune` are inert, and only
// `-delete` adds an effect. Anything else leaves the command opaque, as
// does a predicate with no value or a second root, so the checker never
// sees a shape its operands model cannot describe.

const VALUE_FLAGS: &[&str] = &[
    "-name",
    "-iname",
    "-path",
    "-ipath",
    "-regex",
    "-iregex",
    "-type",
    "-maxdepth",
    "-mindepth",
    "-size",
    "-mtime",
    "-atime",
    "-ctime",
    "-newer",
    "-perm",
    "-user",
    "-group",
    "-uid",
    "-gid",
    "-links",
];

const INERT_ACTIONS: &[&str] = &["-print", "-ls", "-prune"];

// `!`, `(`, `)` and `,` start the expression, so find would search `.`.
fn root(value: &str) -> bool {
    !value.is_empty() && value != "!" && !value.starts_with(['-', '(', ')', ','])
}

pub(super) fn report(args: &[&str]) -> bool {
    let mut rest = args;
    let Some((first, tail)) = rest.split_first() else {
        return false;
    };
    if !root(first) {
        return false;
    }
    rest = tail;
    while let Some((action, tail)) = rest.split_first() {
        if VALUE_FLAGS.contains(action) {
            rest = match tail.split_first() {
                Some((value, next)) if !value.is_empty() => next,
                _ => return false,
            };
        } else if INERT_ACTIONS.contains(action) || *action == "-delete" {
            rest = tail;
        } else {
            return false;
        }
    }
    true
}
