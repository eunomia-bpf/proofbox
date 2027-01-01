# Trusted base

| Component | Assumption |
| --- | --- |
| Caller | Chooses a trusted executable, checker path, source channel, working directory, policy, and standard streams. |
| Frontend | Rust, RustPython, the shell parser, and serializers preserve the relevant syntax and effects. |
| Proof and checker | The Lean kernel, definitions, hypotheses, decision procedure, executable decoder, compiler and runtime are trusted for the deployed revision. |
| Python source input | The vendored parser model and `Py/Source.lean` preserve the effects of the source under the deployed CPython. Neither correspondence is proved. |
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

## Native startup assumptions

The caller must trust the startup environment of the CLI and checker.
Both processes start before the checker can return a decision. In particular,
loader hooks can already have run, and `LD_DEBUG_OUTPUT` or `LD_PROFILE`
can already have created files for these two processes. The precondition
keeps the approved command from starting with them. Deploy a matching checker that enforces
`env_snapshot`. The version 1 response alone cannot distinguish older
checkers that ignore the field.

Native children inherit the full environment, including secrets. The caller
must trust the binaries, their interpreters, libraries and unexamined
configuration with those values. The snapshot covers the fields consumed
by the [environment precondition](../verification/Verish/OS/EnvModel.lean).
It inspects repository-local Git configuration and executable client hooks,
including the common hooks directory of linked worktrees. It rejects
unresolved includes. An explicit `core.hooksPath` fails the precondition
even when the directory is empty. Global Git configuration and ELF dependency
resolution remain outside the collector. Python retains `-I -S` for the
literal print operation.

The caller supplies trusted tool installations and protects their directories,
ancestors and symlink targets. The collector checks root or effective-user
ownership and group and other write bits. It records each selected file's
SHA-256 digest. The checker checks for a nonempty digest and certified path.
It has no database of known-good binaries. Comparing snapshots before and
after checking catches changes across that interval. The host must keep
the environment and filesystem stable through execution (`no_toctou`).
Executable paths are reopened at launch. The executor checks that resolving
the launch name against the same working directory yields the audited path.
This depends on stable directory and symlink resolution. Only an explicitly
empty `PATH` uses a bare name, with the working directory as its sole entry.
Command behavior, argument lowering
and the correspondence between native execution and the checked effects
remain trust assumptions. Process traces provide differential evidence only.
