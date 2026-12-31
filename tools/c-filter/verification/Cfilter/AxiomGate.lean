import Lean
import Lean.Util.FoldConsts

/-!
Axiom gate for the C filter proof: only `propext`, `Classical.choice` and
`Quot.sound` are allowed; no `axiom`, `sorry`, or non-derived `opaque`
declarations.  `--expect-violation` inverts the exit status for the selftest.
-/
namespace Cfilter.Audit

open Lean

def allowedAxioms : List Name := [`propext, `Classical.choice, `Quot.sound]

partial def transitiveAxioms (env : Environment) (root : Name) : Array Name := Id.run do
  let mut seen : NameSet := {}
  let mut axioms : Array Name := #[]
  let mut stack : List Name := [root]
  while !stack.isEmpty do
    match stack with
    | [] => pure ()
    | c :: rest =>
      stack := rest
      if seen.contains c then continue
      seen := seen.insert c
      match env.find? c with
      | none => continue
      | some info =>
        match info with
        | .axiomInfo _ => axioms := axioms.push c
        | _ => pure ()
        let mut exprs : List Expr := [info.type]
        if let some v := info.value? (allowOpaque := true) then
          exprs := exprs ++ [v]
        for e in exprs do
          for u in Expr.getUsedConstants e do
            if !seen.contains u then stack := u :: stack
  return axioms

def checkModule (env : Environment) (mod : Name) : IO (Except String (Array Name)) := do
  if (env.getModuleIdx? mod).isNone then
    pure (.error s!"module not found: {mod}")
  else
  let modStr := mod.toString
  let names ← env.constants.foldM (fun (acc : Array (Name × ConstantInfo)) (n : Name) (c : ConstantInfo) =>
    let isInPkg := match env.getModuleIdxFor? n with
      | some idx =>
        match env.allImportedModuleNames[idx.toNat]? with
        | some m => (m.toString == modStr) || m.toString.startsWith (modStr ++ ".")
        | none => false
      | none => false
    pure (if isInPkg then acc.push (n, c) else acc))
    (#[] : Array (Name × ConstantInfo))
  if names.isEmpty then pure (.error s!"module has no declarations: {mod}")
  else
    let mut used : Array Name := #[]
    let mut bad : Option String := none
    for (n, c) in names do
      if bad.isNone then
        match c with
        | .opaqueInfo _ =>
          let nm := n.toString
          if !(nm.endsWith ".repr") then bad := some s!"opaque declaration: {n}"
        | .axiomInfo _ =>
          if !allowedAxioms.contains n then bad := some s!"unexpected axiom declaration: {n}"
        | _ => pure ()
      if bad.isNone then
        if let some v := c.value? (allowOpaque := true) then
          for u in Expr.getUsedConstants v do
            if u == `sorryAx then bad := some s!"sorry in: {n}"
      if bad.isNone then do
        let axs := transitiveAxioms env n
        for a in axs do
          if !allowedAxioms.contains a then
            if bad.isNone then bad := some s!"disallowed axiom {a} in {n}"
          else if !used.contains a then used := used.push a
    match bad with
    | some e => pure (.error e)
    | none => pure (.ok used)

def runGate (mod : Name) : IO (Bool × String) := do
  let exe ← IO.appPath
  let some root := exe.parent
    | throw (IO.userError "cfilter-axioms: cannot locate its build directory")
  let some libDir := root.parent.map (· / "lib" / "lean")
    | throw (IO.userError "cfilter-axioms: cannot locate the library directory")
  let some lakeDir := root.parent
    | throw (IO.userError "cfilter-axioms: cannot locate .lake")
  let some lakeDir2 := lakeDir.parent
    | throw (IO.userError "cfilter-axioms: cannot locate .lake")
  let pkgs := lakeDir2 / "packages"
  initSearchPath (← findSysroot)
    ([libDir,
      pkgs / "compcertlean" / "compcert-port" / ".lake" / "build" / "lib" / "lean",
      pkgs / "compcertlean-verifier" / "verifier" / ".lake" / "build" / "lib" / "lean"] : SearchPath)
  try
    let env ← importModules #[{ module := mod }] {}
    match ← checkModule env mod with
    | .ok axioms =>
      pure (true, s!"OK {mod} axioms: n={axioms.size}")
    | .error e => pure (false, s!"REJECT {mod}: {e}")
  catch e => pure (false, s!"REJECT {mod}: {e}")

def main (args : List String) : IO UInt32 := do
  match args with
  | [modStr] =>
    let (ok, msg) ← runGate modStr.toName
    if ok then IO.println msg; return 0
    else IO.eprintln msg; return 1
  | ["--expect-violation", modStr] =>
    let (ok, msg) ← runGate modStr.toName
    if !ok then IO.println s!"selftest {msg}"; return 0
    else IO.eprintln s!"selftest FAILED: {msg}"; return 1
  | _ =>
    IO.eprintln "usage: cfilter-axioms [--expect-violation] <Module>"
    return 2

end Cfilter.Audit

def main (args : List String) : IO UInt32 := Cfilter.Audit.main args
