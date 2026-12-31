"""Report source size for review, counting physical and nonblank lines."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def measure(directory):
    files = sorted((ROOT / directory).rglob("*.rs"))
    physical = nonblank = 0
    for path in files:
        lines = path.read_text().splitlines()
        physical += len(lines)
        nonblank += sum(bool(line.strip()) for line in lines)
    print(f"{directory}  {len(files)} files  {physical} lines  {nonblank} nonblank")


if __name__ == "__main__":
    measure("src")
    measure("tests")
