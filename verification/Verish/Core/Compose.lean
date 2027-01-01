import Verish.Core.PolicyCheck

/-!
# Sequential and pipeline composition soundness

`seqJoin E1 E2` over-approximates the concatenation of two traces; taint
(`flow`/`netFlow`) events are preserved across composition.
-/
namespace Verish

namespace EffectSummary

theorem join_opaque (a b : EffectSummary) : (join a b).opaq = (a.opaq || b.opaq) := rfl

theorem join_reads_left (a b : EffectSummary) (x : NormPath) (h : a.reads.Mem x) :
    (join a b).reads.Mem x := Or.inl h

theorem join_writes_left (a b : EffectSummary) (x : NormPath) (h : a.writes.Mem x) :
    (join a b).writes.Mem x := Or.inl h

theorem join_deletes_left (a b : EffectSummary) (x : NormPath) (h : a.deletes.Mem x) :
    (join a b).deletes.Mem x := Or.inl h

theorem join_reads_right (a b : EffectSummary) (x : NormPath) (h : b.reads.Mem x) :
    (join a b).reads.Mem x := Or.inr h

theorem join_writes_right (a b : EffectSummary) (x : NormPath) (h : b.writes.Mem x) :
    (join a b).writes.Mem x := Or.inr h

theorem join_deletes_right (a b : EffectSummary) (x : NormPath) (h : b.deletes.Mem x) :
    (join a b).deletes.Mem x := Or.inr h

theorem join_net_mem_left (a b : EffectSummary) (h : String) (hm : h ∈ a.net) :
    h ∈ (join a b).net := by simp [join, hm]

theorem join_exec_mem_left (a b : EffectSummary) (x : String) (hm : x ∈ a.execs) :
    x ∈ (join a b).execs := by simp [join, hm]

theorem join_flow_mem_left (a b : EffectSummary) (p : NormPath × NormPath)
    (hm : p ∈ a.taintFlows) : p ∈ (join a b).taintFlows := by simp [join, hm]

theorem join_netflow_mem_left (a b : EffectSummary) (p : NormPath × String)
    (hm : p ∈ a.taintNet) : p ∈ (join a b).taintNet := by simp [join, hm]

theorem join_net_mem_right (a b : EffectSummary) (h : String) (hm : h ∈ b.net) :
    h ∈ (join a b).net := by simp [join, hm]

theorem join_exec_mem_right (a b : EffectSummary) (x : String) (hm : x ∈ b.execs) :
    x ∈ (join a b).execs := by simp [join, hm]

theorem join_flow_mem_right (a b : EffectSummary) (p : NormPath × NormPath)
    (hm : p ∈ b.taintFlows) : p ∈ (join a b).taintFlows := by simp [join, hm]

theorem join_netflow_mem_right (a b : EffectSummary) (p : NormPath × String)
    (hm : p ∈ b.taintNet) : p ∈ (join a b).taintNet := by simp [join, hm]

end EffectSummary

namespace PathSet

theorem covers_union_left (a b c : PathSet) (h : covers (union a b) c = true) :
    covers a c = true := by
  simp only [covers, Bool.and_eq_true] at h ⊢
  exact h.1

theorem covers_union_right (a b c : PathSet) (h : covers (union a b) c = true) :
    covers b c = true := by
  simp only [covers, Bool.and_eq_true] at h ⊢
  exact h.2

end PathSet

theorem list_all_append_left {α : Type} (p : α → Bool) (a b : List α)
    (h : (a ++ b).all p = true) : a.all p = true := by
  simp only [List.all_append, Bool.and_eq_true] at h
  exact h.1

theorem list_all_append_right {α : Type} (p : α → Bool) (a b : List α)
    (h : (a ++ b).all p = true) : b.all p = true := by
  simp only [List.all_append, Bool.and_eq_true] at h
  exact h.2

theorem traceCovered_lift_left (τ : List OsEvent) (E1 E2 : EffectSummary)
    (h : traceCovered τ E1) : traceCovered τ (EffectSummary.seqJoin E1 E2) := by
  induction τ with
  | nil => trivial
  | cons ev rest ih =>
    rcases h with ⟨hev, hrest⟩
    refine ⟨?_, ih hrest⟩
    rcases hev with ho | hm
    · exact Or.inl (by simp [EffectSummary.seqJoin, EffectSummary.join, ho])
    · cases ev with
      | read p => exact Or.inr (EffectSummary.join_reads_left E1 E2 p hm)
      | readDir p => exact Or.inr (EffectSummary.join_reads_left E1 E2 p hm)
      | write p => exact Or.inr (EffectSummary.join_writes_left E1 E2 p hm)
      | delete p => exact Or.inr (EffectSummary.join_deletes_left E1 E2 p hm)
      | net h => exact Or.inr (EffectSummary.join_net_mem_left E1 E2 h hm)
      | exec x => exact Or.inr (EffectSummary.join_exec_mem_left E1 E2 x hm)
      | flow a b => exact Or.inr (EffectSummary.join_flow_mem_left E1 E2 (a, b) hm)
      | netFlow a h => exact Or.inr (EffectSummary.join_netflow_mem_left E1 E2 (a, h) hm)

theorem traceCovered_lift_right (τ : List OsEvent) (E1 E2 : EffectSummary)
    (h : traceCovered τ E2) : traceCovered τ (EffectSummary.seqJoin E1 E2) := by
  induction τ with
  | nil => trivial
  | cons ev rest ih =>
    rcases h with ⟨hev, hrest⟩
    refine ⟨?_, ih hrest⟩
    rcases hev with ho | hm
    · exact Or.inl (by simp [EffectSummary.seqJoin, EffectSummary.join, ho])
    · cases ev with
      | read p => exact Or.inr (EffectSummary.join_reads_right E1 E2 p hm)
      | readDir p => exact Or.inr (EffectSummary.join_reads_right E1 E2 p hm)
      | write p => exact Or.inr (EffectSummary.join_writes_right E1 E2 p hm)
      | delete p => exact Or.inr (EffectSummary.join_deletes_right E1 E2 p hm)
      | net h => exact Or.inr (EffectSummary.join_net_mem_right E1 E2 h hm)
      | exec x => exact Or.inr (EffectSummary.join_exec_mem_right E1 E2 x hm)
      | flow a b => exact Or.inr (EffectSummary.join_flow_mem_right E1 E2 (a, b) hm)
      | netFlow a h => exact Or.inr (EffectSummary.join_netflow_mem_right E1 E2 (a, h) hm)

theorem traceCovered_append (τ1 τ2 : List OsEvent) (E1 E2 : EffectSummary)
    (h1 : traceCovered τ1 E1) (h2 : traceCovered τ2 E2) :
    traceCovered (τ1 ++ τ2) (EffectSummary.seqJoin E1 E2) := by
  induction τ1 with
  | nil => exact traceCovered_lift_right τ2 E1 E2 h2
  | cons ev rest ih =>
    rcases h1 with ⟨hev, hrest⟩
    refine ⟨?_, ih hrest⟩
    rcases hev with ho | hm
    · exact Or.inl (by simp [EffectSummary.seqJoin, EffectSummary.join, ho])
    · cases ev with
      | read p => exact Or.inr (EffectSummary.join_reads_left E1 E2 p hm)
      | readDir p => exact Or.inr (EffectSummary.join_reads_left E1 E2 p hm)
      | write p => exact Or.inr (EffectSummary.join_writes_left E1 E2 p hm)
      | delete p => exact Or.inr (EffectSummary.join_deletes_left E1 E2 p hm)
      | net h => exact Or.inr (EffectSummary.join_net_mem_left E1 E2 h hm)
      | exec x => exact Or.inr (EffectSummary.join_exec_mem_left E1 E2 x hm)
      | flow a b => exact Or.inr (EffectSummary.join_flow_mem_left E1 E2 (a, b) hm)
      | netFlow a h => exact Or.inr (EffectSummary.join_netflow_mem_left E1 E2 (a, h) hm)

/-- Master composition soundness: one composed check certifies the whole run. -/
theorem compose_sound (E1 E2 : EffectSummary) (P : Policy) (τ1 τ2 : List OsEvent)
    (hcheck : checkPolicy (EffectSummary.seqJoin E1 E2) P = true)
    (h1 : traceCovered τ1 E1) (h2 : traceCovered τ2 E2) :
    TraceSafe (τ1 ++ τ2) P :=
  checkPolicy_sound (EffectSummary.seqJoin E1 E2) P (τ1 ++ τ2) hcheck
    (traceCovered_append τ1 τ2 E1 E2 h1 h2)

/-- A passing composition also certifies each component summary. -/
theorem checkPolicy_join_left (E1 E2 : EffectSummary) (P : Policy)
    (hcheck : checkPolicy (EffectSummary.seqJoin E1 E2) P = true) :
    checkPolicy E1 P = true := by
  unfold checkPolicy at hcheck ⊢
  split at hcheck
  · simp at hcheck
  · rename_i hop
    have hop1 : E1.opaq = false := by
      cases h1 : E1.opaq <;> simp_all [EffectSummary.seqJoin, EffectSummary.join]
    rw [hop1]; simp only [Bool.false_eq_true, ite_false]
    simp only [Bool.and_eq_true] at hcheck ⊢
    rcases hcheck with ⟨⟨⟨⟨⟨⟨hread, hwrite⟩, hdel⟩, hnet⟩, hexec⟩, hflow⟩, hnetflow⟩
    exact ⟨⟨⟨⟨⟨⟨
      PathSet.covers_union_left E1.reads E2.reads P.reads hread,
      PathSet.covers_union_left E1.writes E2.writes P.writes hwrite⟩,
      PathSet.covers_union_left E1.deletes E2.deletes P.deletes hdel⟩,
      list_all_append_left _ E1.net E2.net hnet⟩,
      list_all_append_left _ E1.execs E2.execs hexec⟩,
      list_all_append_left _ E1.taintFlows E2.taintFlows hflow⟩,
      list_all_append_left _ E1.taintNet E2.taintNet hnetflow⟩

theorem checkPolicy_join_right (E1 E2 : EffectSummary) (P : Policy)
    (hcheck : checkPolicy (EffectSummary.seqJoin E1 E2) P = true) :
    checkPolicy E2 P = true := by
  unfold checkPolicy at hcheck ⊢
  split at hcheck
  · simp at hcheck
  · rename_i hop
    have hop2 : E2.opaq = false := by
      cases h2 : E2.opaq <;> simp_all [EffectSummary.seqJoin, EffectSummary.join]
    rw [hop2]; simp only [Bool.false_eq_true, ite_false]
    simp only [Bool.and_eq_true] at hcheck ⊢
    rcases hcheck with ⟨⟨⟨⟨⟨⟨hread, hwrite⟩, hdel⟩, hnet⟩, hexec⟩, hflow⟩, hnetflow⟩
    exact ⟨⟨⟨⟨⟨⟨
      PathSet.covers_union_right E1.reads E2.reads P.reads hread,
      PathSet.covers_union_right E1.writes E2.writes P.writes hwrite⟩,
      PathSet.covers_union_right E1.deletes E2.deletes P.deletes hdel⟩,
      list_all_append_right _ E1.net E2.net hnet⟩,
      list_all_append_right _ E1.execs E2.execs hexec⟩,
      list_all_append_right _ E1.taintFlows E2.taintFlows hflow⟩,
      list_all_append_right _ E1.taintNet E2.taintNet hnetflow⟩

theorem compose_sound_left (E1 E2 : EffectSummary) (P : Policy) (τ1 : List OsEvent)
    (hcheck : checkPolicy (EffectSummary.seqJoin E1 E2) P = true)
    (h1 : traceCovered τ1 E1) : TraceSafe τ1 P :=
  checkPolicy_sound E1 P τ1 (checkPolicy_join_left E1 E2 P hcheck) h1

theorem compose_sound_right (E1 E2 : EffectSummary) (P : Policy) (τ2 : List OsEvent)
    (hcheck : checkPolicy (EffectSummary.seqJoin E1 E2) P = true)
    (h2 : traceCovered τ2 E2) : TraceSafe τ2 P :=
  checkPolicy_sound E2 P τ2 (checkPolicy_join_right E1 E2 P hcheck) h2

/-- A passing composition certifies each component individually. -/
theorem compose_implies_components (E1 E2 : EffectSummary) (P : Policy)
    (τ1 τ2 : List OsEvent)
    (hcheck : checkPolicy (EffectSummary.seqJoin E1 E2) P = true)
    (h1 : traceCovered τ1 E1) (h2 : traceCovered τ2 E2) :
    TraceSafe τ1 P ∧ TraceSafe τ2 P :=
  ⟨compose_sound_left E1 E2 P τ1 hcheck h1,
   compose_sound_right E1 E2 P τ2 hcheck h2⟩

end Verish
