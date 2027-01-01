"""Check the pull request template and its verbatim requirement citations."""

import argparse
import json
import os
import re
from pathlib import Path

TEMPLATE = Path(__file__).parents[1] / "pull_request_template.md"
ALLOWLIST = TEMPLATE.parents[1] / "docs/REQUIREMENTS_ALLOWLIST.md"
SOURCE = "## Requirement Source (Verbatim Human Quote)"
ID = r"V-[0-9]{3}"


def requirements():
    entries = {}
    for section in ALLOWLIST.read_text(encoding="utf-8").split("\n### ")[1:]:
        key = section.split()[0]
        lines = [s.rstrip() for s in section.splitlines() if s.startswith("> ")]
        if not re.fullmatch(ID, key) or key in entries or not lines:
            raise SystemExit(f"Invalid allowlist entry {key}")
        entries[key] = lines
    return entries


def sections(text):
    text = re.sub(r"<!--.*?-->", "", text, flags=re.S)
    current = None
    result = {}
    for line in text.splitlines():
        if line.startswith("## "):
            current = line.strip()
            if current in result:
                raise SystemExit(f"Duplicate section {current}")
            result[current] = []
        elif current and line.strip():
            result[current].append(line.strip())
    return result


def citations(lines, entries):
    # Accept a bare ID, inline code or a Markdown link to the requirement.
    index = 0
    while index < len(lines):
        label = re.fullmatch(r"\[([^]]+)\]\([^)]+\)", lines[index])
        key = label[1] if label else lines[index]
        if key.startswith("`") and key.endswith("`"):
            key = key[1:-1]
        if key not in entries:
            raise SystemExit("Expected a requirement ID from docs/REQUIREMENTS_ALLOWLIST.md")
        index += 1
        quote = entries[key]
        if lines[index:index + len(quote)] != quote:
            raise SystemExit(f"Copy the complete blockquote for {key} verbatim.")
        index += len(quote)


def check(body):
    expected = sections(TEMPLATE.read_text())
    actual = sections(body)
    if next(iter(actual), None) != SOURCE:
        raise SystemExit("Start with the requirement source.")
    for heading in expected:
        if not actual.get(heading):
            raise SystemExit(f"Missing or empty section {heading}")
    entries = requirements()
    citations(actual[SOURCE], entries)
    for key in re.findall(r"\bV-[0-9]+\b", body):
        if key not in entries:
            raise SystemExit(f"Unknown requirement {key}")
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
