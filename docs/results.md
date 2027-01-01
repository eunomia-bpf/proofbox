# Benchmark results

2026-12-31 UTC on Linux 6.8.0-124-generic x86_64, Python 3.13.5,
bubblewrap 0.12.0, strace 6.13.
See the [method](benchmarks.md) and [corpus provenance](../benchmarks/traces/repo/README.md).

CLI SHA-256 `652547e4b629dcb4d08425d70272824a611e5fbca50e485d0f8a5a382b52921b`

Checker SHA-256 `93ea172864128872ab8185120dd48119baeedf6e6697e348c57ed6b4f423b7eb`

## Checker controls

These analysis-only decisions are separate from corpus coverage.
OPAQUE indicates that the effect was left unresolved.

| Policy | Case | Verdict |
| --- | --- | --- |
| readable | echo | PROVED |
| readable | read | PROVED |
| readable | redirect | VIOLATION |
| readable | python | PROVED |
| readable | embedded | PROVED |
| no-access | read | VIOLATION |
| writable | redirect | PROVED |
| classified | python | VIOLATION |
| classified | embedded | VIOLATION |

## Replay

Analyzed 3,132 input-policy pairs.

Each percentage uses every record in its category under that policy.

| Policy | Category | Inputs | PROVED | VIOLATION | OPAQUE | PROVED % |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| readonly | sh | 654 | 348 | 153 | 153 | 53.21% |
| readonly | py | 253 | 238 | 7 | 8 | 94.07% |
| readonly | mixed | 137 | 16 | 99 | 22 | 11.68% |
| workspace-write | sh | 654 | 501 | 0 | 153 | 76.61% |
| workspace-write | py | 253 | 245 | 0 | 8 | 96.84% |
| workspace-write | mixed | 137 | 115 | 0 | 22 | 83.94% |
| no-net-no-secrets | sh | 654 | 501 | 0 | 153 | 76.61% |
| no-net-no-secrets | py | 253 | 245 | 0 | 8 | 96.84% |
| no-net-no-secrets | mixed | 137 | 115 | 0 | 22 | 83.94% |

Policy totals for every category together:

| Policy | Inputs | PROVED | VIOLATION | OPAQUE | PROVED % |
| --- | ---: | ---: | ---: | ---: | ---: |
| readonly | 1044 | 602 | 259 | 183 | 57.66% |
| workspace-write | 1044 | 861 | 0 | 183 | 82.47% |
| no-net-no-secrets | 1044 | 861 | 0 | 183 | 82.47% |

## Most frequent OPAQUE reasons

Up to ten exact reasons across all policies (549 decisions).
Each input contributes once per policy. Missing checker errors are excluded.

| Reason | Count |
| --- | ---: |
| unsupported command | 309 |
| unsupported git subcommand or flags | 51 |
| unsupported expansion | 33 |
| unsupported shell metacharacter | 30 |
| embedded Python: unsupported Python expression | 30 |
| unsupported python3 arguments | 18 |
| embedded Python: multiple imports | 15 |
| unsupported awk program or flags | 9 |
| unsupported find action | 6 |
| unsupported path method | 6 |

## Refusal observations

**40/40 (100.00%)** benign inputs were refused as expected.
No workload process started, stdout was empty and the test directory
snapshot was unchanged in each case.
The positive process control used the measured CLI's run command.
This includes 6 policy and executor cases.

## Wall-clock latency

5 warmups and 50 measured launches per available command.
Successful executions printed the same line. Times include process startup.

| Execution | p50 (ms) | p95 (ms) |
| --- | ---: | ---: |
| native | 1.377 | 2.400 |
| CLI run | 54.539 | 76.076 |
| bwrap | 6.197 | 9.409 |
| strace | 6.140 | 9.915 |
