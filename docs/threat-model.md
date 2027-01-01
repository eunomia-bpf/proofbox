# Threats and limits

An untrusted workload supplies source text and ordinary data files. A
trusted caller owns the invocation, policy, checker installation and host.
The goal is to reject unsupported syntax and disallowed effects before
running a workload with the caller's permissions.

| Concern | Response |
| --- | --- |
| Unrecognized syntax or dynamic code | Stop locally with an opaque result. |
| Absent, failed or incompatible checker | Reject the request. |
| A checked program has no native implementation | Reject the whole plan before starting its first stage. |
| Changes to a pathname between checking and opening | Resolve within the working directory using constrained opens, then pass descriptors. |
| Inherited process configuration | Check startup inputs before native execution, recheck the resolved tools and pass through the caller’s environment. |

## Residual risks

This interface assumes a stable, ordinary filesystem. Exclude concurrent
renames, link changes, device nodes, malicious mounts and control of trusted
files from the workload. The host must protect the checker and policy from
changes, including writes through other programs. Treat source files passed
with `--file`, policy files and replay files as caller-selected inputs read
before checking. Protect emitted IR and diagnostics as potentially sensitive.

There is no runtime confinement, resource quota, side-channel defense or
rollback. A permitted output can be created or truncated before a later
process fails to start. Authorized commands can consume memory and CPU.
Errors from installed binaries or incorrect tool contracts can invalidate
the intended guarantees. Review [trust assumptions](trustbase.md) before use.
