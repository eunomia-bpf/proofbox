# Reproducing a check

Use Linux with `openat2` available, Rust stable with rustfmt and Clippy,
Python 3.11 or later for the repository checks, and the system binaries in
[architecture](architecture.md). Record the commit, dependency resolution,
toolchain versions and host configuration with any measurement.

```sh
git rev-parse HEAD
uname -smr
rustc -Vv
cargo -V
python3 --version
cargo build
cargo tree --locked
cargo test --workspace
```

The root layout excludes a tracked Cargo lockfile. Preserve the resolved
lockfile with a measurement if exact dependency versions are needed.

## Lean checker

For a checkout that includes the Lean package, use elan with the toolchain
declared in `verification/lean-toolchain`. Run the following from the root
after reviewing the source and dependencies.

```sh
python3 tests/checks/check_proofs.py verification
checker="$PWD/verification/.lake/build/bin/proofbox-check"
test -x "$checker"
```

## Single input and replay

The example assumes the trusted checker above has been built. Each record
in a replay is a JSON object with a `kind` of `sh` or `py` and a `source`
string. Each valid record gets one report in input order.

```sh
sample=$(mktemp -d)
printf 'read_allow = ["."]\n' > "$sample/policy.toml"
printf '%s\n' '{"kind":"sh","source":"echo ready"}' \
  '{"kind":"py","source":"print(1)"}' > "$sample/records.jsonl"
target/debug/proofbox check --policy "$sample/policy.toml" --checker "$checker" -c 'echo ready'
target/debug/proofbox replay --policy "$sample/policy.toml" --checker "$checker" "$sample/records.jsonl"
```

`check` and `replay` return 0 for all proved reports and 2 for any other
verdict. Invalid inputs such as malformed records or policy errors produce
a command error. `check --emit-ir` stops before the checker and returns 0
when it prints a request, including one containing opaque syntax. `run`
reports refusals on stderr and forwards a completed pipeline's final status.

Use `replay --strict` for measurement with a working checker. On a checker
transport or protocol error the CLI reports the record number and exits
with status 1. Earlier reports may already be on stdout. Discard partial
batches when computing coverage. See the [benchmark method](benchmarks.md).
