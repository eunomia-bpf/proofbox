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
  ["open", "print", "len", "str", "int", "repr"].contains x || x.startsWith "__"

def bind (Γ : Scope) (x : String) (b : Bind) : Option Scope :=
  if reserved x then none else some ((x, b) :: Γ)

/-- `..` is rejected: lexical normalisation disagrees with symlink resolution. -/
def plainPath (s : String) : Option String :=
  if (s.splitOn "/").contains ".." then none else some s

/-- Join relative constant components; an absolute or empty one is rejected. -/
def joinConst (a b : String) : Option String :=
  if b.startsWith "/" || b.isEmpty || a.isEmpty then none else some (a ++ "/" ++ b)

/-- Open modes, normalised to the spelling `runPy` interprets. -/
def openMode : String → Option String
  | "r" | "rt" => some "r"
  | "rb" => some "rb"
  | "w" | "wb" | "a" | "ab" | "x" | "xb" => some "w"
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

/-- The file a method receiver denotes, when it is used with mode class `write`. -/
def target (Γ : Scope) (n : Nat) (write : Bool) (e : Ast) : Option String :=
  let ok (m : String) := (m == "w") == write
  match e with
  | .node .Name (.ident x :: _) _ =>
    match Γ.lookup (text x) with
    | some (.file p m) => if ok m then some p else none
    | _ => none
  | _ => (openCall Γ n e).bind fun (p, m) => if ok m then some p else none

/-- Lower a value expression. -/
def expr (Γ : Scope) : Nat → Ast → Option PyExpr
  | 0, _ => none
  | n + 1, e =>
    match e with
    | .node .Constant (.const (.str s) :: _) _ => some (.litStr (text s))
    | .node .Constant _ _ => some .litOther
    | .node .Name (.ident x :: _) _ =>
      match Γ.lookup (text x) with
      | some (.lit _) | some .data => some (.var (text x))
      | _ => none
    | .node .BinOp [l, .node .Add _ _, r] _ =>
      match expr Γ n l, expr Γ n r with
      | some a, some b => some (.binop a b)
      | _, _ => none
    | .node .JoinedStr [.seq parts] _ => (parts.mapM (expr Γ n)).map .callPure
    | .node .FormattedValue [v, _, .null] _ => expr Γ n v
    | .node .Subscript (.node .Attribute (.node .Name (.ident m :: _) _ :: .ident a :: _) _ ::
        key :: _) _ =>
      match Γ.lookup (text m), text a with
      | some .osMod, "environ" => (constStr Γ n key).map fun k => .envRead (.litStr k)
      | _, _ => none
    | .node .Call [.node .Name (.ident f :: _) _, .seq args, .seq []] _ =>
      if text f == "open" then
        (openCall Γ n e).map fun (p, m) => .open (.litStr p) m
      else if args.length == 1 && ["len", "str", "int", "repr"].contains (text f) then
        (expr Γ n args.head!).map fun a => .callPure [a]
      else none
    | .node .Call [.node .Attribute (recv :: .ident meth :: _) _, .seq args, .seq []] _ =>
      match text meth, args with
      | "read", [] => (target Γ n false recv).map fun p => .pathRead (.litStr p)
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
    | "readline", [] => (target Γ n false recv).map fun p => .pathRead (.litStr p)
    | "write", [d] =>
      match recv with
      | .node .Attribute (.node .Name (.ident m :: _) _ :: .ident o :: _) _ =>
        match Γ.lookup (text m), text o with
        | some .sysMod, "stdout" => (expr Γ n d).map .stdout
        | _, _ => none
      | _ =>
        match target Γ n true recv, expr Γ n d with
        | some p, some d => some (.pathWrite (.litStr p) d)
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

/-- Lower `x <op>= v` as `x = call_pure(x, v)`: the generic `call_pure`
rule decides the current value and the new value for every operator at
once, so no per-operator table is needed and the checker never needs
the combined value. The name is bound as `.data`, since `x <op>= v`
is not `v` and a string or path `x` held before does not survive. -/
def augAssign (Γ : Scope) (n : Nat) (x : String) (v : Ast) :
    Option (Scope × List PyStmt) :=
  match expr Γ n v, bind Γ x .data with
  | some rhs, some Γ => some (Γ, [.assign x (.callPure [.var x, rhs])])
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
    ["len", "str", "int", "repr", "bool"].contains (text f) &&
      pureTest n args && pureTest n kws
  | n + 1, .node .Call [.node .Attribute (recv :: .ident meth :: _) _, args, kws] _ =>
    ["strip", "split", "splitlines", "lower", "upper"].contains (text meth) &&
      pureTest n recv && pureTest n args && pureTest n kws
  | _, .node .Call _ _ | _, .node .Subscript _ _ | _, .node .NamedExpr _ _ => false
  | n + 1, .node _ fields _ => fields.all (pureTest n)
  | n + 1, .seq xs => xs.all (pureTest n)
  | _, _ => true

/-- Whether an annotation carries no effect of its own. It is never
evaluated, but an annotation that opens or prints would be dropped
by the lowering, so only the effect-free shapes `pureTest` admits
are accepted. -/
def pureAnnotation : Nat → Ast → Bool
  | 0, _ => false
  | n + 1, e => pureTest n e

/-- Lower `x: T = v` exactly as `x = v`, and a bare `x: T` as nothing.
The annotation is decided only for its shape: an effectful annotation
is rejected even though its value is discarded. -/
def annAssign (Γ : Scope) (n : Nat) (x : String) (t v : Ast) :
    Option (Scope × List PyStmt) :=
  match v with
  | .null => if pureAnnotation n t then some (Γ, []) else none
  | _ => if pureAnnotation n t then assign Γ n x v else none

/-- Lower a statement list; `none` rejects the whole program. -/
def stmts : Nat → Scope → List Ast → Option (Scope × List PyStmt)
  | _, Γ, [] => some (Γ, [])
  | 0, _, _ => none
  | n + 1, Γ, s :: rest => do
    let (Γ, out) ← match s with
      | .node .Import [.seq names, .int 0] _ => imports false Γ names
      | .node .ImportFrom [.ident m, .seq names, .int 0, .int 0] _ =>
        if text m == "pathlib" then imports true Γ names else none
      | .node .Assign [.seq [.node .Name (.ident x :: _) _], v, _] _ => assign Γ n (text x) v
      | .node .AugAssign [.node .Name (.ident x :: _) _, _, v] _ => augAssign Γ n (text x) v
      | .node .AnnAssign [.node .Name (.ident x :: _) _, t, v, .int 1] _ => annAssign Γ n (text x) t v
      | .node .Expr [e] _ => (effect Γ n e).map fun e => (Γ, [.expr e])
      | .node .Pass _ _ => some (Γ, [])
      | .node .If [test, .seq tb, .seq eb] _ =>
        if !pureTest n test then none else do
        let (_, tbOut) ← stmts n Γ tb
        let (_, ebOut) ← stmts n Γ eb
        pure (Γ, [.ifStmt tbOut ebOut])
      | .node .While [test, .seq body, .seq orelse] _ =>
        if !pureTest n test then none else do
        let (_, bodyOut) ← stmts n Γ (body ++ orelse)
        pure (Γ, [.loop bodyOut])
      | .node .For [.node .Name (.ident x :: _) _, iter, .seq body, .seq orelse, _] _ =>
        -- The target binds nothing: the body is decided against the
        -- outer scope, so a use of the target inside stays unbound. An
        -- earlier binding of the same name would be used instead.
        if !pureTest n iter || reserved (text x) || (Γ.lookup (text x)).isSome then none else do
        let (_, bodyOut) ← stmts n Γ (body ++ orelse)
        pure (Γ, [.loop bodyOut])
      | .node .With [.seq [.node .withitem_ [ctx, .node .Name (.ident f :: _) _] _],
          .seq body, _] _ => do
        let (p, m) ← openCall Γ n ctx
        let inner ← bind Γ (text f) (.file p m)
        let (after, out) ← stmts n inner body
        let after ← bind after (text f) .closed
        pure (after, .expr (.open (.litStr p) m) :: out)
      | _ => none
    let (Γ, tail) ← stmts n Γ rest
    return (Γ, out ++ tail)

/-- Parse and lower a program.  Non-ASCII source is rejected because identifier
normalisation tables are not loaded. -/
def translate (src : String) : Option PyAst :=
  let cps := src.toList.map Char.toNat
  if !cps.all (fun c => 0 < c && c < 128) then none else
  match Peg.parseStr {} cps .file with
  | .ok (.node .Module (.seq body :: _) _) =>
    (stmts (cps.length + 16) [] body).map fun r => ⟨r.2⟩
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
