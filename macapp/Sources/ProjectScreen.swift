// Flarmony.app — ProjectScreen (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Projeler

struct ProjectScreen: View {
    @ObservedObject var model: Model

    var body: some View {
        if let name = model.selectedProject, let p = model.projects.first(where: { $0.name == name }) {
            ProjectDetail(model: model, project: p)
                .id(p.name)
        } else {
            VStack(spacing: 10) {
                Spacer()
                Image(systemName: "folder")
                    .font(.system(size: 34))
                    .foregroundColor(.secondary)
                Text(L("Soldaki listeden bir proje seç.", "Pick a project from the list on the left."))
                    .foregroundColor(.secondary)
                Button {
                    model.showAddProject = true
                } label: {
                    Label(L("Proje ekle", "Add a project"), systemImage: "plus")
                }
                Spacer()
            }
            .frame(maxWidth: .infinity)
        }
    }
}

struct ProjectDetail: View {
    @ObservedObject var model: Model
    let project: ProjectItem
    @State private var confirmStop = false
    @State private var confirmRemove = false
    @State private var pendingMode = ""
    @State private var askMode = false
    @State private var flags = ""
    @State private var flagsLoaded = false
    @State private var showMessages = false
    @State private var gateCmd = ""
    @State private var gateLoaded = false
    @State private var revertTask: TaskCost? = nil
    @State private var workTab = -1
    @State private var doneLimit = 80          // 3.0.43 (every task within two clicks): 80 at a time, then more
    @State private var older: [TaskCost] = []  // tasks that ended over 30 days ago, loaded on request (tasks --older)
    @State private var olderLoaded = false
    @State private var olderReasons: [String: String] = [:]

    /// The page's tab (3.0.31, the owner: one long page read like a web page): kept when another project is opened.
    @AppStorage("projectSection") private var section = "general"

    var body: some View {
        let st = model.snap.state(project.name)
        let mode = model.snap.mode(project.name)
        VStack(alignment: .leading, spacing: 0) {
            header(st)
            sectionPicker
            Divider()
            Group {
                switch section {
                case "work": workPage
                case "asks": asksPage
                case "reviewer": reviewerPage
                case "settings": settingsPage
                default: generalPage(st, mode)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(Theme.page)
        .sheet(isPresented: $showMessages) {
            MessagesSheet(model: model, project: project.name)
        }
        .confirmationDialog(L("Çalışma biçimi \"\(modeName(pendingMode))\" olsun mu?", "Set how it runs to \"\(modeName(pendingMode))\"?"), isPresented: $askMode) {
            Button(L("Değiştir", "Change")) { model.setMode(project.name, pendingMode) }
            Button(L("Vazgeç", "Cancel"), role: .cancel) {}
        } message: {
            Text(modeChangeWarning(from: mode, to: pendingMode))
        }
        .confirmationDialog(L("\(project.name) çalışması durdurulsun mu?", "Stop the run of \(project.name)?"), isPresented: $confirmStop) {
            Button(L("Durdur", "Stop"), role: .destructive) { model.stopRun(project.name) }
            Button(L("Vazgeç", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("Süren görev yarım kalır; reviewer bir sonraki turunda yeniden planlar.", "The running task is left unfinished; the reviewer plans it again in its next run."))
        }
        .alert(L("\(project.name) Flarmony'den kaldırılsın mı?", "Remove \(project.name) from Flarmony?"), isPresented: $confirmRemove) {
            Button(L("Kaldır", "Remove"), role: .destructive) { model.removeProject(project.name) }
            Button(L("Vazgeç", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("Yalnız Flarmony'nin proje listesinden çıkar; proje klasörüne ve kurulum dosyalarına dokunulmaz.", "It only leaves Flarmony's project list; the project folder and the setup files are not touched."))
        }
        .confirmationDialog(L("\(revertTask?.task ?? "") geri alınsın mı?\n\(revertName)", "Revert \(revertTask?.task ?? "")?\n\(revertName)"), isPresented: Binding(get: { revertTask != nil }, set: { if !$0 { revertTask = nil } })) {
            Button(L("Reviewer'dan geri almasını iste", "Ask the reviewer to revert it")) {
                if let t = revertTask { model.revert(project.name, t.task) }
                revertTask = nil
            }
            Button(L("Vazgeç", "Cancel"), role: .cancel) { revertTask = nil }
        } message: {
            Text(L("Reviewer, bu görevin commit'lerini (\(revertTask?.from ?? "")..\(revertTask?.to ?? "")) git revert ile geri alan bir görev yazar; geçmiş silinmez. Sonra gelen bir iş bunlara dayanıyorsa önce sana sorar.", "The reviewer writes a task that reverts this task's commits (\(revertTask?.from ?? "")..\(revertTask?.to ?? "")) with git revert; history is not deleted. If later work depends on them, it asks you first."))
        }
        .onAppear { loadFlags(); loadGate(); model.loadWork(project.name) }
        .onChange(of: project.name) { _ in loadFlags(); loadGate(); model.loadWork(project.name) }
    }

    // MARK: the page's header and tabs

    func header(_ st: ProjectState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Circle()
                    .fill(model.quotaColor(project.name))
                    .frame(width: 12, height: 12)
                Text(project.name)
                    .font(.title2.weight(.bold))
                StatusBadge(title: st.title, icon: st.icon, tone: st.tone)
                Spacer()
                Button {
                    showMessages = true
                } label: {
                    Label(L("Reviewer'a yaz", "Write to the reviewer"), systemImage: "bubble.left")
                }
            }
            // never fixedSize here (3.0.58, the owner: letswork's page slid up): the window measures its smallest size at a
            // near-zero width, a vertically fixed sentence then asks one line per letter, and the whole window content
            // is centred in a window too short for it, the top under the title bar. At most three lines, it wraps.
            Text(st.detail)
                .foregroundColor(.secondary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
            PrimaryActions(model: model, project: project, state: st, confirmStop: $confirmStop)
        }
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 12)
    }

    var projectAsks: [AskItem] { model.asks.filter { $0.project == project.name } }

    var sectionPicker: some View {
        let open = projectAsks.filter { $0.state == "open" && !$0.held }.count
        let queued = (model.work[project.name] ?? WorkInfo()).queued.count
        return Picker(L("Bölüm", "Section"), selection: $section) {
            Text(L("Genel", "General")).tag("general")
            Text(queued > 0 ? L("İşler (\(queued))", "Work (\(queued))") : L("İşler", "Work")).tag("work")
            Text(open > 0 ? L("Sorular (\(open))", "Questions (\(open))") : L("Sorular", "Questions")).tag("asks")
            Text(L("Reviewer ve testler", "Reviewer and tests")).tag("reviewer")
            Text(L("Ayarlar", "Settings")).tag("settings")
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .padding(.horizontal, 22)
        .padding(.bottom, 12)
    }

    func titled(_ title: String, info: String? = nil) -> some View {
        HStack(spacing: 4) {
            Text(title)
            if let i = info { InfoButton(title: title, text: i) }
        }
    }

    func generalPage(_ st: ProjectState, _ mode: String) -> some View {
        ColumnsPage {
            Panel(L("Çalışma biçimi", "How it runs"), info: modeInfo) {
                LabeledContent(L("Nasıl çalışsın", "How it runs")) {
                    Picker(L("Nasıl çalışsın", "How it runs"), selection: Binding(get: { mode }, set: { requestMode($0, from: mode, state: st) })) {
                        Text(L("Arka planda", "In the background")).tag("headless")
                        Text(L("Terminal'de", "In Terminal")).tag("interactive")
                        Text(L("Kapalı", "Off")).tag("off")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                Text(modeExplanation(mode, agent: model.snap.projSet[project.name]?.agent ?? "claude"))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if mode == "headless" {
                    headlessRows
                } else if mode == "interactive" {
                    interactiveRows
                }
            }
            Panel(L("Kullanım", "Usage")) {
                usageRows
            }
        } right: {
            Panel(L("Son görev raporu", "Last task report")) {
                reportRows
            }
        }
    }

    var workPage: some View {
        ScrollView {
            Panel(L("İşler", "Work"), info: workInfo) {
                workRows
            }
            .padding(22)
        }
    }

    /// This project's questions on its own page (3.0.31): the open ones, the ones that come later, the answered.
    var asksPage: some View {
        let list = projectAsks
        let open = list.filter { $0.state == "open" && !$0.held }
        let held = list.filter { $0.held }
        let replied = list.filter { $0.state == "replied" }
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if open.isEmpty {
                    Text(L("\(project.name) projesinde açık soru yok.", "No open question in \(project.name)."))
                        .foregroundColor(.secondary)
                }
                ForEach(open) { a in AskCard(model: model, ask: a) }
                if !held.isEmpty {
                    Text(L("Sonra gelecek (\(held.count)): soru saatini bekliyor; istersen şimdi cevaplayabilirsin", "Coming later (\(held.count)): waiting for the question time; you can answer them now if you like"))
                        .font(.headline)
                        .padding(.top, 6)
                    ForEach(held) { a in HeldAskRow(model: model, ask: a) }
                }
                if !replied.isEmpty {
                    Text(L("Cevapladıkların, reviewer'ın işlemesini bekliyor (\(replied.count))", "Answered by you, waiting for the reviewer (\(replied.count))"))
                        .font(.headline)
                        .padding(.top, 6)
                    ForEach(replied) { a in AskCard(model: model, ask: a) }
                }
            }
            .padding(22)
        }
    }

    var reviewerPage: some View {
        ColumnsPage {
            Panel("Reviewer", info: reviewerInfo) {
                reviewerRows
            }
        } right: {
            Panel(L("Testler", "Tests"), info: gateInfo) {
                gateRows
            }
        }
    }

    var settingsPage: some View {
        ColumnsPage {
            Panel(L("Yapay zekâ araçları", "AI tools"), info: motorsInfo) {
                ProjectRoleRows(model: model, project: project.name)
            }
            Panel(L("Denetim", "Audit"), info: spotCheckInfo) {
                ProjectAuditorRows(model: model, project: project.name)
            }
            Panel(L("Sınırlar", "Limits"), info: limitsInfo) {
                limitRows
            }
            Panel(L("Codex puanı", "Codex score"), info: projAppraiseInfo) {
                ProjectAppraiseRows(model: model, project: project.name)
            }
        } right: {
            Panel(L("Kayıt", "Record")) {
                LabeledContent {
                    Text(project.prio == "1" ? L("1 · öncelikli", "1 · priority") : (project.prio == "3" ? L("3 · düşük", "3 · low") : L("\(project.prio) · normal", L("\(project.prio) · normal", "\(project.prio) · normal"))))
                } label: {
                    titled(L("Öncelik", "Priority"), info: prioInfo)
                }
                LabeledContent(L("Klasör", "Folder"), value: project.path)
                LabeledContent(L("Rapor klasörü", "Reports folder"), value: project.reports)
                LabeledContent(L("Emülatör / simülatör", "Emulator / simulator"), value: "\(dash(project.emulator)) / \(dash(project.simulator))")
                LabeledContent(L("Portlar", "Ports"), value: dash(project.ports))
                LabeledContent(L("Not", "Note"), value: dash(project.note))
                Button(L("Klasörü aç", "Open the folder")) { model.reveal(project.path) }
            }
            Panel(L("Kurulum dosyaları", "Setup files")) {
                Text(L("~/flarmony/rollout/\(project.name)/ altında: CLAUDE.md bölümü ve katılım prompt'u. Reviewer'ın prompt'u orada değil: bu Mac'te çalışan reviewer onu her turda şablondan yazar.", "Under ~/flarmony/rollout/\(project.name)/: the CLAUDE.md section and the join prompt. The reviewer's prompt is not there: the reviewer on this Mac writes it from the template in every run."))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                FlowLayout(spacing: 8) {
                    Button(L("CLAUDE.md bölümünü kopyala", "Copy the CLAUDE.md section")) { model.copyProjectFile(project.name, "CLAUDE_section.md") }
                    Button(L("Katılım prompt'unu kopyala", "Copy the join prompt")) { model.copyProjectFile(project.name, "prompt_join.md") }
                    Button(L("Dosyaları yeniden üret", "Make the files again")) { model.regenerateFiles(project.name) }
                    Button(L("Klasörde göster", "Show in the folder")) { model.reveal(model.filesDir(project.name)) }
                }
            }
        } below: {
            Button(L("Projeyi Flarmony'den kaldır…", "Remove the project from Flarmony…"), role: .destructive) { confirmRemove = true }
        }
    }

    private var limitsInfo: String {
        L("Günlük sınır: bu proje bir günde en çok bu kadar görev başlatır. Çalışma saatleri: görevler yalnız bu saatler arasında başlar (başlamış görev bitene kadar sürer). Deneme modu: görevler başlamaz; Flarmony yalnız hangi görevin başlayacağını kaydeder (yeni bir projeyi denemek için).", "Daily limit: the project starts at most this many tasks a day. Working hours: tasks start only between these hours (a started task runs to its end). Trial mode: tasks do not start; Flarmony only records which task would start (to try a new project).")
    }

    private var reviewerInfo: String {
        L("Reviewer her saat (gece iki saatte bir) bu projeye bakar. Boş tur: yapacak iş yokken hemen biten tur; neredeyse hiç limit harcamaz. Reviewer'lar Claude'un bulutunda çalıştığı için harcadıkları token bu Mac'te görünmez: burada tur sayısı ve süre var, limitten payları en fazla Claude limitleri kartındaki \"Diğer\" kadardır.\n\nKabul: reviewer'ın kabul ettiği ve geri çevirdiği görevler (geri çevrilen: eksik kaldı, testi geçmedi ya da düzeltme istendi). Oran ne kadar işin tuttuğunu gösterir.\n\nSorular: bu projeden gelen sorular, senin cevapların, 24 saat sonra varsayılanla cevaplananlar ve ortalama bekleme.", "The reviewer looks at this project every hour (every two hours at night). Empty run: a run that ends at once because there is nothing to do; it spends almost no limit. Reviewers run in Claude's cloud, so their tokens do not show on this Mac: here are the run counts and times, and their share of the limit is at most \"Other\" on the Claude limits card.\n\nAccepted: the tasks the reviewer accepted and turned back (turned back: incomplete, failed its tests or a fix was asked for). The rate shows how much of the work held.\n\nQuestions: the questions from this project, your answers, the ones answered with the default after 24 hours and the average wait.")
    }

    @ViewBuilder var reviewerRows: some View {
        let r = model.stats.reviewers[project.name] ?? ReviewerStats()
        let o = model.stats.outcomes[project.name] ?? OutcomeStats()
        let a = model.stats.asks[project.name] ?? AskFlow()
        LabeledContent(L("Son 24 saat", "Last 24 hours")) {
            Text(L("\(r.runs24) tur · \(r.empty24) boş · \(fmtDur(r.min24 * 60))", "\(r.runs24) runs · \(r.empty24) empty · \(fmtDur(r.min24 * 60))"))
        }
        LabeledContent(L("Son 7 gün", "Last 7 days")) {
            Text(L("\(r.runs7) tur · \(r.empty7) boş · \(fmtDur(r.min7 * 60))", "\(r.runs7) runs · \(r.empty7) empty · \(fmtDur(r.min7 * 60))"))
        }
        LabeledContent(L("Kabul (7 gün)", "Accepted (7 days)")) {
            if o.accepted + o.rejected == 0 {
                Text(o.done7 > 0 ? L("\(o.done7) görev bitti; reviewer henüz bir karar bildirmedi", "\(o.done7) tasks done; the reviewer has not given a decision yet") : L("Henüz görev yok", "No task yet"))
                    .foregroundColor(.secondary)
            } else {
                Text(L("\(o.done7) bitti · \(o.accepted) kabul · \(o.rejected) geri", "\(o.done7) done · \(o.accepted) accepted · \(o.rejected) back") + (o.rate.map { L(" (%\($0) kabul)", " (\($0)% accepted)") } ?? ""))
                    .foregroundColor(o.rejected > o.accepted ? .orange : .primary)
            }
        }
        LabeledContent(L("Sorular (7 gün)", "Questions (7 days)")) {
            Text(askFlowText(a))
        }
    }

    private var revertName: String {
        guard let t = revertTask else { return "" }
        let txt = model.work[project.name]?.done[t.task]
        let n = taskName(brief: txt?.brief ?? "", title: txt?.title ?? "", id: t.task)
        return n == t.task ? "" : (n.count > 90 ? String(n.prefix(89)) + "…" : n)
    }

    private var workInfo: String {
        L("Sıradaki: sırada bekleyen görevler, en üstteki önce çalışır. Biten: son 30 günde bitenler (8 günden eskilerin maliyeti yazılmaz).\n\nGörevin numarasına (ör. FU20) tıkla: ne olduğu tek cümleyle görünür; dışına tıklayınca kapanır. Ayrıntı için \"Raporu aç\". Özeti olmayan eski görevlerde İngilizce başlık görünür.\n\nGeri al: o görevin commit'lerini git revert ile geri alan bir görev yazdırır; geçmiş silinmez.", "Next: the tasks waiting in the queue; the top one runs first. Done: the ones done in the last 30 days (no cost for those over 8 days old).\n\nClick a task's number (e.g. FU20): what it is shows in one sentence; click outside to close it. For details, \"Open the report\". Older tasks without a summary show their English title.\n\nRevert: has a task written that reverts that task's commits with git revert; history is not deleted.")
    }

    @ViewBuilder var limitRows: some View {
        let ps = model.snap.projSet[project.name] ?? ProjSet()
        PickerRow(L("Günlük görev sınırı", "Daily task limit"), selection: Binding(get: { ps.cap ?? 0 }, set: { model.setCap(project.name, $0 == 0 ? nil : $0) })) {
            Text(L("Sınır yok", "No limit")).tag(0)
            ForEach([1, 2, 3, 5, 8, 12, 20], id: \.self) { n in Text(L("Günde \(n)", "\(n) a day")).tag(n) }
        }
        Toggle(L("Yalnız belli saatlerde başlasın", "Start only at certain hours"), isOn: Binding(get: { !ps.hours.isEmpty },
                                                               set: { $0 ? model.setHours(project.name, 9, 18) : model.setHours(project.name, nil, nil) }))
        if !ps.hours.isEmpty {
            HStack {
                Spacer()
                Picker(L("Başlangıç", "Start"), selection: Binding(get: { ps.hoursFrom ?? 9 }, set: { model.setHours(project.name, $0, ps.hoursTo ?? 18) })) {
                    ForEach(0..<24, id: \.self) { h in Text(String(format: "%02d:00", h)).tag(h) }
                }
                Picker(L("Bitiş", "End"), selection: Binding(get: { ps.hoursTo ?? 18 }, set: { model.setHours(project.name, ps.hoursFrom ?? 9, $0) })) {
                    ForEach(1..<25, id: \.self) { h in Text(String(format: "%02d:00", h)).tag(h) }
                }
            }
        }
        Toggle(L("Deneme modu (görev başlatma, yalnız kaydet)", "Trial mode (do not start tasks, only record)"), isOn: Binding(get: { ps.dryRun }, set: { model.setDryRun(project.name, $0) }))
    }

    @ViewBuilder var workRows: some View {
        let w = model.work[project.name] ?? WorkInfo()
        let all = Array((older + (model.tasks[project.name] ?? [])).reversed())   // newest first
        let done = Array(all.prefix(doneLimit))
        let tab = workTab >= 0 ? workTab : (w.queued.isEmpty ? 1 : 0)
        Picker(L("Göster", "Show"), selection: Binding(get: { tab }, set: { workTab = $0 })) {
            Text(L("Sıradaki (\(w.queued.count))", "Next (\(w.queued.count))")).tag(0)
            Text(L("Biten (\(all.count))", "Done (\(all.count))")).tag(1)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        if tab == 0 {
            if w.queued.isEmpty {
                Text(model.snap.mode(project.name) == "off" ? L("Proje kapalı; sırada görev yok.", "The project is off; no task queued.") : L("Sırada görev yok. Reviewer bir sonraki turunda backlog'dan yazar.", "No task queued. The reviewer writes one from the backlog in its next run."))
                    .foregroundColor(.secondary)
            } else {
                ForEach(w.queued) { item in
                    queuedRow(item, w)
                }
            }
        } else {
            taskRows(done, texts: w.done.merging(olderReasons.mapValues { TaskText(title: "", brief: "", goal: "", result: "", reason: $0) }) { a, _ in a })
            if all.count > doneLimit {
                Button(L("Daha eski \(min(80, all.count - doneLimit)) görevi göster", "Show \(min(80, all.count - doneLimit)) older tasks")) { doneLimit += 80 }
                    .buttonStyle(.borderless)
            } else if !olderLoaded {
                Button(L("30 günden eski görevleri de göster", "Show tasks older than 30 days too")) {
                    let name = project.name
                    model.loadOlderTasks(name) { t, r in older = t; olderReasons = r; olderLoaded = true; doneLimit = max(doneLimit, all.count) + 80 }
                }
                .buttonStyle(.borderless)
            }
        }
    }

    /// Rows before the queue proper (the running task, next_prompt.md) are not in the queue's files: positions start after them.
    func firstMovable(_ w: WorkInfo) -> Int { w.queued.filter { $0.state == "running" || $0.state == "next" }.count }

    /// A queued task: its menu moves it; it can also be dragged onto another queued task to take that place.
    func queuedRow(_ item: WorkItem, _ w: WorkInfo) -> some View {
        let movable = item.state != "running" && item.state != "next"
        let offset = firstMovable(w)
        let name = project.name
        return QueuedTaskRow(item: item, canMove: movable,
                             move: { pos in model.moveTask(name, item.id, to: pos - offset) },
                             count: w.queued.count)
            .onDrag { NSItemProvider(object: item.id as NSString) }
            .onDrop(of: [UTType.text], isTargeted: nil) { providers in
                dropped(providers, on: item, movable: movable, at: item.order - offset)
            }
    }

    func dropped(_ providers: [NSItemProvider], on item: WorkItem, movable: Bool, at position: Int) -> Bool {
        guard movable, let pr = providers.first else { return false }
        let name = project.name
        let m = model
        _ = pr.loadObject(ofClass: NSString.self) { obj, _ in
            guard let id = obj as? String, id != item.id else { return }
            DispatchQueue.main.async { m.moveTask(name, id, to: position) }
        }
        return true
    }

    @ViewBuilder func taskRows(_ list: [TaskCost], texts: [String: TaskText]) -> some View {
        if list.isEmpty {
            Text(L("Son 30 günde biten görev yok.", "No task done in the last 30 days."))
                .foregroundColor(.secondary)
        } else {
            let total = list.filter { $0.method != "old" }.reduce(0.0) { $0 + $1.usd }
            ForEach(list) { t in
                DoneTaskRow(model: model, project: project, task: t, text: texts[t.task]) { revertTask = t }
            }
            HStack(spacing: 4) {
                let costed = list.filter { $0.method != "old" }.count
                Text(L("Son \(costed) görev: ", "Last \(costed) tasks: ") + [weekShareText(total, model.quota), apiText(total)].compactMap { $0 }.joined(separator: " · ") + L(". Para ödenmedi; limitinden düştü.", ". No money was paid; it came out of your limit."))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                InfoButton(title: L("API karşılığı", "API equivalent"), text: apiValueInfo)
            }
        }
    }

    @ViewBuilder var gateRows: some View {
        let g = model.snap.gates[project.name] ?? GateInfo()
        HStack {
            TextField(L("Her görevden sonra çalışacak komut (ör. flutter test)", "Command to run after every task (e.g. flutter test)"), text: $gateCmd)
                .font(.system(.body, design: .monospaced))
            Button(L("Kaydet", "Save")) { model.setGate(project.name, gateCmd) }
                .disabled(!gateLoaded)
        }
        if !g.command.isEmpty {
            LabeledContent(L("Son sonuç", "Last result")) {
                Text(gateLine(g))
                    .foregroundColor(g.result == "fail" ? .red : .secondary)
            }
        }
    }

    func gateLine(_ g: GateInfo) -> String {
        let t = g.task.isEmpty ? "" : g.task + ": "
        switch g.result {
        case "pass": return t + L("geçti", "passed")
        case "fail": return t + L("geçmedi, sıra reviewer'ı bekliyor", "failed, the queue waits for the reviewer")
        case "running": return t + L("çalışıyor", "running")
        case "due": return t + L("sırada", "queued")
        case "broken": return t + L("komut çalıştırılamadı (bulunamadı), sıra beklemedi", "the command could not run (not found), the queue did not wait")
        case "timeout": return t + L("20 dakikada bitmedi, durduruldu", "did not end in 20 minutes, stopped")
        default: return L("henüz çalışmadı", "not run yet")
        }
    }

    func loadGate() {
        gateLoaded = false
        model.loadGate(project.name) { text in
            gateCmd = text
            gateLoaded = true
        }
    }

    func dash(_ s: String) -> String { s.isEmpty || s == "-" ? "–" : s }

    /// A change that ends something running asks first; the rest happens at once.
    func requestMode(_ new: String, from old: String, state: ProjectState) {
        guard new != old else { return }
        let busy = state.code == "working" || state.code == "starting" || (model.snap.sessions[project.name]?.running ?? false)
        if busy {
            pendingMode = new
            askMode = true
        } else {
            model.setMode(project.name, new)
        }
    }

    func modeChangeWarning(from old: String, to new: String) -> String {
        if old == "interactive" { return L("Terminal'deki oturum ilk boş anında kapanır. Süren görev biter, yarıda kesilmez.", "The session in Terminal closes at its first idle moment. The running task ends; it is not cut off.") }
        if new == "off" { return L("Yeni görev başlamaz. Süren görev biter, yarıda kesilmez.", "No new task starts. The running task ends; it is not cut off.") }
        return L("Süren görev biter, yarıda kesilmez; sonraki görevler yeni biçimle başlar.", "The running task ends, it is not cut off; the next tasks start the new way.")
    }

    @ViewBuilder var headlessRows: some View {
        let run = model.snap.runs[project.name] ?? RunInfo()
        LabeledContent(L("Son çalışma", "Last run")) {
            Text(runLine(run))
                .foregroundColor(run.state == "ended" && run.detail != "rc=0" ? .orange : .secondary)
        }
        HStack {
            Button(L("Şimdi başlat", "Start now")) { model.runNow(project.name) }
                .disabled(run.state == "running")
            Button(L("Durdur…", "Stop…")) { confirmStop = true }
                .disabled(run.state != "running")
            Button(L("Çalışma kaydını aç", "Open the run log")) { model.openLog(run.log) }
                .disabled(run.log.isEmpty)
        }
        DisclosureGroup(L("Gelişmiş: Claude komut seçenekleri", "Advanced: Claude command options")) {
            HStack {
                TextField(L("Claude komut seçenekleri", "Claude command options"), text: $flags)
                    .font(.system(.body, design: .monospaced))
                Button(L("Kaydet", "Save")) { model.saveArgs(project.name, flags) }
                    .disabled(!flagsLoaded)
            }
            Text(L("Her arka plan çalışmasında claude -p'ye eklenir. Varsayılan: --permission-mode auto --permission-prompts none", "Added to claude -p in every background run. Default: --permission-mode auto --permission-prompts none"))
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    @ViewBuilder var interactiveRows: some View {
        let sess = model.snap.sessions[project.name] ?? SessionInfo()
        LabeledContent(L("Terminal oturumu", "Terminal session")) {
            Text(sessionLine(sess))
                .foregroundColor(.secondary)
        }
        HStack {
            Button(L("Oturumu başlat", "Start the session")) { model.startExecutor(project) }
            Button(L("Oturumu yenile", "Restart the session")) { model.restartSession(project.name) }
                .disabled(!sess.running || !sess.pending.isEmpty)
                .help(L("İlk boş anında oturumu kapatır; aynı pencerede boş bağlamla yenisi açılır.", "Closes the session at its first idle moment; a new one with an empty context opens in the same window."))
        }
    }

    /// The project's tokens and its part of Claude's limits: the one place per project.
    @ViewBuilder var usageRows: some View {
        let u = model.usage[project.name] ?? UsageInfo()
        LabeledContent("Token", value: L("bugün \(fmtTok(u.today?.total ?? 0)) · 7 gün \(fmtTok(u.weekTotal))", "today \(fmtTok(u.today?.total ?? 0)) · 7 days \(fmtTok(u.weekTotal))"))
        LabeledContent {
            Text(quotaCardText(model.quota, project.name).map { $0.replacingOccurrences(of: "Limit: ", with: "") } ?? L("bu pencerede kullanım yok", "no use in this window"))
        } label: {
            HStack(spacing: 4) {
                Text(L("Claude limitinden payı", "Its share of the Claude limit"))
                InfoButton(title: L("Claude limitinden payı", "Its share of the Claude limit"), text: model.quotaInfoText)
            }
        }
        if let c = u.context, let at = u.contextAt {
            LabeledContent(L("Son oturumun bağlamı", "Last session's context"), value: L("\(fmtTok(c)) · \(fmtDur(nowEpoch() - at)) önce", "\(fmtTok(c)) · \(fmtDur(nowEpoch() - at)) ago"))
        }
        let sh = model.snap.shares[project.name] ?? ShareInfo()
        LabeledContent {
            Picker(L("Haftalık pay sınırı", "Weekly share limit"), selection: Binding(get: { sh.target ?? 0 }, set: { model.setShare(project.name, $0 == 0 ? nil : $0) })) {
                ForEach([0, 10, 20, 30, 40, 50], id: \.self) { n in
                    Text(n == 0 ? L("Sınır yok", "No limit") : L("En fazla %\(n)", "At most \(n)%")).tag(n)
                }
            }
            .labelsHidden()
            .fixedSize()
        } label: {
            HStack(spacing: 4) {
                Text(L("Haftalık pay sınırı", "Weekly share limit"))
                InfoButton(title: L("Haftalık pay sınırı", "Weekly share limit"), text: shareInfo)
            }
        }
    }

    @ViewBuilder var reportRows: some View {
        if let p = model.progress[project.name], !p.file.isEmpty, p.file != "-" {
            VStack(alignment: .leading, spacing: 4) {
                Text(p.title)
                    .bold()
                Text(L("\(reportStatus(p, model.snap.state(project.name))) · \(fmtDur(p.age)) önce · \(p.file)", "\(reportStatus(p, model.snap.state(project.name))) · \(fmtDur(p.age)) ago · \(p.file)"))
                    .font(.caption)
                    .foregroundColor(.secondary)
                ForEach(Array(p.lines.enumerated()), id: \.offset) { item in
                    Text(item.element)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
            Button(L("Raporu aç", "Open the report")) { model.openReport(project.name) }
        } else {
            Text(L("Henüz görev raporu yok.", "No task report yet."))
                .foregroundColor(.secondary)
        }
    }

    func runLine(_ r: RunInfo) -> String {
        switch r.state {
        case "running": return L("sürüyor · \(fmtDur(r.age))", "running · \(fmtDur(r.age))")
        case "ended": return L("\(fmtDur(r.age)) önce \(runResult(r.detail))", "\(runResult(r.detail)) \(fmtDur(r.age)) ago")
        default: return L("henüz yok; hazır bir görev olunca 2 dakika içinde başlar", "none yet; it starts within 2 minutes once a task is ready")
        }
    }

    func sessionLine(_ s: SessionInfo) -> String {
        if !s.running { return L("açık değil", "not open") }
        var t = L("açık · \(fmtDur(s.age))", "open · \(fmtDur(s.age))")
        if s.pending == "restart" { t += L(" · ilk boş anında yenilenecek", " · restarts at its first idle moment") }
        if s.pending == "stop" { t += L(" · ilk boş anında kapanacak", " · closes at its first idle moment") }
        if !s.ours { t += L(" · eski yolla açılmış: yenileyince yeni pencere açılır", " · opened the old way: restarting opens a new window") }
        return t
    }

    func loadFlags() {
        flagsLoaded = false
        model.loadArgs(project.name) { text in
            flags = text
            flagsLoaded = true
        }
    }
}
