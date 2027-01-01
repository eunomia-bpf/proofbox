# Verification boundary

The intended Lean 4 result is about effects of programs in the JSON
language. A useful soundness claim relates all executions described by
the language semantics to the computed effect summary and the policy.
For a given revision, review the actual theorem statements, hypotheses
and executable decoder in `verification/` before relying on that claim.

## What to inspect

- Which shell and Python nodes have semantics and coverage in the checker?
- How are redirects, variable values, pipeline flows and secret labels
  propagated across the shell and Python boundary?
- Does the executable use the same policy decision as the theorems?
- Which assumptions are imported, and what does the compile-time audit
  establish for the entry points used by the executable?

Build the package and checker using the [reproduction steps](reproducibility.md).
The Rust protocol tests use a fixture to exercise input, responses and process
handling. They establish no Lean theorem. A checkout without the proof
package supports IR inspection, and `run` still requires the trusted binary.

## Shell pipeline flows

For `cat data | wc -l > out`, the Lean evaluator records flows from `data`
to stdout and to `out`. In [Pipeline.lean](../verification/Verish/Sh/Pipeline.lean),
`analyzeSh_pipe_flow` derives the second flow from a left read and a right
write. Both evaluations must succeed, with the right side starting in the
directory returned by the left. If the source is secret and
`allow_secret_to_stdout` is false, `pipe_secret_rejected` shows that the
summary returned by `evalShSummary` fails `checkPolicy`. The checker uses
this function with an empty word environment after decoding the shell AST.

The IR pairs every left read with every right write. Even redirecting the
left output to `/dev/null` retains the cross-command flow in this model.
Strict replay uses that case to check rejection without a separate stdout
flow. The flag applies to all file destinations. The proof makes no claim
about which bytes a native pipeline transfers.

## Startup injection

`OS/Eval.lean` defines an explicit world and a run, `evalOS`, that records
code injected through `LD_PRELOAD`, `/etc/ld.so.preload`, `BASH_ENV`,
`PYTHONPATH` (`sitecustomize.py`) and Git hooks before the program's events.
`Ready` says the policy permits every injected event. A snapshot that
reports these points faithfully (`Captures`) and passes the precondition
establishes `Ready`, and every prefix of an accepted run is then safe.
`OS/Witness.lean` pairs a rejected dirty world with an accepted clean one for
`LD_PRELOAD`, `BASH_ENV`, `PYTHONPATH` and Git hooks.

The theorems assume snapshot fidelity. `Captures` states that fidelity for
every snapshot field the collector derives from the process environment
(the loader lists, `TZDIR`, `HOSTALIASES`, `BASH_ENV`, `ENV`, `IFS`,
exported `BASH_FUNC_*` names and `PYTHONPATH`) plus the Git hook fields.
`IFS` is reported verbatim and accepted only when unset or equal to the
shell default (`space-tab-newline`); a different value changes word
splitting for unquoted expansions, which the shell semantics does not
model, so it fails closed. The native collector fills `git.hooks` with
executable client hooks in the order of `gitHookNames`. The checker reads
an absent list as empty, so callers must supply the field even when no
hooks are active. Fields from filesystem state the `World` model does not
describe (`PATH` entries, resolved tools, symlinks, Git config other than
the hook fields, Python installation state) are not covered by `Captures`.
Other startup mechanisms, `PATH` resolution and the behavior of injected
code remain outside these theorems.

## Python source input

The checker also accepts `{"kind": "py_source", "ast": {"source": ...}}`.
It parses the source in Lean with the model of CPython 3.15.2's PEG parser
under `verification/PyLean/` (see `NOTICE`), then lowers the tree in
`Py/Source.lean`. The Rust frontend does not send this request yet.

The accepted subset is straight-line module code: imports of `os`, `sys` and
`pathlib`, assignments, `print`, `with open(...)`, and reads, writes and
removals of files named by constant paths. Environment reads with constant
keys are accepted. Branches, loops, functions, computed paths, `..` segments,
non-ASCII source and every other module or construct are rejected.

`analyzeSource_sound`, `analyzeSource_safe` and `analyzeSource_rejected` are
stated against the Lean trace semantics `runPy`. Neither the parser model nor
the lowering is proved equal to CPython, and imports are assumed to reach the
standard library, as under `python3 -I`. `Py/SourceTests.lean` checks accepted
and rejected programs during the build. To compare reported file effects with
those observed by a CPython audit hook, run
`python3 verification/check_py_source.py` after building `proofbox-check`.

## Undetermined strings in Python

`Py/Semantics.lean` determines string contents only for literals, concatenation
and path joining. Every other value, including file contents, environment values
and unbound names, is undetermined. Using one as a path, host, environment key
or program name makes the program opaque, and every policy rejects it. A branch
or loop body that binds a name is also opaque. The theorems are relative to
these Lean semantics and do not relate them to CPython.

## External tools and project C code

External programs rely on tool-specific contracts for the exact binary,
flags, operands, environment and streams. The Rust frontend has no
`c_tool` execution path.

Run `make -C tools/c-filter test verify` to build and test the C helpers
and audit their standalone Lean proofs. [FilterProof.lean](../tools/c-filter/verification/Cfilter/FilterProof.lean)
defines equality guards and constant returns over unsigned 32-bit arguments.
The theorems relate both helpers to predicates on natural numbers for every
input word. [CheckSource.lean](../tools/c-filter/verification/CheckSource.lean)
renders the same terms and checks the C source through the start of the
test driver. The C tests include zero and the largest unsigned word.

This replaces the external extraction and C semantics dependency. The
renderer, C interpretation, compiler and calling convention are trusted.
The proof covers the two pure helpers only. It establishes no file or
stream behavior and gives no guarantee for an arbitrary host binary.

The Rust parsers, correspondence between source and IR, native lowering,
and operating system remain in the [trusted base](trustbase.md).

## Check the Rust and Lean interface

After [building both executables](reproducibility.md), run the same
analysis checks as CI from the repository root.

```sh
python3 benchmarks/scripts/check_reports.py --proofbox target/debug/proofbox \
  --checker verification/.lake/build/bin/proofbox-check
```

Strict replay checks the [nine policy controls](benchmarks.md#checker-controls)
and additional reports. Four records compare standalone Python with
the same source inside `python3 -c`. The CSV report reads `data`, selects
the count column, sorts it numerically and prints JSON.

Ten more Python reports use the same four comparisons each. The
first places the read in the third print argument.

```python
print("report", "rows", len(open("data").read().splitlines()), sep=",")
```

In the next report, only the starting position depends on the file.
Changing that position can change the median even when every sample
is public.

```python
import json
import statistics
samples = json.loads("[2, 3, 7]")
settings = json.load(open("data"))
print("median", statistics.median(samples[settings["warmups"]:]))
```

The marker report prints the number of pairs. Its output still
depends on the file after counting and floor division.

```python
print(open("data").read().count("~~~") // 2)
```

The distinct count reads JSON Lines through a lazy map. Its result
depends on the file even though the output contains only a number.

```python
import json
rows = map(json.loads, open("data"))
print(len(set(row["source"] for row in rows)))
```

The function list depends on the source text through the assigned syntax
tree. Even the names alone can disclose information about the source.

```python
import ast
tree = ast.parse(open("data").read())
print([node.name for node in ast.walk(tree) if isinstance(node, ast.FunctionDef)])
```

The ranked words depend on the full file even with a fixed output limit.

```python
from collections import Counter
print(Counter(open("data").read().lower().split()).most_common(5))
```

The first line of a file opened in a `with` block also depends on `data`.

```python
with open("data") as f: print(f.readline())
```

The file size alone depends on the input.

```python
import os
print(os.path.getsize("data"))
```

Limiting the number of lines or reporting only the cut points of a
distribution still reveals information from the input.

```python
print(open("data").read().splitlines()[:5])
```

```python
import statistics
counts = list(map(int, open("data")))
print(statistics.quantiles(counts, n=10))
```

Each form must report the read when proved and reject the flow to stdout
when `data` is classified as secret.

Sixteen more records compare file contents or identity in both operand
orders, standalone and embedded, with public inputs and with only `data`
classified.

```python
print(open("data", "rb").read() == open("reference", "rb").read())
```

```python
from pathlib import Path
print(Path("data").samefile("reference"))
```

A proof must report reads of both `data` and `reference`. When `data`
is secret, printing the comparison result must be refused in either order.

Three policies exercise each report that writes a file.

```sh
sed -n '1,20p' < data | awk '/^item/ {print $1}' >> out/report
python3 -m json.tool data > out/report
git log --first-parent --format='%h %cs %s' > out/report
```

The same policies cover a standalone JSON write and an embedded append.

```python
import json
rows = json.load(open("data"))
with open("out/report", "w") as f: json.dump(rows, f, indent=2)
```

```sh
python3 -c 'text = open("data").read()
with open("out/report", "a") as f: f.write(text)'
```

With read and write permission, a proved report must include the read
of `data` (or `.git` for history) and the write to `out/report`. The
history query reads repository metadata even without a file operand.
Removing either permission must prevent approval. Unsupported file
operations may return `OPAQUE` and appear as unresolved in the table.

The command prints the evidence directory before replay. Inspect the
inputs, policies, reports and stderr there if a comparison fails. No
submitted program runs and these records do not affect benchmark totals.

## Compare native execution with replay

CI adds `--check-execution` to the command above. Omit the flag to run
only the analysis cases. The flag runs five separate checks in fresh
directories, each with the same source, working directory and policy for
`replay --strict` and `run`. Only these fixed examples and the
[refusal observations](benchmarks.md#refusal-observations) use `run`.
Recorded corpus inputs stay on the replay path.

- `echo ready` must be proved and print `ready` followed by a newline.
- `cat data | grep green | wc -l > out/count` reads a three-line file
  containing two matches. An approved run must write `2` and a newline.
- `python3 -c 'print("ready")' > out/message` must write the same bytes
  as the echo example when approved.

Both redirected examples run once with workspace reads and once with
writes to `out` also allowed. A proved report must include the expected
file effects. Without write permission the checker must refuse. Unsupported
forms may return OPAQUE. A refusal must preserve the original output file,
print no stdout and give the reason from replay. Each directory retains
the report, files and captured streams.

With working strace, the same checker also runs the 40 benign refusal
observations. If tracing is unavailable the command reports that separately.
None of these checks contribute to the measured results.
