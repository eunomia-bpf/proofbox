# Benchmark results

2026-12-31 UTC on Linux 6.8.0-124-generic x86_64, Python 3.13.5,
bubblewrap 0.12.0, strace 6.13.
See the [method](benchmarks.md) and [corpus provenance](../benchmarks/traces/README.md).

Replay and refusal observations used the Rust 1.98.1 release build
at `a112ebb` as an unprivileged user.

CLI SHA-256 `652547e4b629dcb4d08425d70272824a611e5fbca50e485d0f8a5a382b52921b`

## Replay

The frontend parsed **861 of 1,044** inputs per policy. The
[earlier inventory](benchmarks.md#expanded-corpus) parsed 676. The 185
additional inputs comprise 61 shell, 55 Python and 69 mixed reports.
Across all 3,132 input-policy pairs, 549 stopped in the frontend and
2,583 needed the checker.

The base `431ebe7` parsed 857 inputs per policy. Four more reports now
reach the checker. They print the interpreter version in
[Python](../benchmarks/traces/py.jsonl#L84) or
[embedded Python](../benchmarks/traces/mixed.jsonl#L27), select the
[first five lines](../benchmarks/traces/py.jsonl#L102) of a file and
[compute deciles](../benchmarks/traces/py.jsonl#L143).

Of the 16 embedded reports previously refused per policy at `import sys`,
only the version query now parses. The other 15 read stdin and remain
opaque. Their diagnostics now identify unsupported expressions or calls
after the import. The remaining 3,075 responses matched the base byte
for byte.

**Proof coverage unavailable.** No checker was installed. The CLI returned
OPAQUE for every input. The table separates frontend refusals from
requests that reached the missing checker. Proof and violation counts
are unavailable for all three policies.

| Policy | Category | Inputs | Frontend OPAQUE | Missing checker |
| --- | --- | ---: | ---: | ---: |
| readonly | sh | 654 | 153 | 501 |
| readonly | py | 253 | 8 | 245 |
| readonly | mixed | 137 | 22 | 115 |
| workspace-write | sh | 654 | 153 | 501 |
| workspace-write | py | 253 | 8 | 245 |
| workspace-write | mixed | 137 | 22 | 115 |
| no-net-no-secrets | sh | 654 | 153 | 501 |
| no-net-no-secrets | py | 253 | 8 | 245 |
| no-net-no-secrets | mixed | 137 | 22 | 115 |

## Most frequent OPAQUE reasons

Up to ten exact reasons across all policies (549 decisions).
Each input contributes once per policy. Missing checker errors are excluded.

| Reason | Count |
| --- | ---: |
| unsupported command | 309 |
| unsupported git subcommand or flags | 51 |
| unsupported expansion | 33 |
| unsupported shell metacharacter | 30 |
| embedded Python: unsupported Python expression | 30 |
| unsupported python3 arguments | 18 |
| embedded Python: multiple imports | 15 |
| unsupported awk program or flags | 9 |
| unsupported find action | 6 |
| unsupported path method | 6 |

## Refusal observations

**34/34 (100.00%)** benign inputs were refused as expected.
No workload process started, stdout was empty and the test directory
snapshot was unchanged in each case.
The positive process control used direct echo.
Only unsupported syntax was measured. Cases requiring a successful
checked run were skipped. The separate protocol fixture is excluded.

## Awk field reports

In a separate replay, the unprivileged Rust 1.98.1 release build at
`54b535b` parsed 501 of 654 shell inputs per policy, up from 499 at
`29a1e42`. The two additional [shell inputs](../benchmarks/traces/sh.jsonl#L391-L392)
sum two fields and select paths by status. The number of refusals for
unsupported awk programs or flags fell from 15 to 9 across the three
policies. The three remaining inputs per policy use `-F`.

With 230 Python and 114 mixed inputs, the frontend parsed **845 of 1,044**
per policy. Apart from the six changed responses, all 3,126 others
matched the base run byte for byte.
The inputs, policies and dependency lockfile were unchanged. All 34
frontend refusal observations passed. The checker was unavailable, so
all 3,132 decisions remained OPAQUE. No launch timings were collected.

CLI SHA-256 `4bb7456cf95263f427b9025658c06ffeab145ed9c95329719bf5d1b0bf722e5a`

## Wall-clock latency

These samples come from the [earlier inventory run](../benchmarks/measurements/2026-12-31-inventory.json).
The frontend replay above did not repeat the launch measurements.

CLI SHA-256 `c1fb8a39f4bec2966aa57a9f782fa3ecc95137d062ca5464a46aecec79c084c2`

The run used 5 warmups and 50 measured launches per available command.
Successful executions printed the same line. Times include process startup.

| Execution | p50 (ms) | p95 (ms) |
| --- | ---: | ---: |
| native | 1.834 | 2.388 |
| bwrap | 5.182 | 7.297 |
| strace | 7.203 | 10.077 |

Successful `verish run` latency is unavailable. A separate missing-checker
refusal took 1.906 ms at p50 and 2.679 ms at p95.
That measurement includes no workload execution.
