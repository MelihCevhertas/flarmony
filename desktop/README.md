# Flarmony desktop (Windows and Linux)

The Flutter app of Flarmony for Windows (the core runs in WSL 2) and Linux: the overview, the questions, the projects
(each with its AI tools, audit, appraisal and limits), the events, the audit and the settings, with a tray icon and
notifications. Experimental: its analysis and tests pass (on macOS); it has not been built or run on a real Windows or
Linux machine yet (`.github/workflows/desktop.yml` builds it on both for each release tag). It reads everything with one call, `flarmony snapshot`, every 15 seconds: on Windows through
`wsl.exe -e /bin/bash -c …`, elsewhere directly. It changes nothing by itself; an answer goes through
`flarmony asks answer`.

Building needs, on Windows, Visual Studio with "Desktop development with C++"; on Linux `ninja-build`, `libgtk-3-dev`,
`libayatana-appindicator3-dev` (the tray) and `libnotify-dev` (notifications). The platform folders (`windows/`,
`linux/`, `macos/`) are generated, not kept:

```sh
flutter create --platforms=windows,linux,macos --project-name flarmony_desktop --org com.letsworktr .
flutter test
flutter run -d windows     # or linux, macos
```

On Linux, before building: the generated `linux/CMakeLists.txt` turns every warning into an error, and a newer
`libayatana-appindicator` (Ubuntu 26.04's) marks a call of the tray plugin deprecated. Keep those warnings:

```sh
sed -i 's/-Wall -Werror)/-Wall -Werror -Wno-error=deprecated-declarations)/' linux/CMakeLists.txt
```

The owner's rules for the questions page hold here as in the Mac app: choosing an option fills the answer box and
sends nothing (only Send does), a question that comes in never changes the page, the page header stays in place.
