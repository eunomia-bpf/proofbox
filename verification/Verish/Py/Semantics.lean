import Verish.Core.EffectCore
import Verish.Sh.Ast
import Verish.Sh.WordDomain
import Verish.Py.Ast

/-!
# Python trace semantics

Executable semantics of the v1 Python subset.  A value carries its string
contents and the list of source paths whose data it derives from (taint).  Any
reflection, dynamic import, or unsupported expression evaluates to `none`, which
makes the whole program opaque.
-/
namespace Verish.Py

/-- A concrete value: contents plus the paths its data derives from. -/
structure PVal where
  str : String
  taint : List NormPath

/-- Variable environment. -/
abbrev PEnv := List (String × PVal)

/-- Lookup with default empty value. -/
def PEnv.get (env : PEnv) (x : String) : PVal :=
  match env.find? (fun kv => kv.1 == x) with
  | some kv => kv.2
  | none => { str := "", taint := [] }

/-- stdout pseudo-path for taint flows from `print`. -/
def stdoutPath : NormPath := ["__stdout__"]

/-- Fold path parts into a joined string and collected taint. -/
def joinStrs : List PVal → String × List NormPath
  | [] => ("", [])
  | [v] => (v.str, v.taint)
  | v :: rest =>
    let (s, t) := joinStrs rest
    (v.str ++ "/" ++ s, v.taint ++ t)

/-- Evaluate a Python expression. -/
def evalExpr (cwd : NormPath) (env : PEnv) : PyExpr → Option (PVal × List OsEvent)
  | .litStr s => some ({ str := s, taint := [] }, [])
  | .litOther => some ({ str := "", taint := [] }, [])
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
      some ({ str := "", taint := a.taint ++ b.taint }, ea ++ eb)
    | _, _ => none
  | .open path mode =>
    match evalExpr cwd env path with
    | none => none
    | some (v, ev) =>
      let p := joinPath cwd v.str
      if mode == "r" || mode == "rb" then
        some ({ str := p.toString, taint := [p] }, ev ++ [.read p])
      else
        some ({ str := p.toString, taint := [] }, ev ++ [.write p])
  | .pathRead path =>
    match evalExpr cwd env path with
    | none => none
    | some (v, ev) =>
      let p := joinPath cwd v.str
      some ({ str := "", taint := [p] }, ev ++ [.read p])
  | .pathWrite path val =>
    match evalExpr cwd env path, evalExpr cwd env val with
    | some (pv, ep), some (vv, ev) =>
      let p := joinPath cwd pv.str
      some ({ str := "", taint := [] },
        ep ++ ev ++ [.write p] ++ vv.taint.map (fun s => .flow s p))
    | _, _ => none
  | .pathDelete path =>
    match evalExpr cwd env path with
    | none => none
    | some (v, ev) =>
      let p := joinPath cwd v.str
      some ({ str := "", taint := [] }, ev ++ [.delete p])
  | .envRead key =>
    match evalExpr cwd env key with
    | none => none
    | some (v, ev) => some ({ str := "", taint := [["__env__", v.str]] }, ev)
  | .netCall host _port payload =>
    match evalExpr cwd env host, evalExpr cwd env payload with
    | some (hv, eh), some (pv, ep) =>
      some ({ str := "", taint := [] },
        eh ++ ep ++ [.net hv.str] ++ pv.taint.map (fun s => .netFlow s hv.str))
    | _, _ => none
  | .subproc argv _shell _emb =>
    match argv with
    | [] => some ({ str := "", taint := [] }, [])
    | a :: rest =>
      match evalExpr cwd env a with
      | none => none
      | some (av, ea) =>
        match rest.mapM (fun p => evalExpr cwd env p) with
        | none => none
        | some vs =>
          let es := vs.foldl (fun acc x => acc ++ x.2) ea
          some ({ str := "", taint := [] }, es ++ [.exec av.str])
  | .stdout val =>
    match evalExpr cwd env val with
    | none => none
    | some (v, ev) =>
      some ({ str := "", taint := [] }, ev ++ (v.taint.map (fun s => .flow s stdoutPath)))
  | .callPure args =>
    match args.mapM (evalExpr cwd env) with
    | none => none
    | some vs =>
      let es := vs.foldl (fun acc x => acc ++ x.2) []
      let ts := vs.foldl (fun acc x => acc ++ x.1.taint) []
      some ({ str := "", taint := ts }, es)
  | .opaque _ => none

/-- Update a variable in an environment. -/
def setVar (env : PEnv) (x : String) (v : PVal) : PEnv :=
  (x, v) :: env.filter (fun kv => kv.1 != x)

/-- Execute a statement list. -/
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
      match execStmts cwd env tb, execStmts cwd env eb with
      | some (_, et), some (_, ee) =>
        match execStmts cwd env rest with
        | none => none
        | some (env', es) => some (env', et ++ ee ++ es)
      | _, _ => none
    | .loop body =>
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
