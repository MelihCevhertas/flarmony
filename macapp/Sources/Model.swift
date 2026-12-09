// Flarmony.app — Model (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI

// MARK: - Model

/// A question that wants the owner, shown over the open page (3.0.63). With a qid: one high-risk question; urgent without a
/// qid: `count` new high-risk ones; not urgent: the morning reminder of the open questions.
struct AskNotice: Equatable {
    var project = ""
    var qid = ""
    var urgent = false
    var count = 0

    /// The open high-risk questions (what the app has now seen) and the notice for those it had not seen; nil when none
    /// is new. The drill's questions are its own: it answers them itself within minutes (no window at 03:00 for a drill).
    static func newUrgent(_ asks: [AskItem], seen: Set<String>) -> (open: [String], notice: AskNotice?) {
        let open = asks.filter { $0.state == "open" && !$0.held && $0.risk == "high" && $0.project != "drill" }
        let new = open.filter { !seen.contains($0.id) }
        guard let first = new.first else { return (open.map { $0.id }, nil) }
        let n = new.count == 1 ? AskNotice(project: first.project, qid: first.qid, urgent: true, count: 1)
                               : AskNotice(urgent: true, count: new.count)
        return (open.map { $0.id }, n)
    }

    /// Still worth showing: its question is open (answered elsewhere: it goes), or for the others any such question is.
    func stillOpen(_ asks: [AskItem]) -> Bool {
        if !qid.isEmpty { return asks.contains { $0.project == project && $0.qid == qid && $0.state == "open" } }
        if urgent { return asks.contains { $0.state == "open" && !$0.held && $0.risk == "high" } }
        return asks.contains { $0.state == "open" }
    }
}

final class Model: ObservableObject {
    @Published var snap = Snapshot()
    @Published var projects: [ProjectItem] = []
    @Published var progress: [String: ProgressInfo] = [:]
    @Published var events: [EventItem] = []
    @Published var asks: [AskItem] = []
    @Published var usage: [String: UsageInfo] = [:]
    @Published var quota = QuotaInfo()
    @Published var tasks: [String: [TaskCost]] = [:]
    @Published var lessons: [Lesson] = []
    @Published var stats = StatsInfo()
    @Published var score = ScoreInfo()
    @Published var work: [String: WorkInfo] = [:]
    @Published var message = ""
    @Published var messageError = false
    /// 0 Genel bakış, 4 Zaman çizgisi, 1 Projeler, 2 Sorular, 3 Olaylar, 5 Ayarlar (3.0.31). Only the owner changes it
    /// (3.0.63): a question that comes in never turns the page, it shows `askNotice` over the page.
    @Published var tab = 0 {
        didSet { if tab == 2 { askNotice = nil } }
    }
    /// A question waiting for the owner, shown over whatever page is open until the owner goes to it or closes it (3.0.63).
    @Published var askNotice: AskNotice? = nil
    @Published var selectedProject: String? = nil
    @Published var showAddProject = false
    @Published var showGuide = false
    /// system | light | dark (this Mac only)
    @Published var appearance: String = UserDefaults.standard.string(forKey: "appearance") ?? "system"
    @Published var timeline = TimelineData()
    @Published var timelineHours = 12
    /// What the timeline's legend hides (3.0.94): stored on this Mac only.
    @Published var timelineFilter = TimelineFilter(hidden: Set(UserDefaults.standard.stringArray(forKey: "timelineHidden") ?? []))
    /// the owner's order of the project cards (drag a card's handle, or its menu); stored on this Mac only.
    @Published var order: [String] = UserDefaults.standard.stringArray(forKey: "projectOrder")
        ?? UserDefaults(suiteName: "local.melihcevhertas.ccsched")?.stringArray(forKey: "projectOrder") ?? []
    /// Set by the AppDelegate: makes the window seen for a question (the morning one, a high-risk one) without moving
    /// its page or taking the keyboard (3.0.63).
    var onMorning: (() -> Void)?

    private var timers: [Timer] = []
    private var busy = false
    private var pending = false
    private var usageBusy = false
    private var quotaBusy = false
    private var timelineBusy = false
    /// What the last refresh read, command by command: a part that did not change is not published again (3.0.31:
    /// every 15 seconds all five parts were set, and every screen was drawn again even when nothing had changed).
    private var lastRaw: [String: String] = [:]

    init() {
        Lang.useCached()   // the owner's language from the last start, for the first frame (3.0.71)
        refresh()
        refreshUsage()
        let t = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.refresh() }
        let u = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.refreshUsage() }
        for timer in [t, u] { RunLoop.main.add(timer, forMode: .common) }
        timers = [t, u]
    }

    var openAskCount: Int { asks.filter { $0.state == "open" }.count }

    /// Projects in the owner's order; a project the owner has not placed yet keeps its place from projects.conf, after the placed ones.
    static func ordered(_ items: [ProjectItem], by order: [String]) -> [ProjectItem] {
        let rank = Dictionary(order.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
        return items.enumerated().sorted { a, b in
            let ra = rank[a.element.name] ?? (order.count + a.offset)
            let rb = rank[b.element.name] ?? (order.count + b.offset)
            return ra < rb
        }.map { $0.element }
    }

    /// Drag and drop: the dragged card takes the target's place (after it when it came from above).
    func moveProject(_ name: String, onto target: String) {
        var names = projects.map { $0.name }
        guard name != target, let from = names.firstIndex(of: name), let to = names.firstIndex(of: target) else { return }
        names.remove(at: from)
        guard let t = names.firstIndex(of: target) else { return }
        names.insert(name, at: from < to ? t + 1 : t)
        applyOrder(names)
    }

    /// Menu: up (-1), down (+1), to the top (-1000), to the bottom (+1000).
    func moveProject(_ name: String, by delta: Int) {
        var names = projects.map { $0.name }
        guard let i = names.firstIndex(of: name) else { return }
        let j = max(0, min(names.count - 1, i + delta))
        guard i != j else { return }
        names.remove(at: i)
        names.insert(name, at: j)
        applyOrder(names)
    }

    /// The sidebar's project list: drag a project up or down.
    func moveProjects(from source: IndexSet, to destination: Int) {
        var names = projects.map { $0.name }
        names.move(fromOffsets: source, toOffset: destination)
        applyOrder(names)
    }

    func setAppearance(_ a: String) {
        appearance = a
        UserDefaults.standard.set(a, forKey: "appearance")
        Model.applyAppearance(a)
    }

    func setTimelineFilter(_ f: TimelineFilter) {
        timelineFilter = f
        UserDefaults.standard.set(f.hidden.sorted(), forKey: "timelineHidden")
    }

    static func applyAppearance(_ a: String) {
        switch a {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: NSApp.appearance = nil
        }
    }

    private func applyOrder(_ names: [String]) {
        order = names
        UserDefaults.standard.set(names, forKey: "projectOrder")
        projects = Model.ordered(projects, by: names)
    }

    var tokensToday: Int { usage.values.reduce(0) { $0 + ($1.today?.total ?? 0) } }

    /// Tokens per day and Claude's limits, one after the other (both read the same session caches).
    func refreshUsage() {
        if usageBusy { return }
        usageBusy = true
        let sel = selectedProject
        DispatchQueue.global(qos: .utility).async {
            let parsed = UsageInfo.parse(Tool.run(["usage", "--records"]).out)
            let q = QuotaInfo.parse(Tool.run(["quota", "--records"]).out)
            let t = TaskCost.parse(Tool.run(["tasks"]).out)
            let l = Lesson.parse(Tool.run(["lessons", "list", "40"]).out)
            let st = StatsInfo.parse(Tool.run(["stats", "--records"]).out)
            let sc = ScoreInfo.parse(Tool.run(["score", "--records"]).out)
            let w = sel.map { WorkInfo.parse(Tool.run(["work", $0]).out) }
            DispatchQueue.main.async {
                if let sel = sel, let w = w { self.work[sel] = w }
                self.usage = parsed
                self.quota = q
                self.tasks = t
                self.lessons = l
                self.stats = st
                self.score = sc
                self.usageBusy = false
            }
        }
    }

    /// The refresh button: reads Claude's limits now (flarmony allows it at most every 30 seconds).
    func refreshQuota() {
        if quotaBusy { return }
        quotaBusy = true
        DispatchQueue.global(qos: .utility).async {
            let q = QuotaInfo.parse(Tool.run(["quota", "--refresh", "--records"]).out)
            DispatchQueue.main.async {
                self.quota = q
                self.quotaBusy = false
            }
        }
    }

    /// One colour per project on every screen (by name, not by the cards' order).
    func quotaColor(_ project: String) -> Color {
        if project == "_mac" { return Theme.mac }
        if project == "_other" { return Theme.other }
        // no red, orange or green: those mean a problem, the heavy step and "working"
        let palette: [Color] = [
            Color(red: 0.27, green: 0.53, blue: 0.96), Color(red: 0.64, green: 0.42, blue: 0.95),
            Color(red: 0.16, green: 0.73, blue: 0.72), Color(red: 0.93, green: 0.42, blue: 0.70),
            Color(red: 0.74, green: 0.56, blue: 0.38), Color(red: 0.42, green: 0.78, blue: 0.98),
            Color(red: 0.56, green: 0.60, blue: 0.72), Color(red: 0.85, green: 0.78, blue: 0.35),
        ]
        let names = projects.map { $0.name }.sorted()
        guard let i = names.firstIndex(of: project) else { return Color.gray }
        return palette[i % palette.count]
    }

    /// Once a day from ASK_HOUR (local hour) on, while there are open questions: the window is shown with a notice that
    /// leads to Sorular. The page itself does not change (3.0.63, the owner 2 Dec 22:05: "Let a question come; the page
    /// must not change"; a question turned the page while the owner was writing and their text was lost).
    func checkMorning() {
        guard localHour() >= snap.askHour, openAskCount > 0 else { return }
        let today = localDay()
        let key = "lastQuestionsDay"
        if UserDefaults.standard.string(forKey: key) == today { return }
        UserDefaults.standard.set(today, forKey: key)
        if askNotice?.urgent != true { askNotice = AskNotice() }
        onMorning?()
    }

    /// A high-risk question (Flarmony's own ones too: a secret in a commit, protected files) reaches the owner the first
    /// time the app sees it, day or night (the owner, 27 Nov 2026: "stop at once and reach me"): a beep, the window
    /// shown and a notice over the page. Never a page change (3.0.63).
    func checkUrgent() {
        let key = "urgentAsksSeen"
        let seen = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        let r = AskNotice.newUrgent(asks, seen: seen)
        UserDefaults.standard.set(r.open, forKey: key)   // only the open ones: the list stays short
        guard let n = r.notice else { return }
        askNotice = n
        onMorning?()
        NSSound.beep()
    }

    func refresh() {
        if busy {
            pending = true
            return
        }
        busy = true
        DispatchQueue.global(qos: .utility).async {
            // one call (W2, `flarmony snapshot`): brief, the projects, their progress, the events and the questions;
            // a flarmony without it is read the old way, one command at a time
            let all = Tool.run(["snapshot"])
            let secs = all.code == 0 ? Tool.sections(all.out) : nil
            let b: (code: Int32, out: String)
            let rawProjects: String
            var progressOut: [String: String] = [:]
            if let secs = secs, let bs = secs.first(where: { $0.name == "brief" }) {
                b = (Int32(bs.arg) ?? 1, bs.body)
                rawProjects = secs.first(where: { $0.name == "projects" })?.body ?? ""
                for s in secs where s.name == "progress" { progressOut[s.arg] = s.body }
            } else {
                b = Tool.run(["brief"])
                rawProjects = Tool.run(["project", "list"]).out
            }
            var snap = Snapshot()
            if b.code == 0 { snap = Snapshot.parse(b.out) } else { snap.error = b.out }
            let rawMotors = secs?.first(where: { $0.name == "motors" })?.body ?? ""   // M5: a flarmony before it has none
            snap.motors = MotorInfo.parse(rawMotors)
            let projects = ProjectItem.parse(rawProjects)
            var prog: [String: ProgressInfo] = [:]
            var rawProgress = ""
            for p in projects {
                let out = secs != nil ? (progressOut[p.name] ?? "") : Tool.run(["progress", p.name, "10"]).out
                rawProgress += out
                prog[p.name] = ProgressInfo.parse(out)
            }
            let rawEvents = secs?.first(where: { $0.name == "events" })?.body ?? Tool.run(["events", "200"]).out
            var evs: [EventItem] = []
            for (i, f) in Tool.records(rawEvents).enumerated() where f.at(0) == "e" {
                evs.append(EventItem(id: i, time: f.at(1), text: f.at(2)))
            }
            let rawAsks = secs?.first(where: { $0.name == "asks" })?.body ?? Tool.run(["asks", "full"]).out
            let newAsks = AskItem.parse(rawAsks)
            // Only constants cross into the main-queue closure (Swift refuses captured vars there).
            let newSnap = snap
            let newProgress = prog
            let newEvents = Array(evs.reversed())
            let raw = ["brief": b.out + "\(b.code)" + rawMotors, "projects": rawProjects, "progress": rawProgress,
                       "events": rawEvents, "asks": rawAsks]
            DispatchQueue.main.async {
                let changed = { (k: String) -> Bool in self.lastRaw[k] != raw[k] }
                if changed("brief") { newSnap.registerDefaults(); self.snap = newSnap }   // language and zone first (3.0.71)
                if changed("projects") { self.projects = Model.ordered(projects, by: self.order) }
                if changed("progress") { self.progress = newProgress }
                if changed("events") { self.events = newEvents }
                if changed("asks") { self.asks = newAsks }
                if let n = self.askNotice, !n.stillOpen(self.asks) { self.askNotice = nil }   // answered elsewhere
                self.lastRaw = raw
                self.busy = false
                if newSnap.ok { self.checkMorning(); self.checkUrgent() }
                if self.pending {
                    self.pending = false
                    self.refresh()
                }
            }
        }
    }

    /// Runs a flarmony command; the toast says `success` (or the command's error), then everything is read again.
    func act(_ args: [String], success: String? = nil, then: ((Bool, String) -> Void)? = nil) {
        DispatchQueue.global(qos: .userInitiated).async {
            let r = Tool.run(args)
            let out = r.out.trimmingCharacters(in: .whitespacesAndNewlines)
            let ok = r.code == 0
            DispatchQueue.main.async {
                if ok {
                    self.notify(success ?? out)
                } else {
                    let err = out.replacingOccurrences(of: "flarmony: ", with: "")
                    self.notify(err.isEmpty ? L("Komut başarısız oldu.", "The command failed.") : err, error: true)
                }
                then?(ok, r.out)
                self.refresh()
            }
        }
    }

    /// The toast at the bottom: a success goes away by itself after 5 seconds, an error stays until closed.
    func notify(_ text: String, error: Bool = false) {
        withAnimation(.easeOut(duration: 0.2)) {
            message = text
            messageError = error
        }
        if !error && !text.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                if self.message == text { withAnimation(.easeIn(duration: 0.2)) { self.message = "" } }
            }
        }
    }

    func loadTimeline() {
        if timelineBusy { return }
        timelineBusy = true
        let hours = timelineHours
        let lanes = projects.map { $0.name }
        DispatchQueue.global(qos: .utility).async {
            let d = TimelineData.parse(Tool.run(["timeline", "--hours", String(hours)]).out, lanes: lanes)
            DispatchQueue.main.async {
                var colored = d
                colored.items = d.items.map { (item: TLItem) -> TLItem in
                    var x = item
                    let c = self.quotaColor(item.project)
                    switch item.kind {
                    case "T": x.color = item.open || item.status == "done" ? c : c.opacity(0.4)
                    case "L": x.color = Theme.amber
                    case "W": x.color = Color.gray.opacity(0.6)
                    case "M": x.color = item.status == "limit" ? Color.red : Color.orange
                    default: x.color = Color.primary.opacity(0.7)
                    }
                    return x
                }
                self.timeline = colored
                self.timelineBusy = false
            }
        }
    }

    /// What needs the owner: bin/flarmony's list, then the limit warnings, most urgent first.
    var allAttention: [AttentionItem] {
        var items = snap.attention
        let q = quota
        // with the pilot on, Flarmony acts on the limits itself: no "the limit is filling" warning for the owner
        if q.hasNumbers && !snap.pilot.on {
            for (key, code) in [("five_hour", "quota5"), ("seven_day", "quota7")] {
                guard let w = q.windows[key], w.isOpen, w.used >= 80, let r = w.reset else { continue }
                // the owner, 30 Nov ("it resets in 10 minutes, no need to ask"): only when the pace so far fills
                // it before the reset, and not in its last 15 minutes
                guard quotaWorthAsking(used: w.used, reset: r, span: key == "five_hour" ? 18000 : 604800, now: nowEpoch()) else { continue }
                items.append(AttentionItem(severity: w.used >= 90 ? "orange" : "amber", code: code, project: "",
                                           a: pctText(w.used), b: clockText(r)))
            }
        }
        if !q.off && q.failed && ["no-login", "keychain-denied", "format"].contains(q.error) {
            items.append(AttentionItem(severity: "orange", code: "quotaerr", project: "", a: q.error, b: ""))
        }
        return items.enumerated().sorted { x, y in
            x.element.rank != y.element.rank ? x.element.rank < y.element.rank : x.offset < y.offset
        }.map { $0.element }
    }

    /// Under the overview's title.
    var headerLine: String {
        let s = snap
        var parts = [s.now.isEmpty ? "–" : s.now]
        parts.append(L("\(s.working) görev çalışıyor (aynı anda en fazla \(s.maxActive))", "\(s.working) tasks running (at most \(s.maxActive) at a time)"))
        if s.dispatchInstalled { parts.append(L("Mac kontrolü \(fmtDur(s.dispatchAge)) önce baktı", "the Mac check looked \(fmtDur(s.dispatchAge)) ago")) }
        return parts.joined(separator: " · ")
    }

    /// The calm line when nothing needs the owner.
    var calmLine: String {
        let codes = projects.map { snap.state($0.name).code }
        let working = codes.filter { $0 == "working" || $0 == "starting" }.count
        let queued = codes.filter { $0 == "queued" }.count
        if working == 0 && queued == 0 { return L("Şu an çalışan görev yok; reviewer'lar yeni iş verince başlar.", "No task running now; tasks start when the reviewers give new work.") }
        var t = L("Şu an \(working) proje çalışıyor", "\(working) projects running now")
        if queued > 0 { t += L(", \(queued) projede görev sırada", ", tasks queued in \(queued) projects") }
        return t + "."
    }

    var quotaReadLine: String {
        let q = quota
        guard let ok = q.okAt else { return QuotaInfo.errorText(q.error) }
        let ago = L("\(fmtDur(nowEpoch() - ok)) önce okundu", "read \(fmtDur(nowEpoch() - ok)) ago")
        return q.failed ? ago + L(" · son okuma olmadı", " · the last read failed") : ago
    }

    /// The ⓘ of the limits: where the numbers come from and how the per-project parts are estimated.
    var quotaInfoText: String {
        let q = quota
        var t = L("Yüzdeler, claude.ai'nin ve Claude Code'un /usage ekranının gösterdiği sayılardır. Flarmony bunları Claude Code'un girişiyle 5 dakikada bir okur; giriş bilgisi hiçbir yere yazılmaz.", "The percentages are the numbers claude.ai and Claude Code's /usage screen show. Flarmony reads them every 5 minutes with Claude Code's login; the login is not written anywhere.")
        t += L("\n\nProje payları tahmindir: Anthropic limiti proje başına vermez. Flarmony her projenin Mac'teki Claude Code kullanımını önce \"API karşılığı\"na çevirir: aynı iş Claude API'siyle yapılsaydı tutacak para. Sen bu parayı ödemiyorsun; kullanım planının limitinden düşüyor, dolar yalnız ölçü birimi. Sonra kapanan 5 saatlik pencerelerden \"API karşılığı $1, limitin yüzde kaçı\" oranını çıkarır. İlk pencere kapanana kadar paylar API karşılığı olarak görünür.", "\n\nThe projects' shares are estimates: Anthropic does not give the limit per project. Flarmony first turns each project's Claude Code use on the Mac into its \"API equivalent\": what the same work would cost with the Claude API. You do not pay this; it comes out of your plan's limit, and the dollar is only a unit. Then it works out from the closed 5-hour windows what share of the limit $1 of API equivalent is. Until the first window closes the shares show as API equivalents.")
        if let w = q.windowUSD {
            t += L("\n\nŞu anki tahmin (\(q.calibrated) kapanan pencere): 5 saatlik limitin tamamı ≈ \(usdText(w))", "\n\nThe current estimate (\(q.calibrated) closed windows): the whole 5-hour limit ≈ \(usdText(w))")
            if let k = q.weekUSD { t += L(", haftalık limitin tamamı ≈ \(usdText(k))", ", the whole weekly limit ≈ \(usdText(k))") }
            t += L(" API karşılığı kullanıma denk geliyor.", " of API-equivalent use.")
        }
        t += L("\n\n\"Mac'te diğer\": kayıtlı proje olmayan klasörlerdeki Claude Code oturumları. \"Diğer\": claude.ai sohbetlerin, reviewer'lar ve Mac dışındaki her şey. Reviewer'lar Claude'un bulutunda çalışır; harcadıkları bu Mac'in kayıtlarında yok, limitten payları en fazla \"Diğer\" kadardır. Tur sayıları ve süreleri her projenin sayfasında.", "\n\n\"Other on the Mac\": Claude Code sessions in folders that are not registered projects. \"Other\": your claude.ai chats, the reviewers and everything off the Mac. The reviewers run in Claude's cloud; what they spend is not in this Mac's records, and their share of the limit is at most \"Other\". Their run counts and times are on each project's page.")
        return t
    }

    /// The parts of a limit bar: each project, Mac'te diğer and diğer once calibrated, else the total.
    func quotaSegments(_ key: String) -> [QuotaSegment] {
        let q = quota
        let used = q.openUsed(key)
        let shares = q.shares[key] ?? []
        guard shares.contains(where: { $0.pct != nil }) else {
            return used > 0 ? [QuotaSegment(id: "_total", color: Theme.amber, value: used, label: L("Toplam", "Total"))] : []
        }
        var out: [QuotaSegment] = []
        for sh in shares {
            if let v = sh.pct, v >= 0.3 {
                out.append(QuotaSegment(id: sh.project, color: quotaColor(sh.project), value: v,
                                        label: sh.project == "_mac" ? L("Mac'te diğer", "Other on the Mac") : sh.project))
            }
        }
        if let o = q.other[key], o >= 0.3 {
            out.append(QuotaSegment(id: "_other", color: Theme.other, value: o, label: L("Diğer", "Other")))
        }
        return out
    }

    /// the owner's message to the project's reviewer; with the API trigger set up the reviewer starts at once.
    func sendMessage(_ project: String, _ text: String, done: @escaping (Bool, String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let r = Tool.run(["msg", "add", project, text])
            let recs = Tool.records(r.out)
            var msg = r.out.trimmingCharacters(in: .whitespacesAndNewlines)
            let added = recs.contains { $0.at(0) == "ADDED" }
            if let f = recs.first(where: { ["FIRED", "PENDING", "NOT-SET", "FIRE-FAILED"].contains($0.at(0)) }) {
                switch f.at(0) {
                case "FIRED": msg = L("Gönderildi. Reviewer şimdi başladı; birkaç dakika içinde burada cevaplar.", "Sent. The reviewer started now; it answers here within a few minutes.")
                case "PENDING":
                    msg = f.at(1) == "busy"
                        ? L("Gönderildi. Reviewer şu an çalışıyor; bitince mesajın için yeniden başlar.", "Sent. The reviewer is running now; it starts again for your message when it ends.")
                        : L("Gönderildi. Reviewer az önce başlatıldı; bu mesajı o ya da hemen arkasından başlayan görür.", "Sent. The reviewer was just started; it or the one starting right after it sees this message.")
                case "NOT-SET": msg = L("Gönderildi. Reviewer'ın sıradaki turunda cevaplanır (gündüz en geç 1 saat, gece 2 saat).", "Sent. It is answered in the reviewer's next run (within 1 hour by day, 2 hours at night).")
                default: msg = L("Gönderildi ama reviewer başlatılamadı (HTTP \(f.at(1))): sıradaki çalışmada cevaplanır. Token'ı kontrol et.", "Sent, but the reviewer could not be started (HTTP \(f.at(1))): it is answered in the next run. Check the token.")
                }
            }
            let ok = added
            let shown = msg
            DispatchQueue.main.async {
                done(ok, shown)
                self.refresh()
            }
        }
    }

    func setupFire(_ project: String, url: String, token: String, done: @escaping (Bool, String) -> Void) {
        let u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let t = token.trimmingCharacters(in: .whitespacesAndNewlines)
        DispatchQueue.global(qos: .userInitiated).async {
            let r = Tool.run(["reviewer", "fire-setup", project, u], input: t + "\n")
            let out = r.out.trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async {
                done(r.code == 0, r.code == 0 ? L("Kaydedildi: mesaj gönderince reviewer hemen başlar.", "Saved: the reviewer starts at once when you send a message.") : out)
                self.refresh()
            }
        }
    }

    func removeFire(_ project: String) {
        act(["reviewer", "fire-setup", project, "--remove"], success: L("Anında başlatma kaldırıldı.", "Instant start removed."))
    }

    func openGateReport(_ project: String) {
        guard let p = projects.first(where: { $0.name == project }) else { return }
        reveal(p.path + "/" + p.reports + "/GATE_FAILED.md")
    }

    /// The project's queued and finished tasks with their names and briefs (when its page opens, then every minute).
    func loadWork(_ name: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            let w = WorkInfo.parse(Tool.run(["work", name]).out)
            DispatchQueue.main.async { self.work[name] = w }
        }
    }

    func loadGate(_ name: String, into done: @escaping (String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let text = Tool.run(["project", "gate", name]).out.trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async { done(text) }
        }
    }

    func answer(_ project: String, _ qid: String, _ text: String, done: @escaping (Bool) -> Void) {
        let oneLine = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        act(["asks", "answer", project, qid, oneLine],
            success: L("\(qid) cevaplandı; reviewer bir sonraki turunda işler.", "\(qid) answered; the reviewer handles it in its next run.")) { ok, _ in done(ok) }
    }

    func openReport(_ project: String) {
        guard let p = projects.first(where: { $0.name == project }),
              let file = progress[project]?.file, !file.isEmpty, file != "-" else { return }
        reveal(p.path + "/" + p.reports + "/" + file)
    }
    /// What `dispatch --now <project>` answered, in words (a pure function: macapp/Tests reads flarmony's own output).
    static func runNowText(_ name: String, _ out: String) -> (String, Bool) {
        if out.contains("LAUNCHED") { return (L("\(name): arka planda başladı.", "\(name): started in the background."), false) }
        if out.contains("reason=held") { return (Model.heldText(name, out), false) }   // 3.0.59: before IDLE, which it also says
        // 3.0.107 (the owner, 10 Dec: "sırada iş yok" while two queued tasks waited on another one): an IDLE
        // with a reason has work queued; only a bare IDLE has none
        if out.contains("reason=depends") { return (Model.dependsText(name, out), false) }
        if out.contains("reason=writing") { return (L("\(name): reviewer sıradaki görevi yazıyor; bitince başlar.", "\(name): the reviewer is writing the next task; it starts when that is done."), false) }
        if out.contains("reason=cap") { return (L("\(name): bugünkü görev sınırı doldu; sıradaki görevler yarın başlar.", "\(name): today's task cap is used up; the next tasks start tomorrow."), false) }
        if out.contains("IDLE") && !out.contains("reason=") { return (L("\(name): sırada iş yok; reviewer iş verince kendiliğinden başlar.", "\(name): no work queued; it starts by itself when the reviewer gives work."), false) }
        if out.contains("already going") { return (L("\(name): zaten bir çalışma sürüyor.", "\(name): a run is already going."), false) }
        if out.contains("not headless") { return (L("\(name): arka planda çalışmıyor (çalışma biçimi başka).", "\(name): it does not run in the background (another way of running)."), true) }
        if out.contains("budget") { return (L("\(name): Claude limiti için bekliyor (Yeni görevler ayarı ya da pilot).", "\(name): waiting for the Claude limit (the New tasks setting or the pilot)."), false) }
        if out.contains("reason=secret") {
            return (L("\(name): son görevin commit'inde gizli bilgi bulundu; soruyu cevaplayınca sıra devam eder.", "\(name): a secret was found in the last task's commit; the queue goes on when you answer the question."), false)
        }
        if out.contains("reason=share") { return (L("\(name): haftalık pay sınırına geldi; yalnız öncelikli görevler başlar.", "\(name): it reached its weekly share; only priority tasks start."), false) }
        if out.contains("reason=night") { return (L("\(name): görev gece çalışacak diye işaretli.", "\(name): the task is marked to run at night."), false) }
        if out.contains("reason=gate") { return (L("\(name): önce son görevin testleri çalışıyor.", "\(name): the last task's tests run first."), false) }
        if out.contains("reason=dryrun") { return (L("\(name): deneme modunda; görev başlamadı, yalnız kaydedildi.", "\(name): in trial mode; the task did not start, it was only recorded."), false) }
        if out.contains("reason=hours") { return (L("\(name): çalışma saatleri dışında.", "\(name): outside its working hours."), false) }
        if out.contains("reason=halt") { return (L("\(name): her şey durduruldu; önce devam et.", "\(name): everything is stopped; resume first."), false) }
        if out.contains("HOLD") { return (L("\(name): görev yerleri dolu; sıra gelince başlar.", "\(name): all task slots are taken; it starts when its turn comes."), false) }
        if out.contains("flarmony:") { return (out.replacingOccurrences(of: "flarmony: ", with: ""), true) }
        return (out, false)
    }

    /// "p: IDLE reason=held after=L84 interval=60 reviewer=fired": the queue waits for the reviewer to look at the last
    /// task, and "Şimdi başlat" started the reviewer (3.0.59, the owner 2 Dec: it said "no work queued" for 28 hours)
    static func heldText(_ name: String, _ out: String) -> String {
        func field(_ k: String) -> String {
            out.split(separator: " ").first { $0.hasPrefix(k + "=") }.map { String($0.dropFirst(k.count + 1)) } ?? ""
        }
        let task = field("after").isEmpty ? L("son görev", "the last task") : field("after")
        let head = L("\(name): \(task) yarım kaldı; sıradaki görevler reviewer'ın ona bakmasını bekliyor.", "\(name): \(task) was left unfinished; the next tasks wait for the reviewer to look at it.")
        switch field("reviewer") {
        case "fired": return head + L(" Reviewer'ı şimdi başlattım; bakınca sıra kendiliğinden devam eder.", " I started the reviewer now; the queue goes on by itself once it has looked.")
        case "busy": return head + L(" Reviewer şu an çalışıyor; bitince sıra devam eder.", " The reviewer is running now; the queue goes on when it ends.")
        default: return head + L(" Reviewer bir sonraki turunda bakar.", " The reviewer looks in its next run.")
        }
    }

    /// "p: IDLE reason=depends on=G167 file=50_G169.md stuck=1 interval=15 reviewer=fired": every queued task waits for
    /// another task (3.0.107); with stuck=1 that task will not get done by itself and "Şimdi başlat" started the reviewer
    static func dependsText(_ name: String, _ out: String) -> String {
        func field(_ k: String) -> String {
            out.split(separator: " ").first { $0.hasPrefix(k + "=") }.map { String($0.dropFirst(k.count + 1)) } ?? ""
        }
        let on = field("on").isEmpty ? L("başka bir görev", "another task") : field("on").replacingOccurrences(of: ",", with: ", ")
        if field("stuck") != "1" {
            return L("\(name): sıradaki görevler \(on) görevini bekliyor; o bitince başlar.", "\(name): the next tasks wait for \(on); they start when it is done.")
        }
        let head = L("\(name): sıradaki görevler \(on) görevini bekliyor; o görev bitmiş sayılmıyor ve kendiliğinden bitmeyecek.", "\(name): the next tasks wait for \(on); it does not count as done and will not get done by itself.")
        switch field("reviewer") {
        case "fired": return head + L(" Reviewer'ı şimdi başlattım; sırayı o düzeltir.", " I started the reviewer now; it settles the queue.")
        case "busy": return head + L(" Reviewer şu an çalışıyor; sırayı o düzeltir.", " The reviewer is running now; it settles the queue.")
        default: return head + L(" Reviewer bir sonraki turunda sırayı düzeltir.", " The reviewer settles the queue in its next run.")
        }
    }

    func runNow(_ name: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            let out = Tool.run(["dispatch", "--now", name]).out.trimmingCharacters(in: .whitespacesAndNewlines)
            let (msg, failed) = Model.runNowText(name, out)
            let shown = msg
            let isError = failed
            DispatchQueue.main.async {
                self.notify(shown, error: isError)
                self.refresh()
            }
        }
    }
    func stopRun(_ name: String) { act(["stop", name], success: L("\(name): çalışma durduruldu.", "\(name): the run was stopped.")) }
    func installDispatcher() { act(["launchd", "install"], success: L("Mac kontrolü kuruldu.", "The Mac check is installed.")) }
    func saveArgs(_ name: String, _ flags: String) {
        act(["project", "args", name, "--set", flags], success: L("\(name): Claude komut seçenekleri kaydedildi.", "\(name): Claude command options saved."))
    }

    func loadArgs(_ name: String, into done: @escaping (String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let r = Tool.run(["project", "args", name])
            let text = r.out.trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async { done(text) }
        }
    }

    func openLog(_ path: String) {
        openCommand(name: "log", script: "#!/bin/bash\ntail -n 60 -f \(shellQuote(path))\n")
    }

    func openAsks(_ project: String) {
        guard let p = projects.first(where: { $0.name == project }) else { return }
        reveal(p.path + "/" + p.reports + "/" + snap.askFile)
    }

    /// Opens rollout/<p>/start_session.command in Terminal: claude inside a loop that Flarmony can restart with an
    /// empty context (Oturumu yenile, every SESSION_MAX_HOURS hours).
    func startExecutor(_ p: ProjectItem) {
        let path = filesDir(p.name) + "/start_session.command"
        DispatchQueue.global(qos: .userInitiated).async {
            let r = Tool.run(["project", "files", p.name])
            DispatchQueue.main.async {
                if r.code == 0 && FileManager.default.fileExists(atPath: path) {
                    NSWorkspace.shared.open(URL(fileURLWithPath: path))
                    self.notify(L("\(p.name): Claude Code Terminal'de açıldı.", "\(p.name): Claude Code opened in Terminal."))
                } else {
                    self.notify(L("Başlatılamadı: ", "Could not start: ") + r.out, error: true)
                }
                self.refresh()
            }
        }
    }

    func openLiveStatus() {
        openCommand(name: "status", script: "#!/bin/bash\nwhile true; do clear; \(shellQuote(Tool.path)) status; sleep 15; done\n")
    }

    func openLiveEvents() {
        openCommand(name: "events", script: "#!/bin/bash\nfor d in \"$HOME/.flarmony-state\" \"$HOME/.flarmony\" \"$HOME/.cc-locks\"; do\n  if [ -f \"$d/events.log\" ]; then exec tail -n 40 -f \"$d/events.log\"; fi\ndone\necho \"no events.log yet\"\n")
    }

    func openCommand(name: String, script: String) {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("flarmony-\(name).command")
        do {
            try script.write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
            NSWorkspace.shared.open(url)
        } catch {
            notify(L("Terminal açılamadı: \(error.localizedDescription)", "Could not open Terminal: \(error.localizedDescription)"), error: true)
        }
    }

    /// Copies rollout/<project>/<file> after making sure the generated files exist.
    func copyProjectFile(_ project: String, _ file: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            Tool.run(["project", "files", project])
            DispatchQueue.main.async { self.copyFile(self.filesDir(project) + "/" + file) }
        }
    }

    func copyFile(_ path: String) {
        if let text = try? String(contentsOfFile: path, encoding: .utf8) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            notify(L("Panoya kopyalandı: \((path as NSString).lastPathComponent)", "Copied to the clipboard: \((path as NSString).lastPathComponent)"))
        } else {
            notify(L("Okunamadı: \(path)", "Could not read: \(path)"), error: true)
        }
    }

    func reveal(_ path: String) {
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }
}
