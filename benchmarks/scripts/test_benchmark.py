"""Check corpus and report accounting without claiming proof results."""

import unittest

from report import coverage, timings
from run_benchmark import MISSING, corpus, summarize


def row(verdict, reason=""):
    return dict(version=1, verdict=verdict, reason=reason)


class Accounting(unittest.TestCase):
    def test_corpus(self):
        files = corpus()
        self.assertEqual({key: size for key, (_, size) in files.items()},
                         {"sh": 654, "py": 253, "mixed": 137})

    def test_missing_checker(self):
        rows = [row("OPAQUE", "syntax"), row("OPAQUE", MISSING + " absent")]
        counts, reasons = summarize(rows, 2, False)
        self.assertEqual(counts, {"OPAQUE": 1, "unavailable": 1})
        self.assertEqual(reasons, {"syntax": 1})
        with self.assertRaises(ValueError):
            summarize([row("PROVED")], 1, False)

    def test_all_verdicts_contribute_to_denominator(self):
        rows = [row("PROVED"), row("VIOLATION"), row("OPAQUE", "a|b")]
        counts, reasons = summarize(rows, 3, True)
        summary = dict(policy="test", category="py", size=3, counts=counts, reasons=reasons)
        output = coverage([summary], True)
        self.assertIn("| test | py | 3 | 1 | 1 | 1 | 33.33% |", output)
        self.assertIn("| a&#124;b | 1 |", output)

    def test_policy_totals_sum_categories(self):
        first = dict(policy="a", category="sh", size=2,
                     counts={"PROVED": 1, "VIOLATION": 1},
                     reasons={"syntax": 1})
        second = dict(policy="a", category="py", size=2,
                      counts={"PROVED": 1, "OPAQUE": 1},
                      reasons={"syntax": 1})
        output = coverage([first, second], True)
        self.assertIn("| a | 4 | 2 | 1 | 1 | 50.00% |", output)

    def test_invalid_replay(self):
        for rows in ([], [row("PROVED")] * 2, [row("unknown")]):
            with self.assertRaises(ValueError):
                summarize(rows, 1, True)

    def test_top_ten_across_policies(self):
        reasons = {str(i): i for i in range(1, 12)}
        summary = dict(policy="test", category="py", size=66,
                       counts={"OPAQUE": 66}, reasons=reasons)
        output = coverage([summary, summary], True)
        self.assertIn("| 11 | 22 |", output)
        self.assertNotIn("| 1 | 2 |", output)

    def test_refusal_timing_is_separate(self):
        latency = dict(warmups=5, repetitions=50, unavailable={"bwrap": "missing"},
                       milliseconds={"proofbox refusal": {"50": 1, "95": 2}})
        output = "\n".join(timings(latency, False))
        self.assertIn("bwrap unavailable", output)
        self.assertIn("refusal took 1.000 ms", output)
        self.assertNotIn("| proofbox", output)
