# Trusted base

| Component | Assumption |
| --- | --- |
| Caller | Chooses a trusted executable, checker path, source channel, working directory, policy, and standard streams. |
| Frontend | Rust, RustPython, the shell parser, and serializers preserve the relevant syntax and effects. |
| Proof and checker | The Lean kernel, definitions, hypotheses, decision procedure, executable decoder, compiler and runtime are trusted for the deployed revision. |
| Executor | The native plan corresponds to the checked IR, including the interpretation of flags and file operands. |
| Host | Linux, filesystem, dynamic loader, libraries, CPython and installed utilities implement their expected contracts. |

The checker path defaults to a sibling of the running executable. An
explicit `--checker` selects a trusted absolute executable. Whoever controls
that path can decide the verdict. Install both binaries outside directories
writable by the workload. A JSON response by itself provides no provenance.

The executor uses [Linux openat2](https://man7.org/linux/man-pages/man2/openat2.2.html)
with `RESOLVE_BENEATH`, `RESOLVE_NO_MAGICLINKS`, `RESOLVE_NO_SYMLINKS` and
`RESOLVE_NO_XDEV`. The open file descriptor becomes stdin or stdout.
Resolution failure stops the plan. Filesystem and mount stability remain
host assumptions.

Children receive an empty environment, stripping inherited loader options,
Python configuration, `BASH_ENV`, `ENV`, `IFS` and search paths. Native tools
have fixed paths under `/usr/bin`. The Python invocation uses
[isolated mode and suppressed site initialization](https://docs.python.org/3/using/cmdline.html)
with `-I -S`. The parent process itself must start in a trusted environment.
