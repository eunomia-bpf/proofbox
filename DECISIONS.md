# Design decisions

See [docs/REQUIREMENTS_ALLOWLIST.md](docs/REQUIREMENTS_ALLOWLIST.md) for the explicit allowlist and verbatim record of project requirements.

## 2026-12-31 — Check the plan before executing it

The parser produces a typed program. The checker receives that program and
the resolved policy in one versioned request. Only an affirmative, complete
report for this invocation can reach the executor. Replaying a report cannot
authorize a later invocation. This costs a checker process per request and
avoids storing reusable approvals.

## 2026-12-31 — Keep native execution explicit

The executor compiles a small subset to direct process calls. It builds the
entire pipeline before opening outputs. Programs outside that subset can
still be analyzed. The operating system supplies path resolution through
`openat2`, with files passed as standard streams. This avoids a second lookup
of the user's pathname by an external utility.

## 2026-12-31 — Separate external contracts from C proofs

System utilities depend on explicit effect specifications and trusted
installations. Only C utilities maintained in this project are candidates
for source-level verification with klean. Changes to either boundary need
evidence for the exact invocation and version being covered.
