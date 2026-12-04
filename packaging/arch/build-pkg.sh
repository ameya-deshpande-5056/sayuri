#!/usr/bin/env bash
# Builds an Arch Linux package (.pkg.tar.zst) from a release bundle without
# needing makepkg: writes .PKGINFO, generates .MTREE with bsdtar and archives.
#
# Usage: packaging/arch/build-pkg.sh <bundle-dir> <version> <arch> <out-dir>
#   arch is x86_64 or aarch64 (Arch calls 64-bit ARM "aarch64").
set -euo pipefail

bundle=${1:?bundle directory}
version=${2:?version}
arch=${3:?arch}
outdir=${4:?output directory}

# Make the output directory absolute so the archive is still written to it after
# we cd into the staging tree below.
mkdir -p "$outdir"
outdir=$(cd "$outdir" && pwd)

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

pkgdir="$work/pkg"
install -d "$pkgdir/opt/sayuri" \
  "$pkgdir/usr/bin" \
  "$pkgdir/usr/share/applications" \
  "$pkgdir/usr/share/icons"
cp -a "$bundle"/. "$pkgdir/opt/sayuri/"
ln -s /opt/sayuri/sayuri "$pkgdir/usr/bin/sayuri"
cp "$root/linux/data/sayuri.desktop" "$pkgdir/usr/share/applications/"
cp -a "$root/linux/data/icons/hicolor" "$pkgdir/usr/share/icons/"

size=$(du -sb --apparent-size "$pkgdir" | cut -f1)
cat > "$pkgdir/.PKGINFO" <<EOF
pkgname = sayuri
pkgbase = sayuri
pkgver = ${version}-1
pkgdesc = Clean-room, open-source music player for your own library
url = https://github.com/sayuri-player/sayuri
builddate = $(date +%s)
packager = Sayuri Maintainers <maintainers@sayuri.invalid>
size = ${size}
arch = ${arch}
license = MIT
depend = gtk3
depend = mpv
provides = sayuri
EOF

mkdir -p "$outdir"
out="$outdir/sayuri-${version}-1-${arch}.pkg.tar.zst"
(
  cd "$pkgdir"
  if command -v bsdtar >/dev/null; then
    bsdtar -czf .MTREE --format=mtree \
      --options='!all,use-set,type,uid,gid,mode,time,size,md5,sha256,link' \
      .PKGINFO opt usr
    tar --zstd -cf "$out" .PKGINFO .MTREE opt usr
  else
    # pacman treats .MTREE as optional; the CI image installs libarchive-tools.
    echo "warning: bsdtar not found, packaging without .MTREE" >&2
    tar --zstd -cf "$out" .PKGINFO opt usr
  fi
)
echo "wrote $out"
