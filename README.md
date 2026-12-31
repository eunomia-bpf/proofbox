# verish

`verish` checks the effects of restricted Bash and Python programs against a
file, network and secret policy. A Rust frontend emits JSON for a Lean 4
checker. For a small set of approved plans, the executor starts native Linux
processes directly, with no sandbox or privileged service.

**Status** — The frontend and executor are experimental. Execution requires
a separately built, trusted `verish-check`. Missing checks and unsupported
syntax fail closed. The [verification guide](docs/verification.md) describes
the boundary of the proof and planned support for project-owned C utilities.

## Inspect a program

On Linux with stable Rust, run the following from the repository root.

```sh
cargo build
sample=$(mktemp -d)
printf 'read_allow: [.]\n' > "$sample/policy.yaml"
target/debug/verish check --policy "$sample/policy.yaml" --emit-ir \
  -c 'cat README.md | grep verish | wc -l'
```

`--emit-ir` prints the request without invoking the checker. Treat it as
sensitive if the source contains private data.

For example, this query keeps the input file and the dependency on
`rows` visible to the checker.

```sh
target/debug/verish check --policy "$sample/policy.yaml" --emit-ir --lang py \
  -c 'import csv; rows = csv.DictReader(open("counts.csv")); print(sum(int(r["n"]) for r in rows))'
```

The [report grammar](docs/architecture.md#analysis-syntax) also covers
Git metadata, sed and awk line selections, JSON formatting, Python text
searches, file comparisons, projections and frequency counts. These queries
are analysis only.

## Check and execute

Install the trusted checker beside `verish`, or supply its absolute path with
`--checker`. See [build and reproduction](docs/reproducibility.md).

```sh
target/debug/verish check --policy "$sample/policy.yaml" \
  --lang py -c "print('ready')"
target/debug/verish run --policy "$sample/policy.yaml" \
  -c 'cat README.md | grep verish | wc -l'
```

`check` emits a JSON report. `run` requires `PROVED` and a supported native
plan. `VIOLATION` and `OPAQUE` stop execution. Use `--file script.py --lang py`
to supply a file or `replay records.jsonl` to check a batch without running it.

## Measurements

The [benchmark](docs/benchmarks.md) replays 1,044 inputs under three policies
through the built Lean 4 checker, 3,132 checked decisions in all. Under
`workspace-write` and `no-net-no-secrets` the checker **proved 861 of 1,044**
inputs (82.47%): 501 shell, 245 Python and 115 mixed. Under `readonly` it
proved 602 (57.66%), reporting 259 violations and 183 opaque. The 183
frontend refusals per policy stay in the denominator.

On this host, `verish run` on `echo ready` took 54.5 ms at p50, compared
with 1.4 ms for direct echo, 6.2 ms under `bwrap` and 6.1 ms under `strace`.
All 40 refusal observations blocked before exec with no change to the test
directory. Full tables and the top opaque reasons are in the
[measured results](docs/results.md).

## References

- [Architecture and supported operations](docs/architecture.md)
- [Policy](docs/policy.md) and [JSON interface](docs/ir-schema.md)
- [Trust assumptions](docs/trustbase.md) and [threats](docs/threat-model.md)
- [Benchmark method](docs/benchmarks.md) and [results](docs/results.md)
- [Contributing](CONTRIBUTING.md), [decisions](DECISIONS.md) and [security](SECURITY.md)

Licensed under [Apache-2.0](LICENSE).
