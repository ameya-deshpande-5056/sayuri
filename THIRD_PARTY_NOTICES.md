# Third-Party Notices

Sayuri's own source code, icons, presets, filter curves, and theme artwork are
licensed under the [MIT License](LICENSE).

Binary releases of Sayuri incorporate third-party libraries that remain under
their respective licenses. Users and redistributors must comply with the
applicable terms below.

## Bundled Native Media Libraries (`libmpv` / FFmpeg)

Sayuri uses [`media_kit`](https://github.com/media-kit/media-kit) and its
platform library packages:

- `media_kit_libs_android_audio`
- `media_kit_libs_ios_audio`
- `media_kit_libs_linux`
- `media_kit_libs_macos_audio`
- `media_kit_libs_windows_audio`

These packages bundle or link against:

- **mpv / `libmpv`** — Typically **LGPL-2.1-or-later** (or **GPL-2.0-or-later**
  when built with GPL-licensed components enabled).
  - Upstream: https://github.com/mpv-player/mpv
- **FFmpeg (`libavcodec`, `libavformat`, `libavutil`, `libavfilter`, `libswresample`)**
  — **LGPL-2.1-or-later** (or **GPL-2.0-or-later** / **GPL-3.0-or-later**
  depending on the build configuration flags such as `--enable-gpl` or
  `--enable-version3` used in the prebuilt binaries).
  - Upstream: https://ffmpeg.org/

### Redistribution & Compliance Notes

1. **Verify exact build flags before publishing binaries:** Confirm the
   license configuration (`--enable-gpl` / `--enable-version3` / `--enable-nonfree`)
   of the exact `libmpv`/FFmpeg binaries shipped by each `media_kit_libs_*`
   release (and any system `libmpv` bundled in AppImage/Flatpak packages).
2. **LGPL requirements:** Preserve copyright notices, include the LGPL license
   text with distributed binaries, allow users to relink/replace the LGPL shared
   libraries where applicable, and provide the corresponding source code upon
   request or alongside the release.
3. **GPL implications:** If any bundled `libmpv` or FFmpeg binary is built with
   GPL components enabled, the combined binary distribution must comply with
   the applicable GPL terms (including making complete corresponding source code
   available).
4. **Codec patents:** Some audio codecs decoded by FFmpeg may be subject to
   patent licensing in certain jurisdictions. Redistributors are responsible
   for assessing patent obligations in their target markets.

## Key Dart / Flutter Dependencies

| Package | License | Repository |
| --- | --- | --- |
| Flutter SDK | BSD-3-Clause | https://github.com/flutter/flutter |
| `collection` | BSD-3-Clause | https://github.com/dart-lang/collection |
| `drift` | MIT | https://github.com/simolus3/drift |
| `dynamic_color` | Apache-2.0 | https://github.com/material-foundation/flutter-packages |
| `file_picker` | MIT | https://github.com/miguelpruivo/flutter_file_picker |
| `flutter_chrome_cast` | MIT / check upstream | https://pub.dev/packages/flutter_chrome_cast |
| `flutter_riverpod` | MIT | https://github.com/rrousselGit/riverpod |
| `go_router` | BSD-3-Clause | https://github.com/flutter/packages |
| `http` | BSD-3-Clause | https://github.com/dart-lang/http |
| `image` | MIT | https://github.com/brendan-duncan/image |
| `intl` | BSD-3-Clause | https://github.com/dart-lang/i18n |
| `just_audio` | MIT | https://github.com/ryanheise/just_audio |
| `media_kit` | MIT | https://github.com/media-kit/media-kit |
| `path` / `path_provider` | BSD-3-Clause | https://github.com/dart-lang/ |
| `permission_handler` | MIT | https://github.com/Baseflow/flutter-permission-handler |
| `share_plus` | BSD-3-Clause | https://github.com/fluttercommunity/plus_plugins |
| `shared_preferences` | BSD-3-Clause | https://github.com/flutter/packages |
| `sqlite3` / `sqlite3_flutter_libs` | MIT (SQLite itself is Public Domain) | https://github.com/simolus3/sqlite3.dart |
| `workmanager` | MIT | https://github.com/fluttercommunity/flutter_workmanager |

Refer to each package's upstream `LICENSE` file and the generated license
manifest (`LicenseRegistry` / `pubspec.lock`) for authoritative terms.
