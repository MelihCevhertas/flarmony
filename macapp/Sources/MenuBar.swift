// Flarmony.app — MenuBar (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI

// MARK: - Menu bar

struct MenuTitle: View {
    @ObservedObject var model: Model

    var body: some View {
        let t = model.snap.menuTitle
        HStack(spacing: 4) {
            Image(nsImage: MenuIcon.image)
            if !t.isEmpty {
                Text(t)
            }
        }
    }
}

func quotaMenuText(_ q: QuotaInfo) -> String {
    L("Claude limiti: 5 saat %\(pctText(q.openUsed("five_hour"))) · hafta %\(pctText(q.openUsed("seven_day")))", "Claude limit: 5 hours \(pctText(q.openUsed("five_hour")))% · week \(pctText(q.openUsed("seven_day")))%")
}

struct MenuBarContent: View {
    @ObservedObject var model: Model
    let openMain: () -> Void

    var body: some View {
        let s = model.snap
        let att = model.allAttention.filter { $0.rank <= 2 }
        Group {
            if !s.ok {
                Text(L("Flarmony okunamadı", "Could not read Flarmony"))
            }
            if att.isEmpty {
                Text(L("Her şey yolunda", "All is well"))
            } else {
                Text(L("Senden beklenen: \(att.count)", "Waiting on you: \(att.count)"))
                ForEach(Array(att.prefix(5))) { item in
                    Text("• " + item.short)
                }
            }
            Divider()
            ForEach(model.projects) { p in
                let st = s.state(p.name)
                Text(st.short.isEmpty ? "\(p.name): \(st.title)" : "\(p.name): \(st.title) · \(st.short)")
            }
            if model.quota.hasNumbers {
                Divider()
                Text(quotaMenuText(model.quota))
            }
        }
        Divider()
        Button(L("Flarmony'yi aç", "Open Flarmony")) { openMain() }
        Button(L("Ayarlar", "Settings")) {
            model.tab = 5
            openMain()
        }
        if s.openAsks > 0 {
            Button(L("Soruları aç", "Open the questions")) {
                model.openAsks()
                openMain()
            }
        }
        Menu(L("Yeni görevler: \(budgetName(s.budget))", "New tasks: \(budgetName(s.budget))")) {
            ForEach(["normal", "tight", "stop"], id: \.self) { mode in
                Button((mode == s.budget ? "✓ " : "") + budgetName(mode)) { model.setBudget(mode) }
            }
        }
        Button(L("Yenile", "Refresh")) { model.refresh() }
        Divider()
        Button(L("Çık", "Quit")) { NSApp.terminate(nil) }
    }
}
