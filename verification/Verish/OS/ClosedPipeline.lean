import Verish.OS.Soundness

/-!
# Shell pipelines with no free word variables

The shell checker starts with an empty word environment. The OS model uses
the world's environment, including variables unconstrained by the startup
check. Each command puts its own bindings first when evaluating its words.
-/
namespace Verish.Sh

/-- Every variable, including those inside concatenations, has a local binding. -/
inductive ClosedWord (bs : List (String × String)) : Word → Prop where
  | lit (s : String) : ClosedWord bs (.lit s)
  | var {x : String} (bound : (bs.find? (fun kv => kv.1 == x)).isSome = true) :
      ClosedWord bs (.var x)
  | concat {ws : List Word} (closed : ∀ w ∈ ws, ClosedWord bs w) : ClosedWord bs (.concat ws)

private theorem foldl_eq_of_mem {α β : Type} (xs : List α) (init : β) (f g : β → α → β)
    (h : ∀ x ∈ xs, ∀ b, f b x = g b x) : xs.foldl f init = xs.foldl g init := by
  induction xs generalizing init with
  | nil => rfl
  | cons x xs ih =>
    rw [List.foldl_cons, List.foldl_cons, h x List.mem_cons_self]
    exact ih _ (fun y hy => h y (List.mem_cons_of_mem _ hy))

/-- A local lookup selects the same first binding regardless of the ambient environment. -/
theorem evalWord_closed {bs : List (String × String)} {w : Word}
    (h : ClosedWord bs w) (env : List (String × String)) :
    evalWord (bs ++ env) w = evalWord bs w := by
  induction h with
  | lit => simp [evalWord]
  | var bound =>
    obtain ⟨v, hv⟩ := Option.isSome_iff_exists.mp bound
    simp [evalWord, List.find?_append, hv]
  | concat _ ih =>
    simp only [evalWord]
    apply foldl_eq_of_mem
    intro x hx acc
    rw [ih x hx]

/-- The Rust parser emits literal assignment values. Each stage must bind
its own variable references, including command arguments and redirect targets. -/
inductive ClosedPipeline : ShAst → Prop where
  | simple (bs : List (String × String)) {cmd : Word} {args : List Word} {rs : List Redir}
      {py : Option Py.PyAst} (hc : ClosedWord bs cmd)
      (ha : ∀ a ∈ args, ClosedWord bs a) (hr : ∀ r ∈ rs, ClosedWord bs r.target) :
      ClosedPipeline (.simple cmd args rs (bs.map fun kv => (kv.1, .lit kv.2)) py)
  | pipe {l r : ShAst} : ClosedPipeline l → ClosedPipeline r → ClosedPipeline (.pipe l r)

private theorem mapM_eq_of_mem {α β : Type} (xs : List α) (f g : α → Option β)
    (h : ∀ x ∈ xs, f x = g x) : xs.mapM f = xs.mapM g := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    rw [List.mapM_cons, List.mapM_cons, h x List.mem_cons_self,
      ih (fun y hy => h y (List.mem_cons_of_mem _ hy))]

/-- Preserve failure and the directory threaded from each left stage. -/
theorem evalShCwd_closed {ast : ShAst} (h : ClosedPipeline ast)
    (env : List (String × String)) (cwd : NormPath) :
    evalShCwd env cwd ast = evalShCwd [] cwd ast := by
  induction h generalizing cwd with
  | @simple bs cmd args rs py hc ha hr =>
    have hb : bs.mapM (fun kv => some (kv.1, kv.2)) = some bs := by
      simpa using (List.mapM_pure (m := Option) (l := bs) (f := id))
    have hargs := mapM_eq_of_mem args (evalWord (bs ++ env)) (evalWord bs)
      (fun x hx => evalWord_closed (ha x hx) env)
    let resolve := fun e (r : Redir) => match evalWord e r.target with
      | some t => some (r.kind, t) | none => none
    have hredir := mapM_eq_of_mem rs (resolve (bs ++ env)) (resolve bs)
      (fun r h => by simp only [resolve, evalWord_closed (hr r h) env])
    unfold resolve at hredir
    simp [evalShCwd, evalWord, List.mapM_map, Function.comp_def, hb, hargs,
      evalWord_closed hc env]
    erw [hredir]
    rfl
  | pipe _ _ ihl ihr =>
    simp only [evalShCwd, ihl, ihr]

end Verish.Sh

namespace Verish.OS

variable {s : LiveEnvSnapshot} {w : World} {ast : Sh.ShAst}

/-- A faithful passing snapshot excludes injected events. Locally bound words
then give the same trace as the checker, even with nonempty `w.envp`. -/
theorem closed_evalOS (hl : Sh.ClosedPipeline ast) (hcap : Captures s w)
    (henv : checkEnvPrecondition s = true) :
    evalOS w (.sh ast) = Sh.evalSh [] w.cwd ast := by
  simp [evalOS, bodyEvents, hookEvents_nil w _ _ (payloads_nil s w hcap henv),
    Sh.evalSh, Sh.evalShCwd_closed hl w.envp, Function.comp_def]

/-- A successful checked summary witnesses a modeled run, and acceptance
makes every prefix safe without a second check under the world's environment. -/
theorem closed_pipeline_sound (P : Policy) {E : EffectSummary}
    (hl : Sh.ClosedPipeline ast) (hcap : Captures s w) (henv : checkEnvPrecondition s = true)
    (he : Sh.evalShSummary [] w.cwd ast = some E) (hc : checkPolicy E P = true) :
    (∃ full, evalOS w (.sh ast) = some full ∧ Sh.summaryOf full = E) ∧
    ∀ τ, RunPrefix w (.sh ast) τ → TraceSafe τ P := by
  obtain ⟨full, hfull, rfl⟩ := Option.map_eq_some_iff.mp he
  refine ⟨⟨full, (closed_evalOS hl hcap henv).trans hfull, rfl⟩, ?_⟩
  intro τ hrun
  apply native_execution_sound s w P ast τ hcap henv hrun
  have hw : Sh.evalSh w.envp w.cwd ast = some full := by
    rw [Sh.evalSh, Sh.evalShCwd_closed hl]
    exact hfull
  rwa [Sh.analyzeSh, hw]

-- A local binding takes precedence over the world. An earlier stage's
-- binding does not carry over to the next stage.
private def countTo (target : Sh.Word) : Sh.ShAst :=
  .pipe (.simple (.lit "echo") [.lit "ready"] [] [] none)
    (.simple (.lit "wc") [.lit "-l"] [⟨.outRedir, target⟩] [] none)

private def withSuffix : World := { cwd := ["repo"], envp := [("SUFFIX", "2")] }
private def tools : LiveEnvSnapshot :=
  { path := [{ dir := "/usr/bin" }]
    tools := [{ name := "echo", path := "/usr/bin/echo", sha := "0" },
              { name := "wc", path := "/usr/bin/wc", sha := "1" }] }
private def onlyOut : Policy := { writes := .single ["repo", "out"] }
private def dest : Sh.Word := .concat [.lit "out", .var "SUFFIX"]
private def varying := countTo dest
private def localAppend : Sh.ShAst :=
  .pipe (.pipe (.simple (.lit "echo") [.var "MSG"] [] [("MSG", .lit "ready")] none)
    (.simple (.lit "wc") [.lit "-l"] [] [] none))
    (.simple (.lit "wc") [.lit "-c"] [⟨.append, dest⟩] [("SUFFIX", .lit "1")] none)
private def leftOnly : Sh.ShAst := .pipe
  (.simple (.lit "echo") [.lit "ready"] [] [("SUFFIX", .lit "1")] none)
  (.simple (.lit "wc") [.lit "-l"] [⟨.outRedir, dest⟩] [] none)

private def soleWrite (ast : Sh.ShAst) : Option NormPath :=
  match evalOS withSuffix (.sh ast) with
  | some [.write p] => some p
  | _ => none

#guard checkEnvPrecondition (capture tools withSuffix)
#guard soleWrite (countTo (.lit "out")) == some ["repo", "out"]
#guard (Sh.evalShSummary [] withSuffix.cwd (countTo (.lit "out"))).any
  (fun E => checkPolicy E onlyOut)
#guard (Sh.evalShSummary [] withSuffix.cwd varying).any (fun E => checkPolicy E onlyOut)
#guard (Sh.evalShSummary [] withSuffix.cwd localAppend).any
  (fun E => checkPolicy E { writes := .single ["repo", "out1"] })
#guard soleWrite localAppend == some ["repo", "out1"]
#guard soleWrite leftOnly == some ["repo", "out2"]
#guard soleWrite varying == some ["repo", "out2"]
#guard !checkPolicy (Sh.analyzeSh withSuffix.envp withSuffix.cwd varying) onlyOut

end Verish.OS
