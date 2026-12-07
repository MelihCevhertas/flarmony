// Flarmony.app — Tasks (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI

// MARK: - Tasks: queued and finished; a click on the id shows the task's short name

/// The task's short name (the reviewer's Turkish brief), in a popover that closes when you click outside it.
struct TaskBriefView: View {
    let id: String
    let name: String
    var openReport: (() -> Void)? = nil
    var reason: String = ""
    var showDiff: (() -> Void)? = nil
    /// A finished task's card (3.0.38): it says when there is no reason or no commit
    var finished = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(id)
                .font(.caption.weight(.semibold).monospaced())
                .foregroundColor(.secondary)
            Text(name)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            // the reason and the commits, or a line saying there are none (3.0.38: a missing reason or diff was
            // just not shown, so the card did not tell "none" from "not loaded")
            if finished || !reason.isEmpty {
                Text(reason.isEmpty ? L("Reviewer'ın gerekçesi yok (henüz bakmadı ya da yazmadı; Flarmony ona sorar).", "No reason from the reviewer (not reviewed yet, or none written; Flarmony asks it).")
                                    : "Reviewer: " + reason)
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if let o = openReport {
                    Button(L("Raporu aç", "Open the report")) { o() }
                }
                if let d = showDiff {
                    Button(L("Farkı göster", "Show the diff")) { d() }
                } else if finished {
                    Text(L("Commit yok: görev kod değiştirmedi (başında ve sonunda aynı commit).", "No commits: the task changed no code (the same commit at its start and end)."))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(14)
        .frame(width: 360, alignment: .leading)
    }
}

/// The task's id as a button: a click shows its short name.
struct TaskIdButton: View {
    let id: String
    let name: String
    var openReport: (() -> Void)? = nil
    var reason: String = ""
    var showDiff: (() -> Void)? = nil
    var finished = false
    @State private var shown = false

    var body: some View {
        Button { shown = true } label: {
            Text(id)
                .font(.body.weight(.semibold))
                .foregroundColor(.accentColor)
        }
        .buttonStyle(.plain)
        .help(L("Ne olduğunu görmek için tıkla", "Click to see what it is"))
        .popover(isPresented: $shown, arrowEdge: .bottom) {
            TaskBriefView(id: id, name: name, openReport: openReport, reason: reason,
                          showDiff: showDiff.map { d in { shown = false; d() } }, finished: finished)
        }
    }
}

/// A task waiting in the queue (or running): its place, its id, why it waits.
struct QueuedTaskRow: View {
    let item: WorkItem
    var canMove = false
    var move: ((Int) -> Void)? = nil   // to this place in the list (1 = top)
    var count = 0

    var body: some View {
        HStack(spacing: 10) {
            Text("\(item.order)")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundColor(.secondary)
                .frame(width: 18)
            TaskIdButton(id: item.id, name: item.name)
            Spacer(minLength: 6)
            ForEach(Array(badges.enumerated()), id: \.offset) { _, b in
                Chip(text: b.0, color: b.1)
            }
            if canMove, let m = move {
                Menu {
                    Button(L("En başa al", "Move to the top")) { m(1) }
                    Button(L("Bir yukarı", "One up")) { m(item.order - 1) }
                    Button(L("Bir aşağı", "One down")) { m(item.order + 1) }
                    Button(L("En sona al", "Move to the bottom")) { m(count) }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(L("Sırasını değiştir (satırı sürükleyip başka bir satırın üstüne de bırakabilirsin)", "Change its place (you can also drag the row onto another row)"))
            }
        }
        .contentShape(Rectangle())
    }

    var badges: [(String, Color)] {
        var out: [(String, Color)] = []
        switch item.state {
        case "running": out.append((L("çalışıyor", "running"), .green))
        case "next": out.append((L("sıradaki", "next"), .blue))
        case "night": out.append((L("gece başlar", "starts at night"), .purple))
        case "depends": out.append((L("önce \(item.depends)", "after \(item.depends)"), .orange))
        case "writing": out.append((L("yazılıyor", "being written"), .secondary))
        default: out.append((L("sırada", "queued"), .secondary))
        }
        if item.prio.uppercased().hasPrefix("P1") { out.append(("acil", .red)) }
        return out
    }
}

/// A finished task: its id, how it ended, what the reviewer said, its share of the limit.
struct DoneTaskRow: View {
    @ObservedObject var model: Model
    let project: ProjectItem
    let task: TaskCost
    let text: TaskText?
    let onRevert: () -> Void

    @State private var diffShown = false

    var name: String { taskName(brief: text?.brief ?? "", title: text?.title ?? "", id: task.task) }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: task.status == "done" ? "checkmark.circle.fill" : "exclamationmark.circle")
                .foregroundColor(task.status == "done" ? .green : .orange)
            TaskIdButton(id: task.task, name: name,
                         openReport: { model.reveal(project.path + "/" + project.reports + "/task_\(task.task).md") },
                         reason: text?.reason ?? "",
                         showDiff: task.hasCommits || task.noRecord ? { diffShown = true } : nil, finished: true)
            Text("\(reportStatus(task.status)) · \(fmtDur(task.end - task.start)) · \(clockText(task.end))")
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
            if task.outcome == "accepted" {
                Label("kabul", systemImage: "checkmark.seal")
                    .font(.caption)
                    .foregroundColor(.green)
                    .help(L("Reviewer bu görevi kabul etti.", "The reviewer accepted this task."))
            } else if task.outcome == "rejected" {
                Label(L("geri döndü", "came back"), systemImage: "arrow.uturn.backward.circle")
                    .font(.caption)
                    .foregroundColor(.orange)
                    .help(L("Reviewer bu görevi kabul etmedi: eksik kaldı, testi geçmedi ya da düzeltme istendi.", "The reviewer did not accept this task: it was incomplete, failed its tests or a fix was asked for."))
            }
            Spacer(minLength: 6)
            // older than 8 days (3.0.33): listed for its commits and reason; its cost is no longer read
            if task.method == "old" {
                Text(L("8 günden eski", "over 8 days old"))
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
            Text((task.method == "session" ? "" : "≈ ") + (weekShareText(task.usd, model.quota) ?? apiText(task.usd)))
                .font(.callout)
                .help(apiText(task.usd) + L(": aynı iş API'yle yapılsaydı tutacak para. Ödemiyorsun; limitinden düşüyor. ", ": what the same work would cost with the API. You do not pay it; it comes out of your limit. ")
                      + (task.method == "session" ? L("Bu görevin kendi oturumundan ölçüldü (açılış ve alt ajanlar dahil).", "Measured from this task's own session (start-up and subagents included).")
                         : L("Tahmin: projenin o 10 dakikalık dilimlerdeki kullanımı; aynı anda başka bir oturum çalıştıysa karışmış olabilir.", "Estimate: the project's use in those 10-minute slices; another session running at the same time may be mixed in.")))
            }
            if task.hasCommits {
                Button(L("Geri al…", "Revert…")) { onRevert() }
                    .buttonStyle(.borderless)
                    .help(L("\(task.task) görevinin commit'lerini geri alır (\(task.from)..\(task.to))", "Reverts the commits of \(task.task) (\(task.from)..\(task.to))"))
            }
        }
        .sheet(isPresented: $diffShown) {
            DiffSheet(model: model, project: project.name, task: task.task, name: name)
        }
    }
}

/// What a task changed: its commits and the whole diff (flarmony diff --full), read-only. 3.0.43 (a long patch
/// took a third click): all of it here, drawn in pieces of 800 lines as it scrolls; "Dosyada aç" for an editor.
struct DiffSheet: View {
    @ObservedObject var model: Model
    let project: String
    let task: String
    let name: String
    @Environment(\.dismiss) private var dismiss
    @State private var chunks: [AttributedString] = [AttributedString(L("Yükleniyor…", "Loading…"))]
    @State private var lineCount = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(project) · \(task)")
                        .font(.headline)
                    Text(name)
                        .font(.callout)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                Spacer()
                if lineCount > 0 {
                    Text(L("\(lineCount) satır", "\(lineCount) lines"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                if lineCount > 2000 {
                    Button(L("Dosyada aç", "Open in a file")) { model.openFullDiff(project, task) }
                        .help(L("Farkın tamamı bir dosyada, varsayılan düzenleyicide", "The whole diff in a file, in the default editor"))
                }
                Button(L("Kapat", "Close")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            ScrollView([.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(chunks.indices, id: \.self) { i in
                        Text(chunks[i])
                            .font(.system(.callout, design: .monospaced))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
            }
            .background(Color(nsColor: .textBackgroundColor))
            .cornerRadius(6)
        }
        .padding(16)
        .frame(width: 820, height: 620)
        .onAppear {
            model.loadDiff(project, task, full: true) { out in
                let t = out.isEmpty ? L("Fark yok.", "No diff.") : out
                DispatchQueue.global(qos: .userInitiated).async {
                    let c = diffChunks(t)
                    let n = t.split(separator: "\n", omittingEmptySubsequences: false).count
                    DispatchQueue.main.async { chunks = c; lineCount = n }
                }
            }
        }
    }
}

/// One line of a diff, coloured: added green, removed red, hunk headers blue, file headers (and, above the first
/// "diff --git", the "# " title) bold. The commit list above the first file has "- <sha> <subject>" lines: not removals.
func diffLine(_ l: String, inDiff: Bool, newline: Bool) -> AttributedString {
    var a = AttributedString(l + (newline ? "\n" : ""))
    if !inDiff {
        if l.hasPrefix("# ") { a.inlinePresentationIntent = .stronglyEmphasized }
    } else if l.hasPrefix("+") && !l.hasPrefix("+++") {
        a.foregroundColor = .green
    } else if l.hasPrefix("-") && !l.hasPrefix("---") {
        a.foregroundColor = .red
    } else if l.hasPrefix("@@") {
        a.foregroundColor = .blue
    } else if l.hasPrefix("diff --git") {
        a.inlinePresentationIntent = .stronglyEmphasized
    }
    return a
}

/// A whole diff in pieces of `size` lines (3.0.43): no line is left out, each piece is drawn only when it scrolls in.
func diffChunks(_ s: String, size: Int = 800) -> [AttributedString] {
    var chunks: [AttributedString] = []
    var cur = AttributedString()
    var n = 0
    var inDiff = false
    let lines = s.split(separator: "\n", omittingEmptySubsequences: false)
    for (i, raw) in lines.enumerated() {
        let l = String(raw)
        if l.hasPrefix("diff --git") { inDiff = true }
        let endsPiece = n == size - 1 || i == lines.count - 1
        cur.append(diffLine(l, inDiff: inDiff, newline: !endsPiece))
        n += 1
        if n == size { chunks.append(cur); cur = AttributedString(); n = 0 }
    }
    if n > 0 || chunks.isEmpty { chunks.append(cur) }
    return chunks
}

/// A diff with its added lines green, removed lines red, hunk headers blue and file headers bold (2.7.1).
/// Very long diffs are cut at 4000 lines (the sheet itself uses diffChunks, all of it).
func diffColored(_ s: String) -> AttributedString {
    var out = AttributedString()
    let lines = s.split(separator: "\n", omittingEmptySubsequences: false)
    var inDiff = false
    for (i, raw) in lines.prefix(4000).enumerated() {
        let l = String(raw)
        if l.hasPrefix("diff --git") { inDiff = true }
        out.append(diffLine(l, inDiff: inDiff, newline: i < lines.count - 1))
    }
    if lines.count > 4000 {
        out.append(AttributedString(L("\n… \(lines.count - 4000) satır daha (Terminal: flarmony diff)", "\n… \(lines.count - 4000) more lines (Terminal: flarmony diff)")))
    }
    return out
}

struct MessagesSheet: View {
    @ObservedObject var model: Model
    let project: String
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var result = ""
    @State private var sending = false
    @State private var fireURL = ""
    @State private var fireToken = ""
    @State private var fireResult = ""

    var body: some View {
        let msgs = model.snap.messages[project] ?? []
        let fire = model.snap.fire[project] ?? FireInfo()
        let label = (model.snap.reviewers[project]?.id ?? "").components(separatedBy: " - ").first ?? ""
        let taskName = label.isEmpty ? "\(project) reviewer" : label
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("\(project) · reviewer'a mesaj", "\(project) · message to the reviewer"))
                    .font(.headline)
                Spacer()
                Button(L("Kapat", "Close")) { dismiss() }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if msgs.isEmpty {
                            Text(L("Henüz mesaj yok. Reviewer okuduğunda cevabı burada görünür.", "No message yet. When the reviewer reads it, its answer shows here."))
                                .foregroundColor(.secondary)
                        }
                        ForEach(msgs) { m in
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(m.id) · \(m.time) · \(m.stateText)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text(m.text)
                                    .padding(6)
                                    .background(Color.accentColor.opacity(0.12))
                                    .cornerRadius(6)
                                    .textSelection(.enabled)
                                if !m.reply.isEmpty {
                                    Text(m.reply)
                                        .padding(6)
                                        .background(Color(nsColor: .controlBackgroundColor))
                                        .cornerRadius(6)
                                        .textSelection(.enabled)
                                }
                            }
                            .id(m.id)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 240)
                .onAppear { if let l = msgs.last { proxy.scrollTo(l.id, anchor: .bottom) } }
            }
            HStack {
                Button(L("Ne durumdayız?", "Where are we?")) { text = L("Ne durumdayız?", "Where are we?") }
                Button(L("Sıradaki işleri öner", "Suggest the next work")) { text = L("Sıradaki işler için öneri yaz; ben onaylayayım.", "Write a suggestion for the next work; I will approve it.") }
                Spacer()
            }
            TextEditor(text: $text)
                .frame(height: 70)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.4)))
            HStack {
                Button(sending ? L("Gönderiliyor…", "Sending…") : L("Gönder", "Send")) {
                    sending = true
                    model.sendMessage(project, text) { ok, msg in
                        sending = false
                        result = msg
                        if ok { text = "" }
                    }
                }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(sending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Text(result)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(3)
            }
            Text(fire.ready
                 ? (fire.busy ? L("Anında başlatma kurulu · reviewer şu an çalışıyor.", "Instant start set up · the reviewer is running now.") : L("Anında başlatma kurulu: mesaj gönderince reviewer hemen çalışır.", "Instant start set up: the reviewer runs at once when you send a message."))
                 : L("Mesajın reviewer'ın sıradaki turunda işlenir (gündüz en geç 1 saat, gece 2 saat). \"\(taskName)\" bu Mac'e bağlı bir görev; bu tür görevlerde API tetikleyicisi olmadığı için anında başlatma kurulamıyor.", "Your message is handled in the reviewer's next run (within 1 hour by day, 2 hours at night). \"\(taskName)\" is a task tied to this Mac; such tasks have no API trigger, so instant start cannot be set up."))
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if fire.ready {
                Button(L("Anında başlatmayı kaldır", "Remove instant start")) { model.removeFire(project) }
            }
        }
        .padding(16)
        .frame(width: 660, height: 640)
    }
}
