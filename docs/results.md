# Benchmark results

## Shell line reports

The [range run](../benchmarks/measurements/2026-12-31-ranges.json) at
`1d9e13d` used the same release settings, lockfile, inputs and policies
as the [text and JSON run](../benchmarks/measurements/2026-12-31-python.json).
Each run analyzed the same 538 inputs under three policies.

| Per policy | Text and JSON | With line reports |
| --- | ---: | ---: |
| Shell inputs parsed | 282 / 372 | 290 / 372 |
| Total inputs parsed | 380 / 538 | 388 / 538 |
| Frontend refusals | 158 | 150 |

The eight additions were two numeric ranges, two pattern ranges and a
prefix replacement in sed, plus two ranges and a field print in awk.
Every other report matched across all three policies. Both runs lacked
a checker, so all 1,614 decisions in each run were OPAQUE.

All 34 benign refusal observations passed with the updated sed case.
Median launch times were 1.765 ms for native echo, 4.700 ms for
bubblewrap and 6.908 ms for strace. Checked execution remains unmeasured.

## Python reporting baseline

2026-12-31 UTC on Linux 6.8.0-124-generic x86_64, Python 3.13.5,
bubblewrap 0.12.0, strace 6.13.
See the [method](benchmarks.md) and [corpus provenance](../benchmarks/traces/README.md).

CLI SHA-256 `d2de16ac560bc6989136af9b277fb9768367246ab20c33a5a4ecd2847129031c`

## Replay

Analyzed 1,614 input-policy pairs.

**Proof coverage unavailable.** No checker was installed. The CLI returned
OPAQUE for every input. The table separates frontend refusals from
requests that reached the missing checker. Proof and violation counts
are unavailable for all three policies.

| Policy | Category | Inputs | Frontend OPAQUE | Missing checker |
| --- | --- | ---: | ---: | ---: |
| readonly | sh | 372 | 90 | 282 |
| readonly | py | 119 | 50 | 69 |
| readonly | mixed | 47 | 18 | 29 |
| workspace-write | sh | 372 | 90 | 282 |
| workspace-write | py | 119 | 50 | 69 |
| workspace-write | mixed | 47 | 18 | 29 |
| no-net-no-secrets | sh | 372 | 90 | 282 |
| no-net-no-secrets | py | 119 | 50 | 69 |
| no-net-no-secrets | mixed | 47 | 18 | 29 |

## Most frequent OPAQUE reasons

Up to ten exact reasons across all policies (474 decisions).
Each input contributes once per policy. Missing checker errors are excluded.

| Reason | Count |
| --- | ---: |
| unsupported command | 120 |
| unsupported Python call | 54 |
| unsupported git subcommand or flags | 45 |
| embedded Python: unsupported module | 45 |
| unsupported module | 39 |
| unsupported expansion | 30 |
| expected inline Python | 27 |
| unsupported Python expression | 24 |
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
| native | 1.768 | 2.283 |
| bwrap | 4.769 | 6.919 |
| strace | 6.815 | 8.183 |

Successful `verish run` latency is unavailable. A separate missing-checker
refusal took 1.823 ms at p50 and 2.657 ms at p95.
That measurement includes no workload execution.
