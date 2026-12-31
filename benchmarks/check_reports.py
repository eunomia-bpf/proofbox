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


def check_reports(cli, checker, evidence):
    cases = {
        **CASES,
        "csv": Control("py", QUERY, "reads", "data"),
        "embedded-csv": Control("sh", f"python3 -c '{QUERY}'", "reads", "data"),
    }
    policies = POLICIES.copy()
    for name in ("readable", "classified"):
        rules, expected = POLICIES[name]
        policies[name] = (rules, {
            **expected, "csv": expected["python"], "embedded-csv": expected["embedded"],
        })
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
