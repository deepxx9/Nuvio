<div align="center">

  <img src="https://nuvio.tv/assets/nuvio-app-logo-wordmark.webp" alt="Nuvio" width="320" />

  <p>
    A free, open-source media app for Windows, macOS, and Linux.
    <br />
    Bring your own sources. Nuvio turns them into a library with artwork, ratings, subtitles, and your place saved on every screen.
  </p>

  [Website](https://nuvio.tv) · [GitHub releases](https://github.com/NuvioMedia/NuvioDesktop/releases/latest) · [Support Nuvio](https://nuvio.tv/support)

</div>

## 🚀 This fork: native Windows on ARM (ARM64)

This is a fork of [NuvioMedia/NuvioDesktop](https://github.com/NuvioMedia/NuvioDesktop) that adds a **native ARM64 Windows build**, for Surface Pro X / Pro 11 and Snapdragon X laptops.

Upstream ships only an x64 MSI. On Windows on ARM that runs under Prism emulation: the JVM's JIT, Skia rendering, and mpv all get translated from x64 instructions. This fork builds the app with an ARM64 JDK, so everything runs natively:

| Piece | Upstream on ARM | This fork |
| --- | --- | --- |
| Java runtime (bundled by jpackage) | x64, emulated | ARM64 (Microsoft Build of OpenJDK 25) |
| Video playback (libmpv, `d3d11va` hardware decode) | x64, emulated | ARM64 ([shinchiro/mpv-winbuild-cmake](https://github.com/shinchiro/mpv-winbuild-cmake) `aarch64`) |
| Player bridge + WebView2 loader | x64, emulated | ARM64, built with MSVC `vcvarsarm64` |
| Plugins (QuickJS) | x64, emulated | ARM64, cross-built from quickjs-kt source (`scripts/windows-arm64/build-quickjs-arm64.sh`) |
| Audio sync (sherpa-onnx) | x64, emulated | ARM64 (`win-arm64` upstream jar) |
| P2P / torrent engine | x64, emulated | ARM64, built from [nuvio-engine](https://github.com/NuvioMedia/nuvio-engine) source at the version the app pins (`scripts/windows-arm64/build-engine-arm64.sh`) |

### How updates work

1. Every day, the *Sync with upstream Nuvio* workflow merges the official app's latest code into `main`.
2. It then starts the *Windows ARM64 build*. When upstream has moved to a new version (for example `0.1.43-alpha`), that build publishes a release here, tagged with exactly that version.
3. On startup, Nuvio checks this repository's releases. When there is a newer one, it offers the update, downloads the ARM64 MSI, and installs it over your current install. It never picks an x64 installer.

**Fork-only updates.** To ship an ARM64 improvement without waiting for a new upstream version, bump `REVISION` in `composeApp/Configuration/ArmRevision.properties`, with `UPSTREAM_VERSION` set to the current upstream version. The build becomes `<version>.arm.<REVISION>` (for example `0.1.42-alpha.arm.1`), gets its own release, and installed apps offer it as an update. When upstream releases a new version, the revision resets to 0 on its own.

If upstream changes the same code this fork changes, the sync stops instead of guessing. It opens an issue titled *Upstream merge needs a manual fix* (GitHub emails you), and nothing is published until that is resolved. Your installed app keeps working meanwhile.

### Get it

* **Releases:** download `Nuvio-Windows-arm64-<version>.msi` (or the `-portable.zip`) from this repository's Releases.
* **Build in the cloud:** this happens on its own (see below). To force a build: Actions → *Windows ARM64 build* → *Run workflow*. It runs on GitHub's free `windows-11-arm` runners.
* **Optional API keys:** Trakt, Supabase sync and MDBList need keys. Base64-encode a `local.properties` holding `NUVIO_SUPABASE_URL`, `NUVIO_SUPABASE_ANON_KEY`, `TRAKT_CLIENT_ID`, `TRAKT_CLIENT_SECRET` and `MDBLIST_CLIENT_ID`, and save it as the repository secret `NUVIO_DESKTOP_LOCAL_PROPERTIES_BASE64`. Without it the app still builds and runs, but those integrations are off.

### Build on the Surface itself

Prerequisites: an **ARM64** JDK 25 (`winget install Microsoft.OpenJDK.25`), and Visual Studio 2022 Build Tools with the *MSVC ARM64 build tools* component.

```powershell
# WebView2 SDK
nuget install Microsoft.Web.WebView2 -Version 1.0.4078.44 -OutputDirectory build\nuget
# ARM64 libmpv (goes to build\libmpv-arm64)
.\scripts\windows-arm64\fetch-libmpv-arm64.ps1
# Run
.\gradlew.bat :composeApp:run `
  "-Pnuvio.webview2.dir=$PWD\build\nuget\Microsoft.Web.WebView2.1.0.4078.44" `
  "-Pnuvio.windows.libmpv.runtimeDir=$PWD\build\libmpv-arm64"
```

`java -XshowSettings:properties -version` must report `os.arch = aarch64`. If it reports `amd64`, you are on an x64 JDK and the build falls back to x64.

### Staying up to date with upstream

```bash
git remote add upstream https://github.com/NuvioMedia/NuvioDesktop.git
git fetch upstream Dev
git merge upstream/Dev
```

---

## ⚠️ Alpha Software - Slow Development - Testers Only

Nuvio Desktop is currently in alpha and is intended only for testers. It is under development and is not suitable for daily use.

Expect breaking changes with every update. Features, settings, stored data, and compatibility may change or stop working without notice. Do not rely on this build as your primary media app, and report any issues you encounter during testing.

## Get Nuvio Desktop

Download the latest build from [GitHub Releases](https://github.com/NuvioMedia/NuvioDesktop/releases/latest).

- Windows: MSI installer
- macOS: DMG installer
- Linux: DEB, RPM, Flatpak, or AppImage

## Build from source

```bash
git clone https://github.com/NuvioMedia/NuvioDesktop.git
cd NuvioDesktop
```

### Run the app

```bash
./gradlew :composeApp:run
```

On Windows PowerShell:

```powershell
.\gradlew.bat :composeApp:run
```

### Package the app

Build a release package for the current host:

```bash
./gradlew :composeApp:packageReleaseDistributionForCurrentOS
```

For platform-specific packaging:

Windows PowerShell:

```powershell
.\gradlew.bat :composeApp:packageReleaseMsi --rerun-tasks
```

macOS:

```bash
./scripts/build-macos-release-dmgs.sh --package-only
```

Linux:

```bash
./gradlew :composeApp:packageReleaseDeb
```

The shared app is built with Kotlin Multiplatform and Compose Multiplatform.

## License

[GNU General Public License v3.0](./LICENSE)
