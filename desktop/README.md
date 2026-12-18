# Flarmony desktop (macOS, Windows and Linux)

The Flutter app of Flarmony for Windows (the core runs in WSL 2) and Linux: the overview, the questions, the projects
(each with its AI tools, audit, appraisal and limits), the events, the audit and the settings, with a tray icon and
notifications. Experimental: its analysis and tests pass (on macOS); it has not been built or run on a real Windows or
Linux machine yet (`.github/workflows/desktop.yml` builds it on both for each release tag). It reads everything with one call, `flarmony snapshot`, every 15 seconds: on Windows through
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
it at the live release).

On Linux, before building: the generated `linux/CMakeLists.txt` turns every warning into an error, and a newer
`libayatana-appindicator` (Ubuntu 26.04's) marks a call of the tray plugin deprecated. Keep those warnings:

```sh
sed -i 's/-Wall -Werror)/-Wall -Werror -Wno-error=deprecated-declarations)/' linux/CMakeLists.txt
```

The owner's rules for the questions page hold here as in the Mac app: choosing an option fills the answer box and
sends nothing (only Send does), a question that comes in never changes the page, the page header stays in place.
