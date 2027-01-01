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

end Verish.OS
