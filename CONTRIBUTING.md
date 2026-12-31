# Contributing to verish

Start with a minimal input, its policy, and the expected decision. For a
language change, show the emitted IR, the effects a checker must account for,
and a nearby unsupported case. Explain separately whether the executor can
run it. Add regression coverage for rejection before observable effects.

Use a focused feature branch and the pull request template. Quote the public
requirement or give concrete failure evidence. Reviewers need the commands
run, toolchain versions, and any gaps in verification or measurement. Report
sensitive findings through [the security process](SECURITY.md).

## Local checks

```sh
cargo fmt --all -- --check
cargo clippy --workspace --all-targets -- -D warnings
cargo clippy --workspace --release -- -D warnings
cargo test --workspace
python3 .github/scripts/check_rust_style.py --self-test
python3 tests/checks/check_lines.py
```

See the [reproduction guide](docs/reproducibility.md) for the proof build.
The workspace denies unsafe code and unchecked unwraps. Use explicit errors
at input and process boundaries. Keep generated build products out of Git.

Changes to policy semantics, trusted dependencies, or the JSON interface
should describe the assumptions they add and update the relevant documents.
Use the same workload and build options when reporting performance changes.
