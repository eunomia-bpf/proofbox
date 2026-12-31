# Benchmark results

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

### TOML and text search reports

A [separate release run](../benchmarks/measurements/2026-12-31-manifests.json)
at `25ed73f` used the same lockfile, corpus and policies as the
[text and JSON baseline](../benchmarks/measurements/2026-12-31-python.json).
Per policy, the frontend parsed 75 of 119 Python inputs, up from 69.
The six additions were three TOML reports and three literal pattern
searches. Two other Python inputs still failed on the set comprehension
and recursive path search inside `sorted`. Only their refusal reasons
changed. Shell and mixed reports matched the baseline exactly.

Across three policies, the frontend rejected 456 requests and the
other 1,158 reached the missing checker. All 1,614 returned OPAQUE.
All 34 benign refusal observations passed. Median echo launch times
were 1.796 ms native, 4.777 ms under bubblewrap and 6.908 ms under
strace. Successful checked execution remains unmeasured.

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
