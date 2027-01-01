"""Replay source as data. Time only a fixed, independent echo command."""

import argparse
import hashlib
import json
import math
import os
import platform
import shutil
import subprocess
import sys
import tempfile
import time
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path

import controls
from report import markdown

HERE = Path(__file__).resolve().parents[1]
ROOT = HERE.parent
TRACES = HERE / "traces/repo"
POLICIES = HERE / "policies"
ENV = {"PATH": "/usr/bin:/bin", "LC_ALL": "C"}
MISSING = "cannot start proofbox-check:"
WARMUPS = 5


def corpus():
    seen = set()
    files = {}
    for category in ("sh", "py", "mixed"):
        path = TRACES / f"{category}.jsonl"
        rows = path.read_text().splitlines()
        if not rows:
            raise ValueError(f"empty corpus: {path}")
        for i, line in enumerate(rows, 1):
            row = json.loads(line)
            kind = "py" if category == "py" else "sh"
            if (set(row) != {"kind", "source"} or row["kind"] != kind
                    or not isinstance(row["source"], str) or not row["source"].strip()):
                raise ValueError(f"invalid input at {path}:{i}")
            key = (kind, row["source"])
            if key in seen:
                raise ValueError(f"duplicate input at {path}:{i}")
            seen.add(key)
        files[category] = (path, len(rows))
    return files


def summarize(rows, expected, live):
    if len(rows) != expected:
        raise ValueError(f"expected {expected} reports, received {len(rows)}")
    counts = Counter()
    reasons = Counter()
    for row in rows:
        verdict, reason = row["verdict"], row["reason"]
        if row["version"] != 1 or verdict not in ("PROVED", "VIOLATION", "OPAQUE"):
            raise ValueError("unexpected replay response")
        if not live and verdict != "OPAQUE":
            raise ValueError("unexpected decision without checker")
        if not live and reason.startswith(MISSING):
            counts["unavailable"] += 1
        else:
            counts[verdict] += 1
            if verdict == "OPAQUE":
                reasons[reason] += 1
    return counts, reasons


def replay_batch(cli, checker, live, policy, path, size, dest, *, cwd=ROOT):
    args = [cli, "replay", "--policy", policy, "--checker", checker]
    if live:
        args.append("--strict")
    start = time.perf_counter_ns()
    result = subprocess.run([*args, path], cwd=cwd, env=ENV, capture_output=True,
                            stdin=subprocess.DEVNULL, timeout=300)
    elapsed = time.perf_counter_ns() - start
    dest.write_bytes(result.stdout)
    dest.with_suffix(".stderr").write_bytes(result.stderr)
    if result.returncode not in (0, 2):
        raise RuntimeError(f"replay failed for {dest.name}: {result.stderr!r}")
    rows = [json.loads(line) for line in result.stdout.splitlines()]
    counts, reasons = summarize(rows, size, live)
    if (result.returncode == 0) != (counts["PROVED"] == size):
        raise ValueError(f"verdict and status disagree for {dest.name}")
    return rows, counts, reasons, elapsed


def checker_controls(cli, checker, evidence, *, cases=controls.CASES, policies=controls.POLICIES):
    directory = evidence / "controls"
    directory.mkdir()
    results = {}
    for name, (rules, expected) in policies.items():
        policy = directory / f"{name}.yaml"
        policy.write_text(rules)
        path = directory / f"{name}.inputs.jsonl"
        path.write_text("".join(
            json.dumps(dict(kind=cases[key].kind, source=cases[key].source)) + "\n"
            for key in expected
        ))
        dest = directory / f"{name}.reports.jsonl"
        rows, _, _, _ = replay_batch(cli, checker, True, policy, path, len(expected), dest)
        results[name] = {}
        for key, row in zip(expected, rows, strict=True):
            try:
                cases[key].validate(row, expected[key], ROOT)
            except ValueError as exc:
                raise ValueError(f"checker control {name}/{key}: {exc} (see {dest})") from exc
            results[name][key] = row["verdict"]
    return results


def replay(cli, checker, live, evidence):
    files = corpus()
    summaries = []
    for name in ("readonly", "workspace-write", "no-net-no-secrets"):
        policy = POLICIES / f"{name}.yaml"
        for category, (path, size) in files.items():
            dest = evidence / f"{policy.stem}-{category}.jsonl"
            _, counts, reasons, elapsed = replay_batch(
                cli, checker, live, policy, path, size, dest,
            )
            summaries.append(dict(policy=policy.stem, category=category, size=size,
                                  counts=counts, reasons=reasons, elapsed_ns=elapsed))
    return summaries


def refusals(cli, checker, evidence):
    if not shutil.which("strace", path=ENV["PATH"]):
        return {"unavailable": "strace missing"}
    probe = subprocess.run(["strace", "-qq", "-o", "/dev/null", "--", "true"],
                           env=ENV, capture_output=True, timeout=10)
    if probe.returncode:
        return {"unavailable": probe.stderr.decode().strip() or "strace control failed"}
    script = ROOT / "tests" / "redteam" / "refusals.py"
    args = [sys.executable, script, "--proofbox", cli, "--checker", checker,
            "--evidence", evidence / "observations"]
    result = subprocess.run(args, env=ENV, capture_output=True, timeout=180)
    (evidence / "refusals.json").write_bytes(result.stdout)
    (evidence / "refusals.stderr").write_bytes(result.stderr)
    if result.returncode:
        raise RuntimeError(f"refusal observations failed, see {evidence}: {result.stderr!r}")
    report = json.loads(result.stdout)
    return {key: report[key] for key in ("control", "passed", "total", "guarded")}


def measure(cli, checker, live, repetitions):
    executable = shutil.which("echo", path=ENV["PATH"])
    if not executable:
        raise RuntimeError("echo missing from benchmark PATH")
    echo = [executable, "ready"]
    run = [cli, "run", "--policy", POLICIES / "readonly.yaml", "--checker", checker,
           "-c", "echo ready"]
    commands = {
        "native": echo,
        "proofbox run" if live else "proofbox refusal": run,
        "bwrap": ["bwrap", "--ro-bind", "/", "/", "--unshare-net", "--", *echo],
        "strace": ["strace", "-f", "-qq", "-o", "/dev/null", "--", *echo],
    }
    samples = {name: [] for name in commands}
    unavailable = {}
    order = list(commands)
    for i in range(WARMUPS + repetitions):
        for name in order:
            if name in unavailable:
                continue
            start = time.perf_counter_ns()
            try:
                result = subprocess.run(commands[name], cwd=ROOT, env=ENV, timeout=10,
                                        stdin=subprocess.DEVNULL, capture_output=True)
            except FileNotFoundError:
                if name not in ("bwrap", "strace"):
                    raise
                unavailable[name] = "executable missing"
                continue
            ns = time.perf_counter_ns() - start
            if name == "proofbox refusal":
                valid = (result.returncode == 1 and not result.stdout
                         and result.stderr.startswith(f"Error: run rejected: {MISSING}".encode()))
            else:
                valid = result.returncode == 0 and result.stdout == b"ready\n"
            if not valid:
                if i == 0 and name in ("bwrap", "strace"):
                    unavailable[name] = result.stderr.decode().strip() or "control failed"
                    continue
                raise RuntimeError(f"unexpected {name} result: {result!r}")
            samples[name].append(ns)
        order = order[1:] + order[:1]
    stats = {}
    for name, values in samples.items():
        if name in unavailable:
            continue
        ordered = sorted(values[WARMUPS:])
        stats[name] = {str(p): ordered[math.ceil(p * repetitions / 100) - 1] / 1e6
                       for p in (50, 95)}
    return dict(warmups=WARMUPS, repetitions=repetitions, samples_ns=samples,
                unavailable=unavailable, milliseconds=stats)


def version(tool):
    if not shutil.which(tool, path=ENV["PATH"]):
        return "unavailable"
    line = subprocess.check_output([tool, "--version"], text=True, env=ENV).splitlines()[0]
    return line.replace(" -- version ", " ")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--proofbox", type=Path, default=ROOT / "target/release/proofbox")
    parser.add_argument("--checker", type=Path, help="trusted proofbox-check binary")
    parser.add_argument("--evidence", type=Path, help="new directory for raw measurements")
    parser.add_argument("--repetitions", type=int, default=50)
    parser.add_argument("--write-results", action="store_true", help="replace docs/results.md")
    args = parser.parse_args()
    if args.repetitions < 1:
        parser.error("repetitions must be positive")
    cli = args.proofbox.resolve(strict=True)
    checker = (args.checker or cli.with_name("proofbox-check")).resolve()
    live = checker.is_file()
    if (args.checker or checker.exists()) and not (live and os.access(checker, os.X_OK)):
        parser.error("checker must be an executable file")
    if args.evidence:
        evidence = args.evidence.resolve()
        evidence.mkdir(mode=0o700, parents=True, exist_ok=False)
    else:
        evidence = Path(tempfile.mkdtemp(prefix="proofbox-benchmark-"))
    print(f"Raw evidence in {evidence}", file=sys.stderr)
    if not live:
        # Keep the absent path inside the fresh evidence directory.
        checker = evidence / "absent-checker"
    data = dict(date=datetime.now(timezone.utc).date().isoformat(),
                host=f"{platform.system()} {platform.release()} {platform.machine()}",
                python=platform.python_version(), bwrap=version("bwrap"), strace=version("strace"),
                cli=digest(cli), checker=digest(checker) if live else None)
    lock = ROOT / "Cargo.lock"
    if lock.exists():
        shutil.copyfile(lock, evidence / "Cargo.lock")
    data["inputs"] = {str(p.relative_to(HERE)): digest(p) for p in
                      sorted([*TRACES.glob("*.jsonl"), *POLICIES.glob("*.yaml")])}
    if live:
        data["controls"] = checker_controls(cli, checker, evidence)
    data["observations"] = refusals(cli, checker, evidence)
    data["replay"] = replay(cli, checker, live, evidence)
    data["latency"] = measure(cli, checker, live, args.repetitions)
    (evidence / "metrics.json").write_text(json.dumps(data, indent=2) + "\n")
    report = markdown(data)
    (evidence / "results.md").write_text(report)
    if args.write_results:
        (ROOT / "docs/results.md").write_text(report)
    print(report, end="")


if __name__ == "__main__":
    main()
