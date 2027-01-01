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

/-- The checker keeps failed evaluations distinct from successful summaries. -/
def evalShSummary (env : List (String × String)) (cwd : NormPath) (ast : ShAst) :
    Option EffectSummary :=
  (evalSh env cwd ast).map summaryOf

/-- Analyze a shell AST under a word environment. -/
def analyzeSh (env : List (String × String)) (cwd : NormPath) (ast : ShAst) : EffectSummary :=
  match evalSh env cwd ast with
  | some es => summaryOf es
  | none => topSummary

theorem evalShSummary_of_eval {env : List (String × String)} {cwd : NormPath}
    {ast : ShAst} {τ : List OsEvent} (h : evalSh env cwd ast = some τ) :
    evalShSummary env cwd ast = some (analyzeSh env cwd ast) := by
  simp [evalShSummary, analyzeSh, h]

theorem analyzeSh_sound (env : List (String × String)) (cwd : NormPath) (ast : ShAst)
    (τ : List OsEvent) (h : evalSh env cwd ast = some τ) :
    traceCovered τ (analyzeSh env cwd ast) := by
  unfold analyzeSh
  rw [h]
  exact eventsIn_traceCovered _ _ (eventsIn_summaryOf τ)

/-- A successful evaluation gives actual summary membership for each event.
The opaque alternative in `traceCovered` alone would not suffice. -/
theorem analyzeSh_eventMem {env : List (String × String)} {cwd : NormPath}
    {ast : ShAst} {τ : List OsEvent} {ev : OsEvent}
    (h : evalSh env cwd ast = some τ) (hm : ev ∈ τ) :
    EventMem (analyzeSh env cwd ast) ev := by
  have covered : EventsIn (analyzeSh env cwd ast) τ := by
    rw [analyzeSh, h]
    exact eventsIn_summaryOf τ
  clear h
  induction hm with
  | head => exact covered.1
  | tail _ _ ih => exact ih covered.2

/-- Opaque shell ASTs are summarized by `top`, which covers nothing concrete. -/
theorem analyzeSh_opaque (env : List (String × String)) (cwd : NormPath) (r : String) :
    analyzeSh env cwd (.opaque r) = topSummary := by
  unfold analyzeSh
  unfold evalSh
  simp only [ShAst.opaque, Option.map, evalShCwd.eq_1]

theorem topSummary_checked_fails (P : Policy) : checkPolicy topSummary P = false :=
  opaque_rejected topSummary P (by simp [topSummary, EffectSummary.top])

/-- A successful audit of a shell run: if the executable check passes and the
concrete run produces `τ`, every event of `τ` satisfies the policy. -/
theorem analyzeSh_safe (env : List (String × String)) (cwd : NormPath) (ast : ShAst)
    (P : Policy) (τ : List OsEvent) (h : evalSh env cwd ast = some τ)
    (hc : checkPolicy (analyzeSh env cwd ast) P = true) : TraceSafe τ P :=
  checkPolicy_sound _ P τ hc (analyzeSh_sound env cwd ast τ h)

/-- A stuck shell run produces `top`, so the check fails under every policy. -/
theorem analyzeSh_stuck_rejected (env : List (String × String)) (cwd : NormPath)
    (ast : ShAst) (P : Policy) (h : evalSh env cwd ast = none) :
    checkPolicy (analyzeSh env cwd ast) P = false := by
  unfold analyzeSh at *; rw [h]
  exact opaque_rejected _ P rfl

/-- If a flow into stdout from a secret path is covered, the policy must permit
secret output. -/
theorem analyzeSh_secret_stdout (env : List (String × String)) (cwd : NormPath)
    (ast : ShAst) (P : Policy) (a dst : NormPath)
    (hc : checkPolicy (analyzeSh env cwd ast) P = true)
    (hm : EventMem (analyzeSh env cwd ast) (.flow a dst))
    (hs : P.secretReads.Mem a) : P.allowSecretToStdout = true :=
  checkPolicy_secret_flow _ P a dst hc hm hs

end Verish.Sh
