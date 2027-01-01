# H2 2026 trace inventory

The five extracted JSON Lines inputs contain shell source in each record's
`source` field. The table counts every record, then distinct source strings
within each file. The combined count deduplicates across files too.

| Input | Records | Distinct sources |
| --- | ---: | ---: |
| miniswe-rebench-2026-12.jsonl | 3,534 | 3,252 |
| swe-at-scale-2026-12.jsonl | 1,695 | 1,457 |
| jetbrains-swe-pro-2026-08.jsonl | 1,561 | 1,447 |
| tbench21-2026-07.jsonl | 1,095 | 883 |
| nebius-longtail-2026-h2.jsonl | 1,039 | 1,020 |
| Combined | 8,924 | 8,021 |

The separate target of 2,472 Python invocations concerns programs launched
from shell source. All five inputs use `kind: sh`. Counting the language tag
alone cannot recover Python invocations.

This inventory contains no recorded command text. It makes no claim about
replay, policy acceptance, native equivalence or observed system calls.
The [repository benchmark](../repo/) uses a separate collection.
