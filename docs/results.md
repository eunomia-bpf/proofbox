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

CLI SHA-256 `b778044e74f388f3fe9e7dd733fe840212076594823f695270ff1774c4b2e2a3`

## JSON projections

The [release at d7680f4](../benchmarks/measurements/2026-12-31-projections.json)
used the same lockfile, traces and policies as the
[text and JSON baseline](../benchmarks/measurements/2026-12-31-python.json).
It parsed **73 of 119 Python inputs** per policy, up from 69. The four
additions are rows 50, 53, 59 and 61 of [the Python corpus](../benchmarks/traces/py.jsonl).
They list keys, select target names, decode JSON lines and indent output.
One directory query stayed opaque with a more specific diagnostic.
All other reports matched the baseline.

The frontend parsed 384 of 538 inputs per policy. Across the three
policies, 462 requests stopped in the frontend and 1,152 reached the
missing checker. All 1,614 verdicts were OPAQUE. All 34 benign refusal
observations passed. Median echo launch times were 2.038 ms native,
8.010 ms under bubblewrap and 7.438 ms under strace. Proof coverage
and successful checked execution latency remain unmeasured.

## Baseline replay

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

### Git metadata queries

An [isolated replay at 0719c58](../benchmarks/measurements/2026-12-31-git.json)
used the same lockfile, inputs and policies as the
[text and JSON baseline](../benchmarks/measurements/2026-12-31-python.json).
The frontend parsed **287 of 372 shell inputs** per policy, up from 282.
The five additions count commits, list tree paths, summarize index modes,
count Markdown files in the index and report the Git version. One more
pipeline passed the Git parser but remained opaque at `xargs`. All other
reports matched the baseline.

Across all categories, 385 of 538 inputs per policy reached the checker
boundary. The checker was absent, so all 1,614 decisions were OPAQUE.
All 34 benign refusal observations passed. Median echo launch times were
1.829 ms native, 5.044 ms under bubblewrap and 6.799 ms under strace.
Proof coverage and successful checked execution latency remain unmeasured.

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
| native | 1.795 | 1.983 |
| bwrap | 4.961 | 6.418 |
| strace | 6.396 | 8.011 |

Successful `verish run` latency is unavailable. A separate missing-checker
refusal took 1.870 ms at p50 and 2.534 ms at p95.
That measurement includes no workload execution.

## Python data reductions

The [release run at 693c886](../benchmarks/measurements/2026-12-31-reductions.json)
compares data reductions with the
[text and JSON baseline](../benchmarks/measurements/2026-12-31-python.json).
Both builds used the same dependency lockfile, 538 inputs and three
policies. This comparison isolates the change to data reductions.

The frontend parsed 75 of 119 Python inputs per policy, up from 69.
The six additions compute a JSON length total, a median, a standard
deviation, a longest line, a numeric sort and a sum. One recursive
directory query stayed opaque with a different diagnostic. Every
shell and mixed report matched the baseline.

Across all three policies the frontend rejected 456 inputs and sent
1,158 to the checker boundary. The checker was absent, so all 1,614
returned OPAQUE. All 34 benign refusal observations passed. Median
launch times were 1.538 ms for native echo, 6.852 ms for bubblewrap
and 6.769 ms for strace. Proof coverage and successful checked
execution latency remain unmeasured.
