"""Opens the real window, walks through every mode and checks the parts that differ between
platforms: fonts, the icon font, drag-and-drop, window icons and the bundled engines.

    NeonConverter --gui-check <output-folder> [sample-folder]

Writes gui_report.txt (and, with NEON_GUI_CHECK_SHOTS=1, a screenshot per mode) to the output
folder. Used by the GitHub checks to test the installed Linux packages under a virtual display.
"""
from __future__ import annotations

import os
import time
import traceback
from pathlib import Path


def _shot(app, path: Path) -> None:
    try:
        from PIL import ImageGrab

        app.update()
        x, y, w, h = app.winfo_rootx(), app.winfo_rooty(), app.winfo_width(), app.winfo_height()
        ImageGrab.grab(bbox=(x, y, x + w, y + h)).save(path)
    except Exception as exc:  # noqa: BLE001
        print("screenshot failed:", exc)


def run(out_dir: str, samples: str | None = None) -> int:
    import tkinter.font as tkfont

    from . import gui, tools
    from . import theme as T

    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    lines: list[str] = []
    errors: list[str] = []
    shots = os.environ.get("NEON_GUI_CHECK_SHOTS") == "1"

    def check(name: str, ok: bool, detail: str = "") -> None:
        lines.append(f"{'PASS' if ok else 'FAIL'}  {name:<40} {detail}")

    try:
        gui.prepare()
        app = gui.App([])
    except BaseException:  # noqa: BLE001 - the window didn't even open: report why
        lines.append("FAIL  window opens")
        lines.append(traceback.format_exc())
        lines.append("1 failures")
        (out / "gui_report.txt").write_text("\n".join(lines), encoding="utf-8")
        print("\n".join(lines))
        return 1
    app.report_callback_exception = lambda *exc: errors.append("".join(traceback.format_exception(*exc)))

    def settle(ms: int) -> None:
        end = time.monotonic() + ms / 1000
        while time.monotonic() < end:
            app.update()
            time.sleep(0.02)

    try:
        settle(1500)
        families = set(tkfont.families(app))
        check("UI font available", T.FONT_UI in families, T.FONT_UI)
        check("mono font available", T.FONT_MONO in families, T.FONT_MONO)
        check("icon font available", T.FONT_ICON in families, T.FONT_ICON)
        used = tkfont.Font(app, family=T.FONT_ICON, size=12).actual("family")
        check("icon font really used", used == T.FONT_ICON, used)
        check("drag-and-drop (tkdnd) loaded", bool(app.TkdndVersion), str(app.TkdndVersion))
        if not tools.IS_WIN:
            n = len(getattr(app, "_icon_photos", []))
            check("window icons set", n >= 3, f"{n} sizes")
        check("ffmpeg found", bool(tools.ffmpeg_path()), str(tools.ffmpeg_path()))
        check("pandoc found", bool(tools.pandoc_path()), str(tools.pandoc_path()))
        if getattr(__import__("sys"), "frozen", False) or tools.calibre_path():
            check("calibre found", bool(tools.calibre_path()), str(tools.calibre_path()))
        else:
            lines.append("INFO  calibre not installed (running from source)")
        check("settings folder writable", os.access(tools.data_dir(), os.W_OK), str(tools.data_dir()))
        for key in list(app.panels):
            app.select(key)
            settle(800)
            check(f"mode '{key}' opens", app.current == key)
            if shots:
                _shot(app, out / f"mode_{key}.png")
        if samples:
            files = sorted(p for p in Path(samples).iterdir() if p.is_file())
            app.select("text")
            app.route_files(files)
            settle(3000)
            counts = {k: len(getattr(p, "items", [])) for k, p in app.panels.items()}
            check("sample files queued", sum(counts.values()) > 0,
                  ", ".join(f"{k}={n}" for k, n in counts.items()))
            if shots:
                for key in ("text", "image", "media"):
                    app.select(key)
                    settle(900)
                    _shot(app, out / f"queued_{key}.png")
    except BaseException:  # noqa: BLE001
        errors.append(traceback.format_exc())
    finally:
        try:
            app.destroy()
        except Exception:  # noqa: BLE001
            pass
    check("no errors inside the window", not errors, f"{len(errors)} errors")
    lines += errors
    fails = sum(1 for ln in lines if ln.startswith("FAIL"))
    lines.append(f"{fails} failures")
    (out / "gui_report.txt").write_text("\n".join(lines), encoding="utf-8")
    print("\n".join(lines))
    return 1 if fails else 0
