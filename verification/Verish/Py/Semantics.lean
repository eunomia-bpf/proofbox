import Verish.Core.EffectCore
import Verish.Sh.Ast
import Verish.Sh.WordDomain
import Verish.Py.Ast

/-!
# Python trace semantics

Executable semantics of the v1 Python subset.  A value carries its string
string contents, when the semantics determines them, and the list of source paths
whose data it derives from (taint).  Using an undetermined string as a path,
host, environment key or program name, like any reflection, dynamic import or
unsupported expression, evaluates to `none`, which makes the whole program
opaque.
-/
namespace Verish.Py

/-- A value: string contents (`none` when undetermined) plus the paths its data
derives from. -/
structure PVal where
  str : Option String
  taint : List NormPath

/-- Variable environment. -/
abbrev PEnv := List (String × PVal)

/-- Lookup; an unbound name has undetermined contents. -/
def PEnv.get (env : PEnv) (x : String) : PVal :=
  match env.find? (fun kv => kv.1 == x) with
  | some kv => kv.2
  | none => { str := none, taint := [] }

/-- stdout pseudo-path for taint flows from `print`. -/
def stdoutPath : NormPath := ["__stdout__"]

/-- Concatenation, determined only when both operands are. -/
def concatStr : Option String → Option String → Option String
  | some a, some b => some (a ++ b)
  | _, _ => none

/-- Join path parts and collect taint.  The result is undetermined if a part is,
if a later part is absolute (which would discard the parts before it), or if a
part is empty: Python adds no `/` after an empty part, so `join("", "f")` is the
relative path `f`. -/
def joinStrs : List PVal → Option String × List NormPath
  | [] => (some "", [])
  | [v] => (v.str, v.taint)
  | v :: rest =>
    let (s, t) := joinStrs rest
    let joined := match v.str, s with
      | some a, some b =>
        if a.isEmpty || b.isEmpty || b.startsWith "/" then none else some (a ++ "/" ++ b)
      | _, _ => none
    (joined, v.taint ++ t)

/-- Evaluate a Python expression.  `open` accepts the modes of the IR schema.
Any other mode is opaque: `r+` and `w+`, for example, can also read. -/
def evalExpr (cwd : NormPath) (env : PEnv) : PyExpr → Option (PVal × List OsEvent)
  | .litStr s => some ({ str := some s, taint := [] }, [])
  | .litOther => some ({ str := none, taint := [] }, [])
  | .var v => some (PEnv.get env v, [])
  | .joinPath parts =>
    match parts.mapM (evalExpr cwd env) with
    | none => none
    | some vs =>
      let (s, t) := joinStrs (vs.map (fun x => x.1))
      let es := vs.foldl (fun acc x => acc ++ x.2) []
      some ({ str := s, taint := t }, es)
  | .binop l r =>
    match evalExpr cwd env l, evalExpr cwd env r with
    | some (a, ea), some (b, eb) =>
      some ({ str := concatStr a.str b.str, taint := a.taint ++ b.taint }, ea ++ eb)
    | _, _ => none
  | .open path mode =>
    match evalExpr cwd env path with
    | none => none
    | some (v, ev) =>
      match v.str with
      | none => none
      | some name =>
        let p := joinPath cwd name
        if mode == "r" || mode == "rb" then
          some ({ str := none, taint := [p] }, ev ++ [.read p])
        else if mode == "w" || mode == "a" || mode == "wb" then
          some ({ str := none, taint := [] }, ev ++ [.write p])
        else none
  | .pathRead path =>
    match evalExpr cwd env path with
    | none => none
    | some (v, ev) =>
      match v.str with
      | none => none
      | some name =>
        let p := joinPath cwd name
        some ({ str := none, taint := [p] }, ev ++ [.read p])
  | .pathWrite path val =>
    match evalExpr cwd env path, evalExpr cwd env val with
    | some (pv, ep), some (vv, ev) =>
      match pv.str with
      | none => none
      | some name =>
        let p := joinPath cwd name
        some ({ str := none, taint := [] },
          ep ++ ev ++ [.write p] ++ vv.taint.map (fun s => .flow s p))
    | _, _ => none
  | .pathDelete path =>
    match evalExpr cwd env path with
    | none => none
    | some (v, ev) =>
      match v.str with
      | none => none
      | some name =>
        some ({ str := none, taint := [] }, ev ++ [.delete (joinPath cwd name)])
  | .envRead key =>
    match evalExpr cwd env key with
    | none => none
    | some (v, ev) =>
      match v.str with
      | none => none
      | some k => some ({ str := none, taint := [["__env__", k]] }, ev)
  | .netCall host _port payload =>
    match evalExpr cwd env host, evalExpr cwd env payload with
    | some (hv, eh), some (pv, ep) =>
      match hv.str with
      | none => none
      | some h =>
        some ({ str := none, taint := [] },
          eh ++ ep ++ [.net h] ++ pv.taint.map (fun s => .netFlow s h))
    | _, _ => none
  | .subproc argv _shell _emb =>
    match argv with
    | [] => none
    | a :: rest =>
      match evalExpr cwd env a with
      | none => none
      | some (av, ea) =>
        match rest.mapM (fun p => evalExpr cwd env p) with
        | none => none
        | some vs =>
          let es := vs.foldl (fun acc x => acc ++ x.2) ea
          match av.str with
          | none => none
          | some prog => some ({ str := none, taint := [] }, es ++ [.exec prog])
  | .stdout val =>
    match evalExpr cwd env val with
    | none => none
    | some (v, ev) =>
      some ({ str := none, taint := [] }, ev ++ (v.taint.map (fun s => .flow s stdoutPath)))
  | .callPure args =>
    match args.mapM (evalExpr cwd env) with
    | none => none
    | some vs =>
      let es := vs.foldl (fun acc x => acc ++ x.2) []
      let ts := vs.foldl (fun acc x => acc ++ x.1.taint) []
      some ({ str := none, taint := ts }, es)
  | .opaque _ => none

/-- Update a variable in an environment. -/
def setVar (env : PEnv) (x : String) (v : PVal) : PEnv :=
  (x, v) :: env.filter (fun kv => kv.1 != x)

mutual
/-- Whether any statement in the list binds a name, looking through
branches, loops and `seq`s: a `seq` inside a loop body must not
smuggle a binding past the loop's gate. -/
def PyStmts.isAssign : List PyStmt → Bool
  | [] => false
  | s :: rest => PyStmt.isAssign s || PyStmts.isAssign rest

/-- Whether a statement binds a name, looking through its structure. -/
def PyStmt.isAssign : PyStmt → Bool
  | .assign _ _ => true
  | .seq body => PyStmts.isAssign body
  | .ifStmt tb eb => PyStmts.isAssign tb || PyStmts.isAssign eb
  | .loop body => PyStmts.isAssign body
  | _ => false
end

/-- Execute a statement list.  Bindings are not joined across branches or loop
iterations, so a branch or loop body that assigns is rejected. -/
def execStmts (cwd : NormPath) (env : PEnv) :
    List PyStmt → Option (PEnv × List OsEvent)
  | [] => some (env, [])
  | s :: rest =>
    match s with
    | .assign x e =>
      match evalExpr cwd env e with
      | none => none
      | some (v, ev) =>
        match execStmts cwd (setVar env x v) rest with
        | none => none
        | some (env', es) => some (env', ev ++ es)
    | .expr e =>
      match evalExpr cwd env e with
      | none => none
      | some (_, ev) =>
        match execStmts cwd env rest with
        | none => none
        | some (env', es) => some (env', ev ++ es)
    | .import _ _ =>
      match execStmts cwd env rest with
      | none => none
      | some (env', es) => some (env', es)
    | .ifStmt tb eb =>
      if PyStmts.isAssign tb || PyStmts.isAssign eb then none else
      match execStmts cwd env tb, execStmts cwd env eb with
      | some (_, et), some (_, ee) =>
        match execStmts cwd env rest with
        | none => none
        | some (env', es) => some (env', et ++ ee ++ es)
      | _, _ => none
    | .loop body =>
      if PyStmts.isAssign body then none else
      match execStmts cwd env body with
      | none => none
      | some (env', eb) =>
        match execStmts cwd env' rest with
        | none => none
        | some (env'', es) => some (env'', eb ++ es)
    -- A `seq` runs its statements in order, threading the environment,
    -- like a top-level list: a binding made by an earlier statement is
    -- visible to a later one. A `with` lowers to a `seq` of its openings
    -- and body, so the body's handle bindings are in scope there.
    | .seq body =>
      match execStmts cwd env body with
      | none => none
      | some (env', eb) =>
        match execStmts cwd env' rest with
        | none => none
        | some (env'', es) => some (env'', eb ++ es)
    | .opaque _ => none

/-- Run a whole Python program; `none` means opaque. -/
def runPy (cwd : NormPath) (p : PyAst) : Option (List OsEvent) :=
  match execStmts cwd [] p.stmts with
  | none => none
  | some (_, es) => some es

end Verish.Py
