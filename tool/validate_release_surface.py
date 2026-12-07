#!/usr/bin/env python3
"""Static consistency checks for Sayuri's release surface.

Validates the GitHub Actions workflow, the packaging recipes and the native
project wiring *without* running a build, so a tag push is not the first time
they are parsed. Run from the repository root:

    python3 tool/validate_release_surface.py

Exits 1 on any error; warnings are printed but do not fail.
"""

from __future__ import annotations

import configparser
import json
import plistlib
import re
import struct
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

try:
    import yaml
except ImportError:  # pragma: no cover - CI installs PyYAML
    print("PyYAML is required: pip install pyyaml")
    raise SystemExit(2)

ROOT = Path(__file__).resolve().parent.parent
ERRORS: list[str] = []
WARNINGS: list[str] = []
CHECKS = 0


def check(condition: bool, message: str) -> bool:
    global CHECKS
    CHECKS += 1
    if not condition:
        ERRORS.append(message)
    return condition


def warn(message: str) -> None:
    WARNINGS.append(message)


def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8")


def exists(path: str) -> bool:
    return (ROOT / path).exists()


# --------------------------------------------------------------------------
# Workflow: triggers, uploads and per-job producers
# --------------------------------------------------------------------------

# Commands that create files in a directory. Deliberately excludes checksum
# writes: a sha256sum redirect must not count as producing the artefact it
# hashes.
WRITE_VERBS = re.compile(
    r"(?:"
    r"mkdir\s+-p|"
    r"\bcp\s|"
    r"\bmv\s|"
    r"\b7z\s+a|"
    r"\bhdiutil\s+create|"
    r"flatpak\s+build-bundle|"
    r"-t\s|\s-t\s|"
    r"packaging/[\w./-]+"
    r")"
)


def validate_workflow() -> dict:
    path = ".github/workflows/release.yml"
    check(exists(path), f"{path} exists")
    if not exists(path):
        return {}
    raw = read(path)
    workflow = yaml.safe_load(raw)
    check(isinstance(workflow, dict), f"{path} parses as a mapping")
    # PyYAML implements YAML 1.1, where the bare key `on` is a boolean.
    triggers = workflow.get("on") or workflow.get(True) or {}
    check("push" in triggers and "tags" in triggers.get("push", {}),
          "release workflow triggers on tag pushes")
    check("workflow_dispatch" in triggers, "release workflow is runnable by hand")
    check("contents" in (workflow.get("permissions") or {}),
          "release workflow requests contents permission")

    jobs = workflow.get("jobs", {})
    check("publish" in jobs, "release workflow has a publish job")

    # Bundle identifiers / version flags that keep updates installable.
    for job_name, job in jobs.items():
        for step in job.get("steps", []):
            uses = str(step.get("uses", ""))
            if not uses.startswith("actions/upload-artifact"):
                continue
            upload_path = str((step.get("with") or {}).get("path", ""))
            check(upload_path.startswith("dist/"),
                  f"{job_name}: upload path '{upload_path}' is under dist/")
            index = job["steps"].index(step)
            producers = [
                s.get("run", "")
                for s in job["steps"][:index]
                if isinstance(s.get("run"), str)
            ]
            upload_dir = upload_path.replace("\\", "/").split("/")[0]
            produced = any(
                re.search(rf"\b{re.escape(upload_dir)}\b", run)
                and WRITE_VERBS.search(run)
                for run in producers
            )
            check(
                produced,
                f"{job_name}: '{upload_path}' is uploaded but no earlier step "
                f"writes into {upload_dir}/",
            )

    # Every artefact the workflow names has to be something a build produces.
    for fragment in [
        "app-release.apk",
        "app-arm64-v8a-release.apk",
        "app-armeabi-v7a-release.apk",
        "app-x86_64-release.apk",
        "iphoneos/Runner.app",
        "Sayuri-${version}-linux-",
        "Sayuri-${version}-windows-",
        "Sayuri-${version}-macos-",
    ]:
        check(fragment in raw, f"workflow builds/produces '{fragment}'")

    # Packaging inputs the workflow references must exist in the repository.
    # Windows paths in `run:` blocks use backslashes; normalise before lookup.
    raw = raw.replace("\\", "/")
    for referenced in [
        "packaging/nfpm.yaml",
        "packaging/appimage/build-appimage.sh",
        "packaging/arch/build-pkg.sh",
        "packaging/flatpak/com.sayuri.sayuri.yml",
        "packaging/windows/sayuri.iss",
        "assets/changelog/CHANGELOG.md",
    ]:
        check(referenced in raw, f"workflow references {referenced}")
        check(exists(referenced), f"{referenced} exists")

    # Each build job must actually emit every kind of file it uploads. Linux
    # formats come from the packaging scripts, so their text counts too.
    script_text = "\n".join(
        read(str(path.relative_to(ROOT)))
        for path in sorted(ROOT.glob("packaging/**/*.sh"))
    )
    expected = {
        "android": [".apk"],
        "ios": [".ipa"],
        "linux": [
            ".tar.gz",
            ".deb",
            ".rpm",
            ".pkg.tar.zst",
            ".AppImage",
            ".flatpak",
        ],
        "windows": [".exe", ".zip"],
        "macos": [".dmg", ".zip"],
    }
    for job_name, extensions in expected.items():
        job = jobs.get(job_name, {})
        produced_text = "\n".join(
            str(step.get("run", "")) for step in job.get("steps", [])
        )
        produced_text += "\n" + script_text
        for extension in extensions:
            check(
                extension in produced_text,
                f"{job_name}: job produces the {extension} files it uploads",
            )

    # The publish job must consume the uploaded artefacts rather than invent
    # its own file list.
    publish_steps = jobs.get("publish", {}).get("steps", [])
    check(
        any(str(s.get("uses", "")).startswith("actions/download-artifact")
            for s in publish_steps),
        "publish job downloads the built artefacts",
    )
    check(
        any(
            str((s.get("with") or {}).get("files", "")).replace("\\", "/").strip()
            == "dist/*"
            for s in publish_steps
        ),
        "publish job uploads dist/* to the release",
    )

    # The version/build-number flags keep versionCode monotonic for upgrades.
    check(
        'echo "build=${GITHUB_RUN_NUMBER}"' in raw,
        "workflow derives an increasing build number from the run number",
    )
    check("--build-number" in raw and "--build-name" in raw,
          "workflow passes version name and code to Flutter builds")
    check("ANDROID_KEYSTORE_BASE64" in raw,
          "workflow configures the shared Android signing key")
    return workflow


# --------------------------------------------------------------------------
# nfpm (deb + rpm)
# --------------------------------------------------------------------------

def validate_nfpm(workflow: dict) -> None:
    path = "packaging/nfpm.yaml"
    check(exists(path), f"{path} exists")
    if not exists(path):
        return
    config = yaml.safe_load(read(path))
    check(isinstance(config, dict), "nfpm config parses as a mapping")
    check(config.get("name") == "sayuri", "nfpm package name is sayuri")
    check(config.get("arch") == "${ARCH}", "nfpm arch is templated per matrix entry")
    check(config.get("version") == "${VERSION}", "nfpm version is templated")

    # $ARCH values the workflow supplies must be valid nfpm/deb architectures.
    raw_workflow = read(".github/workflows/release.yml")
    for arch in re.findall(r"deb_arch:\s*(\w+)", raw_workflow):
        check(arch in {"amd64", "arm64"},
              f"nfpm arch '{arch}' is a valid deb architecture")

    # Directories installed by non-symlink entries; a symlink may point inside
    # any of them (the binary itself lives under /usr/lib/sayuri).
    installed_dirs = [
        item["dst"]
        for item in config.get("contents", [])
        if item.get("type") != "symlink" and not item["src"].startswith("/")
    ]
    sources = [item["src"] for item in config.get("contents", [])]
    for source in sources:
        if source.startswith("/"):
            check(
                any(source == directory or source.startswith(directory + "/")
                    for directory in installed_dirs),
                f"nfpm symlink source {source} is installed by the same package",
            )
            continue
        # Staged by the workflow from linux/data and the build bundle.
        if source in {"bundle", "sayuri.desktop"} or source.startswith("icons/"):
            # `bundle` is the Flutter Linux release output, staged into
            # packaging/nfpm-build/bundle by the workflow. It is a build
            # artifact, not a committed source, and this validator runs before
            # any build, so its existence is verified by the build job rather
            # than here.
            if source == "bundle":
                continue
            expected = {
                "sayuri.desktop": "linux/data/sayuri.desktop",
            }.get(source)
            if expected:
                check(exists(expected), f"nfpm source {source} exists ({expected})")
            else:
                check(exists("linux/data/icons/hicolor"),
                      "nfpm icon source exists (linux/data/icons)")
            continue
        check(exists(source), f"nfpm source {source} exists")

    for item in config.get("contents", []):
        dst = item["dst"]
        check(dst.startswith("/"), f"nfpm dst {dst} is absolute")
        if item.get("type") == "symlink":
            continue
        if item["src"].startswith("icons/"):
            # nfpm copies a directory's contents into dst; naming the theme
            # directory keeps icons at /usr/share/icons/hicolor/<size>.
            check(dst.endswith("hicolor"),
                  f"nfpm icon dst {dst} keeps the hicolor level")
    overrides = config.get("overrides") or {}
    for fmt in overrides:
        check(fmt in {"deb", "rpm"}, f"nfpm override '{fmt}' is a real packager")
    known_keys = {
        "name", "arch", "platform", "version", "section", "priority",
        "maintainer", "vendor", "homepage", "license", "description",
        "depends", "contents", "overrides", "provides", "replaces",
        "recommends", "suggests", "conflicts", "epoch", "release", "umask",
        "scripts", "rpm", "deb", "apk", "archlinux", "changelog",
    }
    for key in config:
        check(key in known_keys, f"nfpm key '{key}' is supported")


# --------------------------------------------------------------------------
# Flatpak, desktop entry, AppStream
# --------------------------------------------------------------------------

APP_ID = "com.sayuri.sayuri"


def validate_flatpak() -> None:
    manifest_path = "packaging/flatpak/com.sayuri.sayuri.yml"
    check(exists(manifest_path), f"{manifest_path} exists")
    if not exists(manifest_path):
        return
    manifest = yaml.safe_load(read(manifest_path))
    check(manifest.get("app-id") == APP_ID, "Flatpak app-id is com.sayuri.sayuri")
    check(manifest.get("runtime") == "org.freedesktop.Platform",
          "Flatpak uses the freedesktop runtime")
    runtime_version = str(manifest.get("runtime-version", ""))
    check(bool(runtime_version), "Flatpak pins a runtime version")
    # The manifest and the workflow both name the runtime: bumping one and not
    # the other either builds against a branch the app does not run on or keeps
    # an end-of-life runtime alive in CI.
    workflow = read(".github/workflows/release.yml")
    check(
        f"org.freedesktop.Platform//{runtime_version}" in workflow
        and f"org.freedesktop.Sdk//{runtime_version}" in workflow,
        f"workflow installs the pinned Flatpak runtime ({runtime_version})",
    )
    check(manifest.get("command") == "sayuri", "Flatpak command is sayuri")

    args = manifest.get("finish-args", [])
    for required in ["--socket=pulseaudio", "--share=ipc", "--share=network"]:
        check(required in args, f"Flatpak has {required}")
    check(any(arg.startswith("--filesystem=xdg-music") for arg in args),
          "Flatpak can read the user's music folder")

    modules = manifest.get("modules") or []
    check(len(modules) == 1, "Flatpak has a single app module")
    if modules:
        module = modules[0]
        commands = "\n".join(module.get("build-commands", []))
        for name in ["data", "lib", "sayuri"]:
            check(f"cp -a data lib sayuri /app/sayuri/" in commands
                  or re.search(rf"\b{name}\b", commands) is not None,
                  f"Flatpak module handles the bundle's {name}/ directory")
        check("/app/bin/sayuri" in commands, "Flatpak links the launcher into /app/bin")
        staged = [s.get("path") for s in module.get("sources", [])]
        check("bundle" in staged, "Flatpak sources the staged bundle")
        check("icons" in staged, "Flatpak sources the staged icons")
        # These are staged by the workflow, not committed.
        check("packaging/flatpak/bundle" in read(".github/workflows/release.yml"),
              "workflow stages packaging/flatpak/bundle")

    desktop_path = "packaging/flatpak/com.sayuri.sayuri.desktop"
    metainfo_path = "packaging/flatpak/com.sayuri.sayuri.metainfo.xml"
    check(exists(desktop_path), f"{desktop_path} exists")
    check(exists(metainfo_path), f"{metainfo_path} exists")

    if exists(desktop_path):
        parser = configparser.ConfigParser(interpolation=None)
        parser.read(ROOT / desktop_path)
        check(parser.has_section("Desktop Entry"), "flatpak desktop entry parses")
        entry = parser["Desktop Entry"] if parser.has_section("Desktop Entry") else {}
        check(entry.get("Type") == "Application", "desktop entry Type=Application")
        check(entry.get("Exec", "").startswith("sayuri"),
              "desktop entry Exec launches sayuri")
        check(entry.get("Icon") == APP_ID, "desktop entry Icon matches the app id")
        check("Categories" in entry, "desktop entry has Categories")

    if exists(metainfo_path):
        tree = ET.parse(ROOT / metainfo_path)
        component = tree.getroot()
        check(component.get("type") == "desktop-application",
              "metainfo component is a desktop application")
        check(component.findtext("id") == APP_ID, "metainfo id matches the app id")
        check(component.findtext("project_license") == "MIT",
              "metainfo declares the project licence")
        check(component.findtext("metadata_license") == "CC0-1.0",
              "metainfo declares the metadata licence")
        launchable = component.find("launchable")
        check(launchable is not None
              and launchable.get("type") == "desktop-id"
              and launchable.text == f"{APP_ID}.desktop",
              "metainfo launchable points at the desktop entry")
        check(component.find("releases/release") is not None,
              "metainfo lists at least one release")


# --------------------------------------------------------------------------
# Inno Setup
# --------------------------------------------------------------------------

def validate_inno() -> None:
    path = "packaging/windows/sayuri.iss"
    check(exists(path), f"{path} exists")
    if not exists(path):
        return
    raw = read(path)
    check("AppId={{6F1C7A2B-5D34-4E8B-9C6A-2E0F7B4A9D31}" in raw,
          "installer AppId is a fixed GUID")
    check("UsePreviousAppDir=yes" in raw,
          "installer upgrades into the previous install directory")
    check("PrivilegesRequired=lowest" in raw,
          "installer is per-user (no uninstall before an update)")
    check("ArchitecturesAllowed=x64compatible arm64" in raw,
          "installer allows both Windows architectures")
    check("SourceDir=..\\.." in raw, "installer resolves paths from the repo root")
    check("Source: \"{#BundleDir}\\*\"" in raw,
          "installer packages the Flutter release directory")
    check("OutputDir=dist" in raw, "installer writes into dist/")

    icon = re.search(r"^SetupIconFile=(.+)$", raw, re.MULTILINE)
    check(icon is not None, "installer declares an icon")
    if icon:
        icon_path = icon.group(1).strip().replace("\\", "/")
        check(exists(icon_path), f"installer icon exists ({icon_path})")

    workflow = read(".github/workflows/release.yml")
    for define in ["/DMyAppVersion", "/DMyArch", "/DBundleDir"]:
        check(define in workflow, f"workflow passes {define} to ISCC")
    check("build\\windows\\x64\\runner\\Release" in workflow,
          "workflow points ISCC at the x64 release directory")
    check("windows/${{ matrix.arch }}/runner/Release" in workflow,
          "workflow packages the per-arch Windows release directory")


# --------------------------------------------------------------------------
# Packaging shell scripts
# --------------------------------------------------------------------------

def validate_scripts() -> None:
    for path in [
        "packaging/appimage/build-appimage.sh",
        "packaging/arch/build-pkg.sh",
    ]:
        check(exists(path), f"{path} exists")
        if not exists(path):
            continue
        raw = read(path)
        check(raw.startswith("#!/usr/bin/env bash"),
              f"{path} has a bash shebang")
        check("set -euo pipefail" in raw, f"{path} fails fast")
        check((ROOT / path).stat().st_mode & 0o111 != 0,
              f"{path} is executable")


# --------------------------------------------------------------------------
# Flutter project metadata
# --------------------------------------------------------------------------

def pubspec_version() -> str:
    raw = read("pubspec.yaml")
    match = re.search(r"^version:\s*([^\s+]+)", raw, re.MULTILINE)
    return match.group(1) if match else ""


def validate_pubspec() -> None:
    raw = read("pubspec.yaml")
    for package in [
        "media_kit_libs_android_audio",
        "media_kit_libs_linux",
        "media_kit_libs_windows_audio",
        "media_kit_libs_macos_audio",
        "media_kit_libs_ios_audio",
    ]:
        check(package in raw, f"pubspec bundles {package}")
    check("assets/changelog/CHANGELOG.md" in raw,
          "pubspec bundles the changelog asset")
    check(exists("assets/changelog/CHANGELOG.md"),
          "bundled changelog exists")
    version = pubspec_version()
    check(bool(version), "pubspec declares a version")
    changelog = read("assets/changelog/CHANGELOG.md")
    check(f"## {version}" in changelog,
          f"changelog has a section for {version}")


# --------------------------------------------------------------------------
# iOS
# --------------------------------------------------------------------------

PLAYBACK_CHANNEL = "com.sayuri/playback"
IOS_CHANNEL = "com.sayuri/ios-playback"
IOS_ICONSET = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
# PNG colour types that carry an alpha channel by definition.
PNG_ALPHA_TYPES = {4, 6}


def png_info(path: Path) -> tuple[int, int, bool] | None:
    """Return (width, height, has_alpha) from a PNG, or None if not a PNG.

    The header is parsed directly so the validator stays dependency-free (CI
    installs only PyYAML) while still catching the two things App Store
    validation rejects: a wrong pixel size and an alpha channel. `tRNS` counts
    as alpha too, because palette icons can be transparent that way.
    """
    data = path.read_bytes()
    if data[:8] != PNG_SIGNATURE or data[12:16] != b"IHDR":
        return None
    width, height = struct.unpack(">II", data[16:24])
    colour_type = data[25]
    has_alpha = colour_type in PNG_ALPHA_TYPES
    offset = 8
    while offset + 8 <= len(data):
        length = struct.unpack(">I", data[offset:offset + 4])[0]
        kind = data[offset + 4:offset + 8]
        if kind == b"tRNS":
            has_alpha = True
            break
        if kind == b"IEND":
            break
        offset += 12 + length
    return width, height, has_alpha


def validate_ios_icons() -> None:
    """The iOS icon set must match Contents.json exactly.

    A scaffolded Flutter icon, a render that went stale after an artwork change,
    a mis-sized file or an icon with an alpha channel either ships the wrong
    logo or fails App Store validation, so the set is checked here instead of at
    upload time.
    """
    contents_path = f"{IOS_ICONSET}/Contents.json"
    check(exists(contents_path), f"{contents_path} exists")
    if not exists(contents_path):
        return
    images = json.loads(read(contents_path)).get("images") or []
    check(bool(images), "iOS asset catalog lists app icons")

    referenced: set[str] = set()
    inspected: set[str] = set()
    for entry in images:
        filename = entry.get("filename")
        size = entry.get("size")
        scale = entry.get("scale")
        if not filename or not size or not scale:
            check(False, f"iOS icon entry names a file, size and scale: {entry}")
            continue
        referenced.add(filename)
        icon_path = f"{IOS_ICONSET}/{filename}"
        if not check(exists(icon_path), f"iOS icon {filename} exists"):
            continue
        if filename in inspected:
            continue
        inspected.add(filename)

        # "83.5x83.5" at 2x is 167 px, so the value is not always an integer.
        expected = round(float(size.split("x")[0]) * int(scale.rstrip("x")))
        info = png_info(ROOT / icon_path)
        if not check(info is not None, f"iOS icon {filename} is a real PNG"):
            continue
        width, height, has_alpha = info
        check(
            (width, height) == (expected, expected),
            f"iOS icon {filename} is {expected}x{expected} px (found {width}x{height})",
        )
        check(not has_alpha, f"iOS icon {filename} has no alpha channel")

    # Unreferenced files still get compiled into Assets.car; they are leftovers
    # from an older render or the Flutter scaffold.
    present = {path.name for path in (ROOT / IOS_ICONSET).glob("*.png")}
    extra = sorted(present - referenced)
    check(not extra, f"no unreferenced icons in {IOS_ICONSET} (extra: {extra})")

    marketing = [e for e in images if e.get("idiom") == "ios-marketing"]
    check(
        len(marketing) == 1 and marketing[0].get("size") == "1024x1024",
        "iOS asset catalog has exactly one 1024x1024 marketing icon",
    )


def validate_ios() -> None:
    plist_path = "ios/Runner/Info.plist"
    check(exists(plist_path), f"{plist_path} exists")
    if not exists(plist_path):
        return
    with open(ROOT / plist_path, "rb") as handle:
        plist = plistlib.load(handle)
    check("audio" in plist.get("UIBackgroundModes", []),
          "iOS declares background audio")
    check(plist.get("LSApplicationCategoryType") == "public.app-category.music",
          "iOS declares the music app category")
    check(plist.get("UIFileSharingEnabled") is True,
          "iOS exposes the Documents library to the Files app")
    check(plist.get("ITSAppUsesNonExemptEncryption") is False,
          "iOS declares no non-exempt encryption")
    check(plist.get("NSLocalNetworkUsageDescription") is not None,
          "iOS explains local-network access for Cast discovery")
    check("_googlecast._tcp" in plist.get("NSBonjourServices", []),
          "iOS declares the Cast Bonjour service")

    pbx = read("ios/Runner.xcodeproj/project.pbxproj")
    bundle_ids = set(re.findall(r"PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);", pbx))
    check(f"{APP_ID};" in {f"{value};" for value in bundle_ids},
          "iOS app bundle id is com.sayuri.sayuri")
    targets = set(re.findall(r"IPHONEOS_DEPLOYMENT_TARGET = ([^;]+);", pbx))
    podfile = read("ios/Podfile")
    platform = re.search(r"platform :ios, '([\d.]+)'", podfile)
    check(platform is not None, "iOS Podfile pins a platform version")
    if platform:
        check(targets == {platform.group(1)},
              f"iOS deployment targets {sorted(targets)} match Podfile "
              f"{platform.group(1)}")
    check("flutter_ios_podfile_setup" in podfile,
          "iOS Podfile uses Flutter's pod helper")
    for plugin in ["media_kit_libs_ios_audio", "just_audio"]:
        warn_if = plugin
        warn_if  # documented intent only; the pod names come from the plugins
    check(exists("ios/Flutter/Release.xcconfig"), "iOS release xcconfig exists")

    # The icon set is validated separately (validate_ios_icons).

    # The Swift bridge and the Dart bridge must agree on the channel name.
    swift = read("ios/Runner/AppDelegate.swift")
    check(IOS_CHANNEL in swift, f"iOS Swift bridge registers {IOS_CHANNEL}")
    dart = read("lib/features/player/data/native_media_session.dart")
    check(IOS_CHANNEL in dart, f"Dart bridge talks on {IOS_CHANNEL}")
    check(PLAYBACK_CHANNEL in dart, f"Dart bridge talks on {PLAYBACK_CHANNEL}")
    kotlin = read(
        "android/app/src/main/kotlin/com/sayuri/sayuri/MainActivity.kt"
    )
    check(PLAYBACK_CHANNEL in kotlin,
          f"Android bridge registers {PLAYBACK_CHANNEL}")

    # Every command the Swift side can send must be handled in Dart.
    swift_actions = set(re.findall(r'send\("(\w+)"', swift))
    handled = set(re.findall(r"case '(\w+)':", dart))
    missing = swift_actions - handled
    check(not missing, f"every iOS remote command is handled in Dart (missing: {sorted(missing)})")

    workflow = read(".github/workflows/release.yml")
    check("flutter build ios --release --no-codesign" in workflow,
          "workflow builds the unsigned iOS app")
    check("Sayuri-${version}-ios-unsigned.ipa" in workflow,
          "workflow packages the IPA it builds")


# --------------------------------------------------------------------------
# macOS
# --------------------------------------------------------------------------

def validate_macos() -> None:
    pbx = read("macos/Runner.xcodeproj/project.pbxproj")
    targets = set(re.findall(r"MACOSX_DEPLOYMENT_TARGET = ([^;]+);", pbx))
    podfile = read("macos/Podfile")
    platform = re.search(r"platform :osx, '([\d.]+)'", podfile)
    check(platform is not None, "macOS Podfile pins a platform version")
    if platform:
        check(targets == {platform.group(1)},
              f"macOS deployment targets {sorted(targets)} match Podfile "
              f"{platform.group(1)}")
    check("flutter_macos_podfile_setup" in podfile,
          "macOS Podfile uses Flutter's pod helper")

    app_info = read("macos/Runner/Configs/AppInfo.xcconfig")
    check(f"PRODUCT_BUNDLE_IDENTIFIER = {APP_ID}" in app_info,
          "macOS bundle id is com.sayuri.sayuri")
    with open(ROOT / "macos/Runner/Info.plist", "rb") as handle:
        plist = plistlib.load(handle)
    check(plist.get("CFBundleIdentifier") == "$(PRODUCT_BUNDLE_IDENTIFIER)",
          "macOS Info.plist derives its bundle id from the build setting")
    check(plist.get("CFBundleShortVersionString") == "$(FLUTTER_BUILD_NAME)",
          "macOS version name comes from Flutter")
    check(plist.get("CFBundleVersion") == "$(FLUTTER_BUILD_NUMBER)",
          "macOS build number comes from Flutter")

    workflow = read(".github/workflows/release.yml")
    check("flutter build macos --release" in workflow,
          "workflow builds macOS")
    check("hdiutil create" in workflow, "workflow creates the DMG it uploads")


# --------------------------------------------------------------------------
# Android
# --------------------------------------------------------------------------

def validate_android() -> None:
    gradle = read("android/app/build.gradle.kts")
    check(f'applicationId = "{APP_ID}"' in gradle,
          "Android applicationId is com.sayuri.sayuri")
    check("versionCode = flutter.versionCode" in gradle,
          "Android versionCode comes from Flutter (monotonic in CI)")
    check("signingConfig = if (keystorePropertiesFile.exists())" in gradle,
          "Android uses the release key when key.properties exists")
    check("key.properties" in read(".gitignore"),
          "key.properties is gitignored")

    manifest = read("android/app/src/main/AndroidManifest.xml")
    for permission in [
        "android.permission.INTERNET",
        "android.permission.ACCESS_NETWORK_STATE",
        "android.permission.POST_NOTIFICATIONS",
        "android.permission.NEARBY_WIFI_DEVICES",
        "android.permission.RECEIVE_BOOT_COMPLETED",
        "android.permission.MODIFY_AUDIO_SETTINGS",
    ]:
        check(f'android:name="{permission}"' in manifest,
              f"main manifest declares {permission}")
    for attribute in ["allowBackup", "dataExtractionRules", "fullBackupContent",
                      "localeConfig"]:
        check(f"android:{attribute}=" in manifest,
              f"manifest sets android:{attribute}")

    # Resource names may contain digits (`sayuri_widget_md2_info`), so the
    # pattern has to as well or those references go unchecked.
    for resource in re.findall(r'@xml/([a-z0-9_]+)', manifest):
        check(exists(f"android/app/src/main/res/xml/{resource}.xml"),
              f"@xml/{resource} exists")
    for name in ["data_extraction_rules", "backup_rules", "locales_config"]:
        path = f"android/app/src/main/res/xml/{name}.xml"
        if exists(path):
            try:
                ET.parse(ROOT / path)
            except ET.ParseError as error:
                check(False, f"{path} is not well-formed XML: {error}")

    # In-place updates need one package name and one key across releases.
    check("applicationId = flutter" not in gradle,
          "Android applicationId is not derived from the host")

    workflow = read(".github/workflows/release.yml")
    check("--split-per-abi" in workflow,
          "workflow builds per-ABI APKs")
    for abi in ["arm64-v8a", "armeabi-v7a", "x86_64"]:
        check(f"app-{abi}-release.apk" in workflow,
              f"workflow packages the {abi} APK")


MONOCHROME_DENSITIES = ("mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi")
ANDROID_NAMESPACE = "{http://schemas.android.com/apk/res/android}"


def validate_android_icons() -> None:
    """The Android 13 monochrome layer must exist and be wired into the icon.

    `tool/render_app_icons.py` writes the five `drawable-*/ic_launcher_monochrome`
    PNGs, and `mipmap-anydpi-v26/ic_launcher.xml` has to point at one of them:
    Android only draws a themed icon when the adaptive icon names a monochrome
    layer. The renderer and the XML can drift apart without any build failing,
    so both halves are checked here.
    """
    for density in MONOCHROME_DENSITIES:
        path = (
            f"android/app/src/main/res/drawable-{density}/"
            "ic_launcher_monochrome.png"
        )
        check(exists(path), f"{path} exists (run tool/render_app_icons.py)")

    adaptive_path = "android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml"
    check(exists(adaptive_path), f"{adaptive_path} exists")
    if not exists(adaptive_path):
        return
    try:
        adaptive = ET.parse(ROOT / adaptive_path).getroot()
    except ET.ParseError as error:
        check(False, f"{adaptive_path} is not well-formed XML: {error}")
        return

    references = {
        layer.get(f"{ANDROID_NAMESPACE}drawable")
        for layer in adaptive
        if layer.tag == "monochrome"
    }
    check(
        "@drawable/ic_launcher_monochrome" in references,
        f"{adaptive_path} references @drawable/ic_launcher_monochrome "
        f"(monochrome layers: {sorted(filter(None, references))})",
    )


NOW_PLAYING_CHANNEL = "com.sayuri/now-playing"
APP_GROUP = "group.com.sayuri.sayuri"


def validate_native_widgets() -> None:
    """iOS/macOS WidgetKit extensions and the Windows transport surface.

    These targets cannot be built on this host, so the wiring is checked
    statically here and compiled by the macOS/iOS/Windows CI jobs. See the
    `validate_native_widgets` notes in STATUS.md.
    """
    # Shared stores and bridges.
    for path in [
        "ios/Shared/NowPlayingSnapshot.swift",
        "ios/Runner/NowPlayingWidgetBridge.swift",
        "macos/Shared/NowPlayingSnapshot.swift",
        "macos/Runner/NowPlayingBridge.swift",
    ]:
        check(exists(path), f"{path} exists")

    for path in [
        "ios/SayuriWidget/SayuriWidget.swift",
        "ios/SayuriWidget/SayuriWidgetBundle.swift",
        "ios/SayuriWidget/Info.plist",
        "ios/SayuriWidget/SayuriWidget.entitlements",
        "macos/SayuriWidget/SayuriWidget.swift",
        "macos/SayuriWidget/SayuriWidgetBundle.swift",
        "macos/SayuriWidget/Info.plist",
        "macos/SayuriWidget/SayuriWidget.entitlements",
    ]:
        check(exists(path), f"{path} exists")

    # The extension Info.plist must declare the WidgetKit extension point.
    for path in [
        "ios/SayuriWidget/Info.plist",
        "macos/SayuriWidget/Info.plist",
    ]:
        if not exists(path):
            continue
        with open(ROOT / path, "rb") as handle:
            plist = plistlib.load(handle)
        extension = plist.get("NSExtension") or {}
        check(
            extension.get("NSExtensionPointIdentifier")
            == "com.apple.widgetkit-extension",
            f"{path} declares the WidgetKit extension point",
        )

    # App Group entitlements, identical across every target.
    entitlement_files = [
        "ios/Runner/Runner.entitlements",
        "ios/SayuriWidget/SayuriWidget.entitlements",
        "macos/Runner/Release.entitlements",
        "macos/Runner/DebugProfile.entitlements",
        "macos/SayuriWidget/SayuriWidget.entitlements",
    ]
    for path in entitlement_files:
        if not exists(path):
            continue
        with open(ROOT / path, "rb") as handle:
            plist = plistlib.load(handle)
        groups = plist.get("com.apple.security.application-groups") or []
        check(
            APP_GROUP in groups,
            f"{path} grants the {APP_GROUP} App Group",
        )
    # The group string must agree everywhere it appears.
    groups_seen = set()
    for path in entitlement_files:
        if not exists(path):
            continue
        with open(ROOT / path, "rb") as handle:
            plist = plistlib.load(handle)
        groups_seen.update(plist.get("com.apple.security.application-groups") or [])
    check(
        groups_seen == {APP_GROUP},
        f"every entitlement uses the same App Group (found {sorted(groups_seen)})",
    )

    # The Dart and native sides must agree on the channel name.
    dart = read("lib/features/player/data/now_playing_widget.dart")
    check(NOW_PLAYING_CHANNEL in dart,
          f"Dart widget bridge talks on {NOW_PLAYING_CHANNEL}")
    for path in [
        "ios/Runner/NowPlayingWidgetBridge.swift",
        "macos/Runner/NowPlayingBridge.swift",
        "windows/runner/now_playing.cpp",
    ]:
        if exists(path):
            check(NOW_PLAYING_CHANNEL in read(path),
                  f"{path} registers {NOW_PLAYING_CHANNEL}")

    # Every command the widget can send must already be handled in Dart.
    dart_handled = set(re.findall(r"case '(\w+)':", read(
        "lib/features/player/data/native_media_session.dart")))
    for action in ("play", "pause", "toggle", "next", "previous"):
        check(
            action in dart_handled,
            f"widget command '{action}' is handled in Dart",
        )

    # Deep-link scheme the widget buttons open.
    for path in ["ios/Runner/Info.plist", "macos/Runner/Info.plist"]:
        if not exists(path):
            continue
        with open(ROOT / path, "rb") as handle:
            plist = plistlib.load(handle)
        schemes = []
        for entry in plist.get("CFBundleURLTypes") or []:
            schemes.extend(entry.get("CFBundleURLSchemes") or [])
        check("sayuri" in schemes, f"{path} registers the sayuri URL scheme")

    # Windows transport surface.
    cmake = read("windows/runner/CMakeLists.txt")
    check("now_playing.cpp" in cmake,
          "Windows runner compiles now_playing.cpp")
    check("windowsapp.lib" in cmake,
          "Windows runner links windowsapp.lib for WinRT")
    flutter_window = read("windows/runner/flutter_window.cpp")
    check("NowPlayingController::Create" in flutter_window,
          "Windows flutter window creates the now-playing controller")
    check("now_playing.h" in read("windows/runner/flutter_window.h"),
          "Windows flutter window header includes now_playing.h")
    now_playing_cpp = read("windows/runner/now_playing.cpp")
    check("\"artworkPath\"" in now_playing_cpp,
          "Windows SMTC reads the artwork path from the snapshot")
    check("RandomAccessStreamReference::CreateFromFile" in now_playing_cpp,
          "Windows SMTC builds the flyout thumbnail from the cover file")

    # CI must actually compile these targets.
    workflow = read(".github/workflows/release.yml")
    check("configure_widget_targets.rb ios" in workflow,
          "workflow adds the iOS WidgetKit target")
    check("configure_widget_targets.rb macos" in workflow,
          "workflow adds the macOS WidgetKit target")
    check("--dry-run" in workflow,
          "workflow dry-runs the widget target script first")
    check("ruby -c tool/configure_widget_targets.rb" in workflow,
          "workflow syntax-checks the widget target script first")
    check("PlugIns/SayuriWidget.appex" in workflow,
          "workflow verifies the iOS widget extension shipped")
    check("Contents/PlugIns/SayuriWidget.appex" in workflow,
          "workflow verifies the macOS widget extension shipped")
    check("gem install xcodeproj" in workflow,
          "workflow installs xcodeproj for the widget targets")


def main() -> int:
    validate_workflow()
    validate_nfpm({})
    validate_flatpak()
    validate_inno()
    validate_scripts()
    validate_pubspec()
    validate_ios()
    validate_ios_icons()
    validate_macos()
    validate_android()
    validate_android_icons()
    validate_native_widgets()

    print(f"{CHECKS} release-surface checks")
    for message in WARNINGS:
        print(f"warning: {message}")
    if ERRORS:
        for message in ERRORS:
            print(f"error: {message}")
        print(f"FAILED ({len(ERRORS)} errors)")
        return 1
    print("OK: release surface is internally consistent")
    return 0


if __name__ == "__main__":
    sys.exit(main())
