// Flarmony.app — Window (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI

// MARK: - Window

struct MainView: View {
    @ObservedObject var model: Model
    /// The app's language (3.0.31): a change draws the whole window again, so every L() is read in the new language.
    @AppStorage("lang") private var lang = "en"

    var body: some View {
        NavigationSplitView {
            Sidebar(model: model)
                .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            Group {
                switch model.tab {
                case 1: ProjectScreen(model: model)
                case 2: AsksTab(model: model)
                case 3: EventsTab(model: model)
                case 4: TimelineTab(model: model)
                case 5: SettingsTab(model: model)
                case 6: AuditTab(model: model)
                default: OverviewTab(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.page)
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: 10) {
                AskNoticeView(model: model)
                ToastView(model: model)
            }
        }
        .sheet(isPresented: $model.showAddProject) {
            AddProjectSheet(model: model, isPresented: $model.showAddProject, onAdded: { name in
                model.openProject(name)   // 3.0.42: no guide after adding; the project sets itself up
            })
        }
        .sheet(isPresented: $model.showGuide) {
            SetupGuide(model: model, isPresented: $model.showGuide,
                       project: model.selectedProject ?? model.projects.last?.name ?? "")
        }
        .background(ShortcutKeys(model: model))
        .tint(Theme.amber)
        .frame(minWidth: 1000, minHeight: 640)
        .id(lang)
    }
}

/// ⌘1–⌘4 switch screens, ⌘, opens the settings, ⌘R reads everything again.
struct ShortcutKeys: View {
    @ObservedObject var model: Model

    var body: some View {
        ZStack {
            Button(L("Genel bakış", "Overview")) { model.tab = 0 }
                .keyboardShortcut("1", modifiers: .command)
            Button(L("Zaman çizgisi", "Timeline")) { model.tab = 4 }
                .keyboardShortcut("2", modifiers: .command)
            Button(L("Sorular", "Questions")) { model.tab = 2 }
                .keyboardShortcut("3", modifiers: .command)
            Button(L("Olaylar", "Events")) { model.tab = 3 }
                .keyboardShortcut("4", modifiers: .command)
            Button(L("Ayarlar", "Settings")) { model.tab = 5 }
                .keyboardShortcut(",", modifiers: .command)
            Button(L("Yenile", "Refresh")) {
                model.refresh()
                model.refreshUsage()
                if model.tab == 4 { model.loadTimeline() }
            }
            .keyboardShortcut("r", modifiers: .command)
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }
}

/// A question waiting for the owner, over the open page (3.0.63, the owner 2 Dec 22:05: "Let a question come; the page
/// must not change"). It stays until the owner goes to the question, closes it, or the question is answered elsewhere.
struct AskNoticeView: View {
    @ObservedObject var model: Model

    var body: some View {
        if let n = model.askNotice {
            let ask = model.asks.first { $0.project == n.project && $0.qid == n.qid }
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: n.urgent ? "exclamationmark.bubble.fill" : "questionmark.bubble.fill")
                    .font(.title3)
                    .foregroundColor(n.urgent ? Color.red : Theme.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title(n))
                        .font(.headline)
                    if let q = ask?.question, !q.isEmpty {
                        Text(q)
                            .lineLimit(2)
                            .foregroundColor(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Button(n.qid.isEmpty ? L("Sorulara git", "Go to the questions") : L("Soruya git", "Go to the question")) {
                    if n.qid.isEmpty { model.openAsks() } else { model.openAsks(n.project, focus: n.project + "/" + n.qid) }
                }
                .buttonStyle(.borderedProminent)
                Button {
                    model.askNotice = nil
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .help(L("Kapat (soru Sorular'da bekler)", "Close (the question waits in Questions)"))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: 620)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(n.urgent ? Color.red.opacity(0.5) : Theme.line, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.15), radius: 12, x: 0, y: 4)
            .padding(.bottom, model.message.isEmpty ? 18 : 0)
        }
    }

    func title(_ n: AskNotice) -> String {
        if !n.qid.isEmpty { return L("Acil soru · \(n.project) \(n.qid)", "Urgent question · \(n.project) \(n.qid)") }
        if n.urgent { return L("\(n.count) yeni acil soru", "\(n.count) new urgent questions") }
        let c = model.openAskCount
        return c == 1 ? L("1 açık soru seni bekliyor", "1 open question is waiting for you")
                      : L("\(c) açık soru seni bekliyor", "\(c) open questions are waiting for you")
    }
}

struct ToastView: View {
    @ObservedObject var model: Model

    var body: some View {
        if !model.message.isEmpty {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: model.messageError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundColor(model.messageError ? .orange : .green)
                Text(model.message)
                    .lineLimit(5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    model.message = ""
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .help(L("Kapat", "Close"))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: 560)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.15), radius: 12, x: 0, y: 4)
            .padding(.bottom, 18)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

struct Sidebar: View {
    @ObservedObject var model: Model

    /// One selection for screens ("t<tab>") and projects ("p:<name>").
    var selection: Binding<String?> {
        Binding(get: {
            model.tab == 1 ? "p:" + (model.selectedProject ?? "") : "t\(model.tab)"
        }, set: { value in
            guard let v = value else { return }
            if v.hasPrefix("p:") {
                model.selectedProject = String(v.dropFirst(2))
                model.tab = 1
            } else if let n = Int(v.dropFirst()) {
                model.tab = n
            }
        })
    }

    var body: some View {
        List(selection: selection) {
            Section {
                Label(L("Genel bakış", "Overview"), systemImage: "square.grid.2x2")
                    .tag("t0")
                Label(L("Zaman çizgisi", "Timeline"), systemImage: "chart.bar.xaxis")
                    .tag("t4")
                Label(L("Sorular", "Questions"), systemImage: "questionmark.bubble")
                    .badge(model.openAskCount)
                    .tag("t2")
                Label(L("Olaylar", "Events"), systemImage: "list.bullet.rectangle")
                    .tag("t3")
                // its own page, with its details (the owner, 30 Nov: the card took too much of the overview)
                Label(L("Denetim", "Audit"), systemImage: "checkmark.seal")
                    .badge(model.auditWaitingCount)
                    .tag("t6")
                Label(L("Ayarlar", "Settings"), systemImage: "gearshape")
                    .tag("t5")
            } header: {
                HStack(spacing: 8) {
                    LogoMark(size: 22)
                    Text("Flarmony")
                        .font(.headline)
                        .foregroundColor(.primary)
                }
                .padding(.bottom, 6)
            }
            Section {
                ForEach(model.projects) { p in
                    SidebarProjectRow(model: model, project: p)
                        .tag("p:" + p.name)
                }
                .onMove { from, to in
                    withAnimation { model.moveProjects(from: from, to: to) }
                }
            } header: {
                HStack {
                    Text(L("Projeler", "Projects"))
                    Spacer()
                    Button {
                        model.showAddProject = true
                    } label: {
                        // the word, not only the sign: The owner's decision, 26 Nov (2.4.6); 3.0.31 lost it (3.0.41)
                        Label(L("Ekle", "Add"), systemImage: "plus.circle.fill")
                            .labelStyle(.titleAndIcon)
                            .font(.callout.weight(.semibold))
                            .imageScale(.large)
                            .foregroundColor(Theme.amber)
                    }
                    .buttonStyle(.borderless)
                    .help(L("Proje ekle", "Add a project"))
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            SidebarFooter(model: model)
        }
    }
}

/// A project in the sidebar: its colour, name and state; drag it up or down to reorder (the cards follow).
struct SidebarProjectRow: View {
    @ObservedObject var model: Model
    let project: ProjectItem

    var body: some View {
        let st = model.snap.state(project.name)
        HStack(spacing: 8) {
            Circle()
                .fill(model.quotaColor(project.name))
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(project.name)
                    .lineLimit(1)
                Text(st.title)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if st.tone == .mine || st.tone == .bad || st.tone == .warn {
                Image(systemName: st.icon)
                    .font(.caption)
                    .foregroundColor(st.tone.color)
            } else if st.tone == .good {
                Circle()
                    .fill(Color.green)
                    .frame(width: 6, height: 6)
            }
        }
        .padding(.vertical, 2)
        .help(L("\(st.title): \(st.detail)\nSıralamak için yukarı ya da aşağı sürükle.", "\(st.title): \(st.detail)\nDrag up or down to reorder."))
    }
}

struct SidebarFooter: View {
    @ObservedObject var model: Model
    @State private var askHalt = false

    var body: some View {
        HStack(spacing: 10) {
            if model.snap.halted {
                Button {
                    model.resume()
                } label: {
                    Label(L("Devam et", "Resume"), systemImage: "play.circle.fill")
                }
                .buttonStyle(.borderless)
                .foregroundColor(.green)
                .help(L("Her şey durduruldu. Görevler yeniden başlayabilsin.", "Everything is stopped. Let tasks start again."))
            } else {
                Button {
                    askHalt = true
                } label: {
                    Label(L("Hepsini durdur", "Stop everything"), systemImage: "stop.circle")
                }
                .buttonStyle(.borderless)
                .foregroundColor(.red)
                .help(L("Acil durdurma: hiçbir projede yeni görev başlamaz.", "Emergency stop: no new task starts in any project."))
                .confirmationDialog(L("Her şey durdurulsun mu?", "Stop everything?"), isPresented: $askHalt) {
                    Button(L("Hepsini durdur (çalışanlar da)", "Stop everything (running ones too)"), role: .destructive) { model.halt(stopRunning: true) }
                    Button(L("Yalnız yeni görevleri durdur", "Stop new tasks only")) { model.halt(stopRunning: false) }
                    Button(L("Vazgeç", "Cancel"), role: .cancel) {}
                } message: {
                    Text(L("Hiçbir projede yeni görev başlamaz. \"Devam et\" ile geri alınır.", "No new task starts in any project. \"Resume\" undoes it."))
                }
            }
            Spacer()
            Button {
                model.showGuide = true
            } label: {
                Image(systemName: "book")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(L("Kurulum rehberi", "Setup guide"))
            .help(L("Kurulum rehberi", "Setup guide"))
            Button {
                model.tab = 5
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(L("Ayarlar", "Settings"))
            .help(L("Ayarlar (⌘,): dil, görünüm, yapay zekâ araçları, pilot", "Settings (⌘,): language, appearance, AI tools, pilot"))
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
