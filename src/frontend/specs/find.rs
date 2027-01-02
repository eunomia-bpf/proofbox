// Read or delete the root of each supported `find` invocation. The scan
// mirrors the checker's `findRoots` / `findActionOk` split: predicates
// consume one value, `-print` / `-print0` / `-ls` / `-prune` are inert,
// `-empty` names no path, and `-delete` adds an effect. The boolean
// structure (`!`, `-a`, `-o`, `(`, `)` and `,`) only joins predicates;
// it names no path itself. Anything else leaves the command opaque, as
// does a predicate with no value, a second root, an unbalanced group or
// a dangling operator, so the checker never sees a shape its operand
// model cannot describe.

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
    // `-printf` takes a format only; it writes to stdout, like `-print`.
    "-printf",
];

const INERT_ACTIONS: &[&str] = &["-print", "-print0", "-ls", "-prune"];

// `!`, `(`, `)` and `,` start the expression, so find would search `.`.
fn root(value: &str) -> bool {
    !value.is_empty() && value != "!" && !value.starts_with(['-', '(', ')', ','])
}

struct Parser<'a> {
    args: &'a [&'a str],
    i: usize,
}

impl<'a> Parser<'a> {
    fn peek(&self) -> Option<&'a str> {
        self.args.get(self.i).copied()
    }

    fn next(&mut self) -> Option<&'a str> {
        let value = self.peek();
        self.i += 1;
        value
    }

    fn expression(&mut self) -> bool {
        if !self.or_expr() {
            return false;
        }
        while self.peek() == Some(",") {
            self.i += 1;
            if !self.or_expr() {
                return false;
            }
        }
        true
    }

    fn or_expr(&mut self) -> bool {
        if !self.and_expr() {
            return false;
        }
        while self.peek() == Some("-o") {
            self.i += 1;
            if !self.and_expr() {
                return false;
            }
        }
        true
    }

    fn and_expr(&mut self) -> bool {
        if !self.primary() {
            return false;
        }
        loop {
            match self.peek() {
                Some("-a") => {
                    self.i += 1;
                    if !self.primary() {
                        return false;
                    }
                }
                Some("-o") | Some(",") | Some(")") | None => return true,
                Some(_) => {
                    if !self.primary() {
                        return false;
                    }
                }
            }
        }
    }

    fn primary(&mut self) -> bool {
        let Some(action) = self.next() else {
            return false;
        };
        match action {
            "!" => self.primary(),
            "(" => {
                if !self.expression() {
                    return false;
                }
                self.next() == Some(")")
            }
            "," => false,
            a if VALUE_FLAGS.contains(&a) => self.next().is_some_and(|value| !value.is_empty()),
            a if INERT_ACTIONS.contains(&a) || a == "-delete" || a == "-empty" => true,
            _ => false,
        }
    }
}

pub(super) fn report(args: &[&str]) -> bool {
    // One or more leading roots; the expression follows and must consume
    // every remaining argument.
    let mut parser = Parser { args, i: 0 };
    let Some(first) = parser.next() else {
        return false;
    };
    if !root(first) {
        return false;
    }
    while let Some(next) = parser.peek() {
        if !root(next) {
            break;
        }
        parser.i += 1;
    }
    // No expression after the roots (`find .`) is valid: every root
    // has been consumed and nothing remains to parse.
    parser.i == args.len() || (parser.expression() && parser.i == args.len())
}
