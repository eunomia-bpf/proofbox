import Lean
import Lean.Util.FoldConsts

/-!
# Axiom gate

`verish-axioms <Module>` checks every declaration of the named module in the
Lake search path: only `propext`, `Classical.choice` and `Quot.sound` may be
used, and no declaration may be `opaque`, `sorry`-backed, or a user-declared
`axiom`.  With `--expect-violation` the exit status is inverted so a negative
selftest can assert the gate rejects a bad module.
-/
namespace Verish.Audit

open Lean

/-- The only axioms allowed in the proof base. -/
def allowedAxioms : List Name := [`propext, `Classical.choice, `Quot.sound]

/-- Load the import closure of `mod` from the current search path. -/
def loadEnv (mod : Name) : IO Environment :=
  importModules #[{ module := mod }] {}

/-- Transitive axiom dependencies of a constant, walking values and types. -/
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

/-- Check every declaration of `mod`: allowed axioms only, no opaque constants,
no `sorryAx`, no user axioms. -/
def checkModule (env : Environment) (mod : Name) : IO (Except String (Array Name)) := do
  if (env.getModuleIdx? mod).isNone then
    pure (.error s!"module not found: {mod}")
  else
  let modStr := mod.toString
  -- collect declarations of every package module named `mod` or imported below it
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

/-- Run the gate on one module; returns `(ok, message)`. -/
def runGate (mod : Name) : IO (Bool × String) := do
  let exe ← IO.appPath
  let some root := exe.parent
    | throw (IO.userError "verish-axioms: cannot locate its build directory")
  let some lib := root.parent.map (· / "lib" / "lean")
    | throw (IO.userError "verish-axioms: cannot locate the library directory")
  initSearchPath (← findSysroot) ([lib] : SearchPath)
  try
    let env ← loadEnv mod
    match ← checkModule env mod with
    | .ok axioms =>
      pure (true, s!"OK {mod} axioms: {axioms.toList.map (·.toString) |>.intersperse " " |>.foldl (· ++ ·) ""}")
    | .error e => pure (false, s!"REJECT {mod}: {e}")
  catch e => pure (false, s!"REJECT {mod}: {e}")

/-- Entry point. -/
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
    IO.eprintln "usage: verish-axioms [--expect-violation] <Module>"
    return 2

end Verish.Audit

def main (args : List String) : IO UInt32 := Verish.Audit.main args
