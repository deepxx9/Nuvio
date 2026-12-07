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
| P2P / torrent engine | x64, emulated | **Not available yet**: the engine is only published as an x64 binary |

The in-app updater on an ARM64 build checks this repository's releases, and it never offers an installer built for another CPU.

### Get it

* **Releases:** download `Nuvio-Windows-arm64-<version>.msi` (or the `-portable.zip`) from this repository's Releases.
* **Build in the cloud:** Actions → *Windows ARM64 build* → *Run workflow*. Tick *publish* to turn the result into a release. It runs on GitHub's free `windows-11-arm` runners.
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
