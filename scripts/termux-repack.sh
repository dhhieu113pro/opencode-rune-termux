#!/usr/bin/env bash
# Turn an official linux-arm64 Rune AppImage into a Termux-installable bundle.
set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "usage: termux-repack.sh <appimage> <out-dir> <version>" >&2
  exit 2
fi

appimage=$1
outdir=$2
version=$3

command -v patchelf >/dev/null 2>&1 || { echo "patchelf is required" >&2; exit 2; }
[ -r "$appimage" ] || { echo "cannot read AppImage: $appimage" >&2; exit 2; }
appimage=$(cd "$(dirname "$appimage")" && pwd)/$(basename "$appimage")
mkdir -p "$outdir"
outdir=$(cd "$outdir" && pwd)

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
(cd "$work" && "$appimage" --appimage-extract >/dev/null)

bin="$work/squashfs-root/usr/bin/opencode-rune"
[ -f "$bin" ] || { echo "AppImage has no usr/bin/opencode-rune" >&2; exit 2; }
patchelf --set-interpreter /data/data/com.termux/files/usr/glibc/lib/ld-linux-aarch64.so.1 \
  --force-rpath --set-rpath /data/data/com.termux/files/usr/glibc/lib "$bin"

stage="$outdir/stage"
mkdir -p "$stage"
cp "$bin" "$stage/opencode-rune.termux"

cat > "$stage/opencode-rune-termux" <<'EOF'
#!/bin/sh
set -eu
PREFIX=${PREFIX:-/data/data/com.termux/files/usr}
unset LD_PRELOAD LD_LIBRARY_PATH
GLIBC_LIB="$PREFIX/glibc/lib"
# Mesa 24.2's lavapipe asks for libxml2.so.2; Termux ships libxml2.so.16.
if [ ! -e "$GLIBC_LIB/libxml2.so.2" ]; then
  for f in "$GLIBC_LIB"/libxml2.so.*; do
    [ -e "$f" ] || continue
    ln -sf "${f##*/}" "$GLIBC_LIB/libxml2.so.2" 2>/dev/null || true
    break
  done
fi
export VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-$PREFIX/glibc/share/vulkan/icd.d/lvp_icd.aarch64.json}"
SELF=$(readlink -f "$0" 2>/dev/null || printf '%s\n' "$0")
DIR=$(dirname "$SELF")
exec "$DIR/opencode-rune.termux" "$@"
EOF
chmod +x "$stage/opencode-rune-termux"

cat > "$stage/install.sh" <<'EOF'
#!/bin/sh
set -eu
PREFIX=${PREFIX:-/data/data/com.termux/files/usr}
DEST="${XDG_DATA_HOME:-$HOME/.local/share}/opencode-rune-termux"
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
mkdir -p "$DEST" "$PREFIX/bin"
cp "$DIR/opencode-rune.termux" "$DIR/opencode-rune-termux" "$DEST/"
chmod +x "$DEST/opencode-rune.termux" "$DEST/opencode-rune-termux"
ln -sf "$DEST/opencode-rune-termux" "$PREFIX/bin/opencode-rune-termux"
echo "Installed: $PREFIX/bin/opencode-rune-termux"
EOF
chmod +x "$stage/install.sh"

cat > "$stage/README.md" <<'EOF'
# OpenCode (Rune) for Termux

This bundle repackages the official `linux-arm64` Rune desktop build for
Termux. It uses Mesa lavapipe (software Vulkan) and needs these packages:

```sh
pkg install libxkbcommon-glibc vulkan-icd-loader-glibc \
  mesa-vulkan-icd-swrast-glibc termux-x11-nightly
```

Install and check:

```sh
./install.sh
opencode-rune-termux --version
```

Headless render (no display server needed):

```sh
opencode-rune-termux --snap out.png --size 800x600
```

For an interactive window, install the Termux:X11 companion APK from
https://github.com/termux/termux-x11/releases, start `termux-x11 :0`, and run
the app with `DISPLAY=:0`.
EOF

bundle="$outdir/opencode-rune-termux-$version.tar.xz"
tar -cJf "$bundle" -C "$stage" .
echo "$bundle"
