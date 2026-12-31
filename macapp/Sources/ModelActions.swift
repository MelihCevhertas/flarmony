// Flarmony.app — Model's actions on projects and settings (one of the files in macapp/Sources, built together by
// build.sh). Each runs one flarmony command through Model.act, which reports it and reads everything again.
import AppKit
import SwiftUI

extension Model {
    /// The questions page on one project's tab (3.0.41, the owner: "Cevapla" on a project's card opened "Hepsi"); with no
    /// project, the one project that has open questions if there is only one, else all.
    func openAsks(_ project: String? = nil, focus: String = "") {
        var p = project ?? ""
        if p.isEmpty {
            let waiting = Set(asks.filter { $0.state == "open" }.map { $0.project })
            p = waiting.count == 1 ? waiting.first! : "*"
        }
        UserDefaults.standard.set(p, forKey: "asksFilter")
        UserDefaults.standard.set(focus, forKey: "asksFocus")
        tab = 2
    }

    func setBudget(_ mode: String) { act(["budget", mode], success: L("Yeni görevler: \(budgetName(mode))", "New tasks: \(budgetName(mode))")) }

    // the owner's controls (2.5.2)
    func halt(stopRunning: Bool) {
        act(["halt"] + (stopRunning ? [] : ["--keep-running"]),
            success: stopRunning ? L("Hepsi durdu: yeni görev başlamıyor, çalışanlar durduruldu.", "All stopped: no new task starts, the running ones were stopped.") : L("Yeni görev başlamıyor; çalışanlar bitince durur.", "No new task starts; it stops when the running ones end.")) { ok, out in
                // a run that was just starting is the next dispatch's to stop (3.0.140)
                guard ok, let a = out.range(of: "not stopped yet, "), let b = out.range(of: "): ", range: a.upperBound..<out.endIndex),
                      let c = out.range(of: " (flarmony resume", range: b.upperBound..<out.endIndex) else { return }
                let left = String(out[b.upperBound..<c.lowerBound])
                self.notify(L("Yeni görev başlamıyor. Şu an durdurulamayan: \(left); en geç 2 dakikada durdurulur.", "No new task starts. Not stopped yet: \(left); stopped within 2 minutes."), error: true)
            }
    }
    func resume() { act(["resume"], success: L("Devam: görevler yeniden başlayabilir.", "Resumed: tasks can start again.")) }
    func rate(_ project: String, _ task: String, _ r: String) {
        act(["rate", project, task, r], success: L("\(task): teşekkürler, puan kaydedildi.", "\(task): thanks, the rating is saved."))
    }
    func setCap(_ project: String, _ n: Int?) {
        act(["project", "set", project, "cap", n.map { String($0) } ?? "off"],
            success: n.map { L("\(project): günde en çok \($0) görev.", "\(project): at most \($0) tasks a day.") } ?? L("\(project): günlük sınır yok.", "\(project): no daily limit."))
    }
    func setHours(_ project: String, _ from: Int?, _ to: Int?) {
        if let a = from, let b = to {
            act(["project", "set", project, "hours", "\(a)-\(b)"], success: L("\(project): görevler yalnız \(a):00–\(b):00 arası başlar.", "\(project): tasks start only between \(a):00 and \(b):00."))
        } else {
            act(["project", "set", project, "hours", "off"], success: L("\(project): saat sınırı yok.", "\(project): no hour limit."))
        }
    }
    func setDryRun(_ project: String, _ on: Bool) {
        act(["project", "set", project, "dryrun", on ? "on" : "off"],
            success: on ? L("\(project): deneme modu: görevler başlamaz, yalnız kaydedilir.", "\(project): trial mode: tasks do not start, they are only recorded.") : L("\(project): deneme modu kapalı.", "\(project): trial mode off."))
    }
    /// flarmony project set <p> executor claude|codex|agy: who does its tasks (3.0.99: any tool found here).
    func setAgent(_ project: String, _ agent: String) {
        act(["project", "set", project, "executor", agent],
            success: L("\(project): görevleri \(motorLabel(agent)) yapar.", "\(project): \(motorLabel(agent)) does the tasks."))
    }
    /// flarmony project set <p> reviewer claude|codex (M5): which tool reviews it (on this Mac).
    func setReviewerMotor(_ project: String, _ motor: String) {
        act(["project", "set", project, "reviewer", motor],
            success: L("\(project): reviewer'ı \(motorLabel(motor)) yapar.", "\(project): \(motorLabel(motor)) reviews it."))
    }
    /// flarmony project set <p> second off|claude|codex|agy (3.0.99): who gives a second opinion on its risky tasks.
    func setSecond(_ project: String, _ motor: String) {
        act(["project", "set", project, "second", motor],
            success: motor == "off" ? L("\(project): ikinci görüş kapalı.", "\(project): second opinion off.")
                : L("\(project): riskli görevlere \(motorLabel(motor)) ikinci görüş verir.", "\(project): \(motorLabel(motor)) gives a second opinion on risky tasks."))
    }
    func setRunner(_ project: String, _ runner: String) {
        act(["reviewer", "runner", project, runner],
            success: runner == "local" ? L("\(project): reviewer bu Mac'te çalışır.", "\(project): the reviewer runs on this Mac.") : L("\(project): reviewer Claude'un bulutunda çalışır.", "\(project): the reviewer runs in Claude's cloud."))
    }
    func moveTask(_ project: String, _ id: String, to position: Int) {
        act(["queue", "move", project, id, String(max(1, position))], success: L("\(id) sırada \(max(1, position)). oldu.", "\(id) is now number \(max(1, position)) in the queue.")) { _, _ in
            self.loadWork(project)
        }
    }
    func loadDiff(_ project: String, _ task: String, full: Bool = false, done: @escaping (String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let r = Tool.run(["diff", project, task] + (full ? ["--full"] : []))
            // 3.0.64: a failed read says so at the top, not only in its last line under a partial patch
            let out = r.code == 0 ? r.out : Model.diffFailed(r.out) + "\n\n" + r.out
            DispatchQueue.main.async { done(out) }
        }
    }

    /// What the app says when `flarmony diff` could not read the patch (status 1, "# could not read …" or "… is not in …").
    static func diffFailed(_ out: String) -> String {
        let why = out.split(separator: "\n").last { $0.hasPrefix("# could not read") || $0.contains(" is not in ") }.map(String.init) ?? ""
        return L("Fark okunamadı", "The diff could not be read") + (why.isEmpty ? "." : ": " + why.replacingOccurrences(of: "# ", with: ""))
    }

    /// The tasks of a project that ended 30 to 365 days ago (flarmony tasks <p> --older, 3.0.43), oldest first, and
    /// each one's reason from its R| record (3.0.47).
    func loadOlderTasks(_ project: String, done: @escaping ([TaskCost], [String: String]) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let out = Tool.run(["tasks", project, "--older"]).out
            let t = TaskCost.parse(out)[project] ?? []
            let reasons = olderReasons(out, project)
            DispatchQueue.main.async { done(t, reasons) }
        }
    }

    /// The whole patch of a task in a file, opened in the default editor (3.0.41: the view stops at 2000 lines).
    func openFullDiff(_ project: String, _ task: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            let r = Tool.run(["diff", project, task, "--full"])
            if r.code != 0 {   // 3.0.64: no file that looks like a whole patch when the read failed
                DispatchQueue.main.async { self.notify(Model.diffFailed(r.out), error: true) }
                return
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("flarmony-\(project)-\(task).diff")
            try? r.out.write(to: url, atomically: true, encoding: .utf8)
            DispatchQueue.main.async { NSWorkspace.shared.open(url) }
        }
    }

    func setPilot(_ on: Bool) { act(["pilot", on ? "on" : "off"], success: on ? L("Pilot açık.", "Pilot on.") : L("Pilot kapalı.", "Pilot off.")) }
    func setPilotWeek(_ on: Bool) {
        act(["pilot", "week", on ? "on" : "off"], success: on ? L("Haftalık plan açık.", "Weekly plan on.") : L("Haftalık plan kapalı.", "Weekly plan off."))
    }
    func setReserve(_ n: Int) { act(["pilot", "reserve", String(n)], success: L("Gündüz 5 saatlik limitin son %\(n)'i senin.", "By day the last \(n)% of the 5-hour limit is yours.")) }
    func setShare(_ project: String, _ n: Int?) {
        act(["pilot", "share", project, n.map { String($0) } ?? "off"],
            success: n.map { L("\(project): haftalık pay sınırı %\($0).", "\(project): weekly share limit \($0)%.") } ?? L("\(project): pay sınırı yok.", "\(project): no share limit."))
    }
    func setGate(_ project: String, _ command: String) {
        let c = command.trimmingCharacters(in: .whitespacesAndNewlines)
        if c.isEmpty {
            act(["project", "gate", project, "--clear"], success: L("\(project): test komutu kaldırıldı.", "\(project): test command removed."))
        } else {
            act(["project", "gate", project, "--set", c], success: L("\(project): her görevden sonra testler çalışacak.", "\(project): tests will run after every task."))
        }
    }
    func revert(_ project: String, _ task: String) {
        act(["revert", project, task], success: L("\(project): \(task) için geri alma isteği reviewer'a gönderildi.", "\(project): the revert request for \(task) was sent to the reviewer."))
    }
    func addLesson(_ project: String, _ text: String) {
        act(["lessons", "add", project, text], success: L("Ders kaydedildi; reviewer'lar bir sonraki turda görür.", "Lesson saved; the reviewers see it in their next run."))
    }

    /// parent nil: an existing project at path (project add); else a new one made in parent, "" the home folder (project new, 3.0.42)
    func addProject(name: String, path: String, parent: String? = nil, prio: Int, reports: String, emulator: String,
                    simulator: String, ports: String, note: String, done: @escaping (Bool, String) -> Void) {
        var args: [String]
        if let parent = parent {
            args = ["project", "new", name]
            if !parent.isEmpty { args += ["--in", parent] }
        } else {
            args = ["project", "add", name, "--path", path]
        }
        args += ["--prio", String(prio), "--reports", reports.isEmpty ? ".flarmony-reports" : reports]
        if !emulator.isEmpty { args += ["--emulator", emulator] }
        if !simulator.isEmpty { args += ["--simulator", simulator] }
        if !ports.isEmpty { args += ["--ports", ports] }
        if !note.isEmpty { args += ["--note", note] }
        act(args, success: L("\(name) eklendi. Reviewer birkaç dakika içinde kurulumu yapıp sorularını Sorular'a koyar.", "\(name) added. Within minutes the reviewer sets it up and puts its questions in Questions."), then: done)
    }

    /// A project added by hand before 3.0.42 and never set up: the same as adding it now (flarmony project setup).
    func setupProject(_ name: String) {
        act(["project", "setup", name], success: L("\(name) kuruluyor: reviewer birkaç dakika içinde sorularını sorar.", "\(name) is being set up: the reviewer asks its questions within minutes."))
    }

    func filesDir(_ name: String) -> String { Tool.repo + "/rollout/" + name }

    func setMode(_ name: String, _ mode: String) {
        act(["mode", name, mode], success: L("\(name): \(modeName(mode).lowercased()) çalışacak.", "\(name): it will run \(modeName(mode).lowercased())."))
    }
    func restartSession(_ name: String) {
        act(["session", name, "restart"], success: L("\(name): oturum ilk boş anında boş bağlamla yenilenecek.", "\(name): the session will restart with an empty context at its first idle moment."))
    }
    func clearLimit() {
        act(["limit", "clear"], success: L("Limit beklemesi kaldırıldı; limit hâlâ doluysa bir sonraki çalışma yeniden kaydeder.", "The limit wait is cleared; if the limit is still used up, the next run records it again."))
    }
    func openProject(_ name: String) {
        selectedProject = name
        tab = 1
    }
    func startExecutor(named name: String) {
        if let p = projects.first(where: { $0.name == name }) { startExecutor(p) }
    }
    func openRunLog(_ name: String) {
        let log = snap.runs[name]?.log ?? ""
        if log.isEmpty { notify(L("\(name): henüz çalışma kaydı yok.", "\(name): no run log yet."), error: true) } else { openLog(log) }
    }
    func regenerateFiles(_ name: String) {
        act(["project", "files", name], success: L("\(name): kurulum dosyaları yeniden üretildi.", "\(name): setup files made again."))
    }
    func removeProject(_ name: String) {
        act(["project", "rm", name], success: L("\(name) Flarmony'den kaldırıldı (klasörüne dokunulmadı).", "\(name) removed from Flarmony (its folder was not touched)."))
        if selectedProject == name { selectedProject = nil }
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
        if out.contains("reason=settings") { return (L("\(name): ayar dosyası okunamıyor; okunana kadar görev başlamaz.", "\(name): its settings cannot be read; no task starts until they can."), true) }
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
}
