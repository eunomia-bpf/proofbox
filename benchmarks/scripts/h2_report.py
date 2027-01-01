"""Tabulate a 2026-H2 replay baseline from proofbox reports.

Reads the extracted inputs (see ``h2_extract.py``) and one ``proofbox
replay`` report file per dataset, all under one evidence directory:

- ``<name>.input.jsonl``   -- ``{"kind", "source"}`` records replayed
- ``<name>.reports.jsonl`` -- one verdict row per input record

Prints the per-dataset and combined verdict counts with percentages,
the exact frontend-rejection and checker-rejection reasons, and the
generic failure buckets. Buckets are keyed on the shape of the shell
or Python construct, never on a single tool or flag: a reason such as
``unsupported command`` is reported as *unmodeled external tool*,
``unsupported shell metacharacter`` as *unsupported shell syntax*,
and ``embedded Python: ...`` as *embedded Python construct*.

Duplicate ``(kind, source)`` records are counted in the record totals
and again, deduplicated, in the distinct-source totals. A duplicated
source with inconsistent verdicts is an error, not a rounding issue.
"""

import argparse
import json
from collections import Counter
from pathlib import Path


def _rows(path):
    with open(path, encoding="utf-8") as handle:
        return [json.loads(line) for line in handle if line.strip()]


def bucket(reason):
    """Map a rejection reason to a generic failure bucket."""
    if reason.startswith("embedded Python:"):
        return "embedded Python construct"
    if reason == "unsupported or unparsed program":
        # The frontend accepted the source; the checker could not
        # evaluate the program, so this is not a frontend rejection.
        return "checker: unparsed program"
    if reason.startswith("unsupported"):
        if "metacharacter" in reason:
            return "unsupported shell syntax (metacharacter)"
        if "expansion" in reason:
            return "parameter expansion"
        if reason == "unsupported command":
            return "unmodeled external tool"
        if "python3 arguments" in reason:
            return "Python launcher arguments"
        return "unsupported construct: " + reason.removeprefix("unsupported ")
    if reason in ("read outside policy", "write outside policy",
                  "delete outside policy", "net outside policy"):
        return "policy violation: " + reason
    if reason in ("glob argument", "dynamic word", "command substitution",
                  "background execution", "line continuation",
                  "expected shell word", "descriptor redirection",
                  "shell plan too large", "unterminated quote",
                  "unfinished escape", "shell nesting too deep"):
        return "shell syntax: " + reason
    return "other: " + reason


def summarize(evidence, names):
    """Return ``(dataset_rows, combined)`` for the named datasets."""
    datasets, total = [], Counter()
    for name in names:
        inputs = _rows(evidence / f"{name}.input.jsonl")
        reports = _rows(evidence / f"{name}.reports.jsonl")
        if len(inputs) != len(reports):
            raise ValueError(f"{name}: {len(inputs)} inputs, {len(reports)} reports")
        counts, reasons, distinct = Counter(), Counter(), {}
        for record, report in zip(inputs, reports):
            if report.get("version") != 1 or report.get("verdict") not in (
                    "PROVED", "VIOLATION", "OPAQUE"):
                raise ValueError(f"{name}: unexpected report {report!r}")
            counts[report["verdict"]] += 1
            if report["verdict"] != "PROVED":
                reasons[report["reason"]] += 1
            key = (record["kind"], record["source"])
            if key in distinct and distinct[key] != (report["verdict"], report["reason"]):
                raise ValueError(f"{name}: inconsistent verdicts for duplicate source")
            distinct[key] = (report["verdict"], report["reason"])
        distinct_counts = Counter(verdict for verdict, _ in distinct.values())
        datasets.append(dict(name=name, size=len(inputs), counts=counts,
                             reasons=reasons, distinct=len(distinct),
                             distinct_counts=distinct_counts))
        total.update(counts)
    return datasets, total


def render(datasets, total):
    lines = ["| Dataset | Commands | PROVED | VIOLATION | OPAQUE | PROVED % |",
             "| --- | ---: | ---: | ---: | ---: | ---: |"]
    for dataset in datasets:
        size, counts = dataset["size"], dataset["counts"]
        lines.append(f"| {dataset['name']} | {size} | {counts['PROVED']} | "
                     f"{counts['VIOLATION']} | {counts['OPAQUE']} | "
                     f"{100 * counts['PROVED'] / size:.2f}% |")
    lines.append(f"| **Combined** | {sum(d['size'] for d in datasets)} | "
                 f"{total['PROVED']} | {total['VIOLATION']} | {total['OPAQUE']} | "
                 f"{100 * total['PROVED'] / sum(d['size'] for d in datasets):.2f}% |")
    lines += ["", "| Dataset | Distinct sources | PROVED | VIOLATION | OPAQUE |",
              "| --- | ---: | ---: | ---: | ---: |"]
    for dataset in datasets:
        counts = dataset["distinct_counts"]
        lines.append(f"| {dataset['name']} | {dataset['distinct']} | {counts['PROVED']} | "
                     f"{counts['VIOLATION']} | {counts['OPAQUE']} |")
    all_reasons, buckets = Counter(), Counter()
    for dataset in datasets:
        all_reasons.update(dataset["reasons"])
        for reason, count in dataset["reasons"].items():
            buckets[bucket(reason)] += count
    lines += ["", "## Rejection reasons (all non-PROVED records)", "",
              "| Reason | Count |", "| --- | ---: |"]
    for reason, count in all_reasons.most_common():
        lines.append(f"| {reason} | {count} |")
    lines += ["", "## Generic failure buckets", "",
              "| Bucket | Count | Share of non-PROVED % |", "| --- | ---: | ---: |"]
    non_proved = sum(total[key] for key in ("VIOLATION", "OPAQUE"))
    for name, count in buckets.most_common():
        lines.append(f"| {name} | {count} | {100 * count / non_proved:.2f}% |")
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--evidence", type=Path, required=True,
                        help="directory with <name>.input.jsonl and <name>.reports.jsonl")
    parser.add_argument("--dataset", action="append", required=True,
                        help="dataset name (repeatable); order is preserved")
    args = parser.parse_args()
    datasets, total = summarize(args.evidence, args.dataset)
    print(render(datasets, total), end="")


if __name__ == "__main__":
    main()
