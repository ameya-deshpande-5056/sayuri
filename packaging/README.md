# Packaging and releases

`.github/workflows/release.yml` builds every platform artefact and attaches it
to the GitHub release for the pushed `v*` tag. This file records how the pieces
fit together and what has to be configured once.

## Artefacts

| Platform | Files |
| --- | --- |
| Android | `Sayuri-<ver>-universal.apk`, `-arm64-v8a.apk`, `-armeabi-v7a.apk`, `-x86_64.apk` |
| iOS | `Sayuri-<ver>-ios-unsigned.ipa` |
| Linux x86_64 / aarch64 | `.deb`, `.rpm`, `.pkg.tar.zst`, `.AppImage`, `.flatpak`, `.tar.gz` |
| Windows x64 / arm64 | `-setup.exe` (Inno Setup) and portable `.zip` |
| macOS x64 / arm64 | `.dmg` and `.zip` |

`SHA256SUMS-*.txt` files accompany every platform.

## Updates install over the old version

The whole release chain is built so an installed Sayuri can be upgraded without
uninstalling it first:

- **Android** — the `applicationId` (`com.sayuri.sayuri`) never changes, and
  every release is signed with the same keystore from repository secrets.
  `versionCode` is the workflow run number, which only ever increases. Android
  refuses an update signed with a different key or carrying a lower version.
  (One exception: builds installed before the first signed release used the
  debug key, so those need a single uninstall.)
- **iOS** — one bundle identifier (`com.sayuri.sayuri`) and a monotonic bundle
  version. Reinstalling over an existing install (or updating through
  TestFlight/App Store) keeps the app's Documents library.
- **Windows** — a fixed `AppId`, per-user install under
  `%LOCALAPPDATA%\Programs\Sayuri`, and `UsePreviousAppDir=yes`, so a newer
  installer upgrades the existing copy. Settings and the library database live
  in `%APPDATA%`, outside the install directory.
- **macOS** — one bundle identifier; copying the new `Sayuri.app` over the old
  one (or mounting the DMG) replaces it. Data lives in
  `~/Library/Application Support`.
- **Linux** — the `.deb`, `.rpm` and `.pkg.tar.zst` keep the same package name,
  and the AppImage and Flatpak keep the same app id, so the package manager or
  `flatpak update` replaces the binaries in place. User data stays in
  `~/.local/share/sayuri` and `~/.config`.

## Required secrets

| Secret | Purpose |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Base64 of the release `.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password |
| `ANDROID_KEY_ALIAS` | Key alias |
| `ANDROID_KEY_PASSWORD` | Key password |

Create the keystore once and keep it safe — losing it means future APKs can
never upgrade the installed app:

```bash
keytool -genkeypair -v -keystore sayuri-release.jks -keyalg RSA \
  -keysize 4096 -validity 10000 -alias sayuri
base64 -w0 sayuri-release.jks
```

## Signing that is not automated

The iOS IPA is unsigned because signing needs the owner's Apple developer
certificate and provisioning profile; Windows and macOS builds are unsigned
except for an ad-hoc signature on macOS. Those are distribution decisions, not
build failures. The app, its identifiers and its update behaviour are identical
once signed.

## Local packaging

```bash
flutter build linux --release
packaging/appimage/build-appimage.sh build/linux/x64/release/bundle /tmp/Sayuri.AppImage x86_64
packaging/arch/build-pkg.sh build/linux/x64/release/bundle 1.0.0 x86_64 /tmp
```

`nfpm` and `flatpak-builder` are installed by the workflow; the Flatpak manifest
expects `packaging/flatpak/bundle` and `packaging/flatpak/icons` to be staged
first (see the workflow's "Flatpak bundle" step).
