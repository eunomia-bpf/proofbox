# Repository reporting traces

The corpus contains 1,044 distinct inputs from two local reporting runs
on Linux on 2026-12-31. Both runs used this project. The records describe
the work we ran to collect reports and cannot estimate command frequency
across projects or users.

| File | First run at `d35e2f7` | Second run at `f16885b` | Total |
| --- | ---: | ---: | ---: |
| sh.jsonl | 372 | 282 | 654 |
| py.jsonl | 119 | 134 | 253 |
| mixed.jsonl | 47 | 90 | 137 |
| All | 538 | 506 | 1,044 |

The first run remains the byte-for-byte prefix of each file. For example,
`head -n 372 benchmarks/traces/repo/sh.jsonl | sha256sum` gives the shell digest
in the [original report comparison](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-reports.json).
The second run starts at lines 373, 120 and 48 respectively.

## First run

The workload covered Git history and diffs, source search, documentation,
dependencies, builds and artifact summaries. Python reports read text,
TOML, JSON, CSV and TSV, computed statistics and wrote summaries. There
were 525 distinct successful invocations in the reporting pass, plus
12 ripgrep searches and one offline release build. The run used Git 2.55.0,
ripgrep 16.0.0 and Cargo 1.98.1. It included per-file reports over ten
Rust files and thirteen Markdown files. For example, ten mixed records
append line and byte counts to the same TSV.

## Second run

We built the release CLI offline and ran an inventory as an ordinary
user with an empty `out/` directory. The inputs below appear in the same
order within each file. Each count is the number of distinct new inputs
in that phase.

| Reports | Shell | Python | Mixed |
| --- | ---: | ---: | ---: |
| Changes since `d02beb2`, file sizes and history | 48 | 4 | 7 |
| Rust functions, types, imports and module sizes | 52 | 20 | 19 |
| Python syntax trees, imports, unit tests and help text | 23 | 22 | 11 |
| Markdown headings, links, code fences and tables | 38 | 16 | 14 |
| Twelve measurement files, refusal counts and launch samples | 42 | 48 | 25 |
| Lengths, languages and examples from the first 538 inputs | 27 | 15 | 9 |
| CLI help, policy comparisons and emitted JSON trees | 38 | 6 | 3 |
| Markdown and JSON inventory, compressed output comparison | 14 | 3 | 2 |

For example, the measurement phase used jq 1.7 to extract per-category
counts to CSV, Python to sum columns and shell pipelines to rank revisions.
It repeated seven queries for each of the twelve snapshots. The CLI phase
compared the same program tree under three policies with `check --emit-ir`.
The capture retained all 506 new invocations, including commands outside
the supported grammar. Each exited successfully with pipeline failure
propagation enabled in Bash. No checker was needed to collect the inputs.

## Export and replay

The collection driver supplied shell source to Bash 5.2.37 and Python
source to Python 3.13.5 on stdin. It recorded exit status and output
separately. Only the language and source are exported, using project-relative
paths. No output, host paths, timestamps, identity or environment values
are needed. Exact repeated inputs are counted once per language. Shell
calls to Python modules and script files stay in the shell category.
Inline Python uses shell syntax and is replayed with kind `sh`.

Some commands consumed earlier reports during collection. The
[benchmark](../../../docs/benchmarks.md) analyzes each record independently
without running it or recreating those reports.
