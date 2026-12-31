#!/usr/bin/env bash
# Builds Neon Converter for Linux (x86_64). Run on the oldest Ubuntu you want to support (22.04):
# the app works on that release and everything newer.
#
#   ./build_linux.sh                 app folder in dist/NeonConverter
#   ./build_linux.sh --package       also the installers in dist/:
#                                      neon-converter-linux-amd64.deb       (Debian, Ubuntu, Mint: apt install)
#                                      NeonConverter-Linux-x86_64.AppImage  (portable, no admin rights)
#                                      NeonConverter-Linux-x86_64.tar.gz    (portable folder + install.sh)
#
# Options: --no-calibre   leave Calibre out (MOBI/AZW3 then need a system Calibre)
#          --calibre-txz FILE   use an already downloaded calibre-<version>-x86_64.txz
#          --no-appimage  skip the AppImage
# Needs: Python 3.10+ with tkinter (a venv in .venv is used if present), curl, xz-utils, dpkg-deb.
# The installers are self-contained: they download nothing when installed or run.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

CALIBRE_VERSION="${CALIBRE_VERSION:-9.19.0}"
# appimagetool (build tool only, not shipped): pinned release and its SHA-256
APPIMAGETOOL_VERSION="1.9.1"
APPIMAGETOOL_SHA256="ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0"
PACKAGE=0 CALIBRE=1 CALIBRE_TXZ="" APPIMAGE=1
while [ $# -gt 0 ]; do
    case "$1" in
        --package) PACKAGE=1 ;;
        --no-calibre) CALIBRE=0 ;;
        --no-appimage) APPIMAGE=0 ;;
        --calibre-txz) CALIBRE_TXZ="$(readlink -f "$2")"; shift ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

if [ "$(uname -m)" != "x86_64" ]; then
    echo "This build script makes x86_64 (amd64) packages; this machine is $(uname -m)." >&2
    exit 1
fi

PY="${PYTHON:-}"
[ -n "$PY" ] || { [ -x .venv/bin/python ] && PY=.venv/bin/python; } || PY=python3
echo "Using Python: $PY ($("$PY" --version))"
"$PY" -c "import tkinter" || { echo "Python needs tkinter (sudo apt install python3-tk)" >&2; exit 1; }

VERSION="$("$PY" -c 'import neonconvert; print(neonconvert.__version__)')"
DIST="$PWD/dist"
WORK="$PWD/build"
APP="$DIST/NeonConverter"
mkdir -p "$WORK/bin" "$DIST"

[ -f assets/icon.ico ] || "$PY" scripts/make_icon.py

# ---- the bundled command-line engines (FFmpeg, Pandoc), under plain names in bin/
FFMPEG="$("$PY" -c 'import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())')"
PANDOC="$("$PY" -c 'import pypandoc; print(pypandoc.get_pandoc_path())')"
install -m 755 "$FFMPEG" "$WORK/bin/ffmpeg"
install -m 755 "$PANDOC" "$WORK/bin/pandoc"

rm -rf "$APP"
"$PY" -m PyInstaller --noconfirm --clean --windowed \
    --name NeonConverter \
    --distpath "$DIST" --workpath "$WORK" --specpath "$WORK" \
    --add-data "$PWD/assets:assets" \
    --add-binary "$WORK/bin/ffmpeg:bin" \
    --add-binary "$WORK/bin/pandoc:bin" \
    --collect-data customtkinter \
    --collect-all tkinterdnd2 \
    --collect-submodules pymupdf4llm \
    --hidden-import PIL._tkinter_finder \
    --exclude-module pymupdf.layout \
    --exclude-module onnxruntime \
    --exclude-module imageio_ffmpeg \
    --exclude-module pypandoc \
    --exclude-module pytest \
    main.py
INTERNAL="$APP/_internal"
chmod 755 "$INTERNAL/bin/ffmpeg" "$INTERNAL/bin/pandoc"
# Exactly which FFmpeg/Pandoc builds are inside (their licences ask for this; see THIRD-PARTY-LICENSES.txt)
{ "$INTERNAL/bin/ffmpeg" -hide_banner -version; echo; "$INTERNAL/bin/pandoc" --version; } > "$INTERNAL/bin/VERSIONS.txt"

# PyMuPDF 2.x carries the ONNX models of its optional layout analyser; the app switches that off
# (docs.py) and the code is excluded above, so leave the 49 MB of models out too.
rm -rf "$INTERNAL/pymupdf/layout"
cp LICENSE "$APP/LICENSE.txt"
cp THIRD-PARTY-LICENSES.txt "$APP/THIRD-PARTY-LICENSES.txt"

# Use the computer's own font and X11 libraries rather than copies from the build machine: newer
# Ubuntu releases ship newer font settings that an older bundled fontconfig can't read.
# (Only the plain system names: libraries that Python packages bring along under hashed names, such as
# Pillow's libxcb-9065bb12.so.1.1.0, belong to those packages and stay.)
find "$INTERNAL" -maxdepth 1 -regextype posix-extended \
    -regex '.*/lib(fontconfig|freetype|X11|X11-xcb|xcb|xcb-[a-z]+|Xau|Xdmcp|expat|z|png16|brotli(common|dec|enc)|bz2)\.so(\.[0-9]+)*' \
    ! -regex '.*-[0-9a-f]{8}\.so.*' -print -delete

# ---- desktop integration files used by the installers (icons from icon.ico, the menu entry)
mkdir -p "$INTERNAL/linux"
"$PY" - "$PWD/assets/icon.ico" "$INTERNAL/linux/icons" <<'EOF'
import sys
from pathlib import Path
from PIL import Image
out = Path(sys.argv[2])
with Image.open(sys.argv[1]) as im:
    for size in sorted(im.ico.sizes()):
        if size[0] in (16, 24, 32, 48, 64, 128, 256):
            d = out / f"{size[0]}x{size[1]}" / "apps"
            d.mkdir(parents=True, exist_ok=True)
            im.ico.getimage(size).convert("RGBA").save(d / "neon-converter.png")
print("icons:", ", ".join(sorted(p.parent.parent.name for p in out.rglob("*.png"))))
EOF
cp packaging/linux/neon-converter.desktop packaging/linux/depends.txt "$INTERNAL/linux/"
install -m 755 packaging/linux/install.sh "$APP/install.sh"

# ---- bundle Calibre (GPL-3.0, redistributed unmodified) for MOBI/AZW3 and e-book conversions
if [ "$CALIBRE" = 1 ]; then
    TXZ_NAME="calibre-$CALIBRE_VERSION-x86_64.txz"
    if [ -z "$CALIBRE_TXZ" ]; then
        CALIBRE_TXZ="$WORK/calibre-download/$TXZ_NAME"
        mkdir -p "$(dirname "$CALIBRE_TXZ")"
        if [ ! -s "$CALIBRE_TXZ" ]; then
            echo "Downloading $TXZ_NAME ..."
            curl -fL --retry 3 -o "$CALIBRE_TXZ.part" "https://download.calibre-ebook.com/$CALIBRE_VERSION/$TXZ_NAME" ||
                curl -fL --retry 3 -o "$CALIBRE_TXZ.part" \
                    "https://github.com/kovidgoyal/calibre/releases/download/v$CALIBRE_VERSION/$TXZ_NAME"
            mv "$CALIBRE_TXZ.part" "$CALIBRE_TXZ"
        fi
        # Check the download against the checksum Calibre publishes
        if SUM="$(curl -fsSL --retry 3 "https://calibre-ebook.com/signatures/$TXZ_NAME.sha512")"; then
            echo "${SUM%% *}  $CALIBRE_TXZ" | sha512sum -c - || { rm -f "$CALIBRE_TXZ"; exit 1; }
        elif [ "${CALIBRE_SKIP_VERIFY:-0}" != 1 ]; then
            echo "Couldn't fetch Calibre's checksum (set CALIBRE_SKIP_VERIFY=1 to build anyway)" >&2
            exit 1
        fi
    fi
    DEST="$INTERNAL/engines/calibre"
    mkdir -p "$DEST"
    echo "Bundling Calibre from $CALIBRE_TXZ ..."
    tar -xJf "$CALIBRE_TXZ" -C "$DEST" --no-same-owner
    CVER="$("$DEST/ebook-convert" --version 2>/dev/null | head -n1 | sed -nE 's/.*calibre ([0-9.]+).*/\1/p')" || true
    [ -n "$CVER" ] || CVER="$(basename "$CALIBRE_TXZ" | sed -nE 's/^calibre-([0-9.]+)-.*/\1/p')"
    cat > "$DEST/SOURCE.txt" <<EOF
This folder contains calibre $CVER by Kovid Goyal, redistributed unmodified under the
GNU General Public License v3 (see LICENSE in this folder).

Complete corresponding source code for this exact version:
  https://download.calibre-ebook.com/$CVER/calibre-$CVER.tar.xz
Project home: https://calibre-ebook.com  ·  https://github.com/kovidgoyal/calibre
EOF
    echo "Bundled calibre $CVER"
fi

chmod -R u+rwX,go+rX,go-w "$APP"
echo
echo "Built: $APP/NeonConverter  (v$VERSION)"
[ "$PACKAGE" = 1 ] || exit 0

# ============================================================== packages
# 1) portable archive: extract anywhere, run ./install.sh (no admin rights needed)
TARBALL="$DIST/NeonConverter-Linux-x86_64.tar.gz"
tar -C "$DIST" -czf "$TARBALL" --owner=0 --group=0 NeonConverter
echo "Archive: $TARBALL ($(du -h "$TARBALL" | cut -f1))"

# 2) .deb for Debian/Ubuntu/Mint: sudo apt install ./neon-converter-linux-amd64.deb
ROOT="$WORK/deb-root"
rm -rf "$ROOT"
mkdir -p "$ROOT/DEBIAN" "$ROOT/opt" "$ROOT/usr/bin" "$ROOT/usr/share/applications" \
         "$ROOT/usr/share/fonts/truetype/neon-converter" "$ROOT/usr/share/doc/neon-converter"
cp -a "$APP" "$ROOT/opt/neon-converter"
rm -f "$ROOT/opt/neon-converter/install.sh"   # apt takes care of installing and removing
cat > "$ROOT/usr/bin/neon-converter" <<'EOF'
#!/bin/sh
exec /opt/neon-converter/NeonConverter "$@"
EOF
chmod 755 "$ROOT/usr/bin/neon-converter"
sed 's|@EXEC@|neon-converter|' packaging/linux/neon-converter.desktop > "$ROOT/usr/share/applications/neon-converter.desktop"
mkdir -p "$ROOT/usr/share/icons"
cp -a "$INTERNAL/linux/icons" "$ROOT/usr/share/icons/hicolor"
install -m 644 assets/fonts/NeonIcons.ttf "$ROOT/usr/share/fonts/truetype/neon-converter/"
install -m 644 LICENSE "$ROOT/usr/share/doc/neon-converter/copyright"
install -m 644 THIRD-PARTY-LICENSES.txt "$ROOT/usr/share/doc/neon-converter/"

SIZE_KB="$(du -sk --exclude=DEBIAN "$ROOT" | cut -f1)"
DEPENDS="$(grep -v '^\s*#' packaging/linux/depends.txt | sed '/^\s*$/d' | paste -sd, - | sed 's/,/, /g')"
cat > "$ROOT/DEBIAN/control" <<EOF
Package: neon-converter
Version: $VERSION
Section: utils
Priority: optional
Architecture: amd64
Maintainer: resentfuldragon <63738831+resentfuldragon@users.noreply.github.com>
Installed-Size: $SIZE_KB
Depends: $DEPENDS
Recommends: zenity, libnotify-bin, xdg-utils, x11-xserver-utils, fonts-dejavu-core
Suggests: libreoffice-writer
Homepage: https://libanadam.com
Description: Offline converter for documents, e-books, images, video and audio
 Neon Converter converts documents and e-books (EPUB, PDF, MOBI, AZW3, DOCX,
 ODT, RTF, TXT, Markdown, HTML), pictures (PNG, JPG, WEBP, HEIC, AVIF, GIF,
 SVG, ICO) and video/audio (MP4, MKV, MOV, WEBM, MP3, FLAC, WAV...) on your
 own computer. It can also crop, trim, rotate, reverse and speed up media and
 remove identifying metadata. FFmpeg, Pandoc and Calibre are built in.
EOF
find "$ROOT" -type d -exec chmod 755 {} +
DEB="$DIST/neon-converter-linux-amd64.deb"
dpkg-deb --root-owner-group -Zxz --build "$ROOT" "$DEB"
echo "Package: $DEB ($(du -h "$DEB" | cut -f1))"
OUTPUTS=("$TARBALL" "$DEB")

# 3) AppImage: one file that runs on its own, no install or admin rights (needs FUSE, standard on desktops)
if [ "$APPIMAGE" = 1 ]; then
    TOOL="$WORK/appimagetool-$APPIMAGETOOL_VERSION-x86_64.AppImage"
    if [ ! -s "$TOOL" ]; then
        curl -fL --retry 3 -o "$TOOL.part" \
            "https://github.com/AppImage/appimagetool/releases/download/$APPIMAGETOOL_VERSION/appimagetool-x86_64.AppImage"
        mv "$TOOL.part" "$TOOL"
    fi
    echo "$APPIMAGETOOL_SHA256  $TOOL" | sha256sum -c - || { rm -f "$TOOL"; exit 1; }
    chmod 755 "$TOOL"
    ADIR="$WORK/AppDir"
    rm -rf "$ADIR"
    mkdir -p "$ADIR/opt" "$ADIR/usr/share/icons"
    cp -a "$APP" "$ADIR/opt/neon-converter"
    rm -f "$ADIR/opt/neon-converter/install.sh"   # the AppImage adds its own menu entry (AppRun)
    install -m 755 packaging/linux/AppRun "$ADIR/AppRun"
    sed 's|@EXEC@|NeonConverter|' packaging/linux/neon-converter.desktop > "$ADIR/neon-converter.desktop"
    cp "$INTERNAL/linux/icons/256x256/apps/neon-converter.png" "$ADIR/neon-converter.png"
    ln -s neon-converter.png "$ADIR/.DirIcon"
    cp -a "$INTERNAL/linux/icons" "$ADIR/usr/share/icons/hicolor"
    APPIMG="$DIST/NeonConverter-Linux-x86_64.AppImage"
    rm -f "$APPIMG"
    # --appimage-extract-and-run: build machines and containers often have no FUSE
    ARCH=x86_64 VERSION="$VERSION" "$TOOL" --appimage-extract-and-run --no-appstream --comp zstd "$ADIR" "$APPIMG"
    chmod 755 "$APPIMG"
    echo "AppImage: $APPIMG ($(du -h "$APPIMG" | cut -f1))"
    OUTPUTS+=("$APPIMG")
fi

(cd "$DIST" && sha256sum "${OUTPUTS[@]##*/}" > SHA256SUMS-linux.txt)
cat "$DIST/SHA256SUMS-linux.txt"
