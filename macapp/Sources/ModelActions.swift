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
            success: stopRunning ? L("Hepsi durdu: yeni görev başlamıyor, çalışanlar durduruldu.", "All stopped: no new task starts, the running ones were stopped.") : L("Yeni görev başlamıyor; çalışanlar bitince durur.", "No new task starts; it stops when the running ones end."))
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
}
