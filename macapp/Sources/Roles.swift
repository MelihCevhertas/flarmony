// Flarmony.app — Roles (one of the files in macapp/Sources, built together by build.sh).
// Which AI tool does what (3.0.99, the owner 6 Dec 16:54: "why must Codex be the auditor? … why is Codex not among
// the task runners, and why is the second opinion on risky tasks Codex? … maybe a user wants to develop with Codex and
// audit with Claude Code. Fix it at once, the texts and the choices"): every role of a project offers every AI tool found on
// this Mac that can take it; Settings lists the tools with what each does now. A tool whose steps Flarmony cannot check
// before they run asks first.
import SwiftUI

/// The tool's name as the app shows it.
func motorLabel(_ m: String) -> String {
    switch m {
    case "claude": return "Claude Code"
    case "codex": return "Codex"
    case "agy": return "Antigravity CLI"
    case "owner": return L("Sen", "You")
    case "off", "": return L("Kapalı", "Off")
    default: return m
    }
}

/// A role in words, for the lists below.
func roleWord(_ r: String) -> String {
    switch r {
    case "executor": return L("görevler", "tasks")
    case "reviewer": return "reviewer"
    case "second-opinion", "second": return L("ikinci görüş", "second opinion")
    case "auditor": return L("denetim", "audit")
    case "appraisal": return L("puanlama", "appraisal")
    default: return r
    }
}

/// What the tool does on this Mac now, from the M| record's uses: "6 projede görevler, 6 projede reviewer".
func motorUseText(_ m: MotorInfo) -> String {
    if !m.installed { return L("Bu Mac'te kurulu değil.", "Not installed on this Mac.") }
    let order = ["executor", "reviewer", "second", "auditor", "appraisal"]
    let parts = order.compactMap { r -> String? in
        guard let n = m.uses[r], n > 0 else { return nil }
        return L("\(n) projede \(roleWord(r))", "\(roleWord(r)) in \(n) projects")
    }
    return parts.isEmpty ? L("Şu an hiçbir işte kullanılmıyor.", "Not used for anything now.")
                         : L("Şu an: ", "Now: ") + parts.joined(separator: ", ") + "."
}

/// What the tool can do, and whether Flarmony checks its steps before they run.
func motorCanText(_ m: MotorInfo) -> String {
    let can = ["executor", "reviewer", "second-opinion", "auditor", "appraisal"].filter { m.can($0) }.map(roleWord)
    var t = L("Yapabildikleri: ", "Can do: ") + can.joined(separator: ", ")
    if !m.can("reviewer") { t += L(" (reviewer olamaz)", " (cannot review)") }
    t += ". "
    if m.guarded {
        t += L("Flarmony her adımını önceden kontrol eder.", "Flarmony checks each of its steps before it runs.")
    } else if m.name == "agy" {
        t += L("Flarmony'nin kontrolü bu sürümde doğrulanmadı: üzerinde iş başlamaz.", "Flarmony's check is not proven on this version: no work starts on it.")
    } else {
        t += L("Flarmony adımlarını önceden kontrol edemez; yalnız kendi sandbox'ı var.", "Flarmony cannot check its steps before they run; it has only its own sandbox.")
    }
    return t
}

var motorsInfo: String { L("""
Bu Mac'te bulunan yapay zekâ araçları ve şu an ne yaptıkları. Burada seçim yapılmaz: her projenin hangi işini hangi aracın yapacağı o projenin sayfasında, Ayarlar sekmesinde seçilir.

Görevler: projenin işini yapar (kod yazar, test çalıştırır).
Reviewer: görevleri planlar, raporları inceler, kabul ya da ret eder, sana soru sorar.
İkinci görüş: riskli bir görev bitince değişikliklere salt okunur bakar; görüşünü reviewer okur.
Denetim: kabul edilen görevlerden seçilenlere dışarıdan not verir; "kötü" derse sana sorulur.
Puanlama: projenin bütününe kriterli puan (şimdilik yalnız Codex).

Kontrol: Claude Code'da ve doğrulanmış Antigravity CLI'da Flarmony her adımı (komut, dosya yazma) çalışmadan önce kontrol eder: korunan dosyalar, başka projeler, gizli bilgiler durdurulur. Codex'te bu kontrol yok; yalnız kendi sandbox'ı onu projeye ve Flarmony'nin durum klasörüne sınırlar. İkinci görüş ve denetim hiçbir şey yazamaz: Claude Code ve Antigravity'ye girdi metin olarak verilir, hiçbir araç kullanamazlar; Codex salt okunur çalışır.
""", """
The AI tools found on this Mac and what they do now. Nothing is chosen here: which tool does which part of a project's work is chosen on that project's page, under Settings.

Tasks: does the project's work (writes code, runs tests).
Reviewer: plans the tasks, reviews the reports, accepts or rejects them, asks you questions.
Second opinion: when a risky task ends, looks at the changes read-only; the reviewer reads its opinion.
Audit: rates some of the accepted tasks from outside; if it says "bad", you are asked.
Appraisal: a scored look at the whole project (Codex only for now).

Check: in Claude Code and a proven Antigravity CLI, Flarmony checks each step (a command, a file write) before it runs: protected files, other projects and secrets are stopped. Codex has no such check; only its own sandbox keeps it to the project and Flarmony's state folder. A second opinion and an audit write nothing: Claude Code and Antigravity get their input as text and can use no tool; Codex runs read-only.
""") }

/// The Settings page's list of the AI tools (3.0.99): each with its login, what it does now, what it can do.
struct MotorsPanelRows: View {
    @ObservedObject var model: Model

    var body: some View {
        ForEach(model.snap.motors, id: \.name) { m in
            LabeledContent(m.label) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(m.stateText).foregroundColor(m.ok ? .secondary : .orange)
                    Text(motorUseText(m))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.trailing)
                    Text(motorCanText(m))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        Text(L("Hangi projede görevleri, reviewer'ı, ikinci görüşü ve denetimi hangi aracın yapacağı o projenin sayfasında, Ayarlar sekmesinde seçilir.",
               "Which tool does a project's tasks, reviewer, second opinion and audit is chosen on that project's page, under Settings."))
            .font(.caption)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A project's AI tools on its Settings tab (3.0.99): who does its tasks, where and on what its reviewer runs, who gives
/// a second opinion on its risky tasks. Its auditor is in the audit panel below (ProjectAuditorRows).
struct ProjectRoleRows: View {
    @ObservedObject var model: Model
    let project: String
    @State private var pending: PendingRole? = nil

    struct PendingRole {
        let role: String    // executor | reviewer
        let motor: String
    }

    var body: some View {
        let ps = model.snap.projSet[project] ?? ProjSet()
        Group {
            PickerRow(L("Görevleri yapan", "Does the tasks"),
                      selection: Binding(get: { ps.agent }, set: { choose("executor", $0, current: ps.agent) })) {
                ForEach(offered("executor", current: ps.agent), id: \.self) { m in Text(motorLabel(m)).tag(m) }
            }
            note(ps.agent, role: "executor")
            PickerRow(L("Reviewer nerede çalışır", "Where the reviewer runs"),
                      selection: Binding(get: { ps.runner }, set: { model.setRunner(project, $0) })) {
                Text(L("Claude'un bulutu", "Claude's cloud")).tag("cloud")
                Text(L("Bu Mac", "This Mac")).tag("local")
            }
            if ps.runner == "local" {
                PickerRow(L("Reviewer'ı yapan", "Reviews it"),
                          selection: Binding(get: { ps.reviewer }, set: { choose("reviewer", $0, current: ps.reviewer) })) {
                    ForEach(offered("reviewer", current: ps.reviewer), id: \.self) { m in Text(motorLabel(m)).tag(m) }
                }
                note(ps.reviewer, role: "reviewer")
                Text(L("Reviewer her reviewer saatinde bu Mac'te başlar. Buluttaki zamanlanmış görev çalışırsa hiçbir şey yapmadan biter. Mac uyurken reviewer çalışmaz.", "The reviewer starts on this Mac at every reviewer hour. If the scheduled task in the cloud runs, it ends without doing anything. The reviewer does not run while the Mac sleeps."))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(L("Reviewer bulutta çalışırken onu Claude yapar. Başka bir araç seçmek için reviewer bu Mac'te çalışmalı.", "While the reviewer runs in the cloud, Claude does it. To choose another tool, the reviewer has to run on this Mac."))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            PickerRow(L("Riskli görevlerde ikinci görüş", "Second opinion on risky tasks"),
                      selection: Binding(get: { ps.second }, set: { model.setSecond(project, $0) })) {
                Text(L("Kapalı", "Off")).tag("off")
                ForEach(offered("second-opinion", current: ps.second), id: \.self) { m in Text(motorLabel(m)).tag(m) }
            }
            note(ps.second, role: "second-opinion")
        }
        .confirmationDialog(confirmTitle, isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
            Button(L("\(motorLabel(pending?.motor ?? "")) olsun", "Use \(motorLabel(pending?.motor ?? ""))")) {
                if let p = pending { apply(p.role, p.motor) }
                pending = nil
            }
            Button(L("Vazgeç", "Cancel"), role: .cancel) { pending = nil }
        } message: {
            Text(L("Flarmony \(motorLabel(pending?.motor ?? "")) aracının adımlarını önceden kontrol edemez: korunan dosyalar (migration'lar, dışa aktarılmış veriler gibi) bir adımdan önce durdurulmaz. Onu bu projeye ve Flarmony'nin durum klasörüne yalnız kendi sandbox'ı sınırlar. Bu projenin klasöründe production verisi varsa seçme.",
                   "Flarmony cannot check \(motorLabel(pending?.motor ?? ""))'s steps before they run: protected files (migrations, exported data and the like) are not stopped before a step. Only its own sandbox keeps it to this project and Flarmony's state folder. Do not choose it if this project's folder holds production data."))
        }
    }

    var confirmTitle: String {
        guard let p = pending else { return "" }
        return p.role == "executor" ? L("\(project) görevlerini \(motorLabel(p.motor)) yapsın mı?", "Let \(motorLabel(p.motor)) do \(project)'s tasks?")
                                    : L("\(project) reviewer'ını \(motorLabel(p.motor)) yapsın mı?", "Let \(motorLabel(p.motor)) review \(project)?")
    }

    /// The tools found here that can take the role, and the one set now even if it is not found any more.
    func offered(_ role: String, current: String) -> [String] {
        var l = model.snap.motors.filter { $0.can(role) && ($0.installed || $0.name == current) }.map { $0.name }
        if l.isEmpty && role != "second-opinion" { l = ["claude"] }   // a snapshot without its motors yet
        if current != "off" && !current.isEmpty && !l.contains(current) { l.append(current) }
        return l
    }

    func motor(_ name: String) -> MotorInfo? { model.snap.motors.first { $0.name == name } }

    /// A tool with no check before a step asks first; the others are set at once.
    func choose(_ role: String, _ m: String, current: String) {
        guard m != current else { return }
        if let info = motor(m), !info.guarded, m != "agy" {
            pending = PendingRole(role: role, motor: m)
        } else {
            apply(role, m)
        }
    }

    func apply(_ role: String, _ m: String) {
        if role == "executor" { model.setAgent(project, m) } else { model.setReviewerMotor(project, m) }
    }

    /// One line under a choice: what it leaves out, or what keeps it from working.
    @ViewBuilder func note(_ m: String, role: String) -> some View {
        if let t = noteText(m, role: role) {
            Text(t.0)
                .font(.caption)
                .foregroundStyle(t.1 ? Color.orange : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    func noteText(_ m: String, role: String) -> (String, Bool)? {
        guard m != "off", !m.isEmpty else { return nil }
        let info = motor(m)
        if let i = info, !i.installed { return (L("\(motorLabel(m)) bu Mac'te bulunamadı: bu iş başlamaz.", "\(motorLabel(m)) is not found on this Mac: this work does not start."), true) }
        if let i = info, i.login == "out" { return (L("\(motorLabel(m)) giriş yapılmamış: bu iş başlamaz.", "\(motorLabel(m)) is not logged in: this work does not start."), true) }
        if m == "agy" && role != "second-opinion" && model.snap.agyState != "ready" {
            return (L("Flarmony'nin Antigravity kontrolü bu sürümde doğrulanmadı: görev başlamaz (flarmony _agy-probe --again).", "Flarmony's check of the Antigravity CLI is not proven on this version: no task starts (flarmony _agy-probe --again)."), true)
        }
        if m == "agy" && role == "second-opinion" && model.snap.agyState != "ready" {
            return (L("Flarmony'nin Antigravity kontrolü bu sürümde doğrulanmadı: ikinci görüş başlamaz (flarmony _agy-probe --again).", "Flarmony's check of the Antigravity CLI is not proven on this version: no second opinion starts (flarmony _agy-probe --again)."), true)
        }
        switch role {
        case "second-opinion":
            return m == "codex"
                ? (L("Codex değişikliklere projenin klasöründe salt okunur bakar (git ile); hiçbir şeyi değiştiremez.", "Codex looks at the changes read-only in the project's folder (with git); it cannot change anything."), false)
                : (L("\(motorLabel(m)) görevin prompt'unu, commit'lerini ve farkını metin olarak alır; hiçbir aracı yok, hiçbir şeyi değiştiremez.", "\(motorLabel(m)) gets the task's prompt, commits and diff as text; it has no tool and cannot change anything."), false)
        default:
            if let i = info, !i.guarded, m != "agy" {
                return (L("Flarmony \(motorLabel(m)) aracının adımlarını önceden kontrol edemez: korunan dosyalar bir adımdan önce durdurulmaz; onu yalnız kendi sandbox'ı bu projeye ve Flarmony'nin durum klasörüne sınırlar.", "Flarmony cannot check \(motorLabel(m))'s steps before they run: protected files are not stopped before a step; only its own sandbox keeps it to this project and Flarmony's state folder."), true)
            }
            return nil
        }
    }
}
