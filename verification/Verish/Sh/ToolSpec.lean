import Verish.Core.EffectCore
import Verish.Core.PolicyCheck
import Verish.Sh.Ast
import Verish.Sh.WordDomain
import Verish.Sh.Semantics

/-!
# Auditable tool specifications

`resolveWord` resolves a closed word through the word domain; `cmdSummary` maps
a command name and its concrete argument strings to an abstract effect summary.
`cmdSound` proves the summary covers the concrete `cmdEvents` trace.  Unknown
commands have no spec (`cmdEvents` is `none`), so the whole command is opaque.
-/
namespace Verish.Sh

/-- Result of resolving a closed word. -/
structure Resolved where
  strs : List String := []
  paths : PathSet := .empty
  opq : Bool := false
  deriving Repr, Inhabited

/-- Resolve a closed (empty-environment) word through the word domain. -/
def resolveWord (cwd : NormPath) (w : Word) : Resolved :=
  match evalWordAbstract [] w with
  | none => { strs := [], paths := .any, opq := true }
  | some xs => { strs := xs, paths := pathSetOf cwd xs, opq := false }

theorem envSound_empty : EnvSound ([] : List (String × String)) [] := by
  constructor
  · intro v s h; simp at h
  · intro v xs hf hg; simp [Env.get] at hg

theorem eventMem_ofEvent (ev : OsEvent) : EventMem (ofEvent ev) ev := by
  cases ev <;> simp [EventMem, ofEvent, PathSet.Mem]

theorem resolveWord_sound (cwd : NormPath) (w : Word) (s : String)
    (he : evalWord [] w = some s) (ho : (resolveWord cwd w).opq = false) :
    (resolveWord cwd w).paths.Mem (joinPath cwd s) := by
  unfold resolveWord at ho ⊢
  split
  · rename_i hn; simp [hn] at ho
  · rename_i xs h
    have hw : WordSound [] [] w :=
      evalWord_sound_aux [] [] envSound_empty (sizeOf w + 1) w (by omega)
    exact pathSetOf_mem cwd xs s (hw xs h s he)

/-- Singleton summary of one observed event. -/
def summaryOf : List OsEvent → EffectSummary
  | [] => {}
  | ev :: rest => (ofEvent ev).join (summaryOf rest)

theorem eventsIn_summaryOf (es : List OsEvent) : EventsIn (summaryOf es) es := by
  induction es with
  | nil => trivial
  | cons ev rest ih =>
    exact ⟨eventMem_join_l (eventMem_ofEvent ev),
      eventsIn_mono _ ih (fun _ hx => eventMem_join_r hx)⟩

/-- Abstract summary of a concrete command invocation. -/
def cmdSummary (cwd : NormPath) (cmd : String) (args : List String) : EffectSummary :=
  match cmdEvents cwd cmd args with
  | some es => summaryOf es
  | none => EffectSummary.top

theorem cmdSound (cwd : NormPath) (cmd : String) (args : List String)
    (es : List OsEvent) (h : cmdEvents cwd cmd args = some es) :
    EventsIn (cmdSummary cwd cmd args) es := by
  unfold cmdSummary
  rw [h]
  exact eventsIn_summaryOf es

theorem cmdSound_traceCovered (cwd : NormPath) (cmd : String) (args : List String)
    (es : List OsEvent) (h : cmdEvents cwd cmd args = some es) :
    traceCovered es (cmdSummary cwd cmd args) :=
  eventsIn_traceCovered _ _ (cmdSound cwd cmd args es h)

end Verish.Sh
