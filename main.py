"""Neon Converter entry point.  Run:  python main.py [files...]

Extra modes used for testing a build:
    --selftest <samples> <out>     convert sample files with every engine, write report.txt
    --gui-check <out> [samples]    open the window, check fonts/icons/drag-and-drop, write gui_report.txt
"""
import multiprocessing
import os
import sys


def _prepare() -> None:
    from neonconvert import tools

    if getattr(sys, "frozen", False) and tools.IS_LINUX:
        # The packaged app points LD_LIBRARY_PATH at its own libraries. Programs it starts (LibreOffice,
        # the file manager, notifications) must get the system's libraries, so restore the original.
        orig = os.environ.pop("LD_LIBRARY_PATH_ORIG", None)
        if orig is not None:
            os.environ["LD_LIBRARY_PATH"] = orig
        elif getattr(sys, "_MEIPASS", "\0") in os.environ.get("LD_LIBRARY_PATH", ""):
            os.environ.pop("LD_LIBRARY_PATH", None)
    if not tools.IS_WIN:
        # Pandoc and Calibre need a UTF-8 locale to read and write non-English text. Desktops have one; a bare
        # "C"/POSIX setup doesn't (python from source fixes that by itself, the packaged app has to do it here).
        var = "LC_ALL" if os.environ.get("LC_ALL") else "LC_CTYPE"
        cur = (os.environ.get("LC_ALL") or os.environ.get("LC_CTYPE") or os.environ.get("LANG") or "").lower()
        if "utf-8" not in cur and "utf8" not in cur:
            os.environ[var] = "C.UTF-8"

    # A windowed .exe has no console: send stray prints/tracebacks to a log file instead.
    if sys.stdout is None or sys.stderr is None or getattr(sys, "frozen", False):
        log = open(tools.data_dir() / "log.txt", "w", encoding="utf-8", buffering=1)  # fresh each run
        sys.stdout = sys.stdout if sys.stdout is not None and not getattr(sys, "frozen", False) else log
        sys.stderr = sys.stderr if sys.stderr is not None and not getattr(sys, "frozen", False) else log
    if os.name == "nt" and not getattr(sys, "frozen", False):
        try:  # running from source: show our icon in the taskbar instead of python.exe's
            import ctypes

            ctypes.windll.shell32.SetCurrentProcessExplicitAppUserModelID("NeonConverter.App")
        except Exception:
            pass


def main() -> None:
    multiprocessing.freeze_support()
    _prepare()
    import warnings

    warnings.filterwarnings("ignore")
    if len(sys.argv) == 4 and sys.argv[1] == "--selftest":
        from neonconvert import selftest

        sys.exit(selftest.run(sys.argv[2], sys.argv[3]))
    if len(sys.argv) in (3, 4) and sys.argv[1] == "--gui-check":
        from neonconvert import guicheck

        sys.exit(guicheck.run(sys.argv[2], sys.argv[3] if len(sys.argv) == 4 else None))

    from neonconvert.gui import run

    run(sys.argv[1:])


if __name__ == "__main__":
    main()
