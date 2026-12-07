// Flarmony.app — the audit and each project's auditor (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import SwiftUI

// MARK: - Denetim (3.0.29: an AI or the owner rates picked tasks; the owner's rating always wins. 3.0.99: each project
// its own auditor and share, no weekly auditor of the whole of Flarmony)

/// One of the picks of the last 7 days (brief rate| records: rate|project|task|rating|by|state|q|auditor|model).
struct RatePick {
    var project = ""
    var task = ""
    var rating = ""     // good | ok | bad, "" while nobody rated it
    var by = ""         // owner (melih before 3.0.71) | claude | codex | agy | "" (whose rating it is)
    var state = ""      // done | wait (the AI said bad, the owner is asked) | running | queued | failed | todo | off
    var question = ""   // the question the owner is asked while the AI's bad waits for them
    var auditor = ""    // who rates it, its project's auditor (3.0.73): owner | claude | codex | agy | off ("": a brief before 3.0.73)
    var model = ""      // that AI's model ("": its own default)
}

func ratingName(_ r: String) -> String {
    switch r {
    case "good": return "iyi"
    case "ok": return L("idare eder", "okay")
    case "bad": return L("kötü", "bad")
    default: return r
    }
}

/// The owner rates it: "owner" since 3.0.71, "melih" in the log and settings before, "" in a rating before 3.0.29.
func isOwner(_ by: String) -> Bool { by.isEmpty || by == "owner" || by == "melih" }

func auditorName(_ a: String) -> String {
    switch a {
    case "owner", "melih", "": return L("Sen", "You")
    case "codex": return "Codex"
    case "claude": return "Claude"
    case "agy": return "Antigravity"
    default: return a
    }
}

var spotCheckInfo: String { L("Reviewer'ın kabul ettiği görevlerin bir kısmı denetime seçilir: her proje kendi oranını seçer (Ayarlar sekmesinde, Denetim). Her kabul edilen görev bu olasılıkla seçilir; seçim sonradan değişmez. Oran değişince yalnız bundan sonra kabul edilenlere uygulanır.\n\nSeçilenleri o projenin denetçisi puanlar: sen, Claude Code, Codex ya da Antigravity CLI. Bir yapay zekâ denetçi yalnız görevin metnini okur (prompt, rapor, reviewer'ın özeti ve kararı, fark), hiçbir dosyaya yazamaz; notu ve gerekçesi Denetim sayfasında görünür. \"Kötü\" derse sana soru gelir ve senin cevabın son not olur. Sen istediğin görevi istediğin an puanlayabilirsin: senin notun her zaman denetçininkinin önüne geçer.\n\nGörevleri yapan araçla denetçi aynıysa bu dışarıdan bir bakış olmaz. Oran arttıkça denetçinin harcadığı limit ve sana gelebilecek \"kötü\" soruları da artar. Kapalı: bu projeden görev seçilmez.", "Part of the tasks the reviewer accepted is picked for the audit: each project chooses its own share (its Settings tab, Audit). Each accepted task is picked with that chance; a pick never changes. A new share holds for the tasks accepted from then on.\n\nThe picks are rated by that project's auditor: you, Claude Code, Codex or the Antigravity CLI. An AI auditor reads only the task's text (prompt, report, the reviewer's summary and decision, diff) and cannot write to any file; its rating and reasons show on the Audit page. If it says \"bad\", you get a question and your answer is the final rating. You can rate any task at any time: your rating always comes before the auditor's.\n\nWhen the tool that does the tasks also audits them, this is no outside look. A larger share means more of the auditor's limit and more possible \"bad\" questions for you. Off: none of this project's tasks is picked.") }

/// A project's Codex appraisal (pa| record, 3.0.74): its interval, what happens now, the last score, the last failure.
struct ProjAppraise {
    var every: Int? = nil     // days between appraisals, at night (nil: off, only by the button)
    var state = "idle"        // idle | waiting | running
    var model = ""            // the model Codex scores it with ("": Codex's own default)
    var score: Int? = nil     // the last score, 0-100
    var high: Int? = nil      // how many of the 9 criteria were at 85+
    var doneAt: Int? = nil    // when that score came
    var file = ""             // its report
    var failReason = ""       // the last try failed after that score ("": it did not)
    var failAt: Int? = nil

    /// pa|project|every|state|model|score|high|done at|report|failed reason|its time ("-": none)
    static func parse(_ f: [String]) -> ProjAppraise {
        func s(_ i: Int) -> String { f.at(i) == "-" ? "" : f.at(i) }
        return ProjAppraise(every: f.int(2), state: f.at(3).isEmpty ? "idle" : f.at(3), model: s(4), score: f.int(5),
                            high: f.int(6), doneAt: f.int(7), file: s(8), failReason: s(9), failAt: f.int(10))
    }
}

/// Why a project's appraisal did not end with a score, in the owner's words.
func appraiseReason(_ r: String) -> String {
    switch r {
    case "codex-not-found": return L("Codex bulunamadı", "Codex was not found")
    case "no-git": return L("projede git commit'i yok", "the project has no git commit")
    case "copy-failed": return L("git projeyi kopyalayamadı", "git could not copy the project")
    case "no-ruler": return L("cetvel dosyası yok (rollout/project_ruler.md)", "the ruler file is missing (rollout/project_ruler.md)")
    case "no-temp-folder": return L("geçici klasör açılamadı", "no temporary folder")
    case "no-score": return L("Codex'in cevabında puan yok", "Codex's answer has no score")
    case "rc-timeout": return L("60 dakikayı aştı, durduruldu", "it ran over 60 minutes and was stopped")
    case "rc-lost": return L("Mac uyurken yarım kaldı", "it stopped while the Mac slept")
    default:
        if r.hasPrefix("rc-") { return L("Codex hata verdi (\(r.dropFirst(3)))", "Codex failed (\(r.dropFirst(3)))") }
        if r.hasPrefix("read-scope") { return L("Codex'in okuma sınırı tutmadı (doctor'a bak)", "Codex's read limit did not hold (see doctor)") }
        return r
    }
}

var projAppraiseInfo: String { L("Codex projenin bütününü 9 kriterle puanlar: görev başarısı, geri dönen iş, test kapısı, test derinliği, CI, güvenlik, kod sağlığı, belgeler, çıktı kalitesi (cetvel: rollout/project_ruler.md). Her kriter 0–100; puan dokuzunun ortalaması, yanında 85 ve üstü olanların sayısı. Kanıtsız puan yok.\n\nCodex projenin son commit'inin salt okunur bir kopyasını, son 300 commit'i ve Flarmony'nin son 30 günlük kayıtlarını (görevler, test kapısı, CI, güvenlik bulguları, denetim notları, kararlar dosyası) okur; hiçbir dosyaya yazamaz. Gizli bilgi ya da veri taşıyabilecek dosyalar (.env, anahtarlar, dump ve export klasörleri, csv ve db dosyaları), üretilen klasörler ve 1 MB'tan büyük dosyalar kopyaya girmez. Projenin git filtreleri (git-lfs gibi) çalıştırılmaz.\n\nPuanlat düğmesi bir puanlama ister; otomatik puanlama seçilen aralıkla gece başlar, sırayı en uzun süredir puanlanmamış proje alır. Aynı anda tek Codex puanlaması yapılır; biri 10–60 dakika sürer. Model: denetçisi Codex olan projede o modeli, değilse Flarmony'nin puanlama modelini (eski genel denetçinin Codex modeli), o da yoksa Codex'in varsayılanını kullanır.", "Codex scores the whole project with 9 criteria: task success, work that came back, test gate, test depth, CI, security, code health, documents, output quality (the ruler: rollout/project_ruler.md). Each criterion 0–100; the score is the mean of the nine, with how many are at 85 or more. No score without evidence.\n\nCodex reads a read-only copy of the project's last commit, its last 300 commits and Flarmony's records of the last 30 days (tasks, test gate, CI, security findings, audit ratings, the decisions file); it cannot write to any file. Files that may hold secrets or data (.env, keys, dump and export folders, csv and db files), generated folders and files over 1 MB are left out of the copy. The project's git filters (git-lfs and the like) are not run.\n\nAppraise asks for one appraisal; a scheduled one starts at night at the chosen interval, the project appraised longest ago first. One Codex appraisal runs at a time; one takes 10–60 minutes. Model: in a project whose auditor is Codex, its model; otherwise Flarmony's appraisal model (the former weekly auditor's Codex model), else Codex's default.") }

/// The project's Codex appraisal on its Settings tab (3.0.74, the owner 4 Dec 2026 20:40: a "Puanlat" button and an
/// interval the user chooses; off by default).
struct ProjectAppraiseRows: View {
    @ObservedObject var model: Model
    let project: String

    var body: some View {
        let a = model.snap.projAppraise[project] ?? ProjAppraise()
        LabeledContent(L("Son puan", "Last score")) {
            VStack(alignment: .trailing, spacing: 2) {
                if let sc = a.score {
                    HStack(spacing: 8) {
                        Text("\(sc)/100").font(.headline)
                        if let h = a.high {
                            Text(L("85+ olan: \(h)/9", "at 85+: \(h)/9")).foregroundColor(.secondary)
                        }
                    }
                    if let t = a.doneAt {
                        Text(localTime(t)).font(.caption).foregroundColor(.secondary)
                    }
                } else {
                    Text(L("Henüz yok", "None yet")).foregroundColor(.secondary)
                }
            }
        }
        if a.state == "running" {
            LabeledContent(L("Şimdi", "Now"), value: L("Codex şu an puanlıyor", "Codex is appraising it now"))
        } else if a.state == "waiting" {
            LabeledContent(L("Şimdi", "Now"), value: L("Sırada: başka puanlama yoksa sıradaki kontrolde başlar", "Queued: starts at the next check when no other appraisal runs"))
        } else if !a.failReason.isEmpty {
            LabeledContent(L("Son deneme", "Last try")) {
                Text(L("Olmadı: \(appraiseReason(a.failReason))", "Failed: \(appraiseReason(a.failReason))")).foregroundColor(.orange)
            }
        }
        PickerRow(L("Otomatik puanlama", "Scheduled appraisal"),
                  selection: Binding(get: { a.every ?? 0 }, set: { model.setProjectAppraise(project, every: $0 == 0 ? nil : $0) })) {
            Text(L("Kapalı", "Off")).tag(0)
            Text(L("7 günde bir", "Every 7 days")).tag(7)
            Text(L("14 günde bir", "Every 14 days")).tag(14)
            Text(L("30 günde bir", "Every 30 days")).tag(30)
        }
        HStack {
            Button(L("Puanlat", "Appraise")) { model.requestProjectAppraisal(project) }
                .disabled(a.state == "running" || a.state == "waiting")
            if !a.file.isEmpty {
                Button(L("Raporu aç", "Open the report")) { model.reveal(a.file) }
            }
        }
        Text(L("Model: ", "Model: ") + (a.model.isEmpty ? L("Codex'in varsayılanı", "Codex's default") : a.model)
             + L(". Otomatik puanlama gece başlar; aynı anda tek puanlama.", ". A scheduled one starts at night; one appraisal at a time."))
            .font(.caption)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension Model {
    /// flarmony project set <p> auditor owner|claude|codex|agy|off [--model M] (3.0.73; 3.0.99: no default).
    func setProjectAuditor(_ project: String, _ name: String, model m: String) {
        var args = ["project", "set", project, "auditor", name]
        if name == "codex" || name == "claude" { args += ["--model", m.isEmpty ? "default" : m] }
        let done: String
        switch name {
        case "off": done = L("\(project): denetim kapalı; bu projeden görev seçilmez.", "\(project): audit off; none of its tasks is picked.")
        case "owner": done = L("\(project): seçilen görevleri sen puanlarsın.", "\(project): you rate its picked tasks.")
        default: done = L("\(project): denetçi \(motorLabel(name))", "\(project): auditor \(motorLabel(name))") + (m.isEmpty ? "." : " (\(m)).")
        }
        act(args, success: done)
    }
    /// flarmony project set <p> audit N (3.0.99): the share of its accepted tasks picked, percent.
    func setProjectAuditPct(_ project: String, _ pct: Int) {
        act(["project", "set", project, "audit", String(pct)],
            success: L("\(project): kabul edilen görevlerin yüzde \(pct) kadarı denetlenecek (bundan sonra kabul edilenler).", "\(project): \(pct)% of its accepted tasks will be audited (those accepted from now on)."))
    }
    /// flarmony project set <p> appraise off|N (3.0.74): Codex scores the project every N days, at night.
    func setProjectAppraise(_ project: String, every days: Int?) {
        act(["project", "set", project, "appraise", days.map { String($0) } ?? "off"],
            success: days.map { L("\(project): Codex \($0) günde bir, gece puanlayacak.", "\(project): Codex scores it every \($0) days, at night.") }
                ?? L("\(project): otomatik puanlama kapalı; yalnız Puanlat ile.", "\(project): no scheduled appraisal; only with Appraise."))
    }
    /// flarmony appraise request --project <p> (3.0.74): one appraisal, when no other runs.
    func requestProjectAppraisal(_ project: String) {
        act(["appraise", "request", "--project", project],
            success: L("\(project): Codex puanlaması istendi; başka puanlama yoksa sıradaki kontrolde başlar.", "\(project): Codex appraisal requested; it starts at the next check when no other appraisal runs."))
    }
}

/// The audit's picks of the last 7 days, each rated by its project's auditor; the owner can rate any of them at any time.
struct SpotCheckCard: View {
    @ObservedObject var model: Model

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    Text(L("Son 7 günde seçilenler", "Picked in the last 7 days"))
                        .font(.headline)
                    InfoButton(title: L("Denetim", "Audit"), text: spotCheckInfo)
                    Spacer()
                    Text(L("\(model.snap.ratePicks.count) görev", "\(model.snap.ratePicks.count) tasks"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                ForEach(Array(model.snap.ratePicks.enumerated()), id: \.offset) { i, pick in
                    SpotCheckRow(model: model, pick: pick)
                    if i < model.snap.ratePicks.count - 1 {
                        Divider()
                    }
                }
            }
        }
    }
}

struct SpotCheckRow: View {
    @ObservedObject var model: Model
    let pick: RatePick
    @State private var openSummary = false
    @State private var openAudit = false
    @State private var summary: String? = nil
    @State private var audit: String? = nil

    var folder: String? {
        model.projects.first { $0.name == pick.project }.map { $0.path + "/" + $0.reports }
    }

    /// The reviewer's summary for the owner (3.0.20) and the auditor's answer (3.0.29), read when the pick changes, not
    /// at every drawing (3.0.31).
    func load() {
        summary = folder.flatMap { try? String(contentsOfFile: $0 + "/ozet/\(pick.task).md", encoding: .utf8) }
        audit = folder.flatMap { try? String(contentsOfFile: $0 + "/denetim/\(pick.task).md", encoding: .utf8) }
    }

    var body: some View {
        let folder = self.folder
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text(pick.project)
                    .foregroundColor(.secondary)
                TaskIdButton(id: pick.task, name: pick.task,
                             openReport: folder.map { f in { model.reveal(f + "/task_\(pick.task).md") } })
                if !pick.rating.isEmpty {
                    Chip(text: "\(auditorName(pick.by)): \(ratingName(pick.rating))",
                         icon: isOwner(pick.by) ? "person.fill" : "sparkles",
                         color: pick.rating == "bad" ? .red : (pick.rating == "good" ? .green : .orange))
                }
                if !pick.auditor.isEmpty {   // who rates it: its project's auditor (3.0.73)
                    Text(pickAuditor)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                ForEach(["good", "ok", "bad"], id: \.self) { r in
                    let title = r == "good" ? L("İyi", "Good") : (r == "ok" ? L("İdare eder", "Okay") : L("Kötü", "Bad"))
                    if isOwner(pick.by) && pick.rating == r {
                        Button(title) { model.rate(pick.project, pick.task, r) }
                            .buttonStyle(.borderedProminent)
                    } else {
                        Button(title) { model.rate(pick.project, pick.task, r) }
                    }
                }
            }
            Text(statusLine)
                .font(.caption)
                .foregroundColor(pick.state == "wait" || pick.state == "failed" ? .orange : .secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let text = audit {   // the AI auditor's answer, also once the owner rated the task themselves
                let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
                    .filter { !$0.hasPrefix("RATING:") }
                if !lines.isEmpty {
                    DisclosureGroup(isExpanded: $openAudit) {
                        TextLines(lines: lines)
                    } label: {
                        Text(L("Denetçinin gerekçesi", "The auditor's reasons")).font(.caption)
                    }
                }
            }
            if let text = summary, !text.isEmpty {
                DisclosureGroup(isExpanded: $openSummary) {
                    TextLines(lines: text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init))
                } label: {
                    Text(L("Özet", "Summary")).font(.caption)
                }
            } else {
                Text(L("Özeti henüz yok: reviewer bir sonraki turda yazar. O zamana kadar görev numarasından raporu açabilirsin.", "No summary yet: the reviewer writes it in its next run. Until then you can open the report from the task number."))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task(id: "\(pick.project)/\(pick.task)/\(pick.state)/\(pick.rating)/\(pick.by)") { load() }
    }

    /// "Denetçi: Codex · model", "Denetçi: sen", "Denetim kapalı" for the pick's project (3.0.73).
    var pickAuditor: String {
        switch pick.auditor {
        case "off": return L("Denetim kapalı", "Audit off")
        case "owner": return L("Denetçi: sen", "Auditor: you")
        default: return L("Denetçi: \(auditorName(pick.auditor))", "Auditor: \(auditorName(pick.auditor))") + (pick.model.isEmpty ? "" : " · \(pick.model)")
        }
    }

    var statusLine: String {
        let who = auditorName(pick.by)
        let ai = auditorName(pick.auditor.isEmpty ? "codex" : pick.auditor)   // a brief before 3.0.73 had only Codex
        switch pick.state {
        case "done":
            return isOwner(pick.by) ? L("Senin notun: \(ratingName(pick.rating)).", "Your rating: \(ratingName(pick.rating)).")
                : L("\(who) notu: \(ratingName(pick.rating)). İstersen değiştir; senin notun öne geçer.", "\(who)'s rating: \(ratingName(pick.rating)). Change it if you like; your rating comes first.")
        case "wait":
            return L("\(who) \"kötü\" dedi; senin cevabını bekliyor", "\(who) said \"bad\"; waiting for your answer") + (pick.question.isEmpty ? "" : L(" (\(pick.question), Sorular'da)", " (\(pick.question), in Questions)"))
                + L(". Buradan da puanlayabilirsin; senin notun son not olur.", ". You can rate it here too; your rating is the final one.")
        case "running": return L("\(ai) şu an puanlıyor.", "\(ai) is rating it now.")
        case "queued": return L("\(ai) puanlayacak (reviewer'ın özeti gelince ya da en geç iki saat sonra).", "\(ai) will rate it (when the reviewer's summary comes, or two hours later at the latest).")
        case "failed": return L("\(ai) bu görevi puanlayamadı; sen puanla.", "\(ai) could not rate this task; rate it yourself.")
        case "off": return L("Bu projede denetim kapalı (seçim kapatılmadan önce yapıldı). İstersen sen puanla.", "The audit is off for this project (it was picked before). Rate it yourself if you like.")
        default: return L("Senin puanını bekliyor.", "Waiting for your rating.")
        }
    }
}

/// A short Markdown text, one line under another ("# " lines as the title).
struct TextLines: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                let head = line.hasPrefix("# ")
                Text(LocalizedStringKey(head ? String(line.dropFirst(2)) : line))
                    .font(head ? Font.callout.weight(.semibold) : Font.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
    }
}

/// Claude Code's model aliases, offered when Claude is the auditor (M2).
let claudeModelAliases = ["opus", "sonnet", "haiku"]

/// A project's auditor (3.0.73, the owner 4 Dec 20:40: "each project's Settings page gets its own auditor"; 3.0.99, 6 Dec
/// 16:54: the only place it is set, with the share of its accepted tasks picked, "let them choose a percentage"), on its
/// Settings tab: off, the owner, or an AI found here (Claude Code, Codex with its model, Antigravity on its own).
struct ProjectAuditorRows: View {
    @ObservedObject var model: Model
    let project: String
    @State private var aiModel = ""
    @State private var suggestions: [String] = []

    /// The AIs found here that can audit, and the one set now even if it is not found any more.
    func offered(_ current: String) -> [String] {
        var l = model.snap.motors.filter { $0.can("auditor") && ($0.installed || $0.name == current) }.map { $0.name }
        if !["off", "owner", ""].contains(current) && !l.contains(current) { l.append(current) }
        return l
    }

    var body: some View {
        let ps = model.snap.projSet[project] ?? ProjSet()
        let who = ps.auditor.isEmpty ? "off" : ps.auditor
        let picks = model.snap.ratePicks.filter { $0.project == project }.count
        let accepted = model.stats.outcomes[project]?.accepted
        PickerRow(L("Denetçi", "Auditor"), selection: Binding(get: { who },
                                                              set: { model.setProjectAuditor(project, $0, model: $0 == ps.auditor ? ps.auditorModel : "") })) {
            Text(L("Kapalı", "Off")).tag("off")
            Text(L("Ben puanlarım", "I rate them")).tag("owner")
            ForEach(offered(who), id: \.self) { m in Text(motorLabel(m)).tag(m) }
        }
        if who != "off" {
            PickerRow(L("Denetlenen görev oranı", "Share of tasks audited"),
                      selection: Binding(get: { ps.auditPct ?? 5 }, set: { model.setProjectAuditPct(project, $0) })) {
                ForEach([1, 2, 5, 10, 20, 50, 100], id: \.self) { n in Text("%\(n)").tag(n) }
            }
        }
        if who == "codex" || who == "claude" {
            HStack(spacing: 8) {
                TextField(L("Model (boş: \(motorLabel(who)) varsayılanı)", "Model (empty: \(motorLabel(who))'s default)"), text: $aiModel)
                if !(who == "claude" ? claudeModelAliases : suggestions).isEmpty {
                    Menu(L("Seç", "Choose")) {
                        ForEach(who == "claude" ? claudeModelAliases : suggestions, id: \.self) { s in
                            Button(s) { aiModel = s }
                        }
                        Divider()
                        Button(L("Varsayılan model", "The default model")) { aiModel = "" }
                    }
                    .fixedSize()
                }
                Button(L("Kaydet", "Save")) {
                    model.setProjectAuditor(project, who, model: aiModel.trimmingCharacters(in: .whitespaces))
                }
                .disabled(aiModel.trimmingCharacters(in: .whitespaces) == ps.auditorModel)
            }
        }
        if who == ps.agent && who != "owner" && who != "off" {
            Text(L("Bu projenin görevlerini de \(motorLabel(who)) yapıyor: bu dışarıdan bir bakış olmaz.", "\(motorLabel(who)) also does this project's tasks: this is no outside look."))
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
        Text(explain(who) + " " + counts(picks: picks, accepted: accepted, on: who != "off"))
            .font(.caption)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .onAppear {
                aiModel = ps.auditorModel
                DispatchQueue.global(qos: .userInitiated).async {
                    let list = Tool.records(Tool.run(["auditor", "models"]).out).filter { $0.at(0) == "M" }.map { $0.at(1) }
                    DispatchQueue.main.async { suggestions = list }
                }
            }
            .onChange(of: ps.auditorModel) { m in aiModel = m }
    }

    func counts(picks: Int, accepted: Int?, on: Bool) -> String {
        guard on else { return "" }
        let a = accepted.map { L("Son 7 günde \($0) görev kabul edildi, \(picks) tanesi denetime seçildi.", "In the last 7 days \($0) tasks were accepted and \(picks) picked for the audit.") }
        return a ?? L("Son 7 günde bu projeden \(picks) görev denetime seçildi.", "\(picks) of this project's tasks were picked for the audit in the last 7 days.")
    }

    func explain(_ a: String) -> String {
        switch a {
        case "owner": return L("Seçilen görevleri sen puanlarsın (Denetim sayfası).", "You rate the picked tasks (the Audit page).")
        case "codex": return L("Seçilen görevlere Codex not verir: görevin metnini salt okunur okur, hiçbir dosyaya yazamaz. \"Kötü\" derse sana sorulur.", "Codex rates the picked tasks: it reads the task's text read-only and cannot write any file. If it says \"bad\", you are asked.")
        case "claude": return L("Seçilen görevlere Claude not verir: görevin metnini alır, hiçbir aracı yok. \"Kötü\" derse sana sorulur.", "Claude rates the picked tasks: it gets the task's text and has no tool. If it says \"bad\", you are asked.")
        case "agy": return L("Seçilen görevlere Antigravity CLI kendi varsayılan modeliyle not verir: görevin metnini alır, hiçbir aracı yok. \"Kötü\" derse sana sorulur.", "The Antigravity CLI rates the picked tasks with its own default model: it gets the task's text and has no tool. If it says \"bad\", you are asked.")
        case "off": return L("Denetim kapalı: bu projeden görev seçilmez.", "Audit off: none of this project's tasks is picked.")
        default: return ""
        }
    }
}

/// The audit's own page in the sidebar (the owner, 30 Nov 2026: "make a new sidebar page with the
/// details there"; 3.0.99: "Denetim", no weekly auditor to set here): the picks of the last 7 days with their ratings,
/// each project's auditor and share (set on its Settings tab), the last 30 days' ratings, and how it works.
struct AuditTab: View {
    @ObservedObject var model: Model

    var body: some View {
        let t = model.score.total
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(L("Denetim", "Audit"), subtitle: auditSubtitle) { EmptyView() }
                if model.snap.ratePicks.isEmpty {
                    Card {
                        Text(L("Son 7 günde denetime seçilmiş görev yok. Reviewer'ın kabul ettiği görevler, denetçisi olan projelerde oranına göre seçilir.", "No task picked for the audit in the last 7 days. In projects with an auditor, accepted tasks are picked at that project's share."))
                            .foregroundColor(.secondary)
                    }
                } else {
                    SpotCheckCard(model: model)
                }
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("Projelerin denetçileri", "The projects' auditors")).font(.headline)
                        ForEach(model.projects.map { $0.name }.filter { $0 != "drill" }, id: \.self) { p in
                            HStack {
                                Text(p)
                                Spacer()
                                Text(auditorLine(p)).foregroundColor(.secondary)
                                Button(L("Ayarlar", "Settings")) { openSettings(p) }
                            }
                        }
                        Text(L("Denetçi ve oran her projenin sayfasında, Ayarlar sekmesinde seçilir.", "The auditor and the share are chosen on each project's page, under Settings."))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("Son 30 gün", "The last 30 days")).font(.headline)
                        Text(L("İyi \(t.good) · İdare eder \(t.okay) · Kötü \(t.bad)", "Good \(t.good) · Okay \(t.okay) · Bad \(t.bad)"))
                        Text(L("Bunların \(t.aiGood + t.aiOkay) tanesi denetçilerin notu; \(t.aiWaiting) tanesi senin notunu bekliyor.", "\(t.aiGood + t.aiOkay) of them are the auditors'; \(t.aiWaiting) wait for your rating."))
                            .foregroundColor(.secondary)
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("Nasıl işler", "How it works")).font(.headline)
                        Text(spotCheckInfo).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(22)
        }
    }

    /// "Codex · gpt-6.2-astra · %5", "Sen · %5", "Kapalı".
    func auditorLine(_ p: String) -> String {
        let ps = model.snap.projSet[p] ?? ProjSet()
        let a = ps.auditor.isEmpty ? "off" : ps.auditor
        if a == "off" { return L("Kapalı", "Off") }
        return motorLabel(a) + (ps.auditorModel.isEmpty ? "" : " · \(ps.auditorModel)") + " · %\(ps.auditPct ?? 5)"
    }

    func openSettings(_ p: String) {
        UserDefaults.standard.set("settings", forKey: "projectSection")
        model.openProject(p)
    }

    var auditSubtitle: String {
        let on = model.projects.filter { p in
            let a = model.snap.projSet[p.name]?.auditor ?? ""
            return p.name != "drill" && !a.isEmpty && a != "off"
        }.count
        let w = model.auditWaitingCount
        return L("\(on) projede denetim açık", "Audit on in \(on) projects") + (w > 0 ? L(" · \(w) görev senin notunu bekliyor", " · \(w) tasks wait for your rating") : "")
    }
}

extension Model {
    /// The picks whose AI "bad" waits for the owner's rating (the sidebar badge of the audit page).
    var auditWaitingCount: Int { snap.ratePicks.filter { $0.state == "wait" }.count }
}

/// `flarmony appraise status --project <p>`: "DONE <id> score=N[ high=K/9] (<file>)", "RUNNING <id> …", "WAITING <id> …",
/// "FAILED <id> …" (its contract test reads what the CLI printed in test/run_tests.sh, 3.0.35; a project's since 3.0.74).
struct AppraiseStatus {
    var state = "", id = "", score = "", high = "", file = ""

    static func parse(_ line: String) -> AppraiseStatus {
        var r = AppraiseStatus()
        let first = line.split(separator: "\n").first.map(String.init) ?? ""
        let parts = first.split(separator: " ").map(String.init)
        guard let s = parts.first, ["DONE", "RUNNING", "WAITING", "FAILED", "UNKNOWN"].contains(s) else { return r }
        r.state = s
        r.id = parts.count > 1 ? parts[1] : ""
        r.score = parts.first { $0.hasPrefix("score=") }.map { String($0.dropFirst(6)) } ?? ""
        r.high = parts.first { $0.hasPrefix("high=") }.map { String($0.dropFirst(5)) } ?? ""
        if s == "DONE", let o = first.firstIndex(of: "("), let c = first.lastIndex(of: ")"), o < c {
            r.file = String(first[first.index(after: o)..<c])
        }
        return r
    }
}
