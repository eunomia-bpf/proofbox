# Verification boundary

The intended Lean 4 result is about effects of programs in the JSON
language. A useful soundness claim relates all executions described by
the language semantics to the computed effect summary and the policy.
For a given revision, review the actual theorem statements, hypotheses
and executable decoder in `verification/` before relying on that claim.

## What to inspect

- Which shell and Python nodes have semantics and coverage in the checker?
- How are redirects, variable values, pipeline flows and secret labels
  propagated across the shell and Python boundary?
- Does the executable use the same policy decision as the theorems?
- Which assumptions are imported, and what does the compile-time audit
  establish for the entry points used by the executable?

Build the package and checker using the [reproduction steps](reproducibility.md).
The Rust protocol tests use a fixture to exercise input, responses and process
handling. They establish no Lean theorem. A checkout without the proof
package supports IR inspection, and `run` still requires the trusted binary.

## External tools and project C code

External programs rely on tool-specific contracts for the exact binary,
flags, operands, environment and streams. Source verification with klean
is scoped to C utilities developed under `tools/`. The current Rust
frontend has no `c_tool` execution path. A source-level result for one
utility does not transfer to the host's tool suite.

The Rust parsers, correspondence between source and IR, native lowering,
and operating system remain in the [trusted base](trustbase.md).
