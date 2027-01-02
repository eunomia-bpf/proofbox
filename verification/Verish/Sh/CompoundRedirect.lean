import Verish.Sh.Analyzer

/-!
# Redirections on compound commands

A redirection on a compound command (`for`, `if`, `while`, `case`,
`{ …; }`, `( … )`) is set up once, in the caller's directory, before
the wrapped command runs.  The checker evaluates the wrapped command
in that directory and then applies the same redirection events a
simple command gets: an input redirection reads its target, an
output or stderr redirection writes its target (or discards to
`/dev/null`), and every read in the whole trace flows to each
non-discarded output target.  The wrapped command's own directory
change survives, exactly as for an unredirected compound command,
so `cdOk` refuses a `cd` under a redirection in the same positions
it refuses it anywhere else.

The theorems below pin the generic shape: the whole program
evaluates to the redirection events followed by the child's events
and the flows between them, so an input read and a secret read in
the child are both visible under a denying policy.
-/
namespace Verish.Sh

variable {env : List (String × String)} {cwd : NormPath} {inner : ShAst}
variable {c : NormPath} {t : List OsEvent}

/-- The whole redirected compound evaluates to the child's trace
under its redirection list, in the directory the child ends in. -/
theorem evalSh_redirect {rs : List (RedirKind × String)}
    (ok : cdOk (.redirect inner
      (rs.map fun r => (⟨r.1, Word.lit r.2⟩ : Redir))) = true)
    (h : evalShCwd env cwd inner = some (c, t)) :
    evalSh env cwd (.redirect inner
      (rs.map fun r => (⟨r.1, Word.lit r.2⟩ : Redir)))
      = some (compoundEvents cwd rs t) := by
  have hmap : evalRedirs env
        (rs.map fun r => (⟨r.1, Word.lit r.2⟩ : Redir)) = some rs := by
    clear ok h
    unfold evalRedirs
    induction rs with
    | nil => rfl
    | cons r rs ih =>
      simp only [List.map_cons, List.mapM_cons, evalWord, ih]
      rfl
  have hcwd : evalShCwd env cwd (.redirect inner
      (rs.map fun r => (⟨r.1, Word.lit r.2⟩ : Redir)))
      = some (c, compoundEvents cwd rs t) := by
    unfold evalShCwd
    rw [hmap, h]
  simp [evalSh, ok, hcwd]

/-- An event of the child's trace is present in the summary of the
redirected compound. -/
theorem analyzeSh_redirect_child_eventMem {rs : List (RedirKind × String)}
    (ok : cdOk (.redirect inner
      (rs.map fun r => (⟨r.1, Word.lit r.2⟩ : Redir))) = true)
    (h : evalShCwd env cwd inner = some (c, t)) {ev : OsEvent} (hm : ev ∈ t) :
    EventMem (analyzeSh env cwd (.redirect inner
      (rs.map fun r => (⟨r.1, Word.lit r.2⟩ : Redir)))) ev :=
  analyzeSh_eventMem (evalSh_redirect ok h)
    (List.mem_append_left _ (List.mem_append_right _ hm))

/-- An input redirection of a redirected compound reads its
target, in the caller's directory. -/
theorem compoundEvents_inRedir_read {path : String} :
    .read (joinPath cwd path) ∈ compoundEvents cwd [(.inRedir, path)] t := by
  unfold compoundEvents
  simp

/-- An output redirection of a redirected compound writes its
target, in the caller's directory, and discards to `/dev/null`. -/
theorem compoundEvents_outRedir_write {path : String} (hn : path ≠ "/dev/null") :
    .write (joinPath cwd path) ∈ compoundEvents cwd [(.outRedir, path)] t := by
  unfold compoundEvents
  simp [hn]

theorem compoundEvents_outRedir_devNull :
    compoundEvents cwd [(.outRedir, "/dev/null")] t = t := by
  unfold compoundEvents redirOutTargets
  simp

/-- A read in the child's trace flows to a non-discarded output
target of the redirection list. -/
theorem compoundEvents_flow_mem {a : NormPath} {k : RedirKind} {path : String}
    (hk : k = .outRedir ∨ k = .append ∨ k = .errOut ∨ k = .errAppend)
    (hn : path ≠ "/dev/null") (hm : .read a ∈ t) :
    .flow a (joinPath cwd path) ∈ compoundEvents cwd [(k, path)] t := by
  have hnd : (path == "/dev/null") = false := by simp [hn]
  have hsrc : a ∈ (List.filterMap
      (fun ev => match ev with | .read p => some p | _ => none)
      ((if false = true then [] else [OsEvent.write (joinPath cwd path)]) ++ [] ++ t)) := by
    simp only [List.mem_filterMap]
    exact ⟨.read a, List.mem_append_right _ hm, rfl⟩
  rcases hk with rfl | rfl | rfl | rfl
  · have hdst : joinPath cwd path ∈ redirOutTargets cwd [(.outRedir, path)] := by
      unfold redirOutTargets; simp [hnd, hn]
    unfold compoundEvents
    simp only [List.flatMap_cons, List.flatMap_nil, List.mem_append, hnd]
    right
    simp only [List.mem_flatMap, List.mem_map]
    exact ⟨a, hsrc, joinPath cwd path, hdst, rfl⟩
  · have hdst : joinPath cwd path ∈ redirOutTargets cwd [(.append, path)] := by
      unfold redirOutTargets; simp [hnd, hn]
    unfold compoundEvents
    simp only [List.flatMap_cons, List.flatMap_nil, List.mem_append, hnd]
    right
    simp only [List.mem_flatMap, List.mem_map]
    exact ⟨a, hsrc, joinPath cwd path, hdst, rfl⟩
  · have hdst : joinPath cwd path ∈ redirOutTargets cwd [(.errOut, path)] := by
      unfold redirOutTargets; simp [hnd, hn]
    unfold compoundEvents
    simp only [List.flatMap_cons, List.flatMap_nil, List.mem_append, hnd]
    right
    simp only [List.mem_flatMap, List.mem_map]
    exact ⟨a, hsrc, joinPath cwd path, hdst, rfl⟩
  · have hdst : joinPath cwd path ∈ redirOutTargets cwd [(.errAppend, path)] := by
      unfold redirOutTargets; simp [hnd, hn]
    unfold compoundEvents
    simp only [List.flatMap_cons, List.flatMap_nil, List.mem_append, hnd]
    right
    simp only [List.mem_flatMap, List.mem_map]
    exact ⟨a, hsrc, joinPath cwd path, hdst, rfl⟩

/-- A secret read in the wrapped command flows to the redirected
output target, so a policy denying secret output rejects the
program. -/
theorem redirect_secret_child_rejected (P : Policy) {rs : List (RedirKind × String)}
    {a : NormPath} {k : RedirKind} {path : String}
    (ok : cdOk (.redirect inner
      (rs.map fun r => (⟨r.1, Word.lit r.2⟩ : Redir))) = true)
    (h : evalShCwd env cwd inner = some (c, t))
    (hm : .flow a (joinPath cwd path) ∈ compoundEvents cwd rs t)
    (hs : P.secretReads.Mem a) (deny : P.allowSecretToStdout = false) :
    checkPolicy (analyzeSh env cwd (.redirect inner
      (rs.map fun r => (⟨r.1, Word.lit r.2⟩ : Redir)))) P = false := by
  cases hcp : checkPolicy (analyzeSh env cwd (.redirect inner
      (rs.map fun r => (⟨r.1, Word.lit r.2⟩ : Redir)))) P with
  | false => rfl
  | true =>
    have allow := analyzeSh_secret_stdout env cwd
      (.redirect inner (rs.map fun r => (⟨r.1, Word.lit r.2⟩ : Redir)))
      P a (joinPath cwd path) hcp
      (analyzeSh_eventMem (evalSh_redirect ok h) hm) hs
    exact Bool.noConfusion (deny.symm.trans allow)

-- The literal forms checked by the CLI: a `for` loop feeding from a
-- file, an `if` writing a log, and a group discarding to `/dev/null`.
private def loopEcho : ShAst := .forIn "x" [.lit "a", .lit "b"]
  (.simple (.lit "echo") [.var "x"] [] [] none)

#guard reprStr (evalSh [] ["work"] (.redirect loopEcho
    [⟨.inRedir, .lit "in.txt"⟩]))
  == reprStr (some [OsEvent.read ["work", "in.txt"]])
#guard (analyzeSh [] ["work"] (.redirect loopEcho
    [⟨.outRedir, .lit "out"⟩])).writes.mem ["work", "out"]
#guard (analyzeSh [] ["work"] (.redirect
    (.simple (.lit "cat") [.lit "data"] [] [] none)
    [⟨.outRedir, .lit "out"⟩])).taintFlows ==
  [(["work", "data"], ["__stdout__"]), (["work", "data"], ["work", "out"])]
#guard (analyzeSh [] ["work"] (.redirect
    (.simple (.lit "cat") [.lit "data"] [] [] none)
    [⟨.outRedir, .lit "/dev/null"⟩])).taintFlows ==
  [(["work", "data"], ["__stdout__"])]
#guard !checkPolicy (analyzeSh [] ["work"] (.redirect
    (.simple (.lit "cat") [.lit "private"] [] [] none)
    [⟨.outRedir, .lit "out"⟩]))
  { reads := .single ["work", "data"], writes := .single ["work", "out"],
    secretReads := .single ["work", "private"] }

-- A `cd` inside the wrapped command keeps the directory rules of
-- the unredirected form, and a subshell's `cd` still ends with it.
#guard !cdOk (.redirect
    (.simple (.lit "cd") [.lit "-"] [] [] none) [⟨.outRedir, .lit "out"⟩])
#guard cdOk (.redirect
    (.subshell (.simple (.lit "cd") [.lit "sub"] [] [] none))
    [⟨.outRedir, .lit "out"⟩])
#guard reprStr (evalSh [] ["work"] (.redirect
    (.subshell (.simple (.lit "cat") [.lit "data"] [] [] none))
    [⟨.outRedir, .lit "out"⟩]))
  == reprStr (evalSh [] ["work"] (.redirect
    (.simple (.lit "cat") [.lit "data"] [] [] none)
    [⟨.outRedir, .lit "out"⟩]))

end Verish.Sh
