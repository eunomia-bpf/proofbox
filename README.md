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

The [benchmark](docs/benchmarks.md) replays 1,044 inputs under three policies.
The frontend parsed **850 of 1,044** inputs per policy, including 499 shell,
237 Python and 114 mixed inputs. It refused 194 locally. The
[measured run](docs/results.md) had no checker installed, so all 3,132
decisions were `OPAQUE`. Proof coverage and successful checked execution
latency remain unmeasured.

In a [separate comparison](docs/results.md#awk-field-reports) against
`29a1e42`, paired awk sums and literal field comparisons raised the shell
parse count from 499 to 501 of 654 inputs per policy. The frontend parsed
845 of 1,044 inputs overall in that build.

## References

- [Architecture and supported operations](docs/architecture.md)
- [Policy](docs/policy.md) and [JSON interface](docs/ir-schema.md)
- [Trust assumptions](docs/trustbase.md) and [threats](docs/threat-model.md)
- [Benchmark method](docs/benchmarks.md) and [results](docs/results.md)
- [Contributing](CONTRIBUTING.md), [decisions](DECISIONS.md) and [security](SECURITY.md)

Licensed under [Apache-2.0](LICENSE).
