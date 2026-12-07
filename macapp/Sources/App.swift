// Flarmony — menu-bar app and control panel for the Flarmony scheduler (~/flarmony; cc-sched before 2.0.0). macOS 13+.
// Everything it shows or changes goes through ~/flarmony/bin/flarmony (brief, project, progress, events, asks, usage,
// quota, timeline, mode, session, dispatch, budget), so the app holds no state of its own (only the day it last opened
// the questions and the order of the cards). bin/flarmony decides each project's state and what needs the owner (brief st|
// and att| records, tested there); the app only words and draws them.
// The sources are macapp/Sources/*.swift, built together. Build and start: ~/flarmony/macapp/build.sh
import AppKit
import Charts
import Combine
import SwiftUI

// MARK: - App

/// Owns the model and the main window. An AppKit window (not a SwiftUI Window scene) so it opens at launch, comes to
/// the front, and reopens from the Dock icon or the menu after it was closed.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model: Model
    private var window: NSWindow?

    override init() {
        Identity.moveSettings()   // before the model reads them: the settings of the old id (3.0.72)
        model = Model()
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Model.applyAppearance(model.appearance)
        model.onMorning = { [weak self] in self?.showForQuestion() }
        showMain()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMain()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func showMain() {
        makeWindow()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// A question that wants the owner (3.0.63, the owner 2 Dec 22:05: a high-risk question turned the page while the owner was writing
    /// and their text was lost): a window on screen stays as it is; one not on screen comes up in front without taking
    /// the keyboard from the app the owner is typing in. Its page never changes (Model.askNotice says it over the page), and
    /// the Dock icon bounces until the owner looks.
    func showForQuestion() {
        if let w = window, w.isVisible, !w.isMiniaturized {
            _ = NSApp.requestUserAttention(.criticalRequest)
            return
        }
        makeWindow()
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        window?.orderFrontRegardless()
        _ = NSApp.requestUserAttention(.criticalRequest)
    }

    private func makeWindow() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 780),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Flarmony"
            w.titleVisibility = .hidden
            w.isReleasedWhenClosed = false
            // A real (unified) toolbar row (3.0.31, the owner: the sidebar button sat on the window's buttons and the
            // pages scrolled under them): SwiftUI puts the sidebar button in it, after the window's buttons, and the
            // bar gets its own background when a page scrolls under it.
            let host = NSHostingView(rootView: MainView(model: model))
            if #available(macOS 14.0, *) { host.sceneBridgingOptions = [.toolbars] }
            w.contentView = host
            if w.toolbar == nil { w.toolbar = NSToolbar(identifier: "FlarmonyMain") }
            w.toolbarStyle = .unified
            w.center()
            w.setFrameAutosaveName("FlarmonyMain")
            window = w
        }
    }
}

@main
struct FlarmonyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent(model: appDelegate.model, openMain: { appDelegate.showMain() })
        } label: {
            MenuTitle(model: appDelegate.model)
        }
    }
}
