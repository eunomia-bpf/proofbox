import Verish.Core.EffectCore
import Verish.Core.PolicyCheck
import Verish.Sh.Ast
import Verish.Sh.Semantics
import Verish.Sh.ToolSpec

/-!
# Sound shell analyzer

`analyzeSh` computes an `EffectSummary` for a shell AST under a concrete word
environment.  A stuck/opaque evaluation yields `top` (opaque, fail-closed).
`analyzeSh_sound` proves that any successful run's events are covered by the
summary.
-/
namespace Verish.Sh

/-- Opaque top summary. -/
def topSummary : EffectSummary := EffectSummary.top

/-- Analyze a shell AST under a word environment. -/
def analyzeSh (env : List (String × String)) (cwd : NormPath) (ast : ShAst) : EffectSummary :=
  match evalSh env cwd ast with
  | some es => summaryOf es
  | none => topSummary

theorem analyzeSh_sound (env : List (String × String)) (cwd : NormPath) (ast : ShAst)
    (τ : List OsEvent) (h : evalSh env cwd ast = some τ) :
    traceCovered τ (analyzeSh env cwd ast) := by
  unfold analyzeSh
  rw [h]
  exact eventsIn_traceCovered _ _ (eventsIn_summaryOf τ)

/-- Opaque shell ASTs are summarized by `top`, which covers nothing concrete. -/
theorem analyzeSh_opaque (env : List (String × String)) (cwd : NormPath) (r : String) :
    analyzeSh env cwd (.opaque r) = topSummary := by
  unfold analyzeSh
  unfold evalSh
  simp only [ShAst.opaque, Option.map, evalShCwd.eq_1]

theorem topSummary_checked_fails (P : Policy) : checkPolicy topSummary P = false :=
  opaque_rejected topSummary P (by simp [topSummary, EffectSummary.top])

end Verish.Sh
