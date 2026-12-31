# Results

The Rust integration suite exercises the CLI and a test-only checker
protocol fixture. It includes direct native pipeline execution, isolated
Python output, rejected checker responses, policy loading, path guards and
analysis-only replay. Run `cargo test --test cli` to reproduce these checks.

| Measurement | Status |
| --- | --- |
| Real checker decisions by workload and policy | Pending checker integration and corpus replay |
| Most frequent opaque reasons | Pending corpus replay |
| Rejection rate and observed effects | Pending dedicated rejection suite |
| Wall-clock latency against native execution, bwrap and strace | Pending comparable host runs |

No coverage or performance percentages have been inferred from fixture
responses. See the [measurement protocol](benchmarks.md).
