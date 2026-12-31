"""Check the workspace lint configuration used by Cargo and Clippy."""

import argparse
import tomllib
from copy import deepcopy
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def check(manifest):
    if manifest.get("lints", {}).get("workspace") is not True:
        raise ValueError("The package must inherit workspace lints")
    lints = manifest.get("workspace", {}).get("lints", {})
    for group, names in (
        ("rust", ("unsafe_code", "unsafe_op_in_unsafe_fn")),
        ("clippy", ("unwrap_used", "expect_used")),
    ):
        for name in names:
            if lints.get(group, {}).get(name) != "deny":
                raise ValueError(f"Expected deny for {group}.{name}")


def self_test(manifest):
    for table, key in [
        (("lints",), "workspace"),
        (("workspace", "lints", "rust"), "unsafe_code"),
        (("workspace", "lints", "clippy"), "unwrap_used"),
    ]:
        changed = deepcopy(manifest)
        section = changed
        for name in table:
            section = section[name]
        del section[key]
        try:
            check(changed)
        except ValueError:
            continue
        raise AssertionError(f"Accepted missing {key}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    manifest = tomllib.loads((ROOT / "Cargo.toml").read_text())
    check(manifest)
    if args.self_test:
        self_test(manifest)
    print("Rust workspace lint settings checked")
