// Flarmony.app — Data (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI

// MARK: - Data

struct LockInfo {
    var held = false
    var project = ""
    var task = ""
    var step = ""
    var age: Int? = nil
    var refreshed: Int? = nil
    var flags: [String] = []
}

struct QueueItem: Identifiable {
    let id = UUID()
    let pos: String
    let project: String
    let task: String
    let step: String
    let prio: String
    let state: String
    let waited: Int?
    let aged: Bool
}

struct ExecItem: Identifiable {
    var id: String { name }
    let name: String
    let prio: String
    let state: String
    let task: String
    let workingFor: Int?
    let lastTick: Int?
    let interval: String
    let directive: String
    let prompt: String
    let noTick: Bool
}

struct ResidentItem: Identifiable {
    var id: String { project + "/" + what }
    let project: String
    let what: String
    let since: String
    let until: String
    let overdue: Bool
    let note: String
}

struct EventItem: Identifiable {
    let id: Int
    let time: String
    let text: String
}

struct RunInfo {
    var state = "none"      // running | ended | none
    var detail = ""         // pid when running, rc=N when ended
    var age: Int? = nil     // seconds since it started (running) or ended
    var log = ""
}

struct AskOption: Identifiable, Hashable {
    var id: String { letter }
    let letter: String
    let text: String
}

/// A filling limit is worth the owner's attention only when the pace of the window so far fills it before it resets, and
/// never in its last 15 minutes: by the time the owner acts it has reset (the owner, 30 Nov: 97% with 10 minutes left was asked).
func quotaWorthAsking(used: Double, reset: Int, span: Int, now: Int) -> Bool {
    let left = reset - now
    if left <= 15 * 60 { return false }
    let elapsed = max(span - left, 60)
    let projected = used + used / Double(elapsed) * Double(left)
    return projected >= 100
}

/// Each older task's reason from the R|project|task|reason records of `tasks <p> --older` (3.0.47); a fixture of the
/// CLI's own output tests it (3.0.48)
func olderReasons(_ out: String, _ project: String) -> [String: String] {
    var r: [String: String] = [:]
    for f in Tool.records(out) where f.at(0) == "R" && f.at(1) == project { r[f.at(2)] = f.at(3) }
    return r
}

/// The answer box after a click on an option (3.0.47, the owner 29 Nov 14:08: nothing is saved before Send): the option
/// goes first and what the owner wrote after it stays; another option takes its place; the picked one clicked again comes out.
func pickOption(_ text: String, _ o: AskOption, _ opts: [AskOption]) -> String {
    var rest = text
    var was: AskOption? = nil
    for p in opts where rest.hasPrefix(p.letter + ") " + p.text) {
        was = p
        rest = String(rest.dropFirst((p.letter + ") " + p.text).count))
        break
    }
    rest = rest.trimmingCharacters(in: .whitespaces)
    if was?.letter == o.letter { return rest }
    return o.letter + ") " + o.text + (rest.isEmpty ? "" : " " + rest)
}

/// "A) 49 TL B) 59 TL" -> [A: 49 TL, B: 59 TL]
func parseOptions(_ s: String) -> [AskOption] {
    guard let re = try? NSRegularExpression(pattern: "(?:^|\\s)([A-Z])\\)\\s*") else { return [] }
    let ns = s as NSString
    let ms = re.matches(in: s, range: NSRange(location: 0, length: ns.length))
    var out: [AskOption] = []
    for (i, m) in ms.enumerated() {
        let letter = ns.substring(with: m.range(at: 1))
        let start = m.range.location + m.range.length
        let end = i + 1 < ms.count ? ms[i + 1].range.location : ns.length
        let text = ns.substring(with: NSRange(location: start, length: max(0, end - start)))
            .trimmingCharacters(in: .whitespaces)
        if !out.contains(where: { $0.letter == letter }) { out.append(AskOption(letter: letter, text: text)) }
    }
    return out
}

struct AskItem: Identifiable {
    var id: String { project + "/" + qid }
    let project: String
    let qid: String
    let date: String
    let task: String
    let state: String        // open | replied (answered here, the reviewer has not processed it yet)
    let question: String
    let why: String
    let options: String
    let recommendation: String
    let answer: String
    let fallback: String     // **Default:** the answer Flarmony gives when the owner does not (low risk only)
    let risk: String         // low | medium | high | ""
    let fallbackAt: Int?     // when that happens; nil: never
    var shownAt: Int? = nil  // when it reached the owner; nil while it is held (2.5.2: 09:00/18:00, a weekly cap per project)
    var heldUntil: Int? = nil

    /// Held: Flarmony keeps it back until the next question hour or next week (architecture §9).
    var held: Bool { state == "open" && shownAt == nil && heldUntil != nil }

    static func parse(_ out: String) -> [AskItem] {
        Tool.records(out).filter { $0.at(0) == "A" }.map { f in
            AskItem(project: f.at(1), qid: f.at(2), date: f.at(3), task: f.at(4), state: f.at(5), question: f.at(6),
                    why: f.at(7), options: f.at(8), recommendation: f.at(9), answer: f.at(10),
                    fallback: f.at(11), risk: f.at(12), fallbackAt: f.int(13), shownAt: f.int(14), heldUntil: f.int(15))
        }
    }
}

/// The pilot (brief "pilot|mode|slots|why|budget|on|reserve|reserve night|week"): Flarmony slows new work down near
/// Claude's limits by itself, so the owner keeps a part of the 5-hour window for their own Claude use.
struct PilotInfo {
    var mode = "normal"      // normal | tight | stop
    var slots = 2
    var why = "off"          // - | off | no-data | reserve | near-reserve | week-ahead | week-behind | week-full
    var effective = "normal" // the budget that applies: The owner's or the pilot's, whichever is stricter
    var on = true
    var reserve = 20
    var reserveNight = 5
    var week = false

    /// The pilot is changing something right now.
    var acting: Bool { ["reserve", "near-reserve", "week-ahead", "week-behind", "week-full"].contains(why) }

    var line: String {
        if !on { return L("Pilot kapalı: Claude limitine yaklaşınca yeni işler kendiliğinden yavaşlamaz.", "Pilot off: new work does not slow down by itself near the Claude limit.") }
        switch why {
        case "reserve": return L("Pilot yeni görevleri durdurdu: 5 saatlik limitin son %\(reserve)'i senin için ayrılmış. Pencere sıfırlanınca kendiliğinden devam eder.", "Pilot stopped new tasks: the last \(reserve)% of the 5-hour limit is kept for you. It goes on by itself when the window resets.")
        case "near-reserve": return L("Pilot yavaşlattı: 5 saatlik limit senin payına yaklaştı, aynı anda tek görev çalışıyor.", "Pilot slowed down: the 5-hour limit is near your share, one task runs at a time.")
        case "week-ahead": return mode == "tight"
            ? L("Pilot yavaşlattı: haftalık limit planın çok önünde; yalnız öncelikli görevler, tek tek.", "Pilot slowed down: the weekly limit is far ahead of the plan; priority tasks only, one at a time.")
            : L("Pilot yavaşlattı: haftalık limit planın biraz önünde; aynı anda tek görev.", "Pilot slowed down: the weekly limit is a little ahead of the plan; one task at a time.")
        case "week-behind": return L("Pilot hızlandırdı: haftalık limit planın gerisinde, aynı anda \(slots) görev çalışabilir.", "Pilot sped up: the weekly limit is behind the plan, \(slots) tasks can run at a time.")
        case "week-full": return L("Pilot durdurdu: haftalık limit doldu.", "Pilot stopped: the weekly limit is used up.")
        case "no-data": return L("Pilot açık; limit okunamadığı için şimdilik karışmıyor.", "Pilot on; it stays out for now because the limit could not be read.")
        default: return L("Pilot açık: limitler rahat, yeni görevler normal başlıyor. Gündüz limitin son %\(reserve)'i, gece son %\(reserveNight)'i senin.", "Pilot on: the limits are fine, new tasks start as usual. The last \(reserve)% of the limit is yours by day, the last \(reserveNight)% at night.")
        }
    }
}

/// A project's test gate (brief "gate|p|result|task|command"): the command that runs after each finished task.
struct GateInfo {
    var result = ""          // none | due | running | pass | fail
    var task = ""
    var command = ""
}

/// A project's weekly share of Claude's limit (brief "share|p|target|estimate").
struct ShareInfo {
    var target: Int? = nil
    var estimate: Double? = nil
}

/// A finished task (flarmony tasks): its time, its cost at API list prices and its commits.
struct TaskCost: Identifiable {
    let project: String
    let task: String
    let start: Int
    let end: Int
    let status: String
    let usd: Double
    let from: String
    let to: String
    var method = "bucket"     // session: the task's own headless session; bucket: the folder's 10-minute buckets
    var outcome = "-"         // the reviewer's word: accepted, rejected, - (not yet, or not reported)
    var id: String { project + "/" + task + "/" + String(end) }
    var hasCommits: Bool { from != "-" && to != "-" && from != to }
    /// its commits were not recorded (3.0.43: told apart from a task that made none); `flarmony diff` then finds
    /// the commits made in the task's time, so the diff is still offered
    var noRecord: Bool { from == "-" || to == "-" }

    static func parse(_ out: String) -> [String: [TaskCost]] {
        var all: [String: [TaskCost]] = [:]
        for f in Tool.records(out) where f.at(0) == "C" {
            var t = TaskCost(project: f.at(1), task: f.at(2), start: f.int(3) ?? 0, end: f.int(4) ?? 0, status: f.at(5),
                             usd: num(f.at(6)) ?? 0, from: f.at(7), to: f.at(8))
            if !f.at(9).isEmpty { t.method = f.at(9) }
            if !f.at(10).isEmpty { t.outcome = f.at(10) }
            all[t.project, default: []].append(t)
        }
        return all
    }
}

/// A lesson one project learned that the others may use (flarmony lessons).
struct Lesson: Identifiable {
    let id: Int
    let project: String
    let at: Int
    let text: String

    static func parse(_ out: String) -> [Lesson] {
        let all: [Lesson] = Tool.records(out).enumerated().compactMap { (i, f) -> Lesson? in
            f.at(0) == "L" ? Lesson(id: i, project: f.at(1), at: f.int(2) ?? 0, text: f.at(3)) : nil
        }
        return Array(all.reversed())
    }
}

/// flarmony work <project>: the queued tasks (W) and the texts of the finished ones (F).
struct WorkItem: Identifiable {
    let id: String
    let state: String       // running | next | queued | night | depends | writing
    let order: Int
    let title: String       // the prompt's "# Task <id> — <title>"
    let brief: String       // its "Brief:" line: one sentence in Turkish for the owner
    let prio: String
    let model: String
    let when: String
    let depends: String
    let goal: String
    var name: String { taskName(brief: brief, title: title, id: id) }
}
struct TaskText {
    let title: String
    let brief: String
    let goal: String
    let result: String
    var reason = ""          // the reviewer's word on it (reviewer end --reasons), 2.5.2
}
struct WorkInfo {
    var queued: [WorkItem] = []
    var done: [String: TaskText] = [:]

    static func parse(_ out: String) -> WorkInfo {
        var w = WorkInfo()
        for f in Tool.records(out) {
            switch f.at(0) {
            case "W":
                w.queued.append(WorkItem(id: f.at(2), state: f.at(3), order: f.int(4) ?? 0, title: f.at(5), brief: f.at(6),
                                         prio: f.at(7), model: f.at(8), when: f.at(9), depends: f.at(10), goal: f.at(11)))
            case "F":
                w.done[f.at(2)] = TaskText(title: f.at(3), brief: f.at(4), goal: f.at(5), result: f.at(6), reason: f.at(7))
            default:
                break
            }
        }
        return w
    }
}

/// What a task is called in the app: the reviewer's Turkish brief, else the prompt's title, else its id.
func taskName(brief: String, title: String, id: String) -> String {
    if !brief.isEmpty { return brief }
    if !title.isEmpty { return title }
    return id
}

/// flarmony stats --records: reviewer runs, the reviewers' word on tasks, the flow of questions.
struct ReviewerStats {
    var runs24 = 0, empty24 = 0, min24 = 0, runs7 = 0, empty7 = 0, min7 = 0
}
struct OutcomeStats {
    var done7 = 0, accepted = 0, rejected = 0
    var rate: Int? { accepted + rejected > 0 ? accepted * 100 / (accepted + rejected) : nil }
}
struct AskFlow {
    var new7 = 0, byOwner = 0, byDefault = 0, byChat = 0, open = 0
    var waitMin: Int? = nil
    var oldestMin: Int? = nil
}
struct StatsInfo {
    var reviewers: [String: ReviewerStats] = [:]
    var outcomes: [String: OutcomeStats] = [:]
    var asks: [String: AskFlow] = [:]
    var other5h: Double? = nil
    var other7d: Double? = nil

    static func parse(_ out: String) -> StatsInfo {
        var s = StatsInfo()
        for f in Tool.records(out) {
            switch f.at(0) {
            case "R":
                s.reviewers[f.at(1)] = ReviewerStats(runs24: f.int(2) ?? 0, empty24: f.int(3) ?? 0, min24: f.int(4) ?? 0,
                                                     runs7: f.int(5) ?? 0, empty7: f.int(6) ?? 0, min7: f.int(7) ?? 0)
            case "O":
                s.outcomes[f.at(1)] = OutcomeStats(done7: f.int(2) ?? 0, accepted: f.int(3) ?? 0, rejected: f.int(4) ?? 0)
            case "F":
                s.asks[f.at(1)] = AskFlow(new7: f.int(2) ?? 0, byOwner: f.int(3) ?? 0, byDefault: f.int(4) ?? 0,
                                          byChat: f.int(5) ?? 0, open: f.int(7) ?? 0, waitMin: f.int(6), oldestMin: f.int(8))
            case "X":
                s.other5h = num(f.at(1)); s.other7d = num(f.at(2))
            default:
                break
            }
        }
        return s
    }

    /// All projects together, for the Sorular page.
    var allAsks: AskFlow {
        var t = AskFlow()
        var wsum = 0, wn = 0
        for a in asks.values {
            t.new7 += a.new7; t.byOwner += a.byOwner; t.byDefault += a.byDefault; t.byChat += a.byChat; t.open += a.open
            if let w = a.waitMin { wsum += w * (a.byOwner + a.byChat); wn += a.byOwner + a.byChat }
            if let o = a.oldestMin { t.oldestMin = max(t.oldestMin ?? 0, o) }
        }
        if wn > 0 { t.waitMin = wsum / wn }
        return t
    }
}

/// "5 geldi · 4 senin cevabın (ortalama bekleme 3 sa 10 dk) · 1 otomatik · 1 açık"
func askFlowText(_ a: AskFlow) -> String {
    var parts = [L("\(a.new7) geldi", "\(a.new7) came")]
    let mine = a.byOwner + a.byChat
    if mine > 0 {
        parts.append(L("\(mine) senin cevabın", "\(mine) answered by you") + (a.waitMin.map { L(" (ortalama bekleme \(fmtDur($0 * 60)))", " (average wait \(fmtDur($0 * 60)))") } ?? ""))
    }
    if a.byDefault > 0 { parts.append(L("\(a.byDefault) otomatik", "\(a.byDefault) automatic")) }
    if a.open > 0 { parts.append(L("\(a.open) açık", "\(a.open) open") + (a.oldestMin.map { L(", en eskisi \(fmtDur($0 * 60)) önce", ", the oldest \(fmtDur($0 * 60)) ago") } ?? "")) }
    return parts.joined(separator: " · ")
}

struct SessionInfo {
    var running = false
    var pid = ""
    var age: Int? = nil
    var ours = false         // inside start_session.command's loop: a restart reopens it in the same window
    var pending = ""         // restart | stop, waiting for the first idle moment
}

struct ReviewerRun {
    var id = ""              // "LW Reviewer - 3 - 14.11.2026"
    var started: Int? = nil
    var ended: Int? = nil
    var summary = ""
}

func localTime(_ epoch: Int?) -> String {
    guard let e = epoch else { return "–" }
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = localZone
    f.dateFormat = "dd.MM HH:mm"
    return f.string(from: Date(timeIntervalSince1970: TimeInterval(e)))
}

/// A message from the owner to a project's reviewer (<reports>/INBOX.md): open → read → answered.
struct MessageItem: Identifiable {
    let id: String
    let time: String
    let state: String
    let text: String     // what the owner wrote
    let reply: String

    var stateText: String {
        switch state {
        case "open": return L("gönderildi", "sent")
        case "read": return L("reviewer okudu, cevap yazıyor", "the reviewer read it and is writing an answer")
        case "answered":
            // 3.0.66: answered with no reply under it (a field case of 3 Dec 2026): the run ends and sets it back to read
            return reply.isEmpty ? L("cevaplandı denildi ama cevap yok; reviewer yeniden yazacak", "marked answered but no answer is there; the reviewer writes it again")
                : L("cevaplandı", "answered")
        case "noreply": return L("reviewer cevap yazamadı (iki kez); yeniden yazabilirsin", "the reviewer could not write an answer (twice); you can write again")
        default: return state
        }
    }
}

/// Lines inside a message arrive joined by a literal \n.
func multiline(_ s: String) -> String { s.replacingOccurrences(of: "\\n", with: "\n") }

struct FireInfo {
    var ready = false        // the scheduled task's API trigger is stored: a message starts the reviewer at once
    var pending = false      // a message came while the reviewer ran; dispatch starts it when that run ends
    var fired: Int? = nil
    var busy = false         // a reviewer run of this project is going
}

struct BacklogInfo {
    var open = 0
    var handed = 0
}

/// One project's week in numbers (flarmony score --records, S| records). 2.6.0.
struct ScoreRow {
    var done = 0, tasks = 0
    var success: Int? = nil      // % of the last 30 days' tasks that ended done
    var accepted = 0, rejected = 0
    var acceptRate: Int? = nil
    var cameBack = 0, shipped = 0
    var queueHours: Double? = nil
    var asks = 0, held = 0, byDefault = 0, runs = 0, emptyRuns = 0
    var good = 0, okay = 0, bad = 0
    var aiGood = 0, aiOkay = 0, aiWaiting = 0   // 3.0.29: of those, the AI auditor's; its bad waiting for the owner
    var back7 = 0, seen7 = 0   // 3.0.34: came back within 7 days, of the done tasks that ended 7 to 30 days ago
}
struct ScoreInfo {
    var rows: [String: ScoreRow] = [:]
    var total: ScoreRow {
        var t = ScoreRow()
        for r in rows.values {
            t.done += r.done; t.tasks += r.tasks; t.accepted += r.accepted; t.rejected += r.rejected
            t.cameBack += r.cameBack; t.shipped += r.shipped; t.asks += r.asks; t.held += r.held
            t.byDefault += r.byDefault; t.runs += r.runs; t.emptyRuns += r.emptyRuns
            t.good += r.good; t.okay += r.okay; t.bad += r.bad
            t.aiGood += r.aiGood; t.aiOkay += r.aiOkay; t.aiWaiting += r.aiWaiting
            t.back7 += r.back7; t.seen7 += r.seen7
        }
        t.acceptRate = t.accepted + t.rejected > 0 ? t.accepted * 100 / (t.accepted + t.rejected) : nil
        return t
    }
    static func parse(_ out: String) -> ScoreInfo {
        var s = ScoreInfo()
        for f in Tool.records(out) where f.at(0) == "S" {
            s.rows[f.at(1)] = ScoreRow(done: f.int(2) ?? 0, tasks: f.int(3) ?? 0, success: f.int(4),
                                      accepted: f.int(5) ?? 0, rejected: f.int(6) ?? 0, acceptRate: f.int(7),
                                      cameBack: f.int(8) ?? 0, shipped: f.int(9) ?? 0, queueHours: Double(f.at(10)),
                                      asks: f.int(11) ?? 0, held: f.int(12) ?? 0, byDefault: f.int(13) ?? 0,
                                      runs: f.int(14) ?? 0, emptyRuns: f.int(15) ?? 0,
                                      good: f.int(16) ?? 0, okay: f.int(17) ?? 0, bad: f.int(18) ?? 0,
                                      aiGood: f.int(19) ?? 0, aiOkay: f.int(20) ?? 0, aiWaiting: f.int(21) ?? 0,
                                      back7: f.int(22) ?? 0, seen7: f.int(23) ?? 0)
        }
        return s
    }
}

/// A project's own limits (flarmony project set): tasks a day, working hours, dry run. 2.5.2.
struct ProjSet {
    var cap: Int? = nil       // nil: no cap of its own
    var hours: String = ""    // "9-18" or ""
    var dryRun = false
    var agent = "claude"      // claude | codex (2.6.0) | agy (M3)
    var second = "off"        // who reviews its risky tasks read-only (3.0.99): off | claude | codex | agy ("on" before: codex)
    var runner = "cloud"      // cloud: a scheduled task in Claude's cloud | local: dispatch on this Mac
    var auditor = ""          // who rates its picked tasks (3.0.99): owner | claude | codex | agy | off ("" in a brief before 3.0.73)
    var auditorModel = ""     // the AI's model ("": its own default)
    var reviewer = "claude"   // the motor set for its reviewer (M5): claude | codex (on this Mac)
    var auditPct: Int? = nil  // the share of its accepted tasks picked, percent (3.0.99; nil in an older brief)
    var hoursFrom: Int? { Int(hours.split(separator: "-").first ?? "") }
    var hoursTo: Int? { hours.contains("-") ? Int(hours.split(separator: "-").last ?? "") : nil }
}

struct QueueInfo {
    var queued = 0
    var held = ""            // the task after which the queue waits for the reviewer
    var today = 0
    var cap = 8
}

struct DayUsage {
    let day: String
    let input: Int
    let cacheWrite: Int
    let cacheRead: Int
    let output: Int
    var total: Int { input + cacheWrite + cacheRead + output }
}

struct UsageInfo {
    var days: [String: DayUsage] = [:]
    var context: Int? = nil
    var contextAt: Int? = nil

    func total(on day: String) -> Int { days[day]?.total ?? 0 }
    var today: DayUsage? { days[localDay()] }
    var weekTotal: Int { lastDays(7).reduce(0) { $0 + total(on: $1) } }

    static func parse(_ out: String) -> [String: UsageInfo] {
        var all: [String: UsageInfo] = [:]
        for f in Tool.records(out) {
            let p = f.at(1)
            if f.at(0) == "U" {
                var u = all[p] ?? UsageInfo()
                u.days[f.at(2)] = DayUsage(day: f.at(2), input: f.int(3) ?? 0, cacheWrite: f.int(4) ?? 0,
                                           cacheRead: f.int(5) ?? 0, output: f.int(6) ?? 0)
                all[p] = u
            } else if f.at(0) == "C" {
                var u = all[p] ?? UsageInfo()
                u.context = f.int(2)
                u.contextAt = f.int(3)
                all[p] = u
            }
        }
        return all
    }
}

/// Claude's plan limits (`flarmony quota --records`): the 5-hour and weekly windows as claude.ai shows them, and each
/// project's estimated part. Anthropic does not split the limits per project; Flarmony estimates it from the Claude
/// Code sessions on this Mac (bin/flarmony, "Claude's limits").
struct QuotaWindow {
    let key: String
    let used: Double
    let reset: Int?          // nil: no open window

    var isOpen: Bool { (reset ?? 0) > nowEpoch() }
}

struct QuotaShare: Identifiable {
    let project: String      // "_mac": Claude Code sessions in folders that are no registered project
    let usd: Double          // its use in the window at API list prices
    let pct: Double?         // estimated % of the limit; nil until a closed 5-hour window has calibrated it
    var id: String { project }
}

struct QuotaInfo {
    /// The window's % while it is open, else 0 (it has reset).
    func openUsed(_ key: String) -> Double {
        guard let w = windows[key], w.isOpen else { return 0 }
        return w.used
    }

    var okAt: Int? = nil
    var triedAt: Int? = nil
    var error = "never"
    var plan = ""
    var windows: [String: QuotaWindow] = [:]
    var shares: [String: [QuotaShare]] = [:]
    var other: [String: Double] = [:]
    var windowUSD: Double? = nil      // a 5-hour window ≈ this much Claude Code use at API prices
    var weekUSD: Double? = nil
    var calibrated = 0
    var estimates: [String: Double] = [:]   // E lines (2.6.0): this Mac's own estimate while the reading is stale

    var off: Bool { error == "off" }
    /// No reading for 30 minutes: the usage service failed or changed.
    var stale: Bool { okAt.map { nowEpoch() - $0 > 1800 } ?? true }
    /// The estimate shown in place of a stale reading, if there is one.
    func estimate(_ key: String) -> Double? { stale ? estimates[key] : nil }
    var failed: Bool { !error.isEmpty && error != "-" }
    var hasNumbers: Bool { okAt != nil && !windows.isEmpty }
    func share(_ project: String, in key: String) -> QuotaShare? { shares[key]?.first { $0.project == project } }

    static func parse(_ out: String) -> QuotaInfo {
        var q = QuotaInfo()
        for f in Tool.records(out) {
            switch f.at(0) {
            case "Q":
                if let t = f.int(1), t > 0 { q.okAt = t }
                if let t = f.int(2), t > 0 { q.triedAt = t }
                q.error = f.at(3)
                q.plan = f.at(4) == "-" ? "" : f.at(4)
            case "W":
                let reset = f.int(3) ?? 0
                q.windows[f.at(1)] = QuotaWindow(key: f.at(1), used: num(f.at(2)) ?? 0, reset: reset > 0 ? reset : nil)
            case "K":
                q.windowUSD = num(f.at(1))
                q.weekUSD = num(f.at(2))
                q.calibrated = f.int(3) ?? 0
            case "P":
                q.shares[f.at(1), default: []].append(QuotaShare(project: f.at(2), usd: num(f.at(3)) ?? 0,
                                                                  pct: num(f.at(4))))
            case "O":
                if let v = num(f.at(2)) { q.other[f.at(1)] = v }
            case "E":
                if let v = num(f.at(2)) { q.estimates[f.at(1)] = v }
            default:
                break
            }
        }
        for k in q.shares.keys { q.shares[k]?.sort { $0.usd > $1.usd } }
        return q
    }

    static func errorText(_ e: String) -> String {
        switch e {
        case "no-login": return L("Claude Code'un girişi bulunamadı (Anahtar Zinciri: \"Claude Code-credentials\"). Terminal'de bir kez claude ile giriş yap.", "Claude Code's login was not found (Keychain: \"Claude Code-credentials\"). Log in once with claude in Terminal.")
        case "login-expired": return L("Claude Code'un girişinin süresi dolmuş; Claude Code bir sonraki çalışmasında yeniler.", "Claude Code's login has expired; Claude Code renews it on its next run.")
        case "keychain-denied": return L("Anahtar Zinciri izni reddedildi. Terminal'de ~/flarmony/bin/flarmony quota --refresh çalıştır, \"Her Zaman İzin Ver\"i seç.", "Keychain access was denied. Run ~/flarmony/bin/flarmony quota --refresh in Terminal and choose \"Always Allow\".")
        case "keychain-locked": return L("Anahtar Zinciri kilitli (Mac kilitli); 10 dakika sonra yeniden denenir.", "The Keychain is locked (the Mac is locked); tried again in 10 minutes.")
        case "http-401", "http-403": return L("Giriş reddedildi (\(e)); Claude Code bir sonraki çalışmasında yeniler.", "The login was refused (\(e)); Claude Code renews it on its next run.")
        case "http-429": return L("Çok sık okundu (429); 15 dakika sonra yeniden denenir.", "Read too often (429); tried again in 15 minutes.")
        case "network": return L("api.anthropic.com cevap vermedi.", "api.anthropic.com did not answer.")
        case "format": return L("Kullanım servisi tanımadığım bir biçimde cevap verdi (Anthropic değiştirmiş olabilir).", "The usage service answered in a form the app does not know (Anthropic may have changed it).")
        case "never": return L("Henüz okunmadı.", "Not read yet.")
        case "off": return L("Kapalı (policy.conf: QUOTA=off).", "Off (policy.conf: QUOTA=off).")
        default: return e
        }
    }
}

/// 37 → "37", 58.5 → "58,5"
func pctText(_ v: Double) -> String {
    let r = (v * 10).rounded() / 10
    if r == r.rounded() { return String(Int(r)) }
    let t = String(format: "%.1f", r)
    return Lang.english ? t : t.replacingOccurrences(of: ".", with: ",")
}

/// Time left: "2 sa 10 dk", over two days "3 gün 4 sa".
func fmtLeft(_ seconds: Int) -> String {
    if seconds >= 2 * 86400 { return L("\(seconds / 86400) gün \(seconds % 86400 / 3600) sa", "\(seconds / 86400) d \(seconds % 86400 / 3600) h") }
    return fmtDur(seconds)
}

/// An AI tool Flarmony can run (`flarmony motors --records`, the snapshot's @@motors, M5):
/// "M|motor|label|command or -|in|out|missing|unknown|login end or -|guard yes|no|roles|in use yes|no".
/// "executor:6 reviewer:6 second:0 auditor:6 appraisal:1" (the M| record's 10th field, 3.0.99) as numbers by role.
func motorUses(_ s: String) -> [String: Int] {
    var d: [String: Int] = [:]
    for part in s.split(separator: " ") {
        let kv = part.split(separator: ":", maxSplits: 1).map(String.init)
        if kv.count == 2, let n = Int(kv[1]) { d[kv[0]] = n }
    }
    return d
}

struct MotorInfo {
    var name = ""
    var label = ""
    var command = ""     // "" when not found
    var login = ""       // in | out | missing | unknown
    var ends: Int? = nil // the login's end (epoch), when known
    var guarded = false
    var roles: [String] = []
    var inUse = false
    var uses: [String: Int] = [:]   // how many projects it does each role for here (3.0.99): executor, reviewer, second, auditor, appraisal

    var installed: Bool { !command.isEmpty }
    func can(_ role: String) -> Bool { roles.contains(role) }

    var ok: Bool { login == "in" || (login == "unknown" && !command.isEmpty) || (!inUse && login != "out") }
    var stateText: String {
        switch login {
        case "in":
            if let e = ends {
                let day = localDay(Date(timeIntervalSince1970: TimeInterval(e)))
                return L("giriş yapılmış (\(day) tarihine kadar)", "logged in (until \(day))")
            }
            return L("giriş yapılmış", "logged in")
        case "out": return L("giriş yapılmamış", "not logged in")
        case "missing": return L("kurulu değil", "not installed")
        default: return command.isEmpty ? L("kurulu değil", "not installed") : L("girişi okunamadı", "its login could not be read")
        }
    }

    static func parse(_ out: String) -> [MotorInfo] {
        Tool.records(out).filter { $0.at(0) == "M" }.map { f in
            MotorInfo(name: f.at(1), label: f.at(2), command: f.at(3) == "-" ? "" : f.at(3), login: f.at(4),
                      ends: Int(f.at(5)), guarded: f.at(6) == "yes",
                      roles: f.at(7).split(separator: " ").map(String.init), inUse: f.at(8) == "yes",
                      uses: motorUses(f.at(9)))
        }
    }
}
