# Security

This is experimental software. Native children run with the caller's
permissions. Read the [threat analysis](docs/threat-model.md) and
[trust assumptions](docs/trustbase.md) before use.

For a sensitive issue, use the repository's private vulnerability reporting
option if available, or contact the maintainers privately. Avoid posting
private scripts, policy files, environment contents, or access tokens in
public issues. Include the affected revision, Linux version, build options,
a minimal sanitized input and policy, the observed decision, and whether
a child process started or a file changed.

Keep the checker, system binaries and policy outside untrusted writable
locations. Never grant an untrusted script control over CLI options. A
missing or incompatible checker should produce a refusal. Report any
execution after a refusal as a security issue.
