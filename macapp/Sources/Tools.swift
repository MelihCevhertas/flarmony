// Flarmony.app — Tools (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI

// MARK: - flarmony calls

enum Tool {
    static let home = NSHomeDirectory()
    /// ~/flarmony; until `flarmony migrate` has run the code is still in ~/cc-sched.
    static let repo: String = {
        let moved = home + "/flarmony"
        if FileManager.default.fileExists(atPath: moved + "/bin/flarmony") { return moved }
        return home + "/cc-sched"
    }()
    static let path = repo + "/bin/flarmony"

    @discardableResult
    static func run(_ args: [String], input: String? = nil) -> (code: Int32, out: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [path] + args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let inPipe = Pipe()
        if input != nil { process.standardInput = inPipe }
        do {
            try process.run()
        } catch {
            return (-1, "cannot run \(path): \(error.localizedDescription)")
        }
        if let text = input {
            inPipe.fileHandleForWriting.write(Data(text.utf8))
            try? inPipe.fileHandleForWriting.close()
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    /// `flarmony snapshot` (W2): its sections in order — "@@<name>[ <arg>]" opens one, "@@end" closes the output. Nil
    /// when the output was cut off before "@@end" (then the app reads command by command).
    static func sections(_ out: String) -> [(name: String, arg: String, body: String)]? {
        var res: [(name: String, arg: String, body: String)] = []
        var name: String? = nil, arg = "", body: [Substring] = []
        func close() {
            if let n = name { res.append((n, arg, body.isEmpty ? "" : body.joined(separator: "\n") + "\n")) }
        }
        for line in out.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("@@") {
                close()
                let head = line.dropFirst(2)
                if head == "end" { return res }
                let parts = head.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
                name = String(parts.first ?? ""); arg = parts.count > 1 ? String(parts[1]) : ""; body = []
            } else if name != nil {
                body.append(line)
            }
        }
        return nil
    }

    static func records(_ out: String) -> [[String]] {
        out.split(separator: "\n").map { line in
            line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        }
    }
}

// MARK: - How often the app reads (3.0.108)

/// The owner, 12 Dec 2026: Flarmony.app kept the Mac hot all night with its screen off. It read `flarmony snapshot`
/// (~4,000 processes, 4 seconds of CPU on the Mac) every 15 seconds and seven more commands every minute, whoever could
/// see it. Now the 15-second look is stat alone, on the paths `flarmony watch` names (the snapshot's @@watch): the
/// snapshot is read again when one of them changed, and by the clock only as often as someone can see the app.
enum Presence: Equatable {
    case window    // the main window is on an awake screen
    case menuBar   // the screens are awake but the window is not seen: only the menu bar is
    case away      // the screens sleep or are locked, or another user's session is in front
}

/// The snapshot's @@watch section: "w|<path>" (any change there), "a|<path>" (a questions file).
struct Watch: Equatable {
    var all: [String] = []
    var asks: [String] = []

    static func parse(_ body: String) -> Watch {
        var w = Watch()
        for line in body.split(separator: "\n") {
            guard line.count > 2, let kind = line.first, line.dropFirst().first == "|" else { continue }
            let path = String(line.dropFirst(2))   // a path may hold "|" itself: it is the rest of the line
            switch kind {
            case "a": w.asks.append(path); w.all.append(path)
            case "w": w.all.append(path)
            default: break
            }
        }
        return w
    }

    /// Each path's modification time and size, "-" when it is not there: two looks differ when something changed.
    static func stamp(_ paths: [String]) -> String {
        var out = ""
        for p in paths {
            var st = stat()
            if stat(p, &st) == 0 {
                out += "\(p)|\(st.st_mtimespec.tv_sec).\(st.st_mtimespec.tv_nsec)|\(st.st_size)\n"
            } else {
                out += "\(p)|-\n"
            }
        }
        return out
    }
}

/// What one 15-second look starts. The window: the snapshot when a watched path changed, else every minute, and the
/// window's own commands (tokens, limits, tasks, lessons, stats, score, the open project's work) when a watched path
/// changed (at most once a minute), else every five minutes (3.0.109: every minute before, with nothing changed). Only
/// the menu bar: the snapshot when a watched path changed (at most once a minute), else every five minutes, and the
/// menu's limit line every five.
/// Away: only a changed questions file reads it (a high-risk question still reaches the owner at once); the rest is read
/// when the screens wake. A flarmony without @@watch is read every look, as before.
struct PollPlan: Equatable {
    var snapshot = false
    var usage = false
    var quota = false

    static let windowEvery: TimeInterval = 60
    static let menuEvery: TimeInterval = 300
    static let usageEvery: TimeInterval = 60       // the window's commands at most this often, on a change
    static let usageIdleEvery: TimeInterval = 300  // … and this often with nothing changed (3.0.109)
    static let quotaEvery: TimeInterval = 300

    static func decide(_ p: Presence, watched: Bool, changed: Bool, askChanged: Bool,
                       sinceSnapshot: TimeInterval, sinceUsage: TimeInterval, sinceQuota: TimeInterval) -> PollPlan {
        var plan = PollPlan()
        switch p {
        case .window:
            plan.snapshot = !watched || changed || sinceSnapshot >= windowEvery
            plan.usage = (changed && sinceUsage >= usageEvery) || sinceUsage >= usageIdleEvery
        case .menuBar:
            plan.snapshot = !watched || (changed && sinceSnapshot >= windowEvery) || sinceSnapshot >= menuEvery
            plan.quota = sinceQuota >= quotaEvery
        case .away:
            plan.snapshot = watched ? askChanged : sinceSnapshot >= menuEvery
        }
        return plan
    }
}

extension Array where Element == String {
    func at(_ index: Int) -> String { index < count ? self[index] : "" }
    func int(_ index: Int) -> Int? { Int(at(index)) }
}

func fmtDur(_ seconds: Int?) -> String {
    guard let s = seconds, s >= 0 else { return "–" }
    if s < 60 { return L("\(s) sn", "\(s) s") }
    if s < 3600 { return L("\(s / 60) dk", "\(s / 60) min") }
    return L("\(s / 3600) sa \(s % 3600 / 60) dk", "\(s / 3600) h \(s % 3600 / 60) min")
}

func shellQuote(_ s: String) -> String {
    "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

/// 1.2M, 21k, 9.5k, 812
func fmtTok(_ n: Int) -> String {
    if n >= 999_500 { return String(format: "%.1fM", Double(n) / 1_000_000) }
    if n >= 9_950 { return String(format: "%.0fk", Double(n) / 1_000) }
    if n >= 1_000 { return String(format: "%.1fk", Double(n) / 1_000) }
    return "\(n)"
}

// MARK: - The app's identity

/// The app's bundle id is com.letsworktr.flarmony since 3.0.72 (the owner's decision, 4 Dec 2026: the domain of Let's
/// Work), local.melihcevhertas.flarmony before. Its settings live under the id, so the first start under the new one
/// copies them from the old one (language, look, the cards' order, the questions page, the window's place): each only
/// where the new id has none, and only once ("movedFrom"). The preview app keeps its own.
enum Identity {
    static let id = "com.letsworktr.flarmony"
    static let old = "local.melihcevhertas.flarmony"
    @discardableResult
    static func moveSettings(_ d: UserDefaults = .standard, domain: String? = Bundle.main.bundleIdentifier,
                             from src: [String: Any]? = UserDefaults.standard.persistentDomain(forName: Identity.old),
                             current: String? = Bundle.main.bundleIdentifier) -> Int {
        guard current == Identity.id, let name = domain, d.string(forKey: "movedFrom") == nil else { return 0 }
        let mine = d.persistentDomain(forName: name) ?? [:]
        var n = 0
        for (k, v) in src ?? [:] where mine[k] == nil {
            d.set(v, forKey: k)
            n += 1
        }
        d.set(Identity.old, forKey: "movedFrom")
        return n
    }
}

/// Flarmony counts hours and days in its own zone (3.0.71): the brief's cfg|tz_offset (policy.conf TZ_OFFSET_SEC, else
/// the Mac's own), registered by the model as "tzOffset" (never written); before the first brief, the Mac's own.
var localZone: TimeZone {
    if let o = UserDefaults.standard.object(forKey: "tzOffset") as? Int, let z = TimeZone(secondsFromGMT: o) { return z }
    return .current
}

func localDay(_ date: Date = Date()) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = localZone
    f.dateFormat = "yyyy-MM-dd"
    return f.string(from: date)
}

func localHour(_ date: Date = Date()) -> Int {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = localZone
    return cal.component(.hour, from: date)
}

/// The last n days in Flarmony's zone, oldest first, today last.
func lastDays(_ n: Int) -> [String] {
    (0..<n).reversed().map { localDay(Date().addingTimeInterval(-Double($0) * 86400)) }
}

func nowEpoch() -> Int { Int(Date().timeIntervalSince1970) }
