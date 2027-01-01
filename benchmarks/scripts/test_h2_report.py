"""Check the 2026-H2 extractor and report accounting on small fixtures."""

import json
import tempfile
import unittest
from pathlib import Path

import h2_extract
from h2_report import bucket, render, summarize


def _write(path, rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("".join(json.dumps(row) + "\n" for row in rows))


class Extraction(unittest.TestCase):
    def test_openai_and_nebius_and_tb21(self):
        with tempfile.TemporaryDirectory() as tmp:
            source = Path(tmp)
            _write(source / "miniswe_rebench_2026_12_raw.jsonl", [
                {"task_name": "repo/task-1", "messages": [
                    {"role": "assistant", "tool_calls": [
                        {"function": {"name": "bash",
                                      "arguments": json.dumps({"command": "pwd && ls"})}},
                        {"function": {"name": "bash",
                                      "arguments": json.dumps({"command": "  "})}},
                        {"function": {"name": "other",
                                      "arguments": json.dumps({"command": "nope"})}},
                    ]},
                ]},
            ])
            _write(source / "nebius_longtail_2026_10_raw.jsonl", [
                {"instance_id": "repo/task-2", "trajectory": json.dumps({
                    "events": [
                        {"type": "tool_call", "input": {"command": "git status"}},
                        {"type": "assistant_message", "content": "hi"},
                    ]})},
            ])
            (source / "tb21_traces").mkdir()
            (source / "tb21_traces" / "task__id.trajectory.json").write_text(json.dumps(
                {"steps": [{"tool_calls": [
                    {"function_name": "bash_command",
                     "arguments": {"keystrokes": "pwd\n"}},
                    {"function_name": "mark_task_complete",
                     "arguments": {"keystrokes": "done\n"}},
                ]}]}))
            datasets = h2_extract.extract(source)
            self.assertEqual(
                [(r["instance"], r["source"])
                 for r in datasets["miniswe-rebench-2026-12"]],
                [("repo/task-1", "pwd && ls")])
            self.assertEqual(
                [r["source"] for r in datasets["nebius-longtail-2026-10"]],
                ["git status"])
            self.assertEqual(
                [r["source"] for r in datasets["tb21-traces"]], ["pwd"])
            # Datasets without trajectory bodies report zero records.
            for name in ("swe-rebench-2026-07", "swe-promax-2026-12",
                         "tbench-science-2026-10"):
                self.assertEqual(datasets[name], [])

    def test_jetbrains_actions(self):
        rows = [{"instance_id": "inst", "messages": json.dumps([
            {"extra": {"actions": [{"command": "ls -la"}, {"command": ""}]}},
            {"content": "no actions"},
        ])}]
        self.assertEqual(
            [r["source"] for r in h2_extract._jetbrains(rows, "c")], ["ls -la"])


class Report(unittest.TestCase):
    def test_summarize_and_render(self):
        with tempfile.TemporaryDirectory() as tmp:
            evidence = Path(tmp)
            _write(evidence / "demo.input.jsonl", [
                {"kind": "sh", "source": "pwd"},
                {"kind": "sh", "source": "pwd"},
                {"kind": "sh", "source": "python - <<'PY'\nprint(1)\nPY"},
            ])
            _write(evidence / "demo.reports.jsonl", [
                {"version": 1, "verdict": "PROVED", "reason": "effects within policy"},
                {"version": 1, "verdict": "PROVED", "reason": "effects within policy"},
                {"version": 1, "verdict": "OPAQUE",
                 "reason": "unsupported shell metacharacter"},
            ])
            datasets, total = summarize(evidence, ["demo"])
            self.assertEqual(dict(total), {"PROVED": 2, "OPAQUE": 1})
            self.assertEqual(datasets[0]["distinct"], 2)
            self.assertEqual(dict(datasets[0]["distinct_counts"]),
                             {"PROVED": 1, "OPAQUE": 1})
            output = render(datasets, total)
            self.assertIn("| demo | 3 | 2 | 0 | 1 | 66.67% |", output)
            self.assertIn("unsupported shell syntax (metacharacter)", output)

    def test_inconsistent_duplicate_is_error(self):
        with tempfile.TemporaryDirectory() as tmp:
            evidence = Path(tmp)
            _write(evidence / "demo.input.jsonl", [
                {"kind": "sh", "source": "pwd"},
                {"kind": "sh", "source": "pwd"},
            ])
            _write(evidence / "demo.reports.jsonl", [
                {"version": 1, "verdict": "PROVED", "reason": "effects within policy"},
                {"version": 1, "verdict": "OPAQUE", "reason": "glob argument"},
            ])
            with self.assertRaises(ValueError):
                summarize(evidence, ["demo"])

    def test_buckets_are_generic(self):
        self.assertEqual(bucket("unsupported command"), "unmodeled external tool")
        self.assertEqual(bucket("unsupported expansion"), "parameter expansion")
        self.assertEqual(bucket("embedded Python: unsupported module"),
                         "embedded Python construct")
        self.assertEqual(bucket("unsupported or unparsed program"),
                         "checker: unparsed program")
        self.assertEqual(bucket("unsupported git subcommand or flags"),
                         "unsupported construct: git subcommand or flags")
        self.assertEqual(bucket("read outside policy"),
                         "policy violation: read outside policy")


if __name__ == "__main__":
    unittest.main()
