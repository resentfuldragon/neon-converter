"""Builds the sample files used to test a packaged app:

    python tests/make_samples.py <folder>
    NeonConverter --selftest <folder> <output>     /     NeonConverter --gui-check <output> <folder>

Makes book.docx/.epub/.pdf (+ .mobi/.azw3 when Calibre is available), notes.txt, readme.md,
chart.png, anim.gif, logo.svg and clip.mp4.
"""
from __future__ import annotations

import shutil
import sys
import tempfile
from pathlib import Path

dest = Path(sys.argv[1]).resolve()
dest.mkdir(parents=True, exist_ok=True)
work = Path(tempfile.mkdtemp(prefix="neon_samples_"))
sys.argv = [sys.argv[0], str(work)]  # smoke_test takes its work folder from the command line
sys.path.insert(0, str(Path(__file__).resolve().parent))

import smoke_test  # noqa: E402

from neonconvert import docs, tools  # noqa: E402

s = smoke_test.make_samples()
for key in ("docx", "txt", "md", "png", "gif", "svg", "mp4"):
    shutil.copy2(s[key], dest / s[key].name)


def noop(*_):
    pass


for target in ("epub", "pdf", "mobi", "azw3"):
    if target in ("mobi", "azw3") and not tools.calibre_path():
        print(f"skipped book.{target} (no Calibre)")
        continue
    made = docs.convert(s["docx"], work, docs.Options(target=target), tools.Job(), noop, noop)
    shutil.copy2(made, dest / f"book.{target}")
shutil.rmtree(work, ignore_errors=True)
print("samples:", " ".join(sorted(p.name for p in dest.iterdir())))
