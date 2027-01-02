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

/-- The checker keeps failed evaluation distinct from a returned summary. -/
def evalPySummary (cwd : NormPath) (p : PyAst) : Option EffectSummary :=
  (runPy cwd p).map Sh.summaryOf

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

/-- The optional summary admits exactly the programs admitted by the
analyzer. This compares approval only, keeping the CLI's OPAQUE outcome. -/
theorem evalPySummary_check (cwd : NormPath) (p : PyAst) (P : Policy) :
    (evalPySummary cwd p).any (fun E => checkPolicy E P) = checkPolicy (analyzePy cwd p) P := by
  cases h : runPy cwd p with
  | none => rw [analyzePy_opaque_rejected cwd p P h, evalPySummary, h]; rfl
  | some es => rw [evalPySummary, analyzePy, h]; rfl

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

/-- Opening a path whose contents are undetermined has no run. -/
theorem open_undetermined (cwd : NormPath) (env : PEnv) (path : PyExpr) (mode : String)
    (v : PVal) (ev : List OsEvent) (h : evalExpr cwd env path = some (v, ev))
    (hu : v.str = none) : evalExpr cwd env (.open path mode) = none := by
  simp [evalExpr, h, hu]

/-- Only the modes of the IR schema have a run. -/
theorem open_unknown_mode (cwd : NormPath) (env : PEnv) (path : PyExpr) (mode : String)
    (h : mode ∉ ["r", "rb", "w", "rw"]) : evalExpr cwd env (.open path mode) = none := by
  simp only [List.mem_cons, List.not_mem_nil, or_false, not_or] at h
  simp only [evalExpr]
  split
  · rfl
  split
  · rfl
  simp [h, beq_iff_eq]

/-- Printing a file opened in an unknown mode is rejected by every policy. -/
theorem analyzePy_unknown_mode_rejected (cwd : NormPath) (path : PyExpr) (mode : String)
    (P : Policy) (h : mode ∉ ["r", "rb", "w", "rw"]) :
    checkPolicy (analyzePy cwd ⟨[.expr (.stdout (.open path mode))]⟩) P = false := by
  apply analyzePy_opaque_rejected
  have stuck := open_unknown_mode cwd [] path mode h
  simp only [runPy, execStmts]
  rw [evalExpr, stuck]

/-- A program that reads through an undetermined path is rejected by every
policy. -/
theorem analyzePy_undetermined_read_rejected (cwd : NormPath) (path : PyExpr)
    (P : Policy) (v : PVal) (ev : List OsEvent)
    (h : evalExpr cwd [] path = some (v, ev)) (hu : v.str = none) :
    checkPolicy (analyzePy cwd ⟨[.expr (.pathRead path)]⟩) P = false := by
  apply analyzePy_opaque_rejected
  simp [runPy, execStmts, evalExpr, h, hu]

/-- A loop decides one iteration of its body: a read in the body of a
`loop` over a pure guard or iterable is reported exactly as the same
body would be without the loop. -/
theorem runPy_loop_read (cwd : NormPath) (a : String) :
    runPy cwd ⟨[.loop [.expr (.stdout (.open (.litStr a) "r"))]]⟩
      = some [.read (joinPath cwd a), .flow (joinPath cwd a) stdoutPath] := by
  simp [runPy, execStmts, evalExpr, PyStmt.isAssign]

/-- A `seq` decides its members in order: the read of the first member
and the write of the second are both reported, in sequence. -/
theorem runPy_seq_order (cwd : NormPath) (a b : String) :
    runPy cwd ⟨[.seq [.expr (.open (.litStr a) "r"),
      .expr (.pathWrite (.litStr b) (.litStr "x"))]]⟩
      = some [.read (joinPath cwd a), .write (joinPath cwd b)] := by
  simp [runPy, execStmts, evalExpr]

/-- Concatenated literals are audited as the concatenated path. -/
theorem runPy_concat_read (cwd : NormPath) (a b : String) :
    runPy cwd ⟨[.expr (.pathRead (.binop (.litStr a) (.litStr b)))]⟩
      = some [.read (joinPath cwd (a ++ b))] := by
  simp [runPy, execStmts, evalExpr, concatStr]

/-- A join of two determined nonempty parts, the second relative, folds to the
joined path. -/
theorem runPy_join_read (cwd : NormPath) (a b : String) (ha : a ≠ "") (hn : b ≠ "")
    (hb : ¬ b.startsWith "/") :
    runPy cwd ⟨[.expr (.pathRead (.joinPath [.litStr a, .litStr b]))]⟩
      = some [.read (joinPath cwd (a ++ "/" ++ b))] := by
  simp [runPy, execStmts, evalExpr, joinStrs, ha, hn, hb]

/-- A join with an empty part has no run. -/
theorem runPy_join_read_empty (cwd : NormPath) (a b : String) (h : a = "" ∨ b = "") :
    runPy cwd ⟨[.expr (.pathRead (.joinPath [.litStr a, .litStr b]))]⟩ = none := by
  rcases h with rfl | rfl <;> simp [runPy, execStmts, evalExpr, joinStrs]

/-- An absolute part after the first makes the join undetermined: the
checker refuses instead of discarding the prefix, as `os.path.join`
would. -/
theorem runPy_join_read_absolute (cwd : NormPath) (a b : String) (hb : b.startsWith "/") :
    runPy cwd ⟨[.expr (.pathRead (.joinPath [.litStr a, .litStr b]))]⟩ = none := by
  simp [runPy, execStmts, evalExpr, joinStrs, hb]

/-- A join through an undetermined part has no run. -/
theorem runPy_join_read_undetermined (cwd : NormPath) (a : String) :
    runPy cwd ⟨[.expr (.pathRead (.joinPath [.litStr a, .var "x"]))]⟩ = none := by
  simp [runPy, execStmts, evalExpr, joinStrs, PEnv.get]

/-- A read through a join with an absolute tail is rejected by every
policy. -/
theorem analyzePy_join_absolute_rejected (cwd : NormPath) (a b : String) (P : Policy)
    (hb : b.startsWith "/") :
    checkPolicy (analyzePy cwd ⟨[.expr (.pathRead (.joinPath [.litStr a, .litStr b]))]⟩) P
      = false :=
  analyzePy_opaque_rejected _ _ _ (runPy_join_read_absolute cwd a b hb)

/-- A successful audit of a Python run: if the executable check passes and
the concrete run produces `τ`, every event of `τ` satisfies the policy. -/
theorem analyzePy_safe (cwd : NormPath) (p : PyAst) (P : Policy) (τ : List OsEvent)
    (h : runPy cwd p = some τ)
    (hc : checkPolicy (analyzePy cwd p) P = true) : TraceSafe τ P :=
  checkPolicy_sound _ P τ hc (analyzePy_sound cwd p τ h)

/-- A stuck Python run is rejected by every policy. -/
theorem analyzePy_stuck_rejected (cwd : NormPath) (p : PyAst) (P : Policy)
    (h : runPy cwd p = none) : checkPolicy (analyzePy cwd p) P = false := by
  rw [analyzePy_opaque cwd p h]
  exact opaque_rejected _ P rfl

/-- A secret flow from `a` to `dst` in an accepted summary requires
`allow_secret_to_stdout`. -/
theorem analyzePy_secret_flow (cwd : NormPath) (p : PyAst) (P : Policy)
    (a dst : NormPath) (hc : checkPolicy (analyzePy cwd p) P = true)
    (hm : EventMem (analyzePy cwd p) (.flow a dst))
    (hs : P.secretReads.Mem a) : P.allowSecretToStdout = true :=
  checkPolicy_secret_flow _ P a dst hc hm hs

/-- A `call_pure` over a short-circuit choice and its fallback keeps the
read of each branch: the `call_pure` rule decides every argument, so
the summary carries both reads, not only the branch a test would pick. -/
theorem runPy_choice_keeps_both_reads (cwd : NormPath) (a b : String) :
    runPy cwd ⟨[.expr (.stdout (.callPure [.open (.litStr a) "r",
      .open (.litStr b) "r", .litOther]))]⟩
      = some [.read (joinPath cwd a), .read (joinPath cwd b),
        .flow (joinPath cwd a) stdoutPath, .flow (joinPath cwd b) stdoutPath] := by
  simp [runPy, execStmts, evalExpr]

/-- A secret read inside an undecided choice is rejected by every
policy that does not allow secret flows to stdout. -/
theorem analyzePy_choice_secret_rejected (cwd : NormPath) (a b : String)
    (P : Policy) (ha : P.secretReads.Mem (joinPath cwd a))
    (deny : P.allowSecretToStdout = false) :
    checkPolicy (analyzePy cwd ⟨[.expr (.stdout (.callPure [.open (.litStr a) "r",
      .open (.litStr b) "r", .litOther]))]⟩) P = false := by
  rw [analyzePy, runPy_choice_keeps_both_reads]
  simp only [Sh.summaryOf]
  apply Bool.eq_false_iff.mpr
  intro hc
  exact Bool.noConfusion (deny.symm.trans
    (checkPolicy_secret_flow _ P _ _ hc
      (eventMem_join_r (eventMem_join_r (eventMem_join_l
        (Sh.eventMem_ofEvent _)))) ha))

/-- A secret network flow from `a` in an accepted summary requires
`allow_secret_to_net`. -/
theorem analyzePy_secret_net (cwd : NormPath) (p : PyAst) (P : Policy)
    (a : NormPath) (hst : String) (hc : checkPolicy (analyzePy cwd p) P = true)
    (hm : EventMem (analyzePy cwd p) (.netFlow a hst))
    (hs : P.secretReads.Mem a) : P.allowSecretToNet = true :=
  checkPolicy_secret_net _ P a hst hc hm hs

end Verish.Py