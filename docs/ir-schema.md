# JSON interface, version 1

The Rust bridge sends a single UTF-8 object to `verish-check` on stdin,
closes the pipe, then reads a single JSON report on stdout. Diagnostics
belong on stderr. A successful protocol exchange uses exit status zero.
The example below is a request for `echo ready`.

```json
{
  "version": 1,
  "cwd": "/work",
  "policy": {
    "read_allow": ["/work"], "write_allow": ["/work/out"],
    "delete_allow": [], "net_allow": [],
    "secret_paths": ["/work/.env"], "secret_env": ["SERVICE_TOKEN"],
    "allow_secret_to_stdout": false, "allow_secret_to_net": false
  },
  "program": {
    "kind": "sh",
    "ast": {
      "op": "simple", "cmd": {"lit": "echo"}, "args": [{"lit": "ready"}],
      "redirects": [], "env_assigns": []
    }
  }
}
```

`cwd` is absolute. The program kind selects `sh`, `py`, or the reserved
`c_tool` form. The CLI emits the first two. The tables describe the wire
vocabulary. Some forms are reserved for extensions.

## Shell

A word has one key, `lit` for literal text, `var` for a name, `concat` for
a list of words or `opaque_word` for a reason. A redirect has a `kind`
of `in`, `out` or `append` and a `target` word.

| Node tag in `op` | Other fields |
| --- | --- |
| `simple` | `cmd` word, `args` words, `redirects` list, `env_assigns` list of `[name,word]` pairs, optional `embedded_py` Python tree |
| `pipe`, `seq`, `and`, `or` | `left` and `right` shell trees |
| `for_in` | `var` name, `items` words, `body` shell tree |
| `if_else` | `cond`, `then_branch`, `else_branch` shell trees |
| `opaque` | `reason` text |

For `python3 -m json.tool FILE`, the shell node retains the three literal
arguments and any redirects. Its `embedded_py` tree contains an import of
`json.tool` with empty `names`, followed by an expression statement for
`stdout(call_pure([open(FILE, "r")]))`. The path is a `lit_str` copied
from the third argument. The checker must account for the file read and
carry its taint through formatting to the shell's output destination,
or return OPAQUE.

## Python

A tree is an object with a `stmts` array. Each statement has an `op` tag.

| Statement | Other fields |
| --- | --- |
| `assign` | `var` name and `expr` expression |
| `expr` | `expr` expression |
| `if` | `then_body` and `else_body` statement arrays |
| `loop` | `body` statement array |
| `import` | `module` text and `names` list of strings |
| `opaque` | `line` number and `reason` text |

For [JSON projections](architecture.md#python-text-and-json-reports),
the frontend checks the comprehension body before emitting a single
`call_pure` over the iterable. For example,
`[json.loads(line) for line in open("pages.jsonl")]` produces

```json
{
  "e": "call_pure",
  "args": [
    {"e": "open", "mode": "r", "path": {"e": "lit_str", "v": "pages.jsonl"}}
  ]
}
```

The local item never becomes a free `var`. A literal field selection
retains the taint of the whole input. For `keys()`, the sole argument
is the receiver. For `json.dumps(data, indent=2)`, the arguments are
the expression for `data` followed by `lit_other` for the indentation.

Expressions are objects tagged by `e`. Child values are expressions unless
another type is given.

| Expression | Other fields |
| --- | --- |
| `lit_str`, `lit_other`, `var` | String `v`, no fields, or string `name`, respectively |
| `join_path`, `binop` | `parts` array, or `left` and `right` |
| `open` | `path`, string `mode` from `r`, `w`, `a`, `rb`, `wb` |
| `path_read`, `path_delete` | `path` |
| `path_write` | `path`, `val` |
| `env_read` | `key` |
| `net_call` | `host`, numeric `port`, `payload` |
| `subproc` | `argv` array, boolean `shell`, nullable shell tree `embedded_sh` |
| `stdout`, `call_pure` | `val`, or `args` array |
| `opaque` | numeric `line` and string `reason` |

For [data reductions](architecture.md#python-data-reductions), each
operation emits one `call_pure` with the iterable as its sole argument.
The frontend checks the fixed callback or key before omitting its name.
For example, `sum(map(int, open("counts")))` produces

```json
{
  "e": "call_pure",
  "args": [{
    "e": "call_pure",
    "args": [{"e": "open", "mode": "r", "path": {"e": "lit_str", "v": "counts"}}]
  }]
}
```

For a lazy map, the request already includes the effects of constructing
the iterable. If a later statement consumes the map through a `var`,
the checker must carry the original dependencies through the assignment.

`call_pure` represents a transformation with no additional effects of
its own. Its arguments can have effects. For example, the expression
`open("data").read().splitlines()[0]` produces

```json
{
  "e": "call_pure",
  "args": [
    {
      "e": "call_pure",
      "args": [{"e": "open", "path": {"e": "lit_str", "v": "data"}, "mode": "r"}]
    },
    {"e": "lit_other"}
  ]
}
```

The first argument is the receiver for a split or an index operation.
A separator or index follows it. For `json.load(open(...))`, the single
argument is the open expression.

For [TOML and search reports](architecture.md#python-toml-and-text-search-reports),
`tomllib.load`, `tomllib.loads` and `sorted` each produce a single-argument
`call_pure`. Binary reads retain `"mode": "rb"`. A search keeps its literal
pattern first, then the text expression and an optional `lit_other` for the
multiline flag. For example, `re.findall("id", open("data").read(), re.M)`
produces

```json
{
  "e": "call_pure",
  "args": [
    {"e": "lit_str", "v": "id"},
    {"e": "open", "path": {"e": "lit_str", "v": "data"}, "mode": "r"},
    {"e": "lit_other"}
  ]
}
```

The checker must retain the effects
of evaluating every argument and propagate their combined taint to the
result, or return OPAQUE. The operation name and numeric index value
are absent from this representation, so the result has no known
concrete value.

For [line counts and predicates](architecture.md#python-line-counts-and-predicates),
the iterable is the only argument. For example,
`sum(1 for line in open("data") if "ok" in line)` produces

```json
{
  "e": "call_pure",
  "args": [{"e": "open", "path": {"e": "lit_str", "v": "data"}, "mode": "r"}]
}
```

The item binding stays local to the generator. The frontend checks that
the predicate has no external inputs or effects before omitting it.
If the iterable is a variable, the checker must carry its dependencies
through the reduction, including taint from an earlier assignment.

## Report

The verdict is `PROVED`, `VIOLATION` or `OPAQUE`. All fields below are
required. The example illustrates an opaque response.

```json
{
  "version": 1, "verdict": "OPAQUE", "reason": "unsupported command",
  "effects": {
    "reads": [], "writes": [], "deletes": [], "net": [],
    "execs": [], "tainted_flows": [], "opaque": true
  }
}
```

The six arrays contain strings. A proved verdict paired with an opaque
effect, an unknown version, malformed output or a failed checker process
causes rejection. The CLI also represents local refusals as opaque reports.
