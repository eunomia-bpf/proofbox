# Results and raw evidence

## Static replay on 2027-01-01 (glob slice)

The CLI and checker built from this revision replayed the unchanged
[repository inputs](../traces/repo/) under all three policies. Each
policy had 1,044 input records. No recorded command ran. Unquoted
globs lower to a directory read of the pattern's directory, so the
`unsupported shell metacharacter` reason from the startup audit is
gone; the one remaining `unsupported glob` is a nested pattern whose
directory part itself contains a metacharacter.

| Policy | Proved | Violation | Opaque |
| --- | ---: | ---: | ---: |
| readonly | 634 | 265 | 145 |
| workspace-write | 899 | 0 | 145 |
| no-net-no-secrets | 794 | 105 | 145 |

The largest remaining opaque buckets are `unsupported command` (86 of
654 shell records), `unsupported expansion` (11), and embedded Python
expressions (15 of 137 mixed records). The 2026-H2 denominator recorded
in [../traces/2026h2/README.md](../traces/2026h2/README.md) (8,924
records, 8,021 distinct) is not replayable from this checkout: its raw
inputs are not present here.

## Static replay on 2027-01-01

The CLI and checker built from the startup audit revision (`5e3908d`) with
the layout change replayed the unchanged [repository inputs](../traces/repo/)
under all three policies. Each policy had 1,044 input records.
No recorded command ran.

| Policy | Proved | Violation | Opaque |
| --- | ---: | ---: | ---: |
| readonly | 602 | 259 | 183 |
| workspace-write | 861 | 0 | 183 |
| no-net-no-secrets | 768 | 93 | 183 |

All 93 violations under `no-net-no-secrets` were Git commands. Their
reports include a read of `.git`, which [this policy](../policies/no-net-no-secrets.yaml)
marks secret, and a flow to standard output. The earlier report counted
these inputs as proved. The archived timings belong to that earlier build.

## December 2026 archive

The [published report](../../docs/results.md) summarizes static replay
of the [repository traces](../traces/repo/) and separate native controls.
The [checked measurement](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-checked.json)
and all [14 original snapshots](https://github.com/eunomia-bpf/proofbox/tree/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements)
remain available at the revision before the layout change. File names
inside those records refer to that checkout.

Use the [reproduction instructions](../../docs/benchmarks.md#reproduce)
to collect a new run. The script stores raw evidence in a fresh directory
and prints its location. Review reports for private data before publishing.
