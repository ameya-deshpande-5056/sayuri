#!/usr/bin/env python3
"""Render every Sayuri app icon from the master artwork.

Usage (needs Pillow):

    python3 tool/render_app_icons.py store/icon/sayuri-icon-2048.png

The master is the 2048 px render of `store/icon/sayuri-icon-v9.svg`; this
script derives the Android launcher and adaptive icons, the Linux hicolor set,
the macOS appiconset, the Windows .ico and the store listings from it, so all
platforms share one design. Regenerate the master with:

    google-chrome --headless=new --default-background-color=00000000 \\
      --force-device-scale-factor=2 --window-size=1024,1024 \\
      --screenshot=/tmp/sayuri-icon-2048.png file:///tmp/icon_wrap.html
"""

import struct
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
BACKGROUND = (58, 21, 24, 255)  # the deep indigo ground of the artwork


def resized(master: Image.Image, size: int) -> Image.Image:
    return master.resize((size, size), Image.Resampling.LANCZOS)


def png(master: Image.Image, path: Path, size: int, opaque: bool = False) -> None:
    image = resized(master, size)
    if opaque:
        flattened = Image.new('RGBA', image.size, BACKGROUND)
        flattened.alpha_composite(image)
        image = flattened
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, 'PNG', optimize=True)


def main() -> None:
    master_path = Path(sys.argv[1]) if len(sys.argv) > 1 else (
        ROOT / 'store/icon/sayuri-icon-2048.png'
    )
    master = Image.open(master_path).convert('RGBA')
    if master.width != master.height:
        raise SystemExit(f'{master_path} is not square: {master.size}')

    png(master, ROOT / 'store/icon/sayuri-icon-1024.png', 1024, opaque=True)
    png(master, ROOT / 'store/icon/sayuri-icon-2048.png', 2048)

    # Android launcher icons (legacy, rounded by the launcher on old versions).
    android = ROOT / 'android/app/src/main/res'
    for folder, size in {
        'mipmap-mdpi': 48,
        'mipmap-hdpi': 72,
        'mipmap-xhdpi': 96,
        'mipmap-xxhdpi': 144,
        'mipmap-xxxhdpi': 192,
    }.items():
        png(master, android / folder / 'ic_launcher.png', size)
        png(master, android / folder / 'ic_launcher_round.png', size)

    # Adaptive icon foreground: full-bleed artwork, the XML insets it safely.
    for folder, size in {
        'drawable-mdpi': 108,
        'drawable-hdpi': 162,
        'drawable-xhdpi': 216,
        'drawable-xxhdpi': 324,
        'drawable-xxxhdpi': 432,
    }.items():
        png(master, android / folder / 'ic_launcher_foreground.png', size)

    # Linux hicolor theme.
    for size in (16, 24, 32, 48, 64, 128, 256, 512):
        png(
            master,
            ROOT / f'linux/data/icons/hicolor/{size}x{size}/apps/sayuri.png',
            size,
        )

    # macOS appiconset (opaque: Xcode rejects alpha in app icons).
    for size in (16, 32, 64, 128, 256, 512, 1024):
        png(
            master,
            ROOT / f'macos/Runner/Assets.xcassets/AppIcon.appiconset/'
            f'app_icon_{size}.png',
            size,
            opaque=True,
        )

    # Windows multi-size icon.
    ico_sizes = (16, 24, 32, 48, 64, 128, 256)
    ico_path = ROOT / 'windows/runner/resources/app_icon.ico'
    images = [resized(master, size) for size in ico_sizes]
    images[-1].save(
        ico_path,
        format='ICO',
        append_images=images[:-1],
        sizes=[(size, size) for size in ico_sizes],
    )

    # Store listings.
    png(master, ROOT / 'store/playstore.png', 512, opaque=True)
    png(master, ROOT / 'store/appstore.png', 1024, opaque=True)

    # Report what changed.
    for path in sorted(ROOT.glob('**/app_icon.ico')) + sorted(
        ROOT.glob('**/*ic_launcher*.png')
    ):
        with open(path, 'rb') as handle:
            header = handle.read(24)
        if header[:8] == b'\x89PNG\r\n\x1a\n':
            width, height = struct.unpack('>II', header[16:24])
            print(f'{path.relative_to(ROOT)}: {width}x{height}')


if __name__ == '__main__':
    main()
