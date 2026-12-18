// Flarmony.app — TimelineView (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI

// MARK: - Zaman çizgisi

struct TimelineTab: View {
    @ObservedObject var model: Model
    let ticker = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        let d = model.timeline
        let lanes = model.projects.map { $0.name }
        let f = model.timelineFilter   // 3.0.94: what the legend hides
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(L("Zaman çizgisi", "Timeline"), subtitle: L("Kim ne zaman çalıştı, ağır adımları kim tuttu, kim bekledi.", "Who ran when, who held the heavy steps, who waited.")) {
                    Picker(L("Aralık", "Range"), selection: Binding(get: { model.timelineHours }, set: { v in
                        model.timelineHours = v
                        model.loadTimeline()
                    })) {
                        Text(L("6 saat", "6 hours")).tag(6)
                        Text(L("12 saat", "12 hours")).tag(12)
                        Text(L("24 saat", "24 hours")).tag(24)
                        Text(L("3 gün", "3 days")).tag(72)
                        Text(L("1 hafta", "1 week")).tag(168)   // the owner, 18 Dec 19:49 (3.0.121)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 370)
                }
                TimelineStats(data: f.counted(d, lanes: lanes))
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 6) {
                            Text(L("Projeler", "Projects"))
                                .font(.headline)
                            InfoButton(title: L("Zaman çizgisi nasıl okunur", "How to read the timeline"), text: timelineInfo)
                        }
                        if lanes.isEmpty {
                            Text(L("Kayıtlı proje yok.", "No project registered."))
                                .foregroundColor(.secondary)
                        } else if !d.loaded {
                            ProgressView()
                        } else {
                            LanesChart(data: f.chart(d, lanes: lanes), lanes: f.lanes(lanes))
                            TimelineLegend(model: model)
                        }
                    }
                }
                if !d.limits.isEmpty {
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(L("Claude limitleri", "Claude limits"))
                                .font(.headline)
                            LimitsChart(data: d, five: !f.isHidden(TimelineFilter.five), week: !f.isHidden(TimelineFilter.week))
                            HStack(spacing: 16) {
                                LegendToggle(model: model, key: TimelineFilter.five, group: TimelineFilter.limitLines, keepOne: true,
                                             color: Theme.amber, text: L("5 saatlik", "5-hour"))
                                LegendToggle(model: model, key: TimelineFilter.week, group: TimelineFilter.limitLines, keepOne: true,
                                             color: Color.blue, text: L("Haftalık", "Weekly"))
                            }
                        }
                    }
                }
            }
            .padding(22)
        }
        .onAppear { model.loadTimeline() }
        .onReceive(ticker) { _ in if model.presence == .window { model.loadTimeline() } }   // a closed window reads nothing (3.0.108)
    }
}

struct StatTile: View {
    let value: String
    let title: String
    let icon: String

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Label(title, systemImage: icon)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(value)
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .lineLimit(1)
            }
        }
    }
}

struct TimelineStats: View {
    let data: TimelineData

    var body: some View {
        HStack(spacing: 12) {
            StatTile(value: "\(data.tasksDone)", title: L("Biten görev", "Tasks done"), icon: "checkmark.circle")
            StatTile(value: "\(data.tasksOther)", title: L("Yarım kalan", "Left unfinished"), icon: "exclamationmark.circle")
            StatTile(value: fmtDur(data.heavySeconds), title: L("Ağır adım süresi", "Heavy step time"), icon: "lock")
            StatTile(value: fmtDur(data.waitSeconds), title: L("Ağır adım beklemesi", "Heavy step waiting"), icon: "hourglass")
            StatTile(value: "\(data.reviewerRuns)", title: L("Reviewer turu", "Reviewer runs"), icon: "sparkles")
        }
    }
}

struct LanesChart: View {
    let data: TimelineData
    let lanes: [String]

    var body: some View {
        let tasks = data.of("T")
        let waits = data.of("W")
        let locks = data.of("L")
        let reviews = data.of("V")
        let marks = data.of("M")
        Chart {
            ForEach(tasks) { t in
                BarMark(xStart: .value(L("Başlangıç", "Start"), t.start), xEnd: .value(L("Bitiş", "End"), t.end),
                        y: .value(L("Proje", "Project"), t.project), height: .ratio(0.62))
                    .foregroundStyle(t.color)
                    .cornerRadius(5)
            }
            ForEach(waits) { w in
                BarMark(xStart: .value(L("Başlangıç", "Start"), w.start), xEnd: .value(L("Bitiş", "End"), w.end),
                        y: .value(L("Proje", "Project"), w.project), height: .ratio(0.2))
                    .foregroundStyle(w.color)
            }
            ForEach(locks) { l in
                BarMark(xStart: .value(L("Başlangıç", "Start"), l.start), xEnd: .value(L("Bitiş", "End"), l.end),
                        y: .value(L("Proje", "Project"), l.project), height: .ratio(0.2))
                    .foregroundStyle(l.color)
            }
            ForEach(reviews) { r in
                PointMark(x: .value(L("Zaman", "Time"), r.start), y: .value(L("Proje", "Project"), r.project))
                    .symbol(.diamond)
                    .symbolSize(45)
                    .foregroundStyle(r.color)
            }
            ForEach(marks) { m in
                PointMark(x: .value(L("Zaman", "Time"), m.start), y: .value(L("Proje", "Project"), m.project))
                    .symbol(.triangle)
                    .symbolSize(70)
                    .foregroundStyle(m.color)
            }
            RuleMark(x: .value(L("Şimdi", "Now"), data.to))
                .foregroundStyle(Color.secondary)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        .chartXScale(domain: data.from...data.to)
        .chartYScale(domain: lanes)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 8)) { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel(format: .dateTime.hour().minute())
            }
        }
        .frame(height: CGFloat(lanes.count) * 46 + 36)
    }
}

struct LimitsChart: View {
    let data: TimelineData
    var five = true
    var week = true

    var body: some View {
        Chart {
            ForEach(five ? data.limits : []) { u in
                LineMark(x: .value(L("Zaman", "Time"), u.time), y: .value(L("Yüzde", "Percent"), u.five), series: .value("Limit", L("5 saatlik", "5-hour")))
                    .foregroundStyle(Theme.amber)
                    .interpolationMethod(.stepEnd)
            }
            ForEach(week ? data.limits : []) { u in
                LineMark(x: .value(L("Zaman", "Time"), u.time), y: .value(L("Yüzde", "Percent"), u.week), series: .value("Limit", L("Haftalık", "Weekly")))
                    .foregroundStyle(Color.blue)
                    .interpolationMethod(.stepEnd)
            }
            RuleMark(y: .value(L("Sınır", "Limit"), 100.0))
                .foregroundStyle(Color.red.opacity(0.5))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        .chartXScale(domain: data.from...data.to)
        .chartYScale(domain: 0.0...100.0)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 8)) { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel(format: .dateTime.hour().minute())
            }
        }
        .frame(height: 150)
    }
}

struct LegendSwatch: View {
    let color: Color
    let text: String
    var symbol: String? = nil
    var thin = false
    var off = false   // hidden in its chart (3.0.94): faded and struck through

    var body: some View {
        HStack(spacing: 5) {
            if let s = symbol {
                Image(systemName: s)
                    .font(.caption2)
                    .foregroundColor(color)
            } else {
                RoundedRectangle(cornerRadius: 2)
                    .fill(color)
                    .frame(width: 14, height: thin ? 4 : 10)
            }
            Text(text)
                .font(.caption)
                .strikethrough(off)
                .foregroundColor(.secondary)
        }
        .opacity(off ? 0.35 : 1)
    }
}

/// A legend entry that hides or shows what it names (3.0.94; the owner, 6 Dec 04:15). A click toggles it; ⌥-click leaves
/// only it in its group. With `keepOne` the group's last shown entry stays (a beep).
struct LegendToggle: View {
    @ObservedObject var model: Model
    let key: String
    let group: [String]
    var keepOne = false
    let color: Color
    let text: String
    var symbol: String? = nil
    var thin = false

    var body: some View {
        let off = model.timelineFilter.isHidden(key)
        Button {
            var f = model.timelineFilter
            if NSEvent.modifierFlags.contains(.option) {
                f.solo(key, group: group)
            } else if !f.toggle(key, keepOneOf: keepOne ? group : []) {
                NSSound.beep()
                return
            }
            model.setTimelineFilter(f)
        } label: {
            LegendSwatch(color: color, text: text, symbol: symbol, thin: thin, off: off)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(off ? L("Göstermek için tıkla", "Click to show")
                  : L("Gizlemek için tıkla; ⌥ ile tıklayınca yalnız bu kalır", "Click to hide; ⌥-click to show only this"))
        .accessibilityValue(off ? L("gizli", "hidden") : L("görünüyor", "shown"))
    }
}

struct TimelineLegend: View {
    @ObservedObject var model: Model

    var body: some View {
        let names = model.projects.map { $0.name }
        let projects = names.map { TimelineFilter.project($0) }
        let k = TimelineFilter.kinds
        let n = model.timelineFilter.hiddenCount(projects: names)
        FlowLayout(spacing: 14) {
            ForEach(model.projects) { p in
                LegendToggle(model: model, key: TimelineFilter.project(p.name), group: projects, keepOne: true,
                             color: model.quotaColor(p.name), text: p.name)
            }
            LegendToggle(model: model, key: k[0], group: k, color: Color.gray.opacity(0.5),
                         text: L("soluk: yarım kalan görev", "faded: task left unfinished"))
            LegendToggle(model: model, key: k[1], group: k, color: Theme.amber, text: L("ağır adım", "heavy step"), thin: true)
            LegendToggle(model: model, key: k[2], group: k, color: Color.gray.opacity(0.6),
                         text: L("ağır adım beklemesi", "heavy step waiting"), thin: true)
            LegendToggle(model: model, key: k[3], group: k, color: Color.primary.opacity(0.7),
                         text: L("reviewer turu", "reviewer run"), symbol: "diamond.fill")
            LegendToggle(model: model, key: k[4], group: k, color: Color.orange, text: L("sıra durdu", "queue stopped"),
                         symbol: "triangle.fill")
            LegendToggle(model: model, key: k[5], group: k, color: Color.red, text: L("limit doldu", "limit reached"),
                         symbol: "triangle.fill")
            if n > 0 {
                Button(L("\(n) gizli · Hepsini göster", "\(n) hidden · Show all")) {
                    var f = model.timelineFilter
                    f.showAll()
                    model.setTimelineFilter(f)
                }
                .buttonStyle(.link)
                .font(.caption)
            }
        }
    }
}
