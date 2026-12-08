#!/usr/bin/env python3
"""The one implementation of the iOS/macOS widget phase rules.

`flutter create` gives Runner a "Thin Binary" script phase whose input is the
app's Info.plist. Embedding a WidgetKit extension *after* that phase makes Xcode
report "Cycle inside Runner", because copying the .appex changes Runner.app, the
Info.plist step is re-run, and Thin Binary waits for it. Meanwhile Flutter's own
`xcode_thin_binary_build_phase_input_paths_migration` re-adds the plist input on
every `flutter build ios`, so a clean tree is not enough: the *order* is the
load-bearing invariant.

Both rules live here and nowhere else. `tool/configure_widget_targets.rb`
creates the extension target and then calls this script with `--fix`; the
release workflow calls it before the build and again after `pod install`.
Tests in `test/ios_widget_phases_test.dart` drive it against fixture projects.

Usage: python3 tool/check_ios_widget_phases.py ios|macos [--fix]

`--fix` normalises the project text in place (moves the embed phase above
everything else, drops the Info.plist input from Thin Binary) and then
validates. It is idempotent: a project that already satisfies both rules is
left byte-for-byte unchanged.

Exit codes: 0 = ok or no embed phase (nothing to check yet), 1 = violation,
2 = usage error.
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

RUNNER_TARGET = re.compile(
    r"(/\* Runner \*/ = \{\s*isa = PBXNativeTarget;.*?buildPhases = \()"
    r"(.*?)(\);)",
    re.S,
)
THIN_PHASE_INPUTS = re.compile(
    r"(/\* Thin Binary \*/ = \{.*?inputPaths = \()(.*?)(\);.*?\};)",
    re.S,
)


def runner_phase_names(text: str) -> list[str] | None:
    """The Runner target's build phases, in order, or None if it is absent."""
    match = RUNNER_TARGET.search(text)
    if match is None:
        return None
    return [name.strip() for name in re.findall(r"/\* ([^*]+) \*/", match.group(2))]


def embed_index(phases: list[str]) -> int | None:
    return next((i for i, name in enumerate(phases) if name in EMBED_NAMES), None)


def thin_index(phases: list[str]) -> int | None:
    return next((i for i, name in enumerate(phases) if name == "Thin Binary"), None)


def thin_binary_inputs(text: str) -> list[str]:
    """The file-list entries of Thin Binary, without their surrounding quotes."""
    match = THIN_PHASE_INPUTS.search(text)
    if match is None:
        return []
    return [line.strip().strip(",").strip().strip('"')
            for line in match.group(2).splitlines()
            if line.strip() not in ("", ",")]


def violations(text: str) -> list[str]:
    """Every rule breach in this project text. Warnings are not violations."""
    found: list[str] = []
    phases = runner_phase_names(text)
    if phases is None:
        return ["the Runner target has no buildPhases list"]
    embed_at = embed_index(phases)
    thin_at = thin_index(phases)
    if embed_at is not None and thin_at is not None and embed_at > thin_at:
        found.append(
            f"'{phases[embed_at]}' is after Thin Binary ({phases}); Xcode will "
            "report 'Cycle inside Runner'"
        )
    if any("INFOPLIST_PATH" in entry for entry in thin_binary_inputs(text)):
        found.append(
            "Thin Binary lists INFOPLIST_PATH as an input, which re-creates the "
            "cycle once an extension is embedded"
        )
    return found


def normalise(text: str) -> tuple[str, list[str]]:
    """Apply both rules. Returns the new text and the changes that were made."""
    changes: list[str] = []

    match = RUNNER_TARGET.search(text)
    if match is not None:
        head, body, tail = match.groups()
        lines = body.splitlines(keepends=True)
        # The newline after `(` and the indentation before `)` are formatting,
        # not entries; holding them aside keeps a second run byte-identical.
        leading: list[str] = []
        trailing: list[str] = []
        while lines and not lines[0].strip():
            leading.append(lines.pop(0))
        while lines and not lines[-1].strip():
            trailing.insert(0, lines.pop())
        embed_at = next(
            (i for i, line in enumerate(lines)
             if any(f"/* {name} */" in line for name in EMBED_NAMES)),
            None,
        )
        if embed_at is not None and embed_at > 0:
            lines.insert(0, lines.pop(embed_at))
            new_body = "".join(leading) + "".join(lines) + "".join(trailing)
            text = text[:match.start()] + head + new_body + tail + \
                text[match.end():]
            changes.append(
                "moved the embed phase to the top (above Run Script/Thin Binary)"
            )

    thin_inputs = THIN_PHASE_INPUTS.search(text)
    if thin_inputs is not None and "INFOPLIST_PATH" in thin_inputs.group(2):
        kept = "".join(
            line for line in thin_inputs.group(2).splitlines(keepends=True)
            if "INFOPLIST_PATH" not in line
        )
        text = text[:thin_inputs.start()] + thin_inputs.group(1) + kept + \
            thin_inputs.group(3) + text[thin_inputs.end():]
        changes.append("removed the Info.plist input from Thin Binary")

    return text, changes


def check_text(text: str, platform: str) -> int:
    """Print the verdict for one project. Returns the process exit code."""
    phases = runner_phase_names(text)
    if phases is None:
        print("error: Runner target not found", file=sys.stderr)
        return 1
    embed_at = embed_index(phases)
    if embed_at is None:
        print(f"{platform}: no extension embed phase yet, nothing to check")
        return 0
    if thin_index(phases) is None:
        # The macOS template has no Thin Binary phase, so no cycle is possible.
        print(f"{platform}: extension embed phase present, no Thin Binary phase")
        return 0
    found = violations(text)
    if found:
        for message in found:
            print(f"error: {platform}: {message}", file=sys.stderr)
        print(
            "error: run tool/check_ios_widget_phases.py "
            f"{platform} --fix (or tool/configure_widget_targets.rb {platform})",
            file=sys.stderr,
        )
        return 1
    if embed_at != 0:
        print(
            f"{platform}: warning: embed phase is not the first Runner phase "
            f"({phases}); Flutter's documented order puts it above Run Script",
            file=sys.stderr,
        )
    print(f"{platform}: widget embed phase precedes Thin Binary, no plist input")
    return 0


def main(argv: list[str] | None = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    fix = "--fix" in args
    args = [arg for arg in args if arg != "--fix"]
    if len(args) != 1 or args[0] not in PROJECTS:
        print(
            "usage: check_ios_widget_phases.py ios|macos [--fix]",
            file=sys.stderr,
        )
        return 2
    platform = args[0]

    path = Path(PROJECTS[platform])
    if not path.exists():
        print(f"error: {path} not found", file=sys.stderr)
        return 1
    text = path.read_text()
    if fix:
        text, changes = normalise(text)
        if changes:
            path.write_text(text)
            for change in changes:
                print(f"{platform}: {change}")
        else:
            print(f"{platform}: already ordered, nothing to fix")
    return check_text(text, platform)


if __name__ == "__main__":
    raise SystemExit(main())
