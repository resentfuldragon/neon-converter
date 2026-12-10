"""Cyberpunk palette, the color-cycling clock, and pre-rendered neon artwork."""
from __future__ import annotations

import functools
import os
import shutil
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

# --------------------------------------------------------------------------- palette
BG = "#07060f"
SIDEBAR = "#0a0817"
PANEL = "#0e0b1f"
CARD = "#151031"
CARD_HI = "#1e1745"
BORDER = "#2a2154"
GRID = "#151129"
TEXT = "#ece9ff"
MUTED = "#8c86ba"
DIM = "#565083"

CYAN = "#00e5ff"
PURPLE = "#b026ff"
PINK = "#ff2a6d"
GREEN = "#39ff88"
AMBER = "#ffd23f"
RED = "#ff4f7b"

# The UI's neon colors ping-pong through these, so everything drifts blue -> purple -> pink.
STOPS = [CYAN, PURPLE, PINK, PURPLE, CYAN]
CYCLE_SECONDS = 7.0

FONT_UI = "Bahnschrift"
FONT_UI_BOLD = "Bahnschrift SemiBold"
BOLD = "normal"  # weight to use with FONT_UI_BOLD ("bold" where there's no separate bold family)
FONT_MONO = "Cascadia Mono"
FONT_ICON = "Segoe Fluent Icons"

# Used where the Windows 10/11 fonts aren't installed (older Windows, Linux), first match wins
UI_FALLBACKS = ("Segoe UI", "Ubuntu Sans", "Ubuntu", "Cantarell", "Noto Sans", "DejaVu Sans", "Liberation Sans")
MONO_FALLBACKS = ("Consolas", "Ubuntu Sans Mono", "Ubuntu Mono", "DejaVu Sans Mono", "Noto Sans Mono",
                  "Liberation Mono")

GLYPH = {
    "text": "\ue8a5", "image": "\ueb9f", "media": "\ue714", "audio": "\ue8d6",
    "upload": "\ue898", "folder": "\ue838", "check": "\ue73e", "error": "\ue783",
    "close": "\ue711", "bolt": "\ue945", "switch": "\ue8ab", "add": "\ue710", "edit": "\ue70f",
}
GLYPH_SEGOE = dict(GLYPH)

# The same icons from the bundled "Neon Icons" font (assets/fonts: 13 icons from Phosphor Icons, MIT),
# used where the Segoe icon fonts aren't available, e.g. on Linux.
NEON_ICONS = "Neon Icons"
GLYPH_NEON = {
    "text": "\ue23a", "image": "\ue2ca", "media": "\ue792", "audio": "\ue340",
    "upload": "\ue4c0", "folder": "\ue24a", "check": "\ue182", "error": "\ue4e2",
    "close": "\ue4f6", "bolt": "\ue2de", "switch": "\ue0a0", "add": "\ue3d4", "edit": "\ue3b4",
}

_FONTS_DIR = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"


def _first(families: set[str], options) -> str | None:
    return next((f for f in options if f in families), None)


def pick_fonts(families: set[str]) -> None:
    """Choose the fonts this computer has: the Windows 10/11 ones, else good Linux/older-Windows fallbacks."""
    global FONT_UI, FONT_UI_BOLD, BOLD, FONT_MONO, FONT_ICON
    if "Bahnschrift" in families:
        FONT_UI = "Bahnschrift"
        if "Bahnschrift SemiBold" in families:
            FONT_UI_BOLD, BOLD = "Bahnschrift SemiBold", "normal"
        else:
            FONT_UI_BOLD, BOLD = "Bahnschrift", "bold"
    else:
        FONT_UI = _first(families, UI_FALLBACKS) or "TkDefaultFont"
        FONT_UI_BOLD, BOLD = FONT_UI, "bold"
    if "Cascadia Mono" not in families:
        FONT_MONO = _first(families, MONO_FALLBACKS) or "TkFixedFont"
    segoe = _first(families, ("Segoe Fluent Icons", "Segoe MDL2 Assets"))
    if segoe:
        FONT_ICON = segoe
        GLYPH.update(GLYPH_SEGOE)
    elif NEON_ICONS in families:
        FONT_ICON = NEON_ICONS
        GLYPH.update(GLYPH_NEON)


def icon_font_file() -> Path:
    from .tools import resource_dir

    return resource_dir() / "assets" / "fonts" / "NeonIcons.ttf"


def ensure_icon_font() -> None:
    """Linux: Tk only sees fonts that fontconfig knows, so register the bundled icon font for this user
    (in ~/.local/share/fonts) before the window opens. The .deb package installs it system-wide instead."""
    if os.name == "nt":
        return
    src = icon_font_file()
    if not src.is_file():
        return
    for d in ("/usr/share/fonts/truetype/neon-converter", "/usr/local/share/fonts/neon-converter"):
        if (Path(d) / src.name).is_file():
            return
    base = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local" / "share")
    dest = base / "fonts" / "neon-converter" / src.name
    try:
        if dest.is_file() and dest.read_bytes() == src.read_bytes():
            return
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dest)
        if shutil.which("fc-cache"):
            subprocess.run(["fc-cache", str(dest.parent)], capture_output=True, timeout=30)
    except Exception:
        pass


# --------------------------------------------------------------------------- colors

def _rgb(h: str) -> tuple[int, int, int]:
    h = h.lstrip("#")
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)


def _hex(c) -> str:
    return "#%02x%02x%02x" % tuple(max(0, min(255, round(v))) for v in c)


def mix(a: str, b: str, t: float) -> str:
    ra, rb = _rgb(a), _rgb(b)
    return _hex([x + (y - x) * t for x, y in zip(ra, rb)])


def neon(phase: float) -> str:
    """Color at a point of the cycle (any float; wraps around)."""
    p = (phase % 1.0) * (len(STOPS) - 1)
    i = min(int(p), len(STOPS) - 2)
    return mix(STOPS[i], STOPS[i + 1], p - i)


def shade(h: str, factor: float, base: str = BG) -> str:
    """Blend a neon color toward the background (factor 0 = background, 1 = full neon)."""
    return mix(base, h, factor)


# --------------------------------------------------------------------------- artwork

def _font(name: str, size: int, variation: str | None = None) -> ImageFont.FreeTypeFont:
    try:
        f = ImageFont.truetype(str(_FONTS_DIR / name), size)
        if variation:
            try:
                f.set_variation_by_name(variation)
            except Exception:
                pass
        return f
    except Exception:
        return ImageFont.load_default(size)


@functools.cache
def _system_font_file(pattern: str) -> str | None:
    """Linux: ask fontconfig which file provides a font, e.g. 'Ubuntu Sans:bold'."""
    if os.name == "nt" or not shutil.which("fc-match"):
        return None
    try:
        out = subprocess.run(["fc-match", "-f", "%{file}", pattern], capture_output=True, text=True,
                             timeout=5).stdout.strip()
        return out if out and Path(out).is_file() else None
    except Exception:
        return None


def _ui_font(size: int, variation: str) -> ImageFont.FreeTypeFont:
    """The UI font as a Pillow font (for the pre-rendered logo): Bahnschrift on Windows, else the fallback."""
    if (_FONTS_DIR / "bahnschrift.ttf").exists():
        return _font("bahnschrift.ttf", size, variation)
    weight = {"Bold": 700, "SemiBold": 600}.get(variation, 400)
    path = _system_font_file(f"{FONT_UI}:weight={'bold' if weight >= 700 else 'semibold'}")
    if path:
        try:
            f = ImageFont.truetype(path, size)
            try:  # variable fonts (e.g. Ubuntu Sans): pick the weight
                f.set_variation_by_name(variation)
            except Exception:
                try:
                    names = [a.get("name", b"") for a in f.get_variation_axes()]
                    names = [n.decode() if isinstance(n, bytes) else str(n) for n in names]
                    f.set_variation_by_axes([weight if n == "Weight" else a.get("default", 0)
                                             for n, a in zip(names, f.get_variation_axes())])
                except Exception:
                    pass
            return f
        except Exception:
            pass
    return ImageFont.load_default(size)


def gradient(width: int, height: int, stops=STOPS) -> Image.Image:
    width = max(2, width)
    row = Image.new("RGB", (width, 1))
    px = row.load()
    for x in range(width):
        px[x, 0] = _rgb(neon(x / width) if stops is STOPS else _interp(stops, x / (width - 1)))
    return row.resize((width, max(1, height)), Image.Resampling.NEAREST)


def _interp(stops, t: float) -> str:
    p = t * (len(stops) - 1)
    i = min(int(p), len(stops) - 2)
    return mix(stops[i], stops[i + 1], p - i)


def logo_frames(scale: float, n: int = 48) -> list[Image.Image]:
    """The sidebar logo: glowing NEON wordmark whose colors flow through the cycle."""
    s = scale
    big = _ui_font(int(46 * s), "Bold")
    small = _ui_font(int(12.5 * s), "SemiBold")
    w, h = int(236 * s), int(104 * s)
    word, sub = "NEON", "C O N V E R T E R"
    pad = int(14 * s)

    mask = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(mask)
    d.text((pad, int(10 * s)), word, font=big, fill=255)
    bbox = d.textbbox((pad, int(10 * s)), word, font=big)
    glow_mask = mask.filter(ImageFilter.GaussianBlur(9 * s))
    glow_mask = glow_mask.point(lambda v: min(255, int(v * 2.2)))
    tight = mask.filter(ImageFilter.GaussianBlur(2.2 * s))

    sub_layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(sub_layer).text((pad + int(3 * s), bbox[3] + int(10 * s)), sub, font=small,
                                   fill=_rgb(TEXT) + (210,))
    bar_y = bbox[3] + int(4 * s)

    frames = []
    bg = Image.new("RGB", (w, h), _rgb(SIDEBAR))
    white = Image.new("RGB", (w, h), (255, 255, 255))
    for k in range(n):
        ph = k / n
        # horizontal gradient that slides with the phase
        grad = Image.new("RGB", (w, 1))
        gp = grad.load()
        for x in range(w):
            gp[x, 0] = _rgb(neon(ph + x / w * 0.45))
        grad = grad.resize((w, h), Image.Resampling.NEAREST)
        frame = bg.copy()
        frame.paste(grad, (0, 0), glow_mask.point(lambda v: int(v * 0.55)))
        frame.paste(grad, (0, 0), tight)
        frame.paste(Image.blend(grad, white, 0.4), (0, 0), mask)  # hot white-ish core
        # thin underline bar
        ImageDraw.Draw(frame).rectangle([pad, bar_y, bbox[2], bar_y + max(1, int(2 * s))],
                                        fill=_rgb(neon(ph + 0.3)))
        frame.paste(sub_layer, (0, 0), sub_layer)
        frames.append(frame)
    return frames


def app_icon(size: int = 256) -> Image.Image:
    """Square app icon: dark tile, neon gradient frame, glowing switch arrows.

    Drawn at 4x and downsampled for clean edges. Small sizes (taskbar, Explorer lists) get
    bolder strokes, a heavier frame and less glow so they stay readable at 16-32 px.
    """
    ss = 4
    S = size * ss
    s = S / 256
    small = size <= 32
    tiny = size <= 20
    medium = 32 < size <= 64
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    inset = 4 * s if small else 8 * s
    tile = Image.new("L", (S, S), 0)
    ImageDraw.Draw(tile).rounded_rectangle([inset, inset, S - inset, S - inset], radius=(44 if small else 52) * s,
                                           fill=255)
    img.paste(Image.new("RGBA", (S, S), _rgb("#0c0820") + (255,)), (0, 0), tile)

    # diagonal cyan -> purple -> pink gradient (built small, then scaled up smoothly)
    g = 64
    diag = Image.new("RGB", (g, g))
    gp = diag.load()
    for y in range(g):
        for x in range(g):
            gp[x, y] = _rgb(_interp([CYAN, PURPLE, PINK], (x + y) / (2 * g - 2)))
    diag = diag.resize((S, S), Image.Resampling.BICUBIC)

    ring_w = (22 if tiny else 16 if small else 12 if medium else 9) * s
    ring = Image.new("L", (S, S), 0)
    r_in = inset + (4 if small else 6) * s
    ImageDraw.Draw(ring).rounded_rectangle([r_in, r_in, S - r_in, S - r_in], radius=(40 if small else 46) * s,
                                           outline=255, width=max(ss, int(ring_w)))
    if not tiny:
        img.paste(diag, (0, 0), ring.filter(ImageFilter.GaussianBlur((3 if small else 7) * s)))
    img.paste(diag, (0, 0), ring)

    glyph = Image.new("L", (S, S), 0)
    gsize = int((178 if tiny else 168 if small else 150) * s)
    if (_FONTS_DIR / "SegoeIcons.ttf").exists() or (_FONTS_DIR / "segmdl2.ttf").exists():
        gf = _font("SegoeIcons.ttf" if (_FONTS_DIR / "SegoeIcons.ttf").exists() else "segmdl2.ttf", gsize)
        arrows = GLYPH_SEGOE["switch"]
    else:
        gf, arrows = ImageFont.truetype(str(icon_font_file()), gsize), GLYPH_NEON["switch"]
    gd = ImageDraw.Draw(glyph)
    bb = gd.textbbox((0, 0), arrows, font=gf)
    gw, gh = bb[2] - bb[0], bb[3] - bb[1]
    gd.text(((S - gw) / 2 - bb[0], (S - gh) / 2 - bb[1]), arrows, font=gf, fill=255)
    if small or medium:  # thicken the arrow strokes so they survive the downscale
        glyph = glyph.filter(ImageFilter.MaxFilter(9 if tiny else 7 if small else 5))
    if not tiny:
        img.paste(diag, (0, 0), glyph.filter(ImageFilter.GaussianBlur((4 if small else 10) * s)))
    img.paste(Image.new("RGB", (S, S), (255, 255, 255)), (0, 0), glyph)
    return img.resize((size, size), Image.Resampling.LANCZOS)


ICON_SIZES = (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)
