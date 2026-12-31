# Benchmark results

2026-12-31 UTC on Linux 6.8.0-124-generic x86_64, Python 3.13.5,
bubblewrap 0.12.0, strace 6.13.
See the [method](benchmarks.md) and [corpus provenance](../benchmarks/traces/README.md).

CLI SHA-256 `43222c29ca9fc71aa40a7b04a777eb2ef2a70812230bf9e5a9ca9d9437dcf8a9`

## Replay

Analyzed 1,614 input-policy pairs.

**Proof coverage unavailable.** No checker was installed. The CLI returned
OPAQUE for every input. The table separates frontend refusals from
requests that reached the missing checker. Proof and violation counts
are unavailable for all three policies.

| Policy | Category | Inputs | Frontend OPAQUE | Missing checker |
| --- | --- | ---: | ---: | ---: |
| readonly | sh | 372 | 90 | 282 |
| readonly | py | 119 | 81 | 38 |
| readonly | mixed | 47 | 20 | 27 |
| workspace-write | sh | 372 | 90 | 282 |
| workspace-write | py | 119 | 81 | 38 |
| workspace-write | mixed | 47 | 20 | 27 |
| no-net-no-secrets | sh | 372 | 90 | 282 |
| no-net-no-secrets | py | 119 | 81 | 38 |
| no-net-no-secrets | mixed | 47 | 20 | 27 |

## Most frequent OPAQUE reasons

Up to ten exact reasons across all policies (573 decisions).
Each input contributes once per policy. Missing checker errors are excluded.

| Reason | Count |
| --- | ---: |
| unsupported command | 120 |
| unsupported Python expression | 75 |
| unsupported Python method | 57 |
| unsupported git subcommand or flags | 45 |
| embedded Python: unsupported module | 45 |
| unsupported module | 39 |
| expected simple Python name | 33 |
| unsupported expansion | 30 |
| expected inline Python | 27 |
| unsupported Python call | 21 |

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
| native | 1.835 | 2.097 |
| bwrap | 5.289 | 6.930 |
| strace | 7.149 | 8.510 |

Successful `verish run` latency is unavailable. A separate missing-checker
refusal took 1.996 ms at p50 and 3.468 ms at p95.
That measurement includes no workload execution.
