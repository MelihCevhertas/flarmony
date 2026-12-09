// Flarmony.app — TimelineData (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI

// MARK: - Timeline data (flarmony timeline)

struct TLItem: Identifiable {
    let id: Int
    let kind: String          // T task, L heavy lock held, W waited for it, V reviewer run, M marker
    let project: String
    let label: String         // task, task · step, or the marker's detail
    let start: Date
    let end: Date
    let open: Bool            // still going
    let status: String        // a task's status; a marker's kind (held, limit, incomplete)
    var color: Color = .gray
}

struct TLLimit: Identifiable {
    let id: Int
    let time: Date
    let five: Double
    let week: Double
}

struct TimelineData {
    var from = Date().addingTimeInterval(-12 * 3600)
    var to = Date()
    var items: [TLItem] = []
    var limits: [TLLimit] = []
    var loaded = false

    func of(_ kind: String) -> [TLItem] { items.filter { $0.kind == kind } }

    var tasksDone: Int { of("T").filter { $0.status == "done" }.count }
    var tasksOther: Int { of("T").filter { !$0.open && $0.status != "done" && $0.status != "requeued" }.count }   // 3.0.59
    var heavySeconds: Int { of("L").reduce(0) { $0 + Int($1.end.timeIntervalSince($1.start)) } }
    var waitSeconds: Int { of("W").reduce(0) { $0 + Int($1.end.timeIntervalSince($1.start)) } }
    var reviewerRuns: Int { of("V").count }

    static func parse(_ out: String, lanes: [String]) -> TimelineData {
        var d = TimelineData()
        d.loaded = true
        var n = 0
        func date(_ s: String) -> Date? { Int(s).map { Date(timeIntervalSince1970: TimeInterval($0)) } }
        for f in Tool.records(out) {
            n += 1
            let kind = f.at(0)
            if kind == "tl" {
                if let a = date(f.at(1)) { d.from = a }
                if let b = date(f.at(2)) { d.to = b }
                continue
            }
            if kind == "U" {
                if let t = date(f.at(1)) {
                    d.limits.append(TLLimit(id: n, time: t, five: num(f.at(2)) ?? 0, week: num(f.at(3)) ?? 0))
                }
                continue
            }
            let project = f.at(1)
            guard lanes.contains(project) else { continue }
            switch kind {
            case "T":
                guard let s = date(f.at(3)) else { continue }
                let e = date(f.at(4))
                d.items.append(TLItem(id: n, kind: "T", project: project, label: f.at(2), start: max(s, d.from),
                                      end: e ?? d.to, open: e == nil, status: f.at(5)))
            case "L", "W":
                guard let s = date(f.at(4)) else { continue }
                let e = date(f.at(5))
                d.items.append(TLItem(id: n, kind: kind, project: project, label: f.at(2) + " · " + f.at(3),
                                      start: max(s, d.from), end: e ?? d.to, open: e == nil, status: ""))
            case "V":
                guard let s = date(f.at(2)) else { continue }
                let e = date(f.at(3))
                d.items.append(TLItem(id: n, kind: "V", project: project, label: "reviewer", start: max(s, d.from),
                                      end: e ?? d.to, open: e == nil, status: ""))
            case "M":
                guard let t = date(f.at(2)) else { continue }
                d.items.append(TLItem(id: n, kind: "M", project: project, label: f.at(4), start: t, end: t,
                                      open: false, status: f.at(3)))
            default:
                break
            }
        }
        return d
    }
}

/// What the timeline shows (3.0.94; the owner, 6 Dec 04:15: a click on a legend entry hides it or shows it again).
/// Kept on this Mac (UserDefaults "timelineHidden"). Keys: "p:<project>" a project's lane, "k:<kind>" a kind of mark
/// (`kinds`), "u:five" / "u:week" a line of the limits chart. One project and one limit line always stay shown.
struct TimelineFilter: Equatable {
    var hidden: Set<String> = []

    static func project(_ name: String) -> String { "p:" + name }
    static let kinds = ["k:faded", "k:heavy", "k:wait", "k:review", "k:stop", "k:limit"]
    static let five = "u:five", week = "u:week"
    static let limitLines = [five, week]

    /// The legend's kind of an item, as its colour shows it (Model.loadTimeline); nil: a task bar, its project's colour.
    static func kind(_ i: TLItem) -> String? {
        switch i.kind {
        case "T": return i.open || i.status == "done" ? nil : "k:faded"
        case "L": return "k:heavy"
        case "W": return "k:wait"
        case "V": return "k:review"
        case "M": return i.status == "limit" ? "k:limit" : "k:stop"
        default: return nil
        }
    }

    func isHidden(_ key: String) -> Bool { hidden.contains(key) }

    /// The lanes left; all of them when none would be (a project hidden here may have been removed since).
    func lanes(_ all: [String]) -> [String] {
        let l = all.filter { !hidden.contains(TimelineFilter.project($0)) }
        return l.isEmpty ? all : l
    }

    /// What the chart draws: the items of the lanes left, without the hidden kinds.
    func chart(_ d: TimelineData, lanes all: [String]) -> TimelineData {
        let l = lanes(all)
        var x = d
        x.items = d.items.filter { i in l.contains(i.project) && !(TimelineFilter.kind(i).map { hidden.contains($0) } ?? false) }
        return x
    }

    /// What the numbers above it count: the lanes left, every kind (hiding a kind of mark only clears the chart).
    func counted(_ d: TimelineData, lanes all: [String]) -> TimelineData {
        let l = lanes(all)
        var x = d
        x.items = d.items.filter { l.contains($0.project) }
        return x
    }

    /// A click: hidden ↔ shown. With `keepOneOf` (the projects, the limit lines) the group's last shown entry stays:
    /// false, nothing changed.
    @discardableResult
    mutating func toggle(_ key: String, keepOneOf group: [String] = []) -> Bool {
        if hidden.contains(key) {
            hidden.remove(key)
            return true
        }
        if group.contains(key) && group.filter({ !hidden.contains($0) }) == [key] { return false }
        hidden.insert(key)
        return true
    }

    /// ⌥-click: only this entry of its group stays; on the only one shown, the whole group comes back.
    mutating func solo(_ key: String, group: [String]) {
        let others = group.filter { $0 != key }
        if !hidden.contains(key) && others.allSatisfy({ hidden.contains($0) }) {
            hidden.subtract(group)
        } else {
            hidden.remove(key)
            hidden.formUnion(others)
        }
    }

    /// How many of the timeline's own entries are hidden (projects that still exist, kinds); the limit lines apart.
    func hiddenCount(projects: [String]) -> Int {
        projects.filter { hidden.contains(TimelineFilter.project($0)) }.count + hidden.filter { $0.hasPrefix("k:") }.count
    }

    /// "Hepsini göster": every project and kind again (the limit lines keep their own choice).
    mutating func showAll() { hidden = hidden.filter { $0.hasPrefix("u:") } }
}

struct Snapshot {
    var ok = false
    var error = ""
    var now = ""
    var budget = "normal"
    var working = 0
    var maxActive = 2
    var activity = ""              // the owner's last keyboard or mouse input (brief activity|, melih| before 3.0.71)
    var askFile = "ASK_OWNER.md"   // the questions file in each reports folder (brief owner|, 3.0.68)
    var ownerLang = ""             // ASK_LANG (brief owner|, 3.0.71): the app's language until one is picked
    var tzOffset: Int? = nil       // seconds east of UTC Flarmony counts in (cfg|tz_offset, 3.0.71)
    var tzLabel = ""               // its name (cfg|tz_label)
    var lock = LockInfo()
    var queue: [QueueItem] = []
    var execs: [ExecItem] = []
    var residents: [ResidentItem] = []
    var waitsThis = 0
    var waitsLast = 0
    var macMini = false
    var recent: [EventItem] = []
    var formatVersion = 0
    var modes: [String: String] = [:]
    var runs: [String: RunInfo] = [:]
    var asksCount: [String: Int] = [:]
    var dispatchInstalled = false
    var dispatchAge: Int? = nil
    var dispatchCurrent = true   // false: an older plist without AbandonProcessGroup (runs are killed); reinstall
    var sessions: [String: SessionInfo] = [:]
    var runFails: [String: Int] = [:]
    var runFailsMax = 3
    var queues: [String: QueueInfo] = [:]
    var reviewers: [String: ReviewerRun] = [:]
    var askHour = 10
    var agyState = "none"              // the Antigravity CLI: ready (its guard proven here) | unproven | none (cfg|agy, M3)
    var motors: [MotorInfo] = []       // the AI tools here (snapshot @@motors, M5)
    var sessionHours = 2
    var messages: [String: [MessageItem]] = [:]
    var holdUntil: Int? = nil          // Claude's usage limit: nothing starts until then
    var holdMessage = ""
    var fire: [String: FireInfo] = [:]
    var backlog: [String: BacklogInfo] = [:]
    var states: [String: ProjectState] = [:]
    var attention: [AttentionItem] = []
    var pilot = PilotInfo()
    var gates: [String: GateInfo] = [:]
    var shares: [String: ShareInfo] = [:]
    var projSet: [String: ProjSet] = [:]
    var projAppraise: [String: ProjAppraise] = [:]   // each project's Codex appraisal (pa| records, 3.0.74)
    var ratePicks: [RatePick] = []     // the audit's picks of the last 7 days (rate| records; 3.0.29: who rated, its state)

    func state(_ project: String) -> ProjectState { states[project] ?? ProjectState() }
    /// The owner's language and Flarmony's zone become the app's defaults (3.0.71): registered, never written, so a
    /// language picked on the settings page stays; called before the snapshot is shown.
    func registerDefaults() {
        if !ownerLang.isEmpty { Lang.useOwner(ownerLang) }
        if let o = tzOffset { UserDefaults.standard.register(defaults: ["tzOffset": o]) }
    }
    /// "Hepsini durdur" is on (flarmony halt): nothing new starts anywhere.
    var halted: Bool { attention.contains { $0.code == "halt" } }

    static func parse(_ out: String) -> Snapshot {
        var s = Snapshot()
        s.ok = true
        for f in Tool.records(out) {
            switch f.at(0) {
            case "v":
                s.formatVersion = f.int(1) ?? 0   // brief's format (v|1, 3.0.45: read and asserted)
            case "now":
                s.now = f.at(2)
            case "budget":
                s.budget = f.at(1)
            case "slots":
                s.working = f.int(1) ?? 0
                s.maxActive = f.int(2) ?? 2
            case "activity", "melih":
                s.activity = f.at(1)
            case "owner":
                if !f.at(2).isEmpty { s.askFile = f.at(2) }
                s.ownerLang = f.at(3)
            case "lock":
                if f.at(1) == "HELD" {
                    var l = LockInfo()
                    l.held = true
                    l.project = f.at(2)
                    l.task = f.at(3)
                    l.step = f.at(4)
                    l.age = f.int(5)
                    l.refreshed = f.int(6)
                    l.flags = f.at(7) == "-" ? [] : f.at(7).split(separator: ",").map(String.init)
                    s.lock = l
                }
            case "q":
                s.queue.append(QueueItem(pos: f.at(1), project: f.at(2), task: f.at(3), step: f.at(4), prio: f.at(5),
                                         state: f.at(6), waited: f.int(7), aged: f.at(8) == "1"))
            case "x":
                s.execs.append(ExecItem(name: f.at(1), prio: f.at(2), state: f.at(3), task: f.at(4),
                                        workingFor: f.int(5), lastTick: f.int(6), interval: f.at(7),
                                        directive: f.at(8), prompt: f.at(9), noTick: f.at(10) == "1"))
            case "r":
                s.residents.append(ResidentItem(project: f.at(1), what: f.at(2), since: f.at(3), until: f.at(4),
                                                overdue: f.at(5) == "1", note: f.at(6)))
            case "w":
                s.waitsThis = f.int(1) ?? 0
                s.waitsLast = f.int(2) ?? 0
                s.macMini = f.at(3) == "1"
            case "e":
                s.recent.append(EventItem(id: s.recent.count, time: f.at(1), text: f.at(2)))
            case "m":
                s.modes[f.at(1)] = f.at(2)
            case "run":
                var r = RunInfo()
                r.state = f.at(2)
                r.detail = f.at(3)
                r.age = f.int(4)
                r.log = f.at(5) == "-" ? "" : f.at(5)
                s.runs[f.at(1)] = r
            case "asks":
                s.asksCount[f.at(1)] = f.int(2) ?? 0
            case "disp":
                s.dispatchInstalled = f.at(1) == "1"
                s.dispatchAge = f.int(2)
                s.dispatchCurrent = f.at(3) != "0"
            case "sess":
                var si = SessionInfo()
                si.running = f.at(2) == "running"
                si.pid = f.at(3)
                si.age = f.int(4)
                si.ours = f.at(5) == "1"
                si.pending = f.at(6)
                s.sessions[f.at(1)] = si
            case "rf":
                s.runFails[f.at(1)] = f.int(2) ?? 0
                s.runFailsMax = f.int(3) ?? 3
            case "rate":
                s.ratePicks.append(RatePick(project: f.at(1), task: f.at(2), rating: f.at(3) == "-" ? "" : f.at(3),
                                            by: f.at(4) == "-" ? "" : f.at(4), state: f.at(5),
                                            question: f.at(6) == "-" ? "" : f.at(6),
                                            auditor: f.at(7), model: f.at(8) == "-" ? "" : f.at(8)))
            case "pa":
                s.projAppraise[f.at(1)] = ProjAppraise.parse(f)
            case "ps":
                // second: its motor since 3.0.99 (on/off before: on was Codex)
                let sec = f.at(6) == "on" ? "codex" : (["claude", "codex", "agy"].contains(f.at(6)) ? f.at(6) : "off")
                s.projSet[f.at(1)] = ProjSet(cap: f.int(2), hours: f.at(3) == "-" ? "" : f.at(3), dryRun: f.at(4) == "1",
                                             agent: f.at(5).isEmpty ? "claude" : f.at(5), second: sec,
                                             runner: f.at(7) == "local" ? "local" : "cloud",
                                             auditor: f.at(8) == "-" ? "" : f.at(8), auditorModel: f.at(9) == "-" ? "" : f.at(9),
                                             reviewer: f.at(10) == "codex" ? "codex" : "claude", auditPct: f.int(11))
            case "qd":
                let held = f.at(3) == "-" ? "" : f.at(3)
                s.queues[f.at(1)] = QueueInfo(queued: f.int(2) ?? 0, held: held, today: f.int(4) ?? 0, cap: f.int(5) ?? 8)
            case "rv":
                s.reviewers[f.at(1)] = ReviewerRun(id: f.at(2), started: f.int(3), ended: f.int(4), summary: f.at(5))
            case "cfg":
                if f.at(1) == "ask_hour" { s.askHour = f.int(2) ?? 10 }
                if f.at(1) == "session_hours" { s.sessionHours = f.int(2) ?? 2 }
                if f.at(1) == "agy" { s.agyState = f.at(2) }
                if f.at(1) == "tz_offset" { s.tzOffset = f.int(2) }
                if f.at(1) == "tz_label" { s.tzLabel = f.at(2) }
            case "hold":
                s.holdUntil = f.int(1)
                s.holdMessage = f.at(2)
            case "msg":
                s.messages[f.at(1), default: []].append(MessageItem(id: f.at(2), time: f.at(3), state: f.at(4),
                                                                    text: multiline(f.at(5)), reply: multiline(f.at(6))))
            case "fire":
                s.fire[f.at(1)] = FireInfo(ready: f.at(2) == "1", pending: f.at(3) == "1", fired: f.int(4), busy: f.at(5) == "1")
            case "bl":
                s.backlog[f.at(1)] = BacklogInfo(open: f.int(2) ?? 0, handed: f.int(3) ?? 0)
            case "st":
                s.states[f.at(1)] = ProjectState(code: f.at(2), a: f.at(3), b: f.at(4), c: f.at(5))
            case "att":
                s.attention.append(AttentionItem(severity: f.at(1), code: f.at(2),
                                                 project: f.at(3) == "-" ? "" : f.at(3), a: f.at(4), b: f.at(5)))
            case "pilot":
                s.pilot = PilotInfo(mode: f.at(1), slots: f.int(2) ?? 2, why: f.at(3), effective: f.at(4),
                                    on: f.at(5) != "off", reserve: f.int(6) ?? 20, reserveNight: f.int(7) ?? 5,
                                    week: f.at(8) == "on")
            case "gate":
                s.gates[f.at(1)] = GateInfo(result: f.at(2), task: f.at(3) == "-" ? "" : f.at(3), command: f.at(4))
            case "share":
                s.shares[f.at(1)] = ShareInfo(target: f.int(2), estimate: num(f.at(3)))
            default:
                break
            }
        }
        return s
    }

    var activeQueue: Int { queue.filter { $0.state != "expired" }.count }

    var openAsks: Int { asksCount.values.reduce(0, +) }

    func mode(_ name: String) -> String { modes[name] ?? "interactive" }

    var hasWarning: Bool {
        if !lock.flags.isEmpty { return true }
        if residents.contains(where: { $0.overdue }) { return true }
        if runFails.values.contains(where: { $0 >= runFailsMax }) { return true }
        if queues.values.contains(where: { !$0.held.isEmpty }) { return true }
        return execs.contains(where: { $0.noTick && mode($0.name) == "interactive" })
    }

    /// Beside the menu bar icon: how many things need the owner (nothing when none).
    var menuTitle: String {
        if !ok { return "!" }
        let n = attention.filter { $0.rank <= 2 }.count
        return n > 0 ? "\(n)" : ""
    }

    var lockSummary: String {
        if !lock.held { return L("Ağır kilit boş", "Heavy lock free") }
        var t = L("Ağır kilit: \(lock.project) \(lock.task) · \(lock.step) · \(fmtDur(lock.age))", "Heavy lock: \(lock.project) \(lock.task) · \(lock.step) · \(fmtDur(lock.age))")
        if !lock.flags.isEmpty { t += " · " + lock.flags.joined(separator: ", ") }
        return t
    }
}

struct ProjectItem: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let prio: String
    let path: String
    let reports: String
    let emulator: String
    let simulator: String
    let ports: String
    let note: String
    let session: String

    var sessionRunning: Bool { session.hasPrefix("running") }

    static func parse(_ out: String) -> [ProjectItem] {
        Tool.records(out).filter { $0.at(0) == "P" }.map { f in
            ProjectItem(name: f.at(1), prio: f.at(2), path: f.at(3), reports: f.at(4), emulator: f.at(5),
                        simulator: f.at(6), ports: f.at(7), note: f.at(8), session: f.at(9))
        }
    }
}

struct ProgressInfo {
    var file = ""
    var title = ""
    var status = ""
    var age: Int? = nil
    var lines: [String] = []

    static func parse(_ out: String) -> ProgressInfo {
        var p = ProgressInfo()
        for f in Tool.records(out) {
            if f.at(0) == "T" {
                p.file = f.at(1)
                p.title = f.at(2)
                p.status = f.at(3)
                p.age = f.int(4)
            } else if f.at(0) == "L" {
                p.lines.append(f.at(1))
            }
        }
        return p
    }
}
