"""Exercise the Rust bridge with a built checker, outside timed measurements."""

import argparse
import sys
import tempfile
from pathlib import Path

from controls import CASES, POLICIES, Control
from report import control_table
from run_benchmark import checker_controls

QUERY = '''import csv; import json
rows = list(csv.DictReader(open("data"), delimiter="|"))
counts = [row["count"] for row in rows]
print(json.dumps(sorted(counts, key=int), indent=2))'''

COLUMNS = 'print("report", "rows", len(open("data").read().splitlines()), sep=",")'

# Only the offset depends on the file. Losing that dependency would
# incorrectly allow the classified report.
OFFSET = '''import json; import statistics
samples = json.loads("[2, 3, 7]")
settings = json.load(open("data"))
print("median", statistics.median(samples[settings["warmups"]:]))'''

PAIRS = 'print(open("data").read().count("~~~") // 2)'

DISTINCT = '''import json
rows = map(json.loads, open("data"))
print(len(set(row["source"] for row in rows)))'''

FUNCTIONS = '''import ast
tree = ast.parse(open("data").read())
print([node.name for node in ast.walk(tree) if isinstance(node, ast.FunctionDef)])'''

REDIRECTED = {
    "line-range": Control("sh", "sed -n '1,20p' < data | awk '/^item/ {print $1}' >> out/report",
                          read="data", write="out/report"),
    "json-tool": Control("sh", "python3 -m json.tool data > out/report",
                         read="data", write="out/report"),
}


def check_reports(cli, checker, evidence):
    cases = {**CASES, **REDIRECTED}
    queries = {"csv": QUERY, "columns": COLUMNS, "offset": OFFSET, "pairs": PAIRS,
               "distinct": DISTINCT, "functions": FUNCTIONS}
    for key, source in queries.items():
        cases[key] = Control("py", source, read="data")
        cases[f"embedded-{key}"] = Control("sh", f"python3 -c '{source}'", read="data")
    policies = POLICIES.copy()
    for name in ("readable", "classified"):
        rules, expected = POLICIES[name]
        decisions = expected.copy()
        for key in queries:
            decisions[key] = expected["python"]
            decisions[f"embedded-{key}"] = expected["embedded"]
        policies[name] = (rules, decisions)
    # Remove each permission independently from the read/write policy.
    policies["write-only"] = ("read_allow: []\nwrite_allow: [out]\n", {})
    for name in ("readable", "writable", "write-only"):
        rules, expected = policies[name]
        verdict = "PROVED" if name == "writable" else "VIOLATION"
        policies[name] = (rules, {**expected, **dict.fromkeys(REDIRECTED, verdict)})
    return checker_controls(cli, checker, evidence, cases=cases, policies=policies)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verish", type=Path, required=True)
    parser.add_argument("--checker", type=Path, required=True)
    args = parser.parse_args()
    evidence = Path(tempfile.mkdtemp(prefix="verish-controls-"))
    print(f"Raw evidence in {evidence}", file=sys.stderr)
    results = check_reports(args.verish.resolve(strict=True), args.checker.resolve(strict=True),
                            evidence)
    print("\n".join(control_table(results)))
