-- SPDX-License-Identifier: Apache-2.0
/-!
A straight-line fragment with unsigned 32-bit arguments, equality guards
and constant returns. The same terms drive evaluation and the source check.
The compiler, calling convention and rendering are trusted.
-/
namespace Cfilter

inductive Operand (n : Nat) where
  | arg (i : Fin n)
  | literal (k : UInt32)

inductive Body (n : Nat) where
  | ret (k : UInt32)
  | guardEq (lhs rhs : Operand n) (result : UInt32) (rest : Body n)

variable {n : Nat}

def Operand.read (args : Vector UInt32 n) : Operand n → UInt32
  | .arg i => args[i]
  | .literal k => k

def Body.eval (args : Vector UInt32 n) : Body n → UInt32
  | .ret k => k
  | .guardEq a b k rest => if a.read args = b.read args then k else rest.eval args

def matchBody : Body 2 := .guardEq (.arg 0) (.arg 1) 1 (.ret 0)

def keepBody : Body 3 :=
  .guardEq (.arg 0) (.literal 0) 0 (.guardEq (.arg 1) (.arg 2) 1 (.ret 0))

/-- Results are exactly the indicator of the mathematical predicate, including
    for arguments with their high bit set. There is no signed-range premise. -/
theorem match_spec (byte want : UInt32) :
    (matchBody.eval #v[byte, want]).toNat =
      if byte.toNat = want.toNat then 1 else 0 := by
  change (if byte = want then (1 : UInt32) else 0).toNat = _
  by_cases h : byte = want <;> simp [UInt32.toNat_inj, h]

theorem keep_spec (len byte want : UInt32) :
    (keepBody.eval #v[len, byte, want]).toNat =
      if len.toNat ≠ 0 ∧ byte.toNat = want.toNat then 1 else 0 := by
  change (if len = 0 then (0 : UInt32) else if byte = want then 1 else 0).toNat = _
  have hz : len.toNat = 0 ↔ len = 0 := UInt32.toNat_inj (b := 0)
  by_cases h : len = 0 <;> by_cases e : byte = want <;> simp [hz, h, e, UInt32.toNat_inj]

end Cfilter
