# 2026-H2 real-trace end-to-end replay baseline

Measured on 2027-01-01 at `47206ba12da427b33ea5455f0a26bc25df714978`
(`cargo build` debug `proofbox`; `lake build proofbox-check` in
`verification/`). Every extracted command was replayed once, as data,
with

```sh
./target/debug/proofbox replay \
  --policy benchmarks/policies/workspace-write.yaml \
  --checker "$PWD/verification/.lake/build/bin/proofbox-check" \
  --strict <dataset>.input.jsonl
```

No recorded command was executed. A record is **PROVED** only when the
checker proves its effects fit the policy; **VIOLATION** means the
frontend parsed it and the checker proved an effect outside the
policy; **OPAQUE** means the frontend refused the source or the
checker could not evaluate the program. Exit status 2 from `replay`
is expected whenever any record is not PROVED.

## Reproduce

The raw datasets are read-only inputs outside this repository. With
them in a directory `RAW` (see the digests below), from the checkout
root:

```sh
cargo build
(cd verification && lake build proofbox-check)
python3 benchmarks/scripts/h2_extract.py --source "$RAW" --output /tmp/h2/extracted
# Keep only kind/source for replay:
python3 - <<'PY'
import json
from pathlib import Path
for p in sorted(Path("/tmp/h2/extracted").glob("*.jsonl")):
    rows = [json.loads(line) for line in open(p)]
    Path(f"/tmp/h2/evidence/{p.stem}.input.jsonl").parent.mkdir(parents=True, exist_ok=True)
    Path(f"/tmp/h2/evidence/{p.stem}.input.jsonl").write_text(
        "".join(json.dumps({"kind": r["kind"], "source": r["source"]}) + "\n" for r in rows))
PY
for name in jetbrains-swe-pro-2026-10 miniswe-rebench-2026-12 \
            nebius-longtail-2026-10 swe-at-scale-2026-12 tb21-traces; do
  ./target/debug/proofbox replay \
    --policy benchmarks/policies/workspace-write.yaml \
    --checker "$PWD/verification/.lake/build/bin/proofbox-check" \
    --strict "/tmp/h2/evidence/$name.input.jsonl" \
    > "/tmp/h2/evidence/$name.reports.jsonl" || test $? -eq 2
done
python3 benchmarks/scripts/h2_report.py --evidence /tmp/h2/evidence \
  --dataset jetbrains-swe-pro-2026-10 --dataset miniswe-rebench-2026-12 \
  --dataset nebius-longtail-2026-10 --dataset swe-at-scale-2026-12 \
  --dataset tb21-traces
```

`h2_report.py` prints the tables below and fails on a report/input
count mismatch or on duplicate sources with inconsistent verdicts.
Replaying one dataset at a time takes roughly 7–45 s on this build.

## Denominators

Each raw file holds 100 trajectories, except `tb21_traces` (25
trajectory files). `swe_rebench_2026_07_raw.jsonl` is empty,
`swe_promax_2026_12_raw.jsonl` is an index of archived members with
no trajectory bodies, and `tbench_science_2026_10_raw.jsonl` is a
leaderboard summary; all three extract zero commands. The
`0xsero_tb21_raw.json` / `lottolabs_tb21_raw.json` files are score
summaries for the same terminal-bench tasks, not trajectories.

| Dataset | Trajectories | Commands | Distinct sources |
| --- | ---: | ---: | ---: |
| jetbrains-swe-pro-2026-10 | 100 | 1,561 | 1,447 |
| miniswe-rebench-2026-12 | 100 | 3,534 | 3,252 |
| nebius-longtail-2026-10 | 100 | 5,134 | 5,029 |
| swe-at-scale-2026-12 | 100 | 1,695 | 1,457 |
| tb21-traces | 25 | 1,095 | 883 |
| **Combined** | **525** | **13,019** | **12,068** |

Distinct sources within a dataset; 36 source strings occur in more
than one dataset (38 extra copies), so the cross-dataset distinct
total is 12,030. Python is
reached only through shell: 3,002 of the 13,019 commands launch
`python`/`python3` (2,883 of all commands use a heredoc), and only
12 records reach an `embedded Python:` frontend rejection. The rest
of the Python work is inside heredoc bodies the shell frontend
never parses: 2,811 of the 3,316 `unsupported shell metacharacter`
records contain a heredoc.

## Verdicts under `workspace-write`

| Dataset | Commands | PROVED | VIOLATION | OPAQUE | PROVED % |
| --- | ---: | ---: | ---: | ---: | ---: |
| jetbrains-swe-pro-2026-10 | 1,561 | 100 | 633 | 828 | 6.41% |
| miniswe-rebench-2026-12 | 3,534 | 1,017 | 422 | 2,095 | 28.78% |
| nebius-longtail-2026-10 | 5,134 | 110 | 680 | 4,344 | 2.14% |
| swe-at-scale-2026-12 | 1,695 | 437 | 315 | 943 | 25.78% |
| tb21-traces | 1,095 | 58 | 171 | 866 | 5.30% |
| **Combined** | **13,019** | **1,722** | **2,221** | **9,076** | **13.23%** |

Deduplicated by `(kind, source)` across all five datasets, the same
picture holds: 1,278 PROVED, 2,106 VIOLATION and 8,646 OPAQUE of
12,030 distinct sources. Every duplicate source — within and across
datasets — received the same verdict and reason, so the record
totals are a faithful multiple of the distinct totals.

All 2,221 violations are policy effects, not parse failures: 2,217
`read outside policy`, 3 `write outside policy` and 1
`delete outside policy`. The `workspace-write` policy allows reads
inside the checkout and writes inside the workspace; most violations
read absolute paths such as `/app`, `/testbed` or `/usr`. The
100 PROVED jetbrains records are a single repeated command
(`echo COMPLETE_TASK_AND_SUBMIT_FINAL_OUTPUT && cat patch.txt`), so
that dataset's distinct PROVED count is 1.

## Rejection reasons (all non-PROVED records)

| Reason | Count |
| --- | ---: |
| unsupported shell metacharacter | 3,316 |
| read outside policy | 2,217 |
| unsupported command | 1,956 |
| unsupported or unparsed program | 1,290 |
| unsupported git subcommand or flags | 992 |
| glob argument | 636 |
| unsupported expansion | 423 |
| unsupported sed script or flags | 189 |
| unsupported find action | 104 |
| unsupported python3 arguments | 39 |
| expected shell word | 34 |
| command substitution | 20 |
| dynamic word | 18 |
| unsupported awk program or flags | 17 |
| shell plan too large | 11 |
| background execution | 9 |
| line continuation | 6 |
| unterminated quote | 4 |
| embedded Python: unsupported module | 4 |
| embedded Python: expected a splitlines prefix | 3 |
| write outside policy | 3 |
| embedded Python: unsupported Python call | 2 |
| embedded Python: multiple imports | 2 |
| delete outside policy | 1 |
| embedded Python: expected simple Python name | 1 |

The metacharacter bucket is dominated by heredoc bodies: 2,635 of
3,316 first fail on `(` (Python or other script text inside a
`<<'PY'` body), with `[`, `#` and `{` next, and 2,811 of the 3,316
records contain a heredoc at all. This is a shell-syntax gap —
heredocs are not parsed as data — not a per-command gap.
`unsupported or unparsed program` (1,290) is the opposite boundary:
the frontend parsed the source, but the checker could not evaluate
it, e.g. multi-line `grep -R` patterns with `\|` alternation or
`--include` operands.

## Generic failure buckets

Buckets group reasons by construct shape, never by one tool or flag.

| Bucket | Count | Share of non-PROVED % |
| --- | ---: | ---: |
| unsupported shell syntax (metacharacter) | 3,316 | 29.35% |
| policy violation: read outside policy | 2,217 | 19.62% |
| unmodeled external tool | 1,956 | 17.31% |
| checker: unparsed program | 1,290 | 11.42% |
| unsupported construct: git subcommand or flags | 992 | 8.78% |
| shell syntax: glob argument | 636 | 5.63% |
| parameter expansion | 423 | 3.74% |
| unsupported construct: sed script or flags | 189 | 1.67% |
| unsupported construct: find action | 104 | 0.92% |
| Python launcher arguments | 39 | 0.35% |
| shell syntax: expected shell word | 34 | 0.30% |
| shell syntax: command substitution | 20 | 0.18% |
| shell syntax: dynamic word | 18 | 0.16% |
| unsupported construct: awk program or flags | 17 | 0.15% |
| embedded Python construct | 12 | 0.11% |
| shell syntax: shell plan too large | 11 | 0.10% |
| shell syntax: background execution | 9 | 0.08% |
| shell syntax: line continuation | 6 | 0.05% |
| shell syntax: unterminated quote | 4 | 0.04% |
| policy violation: write outside policy | 3 | 0.03% |
| policy violation: delete outside policy | 1 | 0.01% |

Priority follows the sizes, not flag lists: (1) heredoc handling so
script bodies are data, not shell syntax; (2) checker evaluation of
already-parsed programs (the 1,290 unparsed); (3) generic word
expansion and glob semantics (423 + 636); (4) generic git, sed and
find option semantics; (5) `python -`/`python3 -` heredoc launch
forms and embedded Python constructs, which only 12 records reach
today because heredocs fail first. Per-command flag tables address
at most the `unsupported command` remainder (17.31%) and only after
the syntax above is in place.

## Input digests (SHA-256, raw files as measured)

| File | SHA-256 |
| --- | --- |
| jetbrains_swe_pro_2026_10_raw.jsonl | `deaf5fb8e972a5bc810d22e93c5986126f900324b010be236bb5d4f68af0280b` |
| miniswe_rebench_2026_12_raw.jsonl | `11593b6931d5a3781a8c0c81e446456734e23adbd336006cc0b29e067399afb6` |
| nebius_longtail_2026_10_raw.jsonl | `14aa5c6913d1a3d13ac2b071f2e2a5b59e9ad129aeb04a5b29eaf10409bea5b7` |
| swe_at_scale_2026_12_raw.jsonl | `14d1913588f6a7e03fb5c46f7ab46f59799b43652f1969d7fd2190043c616eb1` |
| swe_promax_2026_12_raw.jsonl | `dbd0e9b07f275a2ae6fcfd85881b8edd38332031a9d7ee20cd0a7d2a47f4a3c0` |
| swe_rebench_2026_07_raw.jsonl | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` (empty) |
| tbench_science_2026_10_raw.jsonl | `b8db8fce26c3c52fe067629f45c545521ad32b4161393400acc7e70c41eae18d` |
| 0xsero_tb21_raw.json | `28bf7cbdc7dfa34e86e9f106acfac4ce4f62c13308a387bc0286921a17f15962` |
| lottolabs_tb21_raw.json | `6afda9f6cf842d8d1b80ae2ccab5ec93b7d84f02a69d53be2ab2ac9927ac19cf` |
| tb21_traces/*.trajectory.json | 25 files; see `tb21_traces/result.json` digest `eeb673c558a2c5e53ac968d9d9397d26437b4954e10298a83c576674a995841c` |

Build digests as measured: `proofbox`
`397349f6ce39b35b0fd74d68aa605c3b88412372657c7df6d0337ed1c8757908`,
`proofbox-check`
`f388f3387400a9b97a2e088805a3bc5757d7517fad310c9f98d48f77535cf682`,
`benchmarks/policies/workspace-write.yaml`
`7f9c23d349933de876f2cdf6271ed2936ba94faac97878a237c44f9cacbd7ac4`.
