#!/usr/bin/env python3
"""Render every Sayuri app icon from the master artwork.

Usage (needs Pillow):

    python3 tool/render_app_icons.py store/icon/sayuri-icon-2048.png

The master is the 2048 px render of `store/icon/sayuri-icon-v9.svg`; this
script derives the Android launcher and adaptive icons, the Linux hicolor set,
the iOS and macOS appiconsets, the Windows .ico and the store listings from it,
so all platforms share one design. The Android monochrome layer is rasterised
from the flower glyph vector in `res/drawable/ic_stat_sayuri.xml`, because the
system only reads that layer's alpha (see `render_glyph`). Regenerate the master with:

    google-chrome --headless=new --default-background-color=00000000 \\
      --force-device-scale-factor=2 --window-size=1024,1024 \\
      --screenshot=/tmp/sayuri-icon-2048.png file:///tmp/icon_wrap.html
"""

import re
import struct
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
BACKGROUND = (58, 21, 24, 255)  # the deep indigo ground of the artwork


def resized(master: Image.Image, size: int) -> Image.Image:
    return master.resize((size, size), Image.Resampling.LANCZOS)


# --------------------------------------------------------------------------
# Monochrome launcher layer (Android 13 themed icons)
# --------------------------------------------------------------------------

# The flower glyph the notification already uses. The monochrome layer cannot
# come from the colour master: the system only reads this layer's alpha, so a
# full-bleed tile would render as a solid blob instead of the flower.
GLYPH_VECTOR = ROOT / 'android/app/src/main/res/drawable/ic_stat_sayuri.xml'
GLYPH_VIEWPORT = 1024.0


# The rasterizer draws absolute M (moveto), L (lineto), C (cubic curve) and Z
# (close) only. Any other command must be an error, never a silent skip: a
# dropped segment would ship a wrong themed icon that is only visible on
# Android 13+ devices.
_PATH_TOKEN = re.compile(r'[A-Za-z]|-?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][-+]?\d+)?')
_SUPPORTED_COMMANDS = frozenset('MLCZ')


def flatten_path(data: str, steps: int = 32) -> list[list[tuple[float, float]]]:
    """Flatten absolute M/L/C/Z path data into polylines.

    Implicit repeated coordinate pairs are supported, so the extra pairs after
    an `M` are linetos and an `L` or `C` can carry several segments. Any
    unsupported command (relative moves, H/V/S/Q/T/A, stray numbers after `Z`)
    raises ValueError so an edit to the glyph cannot ship a wrong icon quietly.
    """
    tokens = _PATH_TOKEN.findall(data)
    subpaths: list[list[tuple[float, float]]] = []
    current: list[tuple[float, float]] | None = None
    command: str | None = None
    x = y = 0.0
    i = 0

    def numbers(count: int) -> list[float]:
        nonlocal i
        chunk = tokens[i:i + count]
        if len(chunk) < count or any(token.isalpha() for token in chunk):
            raise ValueError(
                f'command {command} needs {count} numbers, found {chunk!r}'
            )
        i += count
        return [float(value) for value in chunk]

    while i < len(tokens):
        token = tokens[i]
        if token.isalpha():
            i += 1
            if token not in _SUPPORTED_COMMANDS:
                raise ValueError(
                    f'unsupported SVG path command {token!r}: the monochrome '
                    'rasterizer only understands absolute M, L, C and Z'
                )
            command = token
            if token == 'Z':
                # Close the outline explicitly so the stroke joins up.
                if current is not None and len(current) > 2:
                    current.append(current[0])
                current = None
                continue
            if token == 'M':
                x, y = numbers(2)
                current = [(x, y)]
                subpaths.append(current)
                command = 'L'  # further pairs are implicit linetos
                continue
        # A number token continues the last command, as SVG allows.
        if command == 'L':
            if current is None:
                raise ValueError('lineto before any moveto')
            x, y = numbers(2)
            current.append((x, y))
            continue
        if command == 'C':
            if current is None:
                raise ValueError('curveto before any moveto')
            x1, y1, x2, y2, x3, y3 = numbers(6)
            for step in range(1, steps + 1):
                t = step / steps
                inv = 1 - t
                current.append((
                    inv ** 3 * x + 3 * inv ** 2 * t * x1
                    + 3 * inv * t ** 2 * x2 + t ** 3 * x3,
                    inv ** 3 * y + 3 * inv ** 2 * t * y1
                    + 3 * inv * t ** 2 * y2 + t ** 3 * y3,
                ))
            x, y = x3, y3
            continue
        raise ValueError(
            f'unexpected {token!r} after {command or "no"} command'
        )
    return subpaths


def render_glyph(size: int, supersample: int = 3) -> Image.Image:
    """Rasterise the flower glyph into a white-on-transparent layer."""
    xml = GLYPH_VECTOR.read_text(encoding='utf-8')
    scale = size * supersample / GLYPH_VIEWPORT
    mask = Image.new('L', (size * supersample, size * supersample), 0)
    draw = ImageDraw.Draw(mask)
    for tag in re.findall(r'<path\b.*?/>', xml, re.S):
        attrs = dict(re.findall(r'android:(\w+)="([^"]*)"', tag))
        data = attrs.get('pathData')
        if not data:
            continue
        try:
            polylines = flatten_path(data)
        except ValueError as error:
            raise ValueError(f'{GLYPH_VECTOR.name}: {error}') from error
        fill = attrs.get('fillColor', '')
        stroke = attrs.get('strokeColor', '')
        stroke_width = float(attrs.get('strokeWidth') or 0)
        if fill.startswith('#'):
            for points in polylines:
                if len(points) >= 3:
                    draw.polygon(
                        [(px * scale, py * scale) for px, py in points],
                        fill=255,
                    )
        if stroke.startswith('#') and stroke_width > 0:
            width = max(1, round(stroke_width * scale))
            for points in polylines:
                scaled = [(px * scale, py * scale) for px, py in points]
                draw.line(scaled, fill=255, width=width, joint='curve')
                # strokeLineCap="round" in the source vector.
                radius = width / 2
                for cx, cy in (scaled[0], scaled[-1]):
                    draw.ellipse(
                        [cx - radius, cy - radius, cx + radius, cy + radius],
                        fill=255,
                    )
    mask = mask.resize((size, size), Image.Resampling.LANCZOS)
    glyph = Image.new('RGBA', (size, size), (255, 255, 255, 0))
    glyph.putalpha(mask)
    return glyph


def png(master: Image.Image, path: Path, size: int, opaque: bool = False) -> None:
    image = resized(master, size)
    if opaque:
        flattened = Image.new('RGBA', image.size, BACKGROUND)
        flattened.alpha_composite(image)
        # Drop the channel instead of leaving fully opaque alpha: App Store
        # validation rejects any alpha channel on the marketing icon.
        image = flattened.convert('RGB')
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

    # Monochrome layer for Android 13+ themed icons, and the asset
    # `flutter_launcher_icons` would use if it ever regenerates the adaptive
    # icon itself. One render, downscaled to every density.
    glyph = render_glyph(1024)
    glyph.save(ROOT / 'assets/icons/sayuri_monochrome.png', 'PNG', optimize=True)
    for folder, size in {
        'drawable-mdpi': 108,
        'drawable-hdpi': 162,
        'drawable-xhdpi': 216,
        'drawable-xxhdpi': 324,
        'drawable-xxxhdpi': 432,
    }.items():
        glyph.resize((size, size), Image.Resampling.LANCZOS).save(
            android / folder / 'ic_launcher_monochrome.png',
            'PNG',
            optimize=True,
        )

    # Linux hicolor theme.
    for size in (16, 24, 32, 48, 64, 128, 256, 512):
        png(
            master,
            ROOT / f'linux/data/icons/hicolor/{size}x{size}/apps/com.sayuri.sayuri.png',
            size,
        )

    # iOS appiconset. The names and sizes are the ones in Contents.json; iOS
    # rejects an alpha channel, so every size is flattened onto the ground.
    ios = ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
    for name, size in {
        'Icon-App-20x20@1x': 20,
        'Icon-App-20x20@2x': 40,
        'Icon-App-20x20@3x': 60,
        'Icon-App-29x29@1x': 29,
        'Icon-App-29x29@2x': 58,
        'Icon-App-29x29@3x': 87,
        'Icon-App-40x40@1x': 40,
        'Icon-App-40x40@2x': 80,
        'Icon-App-40x40@3x': 120,
        'Icon-App-60x60@2x': 120,
        'Icon-App-60x60@3x': 180,
        'Icon-App-76x76@1x': 76,
        'Icon-App-76x76@2x': 152,
        'Icon-App-83.5x83.5@2x': 167,
        'Icon-App-1024x1024@1x': 1024,
    }.items():
        png(master, ios / f'{name}.png', size, opaque=True)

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
