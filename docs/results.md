# Benchmark results

2026-12-31 UTC on Linux 6.8.0-124-generic x86_64, Python 3.13.5,
bubblewrap 0.12.0, strace 6.13.
See the [method](benchmarks.md) and [corpus provenance](../benchmarks/traces/README.md).

CLI SHA-256 `c1fb8a39f4bec2966aa57a9f782fa3ecc95137d062ca5464a46aecec79c084c2`

## Replay

Analyzed 3,132 input-policy pairs.

**Proof coverage unavailable.** No checker was installed. The CLI returned
OPAQUE for every input. The table separates frontend refusals from
requests that reached the missing checker. Proof and violation counts
are unavailable for all three policies.

| Policy | Category | Inputs | Frontend OPAQUE | Missing checker |
| --- | --- | ---: | ---: | ---: |
| readonly | sh | 654 | 214 | 440 |
| readonly | py | 253 | 63 | 190 |
| readonly | mixed | 137 | 91 | 46 |
| workspace-write | sh | 654 | 214 | 440 |
| workspace-write | py | 253 | 63 | 190 |
| workspace-write | mixed | 137 | 91 | 46 |
| no-net-no-secrets | sh | 654 | 214 | 440 |
| no-net-no-secrets | py | 253 | 63 | 190 |
| no-net-no-secrets | mixed | 137 | 91 | 46 |

## Most frequent OPAQUE reasons

Up to ten exact reasons across all policies (1104 decisions).
Each input contributes once per policy. Missing checker errors are excluded.

| Reason | Count |
| --- | ---: |
| unsupported command | 309 |
| embedded Python: unsupported Python call | 153 |
| unsupported awk program or flags | 114 |
| unsupported git subcommand or flags | 81 |
| unsupported sed script or flags | 48 |
| unsupported data source | 48 |
| embedded Python: unsupported module | 48 |
| embedded Python: unsupported Python expression | 42 |
| unsupported module | 39 |
| unsupported expansion | 33 |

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
| native | 1.834 | 2.388 |
| bwrap | 5.182 | 7.297 |
| strace | 7.203 | 10.077 |

Successful `verish run` latency is unavailable. A separate missing-checker
refusal took 1.906 ms at p50 and 2.679 ms at p95.
That measurement includes no workload execution.
