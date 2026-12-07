// Flarmony.app — OverviewProjects (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI

struct ProjectsGrid: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("Projeler", "Projects"))
                    .font(.title3.weight(.semibold))
                Spacer()
                Text(L("Sırayı soldaki listeden sürükleyerek değiştirirsin.", "Change the order by dragging in the list on the left."))
                    .font(.caption)
                    .foregroundColor(.secondary)
                Button {
                    model.showAddProject = true
                } label: {
                    Label(L("Proje ekle", "Add a project"), systemImage: "plus")
                }
                .buttonStyle(.borderless)
            }
            if model.projects.isEmpty {
                Card {
                    Text(L("Kayıtlı proje yok. \"Proje ekle\" ile ilk projeni ekle.", "No project registered. Add your first one with \"Add a project\"."))
                        .foregroundColor(.secondary)
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 14, alignment: .top)],
                      alignment: .leading, spacing: 14) {
                ForEach(model.projects) { p in
                    ProjectCard(model: model, project: p)
                        .contextMenu {
                            Button(L("Ayrıntılar ve ayarlar", "Details and settings")) { model.openProject(p.name) }
                            Divider()
                            Button(L("En üste taşı", "Move to the top")) { withAnimation { model.moveProject(p.name, by: -1000) } }
                            Button(L("Yukarı taşı", "Move up")) { withAnimation { model.moveProject(p.name, by: -1) } }
                            Button(L("Aşağı taşı", "Move down")) { withAnimation { model.moveProject(p.name, by: 1) } }
                            Button(L("En alta taşı", "Move to the bottom")) { withAnimation { model.moveProject(p.name, by: 1000) } }
                        }
                }
            }
        }
    }
}

/// One project: its state in words, what happens now, a few facts, and the one thing to do.
struct ProjectCard: View {
    @ObservedObject var model: Model
    let project: ProjectItem
    @State private var confirmStop = false
    @State private var showMessages = false

    var body: some View {
        let st = model.snap.state(project.name)
        Card(tint: cardTint(st)) {
            VStack(alignment: .leading, spacing: 10) {
                header(st)
                Text(st.detail)
                    .fixedSize(horizontal: false, vertical: true)
                chips(st)
                lastReport
                Divider()
                footer(st)
            }
        }
        .sheet(isPresented: $showMessages) {
            MessagesSheet(model: model, project: project.name)
        }
        .confirmationDialog(L("\(project.name) çalışması durdurulsun mu?", "Stop the run of \(project.name)?"), isPresented: $confirmStop) {
            Button(L("Durdur", "Stop"), role: .destructive) { model.stopRun(project.name) }
            Button(L("Vazgeç", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("Süren görev yarım kalır; reviewer bir sonraki turunda yeniden planlar.", "The running task is left unfinished; the reviewer plans it again in its next run."))
        }
    }

    func cardTint(_ st: ProjectState) -> Color? {
        switch st.tone {
        case .mine: return Theme.amber
        case .bad: return Color.red.opacity(0.6)
        default: return nil
        }
    }

    func header(_ st: ProjectState) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(model.quotaColor(project.name))
                .frame(width: 10, height: 10)
            Text(project.name)
                .font(.headline)
                .lineLimit(1)
            if project.prio == "1" {
                Chip(text: L("Öncelikli", "Priority"), icon: "arrow.up", color: Theme.amber)
            }
            Spacer(minLength: 6)
            StatusBadge(title: st.title, icon: st.icon, tone: st.tone)
                .help(st.detail)
        }
    }

    func chips(_ st: ProjectState) -> some View {
        let s = model.snap
        let mode = s.mode(project.name)
        let q = s.queues[project.name] ?? QueueInfo()
        let asks = s.asksCount[project.name] ?? 0
        let reviewerBusy = s.fire[project.name]?.busy ?? false
        return FlowLayout(spacing: 6) {
            if mode != "off" {
                Chip(text: modeName(mode), icon: modeIcon(mode))
                    .help(modeExplanation(mode))
            }
            if q.queued > 0 && st.code != "queued" {
                Chip(text: L("\(q.queued) görev sırada", "\(q.queued) tasks queued"), icon: "list.number")
            }
            if asks > 0 && st.code != "asks" {
                Chip(text: L("\(asks) soru", "\(asks) questions"), icon: "questionmark.bubble", color: Theme.amber)
            }
            if reviewerBusy {
                Chip(text: L("Reviewer çalışıyor", "Reviewer running"), icon: "sparkles")
                    .help(L("Bulutta çalışan reviewer şu an bu projenin işini planlıyor.", "The reviewer in the cloud is planning this project's work now."))
            }
        }
    }

    @ViewBuilder var lastReport: some View {
        if let p = model.progress[project.name], !p.file.isEmpty, p.file != "-" {
            HStack(spacing: 5) {
                Image(systemName: "doc.text")
                    .foregroundColor(.secondary)
                Text(L("Son rapor: \(p.title)", "Last report: \(p.title)"))
                    .lineLimit(1)
                Text(L("· \(reportStatus(p, model.snap.state(project.name))) · \(fmtDur(p.age)) önce", "· \(reportStatus(p, model.snap.state(project.name))) · \(fmtDur(p.age)) ago"))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
            .font(.caption)
        }
    }

    func footer(_ st: ProjectState) -> some View {
        HStack(spacing: 8) {
            PrimaryActions(model: model, project: project, state: st, confirmStop: $confirmStop)
            Spacer(minLength: 4)
            ViewThatFits(in: .horizontal) {
                reviewerButton(full: true)
                reviewerButton(full: false)
            }
            moreMenu
        }
    }

    func reviewerButton(full: Bool) -> some View {
        Button {
            showMessages = true
        } label: {
            if full {
                Label(unansweredLabel, systemImage: "bubble.left")
            } else {
                Image(systemName: "bubble.left")
            }
        }
        .help(L("Reviewer'a yaz: \"Ne durumdayız?\" gibi bir mesaj; reviewer cevabını burada yazar.", "Write to the reviewer: a message like \"Where are we?\"; the reviewer writes its answer here."))
    }

    var unansweredLabel: String {
        let n = (model.snap.messages[project.name] ?? []).filter { $0.state != "answered" }.count
        return n > 0 ? L("Reviewer'a yaz (\(n))", "Write to the reviewer (\(n))") : L("Reviewer'a yaz", "Write to the reviewer")
    }

    var moreMenu: some View {
        let s = model.snap
        let mode = s.mode(project.name)
        let run = s.runs[project.name] ?? RunInfo()
        let sess = s.sessions[project.name] ?? SessionInfo()
        let hasReport = (model.progress[project.name]?.file ?? "-") != "-" && !(model.progress[project.name]?.file ?? "").isEmpty
        return Menu {
            Button(L("Ayrıntılar ve ayarlar", "Details and settings")) { model.openProject(project.name) }
            Button(L("Son raporu aç", "Open the last report")) { model.openReport(project.name) }
                .disabled(!hasReport)
            Button(L("Son çalışma kaydını aç", "Open the last run log")) { model.openLog(run.log) }
                .disabled(run.log.isEmpty)
            Button(L("Klasörü aç", "Open the folder")) { model.reveal(project.path) }
            Divider()
            if mode == "headless" && run.state != "running" {
                Button(L("Şimdi başlat", "Start now")) { model.runNow(project.name) }
            }
            if mode == "interactive" && sess.running {
                Button(L("Oturumu yenile", "Restart the session")) { model.restartSession(project.name) }
            }
            if run.state == "running" {
                Button(L("Çalışmayı durdur…", "Stop the run…")) { confirmStop = true }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L("Diğer işlemler", "More actions"))
    }
}

/// The one or two things to do for a project's state (the card and the project's page show the same).
struct PrimaryActions: View {
    @ObservedObject var model: Model
    let project: ProjectItem
    let state: ProjectState
    @Binding var confirmStop: Bool

    var body: some View {
        let run = model.snap.runs[project.name] ?? RunInfo()
        let mode = model.snap.mode(project.name)
        HStack(spacing: 8) {
            switch state.code {
            case "asks":
                Button(L("Cevapla", "Answer")) { model.openAsks(project.name) }
                    .buttonStyle(.borderedProminent)
            case "failing":
                Button(L("Kaydı aç", "Open the log")) { model.openLog(run.log) }
                    .disabled(run.log.isEmpty)
                Button(L("Yeniden dene", "Try again")) { model.runNow(project.name) }
                    .buttonStyle(.borderedProminent)
            case "nosession":
                Button(L("Oturumu başlat", "Start the session")) { model.startExecutor(project) }
                    .buttonStyle(.borderedProminent)
            case "notick":
                Button(L("Oturumu yenile", "Restart the session")) { model.restartSession(project.name) }
                    .buttonStyle(.borderedProminent)
            case "queued":
                if mode == "headless" && state.b == "next" {
                    Button(L("Şimdi başlat", "Start now")) { model.runNow(project.name) }
                        .buttonStyle(.borderedProminent)
                        .help(L("2 dakikalık kontrolü beklemeden başlatır.", "Starts it without waiting for the 2-minute check."))
                }
            case "limit":
                Button(L("Şimdi dene", "Try now")) { model.clearLimit() }
            case "working", "starting":
                if run.state == "running" {
                    Button(L("Durdur…", "Stop…")) { confirmStop = true }
                }
            case "off":
                Button(L("Arka planda çalıştır", "Run in the background")) { model.setMode(project.name, "headless") }
            default:
                EmptyView()
            }
        }
        .fixedSize()
    }
}

/// "Limit: 5 sa ≈%12 · hafta ≈%4"; before calibration the API value: "Limit: 5 sa $1,20 API karşılığı · …"
func quotaCardText(_ q: QuotaInfo, _ project: String) -> String? {
    var parts: [String] = []
    for (title, key) in [(L("5 sa", "5 h"), "five_hour"), (L("hafta", "week"), "seven_day")] {
        guard let w = q.windows[key], w.isOpen, let sh = q.share(project, in: key) else { continue }
        if let p = sh.pct {
            parts.append(L("\(title) ≈%\(pctText(p))", "\(title) ≈\(pctText(p))%"))
        } else {
            parts.append("\(title) \(apiText(sh.usd))")
        }
    }
    return parts.isEmpty ? nil : "Limit: " + parts.joined(separator: " · ")
}

/// 12.4 → "$12,40"
func usdText(_ v: Double) -> String {
    "$" + String(format: "%.2f", v).replacingOccurrences(of: ".", with: ",")
}

/// What the work would have cost through the paid Claude API. The owner pays nothing per task (their plan's limits cover
/// it): the number only compares tasks and turns use into a share of the limit.
func apiText(_ v: Double) -> String { usdText(v) + L(" API karşılığı", " API equivalent") }

/// The same use as a part of the weekly limit, once a closed 5-hour window has calibrated it.
func weekShareText(_ usd: Double, _ q: QuotaInfo) -> String? {
    guard let k = q.weekUSD, k > 0 else { return nil }
    let p = usd / k * 100
    return p < 0.1 ? L("haftalık limitten %0,1'den az", "less than 0.1% of the weekly limit") : L("haftalık limitten ≈%\(pctText(p))", "≈\(pctText(p))% of the weekly limit")
}

var apiValueInfo: String {
    L("""
Claude'u planının limitleriyle kullanıyorsun: görevler için ayrıca para ödemiyorsun, kullandıkları 5 saatlik ve haftalık limitinden düşüyor.

"API karşılığı", aynı iş Claude API'siyle (kullandıkça öde) yapılsaydı tutacak paradır. Faturana yansımaz. Flarmony bunu yalnız ölçü olarak kullanır: görevleri birbiriyle kıyaslamak ve kullanımı limit yüzdesine çevirmek için.

Limit yüzdesi tahmindir: kapanan 5 saatlik pencerelerden "API karşılığı $1, limitin yüzde kaçı" oranı çıkarılır. Aynı 10 dakikada iki görev çalıştıysa ikisinin kullanımı birlikte sayılabilir.
""",
      """
You use Claude with your plan's limits: you pay nothing extra for the tasks; what they use comes out of your 5-hour and weekly limits.

"API equivalent" is what the same work would cost with the Claude API (pay as you go). It is not on your bill. Flarmony uses it only as a measure: to compare tasks with each other and to turn use into a share of the limit.

The share of the limit is an estimate: from the closed 5-hour windows it works out what share of the limit $1 of API equivalent is. If two tasks ran in the same 10 minutes, their use may be counted together.
""")
}

/// The heavy steps (emulator, build, tests): one at a time on this Mac; who has it, who waits.
struct HeavyStepsCard: View {
    @ObservedObject var model: Model

    var body: some View {
        let s = model.snap
        let waiting = s.queue.filter { $0.state != "expired" }
        Card {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Text(L("Ağır adımlar", "Heavy steps"))
                        .font(.headline)
                    InfoButton(title: L("Ağır adımlar", "Heavy steps"), text: heavyInfo)
                    Text(L("emülatör, build, test: aynı anda bir tane", "emulator, build, test: one at a time"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button(L("Zaman çizgisinde gör", "See it on the timeline")) { model.tab = 4 }
                        .buttonStyle(.borderless)
                }
                if s.lock.held {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.fill")
                            .foregroundColor(Theme.amber)
                        Circle()
                            .fill(model.quotaColor(s.lock.project))
                            .frame(width: 8, height: 8)
                        Text("\(s.lock.project) · \(s.lock.task) · \(s.lock.step)")
                            .bold()
                        Text("· \(fmtDur(s.lock.age))")
                            .foregroundColor(.secondary)
                    }
                    if !s.lock.flags.isEmpty {
                        Text(L("Bu adım bir süredir kendini yenilemiyor; sıradaki adım onu kendisi devralır. Senden bir şey gerekmiyor.", "This step has not renewed itself for a while; the next step takes it over by itself. Nothing is needed from you."))
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                } else {
                    Text(L("Şu an ağır adım yok.", "No heavy step now."))
                        .foregroundColor(.secondary)
                }
                ForEach(waiting) { q in
                    HStack(spacing: 8) {
                        Text("\(q.pos).")
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                        Circle()
                            .fill(model.quotaColor(q.project))
                            .frame(width: 7, height: 7)
                        Text("\(q.project) · \(q.task) · \(q.step)")
                        Text(L("· \(fmtDur(q.waited)) bekliyor\(q.aged ? " · uzun beklediği için öne alındı" : "")", "· waiting \(fmtDur(q.waited))\(q.aged ? " · moved ahead after a long wait" : "")"))
                            .foregroundColor(.secondary)
                    }
                    .font(.callout)
                }
                ForEach(s.residents) { r in
                    HStack(spacing: 8) {
                        Image(systemName: r.overdue ? "clock.badge.exclamationmark" : "clock")
                            .foregroundColor(r.overdue ? .orange : .secondary)
                        Text(L("Açık bırakıldı: \(r.project) · \(r.what) · \(r.until)'e kadar\(r.overdue ? " · süresi geçti" : "")", "Left on: \(r.project) · \(r.what) · until \(r.until)\(r.overdue ? " · overdue" : "")"))
                            .foregroundColor(r.overdue ? .orange : .primary)
                    }
                    .font(.callout)
                }
                Text(L("Ağır adım için bekleme: bu hafta \(fmtDur(s.waitsThis)) · geçen hafta \(fmtDur(s.waitsLast))\(s.macMini ? " · Mac mini ölçütü karşılandı" : "")", "Waiting for heavy steps: this week \(fmtDur(s.waitsThis)) · last week \(fmtDur(s.waitsLast))\(s.macMini ? " · the Mac mini criterion is met" : "")"))
                    .font(.caption)
                    .foregroundColor(s.macMini ? .orange : .secondary)
            }
        }
    }
}
