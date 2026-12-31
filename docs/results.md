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

## Refusal observations

**34/34 (100.00%)** benign inputs were refused as expected.
No workload process started, stdout was empty and the test directory
snapshot was unchanged in each case.
The positive process control used direct echo.
Only unsupported syntax was measured. Cases requiring a successful
checked run were skipped. The separate protocol fixture is excluded.

## CSV and TSV replay

The [release measurement at 48e7f86](../benchmarks/measurements/2026-12-31-csv.json)
uses the same lockfile, traces and policies as the reference build above.
The frontend parsed **384 of 538 inputs per policy**, up from 380. It
accepted 72 of 119 Python scripts, 30 of 47 mixed commands and 282 of
372 shell commands. The only changes were Python rows 88–90 and mixed
row 39. These reports collect rows, sum a field, select a maximum or
display the first record.

All 1,614 decisions were OPAQUE. The frontend refused 462 pairs and
1,152 reached the missing checker. The 34 benign refusals passed with
two updated cases covering an aliased import and a multi-character
delimiter. No proof coverage or checked execution time was available.
Median launch times were 1.822 ms for direct echo, 5.134 ms with
bubblewrap and 7.260 ms with strace.

## Wall-clock latency of the reference build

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
