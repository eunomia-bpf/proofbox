# Benchmark results

2026-12-31 UTC on Linux 6.8.0-124-generic x86_64, Python 3.13.5,
bubblewrap 0.12.0, strace 6.13.
See the [method](benchmarks.md) and [corpus provenance](../benchmarks/traces/README.md).

CLI SHA-256 `c1fb8a39f4bec2966aa57a9f782fa3ecc95137d062ca5464a46aecec79c084c2`

## Replay

Analyzed 1,614 input-policy pairs.

**Proof coverage unavailable.** No checker was installed. The CLI returned
OPAQUE for every input. The table separates frontend refusals from
requests that reached the missing checker. Proof and violation counts
are unavailable for all three policies.

| Policy | Category | Inputs | Frontend OPAQUE | Missing checker |
| --- | --- | ---: | ---: | ---: |
| readonly | sh | 372 | 71 | 301 |
| readonly | py | 119 | 19 | 100 |
| readonly | mixed | 47 | 17 | 30 |
| workspace-write | sh | 372 | 71 | 301 |
| workspace-write | py | 119 | 19 | 100 |
| workspace-write | mixed | 47 | 17 | 30 |
| no-net-no-secrets | sh | 372 | 71 | 301 |
| no-net-no-secrets | py | 119 | 19 | 100 |
| no-net-no-secrets | mixed | 47 | 17 | 30 |

## Most frequent OPAQUE reasons

Up to ten exact reasons across all policies (321 decisions).
Each input contributes once per policy. Missing checker errors are excluded.

| Reason | Count |
| --- | ---: |
| unsupported command | 123 |
| embedded Python: unsupported module | 42 |
| unsupported expansion | 30 |
| unsupported git subcommand or flags | 27 |
| unsupported shell metacharacter | 12 |
| unsupported Python statement | 12 |
| unsupported python3 arguments | 9 |
| unsupported Python expression | 9 |
| unsupported path method | 9 |
| unsupported awk program or flags | 6 |

## Refusal observations

**34/34 (100.00%)** benign inputs were refused as expected.
No workload process started, stdout was empty and the test directory
snapshot was unchanged in each case.
The positive process control used direct echo.
Only unsupported syntax was measured. Cases requiring a successful
checked run were skipped. The separate protocol fixture is excluded.

## Wall-clock latency

5 warmups and 50 measured launches per available command.
Successful executions printed the same line. Times include process startup.

| Execution | p50 (ms) | p95 (ms) |
| --- | ---: | ---: |
| native | 1.822 | 2.123 |
| bwrap | 4.649 | 6.200 |
| strace | 6.863 | 8.632 |

Successful `verish run` latency is unavailable. A separate missing-checker
refusal took 1.822 ms at p50 and 2.401 ms at p95.
That measurement includes no workload execution.
