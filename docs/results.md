# Benchmark results

2026-12-31 UTC on Linux 6.8.0-124-generic x86_64, Python 3.13.5,
bubblewrap 0.12.0, strace 6.13.
See the [method](benchmarks.md) and [corpus provenance](../benchmarks/traces/README.md).

CLI SHA-256 `b778044e74f388f3fe9e7dd733fe840212076594823f695270ff1774c4b2e2a3`

## Replay

Analyzed 1,614 input-policy pairs.

**Proof coverage unavailable.** No checker was installed. The CLI returned
OPAQUE for every input. The table separates frontend refusals from
requests that reached the missing checker. Proof and violation counts
are unavailable for all three policies.

| Policy | Category | Inputs | Frontend OPAQUE | Missing checker |
| --- | --- | ---: | ---: | ---: |
| readonly | sh | 372 | 90 | 282 |
| readonly | py | 119 | 38 | 81 |
| readonly | mixed | 47 | 18 | 29 |
| workspace-write | sh | 372 | 90 | 282 |
| workspace-write | py | 119 | 38 | 81 |
| workspace-write | mixed | 47 | 18 | 29 |
| no-net-no-secrets | sh | 372 | 90 | 282 |
| no-net-no-secrets | py | 119 | 38 | 81 |
| no-net-no-secrets | mixed | 47 | 18 | 29 |

## Most frequent OPAQUE reasons

Up to ten exact reasons across all policies (438 decisions).
Each input contributes once per policy. Missing checker errors are excluded.

| Reason | Count |
| --- | ---: |
| unsupported command | 120 |
| unsupported git subcommand or flags | 45 |
| embedded Python: unsupported module | 45 |
| unsupported module | 39 |
| unsupported expansion | 30 |
| expected inline Python | 27 |
| unsupported Python expression | 24 |
| unsupported Python call | 18 |
| unsupported awk program or flags | 15 |
| unsupported sed script or flags | 15 |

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
| native | 1.795 | 1.983 |
| bwrap | 4.961 | 6.418 |
| strace | 6.396 | 8.011 |

Successful `verish run` latency is unavailable. A separate missing-checker
refusal took 1.870 ms at p50 and 2.534 ms at p95.
That measurement includes no workload execution.
