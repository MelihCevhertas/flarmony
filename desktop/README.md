# Flarmony desktop (macOS, Windows and Linux)

The Flutter app of Flarmony for macOS, Windows (the core runs in WSL 2) and Linux: the overview, the timeline, the
questions, the projects (each with its AI tools, audit, appraisal and limits), the events, the audit and the settings,
with a menu bar or tray icon and notifications. On macOS it is Flarmony.app (since 3.0.122). On Windows it comes with
`Flarmony-Setup.exe` (`windows/`); an earlier app (3.0.111's) has been run on Windows 10, today's screens not yet.
Linux: built by CI, not yet run on a Linux desktop
(`.github/workflows/desktop.yml` builds the Windows and Linux apps for each release tag, the macOS one when started by
hand). It reads everything with one call,
`flarmony snapshot`, as often as someone sees it (the window, the tray, nobody): on Windows through
`wsl.exe -e /bin/bash -c …`, elsewhere directly. It changes nothing by itself; an answer goes through
`flarmony asks answer`.

Building needs, on Windows, Visual Studio with "Desktop development with C++"; on Linux `ninja-build`, `libgtk-3-dev`,
`libayatana-appindicator3-dev` (the tray) and `libnotify-dev` (notifications). The platform folders `windows/` and
`linux/` are generated, not kept:

```sh
flutter create --platforms=windows,linux --project-name flarmony_desktop --org com.letsworktr .
flutter test
flutter run -d windows     # or linux
```

On macOS (Flutter, Xcode and CocoaPods), `macos/` keeps only Flarmony's own files: the window and its channel, the app
delegate, the entitlements without the App Sandbox, the name and bundle id, the icon. `build-macos.sh` makes the rest
of the project in a copy with `flutter create --platforms=macos` and builds "Flarmony Flutter.app" beside the Swift
app: `bash build-macos.sh --out DIR`, or `flarmony app flutter` (the dispatch builds it into `~/Applications` and keeps
it at the live release). With `MAC_APP=flutter` in `policy.conf` it is Flarmony.app itself (`--as main`: the Swift
app's name and bundle id); the dispatch replaces the Swift app with it, and `MAC_APP=swift` brings that one back.
`MAC_APP=flutter` is the default since 3.0.123. Each release's Flarmony.app is built on the maintainer's Mac and put on the
GitHub Release (`Flarmony-macos.zip` and its SHA-256); `build-macos.sh --install … --as main` (install.sh `--app`, the
dispatch's update) takes it from there with `fetch-macos.sh`, on a Mac with Flutter too (3.0.137), and builds it only
where it cannot be had. `--build` builds it in any case.

On Linux, before building: the generated `linux/CMakeLists.txt` turns every warning into an error, and a newer
`libayatana-appindicator` (Ubuntu 26.04's) marks a call of the tray plugin deprecated. Keep those warnings:

```sh
sed -i 's/-Wall -Werror)/-Wall -Werror -Wno-error=deprecated-declarations)/' linux/CMakeLists.txt
```

The owner's rules for the questions page hold here as in the Mac app: choosing an option fills the answer box and
sends nothing (only Send does), a question that comes in never changes the page, the page header stays in place.
