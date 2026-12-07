// Flarmony.app — Settings (one of the files in macapp/Sources, built together by build.sh).
// One page for what is set for the whole of Flarmony (3.0.31): the app's language and look, the AI tools found here,
// the pilot, the Mac's check and the app itself. Each project's own settings stay on its page (Ayarlar tab), its AI
// tools and its auditor too (3.0.99).
import AppKit
import SwiftUI

// MARK: - Language

/// The app's language (UserDefaults "lang", "tr" or "en"): the one picked on the settings page, else the owner's (3.0.71:
/// the brief's owner|…|ASK_LANG, registered, never written; before 3.0.71 Turkish), else English.
/// The window is drawn again when it changes (MainView's .id), so every L() is read again.
enum Lang {
    static var english: Bool { (UserDefaults.standard.string(forKey: "lang") ?? "en") == "en" }
    /// ASK_LANG as the app's code: Turkish in any of the spellings flarmony takes (lib/10-core.sh ask_tr), else English.
    static func code(_ askLang: String) -> String {
        ["turkish", "türkçe", "turkce", "tr"].contains(askLang.lowercased()) ? "tr" : "en"
    }
    /// The owner's language as the default until one is picked; kept as "ownerLang" for the next start's first frame.
    static func useOwner(_ askLang: String) {
        let c = code(askLang)
        UserDefaults.standard.register(defaults: ["lang": c])
        if UserDefaults.standard.string(forKey: "ownerLang") != c { UserDefaults.standard.set(c, forKey: "ownerLang") }
    }
    static func useCached() {
        if let c = UserDefaults.standard.string(forKey: "ownerLang") { UserDefaults.standard.register(defaults: ["lang": c]) }
    }
}

/// A word in the app's language: the Turkish and the English, side by side where they are used.
func L(_ tr: String, _ en: String) -> String { Lang.english ? en : tr }

// MARK: - Settings page

struct SettingsTab: View {
    @ObservedObject var model: Model
    @AppStorage("lang") private var lang = "en"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(L("Ayarlar", "Settings"),
                       subtitle: L("Bütün Flarmony için geçerli olanlar. Her projenin kendi ayarları o projenin sayfasında, Ayarlar sekmesinde.",
                                   "What holds for the whole of Flarmony. Each project's own settings are on its page, under Settings.")) {
                EmptyView()
            }
            .padding(.horizontal, 22)
            .padding(.top, 22)
            ColumnsPage {
                Panel(L("Uygulama", "App")) {
                    LabeledContent(L("Dil", "Language")) {
                        Picker(L("Dil", "Language"), selection: $lang) {
                            Text("Türkçe").tag("tr")
                            Text("English").tag("en")
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    }
                    LabeledContent(L("Görünüm", "Appearance")) {
                        Picker(L("Görünüm", "Appearance"), selection: Binding(get: { model.appearance }, set: { model.setAppearance($0) })) {
                            Text(L("Otomatik", "Automatic")).tag("system")
                            Text(L("Açık", "Light")).tag("light")
                            Text(L("Koyu", "Dark")).tag("dark")
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    }
                    Text(L("Dil yalnız uygulamanın kendi yazılarını değiştirir. Reviewer'ların soruları ve raporlar yazıldıkları dilde kalır.",
                           "The language changes only the app's own words. The reviewers' questions and the reports stay in the language they were written in."))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // the AI tools here, their logins and what each does now (M5; 3.0.99: what it does, and that the
                // choice is on each project's page). The weekly auditor's panel is gone (3.0.99, the owner 6 Dec 16:54:
                // "remove the weekly auditor from the general settings"): each project chooses its own on its Settings tab
                if !model.snap.motors.isEmpty {
                    Panel(L("Yapay zekâ araçları", "AI tools"), info: motorsInfo) {
                        MotorsPanelRows(model: model)
                    }
                }
            } right: {
                Panel("Pilot", info: pilotInfo) {
                    PilotControls(model: model)
                }
                Panel(L("Mac kontrolü ve sorular", "Mac check and questions")) {
                    dispatchRow
                    LabeledContent(L("Soru saatleri", "Question times"),
                                   value: L("09:00 ve 18:00; yüksek riskliler hemen", "09:00 and 18:00; high-risk ones at once"))
                    LabeledContent(L("Sabah hatırlatması", "Morning reminder"),
                                   value: L("\(String(format: "%02d", model.snap.askHour)):00'dan sonra açık soru varsa",
                                            "after \(String(format: "%02d", model.snap.askHour)):00 if a question is open"))
                }
                Panel("Flarmony") {
                    LabeledContent(L("Sürüm", "Version"), value: appVersion)
                    LabeledContent(L("Klasör", "Folder"), value: Tool.repo)
                    HStack {
                        Button(L("Kurulum rehberi", "Setup guide")) { model.showGuide = true }
                        Button(L("README'yi aç", "Open the README")) { model.reveal(Tool.repo + "/README.md") }
                        Button(L("Klasörü göster", "Show the folder")) { model.reveal(Tool.repo) }
                    }
                }
            }
        }
    }

    @ViewBuilder var dispatchRow: some View {
        let s = model.snap
        LabeledContent(L("Mac kontrolü", "Mac check")) {
            HStack(spacing: 8) {
                if !s.dispatchInstalled {
                    Text(L("Kurulu değil", "Not installed")).foregroundColor(.orange)
                    Button(L("Kur", "Install")) { model.installDispatcher() }
                } else if !s.dispatchCurrent {
                    Text(L("Eski kurulum", "Old install")).foregroundColor(.orange)
                    Button(L("Yeniden kur", "Reinstall")) { model.installDispatcher() }
                } else {
                    Text(s.dispatchAge.map { L("\(fmtDur($0)) önce baktı", "looked \(fmtDur($0)) ago") } ?? L("Kurulu", "Installed"))
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    /// The release and the commit this app was built from (3.0.35: build.sh stamps FlarmonyCommit; doctor and the
    /// dispatch compare it with the live release and rebuild the app when they differ).
    var appVersion: String {
        let v = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "?"
        let c = (Bundle.main.infoDictionary?["FlarmonyCommit"] as? String) ?? ""
        return c.isEmpty ? v : "\(v) (\(c))"
    }
}
