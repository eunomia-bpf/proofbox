# proofbox

proofbox checks what a Bash or Python program may read, write or disclose
under a policy. The Rust frontend sends a structured request to a Lean 4
checker. A small subset of approved programs can run as native Linux
processes with the caller's permissions.

**Experimental.** Unsupported operations fail closed. A successful check
applies to the supported program representation under the
[trust assumptions](docs/trustbase.md). Native execution inherits the
caller's environment and provides no sandbox.

## Quickstart

Use Linux with stable Rust, Python 3.11+ and elan. From the repository
root, build the CLI and the checker pinned in `verification/lean-toolchain`.

```sh
cargo build
python3 tests/checks/check_proofs.py verification
cli="${CARGO_TARGET_DIR:-target}/debug/proofbox"
checker="$PWD/verification/.lake/build/bin/proofbox-check"
policy=benchmarks/policies/readonly.yaml

"$cli" check --policy "$policy" --checker "$checker" -c 'echo ready'
"$cli" check --policy "$policy" --checker "$checker" --lang py -c 'print("ready")'
```

Each command prints a JSON report. To inspect the frontend request alone,
use `check --emit-ir`. Treat the output as sensitive if the input is private.
For batch analysis, `replay --strict` reads JSON Lines without executing the
recorded commands.

On a trusted host, try a single native command.

```sh
"$cli" run --policy "$policy" --checker "$checker" -c 'echo ready'
```

Expect `ready` when startup checks pass. Only `run` submits a live
environment snapshot and requires a supported native plan. For example,
a writable search directory or an executable Git client hook can cause a
refusal even when the static result was `PROVED`. See the
[startup checks](docs/verification.md#startup-injection) before running
anything beyond this example.

## Evidence

The [repository benchmark](docs/benchmarks.md) covers 1,044 inputs under
three policies. In the [December 2026 results](docs/results.md), the
checker proved 861 inputs under each write-enabled policy and 602 under
the read-only policy. These are static replay decisions. The separate
native controls exercise selected commands and refusals. Neither result
measures execution coverage for the [H2 2026 corpus](benchmarks/traces/2026h2/).

## Project guide

- [Supported syntax](docs/architecture.md), [policy](docs/policy.md) and [JSON interface](docs/ir-schema.md)
- [Proof scope](docs/verification.md), [threats](docs/threat-model.md) and [reproduction](docs/reproducibility.md)
- [Contributing](CONTRIBUTING.md), [development checks](AGENTS.md) and [decisions](DECISIONS.md)
- [Code of conduct](CODE_OF_CONDUCT.md) and [private security reporting](SECURITY.md)

Licensed under [Apache-2.0](LICENSE). See [NOTICE](NOTICE) for attribution.
