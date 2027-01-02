import Verish.OS.Eval
import Verish.Sh.Analyzer
import Verish.Py.Analyzer

/-!
# End-to-end soundness with the environment precondition

A snapshot that faithfully reports the world (`Captures`) and passes
`checkEnvPrecondition` establishes `Ready`.  Under `Ready` and an accepted
policy check, every prefix of a run in that world is policy-safe.
-/
namespace Verish.OS

/-- Concrete trace coverage of a summary. -/
def TraceOf (τ : List OsEvent) (E : EffectSummary) : Prop := traceCovered τ E

/-- Kernel-level soundness: a covered trace under an accepted check is safe. -/
theorem kernel_sound (τ : List OsEvent) (E : EffectSummary) (P : Policy)
    (hcov : TraceOf τ E) (hc : checkPolicy E P = true) : TraceSafe τ P :=
  checkPolicy_sound E P τ hc hcov

theorem traceSafe_append (a b : List OsEvent) (P : Policy)
    (ha : TraceSafe a P) (hb : TraceSafe b P) : TraceSafe (a ++ b) P := by
  induction a with
  | nil => exact hb
  | cons _ _ ih => exact ⟨ha.1, ih ha.2⟩

theorem traceSafe_prefix (a b : List OsEvent) (P : Policy)
    (h : TraceSafe (a ++ b) P) : TraceSafe a P := by
  induction a with
  | nil => trivial
  | cons _ _ ih => exact ⟨h.1, ih h.2⟩

/-- A passing precondition reports no injection through a modeled point. -/
theorem precond_hooks (s : LiveEnvSnapshot) (h : checkEnvPrecondition s = true) :
    s.loader.preload = [] ∧ s.loader.etcPreload = [] ∧ s.interp.bashEnv = none ∧
      s.interp.pythonPath = [] ∧ s.git.hooks = [] := by
  simp only [checkEnvPrecondition, Bool.and_eq_true, List.isEmpty_iff,
    Option.isNone_iff_eq_none] at h
  simp [h]

/-- A faithful snapshot of a world with a set watchlist field fails the
precondition: the Rust audit and the Lean model read the same source, and
`Captures` carries that equality. -/
theorem captures_reject_of_ifs (s : LiveEnvSnapshot) (w : World)
    (hcap : Captures s w) (h : w.ifs = some " ,") :
    checkEnvPrecondition s = false :=
  checkEnv_false_of_ifs s (by rw [hcap.ifs, h])

theorem captures_reject_of_en (s : LiveEnvSnapshot) (w : World)
    (hcap : Captures s w) (h : w.en = some "startup") :
    checkEnvPrecondition s = false :=
  checkEnv_false_of_en s (by rw [hcap.en, h])

theorem captures_reject_of_libraryPath (s : LiveEnvSnapshot) (w : World)
    (hcap : Captures s w) (h : colonFields (w.getenv "LD_LIBRARY_PATH") = ["lib"]) :
    checkEnvPrecondition s = false :=
  checkEnv_false_of_libraryPath s (by rw [hcap.libraryPath, h])

theorem captures_reject_of_output (s : LiveEnvSnapshot) (w : World)
    (hcap : Captures s w) (h : w.output = ["LD_PROFILE"]) :
    checkEnvPrecondition s = false :=
  checkEnv_false_of_output s (by rw [hcap.output, h]; simp)

theorem captures_reject_of_fsmonitor (s : LiveEnvSnapshot) (w : World)
    (hcap : Captures s w) (h : w.fsmonitor = some "true") :
    checkEnvPrecondition s = false :=
  checkEnv_false_of_fsmonitor s (by rw [hcap.fsmonitor, h])

theorem captures_reject_of_pager (s : LiveEnvSnapshot) (w : World)
    (hcap : Captures s w) (h : w.pager = some "less") :
    checkEnvPrecondition s = false :=
  checkEnv_false_of_pager s (by rw [hcap.pager, h])

theorem captures_reject_of_diffExternal (s : LiveEnvSnapshot) (w : World)
    (hcap : Captures s w) (h : w.diffExternal = some "diff") :
    checkEnvPrecondition s = false :=
  checkEnv_false_of_diffExternal s (by rw [hcap.diffExternal, h])

theorem captures_reject_of_attributes (s : LiveEnvSnapshot) (w : World)
    (hcap : Captures s w) (h : w.attributesPresent = true) :
    checkEnvPrecondition s = false :=
  checkEnv_false_of_attributes s (by rw [hcap.attributesPresent, h])

theorem captures_reject_of_bashFuncs (s : LiveEnvSnapshot) (w : World)
    (hcap : Captures s w) (h : w.bashFuncs = ["BASH_FUNC_foo%%"]) :
    checkEnvPrecondition s = false :=
  checkEnv_false_of_bashFuncs s (by rw [hcap.bashFuncs, h])

theorem captures_reject_of_filters (s : LiveEnvSnapshot) (w : World)
    (hcap : Captures s w) (h : w.filters ≠ []) :
    checkEnvPrecondition s = false :=
  checkEnv_false_of_gitfilter s (by rw [hcap.filters]; exact h)

/-- A faithful, passing snapshot means the world has nothing to inject. -/
theorem payloads_nil (s : LiveEnvSnapshot) (w : World) (hcap : Captures s w)
    (henv : checkEnvPrecondition s = true) : payloads w = [] := by
  obtain ⟨hp, he, hb, hy, hg⟩ := precond_hooks s henv
  have h1 : preloadEntries (w.getenv "LD_PRELOAD") = [] := hcap.preload ▸ hp
  have h2 : w.ldSoPreload = [] := hcap.etcPreload ▸ he
  have h3 : w.getenv "BASH_ENV" = none := hcap.bashEnv ▸ hb
  have h4 : searchEntries (w.getenv "PYTHONPATH") = [] := hcap.pythonPath ▸ hy
  have h5 : activeGitHooks w = [] := hcap.gitHooks ▸ hg
  simp [payloads, loaderPayloads, bashPayloads, pythonPayloads, h1, h2, h3, h4, h5]

theorem hookEvents_nil (w : World) (prog : Program) (body : List OsEvent)
    (h : payloads w = []) : hookEvents w prog body = [] := by
  simp only [payloads, List.append_eq_nil_iff] at h
  obtain ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩ := h
  simp [hookEvents, h1, h2, h3, h4]

/-- A faithful, passing snapshot establishes `Ready` under every policy. -/
theorem snapshot_sound (s : LiveEnvSnapshot) (w : World) (P : Policy)
    (hcap : Captures s w) (henv : checkEnvPrecondition s = true) : Ready P w := by
  intro prog body
  rw [hookEvents_nil w prog body (payloads_nil s w hcap henv)]
  trivial

/-- In a ready world, safety of the program's own events extends to every
prefix of the whole run. -/
theorem ready_run_sound (w : World) (prog : Program) (P : Policy) (τ : List OsEvent)
    (hready : Ready P w) (hbody : ∀ body, bodyEvents w prog = some body → TraceSafe body P)
    (hrun : RunPrefix w prog τ) : TraceSafe τ P := by
  obtain ⟨full, hfull, rest, hpre⟩ := hrun
  obtain ⟨body, hb, rfl⟩ := Option.map_eq_some_iff.mp hfull
  apply traceSafe_prefix τ rest
  rw [hpre]
  exact traceSafe_append _ _ P (hready prog body) (hbody body hb)

/-- Shell: faithful passing snapshot and accepted analysis give safe prefixes. -/
theorem native_execution_sound (s : LiveEnvSnapshot) (w : World) (P : Policy)
    (ast : Sh.ShAst) (τ : List OsEvent)
    (hcap : Captures s w) (henv : checkEnvPrecondition s = true)
    (hrun : RunPrefix w (.sh ast) τ)
    (hc : checkPolicy (Sh.analyzeSh w.envp w.cwd ast) P = true) : TraceSafe τ P :=
  ready_run_sound w (.sh ast) P τ (snapshot_sound s w P hcap henv)
    (fun body h => Sh.analyzeSh_safe w.envp w.cwd ast P body h hc) hrun

/-- Same for Python. -/
theorem native_py_sound (s : LiveEnvSnapshot) (w : World) (P : Policy)
    (p : Py.PyAst) (τ : List OsEvent)
    (hcap : Captures s w) (henv : checkEnvPrecondition s = true)
    (hrun : RunPrefix w (.py p) τ)
    (hc : checkPolicy (Py.analyzePy w.cwd p) P = true) : TraceSafe τ P :=
  ready_run_sound w (.py p) P τ (snapshot_sound s w P hcap henv)
    (fun body h => Py.analyzePy_safe w.cwd p P body h hc) hrun

/-- A faithful, passing snapshot excludes injected code: no trace counts as a
hijack of that world. -/
theorem no_hijack (s : LiveEnvSnapshot) (w : World) (τ : List OsEvent)
    (hcap : Captures s w) (henv : checkEnvPrecondition s = true) : ¬ Hijack w τ := by
  rintro ⟨x, hx, _⟩
  rw [payloads_nil s w hcap henv] at hx
  cases hx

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

/-- A secret flow observed on a run prefix under an accepted check forces the
matching policy permission (end-to-end IFC). -/
theorem native_secret_stdout (s : LiveEnvSnapshot) (w : World) (P : Policy)
    (ast : Sh.ShAst) (τ : List OsEvent) (a dst : NormPath)
    (hcap : Captures s w) (henv : checkEnvPrecondition s = true)
    (hrun : RunPrefix w (.sh ast) τ)
    (hc : checkPolicy (Sh.analyzeSh w.envp w.cwd ast) P = true)
    (hm : OsEvent.flow a dst ∈ τ)
    (hs : P.secretReads.Mem a) : P.allowSecretToStdout = true := by
  have hsafe := native_execution_sound s w P ast τ hcap henv hrun hc
  clear hrun
  induction τ with
  | nil => cases hm
  | cons _ _ ih =>
    cases hm with
    | head => exact hsafe.1 (Policy.secretSource_of_mem hs)
    | tail _ h => exact ih h hsafe.2

end Verish.OS
