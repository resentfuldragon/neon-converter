"""Runs every test script and exits non-zero if any check fails (used by the GitHub checks).

    python tests/run_all.py [output-folder]

Set NEONCONVERTER_CALIBRE=<calibre folder> to include the MOBI/AZW3 checks.
"""
from __future__ import annotations

import os
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

for stream in (sys.stdout, sys.stderr):
    stream.reconfigure(encoding="utf-8", errors="replace")  # test output has ✓ and → in it

TESTS = ["smoke_test", "cover_test", "opsec_test", "pages_test", "edit_test", "extras_test"]
here = Path(__file__).resolve().parent
out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(tempfile.mkdtemp(prefix="neon_tests_"))
env = dict(os.environ, PYTHONIOENCODING="utf-8", PYTHONUTF8="1")

summary, bad = [], 0
for name in TESTS:
    t0 = time.time()
    proc = subprocess.run([sys.executable, str(here / f"{name}.py"), str(out / name)], cwd=here.parent, env=env,
                          capture_output=True, text=True, encoding="utf-8", errors="replace")
    text = proc.stdout + proc.stderr
    print(f"\n{'=' * 20} {name} {'=' * 20}\n{text}", flush=True)
    fails = [ln for ln in text.splitlines() if ln.startswith("FAIL")]
    m = re.search(r"^(\d+)/(\d+) passed", text, re.M)
    ok = proc.returncode == 0 and m is not None and not fails and m.group(1) == m.group(2)
    bad += not ok
    total = f"{m.group(1)}/{m.group(2)} passed" if m else f"crashed (exit {proc.returncode})"
    summary.append(f"{'PASS' if ok else 'FAIL'}  {name:<14} {total:<18} {time.time() - t0:6.1f}s")
    for ln in fails:
        summary.append(f"        {ln}")

print("\n" + "\n".join(summary))
print(f"\n{len(TESTS) - bad}/{len(TESTS)} test files passed")
sys.exit(1 if bad else 0)
