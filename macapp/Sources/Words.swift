// Flarmony.app — Words (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI

// MARK: - Words

/// One vocabulary for every screen.
func modeName(_ m: String) -> String {
    switch m {
    case "headless": return L("Arka planda", "In the background")
    case "off": return L("Kapalı", "Off")
    default: return L("Terminal'de", "In Terminal")
    }
}

func modeIcon(_ m: String) -> String {
    switch m {
    case "headless": return "gearshape.2"
    case "off": return "power"
    default: return "terminal"
    }
}

func modeExplanation(_ m: String, agent: String = "claude") -> String {
    switch m {
    case "headless":
        return L("\(agent == "codex" ? "Codex" : "Claude Code") görünmeden çalışır. Reviewer bir görev hazırlayınca Flarmony en geç 2 dakika içinde başlatır, görev bitince kapatır. Terminal penceresi açılmaz, boşta token harcanmaz.", "\(agent == "codex" ? "Codex" : "Claude Code") runs out of sight. When the reviewer readies a task, Flarmony starts it within 2 minutes and closes it when the task ends. No Terminal window opens, no tokens are spent while idle.")
    case "off":
        return L("Bu projeye yeni görev başlatılmaz. Süren bir görev varsa bitirilir.", "No new task starts in this project. A running task is finished.")
    default:
        return L("Claude Code bir Terminal penceresinde sürekli açık durur ve görevleri kendisi alır. Ne yaptığını canlı izleyebilirsin, ama boştayken de düzenli kontrol yaptığı için token harcar. Pencereyi kapatırsan iş durur.", "Claude Code stays open in a Terminal window and takes the tasks itself. You can watch it live, but it spends tokens while idle too because it checks regularly. Closing the window stops the work.")
    }
}

var modeInfo: String {
    L("""
Arka planda (önerilen): Claude Code görünmeden çalışır. Reviewer bir görev hazırlayınca Flarmony en geç 2 dakika içinde başlatır, görev bitince kapatır. Terminal penceresi açılmaz, boşta token harcanmaz.

Terminal'de: Claude Code bir Terminal penceresinde sürekli açık durur ve görevleri kendisi alır. Ne yaptığını canlı izleyebilirsin; ama boştayken de düzenli kontrol yaptığı için token harcar. Flarmony oturumu birkaç saatte bir, boş bir anında temiz bağlamla yeniler. Pencereyi kapatırsan iş durur.

Kapalı: Bu projeye yeni görev başlatılmaz. Süren bir görev varsa bitirilir. Projeyi bir süre dinlendirmek için.
""",
      """
In the background (recommended): Claude Code runs out of sight. When the reviewer readies a task, Flarmony starts it within 2 minutes and closes it when the task ends. No Terminal window opens, no tokens are spent while idle.

In Terminal: Claude Code stays open in a Terminal window and takes the tasks itself. You can watch it live, but it spends tokens while idle too because it checks regularly. Flarmony restarts the session with a clean context every few hours, at an idle moment. Closing the window stops the work.

Off: no new task starts in this project. A running task is finished. To let a project rest for a while.
""")
}

var newTasksInfo: String {
    L("""
Reviewer'ların hazırladığı görevlerin başlayıp başlamayacağını belirler. Bütün projeler için geçerlidir.

Başlasın: hazır olan her görev sırası gelince başlar.

Yalnız öncelikli: yalnız reviewer'ın acil diye işaretlediği (P1) görevler başlar, diğerleri bekler. Claude limiti dolmak üzereyken işe yarar.

Beklesin: hiçbir yeni görev başlamaz. Süren görevler yarıda kesilmez, bitirilir.

Tek bir projeyi durdurmak için o projenin çalışma biçimini Kapalı yap.
""",
      """
Decides whether the tasks the reviewers ready may start. It holds for all projects.

Start: every ready task starts when its turn comes.

Priority only: only the tasks the reviewer marked urgent (P1) start; the others wait. Useful when the Claude limit is about to run out.

Hold: no new task starts. Running tasks are not cut off; they finish.

To stop a single project, set its way of running to Off.
""")
}

var heavyInfo: String {
    L("""
Emülatör açmak, uygulama derlemek, uçtan uca test çalıştırmak gibi Mac'i zorlayan adımlar.

Flarmony bunları aynı anda yalnız bir projeye verir; diğerleri sırada bekler ve her bekleme kayda geçer. Uzun bekleyen öne alınır. Bir adım kendini yenilemezse (çökme, takılma) 20 dakika sonra sıradaki devralır.

Senden bir şey gerekmez; bu kutu yalnız kimin beklediğini gösterir.
""",
      """
Steps that load the Mac: starting an emulator, building the app, running end-to-end tests.

Flarmony gives these to one project at a time; the others wait in line and every wait is recorded. One that has waited long is moved ahead. If a step stops renewing itself (a crash, a hang), the next in line takes over after 20 minutes.

Nothing is needed from you; this box only shows who is waiting.
""")
}

var attentionInfo: String {
    L("""
Flarmony'nin senin bir şey yapmanı beklediği durumlar: cevap bekleyen sorular, sürekli düşen çalışmalar, kapanmış Terminal oturumları, kurulum eksikleri, dolmak üzere olan Claude limitleri.

Her satırdaki düğme o işi yapar. Liste boşsa senden bir şey gerekmiyor; projeler kendi başına ilerliyor.
""",
      """
What Flarmony waits for you to do: questions waiting for an answer, runs that keep falling over, closed Terminal sessions, missing setup, Claude limits about to run out.

The button on each line does that job. If the list is empty, nothing is needed from you; the projects go on by themselves.
""")
}

var prioInfo: String {
    L("""
1 · öncelikli: ağır adım sırasında öne geçer ve "Yalnız öncelikli" ayarında da başlar.
2 · normal.
3 · düşük: sırada en sona kalır.

Tek bir acil görev için reviewer görevin başına "Priority: P1" yazar; projenin önceliğini değiştirmek gerekmez.
""",
      """
1 · priority: goes ahead in the heavy step line and starts under "Priority only" too.
2 · normal.
3 · low: stays at the end of the line.

For a single urgent task the reviewer writes "Priority: P1" at the top of the task; the project's priority need not change.
""")
}

var pilotInfo: String {
    L("""
Pilot, Claude limitlerine bakıp yeni görevleri kendiliğinden ayarlar; sen bir şey yapmazsın.

5 saatlik limit: gündüz son %20'si, gece son %5'i senin kendi Claude kullanımın için ayrılır. Limit o noktaya yaklaşınca aynı anda tek görev çalışır, gelince yeni görev başlamaz. Pencere sıfırlanınca kendiliğinden devam eder. Süren görevler kesilmez.

Haftalık plan (açıkken): haftalık limit sıfırlanmaya kadar düzenli harcanır. Planın önündeyse yavaşlar, gerisindeyse bir görev fazla çalıştırır.

"Yeni görevler" ayarın hep geçerli; pilot yalnız daha sıkı olduğunda devreye girer. Her kararı Olaylar'a yazılır.
""",
      """
The pilot watches the Claude limits and sets the pace of new tasks by itself; you do nothing.

5-hour limit: the last 20% by day and the last 5% at night are kept for your own Claude use. When the limit gets near that point one task runs at a time; when it reaches it no new task starts. It goes on by itself when the window resets. Running tasks are not cut off.

Weekly plan (when on): the weekly limit is spent evenly until it resets. Ahead of the plan it slows down; behind it, it runs one task more.

Your "New tasks" setting always holds; the pilot steps in only when it is stricter. Each of its decisions is written to Events.
""")
}

var gateInfo: String {
    L("""
Her görev "bitti" dedikten sonra bu komut proje klasöründe, Terminal'deki ortamla çalışır. Analyze ve birim testleri içindir; emülatör ya da uçtan uca test buraya yazılmaz. 20 dakikayı geçerse durdurulur.

Geçerse sıradaki görev başlar. Geçmezse sıra durur, çıktının sonu reviewer'a GATE_FAILED.md olarak gider ve reviewer düzeltme görevi yazar.

Örnek: flutter test, npm test, ./scripts/check.sh

Ayrıca: bir görev migrations, .env, anahtar ya da secret dosyalarını değiştirirse Flarmony sana sorar (rollout/<proje>/protected.txt ile değiştirilebilir).
""",
      """
After every task says "done", this command runs in the project folder with Terminal's environment. It is for analyze and unit tests; no emulator or end-to-end tests here. It is stopped after 20 minutes.

If it passes, the next task starts. If it fails, the queue stops, the end of the output goes to the reviewer as GATE_FAILED.md and the reviewer writes a fix task.

Example: flutter test, npm test, ./scripts/check.sh

Also: if a task changes migrations, .env, key or secret files, Flarmony asks you (rollout/<project>/protected.txt changes which).
""")
}

var shareInfo: String {
    L("""
Bu projenin haftalık Claude limitinden en fazla ne kadar kullanabileceği (tahmini pay).

Sınıra gelince yalnız öncelikli (P1) görevleri başlar, reviewer yeni iş yazmaz. Hafta sıfırlanınca kendiliğinden devam eder.
""",
      """
How much of the weekly Claude limit this project may use at most (an estimated share).

When it reaches it, only priority (P1) tasks start and the reviewer writes no new work. It goes on by itself when the week resets.
""")
}

var timelineInfo: String {
    L("""
Her proje bir şerit. Dolu çubuklar görevlerdir (projenin renginde); soluk olanlar yarım kalmıştır.

Çubuğun ortasındaki ince turuncu çizgi ağır adım (emülatör, build, test), ince gri çizgi o adım için sırada bekleme.

◆ reviewer turu: bulutta çalışan reviewer işi planladı. ▲ turuncu: görev yarım kaldı ve sıra reviewer'ı bekledi; ▲ kırmızı: Claude limiti doldu.

Alttaki çizgi Claude limitlerinin seyri (Flarmony 5 dakikada bir okur).

Açıklamalarda bir öğeye tıklayınca o öğe gizlenir, bir daha tıklayınca geri gelir; ⌥ ile tıklayınca yalnız o kalır. En az bir proje açık kalır. Gizlenen projeler üstteki sayılara da girmez. Seçim bu Mac'te saklanır.
""",
      """
Each project is a lane. Solid bars are tasks (in the project's colour); faded ones were left unfinished.

The thin orange line in the middle of a bar is a heavy step (emulator, build, test), the thin grey line waiting in line for that step.

◆ reviewer run: the reviewer in the cloud planned the work. ▲ orange: a task was left unfinished and the queue waited for the reviewer; ▲ red: the Claude limit was used up.

The line below is how the Claude limits went (Flarmony reads them every 5 minutes).

Click an entry of a legend to hide it, again to show it; ⌥-click shows only that one. One project always stays. Hidden projects are left out of the numbers above too. The choice is kept on this Mac.
""")
}

func budgetName(_ b: String) -> String {
    switch b {
    case "tight": return L("Yalnız öncelikli", "Priority only")
    case "stop": return L("Beklesin", "Hold")
    default: return L("Başlasın", "Start")
    }
}

/// "5.45" or "5,45" (an older flarmony under a Turkish locale) → 5.45
func num(_ s: String) -> Double? {
    Double(s) ?? Double(s.replacingOccurrences(of: ",", with: "."))
}

/// A report's status, but "sürüyor" while the project still works on that task.
func reportStatus(_ p: ProgressInfo, _ st: ProjectState) -> String {
    if st.code == "working" && !st.a.isEmpty && p.file.contains(st.a) { return L("sürüyor", "running") }
    return reportStatus(p.status)
}

/// "rc=0" → "başarıyla bitti"
func runResult(_ detail: String) -> String {
    let code = detail.replacingOccurrences(of: "rc=", with: "")
    switch code {
    case "0": return L("başarıyla bitti", "ended fine")
    case "143", "137", "130": return L("durduruldu", "stopped")
    case "": return L("bitti", "done")
    default: return L("hatayla bitti (kod \(code))", "ended with an error (code \(code))")
    }
}

/// The first words of a report's status line: "done. All green." → "bitti"
func reportStatus(_ status: String) -> String {
    let low = status.lowercased()
    if low.isEmpty { return L("durum yazılmamış", "no status written") }
    if low.hasPrefix("done") { return L("bitti", "done") }
    if low.hasPrefix("incomplete") || low.hasPrefix("partial") { return L("yarım kaldı", "unfinished") }
    if low.hasPrefix("blocked") { return L("takıldı", "blocked") }
    if low.hasPrefix("failed") { return L("başarısız", "failed") }
    return String(status.prefix(40))
}

/// "13:40" today, "Per 04:00" within a week, else "03.12 04:00" (in Flarmony's zone).
func clockText(_ epoch: Int) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: Lang.english ? "en_GB" : "tr_TR")
    f.timeZone = localZone
    let date = Date(timeIntervalSince1970: TimeInterval(epoch))
    if localDay(date) == localDay() {
        f.dateFormat = "HH:mm"
    } else if abs(epoch - nowEpoch()) < 6 * 86400 {   // within six days, before or after (3.0.121: a past day always was)
        f.dateFormat = "EEE HH:mm"
    } else {
        f.dateFormat = "dd.MM HH:mm"
    }
    return f.string(from: date)
}

enum Tone {
    case good, mine, bad, warn, calm, off

    var color: Color {
        switch self {
        case .good: return Color.green
        case .mine: return Theme.amber
        case .bad: return Color.red
        case .warn: return Color.orange
        case .calm: return Color.blue
        case .off: return Color.secondary
        }
    }
}

/// A project's state as bin/flarmony decides it (brief "st|project|code|a|b|c"); here only the words.
struct ProjectState {
    var code = ""
    var a = ""
    var b = ""
    var c = ""   // 3.0.107: "queued|<n>|deps|<tasks>" (or stuck), "queued|<n>|cap|<cap>"

    var tone: Tone {
        switch code {
        case "working", "starting", "gate": return .good
        case "asks": return .mine
        case "failing", "gatefail": return .bad
        case "limit", "nosession", "notick": return .warn
        case "queued", "held": return .calm
        default: return .off
        }
    }

    var icon: String {
        switch code {
        case "working": return "bolt.fill"
        case "starting": return "play.circle.fill"
        case "asks": return "questionmark.bubble.fill"
        case "failing": return "exclamationmark.octagon.fill"
        case "limit": return "hourglass"
        case "nosession": return "terminal"
        case "notick": return "exclamationmark.triangle.fill"
        case "queued": return "clock"
        case "held": return "pause.circle"
        case "gate": return "checklist"
        case "gatefail": return "xmark.seal.fill"
        case "off": return "power"
        default: return "moon.zzz"
        }
    }

    var title: String {
        switch code {
        case "working": return L("Çalışıyor", "Working")
        case "starting": return L("Başlıyor", "Starting")
        case "asks": return L("Seni bekliyor", "Waiting on you")
        case "failing": return L("Duruyor", "Stalled")
        case "limit": return L("Limit doldu", "Limit reached")
        case "nosession": return L("Oturum yok", "No session")
        case "notick": return L("Yanıt vermiyor", "Not responding")
        case "queued": return L("Sırada", "Queued")
        case "held": return L("Reviewer bekleniyor", "Waiting for the reviewer")
        case "gate": return L("Testler çalışıyor", "Tests running")
        case "gatefail": return L("Testler geçmedi", "Tests failed")
        case "off": return L("Kapalı", "Off")
        case "idle": return L("Boşta", "Idle")
        default: return L("Bilinmiyor", "Unknown")
        }
    }

    /// One sentence: what happens now, and what the owner should do (or that the owner need not).
    var detail: String {
        switch code {
        case "working": return L("\(a) görevinde · \(fmtDur(Int(b))).", "On \(a) · \(fmtDur(Int(b))).")
        case "starting": return L("Claude Code açılıyor · \(fmtDur(Int(a))).", "Claude Code is starting · \(fmtDur(Int(a))).")
        case "asks": return L("\(a) sorunun cevabını bekliyor. Cevaplayınca iş devam eder.", "Waiting for your answer to \(a). The work goes on once you answer.")
        case "failing": return L("Arka plan çalışması \(a) kez hemen düştü. Kaydı aç, sorunu gider, sonra yeniden dene.", "The background run fell over at once \(a) times. Open the log, fix the problem, then try again.")
        case "limit":
            if let t = Int(a) { return L("Claude limiti doldu; kendiliğinden devam eder (saat \(clockText(t))).", "The Claude limit is used up; it goes on by itself (at \(clockText(t))).") }
            return L("Claude limiti doldu; açılınca kendiliğinden devam eder.", "The Claude limit is used up; it goes on by itself when it opens.")
        case "nosession": return L("Terminal'de çalışacak ama açık oturum yok. Oturumu başlat ya da arka planda çalıştır.", "It should run in Terminal but no session is open. Start the session or run it in the background.")
        case "notick": return L("Terminal oturumu son \(fmtDur(Int(a))) içinde hiç kontrol yapmadı. Oturumu yenile.", "The Terminal session has not checked in for \(fmtDur(Int(a))). Restart the session.")
        case "queued":
            switch b {
            case "slot": return L("\(a) görev hazır. Görev yerleri dolu; sıra gelince başlar.", "\(a) tasks ready. All task slots are taken; they start when their turn comes.")
            case "budget": return L("\(a) görev hazır. Claude limiti için bekliyor (Yeni görevler ayarı ya da pilot).", "\(a) tasks ready. Waiting for the Claude limit (the New tasks setting or the pilot).")
            case "share": return L("\(a) görev hazır. Proje haftalık limit payını doldurdu; yalnız öncelikli görevler başlar.", "\(a) tasks ready. The project used up its weekly share; only priority tasks start.")
            case "night": return L("\(a) görev hazır; gece çalışacak diye işaretli, gece başlar.", "\(a) tasks ready; marked to run at night, they start at night.")
            case "gate": return L("\(a) görev hazır; önce son görevin testleri çalışacak.", "\(a) tasks ready; the last task's tests run first.")
            case "secret": return L("\(a) görev hazır ama sıra durdu: son görevin commit'inde gizli bilgi bulundu. Sorusunu cevapla.", "\(a) tasks ready but the queue stopped: a secret was found in the last task's commit. Answer its question.")
            // 3.0.107 (the owner, 10 Dec: "2 görev hazır; birkaç dakika içinde başlar" while both waited on another task)
            case "deps": return L("\(a) görev sırada; \(c) bitmeden başlamaz.", "\(a) tasks queued; they do not start before \(c) is done.")
            case "stuck": return L("\(a) görev sırada ama \(c) bitmiş sayılmıyor ve kendiliğinden bitmeyecek; reviewer bir sonraki turunda sırayı düzeltir.", "\(a) tasks queued, but \(c) does not count as done and will not get done by itself; the reviewer settles the queue in its next run.")
            case "hours": return L("\(a) görev hazır; projenin çalışma saatleri dışında, saat gelince başlar.", "\(a) tasks ready; outside the project's working hours, they start when those come.")
            case "cap": return L("\(a) görev hazır; bugünkü görev sınırı (\(c)) doldu, yarın başlar.", "\(a) tasks ready; today's task cap (\(c)) is used up, they start tomorrow.")
            default: return L("\(a) görev hazır; birkaç dakika içinde başlar.", "\(a) tasks ready; they start within a few minutes.")
            }
        case "held": return L("\(a) yarım kaldı; reviewer bakana kadar sıradaki görev başlamaz. Senden bir şey gerekmiyor.", "\(a) was left unfinished; the next task does not start until the reviewer looks. Nothing is needed from you.")
        case "gate": return L("\(a) bitti; testleri çalışıyor. Geçerse sıradaki görev başlar.", "\(a) is done; its tests are running. If they pass, the next task starts.")
        case "gatefail": return L("\(a) sonrası testler geçmedi. Sıra durdu; reviewer çıktıyı görüp düzeltme görevi yazacak.", "The tests after \(a) failed. The queue stopped; the reviewer will see the output and write a fix task.")
        case "off": return L("Yeni görev almıyor.", "Takes no new task.")
        case "idle": return L("Yapılacak iş yok; reviewer yeni iş verince başlar.", "Nothing to do; it starts when the reviewer gives new work.")
        default: return L("Durum okunamadı.", "Could not read the state.")
        }
    }

    /// For the menu bar: a few words after the title.
    var short: String {
        switch code {
        case "working": return "\(a) · \(fmtDur(Int(b)))"
        case "asks": return L("\(a) soru", "\(a) questions")
        case "failing": return L("\(a) kez düştü", "fell over \(a) times")
        case "queued": return b == "deps" || b == "stuck" ? L("\(a) görev bekliyor", "\(a) tasks waiting") : L("\(a) görev hazır", "\(a) tasks ready")
        case "limit": return Int(a).map { L("saat ", "at ") + clockText($0) } ?? ""
        default: return ""
        }
    }
}

/// Something that needs the owner (brief "att|severity|code|project|a|b", plus the limit warnings the app adds).
struct AttentionItem: Identifiable {
    let severity: String     // red | orange | amber | info
    let code: String
    let project: String      // "" when it is about the whole Mac
    let a: String
    let b: String

    var id: String { code + "/" + project + "/" + a }

    var rank: Int {
        switch severity {
        case "red": return 0
        case "orange": return 1
        case "amber": return 2
        default: return 3
        }
    }

    var tone: Tone {
        switch severity {
        case "red": return .bad
        case "orange": return .warn
        case "amber": return .mine
        default: return .calm
        }
    }

    var icon: String {
        switch code {
        case "asks": return "questionmark.bubble.fill"
        case "failing": return "exclamationmark.octagon.fill"
        case "nosession": return "terminal"
        case "notick": return "exclamationmark.triangle.fill"
        case "limit": return "hourglass"
        case "net": return "wifi.slash"
        case "asksheld": return "clock"
        case "dispatch": return "wrench.and.screwdriver"
        case "budget": return "slider.horizontal.3"
        case "resident": return "clock.badge.exclamationmark"
        case "quota5", "quota7": return "gauge"
        case "quotaerr": return "key"
        case "gate": return "xmark.seal.fill"
        case "secret": return "key.fill"
        case "untracked": return "person.crop.circle.badge.questionmark"
        case "gatebroken": return "wrench.and.screwdriver"
        case "pilot": return "gauge.with.dots.needle.67percent"
        case "health": return "stethoscope"
        case "idle": return "moon.zzz"
        case "offreviewer": return "sparkles"
        case "tasksfail": return "exclamationmark.arrow.triangle.2.circlepath"
        case "stuck": return "pause.circle"
        case "heldstuck": return "pause.circle"
        case "reviewersilent": return "speaker.slash"
        case "selftest": return "checklist"
        case "sandboxprobe": return "lock.open.trianglebadge.exclamationmark"
        case "backup": return "externaldrive.badge.exclamationmark"
        case "halt": return "stop.circle.fill"
        case "dryrun": return "eye"
        default: return "info.circle"
        }
    }

    var text: String {
        switch code {
        case "asks":
            return b == "1" ? L("\(a) soru cevabını bekliyor. Cevaplanana kadar o iş durur.", "\(a) questions wait for your answer. That work stops until they are answered.")
                            : L("\(b) projede \(a) soru cevabını bekliyor. Cevaplanana kadar o işler durur.", "\(a) questions in \(b) projects wait for your answer. That work stops until they are answered.")
        case "failing": return L("Arka plan çalışması \(a) kez hemen düştü ve yeniden denenmiyor. Kaydı aç, sorunu gider (çoğunlukla Claude girişi ya da komut seçenekleri), sonra yeniden dene.", "The background run fell over at once \(a) times and is not tried again. Open the log, fix the problem (usually the Claude login or the command options), then try again.")
        case "nosession": return L("Terminal'de çalışacak ama açık oturum yok, görev alınmıyor. Oturumu başlat ya da arka planda çalıştır.", "It should run in Terminal but no session is open, so no task is taken. Start the session or run it in the background.")
        case "notick": return L("Terminal oturumu son \(fmtDur(Int(a))) içinde hiç kontrol yapmadı. Oturumu yenile.", "The Terminal session has not checked in for \(fmtDur(Int(a))). Restart the session.")
        case "asksheld":
            let when = Int(b).map { L(" İlki saat " + clockText($0) + "'de.", " The first at " + clockText($0) + ".") } ?? ""
            return L("\(a) soru soru saatini bekliyor; o saatte burada ve sabah özetinde önüne gelir.\(when) Yüksek riskliler beklemez.", "\(a) questions wait for the question time; then they come to you here and in the morning summary.\(when) High-risk ones do not wait.")
        case "net":
            return L("Mac Claude'a ulaşamıyor (internet ya da DNS). Arka plan işleri ve reviewer'lar birkaç dakikada bir yeniden dener; ağ gelince kendiliğinden devam eder.", "The Mac cannot reach Claude (internet or DNS). Background work and the reviewers try again every few minutes; it goes on by itself when the network is back.")
        case "limit":
            if let t = Int(a) { return L("Claude kullanım limiti doldu. Arka plan işleri ve reviewer'lar kendiliğinden devam eder (saat \(clockText(t))).", "The Claude usage limit is used up. Background work and the reviewers go on by themselves (at \(clockText(t))).") }
            return L("Claude kullanım limiti doldu. İşler limit açılınca kendiliğinden devam eder.", "The Claude usage limit is used up. The work goes on by itself when the limit opens.")
        case "dispatch":
            return a == "missing" ? L("Mac kontrolü kurulu değil: arka plan işleri, oturum yenileme ve limit okuma çalışmıyor.", "The Mac check is not installed: background work, session restarts and limit reading do not run.")
                                  : L("Mac kontrolü eski sürümle kurulu: arka plan işleri yarıda kesilebilir.", "The Mac check is installed from an old version: background work can be cut off.")
        case "budget":
            return a == "stop" ? L("Yeni görevler bekletiliyor: hiçbir yeni görev başlamıyor, sürenler bitiyor.", "New tasks are on hold: no new task starts, the running ones finish.")
                               : L("Yalnız öncelikli (P1) görevler başlıyor; diğerleri bekliyor.", "Only priority (P1) tasks start; the others wait.")
        case "resident": return L("Açık bıraktığı \(a) süresini aştı. Executor kapatmalı; kapatmazsa elle kapat.", "What it left on has gone past its time, \(a). The executor should close it; if it does not, close it by hand.")
        case "quota5": return L("5 saatlik Claude limitinin %\(a) kadarı doldu (sıfırlanma \(b)). Yeni görevler limiti doldurabilir; istersen yalnız öncelikli görevler başlasın.", "\(a)% of the 5-hour Claude limit is used (resets \(b)). New tasks could use it up; you can let only priority tasks start.")
        case "quota7": return L("Haftalık Claude limitinin %\(a) kadarı doldu (sıfırlanma \(b)). Hafta bitmeden dolabilir; istersen yalnız öncelikli görevler başlasın.", "\(a)% of the weekly Claude limit is used (resets \(b)). It could run out before the week ends; you can let only priority tasks start.")
        case "quotaerr": return L("Claude limitleri okunamıyor: ", "The Claude limits cannot be read: ") + QuotaInfo.errorText(a)
        case "secret": return L("\(b) görevinin commit'lerinde anahtar ya da token görünüyor. Projenin kuyruğu sen \(a) sorusunu cevaplayana kadar duruyor; önce farka bak, sonra cevapla.", "A key or token shows in the commits of \(b). The project's queue stops until you answer \(a); look at the diff first, then answer.")
        case "untracked": return L("\(a) sorusunun cevabı senin üzerinden gelmedi (uygulamadan, sohbetten ya da tatbikattan değil): dosyaya başka biri yazdı. Reviewer bu cevabı uygulamaz. Cevap senin değilse soruyu aç ve kendin cevapla.", "The answer to \(a) did not come through you (not from the app, a chat or a drill): someone else wrote it into the file. The reviewer does not apply it. If the answer is not yours, open the question and answer it yourself.")
        case "gate": return L("\(a) bitti ama testleri geçmedi. Sıra durdu; reviewer çıktıyı görüp düzeltecek. Acelen varsa çıktıya bak.", "\(a) is done but its tests failed. The queue stopped; the reviewer will see the output and fix it. Look at the output if you are in a hurry.")
        case "pilot": return PilotInfo(mode: a, why: b).line
        case "gatebroken":
            return b == "timeout"
                ? L("\(a) sonrası testler 20 dakikada bitmedi ve durduruldu. Sıra beklemiyor. Test komutu bu kadar uzun sürmemeli: proje sayfasındaki Testler'i kısalt.", "The tests after \(a) did not end in 20 minutes and were stopped. The queue is not waiting. The test command should not take this long: shorten Tests on the project's page.")
                : L("\(a) sonrası test komutu çalıştırılamadı (komut bulunamadı). Sıra beklemiyor. Proje sayfasındaki Testler'e bak.", "The test command after \(a) could not run (command not found). The queue is not waiting. Look at Tests on the project's page.")
        case "health": return healthText(a, b)
        case "idle": return L("\(a) gündür yapacak işi yok ve backlog boş. Yeni iş ver ya da projeyi kapat.", "It has had nothing to do for \(a) days and the backlog is empty. Give it new work or turn the project off.")
        case "offreviewer": return L("Proje kapalı ama zamanlanmış reviewer'ı kapattıktan sonra da çalıştı (son 3 saatte) ve Claude limitini boşa harcıyor. Claude uygulamasında Scheduled tasks'ta bu projenin reviewer'ını Paused yap.", "The project is off but its scheduled reviewer still ran after that (in the last 3 hours) and wastes the Claude limit. In the Claude app, set this project's reviewer to Paused under Scheduled tasks.")
        case "tasksfail":
            // 3.0.53: how many of them said blocked (with no question or permission for the owner after them)
            if let n = Int(b), n > 0 {
                return L("Son \(a) görev bitmeden kapandı; \(n) tanesi raporunda engel yazdı (blocked), senden bir şey sormadan. Son görevin raporunda neye takıldığı yazıyor; reviewer bir sonraki turda bakar.", "The last \(a) tasks closed before finishing; \(n) of them wrote blocked in their report without asking you anything. The last task's report says what it hit; the reviewer looks in its next run.")
            }
            return L("Son \(a) görev bitmeden kapandı (yarım kaldı ya da düştü). Reviewer bir sonraki turda bakar; tekrarlıyorsa son görevin raporunu aç.", "The last \(a) tasks closed before finishing (unfinished or fell over). The reviewer looks in its next run; if it repeats, open the last task's report.")
        case "stuck": return L("Sıradaki görev \(fmtDur((Int(a) ?? 0) * 60)) önce hazırlandı ama başlamadı, onu tutan bir şey de yok. Mac kontrolü çalışıyor mu bak; \"Şimdi başlat\" ile dene.", "The next task was readied \(fmtDur((Int(a) ?? 0) * 60)) ago but did not start, and nothing holds it. Check that the Mac check runs; try \"Start now\".")
        case "heldstuck": return L("\(a) yarım kaldı; sıra \(fmtDur((Int(b) ?? 0) * 60)) önce durdu ve o zamandan beri bir reviewer turu bitti ama sıra açılmadı. \"Şimdi başlat\" reviewer'ı yeniden çağırır; açılmazsa Flarmony sohbetinde \"\(project) sırası neden duruyor\" de.", "\(a) was left unfinished; the queue stopped \(fmtDur((Int(b) ?? 0) * 60)) ago and a reviewer run has ended since, yet it did not open. \"Start now\" calls the reviewer again; if it does not open, say \"why does the \(project) queue stop\" in the Flarmony chat.")
        case "reviewersilent": return L("Reviewer'ı \(a) saattir çalışmadı (en geç 2 saatte bir çalışır). Mac uyuduysa ya da Claude uygulaması kapandıysa normal; değilse Claude uygulamasında zamanlanmış görevine bak.", "Its reviewer has not run for \(a) hours (it runs at least every 2 hours). That is normal if the Mac slept or the Claude app was closed; otherwise look at its scheduled task in the Claude app.")
        case "halt": return L("Her şey durduruldu (\(Int(a).map { clockText($0) } ?? "")): hiçbir projede yeni görev başlamıyor. Devam etmek için \"Devam et\".", "Everything is stopped (\(Int(a).map { clockText($0) } ?? "")): no new task starts in any project. \"Resume\" to go on.")
        case "dryrun": return L("Deneme modunda: görev başlamıyor, yalnız hangi görevin başlayacağı kaydediliyor. Hazır olunca proje sayfasında kapat.", "In trial mode: no task starts, only which task would start is recorded. Turn it off on the project's page when ready.")
        case "sandboxprobe": return L("Sandbox denemesi korunan bir dosyaya yazabildi: işletim sistemi engeli tutmadı. Guard hâlâ çalışıyor; sohbette \"sandbox denemesine bak\" de.", "The sandbox probe could write a protected file: the OS barrier did not hold. The guard still works; say \"look at the sandbox probe\" in a chat.")
        case "selftest": return L("Flarmony'nin bu Mac'teki son testi geçmedi. Çalışmalar sürüyor ama bir şey bozuk olabilir: sohbette \"selftest sonucuna bak\" de.", "Flarmony's last test on this Mac failed. The runs go on but something may be broken: say \"look at the selftest result\" in a chat.")
        case "backup": return L("Flarmony'nin GitHub yedeği son denemede gönderilemedi. Çalışmalar sürüyor; sohbette \"yedek neden olmadı\" de.", "Flarmony's GitHub backup could not be sent in its last try. The runs go on; say \"why did the backup fail\" in a chat.")
        default: return code
        }
    }

    /// A failed health check (flarmony health) in words.
    func healthText(_ check: String, _ detail: String) -> String {
        if check.hasPrefix("transcripts:") {
            return L("\(check.dropFirst(12)) bugün çalıştı ama token verisi okunamadı: Claude Code'un oturum dosyası biçimi değişmiş olabilir. Limit payları ve görev ölçümleri eksik kalır.", "\(check.dropFirst(12)) ran today but its token data could not be read: Claude Code's session file format may have changed. Limit shares and task measures stay incomplete.")
        }
        if check.hasPrefix("fire:") {
            return L("\(check.dropFirst(5)) reviewer'ı anında başlatılamadı (token geçersiz olabilir). Mesajlar bir sonraki saatlik turda işlenir.", "The reviewer of \(check.dropFirst(5)) could not be started at once (the token may be invalid). Messages are handled in the next hourly run.")
        }
        switch check {
        case "claude": return L("Claude Code bulunamadı; arka plan görevleri başlamaz.", "Claude Code was not found; background tasks do not start.")
        case "quota": return L("Claude limitleri 2 saattir okunamadı; pilot limitleri göremiyor.", "The Claude limits have not been read for 2 hours; the pilot cannot see them.")
        case "disk": return L("Diskte az yer kaldı (\(detail)). Emülatör ve build'ler düşebilir.", "Little disk space left (\(detail)). Emulators and builds may fall over.")
        case "guard": return L("Koruma (guard) çalışmıyor: \(detail). Arka plan görevleri korumasız çalışıyor.", "The guard is not working: \(detail). Background tasks run unguarded.")
        case "config": return L("Ayar dosyasında hata: \(detail). O satır yok sayılıyor; flarmony config check ile bak.", "Error in a settings file: \(detail). That line is ignored; look with flarmony config check.")
        default: return "\(check): \(detail)"
        }
    }

    var short: String {
        switch code {
        case "asks": return L("\(a) soru cevabını bekliyor", "\(a) questions wait for your answer")
        case "failing": return L("\(project): çalışma düşüyor", "\(project): runs fall over")
        case "nosession": return L("\(project): oturum yok", "\(project): no session")
        case "notick": return L("\(project): oturum yanıt vermiyor", "\(project): session not responding")
        case "limit": return L("Claude limiti doldu", "The Claude limit is used up")
        case "net": return L("İnternet yok: işler bekliyor", "No internet: the work waits")
        case "asksheld": return L("\(a) soru sonra gelecek", "\(a) questions come later")
        case "dispatch": return L("Mac kontrolü kurulu değil", "The Mac check is not installed")
        case "budget": return L("Yeni görevler: \(budgetName(a))", "New tasks: \(budgetName(a))")
        case "resident": return L("\(project): \(a) açık kaldı", "\(project): \(a) was left on")
        case "quota5": return L("5 saatlik limit %\(a)", "5-hour limit \(a)%")
        case "quota7": return L("Haftalık limit %\(a)", "Weekly limit \(a)%")
        case "quotaerr": return L("Limitler okunamıyor", "Limits cannot be read")
        case "gate": return L("\(project): testler geçmedi", "\(project): tests failed")
        case "secret": return L("\(project): commit'te gizli bilgi, sıra durdu", "\(project): a secret in a commit, the queue stopped")
        case "untracked": return L("\(project): \(a) cevabı senden gelmedi", "\(project): the answer to \(a) did not come from you")
        case "pilot": return L("Pilot yavaşlattı", "The pilot slowed down")
        case "gatebroken": return L("\(project): test komutu çalışmadı", "\(project): the test command did not run")
        case "health": return L("Kontrol: \(a)", "Check: \(a)")
        case "idle": return L("\(project): iş yok", "\(project): no work")
        case "offreviewer": return L("\(project): reviewer boşa çalışıyor", "\(project): the reviewer runs for nothing")
        case "tasksfail": return L("\(project): \(a) görev üst üste yarım", "\(project): \(a) tasks unfinished in a row")
        case "stuck": return L("\(project): sıra ilerlemiyor", "\(project): the queue does not move")
        case "heldstuck": return L("\(project): sıra \(a) yüzünden duruyor", "\(project): the queue stops at \(a)")
        case "reviewersilent": return L("\(project): reviewer sessiz", "\(project): the reviewer is silent")
        case "selftest": return L("Flarmony testi geçmedi", "Flarmony's test failed")
        case "sandboxprobe": return L("Sandbox korunan dosyayı tutmadı", "The sandbox let a protected file be written")
        case "backup": return L("Yedek gönderilemedi", "The backup could not be sent")
        case "halt": return L("Her şey durduruldu", "Everything stopped")
        case "dryrun": return L("\(project): deneme modunda", "\(project): in trial mode")
        default: return code
        }
    }
}
