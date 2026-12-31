# Benchmark results

2026-12-31 UTC on Linux 6.8.0-124-generic x86_64, Python 3.13.5,
bubblewrap 0.12.0, strace 6.13.
See the [method](benchmarks.md) and [corpus provenance](../benchmarks/traces/README.md).

CLI SHA-256 `3b1483ea7797bb44729fcdaa8ea382dae8fb8e26f90b24faaca45909aa728056`

## Replay

Analyzed 1,614 input-policy pairs.

**Proof coverage unavailable.** No checker was installed. The CLI returned
OPAQUE for every input. The table separates frontend refusals from
requests that reached the missing checker. Proof and violation counts
are unavailable for all three policies.

| Policy | Category | Inputs | Frontend OPAQUE | Missing checker |
| --- | --- | ---: | ---: | ---: |
| readonly | sh | 372 | 157 | 215 |
| readonly | py | 119 | 81 | 38 |
| readonly | mixed | 47 | 20 | 27 |
| workspace-write | sh | 372 | 157 | 215 |
| workspace-write | py | 119 | 81 | 38 |
| workspace-write | mixed | 47 | 20 | 27 |
| no-net-no-secrets | sh | 372 | 157 | 215 |
| no-net-no-secrets | py | 119 | 81 | 38 |
| no-net-no-secrets | mixed | 47 | 20 | 27 |

## Most frequent OPAQUE reasons

Up to ten exact reasons across all policies (774 decisions).
Each input contributes once per policy. Missing checker errors are excluded.

| Reason | Count |
| --- | ---: |
| unsupported git subcommand or flags | 171 |
| unsupported command | 120 |
| unsupported awk program or flags | 90 |
| unsupported Python expression | 75 |
| unsupported Python method | 57 |
| embedded Python: unsupported module | 45 |
| unsupported module | 39 |
| expected simple Python name | 33 |
| unsupported expansion | 30 |
| expected inline Python | 27 |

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
| native | 2.033 | 2.851 |
| bwrap | 6.755 | 10.426 |
| strace | 8.456 | 12.429 |

Successful `verish run` latency is unavailable. A separate missing-checker
refusal took 2.386 ms at p50 and 3.578 ms at p95.
That measurement includes no workload execution.
