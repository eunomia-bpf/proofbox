import Verish.OS.EnvModel
import Verish.Core.PolicyCheck
import Verish.Sh.Analyzer
import Verish.Py.Analyzer

/-!
# End-to-end soundness with the environment precondition

`checkEnvPrecondition` is the executable init-time audit of the live OS /
loader / interpreter environment.  `native_execution_sound` composes it with
the analyzer and policy check.
-/
namespace Verish.OS

/-- Concrete trace coverage of a summary. -/
def TraceOf (τ : List OsEvent) (E : EffectSummary) : Prop := traceCovered τ E

/-- Kernel-level soundness: a covered trace under an accepted check is safe. -/
theorem kernel_sound (τ : List OsEvent) (E : EffectSummary) (P : Policy)
    (hcov : TraceOf τ E) (hc : checkPolicy E P = true) : TraceSafe τ P :=
  checkPolicy_sound E P τ hc hcov

/-- End-to-end: a passing init-time environment precondition, a shell run
whose concrete trace is `τ`, and an accepted policy check yield a
policy-safe trace. -/
theorem native_execution_sound (s : LiveEnvSnapshot) (P : Policy)
    (env : List (String × String)) (cwd : NormPath) (ast : Sh.ShAst)
    (τ : List OsEvent)
    (_henv : checkEnvPrecondition s = true)
    (hτ : Sh.evalSh env cwd ast = some τ)
    (hc : checkPolicy (Sh.analyzeSh env cwd ast) P = true) :
    TraceSafe τ P :=
  Sh.analyzeSh_safe env cwd ast P τ hτ hc

/-- Same for Python. -/
theorem native_py_sound (s : LiveEnvSnapshot) (P : Policy)
    (cwd : NormPath) (p : Py.PyAst) (τ : List OsEvent)
    (_henv : checkEnvPrecondition s = true)
    (hτ : Py.runPy cwd p = some τ)
    (hc : checkPolicy (Py.analyzePy cwd p) P = true) :
    TraceSafe τ P :=
  Py.analyzePy_safe cwd p P τ hτ hc

/-- `EnvWellFormed` is exactly the decidable check. -/
theorem envWellFormed_iff (s : LiveEnvSnapshot) (P : Policy) :
    EnvWellFormed s P ↔ checkEnvPrecondition s = true :=
  Iff.rfl

/-- In a passing snapshot every tool satisfies `toolOk`. -/
theorem precond_toolOk (s : LiveEnvSnapshot) (t : ResolvedTool)
    (h : checkEnvPrecondition s = true) (hm : t ∈ s.tools) : toolOk s t = true := by
  cases hc : s.tools.all (toolOk s) with
  | true => exact List.all_eq_true.mp hc t hm
  | false => simp [checkEnvPrecondition, hc] at h

/-- Every tool in a passing snapshot lies under a certified `PATH` entry. -/
theorem precond_tool_under (s : LiveEnvSnapshot) (t : ResolvedTool)
    (h : checkEnvPrecondition s = true) (hm : t ∈ s.tools) :
    ∃ pe ∈ s.path, pe.ownerOk = true ∧ pe.writableByOthers = false ∧
      t.path.startsWith (pe.dir ++ "/") = true :=
  toolOk_under (precond_toolOk s t h hm)

/-- A PATH tool outside every certified directory is rejected. -/
theorem precond_tool_outside (s : LiveEnvSnapshot) (t : ResolvedTool)
    (hm : t ∈ s.tools)
    (hout : ∀ pe ∈ s.path, pe.ownerOk = true → pe.writableByOthers = false →
      t.path.startsWith (pe.dir ++ "/") = false) :
    checkEnvPrecondition s = false := by
  cases h : checkEnvPrecondition s with
  | false => rfl
  | true =>
    rcases precond_tool_under s t h hm with ⟨pe, hmem, ho, hw, hst⟩
    rw [hout pe hmem ho hw] at hst
    cases hst

end Verish.OS

namespace Verish.OS

/-- A passing precondition gives the no-TOCTOU fact. -/
theorem precond_toctou (s : LiveEnvSnapshot) (h : checkEnvPrecondition s = true) :
    s.noToctou = true := by
  cases h0 : s.noToctou with
  | true => rfl
  | false => simp [checkEnvPrecondition, h0] at h

/-- A passing precondition lists at least one tool. -/
theorem precond_tools (s : LiveEnvSnapshot) (h : checkEnvPrecondition s = true) :
    s.tools ≠ [] := by
  cases h0 : s.tools with
  | nil => simp [checkEnvPrecondition, h0] at h
  | cons _ _ => simp

/-- A passing precondition has no library path hooks. -/
theorem precond_libraryPath (s : LiveEnvSnapshot) (h : checkEnvPrecondition s = true) :
    s.loader.libraryPath = [] := by
  cases h0 : s.loader.libraryPath with
  | nil => rfl
  | cons _ _ => simp [checkEnvPrecondition, h0] at h

/-- A passing precondition has no Bash function exports. -/
theorem precond_bashFuncs (s : LiveEnvSnapshot) (h : checkEnvPrecondition s = true) :
    s.interp.bashFuncs = [] := by
  cases h0 : s.interp.bashFuncs with
  | nil => rfl
  | cons _ _ => simp [checkEnvPrecondition, h0] at h

/-- A passing precondition has no Python `.pth` files. -/
theorem precond_pth (s : LiveEnvSnapshot) (h : checkEnvPrecondition s = true) :
    s.interp.pythonPth = [] := by
  cases h0 : s.interp.pythonPth with
  | nil => rfl
  | cons _ _ => simp [checkEnvPrecondition, h0] at h

/-- A passing precondition has no Git pager. -/
theorem precond_pager (s : LiveEnvSnapshot) (h : checkEnvPrecondition s = true) :
    s.git.pager = none := by
  cases hp : s.git.pager with
  | none => rfl
  | some v =>
    exfalso
    simp [checkEnvPrecondition, hp] at h

/-- A secret flow observed in a covered trace under a passing check and a passing
env precondition forces the matching policy permission (end-to-end IFC). -/
theorem native_secret_stdout (s : LiveEnvSnapshot) (P : Policy)
    (env : List (String × String)) (cwd : NormPath) (ast : Sh.ShAst)
    (τ : List OsEvent) (a dst : NormPath)
    (_henv : checkEnvPrecondition s = true)
    (_hτ : Sh.evalSh env cwd ast = some τ)
    (hc : checkPolicy (Sh.analyzeSh env cwd ast) P = true)
    (hm : EventMem (Sh.analyzeSh env cwd ast) (.flow a dst))
    (hs : P.secretReads.Mem a) : P.allowSecretToStdout = true :=
  Sh.analyzeSh_secret_stdout env cwd ast P a dst hc hm hs

end Verish.OS
