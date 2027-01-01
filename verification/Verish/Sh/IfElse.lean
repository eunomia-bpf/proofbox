import Verish.Sh.Analyzer

/-!
# Shell `if` conditions

An `if` runs its condition first, and keeps the condition trace alongside the branch traces.
A condition effect therefore cannot hide behind benign branches.
-/
namespace Verish.Sh

variable {env : List (String × String)} {cwd : NormPath} {cond t e : ShAst}
variable {cc ct ce : NormPath} {tc tt te : List OsEvent}

/-- The whole `if` evaluates to the condition trace followed by the
branch traces, in the directory the branches agree on. -/
theorem evalSh_ifElse
    (ok : cdOk (.ifElse cond t e) = true)
    (hc : evalShCwd env cwd cond = some (cc, tc))
    (ht : evalShCwd env cc t = some (ct, tt))
    (he : evalShCwd env cc e = some (ce, te))
    (hcd : (ct == ce) = true) :
    evalSh env cwd (.ifElse cond t e) = some (tc ++ tt ++ te) := by
  simp [evalSh, evalShCwd, ok, hc, ht, he, hcd]

/-- An event of the condition is present in the summary of the `if`. -/
theorem analyzeSh_ifElse_cond_eventMem
    (ok : cdOk (.ifElse cond t e) = true)
    (hc : evalShCwd env cwd cond = some (cc, tc))
    (ht : evalShCwd env cc t = some (ct, tt))
    (he : evalShCwd env cc e = some (ce, te))
    (hcd : (ct == ce) = true)
    {ev : OsEvent} (hm : ev ∈ tc) :
    EventMem (analyzeSh env cwd (.ifElse cond t e)) ev :=
  analyzeSh_eventMem (evalSh_ifElse ok hc ht he hcd)
    (List.mem_append_left _ (List.mem_append_left _ hm))

/-- The same for an event of the then branch. -/
theorem analyzeSh_ifElse_then_eventMem
    (ok : cdOk (.ifElse cond t e) = true)
    (hc : evalShCwd env cwd cond = some (cc, tc))
    (ht : evalShCwd env cc t = some (ct, tt))
    (he : evalShCwd env cc e = some (ce, te))
    (hcd : (ct == ce) = true)
    {ev : OsEvent} (hm : ev ∈ tt) :
    EventMem (analyzeSh env cwd (.ifElse cond t e)) ev :=
  analyzeSh_eventMem (evalSh_ifElse ok hc ht he hcd)
    (List.mem_append_left _ (List.mem_append_right _ hm))

/-- The same for an event of the else branch. -/
theorem analyzeSh_ifElse_else_eventMem
    (ok : cdOk (.ifElse cond t e) = true)
    (hc : evalShCwd env cwd cond = some (cc, tc))
    (ht : evalShCwd env cc t = some (ct, tt))
    (he : evalShCwd env cc e = some (ce, te))
    (hcd : (ct == ce) = true)
    {ev : OsEvent} (hm : ev ∈ te) :
    EventMem (analyzeSh env cwd (.ifElse cond t e)) ev :=
  analyzeSh_eventMem (evalSh_ifElse ok hc ht he hcd)
    (List.mem_append_right (tc ++ tt) hm)

/-- A condition that flows a secret to stdout is rejected by a policy
that denies secret output, even when both branches are benign. -/
theorem ifElse_secret_condition_rejected (P : Policy) {a : NormPath}
    (ok : cdOk (.ifElse cond t e) = true)
    (hc : evalShCwd env cwd cond = some (cc, tc))
    (ht : evalShCwd env cc t = some (ct, tt))
    (he : evalShCwd env cc e = some (ce, te))
    (hcd : (ct == ce) = true)
    (hm : .flow a stdoutPath ∈ tc)
    (hs : P.secretReads.Mem a) (deny : P.allowSecretToStdout = false) :
    checkPolicy (analyzeSh env cwd (.ifElse cond t e)) P = false := by
  cases hcp : checkPolicy (analyzeSh env cwd (.ifElse cond t e)) P with
  | false => rfl
  | true =>
    have allow := analyzeSh_secret_stdout env cwd (.ifElse cond t e) P a stdoutPath
      hcp (analyzeSh_ifElse_cond_eventMem ok hc ht he hcd hm) hs
    exact Bool.noConfusion (deny.symm.trans allow)

/-- The frontend lowers an `if` with no `else` to an `ifElse` whose else
branch is the literal `true`. `true` has no effects and leaves the
directory alone, so the lowering evaluates to the condition and then
branch traces only. -/
theorem evalShCwd_true (env : List (String × String)) (cwd : NormPath) :
    evalShCwd env cwd (.simple (.lit "true") [] [] [] none) = some (cwd, []) := by
  unfold evalShCwd
  simp [evalWord, cmdEvents, cmdSpecOk, toolOptionsOk, cmdEventsList,
    simpleEvents, embeddedEvents, List.mapM_nil]

theorem evalSh_ifElse_no_else
    {env : List (String × String)} {cwd cc ct : NormPath} {cond t : ShAst}
    {tc tt : List OsEvent}
    (ok : cdOk (.ifElse cond t (.simple (.lit "true") [] [] [] none)) = true)
    (hc : evalShCwd env cwd cond = some (cc, tc))
    (ht : evalShCwd env cc t = some (ct, tt))
    (hcd : (ct == cc) = true) :
    evalSh env cwd (.ifElse cond t (.simple (.lit "true") [] [] [] none))
      = some (tc ++ (tt ++ [])) := by
  rw [evalSh_of_cdOk ok]
  simp only [evalShCwd, hc, ht, evalShCwd_true env cc]
  simp [hcd]

/-- The lowering keeps the condition's events in the summary. -/
theorem analyzeSh_ifElse_no_else_cond_eventMem
    {env : List (String × String)} {cwd cc ct : NormPath} {cond t : ShAst}
    {tc tt : List OsEvent}
    (ok : cdOk (.ifElse cond t (.simple (.lit "true") [] [] [] none)) = true)
    (hc : evalShCwd env cwd cond = some (cc, tc))
    (ht : evalShCwd env cc t = some (ct, tt)) (hcd : (ct == cc) = true)
    {ev : OsEvent} (hm : ev ∈ tc) :
    EventMem (analyzeSh env cwd (.ifElse cond t (.simple (.lit "true") [] [] [] none))) ev :=
  analyzeSh_eventMem (evalSh_ifElse_no_else ok hc ht hcd)
    (List.mem_append_left (tt ++ []) hm)

/-- The lowering keeps the then branch's events in the summary. -/
theorem analyzeSh_ifElse_no_else_then_eventMem
    {env : List (String × String)} {cwd cc ct : NormPath} {cond t : ShAst}
    {tc tt : List OsEvent}
    (ok : cdOk (.ifElse cond t (.simple (.lit "true") [] [] [] none)) = true)
    (hc : evalShCwd env cwd cond = some (cc, tc))
    (ht : evalShCwd env cc t = some (ct, tt)) (hcd : (ct == cc) = true)
    {ev : OsEvent} (hm : ev ∈ tt) :
    EventMem (analyzeSh env cwd (.ifElse cond t (.simple (.lit "true") [] [] [] none))) ev :=
  analyzeSh_eventMem (evalSh_ifElse_no_else ok hc ht hcd)
    (List.mem_append_right tc (List.mem_append_left [] hm))

/-- `elif` desugars to an `ifElse` nested in the else branch, so an `elif`
condition's events are in the outer summary even when the outer branches
are benign. -/
theorem evalSh_ifElse_elif
    {env : List (String × String)} {cwd cc cc' ct ct' : NormPath}
    {cond cond' t t' : ShAst} {tc tc' tt tt' : List OsEvent}
    (ok : cdOk (.ifElse cond t (.ifElse cond' t' (.simple (.lit "true") [] [] [] none))) = true)
    (hc : evalShCwd env cwd cond = some (cc, tc))
    (ht : evalShCwd env cc t = some (ct, tt))
    (hc' : evalShCwd env cc cond' = some (cc', tc'))
    (ht' : evalShCwd env cc' t' = some (ct', tt'))
    (hcd : (ct == ct') = true) (hcd' : (ct' == cc') = true) :
    evalSh env cwd (.ifElse cond t (.ifElse cond' t' (.simple (.lit "true") [] [] [] none)))
      = some (tc ++ tt ++ (tc' ++ (tt' ++ []))) := by
  rw [evalSh_of_cdOk ok]
  simp only [evalShCwd, hc, ht, hc', ht', evalShCwd_true env cc']
  simp [hcd, hcd']

theorem analyzeSh_ifElse_elif_cond_eventMem
    {env : List (String × String)} {cwd cc cc' ct ct' : NormPath}
    {cond cond' t t' : ShAst} {tc tc' tt tt' : List OsEvent}
    (ok : cdOk (.ifElse cond t (.ifElse cond' t' (.simple (.lit "true") [] [] [] none))) = true)
    (hc : evalShCwd env cwd cond = some (cc, tc))
    (ht : evalShCwd env cc t = some (ct, tt))
    (hc' : evalShCwd env cc cond' = some (cc', tc'))
    (ht' : evalShCwd env cc' t' = some (ct', tt'))
    (hcd : (ct == ct') = true) (hcd' : (ct' == cc') = true)
    {ev : OsEvent} (hm : ev ∈ tc') :
    EventMem (analyzeSh env cwd (.ifElse cond t (.ifElse cond' t' (.simple (.lit "true") [] [] [] none)))) ev :=
  analyzeSh_eventMem (evalSh_ifElse_elif ok hc ht hc' ht' hcd hcd')
    (List.mem_append_right (tc ++ tt) (List.mem_append_left (tt' ++ []) hm))

private def onlyData : Policy := { reads := .single ["work", "data"] }
private def classified : Policy := { onlyData with secretReads := .single ["work", "private"] }

/-- The literal no-else form checked by the CLI: a `cat` of a secret in
the then branch, no else. The secret read and stdout flow stay in the
summary, so a policy denying secret output rejects the program. -/
private def noElseCat : ShAst := .ifElse
  (.simple (.lit "true") [] [] [] none)
  (.simple (.lit "cat") [.lit "private"] [] [] none)
  (.simple (.lit "true") [] [] [] none)

private def elifCat : ShAst := .ifElse
  (.simple (.lit "true") [] [] [] none)
  (.simple (.lit "echo") [.lit "yes"] [] [] none)
  (.ifElse
    (.simple (.lit "cat") [.lit "private"] [] [] none)
    (.simple (.lit "echo") [.lit "yes"] [] [] none)
    (.simple (.lit "true") [] [] [] none))

#guard PathSet.mem ["work", "private"] (analyzeSh [] ["work"] noElseCat).reads
#guard !checkPolicy (analyzeSh [] ["work"] noElseCat) onlyData
#guard !checkPolicy (analyzeSh [] ["work"] noElseCat) classified
#guard checkPolicy (analyzeSh [] ["work"] noElseCat) { onlyData with
  reads := .single ["work", "private"], secretReads := .single ["work", "private"],
  allowSecretToStdout := true }
#guard PathSet.mem ["work", "private"] (analyzeSh [] ["work"] elifCat).reads
#guard !checkPolicy (analyzeSh [] ["work"] elifCat) classified
#guard checkPolicy (analyzeSh [] ["work"] (.ifElse
    (.simple (.lit "true") [] [] [] none)
    (.simple (.lit "echo") [.lit "yes"] [] [] none)
    (.simple (.lit "true") [] [] [] none))) onlyData

-- The literal form checked by the CLI: `cat` a secret file in the
-- condition, benign branches. The condition read and stdout flow are in
-- the summary, so a policy that denies secret output rejects the program.
private def condCat : ShAst := .ifElse
  (.simple (.lit "cat") [.lit "private"] [] [] none)
  (.simple (.lit "echo") [.lit "yes"] [] [] none)
  (.simple (.lit "echo") [.lit "no"] [] [] none)

#guard PathSet.mem ["work", "private"] (analyzeSh [] ["work"] condCat).reads
#guard (analyzeSh [] ["work"] condCat).taintFlows == [(["work", "private"], stdoutPath)]
#guard !checkPolicy (analyzeSh [] ["work"] condCat) onlyData
#guard !checkPolicy (analyzeSh [] ["work"] condCat) classified
#guard checkPolicy (analyzeSh [] ["work"] (.ifElse
    (.simple (.lit "cat") [.lit "data"] [] [] none)
    (.simple (.lit "echo") [.lit "yes"] [] [] none)
    (.simple (.lit "echo") [.lit "no"] [] [] none))) onlyData

-- In the else branch `cd` has failed, so a condition must not run it.
#guard !cdOk (.ifElse (.simple (.lit "cd") [.lit "sub"] [] [] none) condCat condCat)

end Verish.Sh
