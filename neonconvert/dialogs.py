"""File pickers. Windows uses its own (through Tk). On Linux Tk's picker is a bare-bones one, so use the
desktop's real file chooser through zenity (installed with Ubuntu's desktop) and fall back to Tk's."""
from __future__ import annotations

import os
import shutil
import subprocess
import time
from tkinter import filedialog

_busy = False


def _zenity(parent, args: list[str]) -> list[str] | None:
    """Runs zenity while keeping the window painted. None = zenity not usable; [] = cancelled."""
    global _busy
    exe = shutil.which("zenity")
    if not exe or os.name == "nt":
        return None
    if _busy:
        return []
    _busy = True
    try:
        try:
            proc = subprocess.Popen([exe, *args], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                    stdin=subprocess.DEVNULL, start_new_session=True)
        except OSError:
            return None
        while proc.poll() is None:  # keep the app responsive while the chooser is open
            try:
                parent.update()
            except Exception:
                pass
            time.sleep(0.03)
        out = proc.stdout.read().decode("utf-8", "surrogateescape") if proc.stdout else ""
        if proc.returncode == 0:
            return [ln for ln in out.split("\n") if ln]
        if proc.returncode == 1:
            return []  # cancelled
        return None  # zenity failed (e.g. no display access): use Tk's picker instead
    finally:
        _busy = False


def _filters(filetypes) -> list[str]:
    out = []
    for name, pats in filetypes or ():
        pats = " ".join("*" if p == "*.*" else p for p in pats.split())
        out.append(f"--file-filter={name} | {pats}")
    return out


def _start(initialdir: str | None) -> list[str]:
    if initialdir and os.path.isdir(initialdir):
        return [f"--filename={os.path.join(initialdir, '')}"]
    return []


def open_files(parent, title: str, filetypes, initialdir: str | None = None) -> list[str]:
    res = _zenity(parent, ["--file-selection", "--multiple", "--separator=\n", f"--title={title}",
                           *_start(initialdir), *_filters(filetypes)])
    if res is not None:
        return res
    return list(filedialog.askopenfilenames(parent=parent, title=title, filetypes=filetypes,
                                            initialdir=initialdir) or [])


def open_file(parent, title: str, filetypes, initialdir: str | None = None) -> str:
    res = _zenity(parent, ["--file-selection", f"--title={title}", *_start(initialdir), *_filters(filetypes)])
    if res is not None:
        return res[0] if res else ""
    return filedialog.askopenfilename(parent=parent, title=title, filetypes=filetypes,
                                      initialdir=initialdir) or ""


def choose_folder(parent, title: str, initialdir: str | None = None) -> str:
    res = _zenity(parent, ["--file-selection", "--directory", f"--title={title}", *_start(initialdir)])
    if res is not None:
        return res[0] if res else ""
    return filedialog.askdirectory(parent=parent, title=title, initialdir=initialdir) or ""
