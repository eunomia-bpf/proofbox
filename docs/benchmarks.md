# Benchmark method

The [corpus](../benchmarks/traces/repo/README.md) contains 1,044 distinct inputs
from two local repository reporting runs. The unit of analysis is one
input under one policy. Only `proofbox replay` receives the corpus. No
recorded source is executed during measurement.

## Reproduce

Build on Linux and run as an ordinary user. The benchmark uses Python
3.11 or later and the standard library. Install strace for process
observations and bubblewrap for the namespace timing. Run from the root.

```sh
cargo build --release
python3 -m unittest discover -s benchmarks/scripts
python3 benchmarks/scripts/run_benchmark.py
```

The default CLI is `target/release/proofbox`. If a trusted `proofbox-check`
is installed beside it, the runner uses it. To select the checker from
the [proof build](reproducibility.md) and refresh the results page, run

```sh
python3 benchmarks/scripts/run_benchmark.py \
  --checker "$PWD/verification/.lake/build/bin/proofbox-check" \
  --write-results
```

The runner prints the location of a fresh evidence directory. Set
`--evidence` to a new directory to choose its location. Keep the raw JSONL
reports, errors, process traces, timing samples, input digests and Cargo
lockfile with the measurement. The runner writes Markdown to stdout and
the evidence directory. Only `--write-results` also replaces
[the results page](results.md).

The [results archive](../benchmarks/results/) links to the original
measurement files. Historical commands retain the paths used at capture.

## Expanded corpus

The [measurement at `9fb40c4`](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-inventory.json)
uses the same CLI binary and policies as the last run on the original
corpus. The table counts inputs that parsed and needed a checker, per
policy. All three policies gave the same counts.

| Collection | Shell | Python | Mixed | All |
| --- | ---: | ---: | ---: | ---: |
| Original reports | 301/372 | 100/119 | 30/47 | 431/538 |
| Added inventory | 139/282 | 90/134 | 16/90 | 245/506 |
| Combined | 440/654 | 190/253 | 46/137 | 676/1,044 |

All 1,614 reports for the original inputs matched the earlier run.
The new inputs include 43 shell commands starting with `jq` that the
frontend refused as unsupported commands. Of the 90 added mixed inputs,
51 stopped at an unsupported Python call. For example, the inventory
prints a label and a count together. At that revision, `print` accepted a
single value. Per-file reports repeat this pattern.

The [later replay](results.md#replay) used the same inputs, policy files
and dependency lockfile. Shell line reports and Git history queries
added 51 and 10 parses per policy respectively. Python reports added
another 120, including 52 standalone and 68 embedded programs.

Ten more of the original 538 inputs reach the checker boundary under
all three policies. Six extract unique path prefixes, count prefixes
and words, sort distinct lines, count a line set difference and compare
two files byte for byte. Two use a file context to print the first line
or append a log entry. Two query file identity and size. The other
1,584 responses remained byte-identical.

## Frontend comparison on the original 538 inputs

The runs below on 2026-12-31 used Rust 1.98.1 release builds, the same
dependency lockfile, identical corpus and policy digests, and no installed
checker. Each file includes every timing sample in nanoseconds, warmups
first. Tool versions and the CLI digest appear in the report.

| Revision and measurements | Shell refusals | Python refusals | Mixed refusals | All frontend refusals | Requests needing a checker |
| --- | ---: | ---: | ---: | ---: | ---: |
| [bfb7fc3](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31.json) | 157 | 81 | 20 | 258 | 280 |
| [3b41007](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-queries.json) | 90 | 81 | 20 | 191 | 347 |
| [eac50be](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-python.json) | 90 | 50 | 18 | 158 | 380 |
| [2ec20f6](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-reports.json) | 71 | 19 | 17 | 107 | 431 |

Counts are per policy across all 538 inputs. The first change added
42 Git and 25 awk queries. The next added 26 text reports over 13 files
and seven JSON reports, two of them embedded in shell commands. Another
13 Python inputs still failed parsing with a different diagnostic.

The last row combines the report forms below. Each group was measured
separately against the same text and JSON baseline (`eac50be`). The 51
additional requests in the combined run matched their individual runs.
Eight other inputs changed only their refusal reason. Every request
that needed a checker still returned OPAQUE.

| Added reports | Shell | Python | Mixed |
| --- | ---: | ---: | ---: |
| [Git metadata and index filters](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-git.json) | 5 | 0 | 0 |
| [sed and awk line selections](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-ranges.json) | 8 | 0 | 0 |
| [JSON formatter invoked with `-m`](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-json-tool.json) | 6 | 0 | 0 |
| [Line counts and predicates](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-lines.json) | 0 | 12 | 0 |
| [TOML and text searches](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-manifests.json) | 0 | 6 | 0 |
| [Data reductions](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-reductions.json) | 0 | 6 | 0 |
| [JSON projections](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-projections.json) | 0 | 4 | 0 |
| [CSV and TSV readers](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-csv.json) | 0 | 3 | 1 |

The JSON formatter inputs belong to the shell trace file. Categories
follow the original corpus even when a frontend adds an embedded tree.

## Counting decisions

All three [policies](../benchmarks/policies/) allow workspace reads
and deny network and delete operations. The read-only policy denies writes,
the workspace policy allows writes under the working directory, and the
third policy restricts writes to `out` and designates more secrets.

With a checker, the runner uses `replay --strict`. A checker process or
protocol error stops the run. Valid VIOLATION and OPAQUE decisions stay
in the denominator. Each row reports PROVED divided by all records for
that category and policy. The reason table groups exact OPAQUE strings
across policies and shows the ten most frequent.

With no checker installed beside the CLI, the runner measures frontend
refusals and reports missing-checker responses separately. It publishes
no proof percentage. An explicit invalid checker path is an error.

## Checked decisions

The [December 2026 results](results.md) record the
actual decisions for all 3,132 input-policy pairs. Under both policies
that allow workspace writes, **861 of 1,044** inputs were proved (82.47%);
the remaining 183 were refused by the frontend. Under `readonly`, the
same 861 programs reached the checker, 259 were reported as violations
("write outside policy") and 602 were proved (57.66%). Proof
coverage is limited to the analyzer's supported shell and Python subset;
the top opaque reason was an unsupported command, followed by Git
subcommands and flags. The [January replay](../benchmarks/results/)
records a change in the decisions for Git commands when `.git` is secret.

## Checker controls

With a checker installed, the runner first sends nine analysis-only records
through `replay --strict`. A successful launch of `echo ready` alone cannot
show that the checker enforces policy. The native executor also rejects
some file operations independently. These controls compare the checker's
own decisions on the same source under different policies.

| Case | Input | Expected when supported |
| --- | --- | --- |
| echo | `echo ready` | PROVED under the readable policy |
| read | `cat data` | PROVED with workspace reads, VIOLATION without them |
| redirect | `echo ready > out/report` | VIOLATION until writes to `out` are allowed |
| python | Python below | PROVED with workspace reads, VIOLATION when `data` is classified as secret |
| embedded | Same Python inside `python3 -c` | Same decisions as standalone Python |

```python
lines = open("data").read().splitlines()
print(lines[0])
```

The two Python forms exercise a read through a split, assignment and
index operation on the way to standard output. The benchmark never opens
`data` or writes `out/report` for these comparisons. The names are operands
in the submitted programs.

The echo control must succeed. For the other inputs, OPAQUE is reported
as unresolved. A contradictory decision or a PROVED report missing the
expected file in `reads` or `writes` stops the run. The comparison accepts
absolute paths and paths relative to the working directory. The evidence
directory's `controls/` subdirectory retains policies, inputs, responses
and stderr for each attempted batch, including failed checks.

These decisions appear in their own table. They contribute to neither
coverage nor timing. The controls sample behavior and cannot establish
that the supplied binary is a trusted build.

## Refusal observations

[The test driver](../tests/redteam/refusals.py) compares the emitted
opaque reason with the actual refusal from `proofbox run` for 34 benign
unsupported inputs. It checks exit status, stdout, the exec sequence
reported by strace and snapshots of a temporary directory. Snapshots
include file contents, symlink targets, inode numbers, modes and change
times. This observation covers the test directory and workload launches.
It cannot establish absence of every possible host effect.

The [line report comparison](https://github.com/eunomia-bpf/proofbox/blob/ab4de4c88ff8d27e99b235706fe947c62aa53953/benchmarks/measurements/2026-12-31-ranges.json) keeps all
538 original inputs unchanged. One separate refusal case now supplies two
print commands in `sed -n '2,4p;6p' data`. The original single range
`sed -n '2,4p' data` moved to the CLI tests, where it must parse and
then stop before native execution even with a positive test response.

Without a checker the positive tracing control launches echo directly.
With a checker, `proofbox run` must successfully launch echo under the same
policy. Six additional file and pipeline cases then test refusal before
workload execution. The observer checks the inherited environment variable count
on each exec. The CLI tests compare selected values. Without working strace, process observations are unavailable.

`cargo test --test cli observed_refusals -- --nocapture` exercises all 40
cases using a temporary protocol fixture on hosts with strace. That
fixture is confined to the integration test. Its responses do not enter
the benchmark.

## Launch timing

Each sample measures elapsed wall time around a fresh process with
`perf_counter_ns`. The working directory is the project root. All launches
receive the same minimal environment, null stdin and captured output.
Successful executions must print `ready` and a newline. The invocations are

```sh
echo_path=$(type -P echo)
"$echo_path" ready
target/release/proofbox run --policy benchmarks/policies/readonly.yaml --checker "$checker" -c 'echo ready'
bwrap --ro-bind / / --unshare-net -- "$echo_path" ready
strace -f -qq -o /dev/null -- "$echo_path" ready
```

Order rotates each round. Discard five warmups per command and take
nearest-rank p50 and p95 over 50 measured samples by default. Change
the sample count with `--repetitions`. Unavailable tools are listed
separately. A missing-checker refusal must return status 1 with empty
stdout and its specific diagnostic. It has no successful execution time.
The comparison measures elapsed time only. The tools provide different
guarantees.
