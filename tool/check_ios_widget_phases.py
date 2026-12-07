#!/usr/bin/env python3
"""Guard the iOS/macOS Xcode phase order against the "Cycle inside Runner" bug.

`flutter create` gives Runner a "Thin Binary" script phase whose input is the
app's Info.plist. Embedding a WidgetKit extension after that phase makes Xcode
report a dependency cycle, because copying the .appex changes Runner.app and
re-runs the Info.plist step. `tool/configure_widget_targets.rb` fixes this by
placing the embed phase before Thin Binary and by dropping the Info.plist
input; this check fails the build if either invariant regresses.

Usage: python3 tool/check_ios_widget_phases.py ios|macos [--fix]

`--fix` rewrites the project in place (moves the embed phase, drops the
Info.plist input) before validating. It is a text-level no-op on a project that
is already correct, so CI can run it unconditionally after the Ruby setup.

Exit codes: 0 = ok or no embed phase (nothing to check yet), 1 = violation.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

PROJECTS = {
    "ios": "ios/Runner.xcodeproj/project.pbxproj",
    "macos": "macos/Runner.xcodeproj/project.pbxproj",
}

EMBED_NAMES = ("Embed Foundation Extensions", "Embed App Extensions")


def fix_project(text: str) -> tuple[str, list[str]]:
    """Move the embed phase before Thin Binary and drop the plist input."""
    changes: list[str] = []
    match = re.search(
        r"(/\* Runner \*/ = \{\s*isa = PBXNativeTarget;.*?buildPhases = \()"
        r"(.*?)(\);)",
        text,
        re.S,
    )
    if match:
        head, body, tail = match.groups()
        lines = body.splitlines(keepends=True)
        embed_i = next(
            (i for i, line in enumerate(lines)
             if any(f"/* {name} */" in line for name in EMBED_NAMES)),
            None,
        )
        thin_i = next(
            (i for i, line in enumerate(lines) if "/* Thin Binary */" in line),
            None,
        )
        if embed_i is not None and embed_i > 0:
            moved = lines.pop(embed_i)
            # `body` starts with the newline after `(`; keep that newline in
            # front of the moved entry so it does not glue to `buildPhases = (`.
            if not moved.startswith("\n"):
                moved = "\n" + moved.lstrip("\n")
            while lines and not lines[0].strip():
                lines.pop(0)
            lines.insert(0, moved)
            text = text[:match.start()] + head + "".join(lines) + tail + \
                text[match.end():]
            changes.append(
                "moved the embed phase to the top (above Run Script/Thin Binary)"
            )

    thin_block = re.search(
        r"(/\* Thin Binary \*/ = \{.*?inputPaths = \()(.*?)(\);.*?\};)",
        text,
        re.S,
    )
    if thin_block and "INFOPLIST_PATH" in thin_block.group(2):
        kept = "".join(
            line for line in thin_block.group(2).splitlines(keepends=True)
            if "INFOPLIST_PATH" not in line
        )
        text = text[:thin_block.start()] + thin_block.group(1) + kept + \
            thin_block.group(3) + text[thin_block.end():]
        changes.append("removed the Info.plist input from Thin Binary")
    return text, changes


def main() -> int:
    args = [a for a in sys.argv[1:] if a != "--fix"]
    fix = "--fix" in sys.argv[1:]
    platform = args[0] if args else ""
    if len(args) > 1:
        print("usage: check_ios_widget_phases.py ios|macos [--fix]", file=sys.stderr)
        return 2
    if platform not in PROJECTS:
        print("usage: check_ios_widget_phases.py ios|macos [--fix]", file=sys.stderr)
        return 2

    path = Path(PROJECTS[platform])
    if not path.exists():
        print(f"error: {path} not found", file=sys.stderr)
        return 1
    text = path.read_text()
    if fix:
        text, changes = fix_project(text)
        if changes:
            path.write_text(text)
            for change in changes:
                print(f"{platform}: {change}")
        else:
            print(f"{platform}: already ordered, nothing to fix")

    target = re.search(
        r"/\* Runner \*/ = \{\s*isa = PBXNativeTarget;.*?buildPhases = \((.*?)\);",
        text,
        re.S,
    )
    if not target:
        print(f"error: Runner target not found in {path}", file=sys.stderr)
        return 1
    phases = re.findall(r"/\* ([^*]+) \*/", target.group(1))

    embed_at = next(
        (i for i, name in enumerate(phases) if name.strip() in EMBED_NAMES), None
    )
    thin_at = next(
        (i for i, name in enumerate(phases) if name.strip() == "Thin Binary"), None
    )

    if embed_at is None:
        print(f"{platform}: no extension embed phase yet, nothing to check")
        return 0
    if thin_at is None:
        # The macOS template has no Thin Binary phase, so no cycle is possible.
        print(f"{platform}: extension embed phase present, no Thin Binary phase")
        return 0
    if embed_at > thin_at:
        print(
            f"error: {platform}: '{phases[embed_at].strip()}' is after Thin Binary "
            f"({phases}); Xcode will report 'Cycle inside Runner'. Run "
            "tool/configure_widget_targets.rb.",
            file=sys.stderr,
        )
        return 1
    if embed_at != 0:
        print(
            f"{platform}: warning: embed phase is not the first Runner phase "
            f"({phases}); Flutter's documented order puts it above Run Script",
            file=sys.stderr,
        )

    thin_block = re.search(
        r"/\* Thin Binary \*/ = \{.*?shellScript = .*?;\s*\};", text, re.S
    )
    if thin_block and "INFOPLIST_PATH" in thin_block.group(0).split(
        "shellScript"
    )[0]:
        print(
            f"error: {platform}: Thin Binary still lists INFOPLIST_PATH as an "
            "input; this re-creates the cycle when an extension is embedded.",
            file=sys.stderr,
        )
        return 1

    print(f"{platform}: widget embed phase precedes Thin Binary, no plist input")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
