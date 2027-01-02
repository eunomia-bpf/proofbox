# Policies

Supply a trusted UTF-8 YAML (`.yaml` or `.yml`) or TOML (`.toml`) file
with `--policy`. Omitted lists are empty and omitted booleans are false.
Unknown keys, malformed values, empty filesystem paths and parent-directory
components in policy paths are errors.

```yaml
read_allow: [src, data]
write_allow: [out]
delete_allow: []
net_allow: []
secret_paths: [data/private, .env]
secret_env: [SERVICE_TOKEN]
allow_secret_to_stdout: false
allow_secret_to_net: false
```

The equivalent TOML uses arrays and boolean values.

```toml
read_allow = ["src", "data"]
write_allow = ["out"]
delete_allow = []
net_allow = []
secret_paths = ["data/private", ".env"]
secret_env = ["SERVICE_TOKEN"]
allow_secret_to_stdout = false
allow_secret_to_net = false
```

## Interpretation

Paths resolve relative to the invocation's working directory, including
when the policy file lives elsewhere. The bridge sends absolute filesystem
paths. A file under `data/private` is classified as secret in this example,
even though `data` is readable. Secret environment entries are names. The
checker receives the names without looking up their values.

A command that prints or copies every file below a directory, such as
`grep -r`, `rg`, `cp -r`, `mv`, `diff` or `git grep`, is a secret source if a
secret path is at or below that directory. The report shows such a read as
`DIR/**`. The same rule applies to the patches of `git show` and `git diff`.
Commands that show only names or sizes, such as `ls`, `find` and `du`, are not.

The three filesystem lists describe readable, writable and deletable
paths. Network entries are strings for the checker. The two booleans
express permitted secret flows to standard output and the network.
The checker decides which of these effects it can verify.

Native execution additionally requires a relative file within the current
directory and the relevant read or write list, using path components for
containment. It rejects declared secret files, absolute operands, parent
traversal, symlinks, mount crossings, nonregular files and multiple hard
links. It provides no delete or network operation. A write can create a
regular file in an existing directory, truncate it with `>` or append with
`>>`. Restrict write access to disposable output directories.
