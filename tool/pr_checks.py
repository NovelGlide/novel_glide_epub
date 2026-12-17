"""Run from the package root on the PR head, with BASE set to the base SHA."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys

MAX_SHARDS = 8


def git(*args):
    return subprocess.check_output(["git", *args])


def changed_lines(base):
    ancestor = git("merge-base", base, "HEAD").decode().strip()
    names = git("diff", "--name-status", "-z", "-M", ancestor, "HEAD")
    fields = iter(names.decode().split("\0")[:-1])
    changed = {}
    for status in fields:
        old = next(fields)
        path = next(fields) if status.startswith("R") else old
        if status == "D" or not path.startswith("lib/") or not path.endswith(".dart"):
            continue
        source = Path(path)
        if not source.is_file() or source.resolve() != Path.cwd() / source:
            raise ValueError(f"Expected a regular source file: {path!r}")
        if status == "A":
            data = source.read_bytes()
            count = data.count(b"\n") + int(bool(data) and not data.endswith(b"\n"))
            ranges = [(1, count)]
        else:
            patch = git("diff", "--no-ext-diff", "--no-textconv", "--text", "-U0",
                        f"{ancestor}:{old}", f"HEAD:{path}")
            hunks = re.findall(rb"^@@ -[\d,]+ \+(\d+)(?:,(\d+))? @@", patch, re.M)
            ranges = [(int(start), int(count or 1)) for start, count in hunks]
        ranges = [(start, size) for start, size in ranges if size]
        if ranges:
            changed[path] = ranges
    return changed


def shards(scope):
    weights = {path: sum(size for _, size in spans) for path, spans in scope.items()}
    loads = [0] * min(MAX_SHARDS, len(scope))
    groups = [[] for _ in loads]
    for path in sorted(scope, key=lambda p: (-weights[p], p)):
        index = loads.index(min(loads))
        groups[index].append(path)
        loads[index] += weights[path]
    return groups


def check_coverage(scope, report):
    # format_coverage emits one complete LCOV record per instrumented file.
    records = {}
    contents = Path(report).read_text().rstrip()
    if not contents.endswith("end_of_record"):
        raise ValueError("Empty or truncated LCOV report")
    for record in contents.split("end_of_record"):
        if not record.strip():
            continue
        fields = record.strip().splitlines()
        source, = [Path(s[3:]).resolve() for s in fields if s.startswith("SF:")]
        hits = {}
        for field in fields:
            if field.startswith("DA:"):
                line, count = map(int, field[3:].split(","))
                hits[line] = count
        if f"LF:{len(hits)}" not in fields or f"LH:{sum(v > 0 for v in hits.values())}" not in fields:
            raise ValueError(f"Incomplete LCOV record for {source}")
        records[source] = hits
    missed = []
    measured = 0
    for path, spans in scope.items():
        source = Path(path).resolve()
        if source not in records:
            sys.exit(f"No LCOV record for changed file {path}")
        hits = records[source]
        for start, size in spans:
            for line in range(start, start + size):
                if line in hits:
                    measured += 1
                    if hits[line] <= 0:
                        missed.append(f"{path}:{line}")
    print(f"Covered {measured - len(missed)}/{measured} changed executable lines", flush=True)
    if missed:
        sys.exit("\n".join(missed))


def mutate(scope, paths, report):
    args = ["dart", "run", "dart_mutants", "--test-command", "dart test",
            "--select-by-coverage", "--workers", "auto", "--per-line", "1",
            "--test-timeout", "0", "--output", report]
    for path in paths:
        ranges = ",".join(f"{start}-{start + size - 1}" for start, size in scope[path])
        args.extend(["--lines", f"{path}:{ranges}"])
    Path(report).unlink(missing_ok=True)
    result = subprocess.run([*args, *paths])
    data = json.loads(Path(report).read_text())
    if "abortKind" in data or set(data["files"]) != set(paths):
        sys.exit("Mutation report did not complete the planned files")
    for path in paths:
        file = data["files"][path]
        if any(file[key] != 0 for key in ("undetected", "timedOut", "overMemory")):
            sys.exit(f"Surviving or unmeasured mutants in {path}")
    result.check_returncode()


def main():
    command, *args = sys.argv[1:]
    scope = changed_lines(os.environ["BASE"])
    groups = shards(scope)
    if command == "plan":
        print(json.dumps(groups, indent=2))
        with open(os.environ["GITHUB_OUTPUT"], "a") as out:
            print(f"count={len(groups)}", file=out)
            print(f"matrix={json.dumps(list(range(len(groups))))}", file=out)
    elif command == "coverage":
        check_coverage(scope, *args)
    elif command == "mutation":
        index, report = args
        mutate(scope, groups[int(index)], report)
    else:
        sys.exit(f"Unknown command {command}")


if __name__ == "__main__":
    main()
