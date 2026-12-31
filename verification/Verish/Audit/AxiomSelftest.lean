import Verish.Core.PolicyCheck

/-!
# Negative axiom selftest

This module intentionally contains a `sorry`-backed theorem and a user-declared
axiom so `verish-axioms --expect-violation Verish.Audit.AxiomSelftest` can
assert the gate rejects it.  It is excluded from `Verish.lean`.
-/
namespace Verish.Audit

/-- A custom axiom that the gate must reject. -/
axiom selftestAxiom : True

/-- A `sorry`-backed theorem that the gate must reject. -/
theorem selftestSorry : True := by
  sorry

end Verish.Audit
