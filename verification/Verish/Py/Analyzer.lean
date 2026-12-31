import Verish.Core.EffectCore
import Verish.Core.PolicyCheck
import Verish.Sh.ToolSpec
import Verish.Py.Semantics

/-!
# Sound Python analyzer

`analyzePy` runs the executable v1 Python semantics and collects the summary of
its events; a stuck or unsupported program is opaque (`top`).  `analyzePy_sound`
shows the summary covers every event of any successful run, and
`analyzePy_opaque_rejected` shows opaque programs are rejected by every policy.
-/
namespace Verish.Py

/-- Abstract summary of a Python program; opaque on failure. -/
def analyzePy (cwd : NormPath) (p : PyAst) : EffectSummary :=
  match runPy cwd p with
  | some es => Verish.Sh.summaryOf es
  | none => EffectSummary.top

theorem analyzePy_sound (cwd : NormPath) (p : PyAst) (τ : List OsEvent)
    (h : runPy cwd p = some τ) :
    traceCovered τ (analyzePy cwd p) := by
  unfold analyzePy
  rw [h]
  exact eventsIn_traceCovered _ _ (Verish.Sh.eventsIn_summaryOf τ)

/-- Opaque programs yield `top`. -/
theorem analyzePy_opaque (cwd : NormPath) (p : PyAst) (h : runPy cwd p = none) :
    analyzePy cwd p = EffectSummary.top := by
  unfold analyzePy; rw [h]

/-- Opaque programs are rejected by every policy (fail-closed). -/
theorem analyzePy_opaque_rejected (cwd : NormPath) (p : PyAst) (P : Policy)
    (h : runPy cwd p = none) :
    checkPolicy (analyzePy cwd p) P = false := by
  rw [analyzePy_opaque cwd p h]
  exact opaque_rejected _ P rfl

/-- Taint propagation through `call_pure`: every argument's taint is collected
in the result and all argument events are preserved. -/
theorem callPure_taint (cwd : NormPath) (env : PEnv) (args : List PyExpr)
    (vs : List (PVal × List OsEvent))
    (h : args.mapM (evalExpr cwd env) = some vs) :
    ∃ v, evalExpr cwd env (.callPure args) = some (v, vs.foldl (fun a x => a ++ x.2) []) ∧
      v.taint = vs.foldl (fun a x => a ++ x.1.taint) [] := by
  unfold evalExpr
  rw [h]
  exact ⟨_, rfl, rfl⟩

end Verish.Py
