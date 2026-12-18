// Flarmony's Flutter app on macOS (PLAN-FLUTTER D3, 3.0.120; ADR 0016): the one window, and its channel to Dart
// ("flarmony/mac", desktop/lib/src/mac.dart) for what the Swift app did with AppKit and Flutter has no API for:
//   presence     "window" | "menuBar" | "away", as macapp/Sources/App.swift's updatePresence (3.0.108): the screens
//                asleep or locked, or another user's session in front: away; else the window on screen: window; else
//                menuBar. Also sent to Dart on each change (the method "presence").
//   forQuestion  a question that wants the owner (3.0.63): a window on screen stays as it is; one not on screen comes
//                up in front without taking the keyboard from the app the owner types in; the Dock icon bounces.
//   showMain     the window in front and the app active (the menu bar's "Flarmony'yi aç", the Dock icon).
//   beep         NSSound.beep (a high-risk question; the timeline's last project).
//   oldSettings  the Swift app's settings (its UserDefaults, com.letsworktr.flarmony): texts and lists of texts, read
//                once on the first start and kept in desktop.json (Prefs.adopt).
import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  static let swiftAppId = "com.letsworktr.flarmony"
  static let swiftKeys = ["lang", "ownerLang", "appearance", "projectOrder", "asksFilter", "asksFocus",
                          "projectSection", "timelineHidden", "urgentAsksSeen", "lastQuestionsDay"]

  private var channel: FlutterMethodChannel?
  private var screensAsleep = false
  private var screenLocked = false
  private var sessionAway = false
  private var sent = ""

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // the Swift app's window: 1180×780 in the middle the first time, then where the owner left it
    if !self.setFrameUsingName("FlarmonyFlutterMain") {
      self.setContentSize(NSSize(width: 1180, height: 780))
      self.center()
    }
    _ = self.setFrameAutosaveName("FlarmonyFlutterMain")

    let ch = FlutterMethodChannel(name: "flarmony/mac", binaryMessenger: flutterViewController.engine.binaryMessenger)
    ch.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      self.handle(call, result)
    }
    channel = ch
    watchPresence()

    super.awakeFromNib()
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "presence":
      let p = presence()
      sent = p
      result(p)
    case "forQuestion":
      forQuestion()
      result(nil)
    case "showMain":
      showMain()
      result(nil)
    case "beep":
      NSSound.beep()
      result(nil)
    case "oldSettings":
      result(MainFlutterWindow.oldSettings())
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// The window in front and the app active.
  func showMain() {
    if isMiniaturized { deminiaturize(nil) }
    makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    updatePresence()
  }

  /// App.swift's showForQuestion: the page never changes (Dart shows the notice over it).
  func forQuestion() {
    if isVisible && !isMiniaturized {
      _ = NSApp.requestUserAttention(.criticalRequest)
      return
    }
    if isMiniaturized { deminiaturize(nil) }
    orderFrontRegardless()
    _ = NSApp.requestUserAttention(.criticalRequest)
    updatePresence()
  }

  static func oldSettings() -> [String: Any] {
    let d = UserDefaults.standard.persistentDomain(forName: swiftAppId) ?? [:]
    var out: [String: Any] = [:]
    for k in swiftKeys {
      if let s = d[k] as? String {
        out[k] = s
      } else if let a = d[k] as? [Any] {
        out[k] = a.compactMap { $0 as? String }
      }
    }
    return out
  }

  private func watchPresence() {
    let ws = NSWorkspace.shared.notificationCenter
    _ = ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
      self?.screensAsleep = true
      self?.updatePresence()
    }
    _ = ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
      self?.screensAsleep = false
      self?.updatePresence()
    }
    _ = ws.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
      self?.sessionAway = true
      self?.updatePresence()
    }
    _ = ws.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
      self?.sessionAway = false
      self?.updatePresence()
    }
    let dn = DistributedNotificationCenter.default()
    _ = dn.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
      self?.screenLocked = true
      self?.updatePresence()
    }
    _ = dn.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
      self?.screenLocked = false
      self?.updatePresence()
    }
    let nc = NotificationCenter.default
    for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification,
                 NSWindow.didDeminiaturizeNotification, NSWindow.willCloseNotification] {
      _ = nc.addObserver(forName: name, object: self, queue: .main) { [weak self] n in
        self?.updatePresence(closing: n.name == NSWindow.willCloseNotification)
      }
    }
  }

  private func presence(closing: Bool = false) -> String {
    if screensAsleep || screenLocked || sessionAway { return "away" }
    let seen = !closing && isVisible && !isMiniaturized && occlusionState.contains(.visible)
    return seen ? "window" : "menuBar"
  }

  private func updatePresence(closing: Bool = false) {
    let p = presence(closing: closing)
    if p == sent { return }
    sent = p
    channel?.invokeMethod("presence", arguments: p)
  }
}
