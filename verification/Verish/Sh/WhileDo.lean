import Verish.Sh.Analyzer

/-!
# Shell `while` and `until` loops

A loop runs its condition, then its body while the condition holds
(`while`) or fails (`until`).  The checker does not guess the iteration
count: it evaluates the condition once and the body once, joins the two
traces, and requires the surviving directory to agree.  A loop that
never iterates still contributes its condition trace, so a secret read
in either part is visible to the policy exactly as in an `if`.  `cd`
anywhere in a loop is refused by `cdOk`, since a failed `cd` would
leave the directory unknown after an unknown number of iterations.
-/
namespace Verish.Sh

variable {env : List (String × String)} {cwd : NormPath} {cond body : ShAst}
variable {cc cb : NormPath} {tc tb : List OsEvent}

/-- The whole loop evaluates to the condition trace followed by the
body trace, in the condition's directory. -/
theorem evalSh_whileDo
    (ok : cdOk (.whileDo cond body) = true)
    (hc : evalShCwd env cwd cond = some (cc, tc))
    (hb : evalShCwd env cc body = some (cb, tb))
    (hcd : (cb == cc) = true) :
    evalSh env cwd (.whileDo cond body) = some (tc ++ tb) := by
  simp [evalSh, evalShCwd, ok, hc, hb, hcd]

/-- An event of the condition is present in the summary of the loop. -/
theorem analyzeSh_whileDo_cond_eventMem
    (ok : cdOk (.whileDo cond body) = true)
    (hc : evalShCwd env cwd cond = some (cc, tc))
    (hb : evalShCwd env cc body = some (cb, tb))
    (hcd : (cb == cc) = true)
    {ev : OsEvent} (hm : ev ∈ tc) :
    EventMem (analyzeSh env cwd (.whileDo cond body)) ev :=
  analyzeSh_eventMem (evalSh_whileDo ok hc hb hcd) (List.mem_append_left _ hm)

/-- The same for an event of the body. -/
theorem analyzeSh_whileDo_body_eventMem
    (ok : cdOk (.whileDo cond body) = true)
    (hc : evalShCwd env cwd cond = some (cc, tc))
    (hb : evalShCwd env cc body = some (cb, tb))
    (hcd : (cb == cc) = true)
    {ev : OsEvent} (hm : ev ∈ tb) :
    EventMem (analyzeSh env cwd (.whileDo cond body)) ev :=
  analyzeSh_eventMem (evalSh_whileDo ok hc hb hcd) (List.mem_append_right tc hm)

/-- A secret read in the condition is rejected by a policy that denies
secret output, even when the body is benign. The condition read flows
to stdout through the condition's own output, as with an `if`. -/
theorem whileDo_secret_condition_rejected (P : Policy) {a : NormPath}
    (ok : cdOk (.whileDo cond body) = true)
    (hc : evalShCwd env cwd cond = some (cc, tc))
    (hb : evalShCwd env cc body = some (cb, tb))
    (hcd : (cb == cc) = true)
    (hm : .flow a stdoutPath ∈ tc)
    (hs : P.secretReads.Mem a) (deny : P.allowSecretToStdout = false) :
    checkPolicy (analyzeSh env cwd (.whileDo cond body)) P = false := by
  cases hcp : checkPolicy (analyzeSh env cwd (.whileDo cond body)) P with
  | false => rfl
  | true =>
    have allow := analyzeSh_secret_stdout env cwd (.whileDo cond body) P a stdoutPath
      hcp (analyzeSh_whileDo_cond_eventMem ok hc hb hcd hm) hs
    exact Bool.noConfusion (deny.symm.trans allow)

-- The literal form checked by the CLI: `grep` in the condition, `cat` in
-- the body. Both reads, and the body's stdout flow, are in the summary.
private def loopCat : ShAst := .whileDo
  (.simple (.lit "grep") [.lit "-q", .lit "needle", .lit "data"] [] [] none)
  (.simple (.lit "cat") [.lit "data"] [] [] none)

private def onlyData : Policy := { reads := .single ["work", "data"] }

#guard PathSet.mem ["work", "data"] (analyzeSh [] ["work"] loopCat).reads
#guard (analyzeSh [] ["work"] loopCat).taintFlows ==
  [(["work", "data"], stdoutPath), (["work", "data"], stdoutPath)]
#guard checkPolicy (analyzeSh [] ["work"] loopCat) onlyData
#guard !checkPolicy (analyzeSh [] ["work"] (.whileDo
    (.simple (.lit "cat") [.lit "private"] [] [] none)
    (.simple (.lit "echo") [.lit "ok"] [] [] none))) onlyData
#guard !checkPolicy (analyzeSh [] ["work"] (.whileDo
    (.simple (.lit "grep") [.lit "-q", .lit "needle", .lit "data"] [] [] none)
    (.simple (.lit "cat") [.lit "private"] [] [] none))) onlyData

-- A C-style `for ((init; cond; incr))` is a `whileDo` whose condition is
-- the inert `true` command: the arithmetic clauses update only shell
-- variables, so the loop's summary is the body's, exactly as here.
#guard PathSet.mem ["work", "data"] (analyzeSh [] ["work"] (.whileDo
    (.simple (.lit "true") [] [] [] none)
    (.simple (.lit "cat") [.lit "data"] [] [] none))).reads
#guard !checkPolicy (analyzeSh [] ["work"] (.whileDo
    (.simple (.lit "true") [] [] [] none)
    (.simple (.lit "cat") [.lit "private"] [] [] none))) onlyData

-- A `cd` in the condition or the body leaves the directory unknown after
-- an unknown number of iterations, so both are refused.
#guard !cdOk (.whileDo (.simple (.lit "cd") [.lit "sub"] [] [] none)
    (.simple (.lit "echo") [.lit "ok"] [] [] none))
#guard !cdOk (.whileDo (.simple (.lit "grep") [.lit "-q", .lit "needle", .lit "data"] [] [] none)
    (.simple (.lit "cd") [.lit "sub"] [] [] none))

end Verish.Sh
