"""Extract shell commands from raw 2026-H2 trajectory files.

Read-only on the raw datasets. Writes one JSON Lines file per dataset
with ``kind``/``source`` records (plus ``corpus``/``instance`` metadata)
suitable for ``proofbox replay``.

The raw files live outside this repository. Point ``--source`` at the
directory holding them; the defaults below name the files as delivered.
Datasets that carry no trajectory bodies (empty file, leaderboard
summary, or an index of archived members) yield zero records and are
reported, never silently skipped.

Extraction rules, per format:

- ``messages`` as a list of OpenAI-style messages (miniswe-rebench,
  swe-at-scale): assistant ``tool_calls`` whose function is ``bash``;
  the command is the ``command`` field of the JSON ``arguments``.
- ``messages`` as a JSON string (jetbrains-swe-pro): response objects
  carrying ``extra.actions[].command``.
- ``trajectory`` as a JSON string (nebius-longtail): events of type
  ``tool_call``; the command is ``input.command``.
- ``tb21_traces/*.trajectory.json``: steps' ``tool_calls`` with
  ``function_name == "bash_command"``; the command is
  ``arguments.keystrokes`` with one trailing newline removed.
  Non-bash tool calls (e.g. ``mark_task_complete``) are not commands.
"""

import argparse
import json
from pathlib import Path


def _emit(corpus, instance, source):
    if source and source.strip():
        return {"corpus": corpus, "instance": instance, "kind": "sh", "source": source}
    return None


def _lines(path):
    with open(path, encoding="utf-8", errors="replace") as handle:
        return [json.loads(line) for line in handle if line.strip()]


def _openai(rows, corpus, instance_key):
    out = []
    for row in rows:
        for message in row.get("messages") or []:
            if not isinstance(message, dict) or message.get("role") != "assistant":
                continue
            for call in message.get("tool_calls") or []:
                function = call.get("function") or {}
                if function.get("name") != "bash":
                    continue
                try:
                    arguments = json.loads(function.get("arguments") or "{}")
                except ValueError:
                    continue
                record = _emit(corpus, row.get(instance_key) or "", arguments.get("command", ""))
                if record:
                    out.append(record)
    return out


def _jetbrains(rows, corpus):
    out = []
    for row in rows:
        try:
            messages = json.loads(row["messages"])
        except (KeyError, TypeError, ValueError):
            continue
        for message in messages:
            if not isinstance(message, dict) or not isinstance(message.get("extra"), dict):
                continue
            for action in message["extra"].get("actions") or []:
                record = _emit(corpus, row.get("instance_id", ""), action.get("command", ""))
                if record:
                    out.append(record)
    return out


def _nebius(rows, corpus):
    out = []
    for row in rows:
        try:
            trajectory = json.loads(row["trajectory"])
        except (KeyError, TypeError, ValueError):
            continue
        for event in trajectory.get("events") or []:
            if event.get("type") == "tool_call" and isinstance(event.get("input"), dict):
                record = _emit(corpus, row.get("instance_id", ""), event["input"].get("command", ""))
                if record:
                    out.append(record)
    return out


def _tb21(directory, corpus):
    out = []
    for path in sorted(directory.glob("*.trajectory.json")):
        with open(path, encoding="utf-8") as handle:
            steps = json.load(handle).get("steps") or []
        for step in steps:
            for call in step.get("tool_calls") or []:
                if call.get("function_name") != "bash_command":
                    continue
                keystrokes = (call.get("arguments") or {}).get("keystrokes", "")
                if keystrokes.endswith("\n"):
                    keystrokes = keystrokes[:-1]
                record = _emit(corpus, path.stem, keystrokes)
                if record:
                    out.append(record)
    return out


def extract(source):
    """Return ``{name: [records]}`` for every known 2026-H2 dataset."""
    def rows(name):
        path = source / name
        return _lines(path) if path.is_file() and path.stat().st_size else []

    datasets = {
        "miniswe-rebench-2026-12": _openai(
            rows("miniswe_rebench_2026_12_raw.jsonl"), "miniswe-rebench-2026-12", "task_name"),
        "swe-at-scale-2026-12": _openai(
            rows("swe_at_scale_2026_12_raw.jsonl"), "swe-at-scale-2026-12", "trajectory_id"),
        "jetbrains-swe-pro-2026-10": _jetbrains(
            rows("jetbrains_swe_pro_2026_10_raw.jsonl"), "jetbrains-swe-pro-2026-10"),
        "nebius-longtail-2026-10": _nebius(
            rows("nebius_longtail_2026_10_raw.jsonl"), "nebius-longtail-2026-10"),
        "tb21-traces": _tb21(source / "tb21_traces", "tb21-traces"),
        # No trajectory bodies in any of these: empty file, leaderboard
        # summary, or an index pointing at archived members.
        "swe-rebench-2026-07": [],
        "swe-promax-2026-12": [],
        "tbench-science-2026-10": [],
    }
    return datasets


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True,
                        help="directory holding the raw 2026-H2 files (read-only)")
    parser.add_argument("--output", type=Path, required=True,
                        help="directory for the extracted JSON Lines files")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    for name, records in extract(args.source).items():
        path = args.output / f"{name}.jsonl"
        path.write_text("".join(json.dumps(record) + "\n" for record in records),
                        encoding="utf-8")
        instances = len({record["instance"] for record in records})
        distinct = len({record["source"] for record in records})
        print(f"{name}: {len(records)} commands, {instances} instances, "
              f"{distinct} distinct sources -> {path}")


if __name__ == "__main__":
    main()
