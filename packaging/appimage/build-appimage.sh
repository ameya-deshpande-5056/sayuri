#!/usr/bin/env bash
# Builds a portable AppImage from a `flutter build linux --release` bundle.
#
# Usage: packaging/appimage/build-appimage.sh <bundle-dir> <output.AppImage> <arch>
#   arch is x86_64 or aarch64.
set -euo pipefail

bundle=${1:?bundle directory}
output=${2:?output path}
arch=${3:-$(uname -m)}

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
appdir=$(mktemp -d)
trap 'rm -rf "$appdir"' EXIT
# mktemp creates 0700; appimagetool rejects an AppDir other users cannot read.
chmod 755 "$appdir"

# Keep the bundle's own layout: the binary's rpath is $ORIGIN/lib, so the
# executable and its lib/ directory must stay siblings.
mkdir -p "$appdir/usr/bin" "$appdir/usr/share/applications" "$appdir/usr/share/icons"
cp -a "$bundle"/. "$appdir/usr/bin/"

# Icons: the top-level PNG is what appimagetool embeds.
cp -a "$root/linux/data/icons/hicolor" "$appdir/usr/share/icons/"
cp "$root/linux/data/icons/hicolor/256x256/apps/com.sayuri.sayuri.png" "$appdir/com.sayuri.sayuri.png"

sed 's|^Exec=.*|Exec=sayuri|' "$root/linux/data/sayuri.desktop" \
  > "$appdir/sayuri.desktop"
cp "$appdir/sayuri.desktop" "$appdir/usr/share/applications/sayuri.desktop"

cat > "$appdir/AppRun" <<'EOF'
#!/bin/sh
#
# Flutter's Linux bundle expects its data/ directory next to the executable and
# loads its shared libraries from lib/, which the rpath $ORIGIN/lib resolves.
HERE=$(dirname "$(readlink -f "$0")")
exec "$HERE/usr/bin/sayuri" "$@"
EOF
chmod +x "$appdir/AppRun"

tool="appimagetool-${arch}.AppImage"
if [ ! -x "$here/$tool" ]; then
  curl -fsSL -o "$here/$tool" \
    "https://github.com/AppImage/appimagetool/releases/download/continuous/${tool}"
  chmod +x "$here/$tool"
fi

ARCH="$arch" "$here/$tool" --appimage-extract-and-run --no-appstream \
  "$appdir" "$output"
echo "wrote $output"
