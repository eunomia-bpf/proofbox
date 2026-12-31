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
a single supported print, delete, or substitution script. `awk` accepts
specific print programs, `find` accepts a small set of predicates and
`git` accepts selected queries. These forms still require checker support.
Dynamic commands, command substitutions, unsupported options on these
four utilities and unrecognized commands are opaque.

Python covers single assignments and expressions, selected imports, simple
names and literals, addition, printing, file operations, environment reads,
and a few pure calls. It rejects general attribute access, reflection,
dynamic code, unknown calls and unsupported control flow. Source inputs
are limited to 64 KiB each. The parsers also bound tokens and nesting.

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
