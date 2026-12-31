import Cfilter.FilterProof

/-!
Negative selftest for `cfilter-axioms`: a custom axiom and a `sorry`-backed
theorem that the gate must reject.  Excluded from `Cfilter.lean`.
-/
namespace Cfilter.Selftest

axiom selftestAxiom : True

theorem selftestSorry : True := by
  sorry

end Cfilter.Selftest
