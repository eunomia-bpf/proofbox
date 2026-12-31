# Benchmark results

2026-12-31 UTC on Linux 6.8.0-124-generic x86_64, Python 3.13.5,
bubblewrap 0.12.0, strace 6.13.

## JSON formatter replay

The [release at 9230e09](../benchmarks/measurements/2026-12-31-json-tool.json)
used the same lockfile, inputs and policies as the
[text and JSON baseline](../benchmarks/measurements/2026-12-31-python.json).
Adding `python3 -m json.tool FILE` raised the number of shell inputs
parsed per policy from 282 to **288 of 372**. All six new requests retained
the input file, stdout dependency and output redirect. Three other Python
invocations stayed opaque with a more general argument diagnostic.
Every other report matched the baseline.

In this isolated run, 386 of 538 inputs per policy reached the checker
boundary. The checker was absent, so all 1,614 verdicts were OPAQUE.
All 34 benign refusal observations passed. Median echo launch times were
1.744 ms native, 4.842 ms under bubblewrap and 6.623 ms under strace.
Proof coverage and successful checked execution latency remain unmeasured.

## Baseline build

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
