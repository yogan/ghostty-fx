#!/usr/bin/env python3
"""All tests, shader.py check and bold.py, side by side, each test file with the packages
it needs: python3 tools/tests.py (about 30 seconds, as long as
tools/readable.py takes over all presets; --quick: about 5, without it and the slow files, as .githooks/pre-commit runs it). Exit code 1 if anything fails."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
PACKAGES = "moderngl numpy pillow flip-evaluator fonttools pyobjc-framework-Quartz pyobjc-framework-CoreText".split()
SLOW = ("test_marks", "test_look", "test_measure")  # 6 to 15 seconds each; the others up to 4


def run(name, command):
    done = subprocess.run(command, cwd=ROOT, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    return name, done.returncode, done.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--quick", action="store_true")
    quick = parser.parse_args().quick
    if not shutil.which("uv"):
        sys.exit("needs uv (brew install uv): without its packages most tests would be skipped")
    python = ["uv", "run", "-q", *(part for package in PACKAGES for part in ("--with", package)), "python"]
    files = sorted(path.stem for path in (ROOT / "tests").glob("test_*.py"))
    # the longest first, so that none waits for a free place at the end
    files.sort(key=lambda name: SLOW.index(name) if name in SLOW else len(SLOW))
    jobs = [(name, [*python, "-W", "ignore", "-m", "unittest", "discover", "-s", "tests", "-p", f"{name}.py"])
            for name in files if not (quick and name in SLOW)]
    jobs.append(("shader.py check", [sys.executable, "tools/shader.py", "check"]))
    jobs.append(("bold.py", [*python, "tools/bold.py", "--hold"]))
    if not quick:
        jobs.insert(0, ("readable.py", [*python, "tools/readable.py", "--hold"]))
    # once alone, so that a first run fetches the packages once
    ready = subprocess.run([*python, "-c", ""], cwd=ROOT, capture_output=True, text=True)
    if ready.returncode:
        sys.exit(f"uv has no packages for the tests:\n{ready.stderr}")
    failed = tests = skipped = 0
    with ThreadPoolExecutor(os.cpu_count()) as pool:
        for name, code, out in pool.map(lambda job: run(*job), jobs):
            tests += int((re.search(r"^Ran (\d+)", out, re.M) or [0, 0])[1])
            skipped += int((re.search(r"skipped=(\d+)", out) or [0, 0])[1])
            if code:
                failed += 1
                # check names every file it reads: only what it says about them
                lines = [line for line in out.splitlines() if not re.fullmatch(r"/\S+\.glsl", line)]
                print(f"FAILED {name}\n  " + "\n  ".join(lines[-40:]), flush=True)
    print(f"{tests} tests" + (f", {skipped} skipped" if skipped else "") + (", without " + ", ".join(SLOW) if quick else "")
          + ", and check: " + (f"{failed} of {len(jobs)} parts failed" if failed else "all passed"))
    return int(bool(failed))


if __name__ == "__main__":
    sys.exit(main())
