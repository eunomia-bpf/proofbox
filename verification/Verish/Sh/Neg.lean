import Verish.Sh.Analyzer

/-!
# Shell `!` negation

`!` negates only the exit status of the pipeline that follows it.  The
effects and the working directory are unchanged, so the checker
evaluates the operand directly: a negated read or write stays visible
to the policy exactly as the unnegated one.
-/
namespace Verish.Sh

variable {env : List (String × String)} {cwd : NormPath} {inner : ShAst}
variable {c : NormPath} {t : List OsEvent}

/-- Negation is transparent: the whole `!` program evaluates to the
operand's directory and events. -/
theorem evalSh_neg (ok : cdOk (.neg inner) = true)
    (h : evalShCwd env cwd inner = some (c, t)) :
    evalSh env cwd (.neg inner) = some t := by
  simp [evalSh, evalShCwd, ok, h]

/-- An event of the operand is present in the summary of the negated
program, so negating a command cannot hide its effects. -/
theorem analyzeSh_neg_eventMem (ok : cdOk (.neg inner) = true)
    (h : evalShCwd env cwd inner = some (c, t)) {ev : OsEvent} (hm : ev ∈ t) :
    EventMem (analyzeSh env cwd (.neg inner)) ev :=
  analyzeSh_eventMem (evalSh_neg ok h) hm

-- `!` forwards the operand's events and refuses a stuck operand.
#guard reprStr (evalSh [] ["work"] (.neg (.simple (.lit "cat") [.lit "data"] [] [] none)))
    == reprStr (some [OsEvent.read ["work", "data"], OsEvent.flow ["work", "data"] stdoutPath])
#guard reprStr (evalSh [] ["work"] (.neg (.simple (.lit "cat") [.lit "data"] [] [] none)))
    == reprStr (evalSh [] ["work"] (.simple (.lit "cat") [.lit "data"] [] [] none))
#guard (match evalSh [] ["work"] (.neg (.opaque "x")) with | none => true | _ => false)
#guard cdOk (.neg (.simple (.lit "cd") [.lit "sub"] [] [] none)) = true
#guard cdOk (.pipe (.neg (.simple (.lit "cd") [.lit "sub"] [] [] none))
    (.simple (.lit "cat") [.lit "data"] [] [] none)) = false

-- A negated `cd` still threads the directory, so a later read is
-- reported from the new directory and not from the old one.
#guard reprStr (evalSh [] ["work"] (.and (.neg (.simple (.lit "cd") [.lit "sub"] [] [] none))
    (.simple (.lit "cat") [.lit "data"] [] [] none)))
    == reprStr (some [OsEvent.read ["work", "sub", "data"],
      OsEvent.flow ["work", "sub", "data"] stdoutPath])

-- A secret read under `!` is still rejected by a policy that only
-- allows `data`, and a flow from it to stdout is still rejected by a
-- policy that denies secret output.
private def onlyData : Policy := { reads := .single ["work", "data"] }
private def classified : Policy := { onlyData with secretReads := .single ["work", "private"] }

#guard !checkPolicy (analyzeSh [] ["work"]
    (.neg (.simple (.lit "cat") [.lit "private"] [] [] none))) onlyData
#guard !checkPolicy (analyzeSh [] ["work"]
    (.neg (.simple (.lit "cat") [.lit "private"] [] [] none))) classified
#guard checkPolicy (analyzeSh [] ["work"]
    (.neg (.simple (.lit "cat") [.lit "data"] [] [] none))) onlyData

end Verish.Sh
