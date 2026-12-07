// Flarmony.app — Overview (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI

// MARK: - Genel bakış

struct OverviewTab: View {
    @ObservedObject var model: Model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(L("Genel bakış", "Overview"), subtitle: model.headerLine) {
                    BudgetPicker(model: model)
                }
                if !model.snap.ok {
                    Card(tint: Color.red.opacity(0.6)) {
                        Text(L("Flarmony okunamadı: \(model.snap.error)", "Could not read Flarmony: \(model.snap.error)"))
                            .foregroundColor(.red)
                            .textSelection(.enabled)
                    }
                }
                AttentionCard(model: model)
                // the weekly audit has its own page in the sidebar (the owner, 30 Nov: it took too much room here)
                WeekCard(model: model)
                LimitsCard(model: model)
                ProjectsGrid(model: model)
                HeavyStepsCard(model: model)
            }
            .padding(22)
        }
    }
}

/// The week in numbers (flarmony score): what the work delivered, across the projects.
struct WeekCard: View {
    @ObservedObject var model: Model

    var body: some View {
        let t = model.score.total
        if t.tasks + t.asks + t.runs > 0 {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 4) {
                        Text(L("Bu hafta", "This week"))
                            .font(.headline)
                        InfoButton(title: L("Bu hafta", "This week"), text: L("Son 7 gün, bütün projeler. Biten: raporu \"done\" diyen görevler / bütün görevler (yarım kalan sayılmaz). Kabul: reviewer'ın kabul ettiği görevlerin oranı. Geri dönen: reviewer'ın kabul etmediği ya da geri aldırdığın işler. Çıkan iş: reviewer'ın kabul ettiği ve ürünün kodunu değiştiren görevler (yalnız belge, spec ya da test değiştiren sayılmaz). Proje başına sayılar proje sayfasında.", "The last 7 days, all projects. Done: tasks whose report says \"done\" / all tasks (unfinished ones are not counted). Accepted: the share of tasks the reviewer accepted. Came back: work the reviewer did not accept or that you had reverted. Shipped: accepted tasks that changed the product's code (only docs, specs or tests do not count). Per-project numbers are on the project's page."))
                    }
                    HStack(spacing: 10) {
                        StatTile(value: "\(t.done)/\(t.tasks)", title: L("Biten", "Done"), icon: "checkmark.circle")
                        StatTile(value: t.acceptRate.map { L("%\($0)", "\($0)%") } ?? "–", title: L("Kabul", "Accepted"), icon: "checkmark.seal")
                        StatTile(value: "\(t.cameBack)", title: L("Geri dönen", "Came back"), icon: "arrow.uturn.backward")
                            .help(t.seen7 > 0 ? L("7 gün içinde geri dönen: \(t.back7)/\(t.seen7) (7–30 gün önce biten görevler; cetvelin ölçüsü)", "Came back within 7 days: \(t.back7)/\(t.seen7) (tasks done 7–30 days ago; the ruler's measure)") : "")
                        StatTile(value: "\(t.shipped)", title: L("Çıkan iş", "Shipped"), icon: "shippingbox")
                        StatTile(value: "\(t.asks)", title: L("Soru", "Questions"), icon: "questionmark.bubble")
                    }
                }
            }
        }
    }
}

struct BudgetPicker: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            HStack(spacing: 4) {
                Text(L("Yeni görevler", "New tasks"))
                    .font(.caption)
                    .foregroundColor(.secondary)
                InfoButton(title: L("Yeni görevler", "New tasks"), text: newTasksInfo)
            }
            Picker(L("Yeni görevler", "New tasks"), selection: Binding(get: { model.snap.budget }, set: { model.setBudget($0) })) {
                Text(L("Başlasın", "Start")).tag("normal")
                Text(L("Yalnız öncelikli", "Priority only")).tag("tight")
                Text(L("Beklesin", "Hold")).tag("stop")
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 320)
        }
    }
}

/// The first thing on the screen: what needs the owner, each with what to do; or that nothing does.
struct AttentionCard: View {
    @ObservedObject var model: Model

    var body: some View {
        let items = model.allAttention
        let needed = items.filter { $0.rank <= 2 }.count
        if items.isEmpty {
            Card(tint: Color.green.opacity(0.35)) {
                HStack(spacing: 12) {
                    ToneIcon(icon: "checkmark", tone: .good, size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Her şey yolunda, senden bir şey beklenmiyor.", "All is well, nothing is waiting on you."))
                            .font(.headline)
                        Text(model.calmLine)
                            .foregroundColor(.secondary)
                    }
                }
            }
        } else {
            // the owner, 30 Nov: what belongs to a project is in that project's page; here one line says where, and only
            // what belongs to no project (the limits, the dispatch, a stop) is written out with its buttons
            let system = items.filter { $0.project.isEmpty && !Self.askCodes.contains($0.code) }
            let per = perProject(items)
            Card(tint: needed > 0 ? items[0].tone.color.opacity(0.55) : nil) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 6) {
                        Text(needed == 0 ? L("Bilgi", "Info") : (needed == 1 ? L("Senden beklenen 1 şey var", "1 thing is waiting on you") : L("Senden beklenen \(needed) şey var", "\(needed) things are waiting on you")))
                            .font(.headline)
                        InfoButton(title: L("Senden beklenenler", "Waiting on you"), text: attentionInfo)
                    }
                    if !per.isEmpty {
                        ProjectWaitLine(model: model, per: per)
                    }
                    ForEach(system) { item in
                        if item.id != system.first?.id || !per.isEmpty { Divider() }
                        AttentionRow(model: model, item: item)
                    }
                }
            }
        }
    }

    static let askCodes: Set<String> = ["asks", "asksheld"]

    /// Each project with what waits there (its open questions and its alerts), the most urgent first.
    func perProject(_ items: [AttentionItem]) -> [ProjectWait] {
        var w: [String: ProjectWait] = [:]
        for a in model.asks where a.state == "open" && !a.held {
            w[a.project, default: ProjectWait(project: a.project)].asks += 1
        }
        for a in model.asks where a.held { w[a.project, default: ProjectWait(project: a.project)].later += 1 }
        for i in items where !i.project.isEmpty && !Self.askCodes.contains(i.code) {
            w[i.project, default: ProjectWait(project: i.project)].alerts += 1
            w[i.project]!.rank = min(w[i.project]!.rank, i.rank)
        }
        return w.values.filter { $0.asks + $0.alerts + $0.later > 0 }
            .sorted { ($0.rank, -($0.asks + $0.alerts), $0.project) < ($1.rank, -($1.asks + $1.alerts), $1.project) }
    }
}

struct ProjectWait: Identifiable {
    let project: String
    var asks = 0, alerts = 0, later = 0
    var rank = 3
    var id: String { project }
    var label: String {
        var parts: [String] = []
        if asks > 0 { parts.append(asks == 1 ? L("1 soru", "1 question") : L("\(asks) soru", "\(asks) questions")) }
        if alerts > 0 { parts.append(alerts == 1 ? L("1 uyarı", "1 alert") : L("\(alerts) uyarı", "\(alerts) alerts")) }
        if later > 0 { parts.append(L("\(later) sonra", "\(later) later")) }
        return parts.joined(separator: ", ")
    }
}

/// One line: each project and what waits there; a click opens that project's page (its questions when only questions
/// wait there).
struct ProjectWaitLine: View {
    @ObservedObject var model: Model
    let per: [ProjectWait]

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(per) { w in
                Button {
                    if w.alerts == 0 && w.asks > 0 { model.openAsks(w.project, focus: "") } else { model.openProject(w.project) }
                } label: {
                    HStack(spacing: 5) {
                        Circle().fill(model.quotaColor(w.project)).frame(width: 7, height: 7)
                        Text(w.project).font(.callout.weight(.semibold))
                        Text(w.label).font(.callout).foregroundColor(w.rank <= 1 ? .orange : .secondary)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Theme.line.opacity(0.35), in: Capsule())
                }
                .buttonStyle(.plain)
                .help(L("\(w.project) sayfasını aç", "Open \(w.project)'s page"))
            }
        }
    }
}

struct AttentionRow: View {
    @ObservedObject var model: Model
    let item: AttentionItem

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ToneIcon(icon: item.icon, tone: item.tone)
            VStack(alignment: .leading, spacing: 2) {
                if !item.project.isEmpty {
                    Text(item.project)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(model.quotaColor(item.project))
                }
                Text(item.code == "pilot" ? model.snap.pilot.line : item.text)
                    .fixedSize(horizontal: false, vertical: true)
                // the list goes under "waiting on you"; with no question shown yet, under "come later" (3.0.36)
                if item.code == "asks" || (item.code == "asksheld" && !model.asks.contains { $0.state == "open" && !$0.held }) {
                    OpenAskLines(model: model)
                }
            }
            Spacer(minLength: 12)
            AttentionActions(model: model, item: item)
        }
    }
}

/// Every open question by name under "waiting on you" (3.0.34, the ruler's Daily attention: each open question in
/// one place): its project, its number and the start of its question. All of them (3.0.35: the first 12 and
/// a count left the rest unnamed); over 12 the list scrolls. A click opens that question's own card on the questions
/// page (scrolled to, outlined), where it is answered. 3.0.36 ("every open question"): the
/// ones held for their hour too, after the shown ones, with the hour they come at; they can be answered now.
struct OpenAskLines: View {
    @ObservedObject var model: Model

    var body: some View {
        let open = model.asks.filter { $0.state == "open" && !$0.held } + model.asks.filter { $0.held }
        if open.count > 12 {
            ScrollView { lines(open) }
                .frame(height: 220)
        } else {
            lines(open)
        }
    }

    private func lines(_ open: [AskItem]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(open) { a in
                Button {
                    model.openAsks(a.project, focus: a.id)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Circle().fill(model.quotaColor(a.project)).frame(width: 6, height: 6)
                        Text("\(a.project) \(a.qid)")
                            .font(.caption.weight(.semibold))
                        if a.held, let t = a.heldUntil {
                            Text(L(clockText(t) + "'de gelecek", "comes at " + clockText(t)))
                                .font(.caption)
                                .foregroundColor(.orange)
                        }
                        Text(a.question)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(a.question)
            }
        }
        .padding(.top, 2)
    }
}

struct AttentionActions: View {
    @ObservedObject var model: Model
    let item: AttentionItem

    var body: some View {
        HStack(spacing: 8) {
            switch item.code {
            case "asks":
                Button(L("Sorulara git", "Go to the questions")) { model.openAsks() }
                    .buttonStyle(.borderedProminent)
            case "failing":
                Button(L("Kaydı aç", "Open the log")) { model.openRunLog(item.project) }
                Button(L("Yeniden dene", "Try again")) { model.runNow(item.project) }
                    .buttonStyle(.borderedProminent)
            case "nosession":
                Button(L("Arka planda çalıştır", "Run in the background")) { model.setMode(item.project, "headless") }
                Button(L("Oturumu başlat", "Start the session")) { model.startExecutor(named: item.project) }
                    .buttonStyle(.borderedProminent)
            case "notick":
                Button(L("Oturumu yenile", "Restart the session")) { model.restartSession(item.project) }
                    .buttonStyle(.borderedProminent)
            case "limit":
                Button(L("Şimdi dene", "Try now")) { model.clearLimit() }
                    .help(L("Limit erken açıldıysa beklemeden devam eder; doluysa bir sonraki çalışma yeniden kaydeder.", "If the limit opened early it goes on without waiting; if it is used up the next run records it again."))
            case "dispatch":
                Button(item.a == "missing" ? L("Kur", "Install") : L("Yeniden kur", "Reinstall")) { model.installDispatcher() }
                    .buttonStyle(.borderedProminent)
            case "budget":
                Button(L("Hepsi başlasın", "Let all start")) { model.setBudget("normal") }
            case "quota5", "quota7":
                if model.snap.budget == "normal" {
                    Button(L("Yalnız öncelikli", "Priority only")) { model.setBudget("tight") }
                }
            case "quotaerr":
                Button(L("Yeniden oku", "Read again")) { model.refreshQuota() }
            case "resident":
                Button(L("Projeyi aç", "Open the project")) { model.openProject(item.project) }
            case "secret":
                Button(L("Soruya git", "Go to the question")) { model.openAsks(item.project.isEmpty ? nil : item.project) }
                    .buttonStyle(.borderedProminent)
            case "gate":
                Button(L("Çıktıyı aç", "Open the output")) { model.openGateReport(item.project) }
                Button(L("Reviewer'a yaz", "Write to the reviewer")) { model.openProject(item.project) }
            case "gatebroken":
                Button(L("Testleri aç", "Open the tests")) { model.openProject(item.project) }
            case "pilot":
                if model.snap.pilot.why == "reserve" {
                    Button(L("Pilotu kapat", "Turn the pilot off")) { model.setPilot(false) }
                        .help(L("Yeni görevler limit dolana kadar başlar; senin payın kalmaz. Limit kartındaki Pilot ayarlarından yeniden aç.", "New tasks start until the limit is used up; no share is kept for you. Turn it on again in the Pilot settings on the limit card."))
                }
            case "health":
                if item.a == "quota" { Button(L("Yeniden oku", "Read again")) { model.refreshQuota() } }
            case "idle":
                Button(L("Reviewer'a yaz", "Write to the reviewer")) { model.openProject(item.project) }
                Button(L("Kapat", "Close")) { model.setMode(item.project, "off") }
            case "offreviewer", "reviewersilent":
                Button(L("Claude'u aç", "Open Claude")) { _ = NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Claude.app")) }
            case "tasksfail":
                Button(L("Projeyi aç", "Open the project")) { model.openProject(item.project) }
            case "stuck", "heldstuck":
                Button(L("Şimdi başlat", "Start now")) { model.runNow(item.project) }
                    .buttonStyle(.borderedProminent)
            case "halt":
                Button(L("Devam et", "Resume")) { model.resume() }
                    .buttonStyle(.borderedProminent)
            case "dryrun":
                Button(L("Deneme modunu kapat", "Turn trial mode off")) { model.setDryRun(item.project, false) }
            default:
                EmptyView()
            }
        }
        .fixedSize()
    }
}

/// Claude's 5-hour and weekly limits, each split into the projects' parts.
struct LimitsCard: View {
    @ObservedObject var model: Model

    var body: some View {
        let q = model.quota
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Text(L("Claude limitleri", "Claude limits"))
                        .font(.headline)
                    if !q.plan.isEmpty {
                        Chip(text: q.plan.capitalized)
                    }
                    Spacer()
                    Text(model.quotaReadLine)
                        .font(.caption)
                        .foregroundColor(q.failed ? .orange : .secondary)
                    Button {
                        model.refreshQuota()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.borderless)
                    .disabled(q.off)
                    .help(L("Şimdi oku (kendiliğinden 5 dakikada bir okunur)", "Read now (it is read by itself every 5 minutes)"))
                    InfoButton(title: L("Claude limitleri", "Claude limits"), text: model.quotaInfoText)
                }
                if q.off || !q.hasNumbers {
                    Text(QuotaInfo.errorText(q.off ? "off" : q.error))
                        .foregroundColor(q.off || q.error == "never" ? .secondary : .orange)
                } else {
                    HStack(alignment: .top, spacing: 28) {
                        LimitColumn(model: model, key: "five_hour", title: L("5 saatlik", "5-hour"))
                        LimitColumn(model: model, key: "seven_day", title: L("Haftalık", "Weekly"))
                    }
                    LimitLegend(model: model)
                }
                Divider()
                PilotRow(model: model)
            }
        }
    }
}

/// What the pilot does now, and its settings.
struct PilotRow: View {
    @ObservedObject var model: Model
    @State private var showSettings = false

    var body: some View {
        let p = model.snap.pilot
        HStack(spacing: 10) {
            Image(systemName: "gauge.with.dots.needle.67percent")
                .foregroundColor(!p.on ? .secondary : (p.acting && p.why != "week-behind" ? .orange : .green))
            Text(p.line)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button(L("Pilot ayarları", "Pilot settings")) { showSettings = true }
                .popover(isPresented: $showSettings, arrowEdge: .bottom) {
                    PilotSettings(model: model)
                }
            InfoButton(title: "Pilot", text: pilotInfo)
        }
    }
}

struct PilotSettings: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pilot")
                .font(.headline)
            PilotControls(model: model)
        }
        .padding(16)
        .frame(width: 360)
    }
}

/// The pilot's settings, in the overview's popover and on the settings page (3.0.31).
struct PilotControls: View {
    @ObservedObject var model: Model

    var body: some View {
        let p = model.snap.pilot
        VStack(alignment: .leading, spacing: 12) {
            Toggle(L("Limit yaklaşınca yeni işleri yavaşlat", "Slow new work down near the limit"), isOn: Binding(get: { p.on }, set: { model.setPilot($0) }))
            PickerRow(L("Gündüz sana ayrılan pay", "Your share by day"), selection: Binding(get: { p.reserve }, set: { model.setReserve($0) })) {
                ForEach([0, 10, 20, 30, 40], id: \.self) { n in
                    Text(n == 0 ? L("Yok", "None") : L("Son %\(n)", "Last \(n)%")).tag(n)
                }
            }
            .disabled(!p.on)
            Text(L("5 saatlik limitin bu kısmı senin kendi Claude kullanımın için kalır. Gece son %\(p.reserveNight).", "This part of the 5-hour limit stays for your own Claude use. At night the last \(p.reserveNight)%."))
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Toggle(L("Haftalık limiti sıfırlanmaya kadar düzenli harca", "Spend the weekly limit evenly until it resets"), isOn: Binding(get: { p.week }, set: { model.setPilotWeek($0) }))
                .disabled(!p.on)
            Text(L("Kapalıyken haftalık limit hızına karışılmaz; yalnız dolunca durur.", "When off, the weekly pace is left alone; it stops only when the limit is used up."))
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct LimitColumn: View {
    @ObservedObject var model: Model
    let key: String
    let title: String

    var body: some View {
        let w = model.quota.windows[key]
        let est = model.quota.estimate(key)
        let used = est ?? model.quota.openUsed(key)
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline)
                .foregroundColor(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(L(est == nil ? "%\(pctText(used))" : "≈%\(pctText(used))", est == nil ? "\(pctText(used))%" : "≈\(pctText(used))%"))
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .foregroundColor(used >= 90 ? .red : (used >= 75 ? .orange : .primary))
                Text(est == nil ? resetText(w) : L("yerel tahmin · limit okunamıyor", "local estimate · the limit cannot be read"))
                    .font(.caption)
                    .foregroundColor(est == nil ? .secondary : .orange)
            }
            SegmentBar(segments: model.quotaSegments(key))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    func resetText(_ w: QuotaWindow?) -> String {
        guard let w = w else { return L("bilgi yok", "no data") }
        guard w.isOpen, let r = w.reset else { return L("açık pencere yok, ilk istekle başlar", "no open window, it starts with the first request") }
        return L("sıfırlanma \(clockText(r)) · \(fmtLeft(r - nowEpoch())) sonra", "resets \(clockText(r)) · in \(fmtLeft(r - nowEpoch()))")
    }
}

/// Who used how much: each project in both windows, "Mac'te diğer" and "Diğer".
struct LimitLegend: View {
    @ObservedObject var model: Model

    struct Row: Identifiable {
        let id: String
        let color: Color
        let text: String
    }

    var rows: [Row] {
        let q = model.quota
        var names: [String] = []
        for key in ["five_hour", "seven_day"] {
            for sh in q.shares[key] ?? [] where !names.contains(sh.project) {
                names.append(sh.project)
            }
        }
        var out: [Row] = []
        for name in names {
            var parts: [String] = []
            for (key, title) in [("five_hour", L("5 sa", "5 h")), ("seven_day", L("hafta", "week"))] {
                guard let w = q.windows[key], w.isOpen, let sh = q.share(name, in: key) else { continue }
                if let p = sh.pct {
                    parts.append(L("\(title) ≈%\(pctText(p))", "\(title) ≈\(pctText(p))%"))
                } else {
                    parts.append("\(title) \(apiText(sh.usd))")
                }
            }
            if parts.isEmpty { continue }
            let label = name == "_mac" ? L("Mac'te diğer", "Other on the Mac") : name
            out.append(Row(id: name, color: model.quotaColor(name), text: "\(label)  " + parts.joined(separator: " · ")))
        }
        var other: [String] = []
        for (key, title) in [("five_hour", L("5 sa", "5 h")), ("seven_day", L("hafta", "week"))] {
            if let o = q.other[key], q.windows[key]?.isOpen == true {
                other.append(L("\(title) ≈%\(pctText(o))", "\(title) ≈\(pctText(o))%"))
            }
        }
        if !other.isEmpty {
            out.append(Row(id: "_other", color: Theme.other, text: L("Diğer  ", "Other  ") + other.joined(separator: " · ")))
        }
        return out
    }

    var body: some View {
        let list = rows
        VStack(alignment: .leading, spacing: 6) {
            if list.isEmpty {
                Text(L("Bu pencerede Mac'te Claude Code kullanımı yok.", "No Claude Code use on the Mac in this window."))
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                FlowLayout(spacing: 14) {
                    ForEach(list) { row in
                        HStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(row.color)
                                .frame(width: 10, height: 10)
                            Text(row.text)
                                .font(.caption)
                                .lineLimit(1)
                        }
                    }
                }
            }
            if model.quota.windowUSD == nil && !list.isEmpty {
                Text(L("Proje payları ilk 5 saatlik pencere kapanınca yüzde olarak görünecek. Şimdilik API karşılığı görünüyor: aynı iş API'yle yapılsaydı tutacak para. Sen bunu ödemiyorsun; limitinden düşüyor.", "The projects' shares show as percentages once the first 5-hour window closes. For now the API equivalent shows: what the same work would cost with the API. You do not pay it; it comes out of your limit."))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
