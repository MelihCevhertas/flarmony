// Flarmony.app — Asks (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI

// MARK: - Sorular

/// A project on the questions screen's filter bar: its name and its open questions.
struct AskProject: Identifiable {
    let name: String
    let open: Int
    var id: String { name }
}

struct AsksTab: View {
    @ObservedObject var model: Model
    @State private var showReplied = false
    @State private var showHeld = false
    /// The project whose questions are shown ("*": all of them, by project); kept on this Mac (3.0.31).
    @AppStorage("asksFilter") private var filter = "*"
    /// The question the overview opened (3.0.35): its card is scrolled to and outlined.
    @AppStorage("asksFocus") private var focus = ""

    /// The top of the scrolling part: a new tab starts its questions from here.
    private static let topID = "asks-top"

    // The title and the project tabs stay at the top while the questions scroll under them (3.0.67, the owner, 3 Dec 10:17:
    // "scrolling down, the header disappears; it should stay put"), as the project page's header does (3.0.58).
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            top
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    page
                }
                .onAppear { jump(proxy) }
                .onChange(of: focus) { _ in jump(proxy) }
                .onChange(of: filter) { _ in proxy.scrollTo(Self.topID, anchor: .top) }
                .onDisappear { focus = "" }
            }
        }
    }

    private func jump(_ proxy: ScrollViewProxy) {
        let key = focus
        guard !key.isEmpty else { return }
        if model.asks.contains(where: { $0.id == key && $0.held }) { showHeld = true }   // 3.0.36: a held one too
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(key, anchor: .top) }
        }
    }

    /// The fixed part: the page's title and the project tabs. It does not scroll, so nothing in it fixes a text's height
    /// (3.0.58: the window measures its smallest size at a near-zero width, a vertically fixed text then asks one line per
    /// letter and the window's content slides under the title bar). The subtitle wraps in at most two lines; the tabs
    /// wrap into rows, at the narrowest one chip a row, so their height is bounded by the projects that have a question.
    private var top: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader(L("Sorular", "Questions"), subtitle: L("Reviewer'ların ve executor'ların sana soruları. Cevapladığın soru reviewer'ın bir sonraki turunda işlenir.", "The reviewers' and executors' questions to you. A question you answer is handled in the reviewer's next run.")) {
                EmptyView()
            }
            .lineLimit(2)
            filterBar
        }
        .padding(.horizontal, 22)
        .padding(.top, 22)
        .padding(.bottom, 12)
    }

    /// The scrolling part: the week's question flow, then the questions.
    private var page: some View {
            VStack(alignment: .leading, spacing: 16) {
                flowLine
                openSection
                heldSection
                repliedSection
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 22)
            .id(Self.topID)
    }

    /// The projects that have a question, in the sidebar's order, with their open (now shown) questions.
    private var askProjects: [AskProject] {
        let names = Set(model.asks.map { $0.project })
        let known = model.projects.map { $0.name }
        let order = known.filter { names.contains($0) } + names.subtracting(known).sorted()
        return order.map { n in
            AskProject(name: n, open: model.asks.filter { $0.project == n && $0.state == "open" && !$0.held }.count)
        }
    }

    /// The filter in use: a project that has no question any more falls back to all.
    private var current: String { filter == "*" || model.asks.contains { $0.project == filter } ? filter : "*" }
    private func shown(_ a: AskItem) -> Bool { current == "*" || a.project == current }

    private var openAsks: [AskItem] { model.asks.filter { $0.state == "open" && !$0.held && shown($0) } }
    private var heldAsks: [AskItem] { model.asks.filter { $0.held && shown($0) } }
    private var repliedAsks: [AskItem] { model.asks.filter { $0.state == "replied" && shown($0) } }

    @ViewBuilder private var filterBar: some View {
        let list = askProjects
        if list.count > 1 {
            FlowLayout(spacing: 8) {
                filterChip("*", title: L("Hepsi", "All"), count: list.reduce(0) { $0 + $1.open }, color: nil)
                ForEach(list) { p in
                    filterChip(p.name, title: p.name, count: p.open, color: model.quotaColor(p.name))
                }
            }
        }
    }

    private func filterChip(_ key: String, title: String, count: Int, color: Color?) -> some View {
        let on = current == key
        return Button {
            filter = key
        } label: {
            HStack(spacing: 6) {
                if let c = color {
                    Circle().fill(c).frame(width: 8, height: 8)
                }
                Text(title)
                    .font(.callout.weight(on ? .semibold : .regular))
                Text("\(count)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(count > 0 ? Theme.amber.opacity(0.3) : Color.primary.opacity(0.08)))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(on ? Theme.amber.opacity(0.18) : Color.primary.opacity(0.05)))
            .overlay(Capsule().strokeBorder(on ? Theme.amber : Theme.line, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(key == "*" ? L("Bütün projelerin soruları, proje proje", "Every project's questions, project by project") : L("Yalnız \(key) projesinin soruları", "Only the questions of \(key)"))
    }

    @ViewBuilder private var flowLine: some View {
        let flow = model.stats.allAsks
        if flow.new7 + flow.byOwner + flow.byDefault > 0 {
            HStack(spacing: 6) {
                Image(systemName: "chart.bar.xaxis")
                    .foregroundColor(.secondary)
                Text(L("Son 7 gün: ", "Last 7 days: ") + askFlowText(flow))
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                InfoButton(title: L("Soru akışı", "Question flow"), text: Self.flowInfo)
            }
        }
    }

    static var flowInfo: String { L("Geldi: Flarmony'nin ilk gördüğü sorular. Senin cevabın: uygulamadan ya da sohbetten verdiklerin; bekleme, sorunun gelmesinden cevabına kadar geçen süre. Hiçbir soru senin yerine cevaplanmaz (27 Kasım): soru sen cevaplayana kadar açık kalır, reviewer o arada ona bağlı olmayan işlere devam eder. Düşük ve orta riskli sorular sana 09:00 ve 18:00'de gelir, yüksek riskliler ve Flarmony'nin kendi soruları hemen. Soru sayısına sınır yok.", "Came: the questions Flarmony first saw. Your answer: the ones you gave in the app or in a chat; waiting is the time from the question's arrival to your answer. No question is answered for you (27 November): it stays open until you answer, and the reviewer goes on with the work that does not depend on it. Low and medium risk questions come to you at 09:00 and 18:00, high-risk ones and Flarmony's own questions at once. There is no limit on the number of questions.") }

    @ViewBuilder private var openSection: some View {
        let open = openAsks
        if open.isEmpty {
            Card(tint: Color.green.opacity(0.35)) {
                HStack(spacing: 12) {
                    ToneIcon(icon: "checkmark", tone: .good, size: 32)
                    Text(current == "*" ? L("Açık soru yok. Sorular sana 09:00 ve 18:00'de gelir; yüksek riskliler hemen.", "No open question. Questions come to you at 09:00 and 18:00; high-risk ones at once.")
                                        : L("\(current) projesinde açık soru yok.", "No open question in \(current)."))
                }
            }
        } else if current == "*" {
            // all projects: one group per project, so a project's questions stay together
            ForEach(askProjects.filter { $0.open > 0 }) { p in
                HStack(spacing: 8) {
                    Circle().fill(model.quotaColor(p.name)).frame(width: 9, height: 9)
                    Text(p.name).font(.headline)
                    Text(L("\(p.open) soru", "\(p.open) questions")).foregroundColor(.secondary)
                    Spacer()
                    Button(L("Yalnız bunu göster", "Show only this one")) { filter = p.name }
                        .buttonStyle(.borderless)
                }
                .padding(.top, 6)
                ForEach(open.filter { $0.project == p.name }) { a in
                    AskCard(model: model, ask: a, focused: focus == a.id)
                        .id(a.id)
                }
            }
        } else {
            ForEach(open) { a in
                AskCard(model: model, ask: a, focused: focus == a.id)
                    .id(a.id)
            }
        }
    }

    @ViewBuilder private var heldSection: some View {
        let held = heldAsks
        if !held.isEmpty {
            DisclosureGroup(isExpanded: $showHeld) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(held) { a in
                        HeldAskRow(model: model, ask: a, focused: focus == a.id)
                            .id(a.id)
                    }
                }
                .padding(.top, 8)
            } label: {
                Text(L("Sonra gelecek sorular (\(held.count)): soru saatini bekliyor; istersen şimdi cevaplayabilirsin", "Coming later (\(held.count)): waiting for the question time; you can answer them now if you like"))
                    .foregroundColor(.secondary)
            }
        }
    }

    @ViewBuilder private var repliedSection: some View {
        let replied = repliedAsks
        if !replied.isEmpty {
            DisclosureGroup(isExpanded: $showReplied) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(replied) { a in
                        AskCard(model: model, ask: a)
                    }
                }
                .padding(.top, 8)
            } label: {
                Text(L("Cevapladıkların, reviewer'ın işlemesini bekliyor (\(replied.count))", "Answered by you, waiting for the reviewer (\(replied.count))"))
                    .foregroundColor(.secondary)
            }
        }
    }
}

/// A question Flarmony holds back for now (a question hour, the weekly cap): when it comes, and the card itself.
struct HeldAskRow: View {
    @ObservedObject var model: Model
    let ask: AskItem
    var focused = false

    var when: String { ask.heldUntil.map { L(" · " + clockText($0) + "'de gelecek", " · comes at " + clockText($0)) } ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(ask.project + " · " + ask.qid + when)
                .font(.caption)
                .foregroundColor(.secondary)
            AskCard(model: model, ask: ask, focused: focused)
        }
    }
}

struct AskCard: View {
    @ObservedObject var model: Model
    let ask: AskItem
    /// Opened from the overview's list (3.0.35): outlined so it stands out among the project's questions.
    var focused = false
    @State private var text = ""
    @State private var sending = false
    @FocusState private var focusBox: Bool

    var body: some View {
        let opts = parseOptions(ask.options)
        Card(tint: focused ? Color.accentColor : (ask.state == "open" ? Theme.amber.opacity(0.6) : nil)) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(model.quotaColor(ask.project))
                        .frame(width: 8, height: 8)
                    Text("\(ask.project) · \(ask.qid) · \(ask.date)\(ask.task.isEmpty || ask.task == "-" ? "" : " · " + ask.task)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    if ask.state == "replied" {
                        StatusBadge(title: L("Cevaplandı · reviewer işleyecek", "Answered · the reviewer will handle it"), icon: "checkmark", tone: .good)
                    }
                    Button(L("Dosyada aç", "Open in the file")) { model.openAsks(ask.project) }
                        .buttonStyle(.borderless)
                }
                Text(ask.question)
                    .font(.headline)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if !ask.why.isEmpty {
                    Text(ask.why)
                        .foregroundColor(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !ask.recommendation.isEmpty {
                    Label(L("Önerilen: ", "Suggested: ") + ask.recommendation, systemImage: "lightbulb")
                        .foregroundColor(Theme.amber)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !opts.isEmpty {
                    FlowLayout(spacing: 8) {
                        ForEach(opts) { o in
                            // 3.0.47 (the owner, 29 Nov 14:08: "no answer is saved until I press Send"):
                            // an option only fills the box; the owner can add to it or pick another, and Send saves it.
                            // Never call the sender here (3.0.43 made the option answer at once; the owner did not want that)
                            let picked = text.hasPrefix(o.letter + ") " + o.text)
                            Button {
                                text = pickOption(text, o, opts)
                                focusBox = true
                            } label: {
                                Text("\(o.letter) · \(o.text)")
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: 320, alignment: .leading)
                            }
                            .buttonStyle(.bordered)
                            .tint(picked ? Color.accentColor : nil)
                            .disabled(sending)
                            .help(L("Seçeneği cevap kutusuna yazar; kaydetmez. İstersen arkasına ekle ya da başka seçenek seç, sonra Gönder'e bas.", "Puts the option in the answer box; nothing is saved. Add to it or pick another, then press Send."))
                        }
                    }
                } else if !ask.options.isEmpty && ask.options != "—" {
                    Text(L("Seçenekler: ", "Options: ") + ask.options)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if ask.state == "replied" && !ask.answer.isEmpty {
                    Text(L("Cevabın: ", "Your answer: ") + ask.answer)
                        .foregroundColor(.green)
                        .textSelection(.enabled)
                }
                HStack(alignment: .bottom) {
                    TextField(ask.state == "replied" ? L("Cevabı değiştir", "Change the answer") : L("Cevabın", "Your answer"), text: $text, axis: .vertical)
                        .lineLimit(1...10)   // a long option is read whole once picked (the owner, 30 Nov)
                        .textFieldStyle(.roundedBorder)
                        .focused($focusBox)
                    Button(L("Gönder", "Send")) { send() }
                        .buttonStyle(.borderedProminent)
                        .disabled(sending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    func send() {
        sending = true
        let t = text
        model.answer(ask.project, ask.qid, t) { ok in
            sending = false
            if ok { text = "" }
        }
    }
}

struct SetupGuide: View {
    @ObservedObject var model: Model
    @Binding var isPresented: Bool
    @State var project: String

    // 3.0.42 (the owner, 29 Nov: "the setup must be as simple and easy as it can be"): adding a project is the only step;
    // Flarmony sets it up itself and the reviewer's first run asks them what is their to decide
    var item: ProjectItem? { model.projects.first { $0.name == project } }
    var setUp: Bool {
        guard let p = item else { return false }
        let fm = FileManager.default
        return fm.fileExists(atPath: p.path + "/" + p.reports + "/HANDOFF_reviewer.md")
            || fm.fileExists(atPath: p.path + "/.cc-reports/HANDOFF_reviewer.md")
    }
    var runsHere: Bool { model.snap.projSet[project]?.runner == "local" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L("Bir projeyi döngüye katmak", "Adding a project to the loop"))
                    .font(.title2)
                    .bold()
                Spacer()
                if !model.projects.isEmpty {
                    Picker(L("Proje", "Project"), selection: $project) {
                        ForEach(model.projects) { p in Text(p.name).tag(p.name) }
                    }
                    .frame(width: 220)
                }
            }
            step(1, L("Projeyi ekle", "Add the project")) {
                Text(L("Kenar çubuğunda Projeler → Ekle, klasörü seç. Başka adım yok: Flarmony projeyi arka planda çalıştırır, reviewer'ı bu Mac'te başlatır.", "In the sidebar Projects → Add, pick the folder. There is no other step: Flarmony runs the project in the background and starts its reviewer on this Mac."))
                    .font(.callout)
            }
            step(2, L("Soruları cevapla", "Answer the questions")) {
                Text(L("Reviewer birkaç dakika içinde projeyi okur, CLAUDE.md'nin sonuna Flarmony bölümünü ekler ve sana Sorular'da sorar: proje ne, her görevin geçmesi gereken test, dokunulmayacak veriler, ilk işler. Sen cevaplayana kadar hiçbir görev başlamaz.", "Within minutes the reviewer reads the project, adds the Flarmony section at the end of CLAUDE.md and asks you in Questions: what the project is, the test every task must pass, the data never to touch, the first work. No task starts before you answer."))
                    .font(.callout)
                if item != nil {
                    if setUp {
                        Text(L("\(project) kurulu ✓", "\(project) is set up ✓"))
                            .foregroundColor(.green)
                    } else if runsHere {
                        Text(L("\(project) kuruluyor: reviewer'ın ilk turu bekleniyor.", "\(project) is being set up: waiting for the reviewer's first run."))
                            .foregroundColor(.secondary)
                    } else {
                        Button(L("\(project) projesini kur", "Set \(project) up")) { model.setupProject(project) }
                            .help(L("Eskiden elle eklenmiş, kurulmamış bir proje için: arka planda, reviewer bu Mac'te ve hemen başlar.", "For a project added by hand before and not set up: in the background, its reviewer on this Mac, started at once."))
                    }
                }
            }
            HStack {
                Button(L("README'yi aç", "Open the README")) { model.reveal(Tool.repo + "/README.md") }
                Spacer()
                Button(L("Kapat", "Close")) { isPresented = false }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 600)
    }

    func step<Content: View>(_ n: Int, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)")
                .font(.headline)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.accentColor.opacity(0.2)))
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                content()
            }
        }
    }
}

struct AddProjectSheet: View {
    @ObservedObject var model: Model
    @Binding var isPresented: Bool
    let onAdded: (String) -> Void

    @State private var path = ""
    @State private var name = ""
    @State private var prio = 2
    @State private var reports = ".flarmony-reports"
    @State private var emulator = ""
    @State private var simulator = ""
    @State private var ports = ""
    @State private var note = ""
    @State private var error = ""
    @State private var working = false
    @State private var advanced = false
    @State private var kind = "new"     // 3.0.42 (the owner): a new project (Flarmony makes its folder) or an existing one
    @State private var parent = ""      // where a new one is made; empty: the home folder

    var parentShown: String {
        let p = parent.isEmpty ? Tool.home : parent
        return p.hasPrefix(Tool.home) ? "~" + p.dropFirst(Tool.home.count) : p
    }
    var ready: Bool { !name.isEmpty && (kind == "new" || !path.isEmpty) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Proje ekle", "Add a project"))
                .font(.title2)
                .bold()
            Picker("", selection: $kind) {
                Text(L("Yeni proje", "New project")).tag("new")
                Text(L("Var olan proje", "Existing project")).tag("existing")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if kind == "existing" {
                HStack {
                    TextField(L("Klasör", "Folder"), text: $path)
                    Button(L("Seç…", "Choose…")) { choose() }
                }
            }
            Form {
                TextField(L("Ad (a-z 0-9 _ -)", "Name (a-z 0-9 _ -)"), text: $name)
            }
            if kind == "new" {
                HStack {
                    Text(L("Klasörü: \(parentShown)/\(name.isEmpty ? "<ad>" : name)", "Its folder: \(parentShown)/\(name.isEmpty ? "<name>" : name)"))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button(L("Konumu değiştir…", "Change the place…")) { chooseParent() }
                }
            }
            // 3.0.42: the folder and the name are enough; the rest has defaults and is rarely needed
            DisclosureGroup(L("Gelişmiş (genelde gerekmez)", "Advanced (rarely needed)"), isExpanded: $advanced) {
              Form {
                Picker(L("Öncelik", "Priority"), selection: $prio) {
                    Text(L("1 · öncelikli", "1 · priority")).tag(1)
                    Text(L("2 · normal", L("2 · normal", "2 · normal"))).tag(2)
                    Text(L("3 · düşük", "3 · low")).tag(3)
                }
                TextField(L("Rapor klasörü", "Reports folder"), text: $reports)
                TextField(L("Emülatör (AVD adı)", "Emulator (AVD name)"), text: $emulator)
                TextField(L("Simülatör", "Simulator"), text: $simulator)
                TextField(L("Portlar (ör. 58000-58010,8085)", "Ports (e.g. 58000-58010,8085)"), text: $ports)
                TextField(L("Not", "Note"), text: $note)
              }
            }
            if !error.isEmpty {
                ScrollView {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 90)
            }
            Text(kind == "new"
                 ? L("Flarmony klasörü açar, git'i başlatır ve CLAUDE.md'yi yazar. Reviewer birkaç dakika içinde sana Sorular'da ne yapmak istediğini, kimin için ve hangi platformda sorar; ilk iş olarak projenin iskeletini önerir. Sen cevaplayana kadar hiçbir görev başlamaz.", "Flarmony makes the folder, starts git and writes CLAUDE.md. Within minutes the reviewer asks you in Questions what you want to build, for whom and on which platform, and proposes the project's skeleton as the first work. No task starts before you answer.")
                 : L("Ekleyince başka bir şey yapman gerekmez. CLAUDE.md yoksa Flarmony yazar; reviewer birkaç dakika içinde projeyi okur, CLAUDE.md'ye Flarmony bölümünü ekler ve sorularını Sorular'a koyar. Sen cevaplayana kadar hiçbir görev başlamaz.", "Once added there is nothing else to do. Flarmony writes CLAUDE.md if there is none; within minutes the reviewer reads the project, adds the Flarmony section to CLAUDE.md and puts its questions in Questions. No task starts before you answer."))
                .font(.caption)
                .foregroundColor(.secondary)
            HStack {
                Spacer()
                Button(L("Vazgeç", "Cancel")) { isPresented = false }
                Button(kind == "new" ? L("Oluştur", "Create") : L("Ekle", "Add")) { add() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(working || !ready)
            }
        }
        .padding(20)
        .frame(width: 540)
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = L("Seç", "Choose")
        if panel.runModal() == .OK, let url = panel.url {
            path = url.path
            if name.isEmpty { name = suggestedName(url.lastPathComponent) }
        }
    }

    func chooseParent() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = L("Burada oluştur", "Make it here")
        if panel.runModal() == .OK, let url = panel.url { parent = url.path }
    }

    func suggestedName(_ folder: String) -> String {
        let lower = folder.lowercased().replacingOccurrences(of: " ", with: "_")
        return String(lower.filter { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "_" || $0 == "-" })
    }

    func add() {
        working = true
        error = ""
        let chosen = name
        model.addProject(name: chosen, path: kind == "new" ? "" : path, parent: kind == "new" ? parent : nil,
                         prio: prio, reports: reports, emulator: emulator,
                         simulator: simulator, ports: ports, note: note) { ok, out in
            working = false
            if ok {
                onAdded(chosen)
                isPresented = false
            } else {
                error = out
            }
        }
    }
}
