# verish

Verified static effect analyzer and zero-sandbox native executor for Bash, Python, and C in Lean 4.

`verish` analyzes shell commands, Python scripts, and self-contained C utilities ahead of execution using a mechanized effect and information-flow semantics in Lean 4 (`v4.35.0`), proving that reachable filesystem, process, and network effects stay within a declared policy before executing verified plans directly on the host.
