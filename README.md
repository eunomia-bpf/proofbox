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

To inspect a Python sum without reading the input file, run

```sh
target/debug/verish check --policy "$sample/policy.yaml" --emit-ir \
  --lang py -c 'print(sum(map(int, open("counts"))))'
```

This is one of the [data reductions](docs/architecture.md#python-data-reductions)
supported for analysis only. In a [separate replay](docs/results.md#python-data-reductions),
these operations raised the number of Python inputs parsed per policy
from 69 to 75 of 119. The checker was unavailable for that run.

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

The [benchmark](docs/benchmarks.md) replays 538 inputs under three policies.
With Python text and JSON reports included, the frontend now parses
380 inputs per policy, up from 347. It rejects the other 158. The
[latest run](docs/results.md) had no checker installed, so all inputs
returned `OPAQUE`. Proof coverage and successful checked execution
latency remain unmeasured.

## References

- [Architecture and supported operations](docs/architecture.md)
- [Policy](docs/policy.md) and [JSON interface](docs/ir-schema.md)
- [Trust assumptions](docs/trustbase.md) and [threats](docs/threat-model.md)
- [Benchmark method](docs/benchmarks.md) and [results](docs/results.md)
- [Contributing](CONTRIBUTING.md), [decisions](DECISIONS.md) and [security](SECURITY.md)

Licensed under [Apache-2.0](LICENSE).
