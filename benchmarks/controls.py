"""Small, analysis-only policy comparisons outside the measured corpus."""

from dataclasses import dataclass


@dataclass(frozen=True)
class Control:
    kind: str
    source: str
    read: str | None = None
    write: str | None = None

    def validate(self, report, expected, cwd):
        verdict = report["verdict"]
        if (self.read or self.write) and verdict == "OPAQUE":
            return
        if verdict != expected:
            raise ValueError(f"expected {expected}, got {verdict}: {report['reason']}")
        if verdict != "PROVED":
            return
        for effect, operand in (("reads", self.read), ("writes", self.write)):
            if operand is None:
                continue
            paths = {cwd / p for p in report["effects"][effect]}
            if cwd / operand not in paths:
                raise ValueError(f"missing {effect} entry for {operand}")


QUERY = 'lines = open("data").read().splitlines(); print(lines[0])'
CASES = {
    "echo": Control("sh", "echo ready"),
    "read": Control("sh", "cat data", read="data"),
    "redirect": Control("sh", "echo ready > out/report", write="out/report"),
    "python": Control("py", QUERY, read="data"),
    "embedded": Control("sh", f"python3 -c '{QUERY}'", read="data"),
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
