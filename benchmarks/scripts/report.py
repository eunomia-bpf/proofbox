"""Render a benchmark evidence bundle as Markdown."""

from collections import Counter


def cell(value):
    return value.replace("|", "&#124;").replace("\n", " ")


def coverage(rows, live):
    total = sum(row["size"] for row in rows)
    lines = ["## Replay", "", f"Analyzed {total:,} input-policy pairs.", ""]
    if live:
        lines += [
            "Each percentage uses every record in its category under that policy.",
            "",
            "| Policy | Category | Inputs | PROVED | VIOLATION | OPAQUE | PROVED % |",
            "| --- | --- | ---: | ---: | ---: | ---: | ---: |",
        ]
    else:
        lines += [
            "**Proof coverage unavailable.** No checker was installed. The CLI returned",
            "OPAQUE for every input. The table separates frontend refusals from",
            "requests that reached the missing checker. Proof and violation counts",
            "are unavailable for all three policies.",
            "",
            "| Policy | Category | Inputs | Frontend OPAQUE | Missing checker |",
            "| --- | --- | ---: | ---: | ---: |",
        ]
    reasons = Counter()
    totals = {}
    for row in rows:
        counts, size = Counter(row["counts"]), row["size"]
        reasons.update(row["reasons"])
        entry = totals.setdefault(row["policy"], Counter())
        entry.update(counts)
        entry["size"] += size
        cells = [row["policy"], row["category"], size]
        if live:
            cells += [counts["PROVED"], counts["VIOLATION"], counts["OPAQUE"],
                      f'{100 * counts["PROVED"] / size:.2f}%']
        else:
            cells += [counts["OPAQUE"], counts["unavailable"]]
        lines.append("| " + " | ".join(map(str, cells)) + " |")

    if live and len(rows) > 1:
        lines += [
            "", "Policy totals for every category together:", "",
            "| Policy | Inputs | PROVED | VIOLATION | OPAQUE | PROVED % |",
            "| --- | ---: | ---: | ---: | ---: | ---: |",
        ]
        for policy, total in totals.items():
            size = total["size"]
            lines.append(
                f'| {policy} | {size} | {total["PROVED"]} | {total["VIOLATION"]}'
                f' | {total["OPAQUE"]} | {100 * total["PROVED"] / size:.2f}% |'
            )

    lines += [
        "", "## Most frequent OPAQUE reasons", "",
        f"Up to ten exact reasons across all policies ({sum(reasons.values())} decisions).",
        "Each input contributes once per policy. Missing checker errors are excluded.",
        "", "| Reason | Count |", "| --- | ---: |",
    ]
    for reason, count in reasons.most_common(10):
        lines.append(f"| {cell(reason)} | {count} |")
    return lines


def control_table(results):
    lines = [
        "## Checker controls", "",
        "These analysis-only decisions are separate from corpus coverage.",
        "OPAQUE indicates that the effect was left unresolved.", "",
        "| Policy | Case | Verdict |", "| --- | --- | --- |",
    ]
    for policy, cases in results.items():
        for case, verdict in cases.items():
            lines.append(f"| {policy} | {case} | {verdict} |")
    return lines + [""]


def markdown(data):
    live = bool(data["checker"])
    obs, latency = data["observations"], data["latency"]
    lines = [
        "# Benchmark results", "",
        f'{data["date"]} UTC on {data["host"]}, Python {data["python"]},',
        f'{data["bwrap"]}, {data["strace"]}.',
        "See the [method](benchmarks.md) and [corpus provenance](../benchmarks/traces/repo/README.md).",
        "",
        f'CLI SHA-256 `{data["cli"]}`', "",
    ]
    if live:
        lines += [f'Checker SHA-256 `{data["checker"]}`', ""]
    if "controls" in data:
        lines += control_table(data["controls"])
    lines += coverage(data["replay"], live)
    lines += ["", "## Refusal observations", ""]
    if "unavailable" in obs:
        lines.append(f'Process observations unavailable. {cell(obs["unavailable"])}')
    else:
        lines += observations(obs, live)
    lines += timings(latency, live)
    return "\n".join(lines) + "\n"


def observations(obs, live):
    lines = [
        f'**{obs["passed"]}/{obs["total"]} ({100 * obs["passed"] / obs["total"]:.2f}%)**'
        " benign inputs were refused as expected.",
        "No workload process started, stdout was empty and the test directory",
        "snapshot was unchanged in each case.",
        f'The positive process control used {obs["control"]}.',
    ]
    if live:
        lines.append(f'This includes {obs["guarded"]} policy and executor cases.')
    else:
        lines += [
            "Only unsupported syntax was measured. Cases requiring a successful",
            "checked run were skipped. The separate protocol fixture is excluded.",
        ]
    return lines


def timings(latency, live):
    lines = [
        "", "## Wall-clock latency", "",
        f'{latency["warmups"]} warmups and {latency["repetitions"]} measured launches per available command.',
        "Successful executions printed the same line. Times include process startup.",
        "", "| Execution | p50 (ms) | p95 (ms) |", "| --- | ---: | ---: |",
    ]
    for name, stats in latency["milliseconds"].items():
        if name != "proofbox refusal":
            lines.append(f'| {name} | {stats["50"]:.3f} | {stats["95"]:.3f} |')
    for name, reason in latency["unavailable"].items():
        lines += ["", f"{name} unavailable. {cell(reason)}"]
    if not live:
        stats = latency["milliseconds"]["proofbox refusal"]
        lines += [
            "", "Successful `proofbox run` latency is unavailable. A separate missing-checker",
            f'refusal took {stats["50"]:.3f} ms at p50 and {stats["95"]:.3f} ms at p95.',
            "That measurement includes no workload execution.",
        ]
    return lines
