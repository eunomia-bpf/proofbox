"""Check a pull request body against the repository's Markdown template."""

import argparse
import json
import os
import re
from pathlib import Path

TEMPLATE = Path(__file__).parents[1] / "pull_request_template.md"


def sections(text):
    text = re.sub(r"<!--.*?-->", "", text, flags=re.S)
    current = None
    result = {}
    for line in text.splitlines():
        if line.startswith("## "):
            current = line.strip()
            result[current] = []
        elif current and line.strip():
            result[current].append(line.strip())
    return result


def check(body):
    expected = sections(TEMPLATE.read_text())
    actual = sections(body)
    if list(actual)[:1] != list(expected)[:1]:
        raise SystemExit("Start with the requirement source.")
    for heading in expected:
        if not actual.get(heading):
            raise SystemExit(f"Missing or empty section {heading}")
    checklist = actual["## Checklist"]
    for item in expected["## Checklist"]:
        if item.replace("[ ]", "[x]") not in checklist:
            raise SystemExit(f"Review the checklist item {item}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("body", type=Path, nargs="?")
    args = parser.parse_args()
    if args.body:
        check(args.body.read_text())
    else:
        event = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text())
        check(event["pull_request"]["body"] or "")
