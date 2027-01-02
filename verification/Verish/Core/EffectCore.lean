/-!
# Effect core

Abstract effect summaries, policies, and the bounded semilattice used by the
shell and Python effect analyzers.  All declarations here are executable.
-/
namespace Verish

/-- A normalized absolute path: a list of components. -/
abbrev NormPath := List String

/-- Path sets as unions of single paths, subtrees, and `any`. -/
inductive PathSet : Type where
  | empty : PathSet
  | single : NormPath → PathSet
  | under : NormPath → PathSet
  | union : PathSet → PathSet → PathSet
  | any : PathSet
  deriving Repr, Inhabited

namespace PathSet

/-- Membership: `single p` contains `p`; `under p` contains `p` and every
descendant of `p`. -/
def Mem (x : NormPath) : PathSet → Prop
  | .empty => False
  | .single p => x = p
  | .under p => p.isPrefixOf x
  | .union a b => Mem x a ∨ Mem x b
  | .any => True

/-- Decidable membership. -/
def mem (x : NormPath) : PathSet → Bool
  | .empty => false
  | .single p => x == p
  | .under p => p.isPrefixOf x
  | .union a b => mem x a || mem x b
  | .any => true

theorem mem_sound (x : NormPath) (s : PathSet) : mem x s = true → Mem x s := by
  induction s generalizing x with
  | empty => simp [mem, Mem]
  | single p => intro h; exact beq_iff_eq.mp h
  | under p => intro h; exact h
  | union a b ha hb =>
    intro h
    simp [mem] at h
    cases h with
    | inl h => exact Or.inl (ha x h)
    | inr h => exact Or.inr (hb x h)
  | any => intro _; trivial

theorem mem_complete (x : NormPath) (s : PathSet) : Mem x s → mem x s = true := by
  induction s generalizing x with
  | empty => intro h; cases h
  | single p => intro h; exact beq_iff_eq.mpr h
  | under p => intro h; exact h
  | union a b ia ib =>
    intro h
    cases h with
    | inl h1 => simp [mem, ia x h1]
    | inr h2 => simp [mem, ib x h2]
  | any => intro _; rfl

end PathSet

/-- Abstract data-flow label for a value. -/
inductive IfcLabel : Type where
  | pub : IfcLabel
  | sec : IfcLabel
  deriving Repr, Inhabited, DecidableEq

namespace IfcLabel

/-- Numeric rank: `pub = 0`, `sec = 1`. -/
def toNat : IfcLabel → Nat
  | pub => 0
  | sec => 1

/-- Partial order on labels. -/
def le (a b : IfcLabel) : Bool := a.toNat ≤ b.toNat

/-- Join (least upper bound) of labels. -/
def join (a b : IfcLabel) : IfcLabel :=
  if a.toNat ≥ b.toNat then a else b

theorem le_refl (a : IfcLabel) : le a a = true := by cases a <;> rfl
theorem le_trans (a b c : IfcLabel) (h1 : le a b = true) (h2 : le b c = true) :
    le a c = true := by
  cases a <;> cases b <;> cases c <;> simp_all [le, toNat]
theorem le_antisymm (a b : IfcLabel) (h1 : le a b = true) (h2 : le b a = true) : a = b := by
  cases a <;> cases b <;> simp_all [le, toNat]
theorem join_upper_left (a b : IfcLabel) : le a (join a b) = true := by
  cases a <;> cases b <;> simp [le, join, toNat]
theorem join_upper_right (a b : IfcLabel) : le b (join a b) = true := by
  cases a <;> cases b <;> simp [le, join, toNat]
theorem join_least (a b c : IfcLabel) (h1 : le a c = true) (h2 : le b c = true) :
    le (join a b) c = true := by
  cases a <;> cases b <;> cases c <;> simp_all [le, join, toNat]
theorem join_assoc (a b c : IfcLabel) : join (join a b) c = join a (join b c) := by
  cases a <;> cases b <;> cases c <;> simp [join, toNat]

def bot : IfcLabel := pub
def top : IfcLabel := sec

theorem bot_le (a : IfcLabel) : le bot a = true := by cases a <;> rfl
theorem le_top (a : IfcLabel) : le a top = true := by cases a <;> rfl

end IfcLabel

/-- Observable OS-level events occurring during a program run. -/
inductive OsEvent : Type where
  | read : NormPath → OsEvent
  /-- A read of every entry under a directory (pathname expansion). -/
  | readDir : NormPath → OsEvent
  | write : NormPath → OsEvent
  | delete : NormPath → OsEvent
  | net : String → OsEvent
  | exec : String → OsEvent
  /-- Content read from `from` was written to `to`. -/
  | flow : NormPath → NormPath → OsEvent
  /-- Content read from `from` was sent to host `host`. -/
  | netFlow : NormPath → String → OsEvent
  deriving Repr, DecidableEq

/-- Permitted observable actions and secret paths. -/
structure Policy where
  reads : PathSet := .empty
  writes : PathSet := .empty
  deletes : PathSet := .empty
  net : List String := []
  execs : List String := []
  secretReads : PathSet := .empty
  allowSecretToStdout : Bool := false
  allowSecretToNet : Bool := false
  deriving Repr, Inhabited

/-- An abstraction of a program's run: the set of effects it may produce. -/
structure EffectSummary where
  reads : PathSet := .empty
  writes : PathSet := .empty
  deletes : PathSet := .empty
  net : List String := []
  execs : List String := []
  taintFlows : List (NormPath × NormPath) := []
  taintNet : List (NormPath × String) := []
  opaq : Bool := false
  deriving Repr, Inhabited

namespace EffectSummary

def bot : EffectSummary := {}

def top : EffectSummary :=
  { reads := .any, writes := .any, deletes := .any, opaq := true }

/-- Pointwise join of summaries; `opaq` is the pointwise or. -/
def join (a b : EffectSummary) : EffectSummary :=
  { reads := .union a.reads b.reads
    writes := .union a.writes b.writes
    deletes := .union a.deletes b.deletes
    net := a.net ++ b.net
    execs := a.execs ++ b.execs
    taintFlows := a.taintFlows ++ b.taintFlows
    taintNet := a.taintNet ++ b.taintNet
    opaq := a.opaq || b.opaq }

/-- Sequential composition of summaries. -/
def seqJoin (a b : EffectSummary) : EffectSummary := join a b

end EffectSummary


/-- Collapse `.` and `..` segments of a path; `acc` is the reversed root. -/
def normSegs : List String → List String → List String
  | [], acc => acc.reverse
  | s :: rest, acc =>
    if s == "." then normSegs rest acc
    else if s == ".." then
      match acc with
      | [] => normSegs rest []
      | _ :: t => normSegs rest t
    else normSegs rest (s :: acc)

/-- `cwd` components for a relative path; absolute paths start at root.
`.` and `..` segments are resolved so that a relative traversal cannot
masquerade as a path under a prefix. -/
def joinPath (cwd : NormPath) (p : String) : NormPath :=
  let segs := p.splitOn "/" |>.filter (fun s => !s.isEmpty)
  if p.startsWith "/" then normSegs segs [] else normSegs segs cwd.reverse

/-- Union of single-path sets. -/
def pathSetOf (cwd : NormPath) : List String → PathSet
  | [] => .empty
  | s :: xs => .union (.single (joinPath cwd s)) (pathSetOf cwd xs)

theorem pathSetOf_mem (cwd : NormPath) (xs : List String) (s : String) (hm : s ∈ xs) :
    (pathSetOf cwd xs).Mem (joinPath cwd s) := by
  induction xs with
  | nil => cases hm
  | cons x xs ih =>
    rcases List.mem_cons.mp hm with rfl | h
    · exact Or.inl rfl
    · exact Or.inr (ih h)

/-- Union of path sets over a list of string lists. -/
def pathsOfLists (cwd : NormPath) : List (List String) → PathSet
  | [] => .empty
  | xs :: rest => .union (pathSetOf cwd xs) (pathsOfLists cwd rest)

theorem pathsOfLists_mem (cwd : NormPath) (l : List (List String)) (xs : List String)
    (hl : xs ∈ l) (s : String) (hs : s ∈ xs) :
    (pathsOfLists cwd l).Mem (joinPath cwd s) := by
  induction l with
  | nil => cases hl
  | cons y ys ih =>
    rcases List.mem_cons.mp hl with rfl | hy
    · exact Or.inl (pathSetOf_mem cwd xs s hs)
    · exact Or.inr (ih hy)

/-- Union over a list of pairs of paths (for flows). -/
def pairsOfLists (cwd : NormPath) (l : List (List String)) : List (NormPath × NormPath) :=
  l.flatMap fun xs =>
    l.flatMap fun ys =>
      xs.flatMap fun a => ys.map fun b => (joinPath cwd a, joinPath cwd b)

theorem pairsOfLists_mem (cwd : NormPath) (l : List (List String)) (xs ys : List String)
    (hx : xs ∈ l) (hy : ys ∈ l) (a b : String) (ha : a ∈ xs) (hb : b ∈ ys) :
    (joinPath cwd a, joinPath cwd b) ∈ pairsOfLists cwd l := by
  simp only [pairsOfLists, List.mem_flatMap, List.mem_map]
  refine ⟨xs, hx, ys, hy, a, ha, b, hb, rfl⟩

/-- Path set covering a concrete list of paths. -/
def PathSet.ofList : List NormPath → PathSet
  | [] => .empty
  | p :: rest => .union (.single p) (PathSet.ofList rest)

theorem PathSet.ofList_mem (l : List NormPath) (p : NormPath) (h : p ∈ l) :
    (PathSet.ofList l).Mem p := by
  induction l with
  | nil => cases h
  | cons x xs ih =>
    rcases List.mem_cons.mp h with rfl | h'
    · exact Or.inl rfl
    · exact Or.inr (ih h')

/-- Flow pairs from each taint source in `srcs` to destination `dst`. -/
def flowsTo (srcs : List NormPath) (dst : NormPath) : List (NormPath × NormPath) :=
  srcs.map (fun s => (s, dst))

theorem flowsTo_mem (srcs : List NormPath) (dst s : NormPath) (h : s ∈ srcs) :
    (s, dst) ∈ flowsTo srcs dst := by
  simp [flowsTo, h]

/-- Network flow pairs from each taint source to each host. -/
def flowsToHost (srcs : List NormPath) (hosts : List String) : List (NormPath × String) :=
  srcs.flatMap fun s => hosts.map fun h => (s, h)

theorem flowsToHost_mem (srcs : List NormPath) (hosts : List String) (s : NormPath)
    (h : String) (hs : s ∈ srcs) (hh : h ∈ hosts) :
    (s, h) ∈ flowsToHost srcs hosts := by
  simp only [flowsToHost, List.mem_flatMap, List.mem_map]
  exact ⟨s, hs, h, hh, rfl⟩

/-- Summary of a single observed event. A directory read covers the
directory and every descendant, so its summary is `.under`, not
`.single`: a policy that allows only one file in the directory
does not allow the whole expansion. -/
def ofEvent : OsEvent → EffectSummary
  | .readDir p => { reads := .under p }
  | .read p => { reads := .single p }
  | .write p => { writes := .single p }
  | .delete p => { deletes := .single p }
  | .net h => { net := [h] }
  | .exec x => { execs := [x] }
  | .flow a b => { taintFlows := [(a, b)] }
  | .netFlow a h => { taintNet := [(a, h)] }

/-- Join over a list of event summaries. -/
def ofEvents (τ : List OsEvent) : EffectSummary :=
  τ.foldr (fun ev acc => (ofEvent ev).join acc) {}

end Verish
