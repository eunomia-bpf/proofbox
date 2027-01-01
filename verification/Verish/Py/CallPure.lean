import Verish.Py.Analyzer

/-!
# Dependencies of Python reports

A printed `call_pure` can depend on an argument at any position and depth
along a chain of pure calls.
-/
namespace Verish.Py

/-- Follow only `call_pure` arguments. An arbitrary enclosing expression
can consume a source without passing it on in its result. -/
inductive PureArg (arg : PyExpr) : List PyExpr → Prop where
  | direct {args} (mem : arg ∈ args) : PureArg arg args
  | nested {args inner} (mem : .callPure inner ∈ args) (sub : PureArg arg inner) :
      PureArg arg args

private theorem mem_mapM {α β : Type} {f : α → Option β} {xs : List α}
    {ys : List β} {x : α} (h : xs.mapM f = some ys) (hx : x ∈ xs) :
    ∃ y ∈ ys, f x = some y := by
  induction xs generalizing ys with
  | nil => cases hx
  | cons a as ih =>
    cases ha : f a <;> cases ht : as.mapM f <;> simp [ha, ht] at h
    subst ys
    rcases List.mem_cons.mp hx with rfl | hm
    · exact ⟨_, List.mem_cons_self, ha⟩
    · obtain ⟨y, hy, he⟩ := ih ht hm
      exact ⟨y, List.mem_cons_of_mem _ hy, he⟩

variable {cwd : NormPath} {env : PEnv} {args : List PyExpr} {arg : PyExpr}
    {v : PVal} {es : List OsEvent}

private theorem direct_arg {result : PVal} {events : List OsEvent}
    (hm : arg ∈ args) (hc : evalExpr cwd env (.callPure args) = some (result, events)) :
    ∃ v es, evalExpr cwd env arg = some (v, es) ∧ es ⊆ events ∧ v.taint ⊆ result.taint := by
  cases h : args.mapM (evalExpr cwd env) with
  | none => simp [evalExpr, h] at hc
  | some vs =>
    obtain ⟨⟨v, es⟩, member, ha⟩ := mem_mapM h hm
    obtain ⟨w, hw, ht⟩ := callPure_taint cwd env args vs h
    rw [hc] at hw
    cases hw
    rw [ht, ← List.flatMap_eq_foldl, ← List.flatMap_eq_foldl]
    exact ⟨v, es, ha, fun _ he => List.mem_flatMap.mpr ⟨(v, es), member, he⟩,
      fun _ hs => List.mem_flatMap.mpr ⟨(v, es), member, hs⟩⟩

/-- Success of the outer call implies success of each nested argument
and preservation of all its events and sources. -/
theorem callPure_argument {result : PVal} {events : List OsEvent}
    (hm : PureArg arg args) (hc : evalExpr cwd env (.callPure args) = some (result, events)) :
    ∃ v es, evalExpr cwd env arg = some (v, es) ∧ es ⊆ events ∧ v.taint ⊆ result.taint := by
  induction hm generalizing result events with
  | direct h => exact direct_arg h hc
  | nested h _ ih =>
    obtain ⟨w, ws, hw, he, ht⟩ := direct_arg h hc
    obtain ⟨v, es, ha, he', ht'⟩ := ih hw
    exact ⟨v, es, ha, fun _ e => he (he' e), fun _ s => ht (ht' s)⟩

/-- A successful report retains the argument's events and sends each of
its sources to the stdout pseudo-path. -/
theorem callPure_stdout_trace {τ : List OsEvent}
    (hm : PureArg arg args) (ha : evalExpr cwd [] arg = some (v, es))
    (hr : runPy cwd ⟨[.expr (.stdout (.callPure args))]⟩ = some τ) :
    es ⊆ τ ∧ ∀ a ∈ v.taint, OsEvent.flow a stdoutPath ∈ τ := by
  rw [runPy, execStmts, evalExpr] at hr
  cases hc : evalExpr cwd [] (.callPure args) with
  | none => simp [hc] at hr
  | some pair =>
    obtain ⟨w, events⟩ := pair
    obtain ⟨_, _, hx, he, ht⟩ := callPure_argument hm hc
    rw [ha] at hx
    cases hx
    simp [hc, execStmts] at hr
    subst τ
    exact ⟨fun _ h => List.mem_append_left _ (he h),
      fun _ h => List.mem_append_right _ (List.mem_map_of_mem (ht h))⟩

private theorem summary_member {τ : List OsEvent} {ev : OsEvent} (h : ev ∈ τ) :
    EventMem (Sh.summaryOf τ) ev := by
  induction h with
  | head => exact eventMem_join_l (Sh.eventMem_ofEvent _)
  | tail _ _ ih => exact eventMem_join_r ih

/-- The checker summary contains the argument's effects and stdout flows,
even if a different part of the policy will reject the report. -/
theorem callPure_stdout_summary {E : EffectSummary}
    (hm : PureArg arg args) (ha : evalExpr cwd [] arg = some (v, es))
    (he : evalPySummary cwd ⟨[.expr (.stdout (.callPure args))]⟩ = some E) :
    (∀ ev ∈ es, EventMem E ev) ∧ ∀ a ∈ v.taint, EventMem E (.flow a stdoutPath) := by
  unfold evalPySummary at he
  obtain ⟨τ, hr, rfl⟩ := Option.map_eq_some_iff.mp he
  obtain ⟨events, flows⟩ := callPure_stdout_trace hm ha hr
  exact ⟨fun _ h => summary_member (events h), fun a h => summary_member (flows a h)⟩

/-- No success assumption on the other arguments is needed. A failed
evaluation is rejected by the opaque-summary check. -/
theorem callPure_stdout_rejected (P : Policy) {a : NormPath}
    (hm : PureArg arg args) (ha : evalExpr cwd [] arg = some (v, es))
    (ht : a ∈ v.taint) (hs : P.secretReads.Mem a) (deny : P.allowSecretToStdout = false) :
    checkPolicy (analyzePy cwd ⟨[.expr (.stdout (.callPure args))]⟩) P = false := by
  cases hr : runPy cwd ⟨[.expr (.stdout (.callPure args))]⟩ with
  | none => exact analyzePy_stuck_rejected _ _ _ hr
  | some τ =>
    have he : evalPySummary cwd ⟨[.expr (.stdout (.callPure args))]⟩ = some (Sh.summaryOf τ) := by
      rw [evalPySummary, hr]
      rfl
    have flow := (callPure_stdout_summary hm ha he).2 a ht
    rw [analyzePy, hr]
    apply Bool.eq_false_iff.mpr
    intro hc
    exact Bool.noConfusion (deny.symm.trans (checkPolicy_secret_flow _ P _ _ hc flow hs))

/-- For a literal file read the argument syntax alone supplies the source. -/
theorem callPure_open_rejected (P : Policy) {path mode : String}
    (hm : PureArg (.open (.litStr path) mode) args) (hmode : mode = "r" ∨ mode = "rb")
    (hs : P.secretReads.Mem (joinPath cwd path)) (deny : P.allowSecretToStdout = false) :
    checkPolicy (analyzePy cwd ⟨[.expr (.stdout (.callPure args))]⟩) P = false := by
  have hread : ∃ v es, evalExpr cwd [] (.open (.litStr path) mode) = some (v, es) ∧
      joinPath cwd path ∈ v.taint := by
    rcases hmode with rfl | rfl <;> simp [evalExpr]
  obtain ⟨v, es, ha, ht⟩ := hread
  exact callPure_stdout_rejected P hm ha ht hs deny

/-- The decoded `py` branch cannot obtain a passing summary for this report.
No assumption that a summary exists is needed. -/
theorem callPure_checked_open_rejected (P : Policy) {path mode : String}
    (hm : PureArg (.open (.litStr path) mode) args) (hmode : mode = "r" ∨ mode = "rb")
    (hs : P.secretReads.Mem (joinPath cwd path)) (deny : P.allowSecretToStdout = false) :
    (evalPySummary cwd ⟨[.expr (.stdout (.callPure args))]⟩).any
      (fun E => checkPolicy E P) = false := by
  rw [evalPySummary_check]
  exact callPure_open_rejected P hm hmode hs deny

-- The COLUMNS report prints len(open("data").read().splitlines()).
private def columns (arg : PyExpr) : PyAst :=
  ⟨[.expr (.stdout (.callPure [.litStr "report", .litStr "rows", arg, .litStr ","]))]⟩

private def input : PyExpr := .open (.litStr "data") "r"
private def report := columns (.callPure [.callPure [input]])
private def dataReport := analyzePy ["work"] report
private def readable : Policy := { reads := .single (joinPath ["work"] "data") }
private def classified : Policy := { readable with secretReads := readable.reads }

#guard dataReport.reads.mem ["work", "data"]
#guard dataReport.taintFlows == [(["work", "data"], stdoutPath)]
#guard checkPolicy dataReport readable
#guard !checkPolicy dataReport classified
#guard (evalPySummary ["work"] report).any (fun E => checkPolicy E readable)
#guard checkPolicy (analyzePy ["work"] (columns (.litStr "public"))) classified

example : (evalPySummary ["work"] report).any (fun E => checkPolicy E classified) = false :=
  callPure_checked_open_rejected classified (path := "data") (mode := "r")
    (.nested (List.mem_cons_of_mem _ (List.mem_cons_of_mem _ List.mem_cons_self))
      (.nested List.mem_cons_self (.direct List.mem_cons_self))) (Or.inl rfl) rfl rfl

-- A write carries the flow to the file and returns an untainted value.
#guard (analyzePy ["work"] (columns (.pathWrite (.litStr "out") input))).taintFlows ==
  [(["work", "data"], ["work", "out"])]

private def stuckReport := columns (.callPure [.callPure [input, .opaque "unsupported"]])

#guard (runPy ["work"] stuckReport).isNone
#guard (evalPySummary ["work"] stuckReport).isNone
#guard !checkPolicy (analyzePy ["work"] stuckReport) classified

end Verish.Py
