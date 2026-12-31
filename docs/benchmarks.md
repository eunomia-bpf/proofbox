# Benchmark method

The intended unit of coverage is one sanitized source record under one
policy. Preserve unsupported records and the original language mix.
Publish provenance, deduplication steps, record counts, policy contents
and tool versions with the corpus. Separate shell, Python and mixed
workloads and report each category's denominator.

Use `verish replay` to collect decisions without executing the corpus.
Count `PROVED`, `VIOLATION` and `OPAQUE` separately. Divide proved records
by all records in each category. Group opaque reasons by frequency, show
the ten largest groups, and report checker availability and protocol
errors separately. Exclude runs without a working checker from claims
about proof coverage.

For rejection tests, record whether a workload process started and whether
any observable files changed. Include a successful control under the same
configuration. Report refused cases as a fraction of the entire test set.

For latency, use identical harmless commands, working directory, inputs
and output handling for native execution, `verish run`, `bwrap` and `strace`.
Record invocation details, warmups, repetitions and wall-clock samples.
Report startup costs and percentiles separately from corpus throughput.
Mark unavailable configurations explicitly. The tools provide different
guarantees, so these comparisons measure elapsed time only.

See [results](results.md) for the current evidence.
