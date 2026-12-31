# From source to processes

1. The caller selects a language, source, working directory, policy, and
   trusted checker installation. The CLI reads the source once.
2. The frontend parses words and shell operators or lowers a RustPython
   syntax tree. Unsupported input becomes an opaque program. Inline
   `python3 -c` goes through the same Python frontend.
3. The bridge serializes [one request](ir-schema.md) on the checker's stdin.
   A locally opaque program stops here without spawning the checker.
4. The checker evaluates effects against the policy. The bridge requires
   a successful exit and a complete version 1 JSON response.
5. For `run`, an affirmative report allows the executor to lower the same
   in-memory program. Unsupported native operations stop before any command
   starts. Each child receives a cleared environment and an absolute binary
   path. Standard streams carry file data and pipeline traffic.

## Analysis syntax

The shell grammar orders pipelines above left-associative `&&` and `||`,
then sequences separated by semicolons or newlines. It represents single
and double quotes, simple escapes, named variables, concatenation, literal
assignment prefixes, `<`, `>`, `>>`, `for name in …; do …; done` and
`if …; then …; else …; fi`. Variables remain symbolic. There is no runtime
word splitting or pathname expansion.

The command list is in `src/frontend/specs.rs`. For example, `sed` accepts
a single supported print, delete, or substitution script. `find` accepts a
small set of predicates. Git and awk accept the queries described below.
These forms still require checker support.
Dynamic commands, command substitutions, unsupported options on these
four utilities and unrecognized commands are opaque.

For `python3 -m json.tool out/shell.json > out/request.txt`, the frontend
records a read of `out/shell.json` and leaves the write to `out/request.txt`
on the shell command. It builds the [embedded Python tree](ir-schema.md#shell)
without importing a module or opening either file.

This form describes the standard library formatter only. It accepts one
literal relative input path without a leading dash, control characters,
empty components, `.` or `..`. Stdin, a second positional output file,
options and other module names are opaque. The executor never invokes
Python with `-m`.

### Git and awk reports

Both parsers require literal arguments and preserve their order in the
shell IR. The frontend never consults repository history or reads the
awk input files to parse a query. Neither utility has a native execution
path, even when a checker approves the request.

- [Git](../src/frontend/specs/git.rs) accepts selected status, file list,
  revision and history queries. For example, `git log -1 --format=%cs -- docs`
  requests the last commit date for a path. Log formats support space-separated
  fields drawn from `%h`, `%H`, `%cs` and `%s`. A log query can start with
  one of `--reverse`, `--first-parent`, `--merges` or `--no-merges`, then
  an optional count and format. Use `--follow --` with one literal path
  to track a file across renames.

  Diff summaries accept two revision names or a three-dot range, with
  optional path filters after `--`. This includes `--name-status`, `--check`
  and `--dirstat=files,0`. The staged form accepts `git diff --cached --name-only` and
  optional path filters. The parser checks syntax only. It does not resolve
  revisions, inspect Git configuration or authorize a host Git process.
  It also accepts `git --version` and the metadata queries below.

  ```sh
  git rev-list --count HEAD
  git rev-list --count main..HEAD
  git rev-parse --short HEAD
  git ls-tree -r -l HEAD
  git ls-tree -r --name-only HEAD -- src
  git ls-files -s
  git ls-files -- 'docs/*.md' | wc -l
  ```

  The count and tree forms take one revision name, optionally followed by
  `--` and plain relative paths. Counts also accept a two-dot range with
  both endpoints present. The index form accepts an optional `-s` or
  `--stage`, then optional path filters with or without `--`. A separator
  requires at least one filter. Only the index form accepts a literal
  `*.ext` as the final path component, with an ASCII alphanumeric extension.
  Quote or escape the star to keep it literal.

  In the last example the Git arguments are `ls-files`, `--` and `docs/*.md`.
  The frontend never expands the filter against the filesystem. The checker
  must account for repository reads such as the index, refs and objects and
  for data passed through the pipe, or return OPAQUE.

- [awk](../src/frontend/specs/awk.rs) accepts a record or numbered field
  print, a count, a field sum or a maximum line length. An aggregate needs
  a matching final print, as in `awk 'NF {n++} END {print n}' data`.
  Counts, sums and prints may select nonempty records with `NF` or skip
  initial records with a numeric `NR > 1` style condition. The first
  argument is always the program. Options, assignment operands and extra
  actions are opaque.

  A print action with an explicit condition can also output one or two
  record measurements. Choose from the field count (`NF`), record number
  across all files (`NR`), record number within a file (`FNR`) and record
  length (`length`).
  A `length > N` condition on a print takes a decimal integer. For example,
  the first command below counts fields on lines with at least one field.
  The second gives the location and length of each line over 80 characters.

  ```sh
  awk 'NF {print NF}' src/bridge.rs >> out/fields
  awk 'length > 80 {print FNR, length}' README.md >> out/wrap
  ```

  Both reports depend on the input file even though neither prints the
  original text. The checker must account for that dependency and the
  append to the output file or return OPAQUE. An unconditional measurement
  like `awk '{print NF}' data` remains opaque.

### Line reports with sed and awk

Both commands support a small [pattern grammar](../src/frontend/specs/lines.rs).
A pattern can match plain text, a closing brace or a section name in
escaped square brackets. Plain text allows ASCII letters, digits, spaces
and the characters `_ - : =`. A pattern can start with literal `#` markers
to select Markdown headings. Optional `^` and `$` anchor the match.
`/^$/` selects an empty line.

```sh
sed -n '1,20p' src/main.rs
sed -n '/^#/p' README.md
sed -n '/^\[dependencies\]/,/^$/p' Cargo.toml > out/deps
grep 'run:' .github/workflows/ci.yml | sed 's/^ *- run: //'
awk '/pub struct Report/,/^}/' src/bridge.rs
awk '/^version = / {print $3}' Cargo.lock
```

For `sed`, one or two positive line numbers or one or two patterns can
precede `p`. A single substitution can match a literal prefix after
optional leading spaces. Only an empty flag field or `g` is supported.
For `awk`, two patterns separated by a comma use the default print
action. One pattern can guard a record or field print. Extra commands,
general regular expressions and dynamic operands remain opaque.

The IR keeps every argument in order. For the first example, the
arguments are `[{"lit":"-n"},{"lit":"1,20p"},{"lit":"src/main.rs"}]`.
The checker must account for reads of all file operands, pipeline data
and separate redirects. Neither utility runs through `verish run`.

### Python reports

Standalone Python and literal `python3 -c` scripts share a parser. It
recognizes simple assignments, expressions, file operations, environment
reads and printing. Use one unaliased import per statement from `csv`,
`json`, `os`, `re`, `statistics` or `tomllib`, or use
`from pathlib import Path`. Assignments, loop variables and selector
parameters cannot shadow these names or the builtins used by the grammar.

The frontend records input dependencies with [`call_pure`](ir-schema.md#python).
It does not open the files, import modules, compile patterns or infer
runtime types. The checker must account for the imports and nested
effects or return OPAQUE. General attribute access, reflection, dynamic
code, unknown calls and unsupported control flow make the whole script
opaque. Each source is limited to 64 KiB. The parsers also bound tokens
and nesting.

### Python TOML and text search reports

The frontend can describe reads in manifest queries and text searches.

```python
import tomllib
import re

print(sorted(tomllib.load(open("Cargo.toml", "rb"))["dependencies"]))
data = tomllib.loads(open("Cargo.toml").read())
print(data["package"])
print(re.findall(r"^## (.+)", open("README.md").read(), re.M))
```

- `tomllib.load` requires a direct `open` in binary read mode.
  A plain `sorted` takes one positional argument. See
  [data reductions](#python-data-reductions) for the supported sort keys.
- `tomllib.loads` and `re.findall` accept a text input in the form of a
  string literal, a name, `os.getenv(...)`, `Path(...).read_text()` or
  `open(...).read()` with default or `"r"` mode.
- The search pattern must be a string literal. The only optional argument
  is a positional `re.M` or `re.MULTILINE`. Flags outside this position,
  aliases and rebinding `re`, `tomllib` or `sorted` are opaque.

### Python text and JSON reports

```python
from pathlib import Path
import json

print(Path("README.md").read_text().splitlines()[0])
body = open("notes.txt").read()
print(len(body.split()))
print(json.load(open("data.json"))["items"][0]["name"])
meta = json.load(open("meta.json"))
print(meta.keys())
print([t["name"] for t in meta["targets"]])
pages = [json.loads(line) for line in open("pages.jsonl")]
print(json.dumps(pages, indent=2))
```

The two list comprehensions illustrate the entire supported body syntax.
Select a literal string field from the local item or decode that item
with `json.loads`. Use one synchronous loop over a name, a read-only file
or a supported pure expression. Filters, additional clauses and references
to other variables in the body are opaque. The loop variable cannot
shadow `json`. The parser checks syntax without inferring runtime types.

`keys()` takes no arguments. Its receiver must be a name or a supported
pure expression. For `json.dumps`, the only optional keyword is `indent`
with a nonnegative integer literal.

`splitlines()` takes no arguments. `split()` also accepts one nonempty
literal string separator. Indexing requires a string or nonnegative
integer literal. Slices and computed keys remain opaque. `json.load`
requires a direct `open` with default mode, `"r"` or `"rb"`.

### Python data reductions

The frontend can track a file read through a sequence of operations
on its lines, including a later use of an assigned value.

```python
import json
import statistics

pages = map(json.loads, open("pages.jsonl"))
print(sum(map(len, pages)))
data = list(map(int, open("counts")))
print(statistics.median(data))
print(statistics.stdev(data))
print(max(open("names"), key=len))
print(sorted(open("counts"), key=int))
```

The input can be a name, a direct text `open` in default or `"r"` mode,
or a nested `map` or `list`. A map takes one iterable and a fixed
function chosen from `int`, `len` and `json.loads`. The keyed forms of
`max` and `sorted` accept `key=int` or `key=len`. For a named input,
`max` also accepts a [numeric field selector](#csv-and-tsv-reports).
The other operations shown take a single data argument. Arbitrary
callbacks and extra arguments are opaque.

### Python line counts and predicates

The frontend recognizes a single synchronous generator in these reports.

```python
lines = open("README.md").read().splitlines()
print(sum(bool(line.strip()) for line in lines))
print(sum(1 for line in open("README.md") if "verish" in line))
print(all(line.strip() for line in lines))
print(any("Linux" in line for line in lines))
```

The source can be a name, a direct text `open` in default or `"r"` mode,
or a supported `splitlines()` call. The predicate must be `item.strip()`
or a literal string tested with `in item`, using the generator's own
item. The parser accepts either predicate in `all`, `any` or
`sum(bool(...))`. A count of ones can have one such filter or none.

Nested generators, other body calls, references to other variables in
the predicate and extra arguments are opaque. Assignments and generator
targets cannot rebind `sum`, `bool`, `all` or `any`. These restrictions
let the checker track a single input dependency for the whole reduction.
There is no native lowering for these reports.

### CSV and TSV reports

Consider a script that computes a total from a table.

```python
import csv
rows = csv.DictReader(open("out/metrics.tsv"), delimiter="\t")
print(sum(int(row["bytes"]) for row in rows))
```

The frontend records the file read, the tab delimiter and the assignment.
The sum depends on `rows`. The same rule applies to
`max(rows, key=lambda row: int(row["bytes"]))`. Both selectors require a
literal string key on their own row. A filter, another iterator, a default
parameter or a reference to another variable makes the program opaque.

`csv.reader` and `csv.DictReader` take a direct `open` in default mode or
`"r"` with an optional single-character literal `delimiter` on the reader.
The result can also be collected with `list` directly around the reader.
Analysis does not check table layout, field names or numeric conversions.
All of these Python reports are analysis only.

## Native operations

| Input | Supported execution |
| --- | --- |
| `echo text …`, `true`, `false` | Literal arguments for echo, no leading option. No arguments for true or false. |
| `cat [file]`, `grep pattern [file]` | One optional relative input file, no options. |
| `wc` | Zero or one of `-l`, `-c`, `-w`. |
| `print("text")` | One literal string, standalone or embedded. Python runs fixed code with the value in argv. |
| Pipeline | One input on the first stage and one optional output on the last. |

A pipeline starts with empty stdin by default. `run` returns the last
stage's exit code. Analysis covers more operations than native lowering,
including control flow, variables, and environment assignments. There is
no general shell invocation. The executor never evaluates the source text
as a Python program.
