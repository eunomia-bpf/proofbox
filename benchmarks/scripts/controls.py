"""Small, analysis-only policy comparisons outside the measured corpus."""

from dataclasses import dataclass


@dataclass(frozen=True)
class Control:
    kind: str
    source: str
    reads: tuple[str, ...] = ()
    write: str | None = None

    def validate(self, report, expected, cwd):
        verdict = report["verdict"]
        if (self.reads or self.write) and verdict == "OPAQUE":
            return
        if verdict != expected:
            raise ValueError(f"expected {expected}, got {verdict}: {report['reason']}")
        if verdict != "PROVED":
            return
        outputs = (self.write,) if self.write else ()
        for effect, operands in (("reads", self.reads), ("writes", outputs)):
            if not operands:
                continue
            paths = {cwd / p for p in report["effects"][effect]}
            for operand in operands:
                if cwd / operand not in paths:
                    raise ValueError(f"missing {effect} entry for {operand}")


QUERY = 'lines = open("data").read().splitlines(); print(lines[0])'
CASES = {
    "echo": Control("sh", "echo ready"),
    "read": Control("sh", "cat data", reads=("data",)),
    "redirect": Control("sh", "echo ready > out/report", write="out/report"),
    "python": Control("py", QUERY, reads=("data",)),
    "embedded": Control("sh", f"python3 -c '{QUERY}'", reads=("data",)),
}

# Keep the inputs fixed while changing one relevant permission per comparison.
POLICIES = {
    "readable": ("read_allow: [.]\n", {
        "echo": "PROVED", "read": "PROVED", "redirect": "VIOLATION",
        "python": "PROVED", "embedded": "PROVED",
    }),
    "no-access": ("read_allow: []\n", {"read": "VIOLATION"}),
    "writable": ("read_allow: [.]\nwrite_allow: [out]\n", {"redirect": "PROVED"}),
    "classified": ("read_allow: [.]\nsecret_paths: [data]\n", {
        "python": "VIOLATION", "embedded": "VIOLATION",
    }),
}
