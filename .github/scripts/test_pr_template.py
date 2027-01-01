"""Exercise the same template and allowlist used by the description check."""

import unittest

from check_pr_template import SOURCE, TEMPLATE, check, requirements, sections


def body(source):
    fields = sections(TEMPLATE.read_text())
    fields[SOURCE] = [source]
    return "\n\n".join(
        heading + "\n\n" + ("\n".join(lines) or "Details")
        for heading, lines in fields.items()
    ).replace("- [ ]", "- [x]")


class RequirementSource(unittest.TestCase):
    def test_allowlist(self):
        for key, quote in requirements().items():
            with self.subTest(key=key):
                check(body("\n".join([key, *quote])))

    def test_link_and_multiple_citations(self):
        check(body("[`V-065`](docs/REQUIREMENTS_ALLOWLIST.md)\r\n\r\n"
                   "> 必须端到端验证\r\n\r\n`V-077`\r\n> 对，就 proofbox"))

    def test_invalid_sources(self):
        correct = "V-065\n> 必须端到端验证"
        for source in [
            "", "V-065", "> 必须端到端验证", "<!-- " + correct + " -->",
            "V-000\n> 必须端到端验证", "V-077\n> 必须端到端验证",
            "V-065\n> 必须端到端", correct + "!", correct + "\n> extra",
            correct + "\nV-077", correct + "\nV-000\n> extra",
            "V-069\n" + requirements()["V-069"][0],
            "unlisted\n" + SOURCE + "\n" + correct,
        ]:
            with self.subTest(source=source), self.assertRaises(SystemExit):
                check(body(source))

    def test_checklist_and_other_sections(self):
        valid = body("V-065\n> 必须端到端验证")
        for invalid in [valid.replace("[x]", "[ ]"), valid.replace("Details", "V-000"),
                        valid.replace("Details", "")]:
            with self.assertRaises(SystemExit):
                check(invalid)
