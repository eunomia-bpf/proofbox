# Repository reporting traces

On 2026-12-31 we ran a local inventory and reporting workload against the
verish checkout at d35e2f7 on Linux. These are the source inputs we ran,
collected specifically for this benchmark. They describe one project.
They do not estimate the frequency of commands across projects or users.

| File | Records | Source |
| --- | ---: | --- |
| sh.jsonl | 372 | Git history and diffs, source search, documentation, dependency and build reports, artifact summaries |
| py.jsonl | 119 | Python scripts reading text, TOML, JSON, CSV and TSV, computing statistics and writing summaries |
| mixed.jsonl | 47 | Shell commands with inline Python, including pipelines and redirects |

The collection driver recorded source, exit status and output separately.
It supplied shell input to Bash 5.2.37 on stdin and Python input to
Python 3.13.5 on stdin. There were 525 distinct successful invocations
in the reporting pass, plus 12 ripgrep searches and one offline release
build. The run used Git 2.55.0, ripgrep 16.0.0 and Cargo 1.98.1.
The workload includes per-file reports over ten Rust files and thirteen
Markdown files. For example, ten mixed records append line and byte counts
to the same TSV. Such records have the same structure and different paths.

Export retains only language and source, using project-relative paths.
No output, host paths, timestamps, identity or environment values are
needed. Exact repeated inputs are counted once per language. Shell calls
to Python modules and script files stay in the shell category. Inline
Python uses shell syntax and is replayed with kind `sh`. Categories
preserve their own input order. Some inputs depended on earlier reports
during collection. Replay analyzes each independently without creating
those files or running the recorded commands.
