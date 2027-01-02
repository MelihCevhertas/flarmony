// Contract tests: the app's parsers read what flarmony itself printed during test/run_tests.sh
// (FLARMONY_CONTRACT_OUT, one file per command). Built by macapp/tests.sh with every source but App.swift.
import Foundation

var passed = 0, failed = 0
func expect(_ ok: Bool, _ name: String) {
    if ok { passed += 1; print("PASS  swift: \(name)") } else { failed += 1; print("FAIL  swift: \(name)") }
}
let dir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
// the fixtures' owner writes in Turkish (the suite's policy.conf: ASK_LANG=Turkish); the words below are checked in it
UserDefaults.standard.register(defaults: ["lang": Lang.code("Turkish"), "tzOffset": 10800])   // … and counts in Istanbul time
func fixture(_ name: String) -> String? {
    let s = try? String(contentsOfFile: dir + "/" + name + ".txt", encoding: .utf8)
    expect(s != nil && !(s ?? "").isEmpty, "\(name): flarmony wrote the fixture")
    return s
}

if let out = fixture("project-list") {
    let p = ProjectItem.parse(out)
    expect(p.contains { $0.name == "newp" && $0.prio == "3" && $0.ports == "58000-58010" && $0.note == "new one" },
           "project list: newp with its prio, ports and note")
}
if let out = fixture("snapshot") {   // W2 (3.0.78): what the app reads, in one call (flarmony snapshot)
    let s = Tool.sections(out)
    expect(s != nil, "snapshot: read whole, to its @@end")
    let names = (s ?? []).map { $0.name }
    expect(names.first == "flarmony" && names.contains("brief") && names.contains("projects")
           && names.contains("events") && names.contains("asks"), "snapshot: its sections")
    if let b = s?.first(where: { $0.name == "brief" }) {
        expect(b.arg == "0" && Snapshot.parse(b.body).ok, "snapshot: its brief reads as brief, exit status 0")
    } else { expect(false, "snapshot: a brief section") }
    if let p = s?.first(where: { $0.name == "projects" }) {
        expect(!ProjectItem.parse(p.body).isEmpty, "snapshot: its project list reads as one")
    } else { expect(false, "snapshot: a projects section") }
    expect((s ?? []).contains { $0.name == "progress" && !$0.arg.isEmpty }, "snapshot: progress, by project")
    expect(Tool.sections("@@brief 0\nv|1\n") == nil, "snapshot: an output cut before @@end is not used")
    // M5: the motors (each AI tool here, its login as last checked) and each project's roles
    if let m = s?.first(where: { $0.name == "motors" }) {
        let ms = MotorInfo.parse(m.body)
        expect(ms.contains { $0.name == "claude" && $0.guarded } && ms.contains { $0.name == "codex" && !$0.guarded },
               "snapshot: the motors, Claude Code with its guard, Codex without")
    } else { expect(false, "snapshot: a motors section") }
    // 3.0.108: what the app watches between two snapshots (stat alone)
    if let w = s?.first(where: { $0.name == "watch" }) {
        let ws = Watch.parse(w.body)
        expect(ws.all.contains { $0.hasSuffix("/events.log") }, "snapshot: the watch list holds the events log")
        expect(!ws.asks.isEmpty && ws.asks.contains { $0.hasSuffix("/ASK_DENIZ.md") }
               && ws.asks.allSatisfy { ($0.hasSuffix("/ASK_DENIZ.md") || $0.contains("/asks_seen/")) && ws.all.contains($0) },
               "snapshot: … and each project's questions file and what was shown of it (3.0.146), as a| (also among all)")
    } else { expect(false, "snapshot: a watch section") }
}
do {   // 3.0.108: the 15-second look is stat on the watched paths; a change, a coming and a missing path all show
    let w = Watch.parse("w|/a\na|/b|c\nx|/y\nw\n")
    expect(w.all == ["/a", "/b|c"] && w.asks == ["/b|c"], "watch: w| and a| records, a path with | stays whole, others skipped")
    let d = NSTemporaryDirectory() + "flarmony-watch-\(getpid())"
    try? FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true)
    let f = d + "/ASK_DENIZ.md", g = d + "/none"
    try? "a\n".write(toFile: f, atomically: false, encoding: .utf8)
    let s1 = Watch.stamp([f, g])
    expect(s1.contains("\(g)|-\n"), "watch: a path that is not there is stamped as such")
    expect(Watch.stamp([f, g]) == s1, "watch: two looks with nothing changed are the same")
    try? "ab\n".write(toFile: f, atomically: false, encoding: .utf8)
    let s2 = Watch.stamp([f, g])
    expect(s2 != s1, "watch: a changed file is a change")
    try? "x".write(toFile: g, atomically: false, encoding: .utf8)
    expect(Watch.stamp([f, g]) != s2, "watch: a file that comes is a change")
    try? FileManager.default.removeItem(atPath: d)
}
do {   // 3.0.108 (the owner, 12 Dec: the Mac ran hot all night with its screen off): what one look reads, by who sees it
    func plan(_ p: Presence, changed: Bool = false, ask: Bool = false, snap: Double, usage: Double = 0, quota: Double = 0,
              watched: Bool = true) -> PollPlan {
        PollPlan.decide(p, watched: watched, changed: changed, askChanged: ask, sinceSnapshot: snap, sinceUsage: usage, sinceQuota: quota)
    }
    expect(!plan(.window, snap: 20).snapshot && plan(.window, snap: 60).snapshot && plan(.window, changed: true, snap: 15).snapshot,
           "poll: the window reads the snapshot on a change, else every minute")
    expect(plan(.window, changed: true, snap: 20, usage: 60).usage && !plan(.window, changed: true, snap: 20, usage: 30).usage
           && !plan(.window, snap: 20, quota: 600).quota,
           "poll: … and its own commands on a change, at most once a minute")
    expect(!plan(.window, snap: 20, usage: 60).usage && !plan(.window, snap: 20, usage: 299).usage && plan(.window, snap: 20, usage: 300).usage,
           "poll: … with nothing changed, its own commands every five minutes (3.0.109)")
    expect(!plan(.menuBar, changed: true, snap: 30).snapshot && plan(.menuBar, changed: true, snap: 60).snapshot
           && !plan(.menuBar, snap: 299).snapshot && plan(.menuBar, snap: 300).snapshot,
           "poll: only the menu bar: a change at most once a minute, else every five minutes")
    expect(!plan(.menuBar, snap: 20, usage: 3600).usage && plan(.menuBar, snap: 20, quota: 300).quota && !plan(.menuBar, snap: 20, quota: 200).quota,
           "poll: … the window's commands not at all, the menu's limit line every five minutes")
    let away = plan(.away, changed: true, snap: 86400, usage: 86400, quota: 86400)
    expect(!away.snapshot && !away.usage && !away.quota, "poll: away (screens asleep or locked): nothing, however long")
    expect(plan(.away, changed: true, ask: true, snap: 20).snapshot, "poll: … but a changed questions file is read at once")
    expect(plan(.window, snap: 15, watched: false).snapshot && plan(.menuBar, snap: 15, watched: false).snapshot,
           "poll: a flarmony with no watch list is read every look, as before")
}
if let out = fixture("progress") {
    let p = ProgressInfo.parse(out)
    expect(p.file == "task_N1.md" && p.title == "Task N1 — a test" && p.status == "in progress", "progress: file, title, status")
    expect(p.lines.count == 2 && p.lines.contains("10:05 UTC — two / half"), "progress: the last two Progress lines, | made /")
}
if let out = fixture("asks") {
    let a = AskItem.parse(out)
    expect(a.contains { $0.qid == "Q6" && $0.question == "Türkçe alanlar mı?" && $0.state == "replied" },
           "asks: a Turkish question, replied")
    expect(a.contains { $0.qid == "Q7" && $0.question.hasPrefix("Plain text only") }, "asks: a question without fields")
    expect(a.allSatisfy { $0.project == "qrdump" }, "asks: every record has its project")
    expect(a.allSatisfy { !$0.held }, "asks: none held (no question hours in that state)")
}
if let out = fixture("asks-held") {   // 3.0.38 (Codex): a held question, from what the CLI printed
    let a = AskItem.parse(out)
    let q1 = a.first { $0.qid == "Q1" }, q2 = a.first { $0.qid == "Q2" }
    expect(q1?.held == true && q1?.heldUntil != nil && q1?.shownAt == nil && q1?.risk == "low",
           "asks: a question held for its hour, with that hour")
    expect(q2?.held == false && q2?.shownAt != nil && q2?.risk == "high", "asks: … a high-risk one shown at once")
}
expect(AppraiseStatus.parse("WAITING 20261129T005907Z-7ba55f401d28 (for the next dispatch)\n").state == "WAITING", "appraise status: waiting")
if let out = fixture("brief") {
    let s = Snapshot.parse(out)
    expect(s.ok, "brief: parsed as a snapshot")
    expect(s.fire["gamma"] != nil, "brief: the fire record of gamma")
    expect(!s.states.isEmpty, "brief: project states (st| records)")
    expect(s.projSet.count == 3, "brief: every project's limits (ps| records)")
    expect(s.projSet.values.allSatisfy { $0.agent == "claude" && $0.second == "off" && $0.runner == "cloud" },
           "brief: agent claude, no second opinion, the reviewer in the cloud (ps| fields 5-7)")
    expect(s.projSet.values.allSatisfy { $0.auditor == "codex" && $0.auditorModel.isEmpty && $0.auditPct == 5 },
           "brief: each project's auditor, Codex as the weekly one was (3.0.99: moved into the project), its share 5% (ps| fields 8-9, 12)")
    expect(!s.halted, "brief: not halted")
    // 3.0.71: the suite's owner (Turkish, Istanbul time) and the owner's last input (activity|, melih| before)
    expect(s.ownerLang == "Turkish" && s.tzOffset == 10800 && s.tzLabel == "Istanbul", "brief: the owner's language and Flarmony's zone")
    expect(!s.activity.isEmpty, "brief: the owner's last input (activity|)")
}
if let out = fixture("brief-gate") {   // 3.0.40: the gate| and share| records too
    let s = Snapshot.parse(out)
    expect(s.gates["gamma"]?.result == "running" && s.gates["gamma"]?.task == "G93" && s.gates["gamma"]?.command.contains("sleep 31") == true,
           "brief: a running gate, its task and its command (gate| record)")
    expect(s.shares["gamma"] != nil, "brief: gamma's weekly share (share| record)")
}
// 3.0.41 ("assert the remaining record formats"): every brief record the CLI printed reaches the snapshot,
// keyed where it has a key, in each of the three brief fixtures
for name in ["brief", "brief-gate", "brief-audit", "brief-audit-proj", "brief-appraise"] {
    guard let out = fixture(name) else { continue }
    let s = Snapshot.parse(out)
    var kinds = Set<String>()
    for f in Tool.records(out) {
        let k = f.at(0), p = f.at(1)
        var ok = true
        switch k {
        case "now": ok = s.now == f.at(2)
        case "budget": ok = s.budget == p
        case "slots": ok = s.working == (f.int(1) ?? 0)
        case "activity", "melih": ok = s.activity == p
        case "owner": ok = s.askFile == f.at(2) && !f.at(2).isEmpty && s.ownerLang == f.at(3)   // its file (3.0.68), language (3.0.71)
        case "q": ok = s.queue.contains { $0.project == f.at(2) && $0.task == f.at(3) }
        case "x": ok = s.execs.contains { $0.name == p }
        case "r": ok = s.residents.contains { $0.project == p }
        case "w": ok = s.waitsThis == (f.int(1) ?? 0)
        case "m": ok = s.modes[p] == f.at(2)
        case "run": ok = s.runs[p] != nil
        case "asks": ok = s.asksCount[p] == (f.int(2) ?? 0)
        case "disp": ok = s.dispatchInstalled == (p == "1")
        case "sess": ok = s.sessions[p] != nil
        case "rf": ok = s.runFails[p] == (f.int(2) ?? 0)
        case "rate": ok = s.ratePicks.contains { $0.project == p && $0.task == f.at(2) }
        case "ps": ok = s.projSet[p] != nil
        case "pa": ok = s.projAppraise[p]?.state == f.at(3) && s.projAppraise[p]?.every == f.int(2)   // 3.0.74
                && s.projAppraise[p]?.score == f.int(5) && s.projAppraise[p]?.failAt == f.int(10)
        case "qd": ok = s.queues[p]?.queued == (f.int(2) ?? 0)
        case "rv": ok = s.reviewers[p]?.id == f.at(2) && s.reviewers[p]?.started == f.int(3) && s.reviewers[p]?.ended == f.int(4)
                && s.reviewers[p]?.summary == f.at(5)   // every field (3.0.43: rv| had no field checks)
        case "hold": ok = s.holdUntil == f.int(1)
        case "msg": ok = s.messages[p]?.contains { $0.id == f.at(2) } == true
        case "fire": ok = s.fire[p] != nil
        case "bl": ok = s.backlog[p]?.open == (f.int(2) ?? 0)
        case "st": ok = s.states[p]?.code == f.at(2)
        case "att": ok = s.attention.contains { $0.code == f.at(2) }
        case "pilot": ok = s.pilot.mode == p
        case "gate": ok = s.gates[p]?.result == f.at(2)
        case "total": ok = f.count == 11 && f.int(2) != nil   // 3.0.135: shown by the Flutter app only (this one retires)
        case "access": ok = f.int(2) != nil   // 3.0.144: these two are shown by the Flutter app only
        case "setup": ok = ["0", "1"].contains(f.at(2))
        case "share": ok = s.shares[p]?.target == f.int(2) && s.shares[p]?.estimate == num(f.at(3))   // its values (3.0.43)
        // 3.0.43 (cfg| passed through "default"): every kind has its check, and an unknown kind fails
        // every cfg key with its value, codex_executor too (3.0.52: an unknown key passed)
        case "cfg":
            switch p {
            case "ask_hour": ok = s.askHour == (f.int(2) ?? 10)
            case "session_hours": ok = s.sessionHours == (f.int(2) ?? 2)
            case "agy": ok = s.agyState == f.at(2) && ["ready", "unproven", "none"].contains(f.at(2))   // M3
            case "tz_offset": ok = s.tzOffset == f.int(2) && f.int(2) != nil   // the zone it counts in (3.0.71)
            case "tz_label": ok = s.tzLabel == f.at(2) && !f.at(2).isEmpty
            default: ok = false
            }
        case "lock": ok = s.lock.held == (p == "HELD") && (p != "HELD" || (s.lock.project == f.at(2) && s.lock.task == f.at(3)))
        case "e": ok = s.recent.contains { $0.time == f.at(1) && $0.text == f.at(2) }
        case "v": ok = s.formatVersion == (f.int(1) ?? 0) && s.formatVersion == 1   // the format this app reads (3.0.45)
        default: ok = false
        }
        if !ok { expect(false, "brief (\(name)): the \(k)| record of \(p) reaches the snapshot (or the app does not read \(k)| at all)") }
        kinds.insert(k)
    }
    expect(kinds.count >= 10, "brief (\(name)): \(kinds.count) kinds of records checked")
}
if let out = fixture("quota") {
    let q = QuotaInfo.parse(out)
    expect(q.windows["five_hour"]?.used == 37, "quota: 5-hour window 37%")
    expect(q.windows["seven_day"]?.used == 58.5, "quota: weekly window 58.5%")
    expect(q.shares["seven_day"]?.contains { $0.project == "letswork" } == true, "quota: letswork's weekly share")
    expect(q.other["seven_day"] == 33.7, "quota: weekly other 33.7%")
    // 3.0.57 (the quota calibration record was not asserted): every record kind and field the CLI writes
    expect(q.okAt == 1794823200 && q.triedAt == 1794823200 && q.error == "-" && q.plan == "max" && !q.failed, "quota: the reading (Q| times, no error, the plan)")
    expect(q.windows["five_hour"]?.reset == 1794830400 && q.windows["seven_day_opus"]?.used == 12, "quota: a window's reset and the Opus window (W|)")
    expect(q.windowUSD == 4 && q.weekUSD == 40 && q.calibrated == 1, "quota: the calibration (K| 5-hour and week in dollars, one closed window)")
    expect(q.share("letswork", in: "five_hour")?.usd == 1 && q.share("letswork", in: "five_hour")?.pct == 25, "quota: a project's share in dollars and % (P|)")
    expect(q.shares["seven_day"]?.first?.project == "qrdump", "quota: the shares, the largest first")
    expect(Set(Tool.records(out).map { $0.at(0) }).isSubset(of: ["Q", "W", "K", "P", "O", "E", "T", "CQ", "CW"]), "quota: no record kind the app does not read")
}
if let out = fixture("quota-est") {
    let q = QuotaInfo.parse(out)
    expect(q.estimates["five_hour"] != nil && q.estimates["seven_day"] != nil, "quota: the local estimates (E| records)")
    expect((q.estimates["seven_day"] ?? -1) >= 0 && (q.estimates["seven_day"] ?? 101) <= 100, "quota: an estimate is a %")
    expect(q.error == "login-expired" && q.failed && q.calibrated == 2 && q.windowUSD == 6, "quota: a failed reading and a second calibration (Q|, K|)")
}
if let out = fixture("score") {
    let s = ScoreInfo.parse(out)
    let g = s.rows["gamma"]
    expect(g?.done == 2 && g?.tasks == 3 && g?.success == 66, "score: gamma 2/3 done, 66% success")
    expect(g?.accepted == 1 && g?.rejected == 1 && g?.acceptRate == 50 && g?.cameBack == 2 && g?.shipped == 0,   // 3.0.11: G1 was rejected once; 3.0.15: no commits, so not shipped
           "score: accepted, rejected, came back, shipped")
    expect(g?.queueHours == 1.5 && g?.runs == 3 && g?.emptyRuns == 1, "score: queue hours, reviewer runs")
    expect(g?.back7 == 0 && g?.seen7 == 0, "score: the 7-day return over fully seen tasks (3.0.34): none here")
    let more = ScoreInfo.parse("S|gamma|2|3|66|1|1|50|2|0|1.5|2|1|1|3|1|0|0|0|0|0|0|1|2\n")
    expect(more.rows["gamma"]?.back7 == 1 && more.rows["gamma"]?.seen7 == 2, "score: … its two fields read")
    expect(s.rows["qrdump"]?.success == nil && s.total.done == 2, "score: a project with nothing; the total")
}
// 3.0.29: the weekly auditor — the picks with who rated them, the auditor, the AI's part of the ratings
if let out = fixture("brief-audit") {
    let s = Snapshot.parse(out)
    expect(s.ratePicks.count == 3 && s.ratePicks.allSatisfy { $0.project == "gamma" }, "brief: the picks of the last 7 days (rate|)")
    expect(s.ratePicks.contains { isOwner($0.by) && $0.state == "done" && !$0.rating.isEmpty }, "brief: a pick the owner rated")
    expect(s.ratePicks.allSatisfy { $0.question.isEmpty || $0.question.hasPrefix("Q") }, "brief: a pick's question, if any")
    expect(s.projSet["gamma"]?.auditor == "codex" && s.projSet["gamma"]?.auditPct == 100, "brief: gamma's own auditor and share (ps|…|codex|-|…|100, 3.0.99)")
    expect(s.ratePicks.allSatisfy { $0.auditor == "codex" && $0.model.isEmpty }, "brief: who rates each pick, its project's auditor (rate| fields 7-8, 3.0.73)")
}
if let out = fixture("brief-audit-proj") {   // 3.0.73: a project's own auditor, as the CLI printed it
    let s = Snapshot.parse(out)
    expect(s.projSet["gamma"]?.auditor == "codex" && s.projSet["gamma"]?.auditorModel == "gpt-proj-1", "brief: gamma's own auditor and model (ps|…|codex|gpt-proj-1)")
    expect(s.projSet["qrdump"]?.auditor == "off", "brief: qrdump's audit off (ps|…|off|-)")
    expect(s.ratePicks.contains { $0.project == "gamma" && $0.auditor == "codex" && $0.model == "gpt-proj-1" }, "brief: a gamma pick rated by its own model")
}
do {   // 3.0.73: every value of a pick's auditor
    let s = Snapshot.parse("v|1\nrate|gamma|A1|-|-|off|-|off|-\nrate|gamma|A2|-|-|todo|-|owner|-\nps|gamma|-|-|0|claude|off|cloud|off|-\n")
    expect(s.ratePicks.first?.state == "off" && s.ratePicks.first?.auditor == "off", "brief: a pick whose project's audit is off")
    expect(s.ratePicks.last?.auditor == "owner", "brief: a pick its project's owner rates")
    expect(s.projSet["gamma"]?.auditor == "off", "brief: ps| auditor off")
    let old = Snapshot.parse("v|1\nrate|gamma|A1|-|-|queued|-\nps|gamma|-|-|0|claude|off|cloud\n")
    expect(old.ratePicks.first?.auditor == "" && old.projSet["gamma"]?.auditor == "", "brief: a brief before 3.0.73 (no auditor fields) still reads")
}
if let out = fixture("brief-appraise") {   // 3.0.74: a project's Codex appraisal, as the CLI printed it
    let s = Snapshot.parse(out)
    let g = s.projAppraise["gamma"]
    expect(g?.every == 7 && g?.state == "idle" && g?.score == 71 && g?.high == 3 && g?.doneAt != nil,
           "brief: gamma's appraisal every 7 days, its last score 71 and 3/9 at 85+ (pa|)")
    expect(g?.file.hasSuffix(".md") == true && g?.file.contains("/appraise/gamma/") == true && g?.failReason == "",
           "brief: … its report, no failure after it")
    expect(s.projAppraise["qrdump"]?.every == nil && s.projAppraise["qrdump"]?.failReason == "no-git",
           "brief: qrdump: no interval, its last try failed (no git)")
}
if let out = fixture("pappraise-status") {
    let a = AppraiseStatus.parse(out)
    expect(a.state == "DONE" && a.score == "71" && a.high == "3/9" && a.file.contains("/appraise/gamma/"),
           "appraise status --project: done, its score, 3/9 at 85+, its report (3.0.74)")
}
do {   // 3.0.74: every value of a pa| record
    let s = Snapshot.parse("v|1\npa|gamma|off|running|gpt-x|-|-|-|-|-|-\npa|qrdump|30|waiting|-|64|2|1796000000|/s/a.md|rc-3|1796100000\n")
    expect(s.projAppraise["gamma"]?.every == nil && s.projAppraise["gamma"]?.state == "running" && s.projAppraise["gamma"]?.model == "gpt-x"
           && s.projAppraise["gamma"]?.score == nil, "brief: pa| off, running, its model, no score yet")
    let q = s.projAppraise["qrdump"]
    expect(q?.every == 30 && q?.state == "waiting" && q?.model == "" && q?.score == 64 && q?.high == 2 && q?.file == "/s/a.md"
           && q?.failReason == "rc-3" && q?.failAt == 1796100000, "brief: pa| every 30 days, waiting, a score and a later failure")
    expect(appraiseReason("rc-3") == "Codex hata verdi (3)" && appraiseReason("no-git") == "projede git commit'i yok",
           "appraisal: why it failed, in words")
    let ev = HumanEvent.from(EventItem(id: 0, time: "", text: "APPRAISE-END id=20261204T010000Z-ab12 project=gamma score=71 high=3"))
    expect(ev.text == "Codex gamma projesine 71/100 verdi, 3/9 kriter 85+", "events: a project's appraisal in words (3.0.74)")
    let rq = HumanEvent.from(EventItem(id: 0, time: "", text: "APPRAISE-REQUESTED id=20261204T010000Z-ab12 project=gamma via=schedule"))
    expect(rq.text == "gamma için Codex puanlaması istendi (otomatik, gece)", "events: … asked for by its interval")
    let sk = HumanEvent.from(EventItem(id: 0, time: "", text: "REVIEWER-SKIPPED project=gamma why=quick skips=3 verdict=IDLE-reason-backlog-waiting"))
    expect(sk.text == "reviewer'a iş yoktu, Claude açılmadı (IDLE reason backlog waiting)", "events: a reviewer turn with nothing to do (3.0.75)")
}
do {   // 3.0.53 (the owner, 30 Nov): a limit that resets soon, or that the pace does not fill, is not asked about
    expect(!quotaWorthAsking(used: 97, reset: 10_600, span: 18000, now: 10_000), "quota: 97% with 10 minutes left: not asked")
    expect(quotaWorthAsking(used: 90, reset: 13_600, span: 18000, now: 10_000), "quota: 90% after 1 hour of 5: asked (it fills)")
    expect(!quotaWorthAsking(used: 82, reset: 11_800, span: 18000, now: 10_000), "quota: 82% with 30 minutes left at its pace: not asked")
    expect(quotaWorthAsking(used: 85, reset: 2 * 86400, span: 604800, now: 0), "quota: weekly 85% with 2 days left: asked")
}
do {   // M5: the reviewer motor of a project's settings; 3.0.99: no cfg|codex_* switches, every role's motor in ps|
    let r = Snapshot.parse("v|1\nps|gamma|-|-|0|codex|claude|local|agy|-|codex|20\nps|qd|-|-|0|claude|on|cloud|owner|-|claude\n")
    expect(r.projSet["gamma"]?.agent == "codex" && r.projSet["gamma"]?.second == "claude" && r.projSet["gamma"]?.auditor == "agy"
           && r.projSet["gamma"]?.reviewer == "codex" && r.projSet["gamma"]?.auditPct == 20, "brief: ps| every role's motor and the audit share (3.0.99)")
    expect(r.projSet["qd"]?.second == "codex" && r.projSet["qd"]?.auditPct == nil, "brief: an older ps| (second on: Codex, no share)")
    let u = MotorInfo.parse("M|codex|Codex|/x/codex|in|-|no|executor reviewer second-opinion auditor appraisal|yes|executor:2 reviewer:0 second:1 auditor:6 appraisal:1\n")
    expect(u.first?.uses["executor"] == 2 && u.first?.uses["auditor"] == 6 && u.first?.can("second-opinion") == true && u.first?.installed == true,
           "motors: what each does here (M| field 10, 3.0.99)")
    expect(motorUseText(u[0]) == "Şu an: 2 projede görevler, 1 projede ikinci görüş, 6 projede denetim, 1 projede puanlama.",
           "motors: … in words")
    let sec = HumanEvent.from(EventItem(id: 0, time: "", text: "SECOND-START project=gamma task=G9 motor=claude"))
    expect(sec.text == "G9 için Claude Code ikinci görüş veriyor", "events: a second opinion names its tool (3.0.99)")
    let old = HumanEvent.from(EventItem(id: 0, time: "", text: "SECOND-START project=gamma task=G9"))
    expect(old.text == "G9 için Codex ikinci görüş veriyor", "events: … Codex before 3.0.99")
    let mv = HumanEvent.from(EventItem(id: 0, time: "", text: "AUDIT-MOVED projects=gamma,qd auditor=codex model=gpt-x pct=5"))
    expect(mv.text.hasPrefix("haftalık denetçi (Codex) projelerin kendi ayarına taşındı"), "events: the weekly auditor moved into the projects")
    expect(Snapshot.parse("v|1\nps|gamma|-|-|0|claude|off|local|-|-|codex\n").projSet["gamma"]?.reviewer == "codex",
           "brief: ps| reviewer codex")
    expect(Snapshot.parse("v|1\nps|gamma|-|-|0|claude|off|cloud|-|-\n").projSet["gamma"]?.reviewer == "claude",
           "brief: a ps| before M5: the reviewer is Claude")
    let m = MotorInfo.parse("M|claude|Claude Code|/x/claude|in|1796000000|yes|executor reviewer auditor|yes\nM|codex|Codex|-|missing|-|no|executor reviewer|no\nR|gamma|claude|claude|codex|-|cloud\n")
    expect(m.count == 2 && m[0].ends == 1796000000 && m[0].ok && m[0].roles.contains("auditor") && m[1].command.isEmpty
           && m[1].ok && !m[1].inUse, "motors: M| records read, R| left out")
    expect(!MotorInfo.parse("M|codex|Codex|/x/codex|out|-|no|executor|yes\n")[0].ok, "motors: one in use and logged out is not ok")
}
do {   // M3: the Antigravity CLI's state reaches the snapshot; none when the brief has no line
    expect(Snapshot.parse("v|1\ncfg|agy|ready\n").agyState == "ready", "brief: cfg|agy|ready: Antigravity offered")
    expect(Snapshot.parse("v|1\ncfg|agy|unproven\n").agyState == "unproven", "brief: cfg|agy|unproven")
    expect(Snapshot.parse("v|1\n").agyState == "none", "brief: no cfg|agy: none")
}
if let out = fixture("brief-audit-model") {   // 3.0.48: an auditor with a model reaches the snapshot
    let s = Snapshot.parse(out)
    expect(s.projSet["gamma"]?.auditor == "codex" && s.projSet["gamma"]?.auditorModel == "gpt-5.1-codex", "brief: a project's auditor and its model (ps|…|codex|gpt-5.1-codex)")
}
if let out = fixture("tasks-older") {   // 3.0.48: the R| records the CLI printed, read as the app reads them
    let t = TaskCost.parse(out)["gamma"] ?? []
    let r = olderReasons(out, "gamma")
    expect(t.contains { $0.task == "G39" }, "tasks --older: G39 among the older tasks (C| record)")
    expect(r["G39"] == "(review_notes) it held because the test passed", "tasks --older: G39's reason (R| record)")
}
if let out = fixture("score-audit") {
    let g = ScoreInfo.parse(out).rows["gamma"]
    expect(g != nil && (g!.good + g!.okay + g!.bad) >= g!.aiGood + g!.aiOkay, "score: the AI's ratings are a part of all (fields 20-22)")
}
if let out = fixture("auditor-models") {
    let m = Tool.records(out).filter { $0.at(0) == "M" }.map { $0.at(1) }
    expect(m.contains("gpt-5.1-codex"), "auditor models: Codex's list (M| records)")
}
do {
    let r = HumanEvent.from(EventItem(id: 0, time: "", text: "RATING project=p task=T1 rating=bad by=codex"))
    expect(r.text == "Codex T1 için not verdi: kötü" && r.tone == .warn, "events: Codex's rating in words, apart from the owner's")
    let m = HumanEvent.from(EventItem(id: 0, time: "", text: "RATING project=p task=T1 rating=ok"))
    expect(m.text == "T1 puanladın: idare eder", "events: the owner's rating (no by: before 3.0.29) in words")
}
if let out = fixture("usage") {
    let u = UsageInfo.parse(out)
    expect(u["letswork"]?.days["2026-11-17"] != nil, "usage: letswork on 17 Nov")
    expect(u["letswork"]?.context == 7, "usage: the context of the last main turn")
    // 3.0.64 (only the day's presence and the context were asserted): every value the CLI printed
    // (test/run_tests.sh: U|letswork|2026-11-16|10|1000|20000|50|1, U|…|2026-11-17|28|2|21003|111|3, C|letswork|7|1794865200)
    let d16 = u["letswork"]?.days["2026-11-16"], d17 = u["letswork"]?.days["2026-11-17"]
    expect(d16?.input == 10 && d16?.cacheWrite == 1000 && d16?.cacheRead == 20000 && d16?.output == 50, "usage: 16 Nov's four totals")
    expect(d17?.input == 28 && d17?.cacheWrite == 2 && d17?.cacheRead == 21003 && d17?.output == 111, "usage: 17 Nov's four totals (with the subagent)")
    expect(u["letswork"]?.total(on: "2026-11-17") == 21144, "usage: 17 Nov's sum")
    expect(u["letswork"]?.contextAt == 1794865200, "usage: when the context was read")
    expect(u["qrdump"] == nil, "usage: a project without sessions has no record")
}
do {   // 3.0.64: a patch flarmony could not read is said at the top
    let f = Model.diffFailed("# gamma G85: a..b\n\n# could not read the diff (git: fatal: unable to read 1234abcd)")
    expect(f.hasSuffix("could not read the diff (git: fatal: unable to read 1234abcd)") && f.hasPrefix(L("Fark okunamadı", "The diff could not be read")), "diff: a failed read in words")
    expect(Model.diffFailed("0123456789 is not in /x any more").hasSuffix("0123456789 is not in /x any more"), "diff: a missing end in words")
    let v = HumanEvent.from(EventItem(id: 0, time: "", text: "DEPLOY-VERIFIED deploy=1 version=3.0.64 running=1 ended_ok=1 ended_failed=0 still_running=0 app=yes after=9 tasks=G64:incomplete tasks_not_done=1"))
    expect(v.tone == .warn && v.text.contains("G64:incomplete"), "events: a release check with a task that did not finish warns and names it")
    let ok = HumanEvent.from(EventItem(id: 0, time: "", text: "DEPLOY-VERIFIED deploy=1 version=3.0.64 running=1 ended_ok=1 ended_failed=0 still_running=0 app=yes after=9 tasks=G64:done tasks_not_done=0"))
    expect(ok.tone == .good, "events: … all its tasks done: fine")
}
if let out = fixture("timeline") {
    let t = TimelineData.parse(out, lanes: ["letswork", "qrdump", "gamma"])
    expect(t.of("T").contains { $0.project == "qrdump" && $0.label.hasPrefix("K1") && $0.status == "done" }, "timeline: qrdump's K1 done")
    expect(t.of("L").contains { $0.project == "qrdump" }, "timeline: the heavy lock held")
    // every record kind the CLI printed, with its values (3.0.54: waits, reviewer runs, queue markers and
    // quota samples were not asserted)
    expect(t.of("W").contains { $0.project == "qrdump" && $0.label == "K1 · build" && !$0.open }, "timeline: the wait for the lock (W|)")
    expect(t.of("V").contains { $0.project == "qrdump" && !$0.open && $0.end.timeIntervalSince($0.start) == 600 }, "timeline: a reviewer run of 10 minutes (V|)")
    expect(t.of("M").contains { $0.project == "qrdump" && $0.label == "K1" && $0.status == "held" }, "timeline: the queue held after K1 (M|)")
    expect(t.of("T").contains { $0.project == "letswork" && $0.open && $0.status == "working" }, "timeline: a task still going (T| with no end)")
    expect(t.of("L").contains { $0.project == "letswork" && $0.open }, "timeline: a lock still held (L| with no end)")
    expect(t.limits.contains { $0.five == 30 && $0.week == 10 }, "timeline: a quota sample in the window (U|)")
    expect(!t.limits.contains { $0.five == 1 }, "timeline: the old quota sample left out")
    let kinds = Set(Tool.records(out).map { $0.at(0) })
    expect(kinds.isSubset(of: ["tl", "T", "L", "W", "V", "M", "U"]), "timeline: no record kind the app does not read (\(kinds.sorted()))")
}
if let out = fixture("work") {
    let w = WorkInfo.parse(out)
    expect(w.queued.contains { $0.id == "G71" && $0.brief == "Giriş ekranındaki boşluk hatasını düzeltir." }, "work: G71 with its Turkish brief")
    expect(w.queued.first { $0.id == "G71" }?.name == "Giriş ekranındaki boşluk hatasını düzeltir.", "work: the name is the brief")
    expect(w.done["G69"]?.title == "Old work", "work: a finished task's title")
    // 3.0.56 (the CLI's F| record has brief, goal and results; the test read only the title)
    expect(w.done["G69"]?.brief == "Eski bir iş.", "work: a finished task's brief (F| 5th field)")
    expect(w.done["G69"]?.goal == "did a thing", "work: its goal, the prompt's Context (F| 6th field)")
    expect(w.done["G69"]?.result == "- Export works, 12 tests green. - commit abc", "work: its results (F| 7th field)")
    expect(w.done["G68"]?.title == "Report only" && w.done["G68"]?.goal == "" && w.done["G68"]?.result == "- 09:10 two last", "work: one without a prompt: the report's title and last Progress line")
    expect(Set(Tool.records(out).map { $0.at(0) }).isSubset(of: ["W", "F"]), "work: no record kind the app does not read")
}
if let out = fixture("lessons") {
    let l = Lesson.parse(out)
    expect(l.first?.text == "Run flutter clean after a pubspec downgrade / not before", "lessons: the text, | made /")
}
if let out = fixture("stats") {
    let s = StatsInfo.parse(out)
    expect(s.reviewers["gamma"]?.runs24 == 5 && s.reviewers["gamma"]?.empty24 == 2, "stats: gamma's reviewer runs")
    expect(s.outcomes["gamma"]?.accepted == 3 && s.outcomes["gamma"]?.rejected == 1, "stats: accepted and rejected")
    // 3.0.36: the question flow (F) and the use outside Flarmony (X) records too
    let f = s.asks["gamma"]
    expect(f?.new7 == 3 && f?.byOwner == 1 && f?.byDefault == 1 && f?.byChat == 0, "stats: questions new, by the owner, by default, by chat")
    expect(f?.waitMin == 50 && f?.open == 1 && (f?.oldestMin ?? 0) > 0, "stats: … the wait, the open ones, the oldest")
    expect(s.other5h == 12.5 && s.other7d == 4, "stats: the use outside Flarmony (quota.shares)")
}
if let out = fixture("tasks") {
    let t = TaskCost.parse(out)
    expect(t["gamma"]?.contains { $0.task == "G60" && $0.method == "session" && abs($0.usd - 1.20) < 0.001 } == true,
           "tasks: G60's exact cost from its session")
}
if let out = fixture("event-names") {
    let names = out.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
    let raw = names.filter { n in
        let e = HumanEvent.from(EventItem(id: 0, time: "", text: n + " project=p task=T1 q=Q1"))
        return e.text == e.raw || e.text.isEmpty
    }
    expect(names.count >= 100 && raw.isEmpty, "events: every event flarmony writes has words in the app (raw: \(raw.joined(separator: ", ")))")
    let s = HumanEvent.from(EventItem(id: 0, time: "", text: "QUEUE-HELD project=p after=T1 reason=secret q=Q4"))
    expect(s.text.contains("gizli bilgi") && s.text.contains("Q4") && s.tone == .bad, "events: a queue held by a secret, in red")
    let a = HumanEvent.from(EventItem(id: 0, time: "", text: "ATTENTION level=red project=p kind=secret value=Q4"))
    expect(a.text.hasPrefix("dikkat: ") && a.tone == .bad, "events: an attention alert in words")
}
if let out = fixture("msg-add") {
    let r = Tool.records(out)
    expect(r.contains { $0.at(0) == "ADDED" && $0.at(1) == "M1" }, "msg add: ADDED with the message's id")
    expect(r.contains { ["FIRED", "PENDING", "NOT-SET", "FIRE-FAILED"].contains($0.at(0)) }, "msg add: what happened to the reviewer")
}
if let out = fixture("dispatch-now") {
    let (m, failed) = Model.runNowText("gamma", out.trimmingCharacters(in: .whitespacesAndNewlines))
    expect(m == "gamma: arka planda başladı." && !failed, "dispatch --now: a run started, in words")
    expect(Model.runNowText("p", "p: HOLD reason=secret interval=30").0.contains("gizli bilgi"), "dispatch --now: a secret hold, in words")
    // 3.0.59 (the owner, 2 Dec: "Şimdi başlat" said "no work queued" while L84 held four queued tasks for 28 hours)
    let h = Model.runNowText("letswork", "letswork: IDLE reason=held after=L84 interval=60 reviewer=fired")
    expect(h.0.contains("L84 yarım kaldı") && h.0.contains("Reviewer'ı şimdi başlattım") && !h.0.contains("sırada iş yok") && !h.1,
           "dispatch --now: a queue held for the reviewer, and the reviewer started, in words")
    expect(Model.runNowText("p", "p: IDLE reason=held after=T1 interval=60 reviewer=busy").0.contains("şu an çalışıyor"), "dispatch --now: held, the reviewer already running")
    expect(Model.runNowText("p", "p: IDLE reason=held after=T1 interval=60 reviewer=none").0.contains("bir sonraki turunda"), "dispatch --now: held, no way to start the reviewer")
    expect(Model.runNowText("p", "p: IDLE interval=60").0.contains("sırada iş yok"), "dispatch --now: nothing queued is still no work")
    let hs = AttentionItem(severity: "orange", code: "heldstuck", project: "letswork", a: "L84", b: "1700")
    expect(hs.text.contains("L84 yarım kaldı") && hs.text.contains("Şimdi başlat") && hs.short.contains("L84"), "attention: a held queue that did not open, in words")
}
if let out = fixture("dispatch-now-held") {   // 3.0.59: flarmony's own words when the queue waits for the reviewer
    let (m, failed) = Model.runNowText("gamma", out.trimmingCharacters(in: .whitespacesAndNewlines))
    expect(m.contains("G72 yarım kaldı") && !m.contains("sırada iş yok") && !failed, "dispatch --now: flarmony's held answer, in words")
}
// 3.0.107 (the owner, 10 Dec: the card said "2 görev hazır; birkaç dakika içinde başlar" and "Şimdi başlat" said "sırada iş
// yok" while both queued tasks waited on a task whose report said blocked although its reviewer had accepted it)
if let out = fixture("dispatch-now-deps") {
    let (m, failed) = Model.runNowText("gamma", out.trimmingCharacters(in: .whitespacesAndNewlines))
    expect(m.contains("G5 görevini bekliyor") && m.contains("kendiliğinden bitmeyecek") && !m.contains("sırada iş yok") && !failed,
           "dispatch --now: flarmony's answer when the queue waits for a task nobody will finish, in words")
}
do {
    let d = Model.runNowText("p", "p: IDLE reason=depends on=T5 file=50_T6.md stuck=1 interval=15 reviewer=fired")
    expect(d.0.contains("T5 görevini bekliyor") && d.0.contains("Reviewer'ı şimdi başlattım") && !d.0.contains("sırada iş yok") && !d.1,
           "dispatch --now: a queue stuck on a task, and the reviewer started, in words")
    expect(Model.runNowText("p", "p: IDLE reason=depends on=T1,T2 file=20_T3.md interval=15").0.contains("T1, T2 görevini bekliyor; o bitince başlar"),
           "dispatch --now: a queue that waits for other tasks, in words")
    expect(Model.runNowText("p", "p: IDLE reason=night interval=15").0.contains("gece"), "dispatch --now: only night tasks queued is not \"no work\"")
    expect(Model.runNowText("p", "p: IDLE reason=cap today=8 cap=8 interval=15").0.contains("görev sınırı"), "dispatch --now: the daily cap, in words")
    expect(Model.runNowText("p", "p: IDLE reason=hours interval=15").0.contains("çalışma saatleri"), "dispatch --now: outside the hours, in words")
    expect(Model.runNowText("p", "p: IDLE reason=writing file=10_T4.md interval=15").0.contains("yazıyor"), "dispatch --now: a task being written, in words")
    let st = ProjectState(code: "queued", a: "2", b: "stuck", c: "T5")
    expect(st.detail.contains("T5 bitmiş sayılmıyor") && !st.detail.contains("birkaç dakika") && st.short.contains("bekliyor"),
           "card: a queue stuck on a task is not \"ready, starts within minutes\"")
    expect(ProjectState(code: "queued", a: "1", b: "deps", c: "T9").detail.contains("T9 bitmeden başlamaz"), "card: a queue that waits for a task")
    expect(ProjectState(code: "queued", a: "1", b: "cap", c: "8").detail.contains("(8)"), "card: the daily cap, with its number")
    expect(ProjectState(code: "queued", a: "1", b: "next").detail.contains("birkaç dakika"), "card: a ready queue still starts within minutes")
}
if let out = fixture("events") {
    let e = Tool.records(out).filter { $0.at(0) == "e" }
    expect(e.count > 20 && e.allSatisfy { !$0.at(1).isEmpty && !$0.at(2).isEmpty }, "events: time and text in every record")
    let raw = e.map { HumanEvent.from(EventItem(id: 0, time: $0.at(1), text: $0.at(2))) }.filter { $0.text == $0.raw }
    expect(raw.isEmpty, "events: a whole drill's events are all in words (raw: \(raw.prefix(3).map { $0.raw }))")
    expect(e.contains { $0.at(2).hasPrefix("DRILL-PASSED ") }, "events: the drill passed")
}
do {
    let dc = diffColored("diff --git a/x b/x\n+added\n-removed\n@@ -1 +1 @@\n context")
    expect(String(dc.characters) == "diff --git a/x b/x\n+added\n-removed\n@@ -1 +1 @@\n context", "diff: the text is kept")
    expect(dc.runs.count >= 4, "diff: added, removed, hunk and file lines are styled apart")
    // 3.0.43: the sheet draws all of a long diff, in pieces, and loses no line
    let long = (1...2001).map { "+l\($0)" }.joined(separator: "\n")
    let pieces = diffChunks("diff --git a/x b/x\n" + long, size: 800)
    expect(pieces.count == 3, "diff: 2002 lines in pieces of 800 make 3")
    expect(pieces.map { String($0.characters) }.joined(separator: "\n").components(separatedBy: "\n").count == 2002, "diff: no line lost or added between pieces")
    let head = diffColored("- abc123 a commit subject\n- def456 another")
    expect(head.runs.count == 1, "diff: the commit list above the first file is not coloured as removals")
}
do {   // 3.0.72: the app's settings move from its old id once (the owner's decision, 4 Dec 2026)
    let name = "flarmony.test.identity.\(ProcessInfo.processInfo.processIdentifier)"
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    d.set("en", forKey: "lang")   // already set under the new id: it stays
    let n = Identity.moveSettings(d, domain: name, from: ["lang": "tr", "appearance": "dark", "projectOrder": ["b", "a"]], current: Identity.id)
    expect(n == 2 && d.string(forKey: "lang") == "en" && d.string(forKey: "appearance") == "dark" && d.stringArray(forKey: "projectOrder") == ["b", "a"]
           && d.string(forKey: "movedFrom") == Identity.old, "identity: the old id's settings move; one set under the new id stays")
    expect(Identity.moveSettings(d, domain: name, from: ["asksFilter": "x"], current: Identity.id) == 0 && d.string(forKey: "asksFilter") == nil,
           "identity: … only once")
    let p = UserDefaults(suiteName: name + ".p")!
    expect(Identity.moveSettings(p, domain: name + ".p", from: ["appearance": "dark"], current: Identity.id + ".preview") == 0 && p.string(forKey: "appearance") == nil,
           "identity: the preview app keeps its own settings")
    d.removePersistentDomain(forName: name); p.removePersistentDomain(forName: name + ".p")
}
do {   // 3.0.31: the app's words in Turkish unless the owner picks English (registered defaults: nothing is written)
    expect(L("Türkçe", "English") == "Türkçe", "language: Turkish unless English is picked")
    // 3.0.71: the owner's ASK_LANG is the app's language until one is picked; the zone is Flarmony's (cfg|tz_offset)
    expect(Lang.code("Turkish") == "tr" && Lang.code("Türkçe") == "tr" && Lang.code("tr") == "tr" && Lang.code("English") == "en"
           && Lang.code("German") == "en", "language: the owner's ASK_LANG as the app's language (3.0.71)")
    let midnightUTC = Date(timeIntervalSince1970: 1796083200)   // 2026-12-01 00:00 UTC
    expect(localHour(midnightUTC) == 3 && localDay(midnightUTC) == "2026-12-01", "zone: hours and days in Flarmony's zone (UTC+3 here)")
    UserDefaults.standard.register(defaults: ["tzOffset": -18000])
    expect(localHour(midnightUTC) == 19 && localDay(midnightUTC) == "2026-11-30", "zone: … another zone's offset moves the day (3.0.71)")
    UserDefaults.standard.register(defaults: ["tzOffset": 10800])
    expect(pctText(12.5) == "12,5", "language: Turkish decimals with a comma")
    UserDefaults.standard.register(defaults: ["lang": "en"])
    expect(L("Türkçe", "English") == "English", "language: English once picked")
    expect(pctText(12.5) == "12.5", "language: English decimals with a point")
    UserDefaults.standard.register(defaults: ["lang": "tr"])
    let up = HumanEvent.from(EventItem(id: 0, time: "", text: "APP-UPDATED id=20261129T010000Z-ab12 version=3.0.35 sha=abc1234567"))
    expect(up.text == "uygulama güncellendi: 3.0.35 (abc1234567)", "events: the app updated itself (3.0.35)")
    // 3.0.47 (the owner, 29 Nov 14:08): an option fills the box; nothing is sent before Send
    let po = parseOptions("A) evet B) hayır")
    expect(pickOption("", po[0], po) == "A) evet", "options: a click puts the option in the box")
    expect(pickOption("A) evet ama yarın", po[1], po) == "B) hayır ama yarın", "options: … another one takes its place, his words stay")
    expect(pickOption("A) evet ama yarın", po[0], po) == "ama yarın", "options: … the picked one clicked again comes out")
    expect(pickOption("bence", po[0], po) == "A) evet bence", "options: … his own text stays after it")
}
// 3.0.63 (the owner, 2 Dec 22:05: a high-risk question turned the page while the owner was writing): a question only makes a notice
do {
    func ask(_ p: String, _ q: String, risk: String = "high", state: String = "open", held: Bool = false) -> AskItem {
        AskItem(project: p, qid: q, date: "", task: "", state: state, question: "Soru \(q)?", why: "", options: "",
                recommendation: "", answer: "", fallback: "", risk: risk, fallbackAt: nil,
                shownAt: held ? nil : 1, heldUntil: held ? 2 : nil)
    }
    let one = AskNotice.newUrgent([ask("delta", "Q82"), ask("qrdump", "Q5", risk: "low")], seen: [])
    expect(one.notice == AskNotice(project: "delta", qid: "Q82", urgent: true, count: 1) && one.open == ["delta/Q82"],
           "notice: a new high-risk question is named, the low-risk one is not")
    expect(AskNotice.newUrgent([ask("delta", "Q82")], seen: ["delta/Q82"]).notice == nil, "notice: … not again once seen")
    let two = AskNotice.newUrgent([ask("delta", "Q82"), ask("epsilon", "Q83")], seen: [])
    expect(two.notice == AskNotice(urgent: true, count: 2), "notice: … two new ones are counted, none named")
    expect(AskNotice.newUrgent([ask("drill", "Q1"), ask("delta", "Q9", held: true)], seen: []).notice == nil,
           "notice: … none for the drill's own or a held one")
    let n = AskNotice(project: "delta", qid: "Q82", urgent: true, count: 1)
    expect(n.stillOpen([ask("delta", "Q82")]) && !n.stillOpen([ask("delta", "Q82", state: "replied")]),
           "notice: … goes once its question is answered elsewhere")
    expect(AskNotice().stillOpen([ask("qrdump", "Q5", risk: "low")]) && !AskNotice().stillOpen([]),
           "notice: the morning one stays while any question is open")
}
// 3.0.94 (the owner, 6 Dec 04:15): a click on a timeline legend entry hides it or shows it again
do {
    let t0 = Date(timeIntervalSince1970: 1796500000)
    func item(_ id: Int, _ kind: String, _ p: String, open: Bool = false, status: String = "") -> TLItem {
        TLItem(id: id, kind: kind, project: p, label: "", start: t0, end: t0.addingTimeInterval(600), open: open, status: status)
    }
    var d = TimelineData()
    d.items = [item(1, "T", "alpha", status: "done"), item(2, "T", "alpha", status: "failed"), item(3, "T", "beta", open: true),
               item(4, "L", "alpha"), item(5, "W", "beta"), item(6, "V", "beta"), item(7, "M", "alpha", status: "limit"),
               item(8, "M", "beta", status: "held")]
    let lanes = ["alpha", "beta", "gamma"]
    let kinds = d.items.map { TimelineFilter.kind($0) ?? "-" }
    expect(kinds == ["-", "k:faded", "-", "k:heavy", "k:wait", "k:review", "k:limit", "k:stop"],
           "timeline filter: each mark has the legend's kind, a task bar its project's")
    var f = TimelineFilter()
    expect(f.lanes(lanes) == lanes && f.chart(d, lanes: lanes).items.count == 8, "timeline filter: nothing hidden at first")
    let ps = lanes.map { TimelineFilter.project($0) }
    expect(f.toggle("p:beta", keepOneOf: ps) && f.lanes(lanes) == ["alpha", "gamma"]
           && f.chart(d, lanes: lanes).items.allSatisfy { $0.project == "alpha" },
           "timeline filter: a click hides a project's lane and its marks")
    expect(f.counted(d, lanes: lanes).tasksDone == 1 && f.counted(d, lanes: lanes).reviewerRuns == 0,
           "timeline filter: … and the numbers count the lanes left")
    expect(f.toggle("p:beta", keepOneOf: ps) && f.lanes(lanes) == lanes, "timeline filter: … a second click shows it again")
    f.toggle("k:heavy")
    f.toggle("k:faded")
    let c = f.chart(d, lanes: lanes)
    expect(!c.items.contains { $0.kind == "L" } && !c.items.contains { $0.id == 2 } && c.items.contains { $0.id == 1 },
           "timeline filter: a kind hides its marks, the task bars stay")
    expect(f.counted(d, lanes: lanes).heavySeconds == 600 && f.counted(d, lanes: lanes).tasksOther == 1,
           "timeline filter: … the numbers still count a hidden kind")
    expect(f.hiddenCount(projects: lanes) == 2, "timeline filter: two hidden")
    f.solo("p:gamma", group: ps)
    expect(f.lanes(lanes) == ["gamma"], "timeline filter: ⌥-click leaves only that project")
    expect(!f.toggle("p:gamma", keepOneOf: ps) && f.lanes(lanes) == ["gamma"], "timeline filter: … its last lane stays")
    f.solo("p:gamma", group: ps)
    expect(f.lanes(lanes) == lanes, "timeline filter: … ⌥-click on the only one brings them all back")
    var l = TimelineFilter()
    expect(l.toggle(TimelineFilter.five, keepOneOf: TimelineFilter.limitLines)
           && !l.toggle(TimelineFilter.week, keepOneOf: TimelineFilter.limitLines),
           "timeline filter: one limit line always stays")
    f.hidden.insert(TimelineFilter.five)
    f.showAll()
    expect(f.hidden == [TimelineFilter.five], "timeline filter: Hepsini göster shows every project and kind, the limit lines keep theirs")
    let gone = TimelineFilter(hidden: ["p:alpha", "p:beta", "p:gamma"])
    expect(gone.lanes(lanes) == lanes, "timeline filter: never no lane (a removed project may be the one left)")
}
print("== swift \(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
