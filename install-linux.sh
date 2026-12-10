#!/usr/bin/env bash
# Neon Converter setup for Linux (Ubuntu, Debian, Mint, Pop!_OS, ... on x86_64).
#
# One command (downloads the latest release and installs it):
#   curl -fsSL https://raw.githubusercontent.com/resentfuldragon/neon-converter/main/install-linux.sh | bash
#
#   ... | bash -s -- --user        install just for you, without admin rights (in ~/.local)
#   ... | bash -s -- --uninstall   remove it again
#   ./install.sh --check           list system packages the app still needs (no-admin installs)
#
# Inside an extracted NeonConverter-linux-x86_64.tar.gz this script is "install.sh" and installs that copy
# for your user (no admin rights needed):   ./install.sh    /    ./install.sh --uninstall
set -euo pipefail

REPO="resentfuldragon/neon-converter"
DL="https://github.com/$REPO/releases/latest/download"
APPDIR="${XDG_DATA_HOME:-$HOME/.local/share}"
OPT="$HOME/.local/opt/neon-converter"
BIN="$HOME/.local/bin/neon-converter"
DESKTOP="$APPDIR/applications/neon-converter.desktop"
ICONS="$APPDIR/icons/hicolor"
FONTDIR="$APPDIR/fonts/neon-converter"
NAUTILUS="$APPDIR/nautilus/scripts/Neon Converter"
SETTINGS="$APPDIR/neon-converter"

say()  { printf '\033[1;36m%s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m%s\033[0m\n' "$*" >&2; }
die()  { printf '\033[1;31mError: %s\033[0m\n' "$*" >&2; exit 1; }

MODE=auto UNINSTALL=0 LAUNCH=1 CHECK=0
for arg in "$@"; do
    case "$arg" in
        --user) MODE=user ;;
        --system) MODE=system ;;
        --uninstall) UNINSTALL=1 ;;
        --no-launch) LAUNCH=0 ;;
        --check) CHECK=1 ;;
        -h|--help) sed -n '2,13p' "$0" 2>/dev/null || true; exit 0 ;;
        *) die "unknown option: $arg" ;;
    esac
done
SUDO=sudo
if [ "$(id -u)" = 0 ]; then
    SUDO=""
    [ "$MODE" != user ] || die "--user installs for one person: run it as that user, not as root."
fi

HERE=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

refresh_caches() {
    command -v update-desktop-database >/dev/null && update-desktop-database -q "$APPDIR/applications" 2>/dev/null || true
    command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -q -t "$ICONS" 2>/dev/null || true
    command -v fc-cache >/dev/null && fc-cache "$FONTDIR" 2>/dev/null || true
}

add_files_menu() {  # Files (Nautilus): right-click files > Scripts > Neon Converter
    local exe="$1"
    command -v nautilus >/dev/null || return 0
    mkdir -p "$(dirname "$NAUTILUS")"
    cat > "$NAUTILUS" <<EOF
#!/bin/sh
# Opens the selected files in Neon Converter (Files: right-click > Scripts > Neon Converter)
set -f
IFS='
'
exec "$exe" \$NAUTILUS_SCRIPT_SELECTED_FILE_PATHS
EOF
    chmod 755 "$NAUTILUS"
}

missing_packages() {  # $1 = depends.txt: prints the packages (one per line) that aren't installed
    command -v dpkg-query >/dev/null || return 0
    local line alt pkg ok first
    grep -v '^[[:space:]]*#' "$1" | sed '/^[[:space:]]*$/d' | while IFS= read -r line; do
        ok=0 first=""
        IFS='|' read -ra alts <<< "$line"
        for alt in "${alts[@]}"; do
            pkg="$(echo "$alt" | sed 's/(.*)//; s/[[:space:]]//g')"
            [ -n "$first" ] || first="$pkg"
            if dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "ok installed"; then ok=1; break; fi
        done
        if [ "$ok" = 0 ]; then
            for alt in "${alts[@]}"; do  # suggest the alternative this system's apt knows about
                pkg="$(echo "$alt" | sed 's/(.*)//; s/[[:space:]]//g')"
                if command -v apt-cache >/dev/null && [ -n "$(apt-cache policy "$pkg" 2>/dev/null | grep 'Candidate:' | grep -v '(none)')" ]; then
                    first="$pkg"; break
                fi
            done
            echo "$first"
        fi
    done
}

wait_for_close() {  # don't pull the app out from under a conversion that's still running
    local pattern="$1"
    pgrep -f "$pattern" >/dev/null 2>&1 || return 0
    warn "Neon Converter is open: close it to continue (waiting up to 2 minutes)..."
    for _ in $(seq 120); do
        pgrep -f "$pattern" >/dev/null 2>&1 || return 0
        sleep 1
    done
    warn "Closing Neon Converter."
    pkill -f "$pattern" 2>/dev/null || true
    sleep 1
}

remove_user_install() {
    local found=0
    [ -e "$OPT" ] && found=1
    rm -rf "$OPT" "$BIN" "$DESKTOP" "$FONTDIR"
    find "$ICONS" -name 'neon-converter.png' -delete 2>/dev/null || true
    return $((1 - found))
}

uninstall() {
    wait_for_close "/neon-converter/NeonConverter"
    local removed=0
    if remove_user_install; then removed=1; say "Removed Neon Converter from $OPT"; fi
    if dpkg-query -W -f='${Status}' neon-converter 2>/dev/null | grep -q "ok installed"; then
        say "Removing the neon-converter package${SUDO:+ (asks for your password)}..."
        $SUDO apt-get remove -y neon-converter && removed=1
    fi
    rm -f "$NAUTILUS"
    rm -rf "$SETTINGS"
    refresh_caches
    if [ "$removed" = 1 ]; then say "Neon Converter is uninstalled (your settings were removed too)."
    else say "Neon Converter wasn't installed."; fi
}

# ---- install the extracted app folder (the one this script sits in) into ~/.local, no admin rights
install_user_from() {
    local src="$1"
    [ -x "$src/NeonConverter" ] || die "no NeonConverter app next to this script ($src)."
    wait_for_close "$OPT/NeonConverter"
    say "Installing Neon Converter for $(id -un) in $OPT ..."
    mkdir -p "$(dirname "$OPT")" "$(dirname "$BIN")" "$(dirname "$DESKTOP")" "$FONTDIR"
    if [ "$(readlink -f "$src")" != "$(readlink -f "$OPT")" ]; then
        rm -rf "$OPT.new"
        cp -a "$src" "$OPT.new"   # install.sh comes along: ~/.local/opt/neon-converter/install.sh --uninstall
        rm -rf "$OPT"
        mv "$OPT.new" "$OPT"
    fi
    cat > "$BIN" <<EOF
#!/bin/sh
exec "$OPT/NeonConverter" "\$@"
EOF
    chmod 755 "$BIN"
    sed "s|@EXEC@|\"$OPT/NeonConverter\"|" "$OPT/_internal/linux/neon-converter.desktop" > "$DESKTOP"
    (cd "$OPT/_internal/linux/icons" && find . -name '*.png' | while read -r f; do
        mkdir -p "$ICONS/$(dirname "$f")"; cp "$f" "$ICONS/$f"; done)
    cp "$OPT/_internal/assets/fonts/NeonIcons.ttf" "$FONTDIR/"
    add_files_menu "$BIN"
    refresh_caches
    local missing
    missing="$(missing_packages "$OPT/_internal/linux/depends.txt" | tr '\n' ' ')"
    if [ -n "${missing// /}" ]; then
        warn "Some features (e-book conversions through Calibre) need system packages that aren't installed yet."
        warn "Add them with:   sudo apt install $missing"
    fi
    say "Done! Open Neon Converter from your apps menu, or run: neon-converter"
    case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) warn "(~/.local/bin isn't on your PATH yet: it will be after you log out and in.)" ;; esac
    [ "$LAUNCH" = 0 ] || [ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] || (setsid "$OPT/NeonConverter" >/dev/null 2>&1 < /dev/null &)
}

download() {  # url file
    if command -v curl >/dev/null; then curl -fL --retry 3 --progress-bar -o "$2" "$1"
    elif command -v wget >/dev/null; then wget -q --show-progress -O "$2" "$1"
    else die "needs curl or wget (sudo apt install curl)"; fi
}

verify() {  # file: check against the release's SHA256SUMS-linux.txt
    local sums="$TMP/SHA256SUMS-linux.txt" name
    name="$(basename "$1")"
    download "$DL/SHA256SUMS-linux.txt" "$sums" 2>/dev/null || die "couldn't download the checksums to verify $name."
    (cd "$(dirname "$1")" && grep " $name\$" "$sums" | sha256sum -c --quiet -) || die "$name failed its checksum; try again."
    say "Checksum OK: $name"
}

# ===================================================================== main
# (all in a function, so that with  curl ... | bash  the whole script is downloaded before anything runs)
main() {
    if [ "$UNINSTALL" = 1 ]; then uninstall; return 0; fi
    if [ "$CHECK" = 1 ]; then
        local list="$HERE/_internal/linux/depends.txt"
        [ -f "$list" ] || list="$OPT/_internal/linux/depends.txt"
        [ -f "$list" ] || die "--check works from the app folder (NeonConverter/install.sh)."
        missing_packages "$list"
        return 0
    fi

    if [ -n "$HERE" ] && [ -x "$HERE/NeonConverter" ] && [ "$MODE" != system ]; then
        install_user_from "$HERE"   # running inside an extracted archive
        return 0
    fi

    [ "$(uname -s)" = Linux ] || die "this installer is for Linux."
    [ "$(uname -m)" = x86_64 ] || die "Neon Converter is built for x86_64 (64-bit Intel/AMD) computers; this one is $(uname -m)."

    TMP="$(mktemp -d)"
    trap 'rm -rf "$TMP"' EXIT

    if [ "$MODE" != user ] && command -v apt-get >/dev/null && { [ -z "$SUDO" ] || command -v sudo >/dev/null; }; then
        say "Downloading the latest Neon Converter package..."
        download "$DL/neon-converter_amd64.deb" "$TMP/neon-converter_amd64.deb"
        verify "$TMP/neon-converter_amd64.deb"
        chmod 644 "$TMP/neon-converter_amd64.deb"; chmod 755 "$TMP"   # apt reads it as its own user
        wait_for_close "/opt/neon-converter/NeonConverter"
        say "Installing${SUDO:+ (asks for your password)}..."
        $SUDO apt-get update -q < /dev/null || warn "(Couldn't refresh every package list; trying anyway.)"
        $SUDO apt-get install -y "$TMP/neon-converter_amd64.deb" < /dev/null
        remove_user_install >/dev/null || true   # an older per-user copy would shadow the package
        add_files_menu /usr/bin/neon-converter
        refresh_caches
        say "Done! Open Neon Converter from your apps menu, or run: neon-converter"
        [ "$LAUNCH" = 0 ] || [ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] || (setsid neon-converter >/dev/null 2>&1 < /dev/null &)
    else
        [ "$MODE" = system ] && die "--system needs apt (Ubuntu/Debian); use --user instead."
        say "Downloading the latest Neon Converter..."
        download "$DL/NeonConverter-linux-x86_64.tar.gz" "$TMP/NeonConverter-linux-x86_64.tar.gz"
        verify "$TMP/NeonConverter-linux-x86_64.tar.gz"
        tar -xzf "$TMP/NeonConverter-linux-x86_64.tar.gz" -C "$TMP"
        install_user_from "$TMP/NeonConverter"
    fi
}

main
