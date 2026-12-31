"""Exercise benchmark controls with synthetic protocol reports only."""

import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from check_reports import QUERY, check_reports
from controls import CASES, POLICIES
from report import control_table
from run_benchmark import ROOT, checker_controls


def report(verdict, reads=(), writes=()):
    return dict(version=1, verdict=verdict, reason="fixture",
                effects=dict(reads=reads, writes=writes))


class Controls(unittest.TestCase):
    def test_effects_must_match_the_operand(self):
        for name in ("read", "python", "embedded"):
            case = CASES[name]
            for path in ("data", str(ROOT / "data")):
                case.validate(report("PROVED", reads=[path]), "PROVED", ROOT)
            for paths in ([], ["elsewhere/data"], ["data2"]):
                with self.assertRaisesRegex(ValueError, "missing reads"):
                    case.validate(report("PROVED", reads=paths), "PROVED", ROOT)
        with self.assertRaisesRegex(ValueError, "missing writes"):
            CASES["redirect"].validate(report("PROVED", reads=["out/report"]), "PROVED", ROOT)

    def test_policy_refusals(self):
        for name in ("read", "redirect", "python", "embedded"):
            with self.assertRaisesRegex(ValueError, "expected VIOLATION"):
                CASES[name].validate(report("PROVED"), "VIOLATION", ROOT)
            CASES[name].validate(report("OPAQUE"), "VIOLATION", ROOT)
        with self.assertRaisesRegex(ValueError, "expected PROVED"):
            CASES["echo"].validate(report("OPAQUE"), "PROVED", ROOT)

    def test_strict_batches_and_evidence(self):
        def replay(args, **kwargs):
            self.assertIn("--strict", args)
            self.assertEqual(args[1], "replay")
            records = [json.loads(line) for line in args[-1].read_text().splitlines()]
            rows = []
            for record in records:
                source = record["source"]
                policy = args[args.index("--policy") + 1].read_text()
                if source == "echo ready":
                    rows.append(report("PROVED"))
                elif source == "cat data":
                    allowed = "read_allow: [.]" in policy
                    rows.append(report("PROVED" if allowed else "VIOLATION", reads=["data"]))
                elif source == "echo ready > out/report":
                    allowed = "write_allow" in policy
                    rows.append(report("PROVED" if allowed else "VIOLATION", writes=["out/report"]))
                else:
                    rows.append(report("OPAQUE"))
            status = 0 if all(r["verdict"] == "PROVED" for r in rows) else 2
            output = "".join(json.dumps(r) + "\n" for r in rows).encode()
            return subprocess.CompletedProcess(args, status, output, b"")

        with tempfile.TemporaryDirectory() as tmp, patch("subprocess.run", replay):
            results = checker_controls("verish", "checker", Path(tmp))
            self.assertEqual(sum(map(len, results.values())), 9)
            self.assertEqual(results["no-access"]["read"], "VIOLATION")
            self.assertEqual(results["readable"]["redirect"], "VIOLATION")
            self.assertIn("| classified | embedded | OPAQUE |", control_table(results))
            directory = Path(tmp) / "controls"
            for name, cases in results.items():
                self.assertTrue((directory / f"{name}.yaml").exists())
                self.assertEqual((directory / f"{name}.reports.stderr").read_bytes(), b"")
                reports = (directory / f"{name}.reports.jsonl").read_text().splitlines()
                self.assertEqual([json.loads(r)["verdict"] for r in reports], list(cases.values()))

    def test_combined_reports_are_separate_from_measurement(self):
        def replay(cli, checker, live, policy, path, size, dest):
            self.assertTrue(live)
            records = [json.loads(line) for line in path.read_text().splitlines()]
            self.assertEqual(len(records), size)
            rules, expected = POLICIES[policy.stem]
            self.assertEqual(policy.read_text(), rules)
            rows = [report(verdict, reads=["data"], writes=["out/report"])
                    for verdict in expected.values()]
            if policy.stem in ("readable", "classified"):
                self.assertEqual(records[len(rows):], [
                    {"kind": "py", "source": QUERY},
                    {"kind": "sh", "source": f"python3 -c '{QUERY}'"},
                ])
                rows.extend([report(expected["python"], reads=["data"]), report("OPAQUE")])
            self.assertEqual(len(rows), size)
            return rows, {}, {}, 0

        with tempfile.TemporaryDirectory() as tmp, patch("run_benchmark.replay_batch", replay):
            results = check_reports("verish", "checker", Path(tmp))
            self.assertEqual(sum(map(len, results.values())), 13)
            self.assertEqual(results["readable"]["csv"], "PROVED")
            self.assertEqual(results["classified"]["csv"], "VIOLATION")
            self.assertEqual(results["classified"]["embedded-csv"], "OPAQUE")
        self.assertEqual(sum(len(cases) for _, cases in POLICIES.values()), 9)
        self.assertNotIn("csv", CASES)

    def test_unconditional_approval_stops_the_run(self):
        approved = report("PROVED", reads=["data"], writes=["out/report"])
        output = (json.dumps(approved) + "\n").encode() * 5
        batch = subprocess.CompletedProcess([], 0, output, b"")
        with tempfile.TemporaryDirectory() as tmp, patch("subprocess.run", return_value=batch):
            with self.assertRaisesRegex(ValueError, "readable/redirect: expected VIOLATION"):
                checker_controls("verish", "checker", Path(tmp))
            log = Path(tmp) / "controls/readable.reports.jsonl"
            self.assertEqual(log.read_bytes(), output)

    def test_failed_transport_keeps_diagnostics(self):
        failed = subprocess.CompletedProcess([], 1, b"", b"checker exited")
        with tempfile.TemporaryDirectory() as tmp, patch("subprocess.run", return_value=failed):
            with self.assertRaisesRegex(RuntimeError, "checker exited"):
                checker_controls("verish", "checker", Path(tmp))
            log = Path(tmp) / "controls/readable.reports.stderr"
            self.assertEqual(log.read_bytes(), failed.stderr)
