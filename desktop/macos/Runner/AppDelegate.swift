// Flarmony's Flutter app on macOS (PLAN-FLUTTER D3, 3.0.120; ADR 0016). desktop/macos holds only the files that are
// ours; `flutter create --platforms=macos` adds every other file of the project at build time and leaves these
// (desktop/build-macos.sh). The Swift app's ways (macapp/Sources/App.swift): closing the window keeps the app and its
// menu bar icon, the Dock icon opens the window again.
import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if let w = mainFlutterWindow as? MainFlutterWindow {
      w.showMain()
    } else {
      mainFlutterWindow?.makeKeyAndOrderFront(nil)
      NSApp.activate(ignoringOtherApps: true)
    }
    return true
  }
}
