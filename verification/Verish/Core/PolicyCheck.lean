import Verish.Core.EffectCore

/-!
# Policy checking and the master soundness theorem

`checkPolicy` is an executable check of an abstract effect summary against a
concrete policy; `TraceSafe` is the concrete specification over observed OS
events.  `checkPolicy_sound` proves that a successful check covers every
trace whose events are in the summary.
-/
namespace Verish

namespace PathSet

/-- `isAny` recognizes full coverage. -/
def isAny : PathSet → Bool
  | .any => true
  | .union a b => isAny a || isAny b
  | _ => false

theorem mem_of_isAny (x : NormPath) (s : PathSet) (h : isAny s = true) : Mem x s := by
  induction s generalizing x with
  | any => trivial
  | union a b ia ib =>
    simp [isAny] at h
    cases h with
    | inl h => exact Or.inl (ia x h)
    | inr h => exact Or.inr (ib x h)
  | empty => simp [isAny] at h
  | single _ => simp [isAny] at h
  | under _ => simp [isAny] at h

theorem isPrefixOf_trans {a b c : List String}
    (h1 : a.isPrefixOf b = true) (h2 : b.isPrefixOf c = true) :
    a.isPrefixOf c = true :=
  List.isPrefixOf_iff_prefix.mpr
    (List.IsPrefix.trans (List.isPrefixOf_iff_prefix.mp h1) (List.isPrefixOf_iff_prefix.mp h2))

/-- Does `b` contain every descendant of `p`? -/
def containsUnder (p : NormPath) : PathSet → Bool
  | .any => true
  | .empty => false
  | .single _ => false
  | .under q => q.isPrefixOf p
  | .union a b => containsUnder p a || containsUnder p b

theorem containsUnder_sound (p x : NormPath) (b : PathSet)
    (hb : containsUnder p b = true) (hx : Mem x (.under p)) : Mem x b := by
  induction b generalizing p x with
  | any => trivial
  | empty => simp [containsUnder] at hb
  | single _ => simp [containsUnder] at hb
  | under q =>
    simp only [containsUnder] at hb
    exact isPrefixOf_trans hb hx
  | union a c ia ic =>
    simp only [containsUnder, Bool.or_eq_true] at hb
    cases hb with
    | inl h => exact Or.inl (ia p x h hx)
    | inr h => exact Or.inr (ic p x h hx)

/-- `true` iff every path in `a` is in `b`. -/
def covers (a b : PathSet) : Bool :=
  match a with
  | .empty => true
  | .single p => b.mem p
  | .under p => b.containsUnder p
  | .union x y => covers x b && covers y b
  | .any => b.isAny

theorem covers_sound (a b : PathSet) (x : NormPath)
    (h : covers a b = true) (hx : Mem x a) : Mem x b := by
  induction a generalizing x with
  | empty => cases hx
  | single p =>
    simp only [covers] at h
    cases hx
    exact mem_sound p b h
  | under p => exact containsUnder_sound p x b h hx
  | union u v iu iv =>
    simp only [covers, Bool.and_eq_true] at h
    cases hx with
    | inl h1 => exact iu x h.1 h1
    | inr h2 => exact iv x h.2 h2
  | any => exact mem_of_isAny x b h

end PathSet

/-- Membership in a list, executable. -/
def inList {α : Type} [BEq α] (x : α) : List α → Bool
  | [] => false
  | y :: ys => (x == y) || inList x ys

theorem inList_sound {α : Type} [BEq α] [LawfulBEq α] (x : α) (l : List α) :
    inList x l = true → x ∈ l := by
  induction l with
  | nil => simp [inList]
  | cons y ys ih =>
    intro h
    simp only [inList, Bool.or_eq_true, beq_iff_eq] at h
    rcases h with he | h2
    · rw [he]; exact List.mem_cons_self
    · exact List.mem_cons_of_mem y (ih h2)

/-- `EventMem E ev`: `ev` lies in the corresponding summary component. -/
def EventMem (E : EffectSummary) : OsEvent → Prop
  | .read p => E.reads.Mem p
  | .write p => E.writes.Mem p
  | .delete p => E.deletes.Mem p
  | .net h => h ∈ E.net
  | .exec x => x ∈ E.execs
  | .flow a b => (a, b) ∈ E.taintFlows
  | .netFlow a h => (a, h) ∈ E.taintNet

/-- `traceCovered τ E`: every event in `τ` is covered by `E`; an opaque
summary covers every trace. -/
def traceCovered : List OsEvent → EffectSummary → Prop
  | [], _ => True
  | ev :: rest, E =>
    (E.opaq = true ∨ EventMem E ev) ∧ traceCovered rest E

/-- Does the set contain a path at or below `p`? -/
def PathSet.reaches (p : NormPath) : PathSet → Bool
  | .empty => false
  | .single q => p.isPrefixOf q
  | .under q => p.isPrefixOf q || q.isPrefixOf p
  | .union a b => reaches p a || reaches p b
  | .any => true

/-- Every secret path below `p` makes the set reach `p`. -/
theorem PathSet.reaches_of_mem {p x : NormPath} (s : PathSet) (hp : p.isPrefixOf x = true)
    (hx : s.Mem x) : s.reaches p = true := by
  induction s with
  | empty => cases hx
  | single q => cases hx; exact hp
  | under q =>
    simp only [Mem, List.isPrefixOf_iff_prefix, reaches, Bool.or_eq_true] at hp hx ⊢
    exact List.prefix_or_prefix_of_prefix hp hx
  | union a b iha ihb =>
    simp only [reaches, Bool.or_eq_true]
    exact hx.imp iha ihb
  | any => rfl

/-- Can a read of `a` return secret data? A tree can if it has a secret path. -/
def Policy.secretSource (P : Policy) (a : NormPath) : Bool :=
  P.secretReads.mem a || (a.getLast? == some treeMark && P.secretReads.reaches a.dropLast)

theorem Policy.secretSource_of_mem {P : Policy} {a : NormPath} (h : P.secretReads.Mem a) :
    P.secretSource a = true := by
  simp [secretSource, PathSet.mem_complete a _ h]

/-- A tree with a secret file in it is a secret source. -/
theorem Policy.secretSource_tree {P : Policy} {d x : NormPath} (hd : d.isPrefixOf x = true)
    (hx : P.secretReads.Mem x) : P.secretSource (d ++ [treeMark]) = true := by
  simp [secretSource, PathSet.reaches_of_mem _ hd hx]

/-- `TraceSafe τ P`: every observed event satisfies policy `P`. -/
def TraceSafe : List OsEvent → Policy → Prop
  | [], _ => True
  | ev :: rest, P =>
    (match ev with
     | .read p => P.reads.Mem p
     | .write p => P.writes.Mem p
     | .delete p => P.deletes.Mem p
     | .net h => h ∈ P.net
     | .exec x => x ∈ P.execs
     | .flow a _ => P.secretSource a = true → P.allowSecretToStdout = true
     | .netFlow a _ => P.secretSource a = true → P.allowSecretToNet = true) ∧
    TraceSafe rest P

/-- `true` iff a flow from a secret source may reach stdout. -/
def flowOk (P : Policy) (a : NormPath) : Bool :=
  if P.secretSource a then P.allowSecretToStdout else true

/-- `true` iff a flow from a secret source may reach the network. -/
def netFlowOk (P : Policy) (a : NormPath) : Bool :=
  if P.secretSource a then P.allowSecretToNet else true

/-- Executable policy check; opaque summaries fail closed. -/
def checkPolicy (E : EffectSummary) (P : Policy) : Bool :=
  if E.opaq then false
  else
    PathSet.covers E.reads P.reads &&
    PathSet.covers E.writes P.writes &&
    PathSet.covers E.deletes P.deletes &&
    E.net.all (fun h => inList h P.net) &&
    E.execs.all (fun x => inList x P.execs) &&
    E.taintFlows.all (fun p => flowOk P p.1) &&
    E.taintNet.all (fun p => netFlowOk P p.1)

theorem opaque_rejected (E : EffectSummary) (P : Policy) (h : E.opaq = true) :
    checkPolicy E P = false := by
  simp [checkPolicy, h]

theorem list_all_sound {α : Type} (p : α → Bool) (l : List α)
    (h : l.all p = true) : ∀ x ∈ l, p x = true := by
  induction l with
  | nil => intro x hx; cases hx
  | cons y ys ih =>
    simp only [List.all_cons, Bool.and_eq_true] at h
    intro x hx
    cases hx with
    | head => exact h.1
    | tail _ hmem => exact ih h.2 x hmem

theorem flowOk_sound (P : Policy) (a : NormPath) (h : flowOk P a = true)
    (ha : P.secretSource a = true) : P.allowSecretToStdout = true := by
  simpa [flowOk, ha] using h

theorem netFlowOk_sound (P : Policy) (a : NormPath) (h : netFlowOk P a = true)
    (ha : P.secretSource a = true) : P.allowSecretToNet = true := by
  simpa [netFlowOk, ha] using h

/-- Master soundness theorem: a successful executable check covers every run. -/
theorem checkPolicy_sound (E : EffectSummary) (P : Policy) (τ : List OsEvent)
    (hcheck : checkPolicy E P = true) (hcov : traceCovered τ E) : TraceSafe τ P := by
  induction τ with
  | nil => trivial
  | cons ev rest ih =>
    rcases hcov with ⟨hev, hrest⟩
    have hrestSafe := ih hrest
    have hcheck' := hcheck
    unfold checkPolicy at hcheck'
    split at hcheck'
    · simp at hcheck'
    · rename_i hopaque
      have hno : E.opaq = false := by
        cases h : E.opaq with
        | false => rfl
        | true => simp [h] at hopaque
      simp only [Bool.and_eq_true] at hcheck'
      rcases hcheck' with ⟨⟨⟨⟨⟨⟨hread, hwrite⟩, hdel⟩, hnet⟩, hexec⟩, hflow⟩, hnetflow⟩
      have hev' : EventMem E ev := by
        rcases hev with ho | hm
        · rw [hno] at ho; cases ho
        · exact hm
      refine ⟨?_, hrestSafe⟩
      cases ev with
      | read p =>
        simp only [EventMem] at hev'
        exact PathSet.covers_sound E.reads P.reads p hread hev'
      | write p =>
        simp only [EventMem] at hev'
        exact PathSet.covers_sound E.writes P.writes p hwrite hev'
      | delete p =>
        simp only [EventMem] at hev'
        exact PathSet.covers_sound E.deletes P.deletes p hdel hev'
      | net h =>
        simp only [EventMem] at hev'
        exact inList_sound _ _ (list_all_sound _ _ hnet h hev')
      | exec x =>
        simp only [EventMem] at hev'
        exact inList_sound _ _ (list_all_sound _ _ hexec x hev')
      | flow a b =>
        simp only [EventMem] at hev'
        exact flowOk_sound P a (list_all_sound _ _ hflow (a, b) hev')
      | netFlow a h =>
        simp only [EventMem] at hev'
        exact netFlowOk_sound P a (list_all_sound _ _ hnetflow (a, h) hev')

end Verish

namespace Verish

/-- Events of a concrete list, all covered by one summary. -/
def EventsIn (E : EffectSummary) : List OsEvent → Prop
  | [] => True
  | ev :: rest => EventMem E ev ∧ EventsIn E rest

theorem eventsIn_traceCovered (E : EffectSummary) (es : List OsEvent)
    (h : EventsIn E es) : traceCovered es E := by
  induction es with
  | nil => trivial
  | cons ev rest ih => exact ⟨Or.inr h.1, ih h.2⟩

theorem eventsIn_append (E : EffectSummary) (a b : List OsEvent)
    (ha : EventsIn E a) (hb : EventsIn E b) : EventsIn E (a ++ b) := by
  induction a with
  | nil => exact hb
  | cons ev rest ih => exact ⟨ha.1, ih ha.2⟩

theorem eventMem_join_l {E F : EffectSummary} {ev : OsEvent} (h : EventMem E ev) :
    EventMem (E.join F) ev := by
  cases ev with
  | read p => exact Or.inl h
  | write p => exact Or.inl h
  | delete p => exact Or.inl h
  | net x => exact List.mem_append_left _ h
  | exec x => exact List.mem_append_left _ h
  | flow a b => exact List.mem_append_left _ h
  | netFlow a x => exact List.mem_append_left _ h

theorem eventMem_join_r {E F : EffectSummary} {ev : OsEvent} (h : EventMem F ev) :
    EventMem (E.join F) ev := by
  cases ev with
  | read p => exact Or.inr h
  | write p => exact Or.inr h
  | delete p => exact Or.inr h
  | net x => exact List.mem_append_right _ h
  | exec x => exact List.mem_append_right _ h
  | flow a b => exact List.mem_append_right _ h
  | netFlow a x => exact List.mem_append_right _ h

theorem eventsIn_mono {E F : EffectSummary} (l : List OsEvent) (h : EventsIn E l)
    (hm : ∀ ev, EventMem E ev → EventMem F ev) : EventsIn F l := by
  induction l with
  | nil => trivial
  | cons ev rest ih => exact ⟨hm ev h.1, ih h.2⟩

theorem eventsIn_join_l {E F : EffectSummary} (es : List OsEvent) (h : EventsIn E es) :
    EventsIn (E.join F) es :=
  eventsIn_mono es h (fun _ hm => eventMem_join_l hm)

theorem eventsIn_join_r {E F : EffectSummary} (es : List OsEvent) (h : EventsIn F es) :
    EventsIn (E.join F) es :=
  eventsIn_mono es h (fun _ hm => eventMem_join_r hm)

theorem eventsIn_join_append (E F : EffectSummary) (a b : List OsEvent)
    (ha : EventsIn E a) (hb : EventsIn F b) : EventsIn (E.join F) (a ++ b) :=
  eventsIn_append (E.join F) a b (eventsIn_join_l a ha) (eventsIn_join_r b hb)

theorem eventsIn_flatMap {α : Type} (E : EffectSummary) (l : List α) (f : α → List OsEvent)
    (h : ∀ x ∈ l, EventsIn E (f x)) : EventsIn E (l.flatMap f) := by
  induction l with
  | nil => trivial
  | cons x rest ih =>
    simp only [List.flatMap_cons]
    exact eventsIn_append E (f x) (rest.flatMap f) (h x (by simp))
      (ih (fun y hy => h y (by simp [hy])))

theorem eventsIn_map {α : Type} (E : EffectSummary) (l : List α) (f : α → OsEvent)
    (h : ∀ x ∈ l, EventMem E (f x)) : EventsIn E (l.map f) := by
  induction l with
  | nil => trivial
  | cons x rest ih =>
    exact ⟨h x (by simp), ih (fun y hy => h y (by simp [hy]))⟩

theorem eventsIn_reads (cwd : NormPath) (l : List String) :
    EventsIn { reads := pathSetOf cwd l } (l.map fun f => OsEvent.read (joinPath cwd f)) := by
  induction l with
  | nil => trivial
  | cons s rest ih =>
    have h2 : EventsIn { reads := PathSet.union (.single (joinPath cwd s)) (pathSetOf cwd rest) }
        (rest.map fun f => OsEvent.read (joinPath cwd f)) :=
      eventsIn_mono _ ih (fun ev hm => by
        cases ev with
        | read p => exact Or.inr hm
        | write p => trivial
        | delete p => trivial
        | net x => trivial
        | exec x => trivial
        | flow a b => trivial
        | netFlow a x => trivial)
    exact eventsIn_append _ [OsEvent.read (joinPath cwd s)] _ ⟨Or.inl rfl, trivial⟩ h2

theorem eventsIn_writes (cwd : NormPath) (l : List String) :
    EventsIn { writes := pathSetOf cwd l } (l.map fun f => OsEvent.write (joinPath cwd f)) := by
  induction l with
  | nil => trivial
  | cons s rest ih =>
    have h2 : EventsIn { writes := PathSet.union (.single (joinPath cwd s)) (pathSetOf cwd rest) }
        (rest.map fun f => OsEvent.write (joinPath cwd f)) :=
      eventsIn_mono _ ih (fun ev hm => by
        cases ev with
        | write p => exact Or.inr hm
        | _ => exact hm)
    exact eventsIn_append _ [OsEvent.write (joinPath cwd s)] _ ⟨Or.inl rfl, trivial⟩ h2

theorem eventsIn_deletes (cwd : NormPath) (l : List String) :
    EventsIn { deletes := pathSetOf cwd l } (l.map fun f => OsEvent.delete (joinPath cwd f)) := by
  induction l with
  | nil => trivial
  | cons s rest ih =>
    have h2 : EventsIn { deletes := PathSet.union (.single (joinPath cwd s)) (pathSetOf cwd rest) }
        (rest.map fun f => OsEvent.delete (joinPath cwd f)) :=
      eventsIn_mono _ ih (fun ev hm => by
        cases ev with
        | delete p => exact Or.inr hm
        | _ => exact hm)
    exact eventsIn_append _ [OsEvent.delete (joinPath cwd s)] _ ⟨Or.inl rfl, trivial⟩ h2

theorem eventsIn_nets (l : List String) :
    EventsIn { net := l } (l.map OsEvent.net) := by
  induction l with
  | nil => trivial
  | cons h rest ih =>
    have h2 : EventsIn { net := h :: rest } (rest.map OsEvent.net) :=
      eventsIn_mono _ ih (fun ev hm => by
        cases ev with
        | net x => exact List.mem_cons_of_mem h hm
        | _ => exact hm)
    exact eventsIn_append _ [OsEvent.net h] _ ⟨List.mem_cons_self .., trivial⟩ h2

theorem eventsIn_execs (l : List String) :
    EventsIn { execs := l } (l.map OsEvent.exec) := by
  induction l with
  | nil => trivial
  | cons h rest ih =>
    have h2 : EventsIn { execs := h :: rest } (rest.map OsEvent.exec) :=
      eventsIn_mono _ ih (fun ev hm => by
        cases ev with
        | exec x => exact List.mem_cons_of_mem h hm
        | _ => exact hm)
    exact eventsIn_append _ [OsEvent.exec h] _ ⟨List.mem_cons_self .., trivial⟩ h2

end Verish

namespace Verish

def flowEvs (srcs : List NormPath) (dst : NormPath) : List OsEvent :=
  srcs.map fun s => OsEvent.flow s dst

def netFlowEvs (srcs : List NormPath) (host : String) : List OsEvent :=
  srcs.map fun s => OsEvent.netFlow s host

theorem eventsIn_flows (srcs : List NormPath) (dst : NormPath) :
    EventsIn { taintFlows := flowsTo srcs dst } (flowEvs srcs dst) := by
  unfold flowEvs flowsTo
  apply eventsIn_map
  intro s hs
  exact List.mem_map_of_mem hs

theorem eventsIn_netEvs (srcs : List NormPath) (h : String) :
    EventsIn { taintNet := srcs.map fun s => (s, h) } (srcs.map fun s => OsEvent.netFlow s h) := by
  apply eventsIn_map
  intro s hs
  change (s, h) ∈ List.map (fun s => (s, h)) srcs
  exact List.mem_map_of_mem hs


theorem checkPolicy_taintFlows (E : EffectSummary) (P : Policy)
    (h : checkPolicy E P = true) :
    E.taintFlows.all (fun p => flowOk P p.1) = true := by
  unfold checkPolicy at h
  split at h
  · simp at h
  · simp only [Bool.and_eq_true] at h
    exact h.1.2

theorem checkPolicy_taintNet (E : EffectSummary) (P : Policy)
    (h : checkPolicy E P = true) :
    E.taintNet.all (fun p => netFlowOk P p.1) = true := by
  unfold checkPolicy at h
  split at h
  · simp at h
  · simp only [Bool.and_eq_true] at h
    exact h.2

theorem checkPolicy_secret_flow (E : EffectSummary) (P : Policy) (a dst : NormPath)
    (h : checkPolicy E P = true) (hm : EventMem E (.flow a dst))
    (hs : P.secretReads.Mem a) : P.allowSecretToStdout = true :=
  flowOk_sound P a (list_all_sound _ _ (checkPolicy_taintFlows E P h) (a, dst) hm)
    (Policy.secretSource_of_mem hs)

theorem checkPolicy_secret_net (E : EffectSummary) (P : Policy) (a : NormPath) (hst : String)
    (h : checkPolicy E P = true) (hm : EventMem E (.netFlow a hst))
    (hs : P.secretReads.Mem a) : P.allowSecretToNet = true :=
  netFlowOk_sound P a (list_all_sound _ _ (checkPolicy_taintNet E P h) (a, hst) hm)
    (Policy.secretSource_of_mem hs)

/-- Component projections of a passing policy check. -/
theorem checkPolicy_reads (E : EffectSummary) (P : Policy)
    (h : checkPolicy E P = true) : PathSet.covers E.reads P.reads = true := by
  unfold checkPolicy at h
  split at h
  · simp at h
  · simp only [Bool.and_eq_true] at h
    exact h.1.1.1.1.1.1

theorem checkPolicy_writes (E : EffectSummary) (P : Policy)
    (h : checkPolicy E P = true) : PathSet.covers E.writes P.writes = true := by
  unfold checkPolicy at h
  split at h
  · simp at h
  · simp only [Bool.and_eq_true] at h
    exact h.1.1.1.1.1.2

theorem checkPolicy_deletes (E : EffectSummary) (P : Policy)
    (h : checkPolicy E P = true) : PathSet.covers E.deletes P.deletes = true := by
  unfold checkPolicy at h
  split at h
  · simp at h
  · simp only [Bool.and_eq_true] at h
    exact h.1.1.1.1.2

theorem checkPolicy_net (E : EffectSummary) (P : Policy)
    (h : checkPolicy E P = true) : E.net.all (fun x => inList x P.net) = true := by
  unfold checkPolicy at h
  split at h
  · simp at h
  · simp only [Bool.and_eq_true] at h
    exact h.1.1.1.2

theorem checkPolicy_execs (E : EffectSummary) (P : Policy)
    (h : checkPolicy E P = true) : E.execs.all (fun x => inList x P.execs) = true := by
  unfold checkPolicy at h
  split at h
  · simp at h
  · simp only [Bool.and_eq_true] at h
    exact h.1.1.2

end Verish
