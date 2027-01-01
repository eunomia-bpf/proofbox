"""Run the Lean package's compile-time audit and build its checker."""

import argparse
import subprocess
from pathlib import Path


def check(package):
    if not (package / "lean-toolchain").is_file():
        raise SystemExit(f"Missing Lean toolchain in {package}")
    subprocess.run(["lake", "build"], cwd=package, check=True)
    subprocess.run(["lake", "build", "proofbox-check"], cwd=package, check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("package", type=Path, help="Lake package directory")
    check(parser.parse_args().package)
