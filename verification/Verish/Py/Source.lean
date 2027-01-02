import PyLean.PyGrammar.Peg.Interp
import Verish.Py.Analyzer

/-!
# Python source frontend

`translate` parses Python source with the in-tree model of CPython's PEG parser
and lowers the tree to `PyAst`.  It accepts only straight-line code in which
every file path is a compile-time constant.  Any other construct yields `none`,
which the analyzer maps to the rejecting summary.

The soundness statements below are relative to the trace semantics `runPy`.
That the lowering and `runPy` agree with CPython is not proved.  Allowlisted
imports are assumed to reach the standard library, as under `python3 -I`.
-/
namespace Verish.Py.Source

open PyLean.PyGrammar

/-- What a module-level name is known to hold. -/
inductive Bind where
  /-- A string constant. -/
  | lit (s : String)
  /-- A `pathlib.Path` of a constant string. -/
  | path (s : String)
  /-- A value of a builtin type whose contents are unknown. -/
  | data
  /-- An open file on a constant path. -/
  | file (path mode : String)
  | osMod
  | sysMod
  | pathlibMod
  | pathCls
  /-- A closed file: every use is rejected. -/
  | closed

abbrev Scope := List (String × Bind)

def text (cps : List Nat) : String := String.ofList (cps.map Char.ofNat)

/-- Builtins the lowering gives a meaning to; rebinding one is rejected. -/
def reserved (x : String) : Bool :=
  ["open", "print", "len", "str", "int", "repr", "abs", "float", "bool", "round", "chr",
    "ord", "hex", "oct", "bin", "type"].contains x || x.startsWith "__"

/-- The plain names a `for` target unpacks into, or `none` for a
starred or non-name element and for an empty target. A tuple or list
target recurses through its elements, in order. -/
def forTargetNames : Ast → Option (List String)
  | .node .Name (.ident x :: _) _ => some [text x]
  | .node .Tuple [.seq elts, _] _ => elts.foldrM (fun e acc => (forTargetNames e).bind fun ns => some (ns ++ acc)) ([] : List String)
  | .node .List [.seq elts, _] _ => elts.foldrM (fun e acc => (forTargetNames e).bind fun ns => some (ns ++ acc)) ([] : List String)
  | _ => none

/-- A `for` target is usable when every unpacked name is fresh and
unreserved, no name repeats, and at least one name is unpacked: the
body is decided against the outer scope, so an already-bound name
would be read as the stale value. -/
def forTargetsOk (Γ : Scope) (target : Ast) : Bool :=
  match forTargetNames target with
  | some names => !names.isEmpty && names.all (fun x =>
      !reserved x && (Γ.lookup x).isNone)
    && names.length == names.eraseDups.length
  | none => false

def bind (Γ : Scope) (x : String) (b : Bind) : Option Scope :=
  if reserved x then none else some ((x, b) :: Γ)

/-- `..` is rejected: lexical normalisation disagrees with symlink resolution. -/
def plainPath (s : String) : Option String :=
  if (s.splitOn "/").contains ".." then none else some s

/-- Join relative constant components; an absolute or empty one is rejected. -/
def joinConst (a b : String) : Option String :=
  if b.startsWith "/" || b.isEmpty || a.isEmpty then none else some (a ++ "/" ++ b)

/-- Open modes, normalised to the spelling `runPy` interprets. A
`+` mode is the same access with both directions enabled, so it
normalises to the one read-write class `rw`, in either spelling
order and with either text or binary suffix. -/
def openMode : String → Option String
  | "r" | "rt" => some "r"
  | "rb" => some "rb"
  | "w" | "wb" | "a" | "ab" | "x" | "xb" => some "w"
  | "r+" | "rb+" | "r+b" | "w+" | "wb+" | "w+b" | "a+" | "ab+" | "a+b"
  | "x+" | "xb+" | "x+b" => some "rw"
  | _ => none

/-- The value of a constant string expression. -/
def constStr (Γ : Scope) : Nat → Ast → Option String
  | 0, _ => none
  | n + 1, e =>
    match e with
    | .node .Constant (.const (.str s) :: _) _ => some (text s)
    | .node .Name (.ident x :: _) _ =>
      match Γ.lookup (text x) with
      | some (.lit s) => some s
      | _ => none
    | .node .BinOp [l, .node .Add _ _, r] _ =>
      match constStr Γ n l, constStr Γ n r with
      | some a, some b => some (a ++ b)
      | _, _ => none
    | .node .Call [.node .Attribute (.node .Attribute (.node .Name (.ident m :: _) _ ::
        .ident p :: _) _ :: .ident j :: _) _, .seq (a :: rest), .seq []] _ =>
      match Γ.lookup (text m), text p, text j with
      | some .osMod, "path", "join" =>
        rest.foldl (fun acc b => acc.bind fun s => (constStr Γ n b).bind (joinConst s))
          (constStr Γ n a)
      | _, _, _ => none
    | _ => none

/-- The path of a constant `pathlib.Path` expression. -/
def constPath (Γ : Scope) : Nat → Ast → Option String
  | 0, _ => none
  | n + 1, e =>
    match e with
    | .node .Name (.ident x :: _) _ =>
      match Γ.lookup (text x) with
      | some (.path s) => some s
      | _ => none
    | .node .Call [.node .Name (.ident c :: _) _, .seq [a], .seq []] _ =>
      match Γ.lookup (text c) with
      | some .pathCls => constStr Γ n a
      | _ => none
    | .node .BinOp [l, .node .Div _ _, r] _ =>
      match constPath Γ n l, constStr Γ n r with
      | some a, some b => joinConst a b
      | _, _ => none
    | _ => none

/-- `open(p)` or `open(p, mode)` with constant arguments. -/
def openCall (Γ : Scope) (n : Nat) : Ast → Option (String × String)
  | .node .Call [.node .Name (.ident o :: _) _, .seq args, .seq []] _ =>
    if text o != "open" then none else
    match args with
    | [p] => ((constStr Γ n p).bind plainPath).map (·, "r")
    | [p, m] =>
      match (constStr Γ n p).bind plainPath, (constStr Γ n m).bind openMode with
      | some p, some m => some (p, m)
      | _, _ => none
    | _ => none
  | _ => none

/-- The file a method receiver denotes, when it is used with mode class `write`, as the
checker expression that reads it. A bound handle is read through a plain
`pathRead`: its opening already emitted its own event. An inline `open`
receiver whose mode is read-only or write-only is the same, since its
single event is the one the method carries. An inline `rw` receiver is
kept as the `.open` node instead, so its read and write both reach the
checker: replacing it with a `pathRead` would drop the write. -/
def target (Γ : Scope) (n : Nat) (write : Bool) (e : Ast) : Option PyExpr :=
  -- `rw` opens for both directions, so it satisfies either gate.
  let ok (m : String) := m == "rw" || (m == "w") == write
  match e with
  | .node .Name (.ident x :: _) _ =>
    match Γ.lookup (text x) with
    | some (.file p m) => if ok m then some (.pathRead (.litStr p)) else none
    | _ => none
  | _ => (openCall Γ n e).bind fun (p, m) =>
    if ok m then if m == "rw" then some (.open (.litStr p) m)
                 else some (.pathRead (.litStr p))
    else none

mutual
/-- Lower a value expression. -/
def expr (Γ : Scope) : Nat → Ast → Option PyExpr
  | 0, _ => none
  | n + 1, e =>
    match e with
    | .node .Constant (.const (.str s) :: _) _ => some (.litStr (text s))
    | .node .Constant _ _ => some .litOther
    | .node .Name (.ident x :: _) _ =>
      match Γ.lookup (text x) with
      -- An unbound name is data of unknown contents, as the Rust
      -- frontend lowers it: only a bound file handle, path or closed
      -- handle carries a gate, and a reserved name stays unbound.
      | some (.file _ _) => none
      | some (.path _) => none
      | some .closed => none
      | _ => some (.var (text x))
    | .node .BinOp [l, .node .Add _ _, r] _ =>
      match expr Γ n l, expr Γ n r with
      | some a, some b => some (.binop a b)
      | _, _ => none
    -- Any other binary operation decides both operands through the
    -- same generic `callPure` rule as a comparison: the checker
    -- needs each operand's effects, not the operation's result, and
    -- the `pureTest` gate at the `if`/`while`/`for` sites still
    -- rejects a guard or iterable carrying a read.
    | .node .BinOp [l, _, r] _ =>
      match expr Γ n l, expr Γ n r with
      | some a, some b => some (.callPure [a, b])
      | _, _ => none
    | .node .BoolOp [_op, .seq vs] _ =>
      -- `and`/`or` evaluate only until the deciding operand, so
      -- deciding every operand through `call_pure` keeps a superset
      -- of the effects, as the Rust frontend does.
      (vs.mapM (expr Γ n)).map .callPure
    | .node .IfExp [b, t, e] _ =>
      -- A conditional expression takes one branch, but which one the
      -- test picks is not decided here; deciding both branches and
      -- the test keeps every effect either branch could perform.
      match expr Γ n b, expr Γ n t, expr Γ n e with
      | some a, some c, some d => some (.callPure [a, c, d])
      | _, _, _ => none
    | .node .UnaryOp [_, v] _ =>
      -- `not`, unary `+`/`-` and `~` change only the value, not the
      -- effects or taint of their operand.
      (expr Γ n v).map fun a => .callPure [a]
    | .node .JoinedStr [.seq parts] _ => (parts.mapM (expr Γ n)).map .callPure
    | .node .FormattedValue [v, _, .null] _ => expr Γ n v
    -- An assignment expression decides its value through the one
    -- generic `callPure` rule, as `assert` and an augmented assignment
    -- do. The target binds nothing, so `targetsUnused` refuses any other
    -- use of its name.
    | .node .NamedExpr [_target, v] _ => (expr Γ n v).map fun e => .callPure [e]
    | .node .Subscript (.node .Attribute (.node .Name (.ident m :: _) _ :: .ident a :: _) _ ::
        key :: _) _ =>
      match Γ.lookup (text m), text a with
      | some .osMod, "environ" => (constStr Γ n key).map fun k => .envRead (.litStr k)
      | _, _ => none
    -- A subscript of a bound or unbound name, or of any value that
    -- lowers, is data: decide both parts through the one generic
    -- `callPure` rule, as the Rust frontend does. A subscript whose
    -- base is a file handle or path has no such lowering below.
    | .node .Subscript [v, s, _] _ =>
      match expr Γ n v, expr Γ n s with
      | some a, some b => some (.callPure [a, b])
      | _, _ => none
    | .node .Call [.node .Name (.ident f :: _) _, .seq args, kws] _ =>
      if text f == "open" && kws == .seq [] then
        (openCall Γ n e).map fun (p, m) => .open (.litStr p) m
      else if args.length == 1 && kws == .seq [] && ["len", "str", "int", "repr", "abs", "float", "bool", "round",
          "chr", "ord", "hex", "oct", "bin", "type"].contains (text f) then
        (expr Γ n args.head!).map fun a => .callPure [a]
      else if args.length == 1 && ["min", "max", "sorted"].contains (text f) then
        match kws with
        -- A bare reduction and a `key=` lambda decide the input and
        -- the key body through the one generic `callPure` rule, as
        -- the Rust frontend does: the key only repackages values.
        | .seq [.node .keyword_ [.ident k, .node .Lambda [argsA, body] _] _] =>
          if text k == "key" then keyedExpr Γ n args.head! argsA body else none
        | .seq [.node .keyword_ [.ident k, .node .Name [.ident g, _] _] _] =>
          -- A bare builtin key repackages the input without an effect
          -- of its own, so the input alone reaches the checker.
          if text k == "key" && ["int", "len"].contains (text g) then
            (expr Γ n args.head!).map fun a => .callPure [a] else none
        | .seq [] => (expr Γ n args.head!).map fun a => .callPure [a]
        | _ => none
      else none
    | .node .Call [.node .Attribute (recv :: .ident meth :: _) _, .seq args, .seq []] _ =>
      match text meth, args with
      | "read", [] => target Γ n false recv
      -- Existence and type are weaker than the size and identity
      -- metadata, so the same read gate covers them.
      | "getsize", [a] | "exists", [a] | "isfile", [a] | "isdir", [a] |
          "lexists", [a] | "islink", [a] =>
        match recv with
        | .node .Attribute (.node .Name (.ident m :: _) _ :: .ident p :: _) _ =>
          match Γ.lookup (text m), text p with
          | some .osMod, "path" => ((constStr Γ n a).bind plainPath).map fun p => .pathRead (.litStr p)
          | _, _ => none
        | _ => none
      | "exists", [] | "is_file", [] | "is_dir", [] | "is_symlink", [] =>
        ((constPath Γ n recv).bind plainPath).map fun p => .pathRead (.litStr p)
      -- Enumerating a directory discloses its entry names, and nothing
      -- else: a read of the directory, as `exists` above. A glob
      -- pattern must stay inside the directory, so a `..` segment or an
      -- absolute pattern is refused.
      | "iterdir", [] =>
        ((constPath Γ n recv).bind plainPath).map fun p => .pathRead (.litStr p)
      | "glob", [pat] | "rglob", [pat] =>
        match (constPath Γ n recv).bind plainPath, constStr Γ n pat with
        | some p, some pat =>
          if pat.isEmpty || pat.startsWith "/" || (pat.splitOn "/").contains ".." then none
          else some (.pathRead (.litStr p))
        | _, _ => none
      | "read_text", [] | "read_bytes", [] =>
        ((constPath Γ n recv).bind plainPath).map fun p => .pathRead (.litStr p)
      -- Listing a directory discloses its entry names only: a read of
      -- the directory, as `getsize` above. No argument reads the
      -- current directory.
      | "listdir", [] | "scandir", [] =>
        match recv with
        | .node .Name (.ident m :: _) _ =>
          match Γ.lookup (text m) with
          | some .osMod => some (.pathRead (.litStr "."))
          | _ => none
        | _ => none
      | "listdir", [a] | "scandir", [a] =>
        match recv with
        | .node .Name (.ident m :: _) _ =>
          match Γ.lookup (text m) with
          | some .osMod =>
            ((constStr Γ n a).bind plainPath).bind fun p =>
              if p.isEmpty then none else some (.pathRead (.litStr p))
          | _ => none
        | _ => none
      | "getenv", [key] =>
        match recv with
        | .node .Name (.ident m :: _) _ =>
          match Γ.lookup (text m) with
          | some .osMod => (constStr Γ n key).map fun k => .envRead (.litStr k)
          | _ => none
        | _ => none
      | "strip", [] | "split", [] | "splitlines", [] | "lower", [] | "upper", [] =>
        (expr Γ n recv).map fun v => .callPure [v]
      | _, _ => none
    | _ => none

/-- The parameter of a single-parameter, default-free `arguments_`:
`posonlyargs` and `args` hold one `arg_` each, with no `vararg`,
`kwonlyargs`, `kwarg` or `defaults`. A second parameter, a default,
a variadic or keyword-only parameter, an annotation or a reserved
name is refused, as in the Rust frontend. -/
def lambdaParam : Ast → Option String
  | .node .arguments_ [.seq [], .seq [.node .arg_ [.ident x, .null, .null] _], .null,
      .seq [], .seq [], .null, .seq []] _ => some (text x)
  | .node .arguments_ [.seq [.node .arg_ [.ident x, .null, .null] _], .seq [], .null,
      .seq [], .seq [], .null, .seq []] _ => some (text x)
  | _ => none

/-- The elements of a `.seq` node, or `[]` for any other node. -/
def seqList : Ast → List Ast
  | .seq xs => xs
  | _ => []

/-- The names a key body consults, when it consults only its
parameter. A call head is not consulted as a value: the call gate
decides fixed pure builtins and fixed module functions only, and a
nested lambda, an assignment expression or a comprehension rebinds
or defers, so the body stays opaque. -/
def keyBodyParamOnly : Nat → Ast → String → Bool
  | 0, _, _ => false
  | _ + 1, .node .Constant _ _, _ => true
  | _ + 1, .node .Name [.ident x, _] _, p => text x == p
  | _ + 1, .node .Lambda _ _, _ | _ + 1, .node .NamedExpr _ _, _ | _ + 1, .node .ListComp _ _, _
  | _ + 1, .node .SetComp _ _, _ | _ + 1, .node .DictComp _ _, _ | _ + 1, .node .GeneratorExp _ _, _ => false
  | n + 1, .node .Call [func, args, kws] _, p =>
    (match func with
     | .node .Name _ _ => true
     | .node .Attribute [v, _, _] _ => keyBodyParamOnly n v p
     | _ => false)
    && (seqList args).all (fun e => keyBodyParamOnly n e p)
    && (seqList kws).all (fun e => keyBodyParamOnly n e p)
  | n + 1, .node .BoolOp [_, .seq vs] _, p => vs.all (fun v => keyBodyParamOnly n v p)
  | n + 1, .node .BinOp [l, _, r] _, p => keyBodyParamOnly n l p && keyBodyParamOnly n r p
  | n + 1, .node .UnaryOp [_, v] _, p => keyBodyParamOnly n v p
  | n + 1, .node .IfExp [t, b, e] _, p => keyBodyParamOnly n t p && keyBodyParamOnly n b p && keyBodyParamOnly n e p
  | n + 1, .node .Compare [l, _, .seq cs] _, p =>
    keyBodyParamOnly n l p && cs.all (fun c => keyBodyParamOnly n c p)
  | n + 1, .node .Subscript [v, s, _] _, p => keyBodyParamOnly n v p && keyBodyParamOnly n s p
  | n + 1, .node .Slice [l, u, s] _, p =>
    match l, u, s with
    | .null, .null, .null => true
    | .null, .null, _ => keyBodyParamOnly n s p
    | .null, _, .null => keyBodyParamOnly n u p
    | _, .null, .null => keyBodyParamOnly n l p
    | .null, _, _ => keyBodyParamOnly n u p && keyBodyParamOnly n s p
    | _, .null, _ => keyBodyParamOnly n l p && keyBodyParamOnly n s p
    | _, _, _ => keyBodyParamOnly n l p && keyBodyParamOnly n u p && keyBodyParamOnly n s p
  | n + 1, .node .List [.seq elts, _] _, p => elts.all (fun e => keyBodyParamOnly n e p)
  | n + 1, .node .Tuple [.seq elts, _] _, p => elts.all (fun e => keyBodyParamOnly n e p)
  | n + 1, .node .Set [.seq elts, _] _, p => elts.all (fun e => keyBodyParamOnly n e p)
  | n + 1, .node .Dict [.seq keys, .seq vals] _, p =>
    keys.all (fun k => match k with | .null => true | e => keyBodyParamOnly n e p) &&
      vals.all (fun e => keyBodyParamOnly n e p)
  | n + 1, .node .Starred [v, _] _, p => keyBodyParamOnly n v p
  | n + 1, .node .JoinedStr [.seq parts] _, p => parts.all (fun e => keyBodyParamOnly n e p)
  | n + 1, .node .FormattedValue [v, _, spec] _, p =>
    keyBodyParamOnly n v p && (match spec with | .null => true | e => keyBodyParamOnly n e p)
  | n + 1, .node .Attribute [v, _, _] _, p => keyBodyParamOnly n v p
  | n + 1, .seq xs, p => xs.all (fun e => keyBodyParamOnly n e p)
  | _, _, _ => false

/-- A `key=` lambda over an input: decide both through the one
generic `callPure` rule, the body against the parameter alone, so
the input's effects and any effect the body could carry through the
parameter both reach the checker. -/
def keyedExpr (Γ : Scope) : Nat → Ast → Ast → Ast → Option PyExpr
  | 0, _, _, _ => none
  | n + 1, input, argsA, body =>
    match lambdaParam argsA with
    | some p =>
      if reserved p || !keyBodyParamOnly n body p then none else
      match expr Γ n input, expr [(p, .data)] n body with
      | some a, some b => some (.callPure [a, b])
      | _, _ => none
    | none => none
end

/-- Lower an expression evaluated for its effect. -/
def effect (Γ : Scope) (n : Nat) (e : Ast) : Option PyExpr :=
  match e with
  | .node .Call [.node .Name (.ident f :: _) _, .seq args, .seq []] _ =>
    if text f == "print" then
      (args.mapM (expr Γ n)).map fun a => .stdout (.callPure a)
    else if text f == "open" then
      (openCall Γ n e).map fun (p, m) => .open (.litStr p) m
    else expr Γ n e
  | .node .Call [.node .Attribute (recv :: .ident meth :: _) _, .seq args, .seq []] _ =>
    match text meth, args with
    | "readline", [] => target Γ n false recv
    | "write", [d] =>
      match recv with
      | .node .Attribute (.node .Name (.ident m :: _) _ :: .ident o :: _) _ =>
        match Γ.lookup (text m), text o with
        | some .sysMod, "stdout" => (expr Γ n d).map .stdout
        | _, _ => none
      | _ =>
        match target Γ n true recv, expr Γ n d with
        -- A bound handle, or an inline read-only/write-only open, is
        -- read through its plain `pathRead`. An inline `rw` receiver
        -- stays the `.open` node, so the write of its opening and the
        -- write of the payload both reach the checker.
        | some (.pathRead (.litStr p)), some d => some (.pathWrite (.litStr p) d)
        | some (.open (.litStr p) "rw"), some d => some (.callPure [.open (.litStr p) "rw", .pathWrite (.litStr p) d])
        | _, _ => none
    | "write_text", [d] | "write_bytes", [d] =>
      match (constPath Γ n recv).bind plainPath, expr Γ n d with
      | some p, some d => some (.pathWrite (.litStr p) d)
      | _, _ => none
    | "unlink", [] =>
      ((constPath Γ n recv).bind plainPath).map fun p => .pathDelete (.litStr p)
    | "remove", [a] | "unlink", [a] =>
      match recv with
      | .node .Name (.ident m :: _) _ =>
        match Γ.lookup (text m) with
        | some .osMod => ((constStr Γ n a).bind plainPath).map fun p => .pathDelete (.litStr p)
        | _ => none
      | _ => none
    | _, _ => expr Γ n e
  | _ => expr Γ n e

/-- `import a` and `from pathlib import Path`, with optional `as`. -/
def importAlias (fromPathlib : Bool) (Γ : Scope) : Ast → Option (Scope × PyStmt)
  | .node .alias_ (.ident name :: asName :: _) _ =>
    let name := text name
    let local? := match asName with
      | .ident a => some (text a)
      | .null => some name
      | _ => none
    let found : Option Bind :=
      if fromPathlib then (if name == "Path" then some .pathCls else none)
      else match name with
        | "os" => some .osMod
        | "sys" => some .sysMod
        | "pathlib" => some .pathlibMod
        | _ => none
    match local?, found with
    | some x, some b => (bind Γ x b).map (·, .import name [])
    | _, _ => none
  | _ => none

def imports (fromPathlib : Bool) : Scope → List Ast → Option (Scope × List PyStmt)
  | Γ, [] => some (Γ, [])
  | Γ, a :: rest => do
    let (Γ, s) ← importAlias fromPathlib Γ a
    let (Γ, ss) ← imports fromPathlib Γ rest
    return (Γ, s :: ss)

/-- Lower an assignment `x = v`.  A file handle is bound like a `Path`
value, so `f = open('a')` then `f.read()` lowers through the same
`target` gate as a `with` handle.  Binding an `open` with a non-constant
path still rejects through `openCall`. -/
def assign (Γ : Scope) (n : Nat) (x : String) (v : Ast) : Option (Scope × List PyStmt) :=
  match openCall Γ n v, constStr Γ n v, constPath Γ n v with
  | some (p, m), _, _ => (bind Γ x (.file p m)).map (·, [.expr (.open (.litStr p) m)])
  | none, some s, _ => (bind Γ x (.lit s)).map (·, [.assign x (.litStr s)])
  | none, none, some p => (bind Γ x (.path p)).map (·, [])
  | none, none, none =>
    match (expr Γ n v).or (effect Γ n v), bind Γ x .data with
    | some e, some Γ => some (Γ, [.assign x e])
    | _, _ => none

/-- Is a condition or iterable effect-free? The checker decides only the
branches of an `if` and one iteration of a loop, so an effect nested in
the test or iterable would be dropped. A call to `open` or `print`, a
method that reads or writes, or any subscript (including an environment
read) is rejected; pure builtins and string methods with pure arguments
stay. An assignment expression is rejected, since it rebinds a name. -/
def pureTest : Nat → Ast → Bool
  | 0, _ => false
  | n + 1, .node .Call [.node .Name (.ident f :: _) _, args, kws] _ =>
    (["len", "str", "int", "repr", "abs", "float", "bool", "round", "chr", "ord", "hex", "oct",
      "bin", "type"].contains (text f) && (seqList args).length == 1 && kws == .seq [] &&
      pureTest n args && pureTest n kws) ||
    (["min", "max", "sorted"].contains (text f) && (seqList args).length == 1 &&
      match kws with
      | .seq [] => pureTest n args
      | .seq [.node .keyword_ [.ident k, .node .Lambda [argsA, body] _] _] =>
        text k == "key" && (lambdaParam argsA).isSome &&
          (lambdaParam argsA).bind (fun p => if reserved p then none else
            if keyBodyParamOnly n body p then some true else none) == some true &&
          pureTest n args
      | .seq [.node .keyword_ [.ident k, .node .Name [.ident g, _] _] _] =>
        text k == "key" && ["int", "len"].contains (text g) && pureTest n args
      | _ => false)
  | n + 1, .node .Call [.node .Attribute (recv :: .ident meth :: _) _, args, kws] _ =>
    ["strip", "split", "splitlines", "lower", "upper"].contains (text meth) &&
      pureTest n recv && pureTest n args && pureTest n kws
  | _, .node .Call _ _ | _, .node .Subscript _ _ | _, .node .NamedExpr _ _ => false
  | n + 1, .node _ fields _ => fields.all (pureTest n)
  | n + 1, .seq xs => xs.all (pureTest n)
  | _, _ => true

/-- Is an annotation a type expression? A name, literal, attribute or
subscript chain, a list or tuple of types, or a union joined by `|`.
Calls and other expressions are rejected, so an annotation cannot
carry an effect when it is evaluated. -/
def pureType : Ast → Bool
  | .node .Name _ _ | .node .Constant _ _ => true
  | .node .Attribute [v, _] _ => pureType v
  | .node .Subscript [v, s, _] _ => pureType v && pureType s
  | .node .BinOp [l, .node .BitOr _ _, r] _ => pureType l && pureType r
  | .seq [] => true
  | .seq (a :: rest) => pureType a && pureType (.seq rest)
  | _ => false

/-- Is a `match` pattern free of effects and captures? Value and
singleton patterns, and nested structural patterns, qualify when
every consulted value is effect-free. A capture, a wildcard binding,
a mapping rest or a guard is refused: a capture would change what a
later statement refers to, which the branch handling cannot
represent. -/
def purePattern : Nat → Ast → Bool
  | _, .node .MatchSingleton _ _ => true
  | n + 1, .node .MatchValue [v] _ => pureTest n v
  | n + 1, .node .MatchSequence [.seq ps] _ => ps.all (purePattern n)
  | n + 1, .node .MatchMapping [.seq keys, .seq ps, .null] _ =>
      keys.all (pureTest n) && ps.all (purePattern n)
  | n + 1, .node .MatchClass [cls, .seq ps, .seq _, .seq kps] _ =>
      pureTest n cls && ps.all (purePattern n) && kps.all (purePattern n)
  | _, .node .MatchStar [.null] _ => true
  | _, .node .MatchAs [.null, .null] _ => true
  | n + 1, .node .MatchAs [p, .null] _ => purePattern n p
  | n + 1, .node .MatchOr [.seq ps] _ => ps.all (purePattern n)
  | _, _ => false

/-- The exception expression of a `raise`: a value lowered as usual, or
a bare-name call whose arguments are lowered as usual, the constructor
name itself carrying no effect. -/
def raiseExc (Γ : Scope) : Nat → Ast → Option PyExpr
  | 0, _ => none
  | n + 1, e =>
    match expr Γ n e with
    | some v => some v
    | none =>
      match e with
      | .node .Call [.node .Name (.ident _ :: _) _, .seq args, .seq []] _ =>
        (args.mapM (expr Γ n)).map .callPure
      | _ => none

mutual
/-- Lower the cases of a `match` to nested `if` statements deciding
each case body in turn, the same over-approximation as an `if`:
the body of every case is decided, nested as the `else` arm of the
preceding case. A guarded case, or a pattern that binds a name, is
refused. -/
def matchCases : Nat → Scope → List Ast → Nat → Option (Scope × List PyStmt)
  | _, Γ, [], _ => some (Γ, [])
  | 0, _, _, _ => none
  | n + 1, Γ, c :: rest, depth =>
    match c with
    | .node .match_case_ [pat, .null, .seq body] _ =>
      if !purePattern n pat then none else do
      let (_, bodyOut) ← stmts n Γ body depth
      let (_, elseOut) ← matchCases n Γ rest depth
      pure (Γ, [.ifStmt bodyOut elseOut])
    | _ => none

/-- Lower a statement list; `none` rejects the whole program. The last
argument is the enclosing loop depth: `break`/`continue` are syntax
errors outside a loop in CPython, and the PEG parser does not check
that, so the depth gates them. -/
def stmts : Nat → Scope → List Ast → Nat → Option (Scope × List PyStmt)
  | _, Γ, [], _ => some (Γ, [])
  | 0, _, _, _ => none
  | n + 1, Γ, s :: rest, depth => do
    let (Γ, out) ← match s with
      | .node .Import [.seq names, .int 0] _ => imports false Γ names
      | .node .ImportFrom [.ident m, .seq names, .int 0, .int 0] _ =>
        if text m == "pathlib" then imports true Γ names else none
      | .node .Assign [.seq [.node .Name (.ident x :: _) _], v, _] _ => assign Γ n (text x) v
      -- An annotated assignment with a value is an ordinary assignment
      -- once the annotation is a type expression; a bare annotation
      -- binds nothing. The operator is not recorded: the assignment
      -- rule above already decides the value.
      | .node .AnnAssign [.node .Name (.ident _x :: _) _, ann, .null, _] _ =>
        if pureType ann then some (Γ, []) else none
      | .node .AnnAssign [.node .Name (.ident x :: _) _, ann, v, _] _ =>
        if pureType ann then assign Γ n (text x) v else none
      -- An augmented assignment reads the old value and stores the
      -- result. Every operator lowers through the one generic
      -- `callPure` rule over the old value and the right-hand side, so
      -- the checker decides both sides' effects and no per-operator
      -- semantics is written. The name's binding is invalidated
      -- afterwards: the new value is not the old one.
      | .node .AugAssign [.node .Name (.ident x :: _) _, _, v] _ =>
        match expr Γ n v, ((text x, .data) :: Γ.filter fun p => p.1 != text x) with
        | some rhs, Γ' => some (Γ', [.assign (text x) (.callPure [.var (text x), rhs])])
        | _, _ => none
      -- `del name` removes a name binding and touches no file. Drop the
      -- binding so a later use does not resolve to a stale file handle
      -- or path. Deleting through a container is not a name binding.
      | .node .Delete [.seq [.node .Name (.ident x :: _) _]] _ =>
        some (Γ.filter fun p => p.1 != text x, [.expr .litOther])
      -- `assert test` always evaluates the test; a message is evaluated
      -- only when the test fails. Decide both parts through the one
      -- generic `callPure` rule, the same over-approximation as the
      -- branches of an `if`. Python prints the message when the test
      -- fails, so the message also flows to the output.
      | .node .Assert [t, .null] _ =>
        (expr Γ n t).map fun e => (Γ, [.expr (.callPure [e])])
      | .node .Assert [t, m] _ =>
        match expr Γ n t, expr Γ n m with
        | some e, some d => some (Γ, [.expr (.callPure [e, .stdout d])])
        | _, _ => none
      -- A `raise` decides its exception and cause, in that order, through
      -- the one generic `callPure` rule, as `assert` does. A bare-name
      -- call is an exception constructor, so only its arguments are
      -- decided; a call with keywords, or an attribute call, is refused
      -- as an ordinary unmodelled call. A bare `raise` decides nothing.
      | .node .Raise [.null, .null] _ => some (Γ, [.expr (.callPure [])])
      | .node .Raise [exc, .null] _ =>
        match raiseExc Γ n exc with
        | some e => some (Γ, [.expr (.callPure [e])])
        | none => none
      | .node .Raise [exc, cause] _ =>
        match raiseExc Γ n exc, expr Γ n cause with
        | some e, some c => some (Γ, [.expr (.callPure [e, c])])
        | _, _ => none
      | .node .Expr [e] _ => (effect Γ n e).map fun e => (Γ, [.expr e])
      | .node .Pass _ _ => some (Γ, [])
      -- A `global` declaration names module-scope variables, which
      -- is already the scope of every accepted statement: it binds
      -- nothing and carries no effect, so it lowers to nothing. A
      -- `nonlocal` has no enclosing function scope at module level,
      -- so CPython rejects it and it stays opaque.
      | .node .Global [.seq _] _ => some (Γ, [])
      | .node .Nonlocal [.seq _] _ => none
      -- `break`/`continue` only steer the enclosing loop, which the
      -- checker decides once over-approximately, so they lower to
      -- nothing like `pass`; a stray one outside a loop is rejected.
      | .node .Break _ _ | .node .Continue _ _ => if depth = 0 then none else some (Γ, [])
      | .node .If [test, .seq tb, .seq eb] _ =>
        if !pureTest n test then none else do
        let (_, tbOut) ← stmts n Γ tb depth
        let (_, ebOut) ← stmts n Γ eb depth
        pure (Γ, [.ifStmt tbOut ebOut])
      | .node .Try [.seq body, .seq handlers, .seq orelse, .seq finalbody] _ =>
        -- A `try` decides every part against the entry scope, like the
        -- arms of an `if`: the body, every handler body, the `else`
        -- and the `finally`, sequenced as one loop body. No binding
        -- is threaded between parts, so an assignment in a part
        -- stays local to it. A handler type is evaluated when the
        -- statement runs, so one carrying an effect is rejected, and
        -- a handler name binds nothing. `except*` stays opaque.
        if handlers.isEmpty && finalbody.isEmpty then none else do
        let (_, bodyOut) ← stmts n Γ body depth
        let all ← handlers.foldlM (fun all h => match h with
          | .node .ExceptHandler [ty, .null, .seq hbody] _ =>
            if pureTest n ty then (stmts n Γ hbody depth).map fun r => all ++ r.2 else none
          | _ => none) bodyOut
        let (_, orelseOut) ← stmts n Γ orelse depth
        let (_, finalOut) ← stmts n Γ finalbody depth
        pure (Γ, [.loop (all ++ orelseOut ++ finalOut)])
      | .node .While [test, .seq body, .seq orelse] _ =>
        if !pureTest n test then none else do
        -- The `else` runs after the loop, so `break`/`continue` in it
        -- steer an enclosing loop, not this one: it keeps `depth`
        -- while the body gets `depth + 1`. Both parts are decided as
        -- one loop body, over-approximating the else.
        let (_, bodyOut) ← stmts n Γ body (depth + 1)
        let (_, orelseOut) ← stmts n Γ orelse depth
        pure (Γ, [.loop (bodyOut ++ orelseOut)])
      | .node .For [target, iter, .seq body, .seq orelse, _] _ =>
        -- The target(s) bind nothing: the body is decided against the
        -- outer scope, so a use of any target inside stays unbound. An
        -- earlier binding of the same name would be used instead. A
        -- tuple or list target unpacks into plain names, checked the
        -- same way as a single name; a starred or non-name element,
        -- a repeated name or an already-bound name stays opaque.
        -- As for `While`, the `else` keeps the enclosing `depth`.
        if !pureTest n iter || !forTargetsOk Γ target then none else do
        let (_, bodyOut) ← stmts n Γ body (depth + 1)
        let (_, orelseOut) ← stmts n Γ orelse depth
        pure (Γ, [.loop (bodyOut ++ orelseOut)])
      | .node .Match [subj, .seq cases] _ =>
        if !pureTest n subj then none else matchCases n Γ cases depth
      | .node .With [.seq [.node .withitem_ [ctx, .node .Name (.ident f :: _) _] _],
          .seq body, _] _ => do
        let (p, m) ← openCall Γ n ctx
        let inner ← bind Γ (text f) (.file p m)
        let (after, out) ← stmts n inner body depth
        let after ← bind after (text f) .closed
        pure (after, .expr (.open (.litStr p) m) :: out)
      | _ => none
    let (Γ, tail) ← stmts n Γ rest depth
    return (Γ, out ++ tail)
end

/-- The names in a tree, and the targets of its assignment expressions. A
target is in both lists. -/
def names : Nat → Ast → List (List Nat) × List (List Nat)
  | 0, _ => ([], [])
  | n + 1, .node .NamedExpr [.node .Name (.ident x :: _) _, v] _ =>
    let r := names n v
    (x :: r.1, x :: r.2)
  | n + 1, .node _ xs _ | n + 1, .seq xs =>
    let rs := xs.map (names n)
    (rs.flatMap (·.1), rs.flatMap (·.2))
  | _, .ident x => ([x], [])
  | _, _ => ([], [])

/-- Does no assignment expression assign a name that the program has in another
place? The lowering keeps the value but not the assignment. -/
def targetsUnused (n : Nat) (e : Ast) : Bool :=
  let (all, targets) := names n e
  targets.all fun x => all.count x == 1

/-- Parse and lower a program.  Non-ASCII source is rejected because identifier
normalisation tables are not loaded. -/
def translate (src : String) : Option PyAst :=
  let cps := src.toList.map Char.toNat
  if !cps.all (fun c => 0 < c && c < 128) then none else
  match Peg.parseStr {} cps .file with
  | .ok (.node .Module (.seq body :: _) _) =>
    if !targetsUnused (cps.length + 16) (.seq body) then none else
    (stmts (cps.length + 16) [] body 0).map fun r => ⟨r.2⟩
  | _ => none

/-- Events of a source program; `none` when it is outside the accepted subset. -/
def runSource (cwd : NormPath) (src : String) : Option (List OsEvent) :=
  (translate src).bind (runPy cwd)

/-- Abstract summary of a source program. -/
def analyzeSource (cwd : NormPath) (src : String) : EffectSummary :=
  match translate src with
  | some p => analyzePy cwd p
  | none => EffectSummary.top

theorem analyzeSource_sound (cwd : NormPath) (src : String) (τ : List OsEvent)
    (h : runSource cwd src = some τ) : traceCovered τ (analyzeSource cwd src) := by
  unfold runSource at h
  unfold analyzeSource
  cases ht : translate src with
  | none => simp [ht] at h
  | some p =>
    simp [ht] at h
    exact analyzePy_sound cwd p τ h

/-- Source outside the accepted subset is rejected by every policy. -/
theorem analyzeSource_rejected (cwd : NormPath) (src : String) (P : Policy)
    (h : runSource cwd src = none) : checkPolicy (analyzeSource cwd src) P = false := by
  unfold runSource at h
  unfold analyzeSource
  cases ht : translate src with
  | none => exact opaque_rejected _ P rfl
  | some p =>
    simp [ht] at h
    exact analyzePy_stuck_rejected cwd p P h

/-- An accepted summary makes every event of the source run policy-safe. -/
theorem analyzeSource_safe (cwd : NormPath) (src : String) (P : Policy) (τ : List OsEvent)
    (h : runSource cwd src = some τ)
    (hc : checkPolicy (analyzeSource cwd src) P = true) : TraceSafe τ P :=
  checkPolicy_sound _ P τ hc (analyzeSource_sound cwd src τ h)

end Verish.Py.Source
