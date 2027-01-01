// Flarmony.app — Events (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI

// MARK: - Olaylar

/// An events.log line in words: "RUN-END project=qrdump run=… rc=0 took=749" → "çalışma başarıyla bitti (12 dk)".
struct HumanEvent: Identifiable {
    let id: Int
    let time: String
    let project: String
    let icon: String
    let text: String
    let raw: String
    let tone: Tone

    static func from(_ e: EventItem) -> HumanEvent {
        let parts = e.text.split(separator: " ").map(String.init)
        let ev = parts.first ?? ""
        var kv: [String: String] = [:]
        for p in parts.dropFirst() {
            if let i = p.firstIndex(of: "=") {
                kv[String(p[p.startIndex..<i])] = String(p[p.index(after: i)...])
            }
        }
        func v(_ k: String) -> String { kv[k] ?? "" }
        func took(_ k: String) -> String { Int(v(k)).map { " (\(fmtDur($0)))" } ?? "" }
        // who gives a second opinion (3.0.99: SECOND-* name it; before, Codex)
        let secondBy = v("motor").isEmpty ? "Codex" : motorLabel(v("motor"))
        var icon = "circle"
        var text = e.text
        var tone = Tone.off
        switch ev {
        case "RUN-START": icon = "play.fill"; text = L("arka plan çalışması başladı", "background run started") + (v("model").isEmpty ? "" : " · \(v("model"))"); tone = .good
        case "RUN-END":
            let r = runResult("rc=" + v("rc"))
            icon = v("rc") == "0" ? "stop.fill" : "exclamationmark.triangle.fill"
            text = L("çalışma \(r)\(took("took"))", "run \(r)\(took("took"))")
            tone = v("rc") == "0" ? .off : .warn
        case "RUN-INCOMPLETE": icon = "exclamationmark.circle"; text = L("\(v("task")) çalışma bitince yarım kaldı", "\(v("task")) was left unfinished when the run ended"); tone = .warn
        case "RUN-BACKOFF": icon = "exclamationmark.octagon.fill"; text = L("çalışma \(v("fails")) kez hemen düştü; yeniden denenmiyor", "the run fell over at once \(v("fails")) times; not tried again"); tone = .bad
        case "TASK-START": icon = "bolt.fill"; text = L("\(v("task")) görevine başladı", "started \(v("task"))"); tone = .good
        case "TASK-REQUEUED": icon = "arrow.uturn.backward.circle"; text = L("\(v("task")) Claude limitine takıldı, iş yapmadan durdu; sıranın başına döndü", "\(v("task")) hit the Claude limit before doing anything; it went back to the front of the queue"); tone = .calm
        case "TASK-DONE":
            let done = v("status") == "done"
            icon = done ? "checkmark.circle.fill" : "exclamationmark.circle"
            text = L("\(v("task")) \(done ? "bitti" : "yarım kaldı")\(took("took"))", "\(v("task")) \(done ? "done" : "unfinished")\(took("took"))")
            tone = done ? .good : .warn
        case "ACQUIRED": icon = "lock.fill"; text = L("ağır adım başladı: \(v("step")) (\(v("task")))", "heavy step started: \(v("step")) (\(v("task")))"); tone = .mine
        case "RELEASED": icon = "lock.open"; text = L("ağır adım bitti: \(v("step"))\(took("held"))", "heavy step done: \(v("step"))\(took("held"))")
        case "WAIT-START", "WAITING": icon = "hourglass"; text = L("ağır adım için bekliyor: \(v("step"))", "waiting for a heavy step: \(v("step"))"); tone = .calm
        case "WAIT-SLOT": icon = "hourglass"; text = L("görev için boş yer bekliyor", "waiting for a free task slot"); tone = .calm
        case "STALE-TAKEN": icon = "lock.rotation"; text = L("yenilenmeyen ağır adımı devraldı: \(v("step"))", "took over a heavy step that stopped renewing: \(v("step"))"); tone = .warn
        case "OVERDUE": icon = "clock.badge.exclamationmark"; text = L("ağır adım süresini aştı: \(v("step"))", "heavy step went past its time: \(v("step"))"); tone = .warn
        case "REVIEWER-START": icon = "sparkles"; text = L("reviewer turu başladı", "reviewer run started"); tone = .calm
        case "REVIEWER-END": icon = "sparkles"; text = L("reviewer turu bitti", "reviewer run ended")
        case "REVIEWER-FIRED", "REVIEWER-AUTO": icon = "paperplane"; text = L("reviewer hemen başlatıldı", "reviewer started at once"); tone = .calm
        case "PROMPT-PROMOTED": icon = "arrow.up.doc"; text = L("sıradaki görev hazırlandı", "next task readied")
        case "QUEUE-HELD":
            icon = v("reason") == "secret" ? "key.fill" : "pause.circle"
            text = v("reason") == "secret" ? L("sıra durdu: \(v("after")) commit'inde gizli bilgi; \(v("q")) cevabını bekliyor", "queue stopped: a secret in the commit of \(v("after")); waiting for the answer to \(v("q"))")
                                           : L("sıra durdu: \(v("after")) yarım kaldı, reviewer bekleniyor", "queue stopped: \(v("after")) unfinished, waiting for the reviewer")
            tone = v("reason") == "secret" ? .bad : .warn
        case "QUEUE-RELEASED": icon = "play.circle"; text = L("sıra yeniden açıldı (\(v("q")) cevaplandı)", "queue open again (\(v("q")) answered)"); tone = .good
        case "QUEUE-WAIT": icon = "hourglass"; text = L("sıradaki görev \(v("on")) bitmeden başlayamaz", "the next task cannot start before \(v("on")) ends"); tone = .calm
        case "USAGE-LIMIT": icon = "hourglass"; text = v("motor") == "codex" ? L("Codex limiti doldu; yalnız Codex'teki işler bekliyor", "The Codex limit is used up; only the work on Codex waits") : v("motor") == "agy" ? L("Antigravity'nin haftalık limiti doldu; yalnız agy'deki işler bekliyor", "Antigravity's weekly limit is used up; only the work on agy waits") : L("Claude limiti doldu", "The Claude limit is used up"); tone = .warn
        case "USAGE-LIMIT-CLEARED": icon = "hourglass"; text = L("limit beklemesi kaldırıldı", "limit wait cleared")
        case "QUOTA-FAILED": icon = "key"; text = L("Claude limitleri okunamadı: \(QuotaInfo.errorText(v("reason")))", "Could not read the Claude limits: \(QuotaInfo.errorText(v("reason")))"); tone = .warn
        case "QUOTA-OK": icon = "gauge"; text = L("Claude limitleri yeniden okunuyor", "The Claude limits are read again")
        case "MSG-ADDED": icon = "bubble.left"; text = L("reviewer'a mesaj yazdın (\(v("id")))", "you wrote to the reviewer (\(v("id")))"); tone = .mine
        case "MSG-REPLIED": icon = "bubble.right"; text = L("reviewer mesajını cevapladı (\(v("id")))", "the reviewer answered your message (\(v("id")))")
        case "MSG-REPLY-MISSING":
            icon = "exclamationmark.bubble"; tone = .warn
            text = v("action") == "retry"
                ? L("\(v("id")): reviewer cevabı yazamadı; yeniden başlatılıyor", "\(v("id")): the reviewer did not write its answer; it starts again")
                : L("\(v("id")): reviewer ikinci kez de cevap yazamadı", "\(v("id")): the reviewer did not write its answer the second time either")
        case "ASK-ANSWERED":
            icon = "checkmark.bubble"; tone = .mine
            switch v("via") {
            case "default": text = L("\(v("q")) cevap gelmediği için varsayılanla cevaplandı", "\(v("q")) answered with the default since no answer came"); tone = .calm
            case "chat": text = L("\(v("q")) sorusunu sohbetten cevapladın", "you answered \(v("q")) in a chat")
            case "message": text = L("\(v("q")): \(v("m")) mesajındaki kararın kaydedildi", "\(v("q")): your decision in message \(v("m")) was recorded")
            case "drill": text = L("\(v("q")) tatbikatta senin yerine cevaplandı", "\(v("q")) answered for you in a drill"); tone = .calm
            default: text = L("\(v("q")) sorusunu cevapladın", "you answered \(v("q"))")
            }
        case "ASK-ADDED": icon = "questionmark.bubble"; text = L("Flarmony sana soru sordu (\(v("q")))", "Flarmony asked you a question (\(v("q")))"); tone = .mine
        case "ASK-ANSWER-UNTRACKED":
            icon = "person.crop.circle.badge.questionmark"; tone = .warn
            text = L("\(v("q")) sorusuna senden gelmeyen bir cevap yazıldı; reviewer'a verilmedi", "an answer that did not come from you was written to \(v("q")); it was not given to the reviewer")
        case "ASK-ANSWER-CONFIRMED":
            icon = "checkmark.bubble"; tone = .mine
            text = L("\(v("q")): kararı senin verdiğini söyledin", "\(v("q")): you said the decision was yours")
        case "ASK-REOPENED":
            icon = "arrow.uturn.backward.circle"; tone = .mine
            text = L("\(v("q")): kararı sen vermemiştin, soru yeniden açıldı", "\(v("q")): the decision was not yours, the question is open again")
        case "ASK-UNCLEAR":
            icon = "questionmark.bubble"; tone = .mine
            text = L("\(v("q")): cevabından seçimin anlaşılmadı, soru yeniden açıldı", "\(v("q")): your answer did not name a choice, the question is open again")
        case "PILOT":
            icon = "gauge.with.dots.needle.67percent"
            text = PilotInfo(mode: v("mode"), slots: Int(v("slots")) ?? 2, why: v("why")).acting
                ? "pilot: " + PilotInfo(mode: v("mode"), slots: Int(v("slots")) ?? 2, why: v("why")).line
                : L("pilot: limitler rahat, normal", "pilot: the limits are fine, normal")
            tone = v("mode") == "normal" ? .calm : .warn
        case "PILOT-SET": icon = "slider.horizontal.3"; text = L("pilot ayarı: ", "pilot setting: ") + e.text.replacingOccurrences(of: "PILOT-SET ", with: "")
        case "GATE-START": icon = "checklist"; text = L("\(v("task")) testleri başladı", "tests of \(v("task")) started"); tone = .calm
        case "GATE-PASS": icon = "checkmark.seal.fill"; text = L("\(v("task")) testleri geçti", "tests of \(v("task")) passed"); tone = .good
        case "GATE-FAIL": icon = "xmark.seal.fill"; text = L("\(v("task")) testleri geçmedi; sıra reviewer'ı bekliyor", "tests of \(v("task")) failed; the queue waits for the reviewer"); tone = .bad
        case "GATE-WAIT": icon = "hourglass"; text = L("\(v("task")) testleri sıra bekliyor", "tests of \(v("task")) wait their turn"); tone = .calm
        case "GATE-RECORD-DELAYED": icon = "clock.arrow.circlepath"; text = L("\(v("task")) testlerinin sonucu (\(v("result"))) hemen kaydedilemedi; bir sonraki kontrol yazar", "the result of \(v("task"))'s tests (\(v("result"))) could not be recorded at once; the next check writes it"); tone = .warn
        case "GATE-RECORD-LOST": icon = "exclamationmark.triangle"; text = L("\(v("task")) testlerinin sonucu (\(v("result"))) hiçbir yere yazılamadı; kapı süresi dolunca kendiliğinden kapanır", "the result of \(v("task"))'s tests (\(v("result"))) could not be written anywhere; the gate closes itself when its time is up"); tone = .warn
        case "GATE-RECORDED": icon = "checkmark.circle"; text = L("\(v("task")) testlerinin sonucu (\(v("result"))) kaydedildi", "the result of \(v("task"))'s tests (\(v("result"))) was recorded")
        case "GATE-BROKEN": icon = "wrench.and.screwdriver"; text = L("\(v("task")) sonrası test komutu çalıştırılamadı", "the test command after \(v("task")) could not run"); tone = .warn
        case "GATE-TIMEOUT": icon = "timer"; text = L("\(v("task")) testleri \(fmtDur(Int(v("took")))) sürdü; durduruldu", "tests of \(v("task")) took \(fmtDur(Int(v("took")))); stopped"); tone = .warn
        case "GATE-SET": icon = "checklist"; text = L("test komutu değişti", "test command changed")
        case "PROTECTED": icon = "lock.shield"; text = L("\(v("task")) korunan dosyaları değiştirdi: \(v("files").replacingOccurrences(of: "+", with: ", ")); sana soruldu", "\(v("task")) changed protected files: \(v("files").replacingOccurrences(of: "+", with: ", ")); you were asked"); tone = .mine
        case "RUN-OVERDUE": icon = "timer"; text = L("çalışma \(fmtDur(Int(v("took")))) sürdü; durduruldu", "the run took \(fmtDur(Int(v("took")))); stopped"); tone = .warn
        case "RUN-STOP": icon = "stop.circle"; text = L("çalışma durduruldu", "run stopped")
        case "RESIDENT-STOP": icon = "stop.circle"; text = L("süresi geçen \(v("what")) kapatıldı", "\(v("what")) closed after its time"); tone = .warn
        case "SECTION-UPDATED": icon = "doc.badge.gearshape"; text = L("Flarmony kurallarını CLAUDE.md'de güncelledi", "Flarmony updated its rules in CLAUDE.md")
        case "SECTION-SKIP", "SECTION-FAILED": icon = "doc.badge.gearshape"; text = L("Flarmony kurallarını CLAUDE.md'de güncelleyemedi (\(v("reason"))); reviewer yapacak", "Flarmony could not update its rules in CLAUDE.md (\(v("reason"))); the reviewer will"); tone = .warn
        case "REVERT-ASKED": icon = "arrow.uturn.backward"; text = L("\(v("task")) için geri alma istedin", "you asked to revert \(v("task"))"); tone = .mine
        case "LESSON": icon = "graduationcap"; text = L("yeni ders kaydedildi", "new lesson saved")
        case "MODE": icon = "slider.horizontal.3"; text = L("çalışma biçimi: \(modeName(v("mode")).lowercased())", "way of running: \(modeName(v("mode")).lowercased())")
        case "BUDGET": icon = "slider.horizontal.3"; text = L("yeni görevler: \(budgetName(v("mode")).lowercased())", "new tasks: \(budgetName(v("mode")).lowercased())")
        case "TICK": icon = "arrow.triangle.2.circlepath"; text = L("kontrol", "check")
        case "SESSION-START", "SESSION-OPEN": icon = "terminal"; text = L("Terminal oturumu açıldı", "Terminal session opened")
        case "SESSION-RESTART": icon = "terminal"; text = L("Terminal oturumu yenilendi", "Terminal session restarted")
        case "SESSION-STOP": icon = "terminal"; text = L("Terminal oturumu kapatıldı", "Terminal session closed")
        case "RESIDENT-ADD": icon = "clock"; text = L("açık bırakıldı: \(v("what"))", "left on: \(v("what"))")
        case "RESIDENT-RM": icon = "clock"; text = L("kapatıldı: \(v("what"))", "closed: \(v("what"))")
        case "LAUNCHD": icon = "wrench.and.screwdriver"; text = L("Mac kontrolü: \(v("action"))", "Mac check: \(v("action"))")
        case "PROJECT-ADD": icon = "plus.circle"; text = L("proje eklendi", "project added")
        case "PROJECT-NEW": icon = "folder.badge.plus"; text = L("yeni proje: klasörü açıldı, git başlatıldı", "new project: its folder made, git started")
        // 3.0.144
        case "FOLDER-REFUSED": icon = "lock"; text = L("macOS, arka plandaki işi projenin klasörüne sokmuyor; iş Flarmony açıkken sürer", "macOS keeps the background job out of the project's folder; the work goes on while Flarmony is open"); tone = .warn
        case "FOLDER-OPEN": icon = "lock.open"; text = L("arka plandaki iş projenin klasörüne yeniden girebiliyor", "the background job can open the project's folder again"); tone = .good
        case "LANGUAGE-SET": icon = "slider.horizontal.3"; text = v("lang") == "Turkish" ? L("sorular ve cevaplar artık Türkçe", "the questions and answers are in Turkish now") : L("sorular ve cevaplar artık İngilizce", "the questions and answers are in English now"); tone = .mine
        case "QUOTA-SET": icon = "gauge"; text = v("on") == "on" ? L("Claude limitleri okunuyor", "Claude's limits are read") : L("Claude limitleri okunmuyor", "Claude's limits are not read"); tone = .mine
        case "PROJECT-SETUP": icon = "wand.and.stars"; text = L("proje kendiliğinden kuruluyor: reviewer birkaç dakika içinde sorularını sorar", "the project is being set up: the reviewer asks its questions within minutes")
        case "REVIEWER-LOCAL-START": icon = "sparkles"; text = v("motor") == "codex" ? L("reviewer turu bu Mac'te Codex'le başladı", "reviewer run started on this Mac, on Codex") : L("reviewer turu bu Mac'te başladı", "reviewer run started on this Mac"); tone = .calm
        case "REVIEWER-LOCAL-END": icon = "sparkles"; text = L("Mac'teki reviewer turu bitti\(took("took"))", "reviewer run on the Mac ended\(took("took"))")
        case "REVIEWER-LOCAL-TIMEOUT": icon = "timer"; text = L("Mac'teki reviewer turu çok uzadı; durduruldu", "reviewer run on the Mac took too long; stopped"); tone = .warn
        case "REVIEWER-LOCAL-FAILED": icon = "exclamationmark.triangle.fill"; text = L("Mac'teki reviewer başlayamadı", "the reviewer on the Mac could not start"); tone = .warn
        case "REVIEWER-CLOUD-SKIPPED": icon = "icloud.slash"; text = L("buluttaki reviewer görevi atlandı (reviewer Mac'te)", "the cloud reviewer task was skipped (the reviewer is on the Mac)")
        case "REVIEWER-SKIPPED": icon = "moon.zzz"; text = L("reviewer'a iş yoktu, Claude açılmadı (\(v("verdict").replacingOccurrences(of: "-", with: " ")))", "nothing for the reviewer, no Claude session (\(v("verdict").replacingOccurrences(of: "-", with: " ")))"); tone = .calm   // 3.0.75
        case "REVIEWER-RUNNER": icon = "slider.horizontal.3"; text = v("runner") == "local" ? L("reviewer artık bu Mac'te çalışıyor", "the reviewer now runs on this Mac") : L("reviewer artık Claude'un bulutunda çalışıyor", "the reviewer now runs in Claude's cloud")
        case "SECOND-START": icon = "person.2"; text = L("\(v("task")) için \(secondBy) ikinci görüş veriyor", "\(secondBy) gives a second opinion on \(v("task"))"); tone = .calm
        case "SECOND-END":
            icon = v("verdict") == "ok" ? "person.2.fill" : "person.2.badge.gearshape"
            text = v("verdict") == "ok" ? L("\(secondBy) \(v("task")) için sorun görmedi", "\(secondBy) saw no problem in \(v("task"))") : L("\(secondBy) \(v("task")) için endişe bildirdi (\(v("verdict")))", "\(secondBy) raised a concern about \(v("task")) (\(v("verdict")))")
            tone = v("verdict") == "ok" ? .good : .warn
        case "SECOND-FAILED": icon = "person.2.slash"; text = L("\(v("task")) için ikinci görüş alınamadı (\(secondBy))", "Could not get the second opinion on \(v("task")) (\(secondBy))"); tone = .warn
        case "SHIPPED": icon = "shippingbox"; text = L("çıkan iş: \(v("what").replacingOccurrences(of: "-", with: " "))", "shipped: \(v("what").replacingOccurrences(of: "-", with: " "))"); tone = .good
        case "RATING":
            icon = "star"
            if isOwner(v("by")) {
                text = L("\(v("task")) puanladın: \(ratingName(v("rating")))", "you rated \(v("task")): \(ratingName(v("rating")))"); tone = .mine
            } else {
                text = L("\(auditorName(v("by"))) \(v("task")) için not verdi: \(ratingName(v("rating")))", "\(auditorName(v("by"))) rated \(v("task")): \(ratingName(v("rating")))")
                tone = v("rating") == "bad" ? .warn : .calm
            }
        case "AUDIT-PICK": icon = "dice"; text = L("\(v("task")) denetime seçildi", "\(v("task")) picked for the audit"); tone = .calm
        case "AUDIT-START": icon = "sparkles"; text = L("\(auditorName(v("auditor"))) \(v("task")) görevini puanlıyor", "\(auditorName(v("auditor"))) is rating \(v("task"))"); tone = .calm
        case "AUDIT-END" where v("rating") == "limit": icon = "hourglass"; text = L("\(auditorName(v("auditor"))) limiti doldu; \(v("task")) limit açılınca puanlanacak", "\(auditorName(v("auditor")))'s limit is used up; \(v("task")) is rated once it is open again"); tone = .warn
        case "AUDIT-WAIT": icon = "hourglass"; text = L("Codex denetimi bekliyor: limitinin kalanı sana ayrıldı", "The Codex audit waits: what is left of its limit is yours"); tone = .calm
        case "APPRAISE-WAIT" where v("reason") == "room": icon = "hourglass"; text = L("Codex okuması bekliyor: limitinin kalanı sana ayrıldı", "The Codex reading waits: what is left of its limit is yours"); tone = .calm
        case "APPRAISE-WAIT" where v("reason") == "limit": icon = "hourglass"; text = L("Codex puanlaması Codex limitinin açılmasını bekliyor", "The Codex appraisal waits for Codex's limit to open"); tone = .warn
        case "AUDIT-END":
            let r = v("rating")
            icon = ["good", "ok", "bad"].contains(r) ? "sparkles" : "exclamationmark.triangle"
            text = ["good", "ok", "bad"].contains(r) ? L("\(auditorName(v("auditor"))) \(v("task")) için notunu verdi: \(ratingName(r))", "\(auditorName(v("auditor"))) rated \(v("task")): \(ratingName(r))")
                : L("\(auditorName(v("auditor"))) \(v("task")) görevini puanlayamadı", "\(auditorName(v("auditor"))) could not rate \(v("task"))")
            tone = ["good", "ok", "bad"].contains(r) ? .calm : .warn
        case "AUDIT-FAILED": icon = "exclamationmark.triangle"; text = L("\(auditorName(v("auditor"))) denetime başlayamadı (\(v("reason")))", "\(auditorName(v("auditor"))) could not start the audit (\(v("reason")))"); tone = .warn
        case "AUDIT-ASKED": icon = "questionmark.bubble"; text = L("\(auditorName(v("auditor"))) \(v("task")) için \"kötü\" dedi; sana soruldu (\(v("q")))", "\(auditorName(v("auditor"))) said \"bad\" for \(v("task")); you were asked (\(v("q")))"); tone = .warn
        case "AUDIT-CLOSED": icon = "checkmark.bubble"; text = L("\(v("task")) denetim sorusu kapandı (\(v("q")))", "audit question for \(v("task")) closed (\(v("q")))"); tone = .calm
        case "DRILL-MONTHLY": icon = "calendar.badge.clock"; text = L("aylık tatbikat başladı", "monthly drill started"); tone = .calm
        default: (icon, text, tone) = HumanEvent.upkeep(ev, v, fallback: (icon, text, tone))
        }
        return HumanEvent(id: e.id, time: e.time, project: v("project"), icon: icon, text: text, raw: e.text, tone: tone)
    }

    /// Flarmony's own upkeep in words: releases, self-tests, backups, drills, previews, settings (2.7.1).
    static func upkeep(_ ev: String, _ v: (String) -> String,
                       fallback: (String, String, Tone)) -> (String, String, Tone) {
        switch ev {
        case "DEPLOY": return ("arrow.up.circle", L("Flarmony \(v("version")) canlıya girdi", "Flarmony \(v("version")) went live"), .good)
        case "ROLLBACK": return ("arrow.uturn.backward.circle", L("Flarmony \(v("to")) sürümüne geri alındı", "Flarmony rolled back to \(v("to"))"), .warn)
        case "NEXT": return ("shippingbox", L("yeni sürüm denenmeye hazır (\(v("version")))", "a new release is ready to test (\(v("version")))"), .calm)
        case "SELFTEST-START": return ("checklist", L("Flarmony'nin testleri bu Mac'te başladı", "Flarmony's tests started on this Mac"), .calm)
        case "SELFTEST-END":
            return v("rc") == "0" ? ("checkmark.seal", L("Flarmony'nin testleri geçti", "Flarmony's tests passed"), .good)
                                  : ("xmark.seal", L("Flarmony'nin testleri geçmedi", "Flarmony's tests failed"), .bad)
        case "SELFTEST-TIMEOUT": return ("timer", L("Flarmony'nin testleri çok uzadı; durduruldu", "Flarmony's tests took too long; stopped"), .warn)
        case "BACKUP-PUSH", "BACKUP-SETUP": return ("externaldrive.badge.checkmark", L("GitHub yedeği alındı", "GitHub backup done"), .off)
        case "BACKUP-FAILED", "BACKUP-REFUSED": return ("externaldrive.badge.xmark", L("GitHub yedeği alınamadı", "GitHub backup failed"), .warn)
        case "BACKUP-TAG-FIXED": return ("tag", L("GitHub yedeğinde \(v("tag")) düzeltildi", "\(v("tag")) fixed in the GitHub backup"), .calm)
        case "AUDITOR-SET":
            let m = v("model") == "-" || v("model").isEmpty ? "" : " (\(v("model")))"
            if !v("project").isEmpty {   // a project's own auditor (3.0.73; the row names the project)
                switch v("auditor") {
                case "off": return ("slider.horizontal.3", L("bu projenin denetimi kapalı", "this project's audit is off"), .calm)
                case "default": return ("slider.horizontal.3", L("bu projenin denetçisi genel denetçi", "this project's auditor is the weekly auditor"), .calm)   // before 3.0.99
                case "owner": return ("slider.horizontal.3", L("bu projenin denetimini sen yapıyorsun", "you do this project's audit"), .calm)
                default: return ("slider.horizontal.3", L("bu projenin denetçisi: \(auditorName(v("auditor")))", "this project's auditor: \(auditorName(v("auditor")))") + m, .calm)
                }
            }
            // the weekly auditor of the whole of Flarmony, before 3.0.99
            return ("slider.horizontal.3", isOwner(v("auditor")) ? L("haftalık denetimi artık sen yapıyorsun", "you do the weekly audit from now on")
                    : L("haftalık denetçi: \(auditorName(v("auditor")))", "weekly auditor: \(auditorName(v("auditor")))") + m, .calm)
        case "AUDIT-MOVED":   // 3.0.99: the weekly auditor went into each project with no auditor of its own
            return ("arrow.triangle.branch", L("haftalık denetçi (\(auditorName(v("auditor")))) projelerin kendi ayarına taşındı; oran %\(v("pct"))", "the weekly auditor (\(auditorName(v("auditor")))) moved into each project's own setting; share \(v("pct"))%"), .calm)
        case "APPRAISE-REQUESTED" where !v("project").isEmpty:   // a project's (3.0.74)
            return ("text.magnifyingglass", L("\(v("project")) için Codex puanlaması istendi", "Codex appraisal of \(v("project")) requested")
                    + (v("via") == "schedule" ? L(" (otomatik, gece)", " (scheduled, at night)") : ""), .calm)
        case "APPRAISE-START" where !v("project").isEmpty:
            return ("text.magnifyingglass", L("Codex \(v("project")) projesini puanlıyor (\(v("sha")))", "Codex is appraising \(v("project")) (\(v("sha")))"), .calm)
        case "APPRAISE-END" where !v("project").isEmpty:
            let hi = v("high").isEmpty ? "" : L(", \(v("high"))/9 kriter 85+", ", \(v("high"))/9 criteria at 85+")
            return ("text.magnifyingglass", L("Codex \(v("project")) projesine \(v("score"))/100 verdi", "Codex gave \(v("project")) \(v("score"))/100") + hi, .good)
        case "APP-UPDATE-START": return ("arrow.triangle.2.circlepath", L("uygulama \(v("version")) sürümüne güncelleniyor (\(v("from")) idi)", "the app is being updated to \(v("version")) (it was \(v("from")))"), .calm)
        case "SANDBOX-DENIES-CUT": return ("list.bullet.indent", L("\(v("project")) için sandbox engel listesi \(v("paths")) yol; \(v("kept"))'sı yazıldı, gerisini guard tutar", "the sandbox deny list of \(v("project")) had \(v("paths")) paths; \(v("kept")) were written, the guard keeps the rest"), .warn)
        case "STATE-WRITE-FAILED": return ("exclamationmark.arrow.triangle.2.circlepath", L("bir durum dosyası (\(v("file")), \(v("key"))) yazılamadı: başka bir yazar tutuyordu", "a state file (\(v("file")), \(v("key"))) could not be written: another writer held it"), .warn)
        case "SANDBOX-PROBE-START": return ("lock.shield", L("sandbox denemesi başladı", "the sandbox probe started"), .calm)
        case "SANDBOX-PROBE":
            switch v("result") {
            case "refused": return ("lock.shield.fill", L("sandbox denemesi: korunan dosyaya yazma işletim sistemince engellendi", "sandbox probe: the write to a protected file was refused by the OS"), .good)
            case "written": return ("lock.open.trianglebadge.exclamationmark", L("sandbox denemesi: korunan dosya yazılabildi, engel tutmadı", "sandbox probe: the protected file could be written, the barrier did not hold"), .bad)
            default: return ("lock.shield", L("sandbox denemesi yapılamadı (\(v("result")))", "the sandbox probe did not run (\(v("result")))"), .warn)
            }
        case "APP-RESTORED": return ("arrow.uturn.backward.circle", L("uygulama yerinde yoktu; önceki sürümü geri kondu", "the app was missing; its previous version was put back"), .warn)
        case "APP-UPDATED":
            if v("reopen") == "no" {   // 3.0.42: it was running and did not open again
                return ("exclamationmark.triangle", L("uygulama güncellendi: \(v("version")), ama yeniden açılamadı", "the app was updated: \(v("version")), but it did not open again"), .warn)
            }
            return ("checkmark.app", L("uygulama güncellendi: \(v("version")) (\(v("sha")))", "the app was updated: \(v("version")) (\(v("sha")))"), .good)
        case "APP-UPDATE-FAILED" where v("reason") == "not-reopened":   // 3.0.54: in place, but closed
            return ("exclamationmark.triangle", L("uygulama güncellendi: \(v("version")), ama yeniden açılamadı; Flarmony açmayı deneyecek", "the app was updated: \(v("version")), but it did not open again; Flarmony will try to open it"), .warn)
        case "AGY-PROBE":   // M3: does this Antigravity CLI run Flarmony's hook in a headless run, and does its deny hold
            if v("hook") == "yes" && v("deny") == "yes" { return ("lock.doc", L("Antigravity \(v("version")): Flarmony'nin hook'u çalışıyor ve adımı durdurabiliyor", "Antigravity \(v("version")): Flarmony's hook runs and can stop a step"), .good) }
            return ("exclamationmark.triangle", L("Antigravity \(v("version")): Flarmony'nin hook'u tutmadı (\(v("why")))", "Antigravity \(v("version")): Flarmony's hook did not hold (\(v("why")))"), .warn)
        case "AGY-TOOLS":   // M3: the tool names this Antigravity CLI uses, for the adapter's guard
            if v("why").isEmpty { return ("wrench.and.screwdriver", L("Antigravity \(v("version")) araçları: \(v("tools"))", "Antigravity \(v("version")) tools: \(v("tools"))"), .calm) }
            return ("exclamationmark.triangle", L("Antigravity \(v("version")): araçları okunamadı (\(v("why")))", "Antigravity \(v("version")): its tools could not be read (\(v("why")))"), .warn)
        case "CODEX-WRITESCOPE":   // M2: does this Codex hold the write profile (its project and the state, not the settings)
            if v("result") == "ok" { return ("lock.doc", L("Codex \(v("version")): görev çalıştırırsa yalnız kendi projesine ve durum klasörüne yazabilir", "Codex \(v("version")): when it runs tasks it writes only its project and the state folder"), .good) }
            return ("exclamationmark.triangle", L("Codex \(v("version")) yazma sınırını tutmadı (\(v("why"))); Codex'te görev başlamaz", "Codex \(v("version")) did not hold the write limit (\(v("why"))); no task starts on Codex"), .warn)
        case "CODEX-READSCOPE":   // 3.0.55: does this Codex hold "read only your folder"
            if v("result") == "ok" { return ("lock.doc", L("Codex \(v("version")): puanlama ve denetim yalnız kendi klasörünü okuyor", "Codex \(v("version")): the appraisal and the audit read only their folder"), .good) }
            return ("exclamationmark.triangle", L("Codex \(v("version")) klasör sınırını tutmadı (\(v("why"))); salt okunur ama bütün diski okuyabilir", "Codex \(v("version")) did not hold the folder limit (\(v("why"))); read-only, but it can read the whole disk"), .warn)
        case "APP-REOPEN":
            if v("result") == "yes" { return ("checkmark.app", L("uygulama yeniden açık", "the app is open again"), .good) }
            return ("exclamationmark.triangle", L("uygulama hâlâ kapalı (deneme \(v("try"))/3)", "the app is still closed (try \(v("try"))/3)"), .warn)
        case "APP-UPDATE-FAILED", "APP-UPDATE-TIMEOUT":
            return ("exclamationmark.triangle", L("uygulama güncellenemedi; eski hali çalışıyor (nedeni: flarmony app)", "the app could not be updated; the old one runs (why: flarmony app)"), .warn)
        case "FLUTTER-APP-START":   // 3.0.120 (PLAN-FLUTTER D3): the Flutter app beside this one
            return ("hammer", L("Flutter uygulaması \(v("version")) sürümüyle derleniyor (Flarmony Flutter)", "the Flutter app is being built at \(v("version")) (Flarmony Flutter)"), .calm)
        case "FLUTTER-APP-UPDATED":
            if v("open") == "no" { return ("exclamationmark.triangle", L("Flutter uygulaması kuruldu: \(v("version")), ama açılamadı", "the Flutter app was built: \(v("version")), but it did not open"), .warn) }
            return ("checkmark.app", L("Flutter uygulaması kuruldu: \(v("version")) (\(v("sha")))", "the Flutter app was built: \(v("version")) (\(v("sha")))"), .good)
        case "FLUTTER-APP-FAILED", "FLUTTER-APP-TIMEOUT":
            return ("exclamationmark.triangle", L("Flutter uygulaması derlenemedi; Flarmony.app etkilenmedi", "the Flutter app could not be built; Flarmony.app is not touched"), .warn)
        case "APPRAISE-FAILED", "APPRAISE-TIMEOUT", "APPRAISE-REFUSED":
            let who = v("project").isEmpty ? "" : "\(v("project")): "   // a project's (3.0.74)
            return ("text.magnifyingglass", who + L("Codex puanlaması olmadı (\(v("reason").isEmpty ? v("after") : v("reason")))", "Codex appraisal failed (\(v("reason").isEmpty ? v("after") : v("reason")))"), .warn)
        case "PERMISSION-ASKED": return ("lock.shield", L("sandbox izni istendi (\(v("p"))): soru \(v("q"))", "sandbox permission asked (\(v("p"))): question \(v("q"))"), .warn)
        case "PERMISSION-GRANTED": return ("lock.open", v("via") == "before" ? L("sandbox izni zaten vardı (\(v("p")))", "the sandbox permission was already there (\(v("p")))") : L("sandbox iznini verdin (\(v("p")))", "you gave the sandbox permission (\(v("p")))"), .good)
        case "PERMISSION-DENIED": return ("lock", L("sandbox iznini vermedin (\(v("p")))", "you did not give the sandbox permission (\(v("p")))"), .calm)
        case "PERMISSION-REFUSED": return ("xmark.shield", L("Flarmony bir sandbox iznini reddetti (\(v("p")))", "Flarmony refused a sandbox permission (\(v("p")))"), .calm)
        case "DRILL-START":
            return ("figure.run", v("agent") == "codex" ? L("tatbikat başladı (görevleri Codex yapıyor)", "drill started (Codex does the tasks)") : L("tatbikat başladı", "drill started"), .calm)
        case "DRILL-PASSED": return ("checkmark.shield", L("tatbikat geçti", "drill passed"), .good)
        case "DRILL-FAILED": return ("xmark.shield", L("tatbikat başlayamadı", "drill could not start"), .warn)
        case "DRILL-STOP": return ("stop.circle", L("tatbikat bitti", "drill ended"), .off)
        case "PREVIEW-START": return ("hammer", L("uygulamanın önizlemesi derleniyor", "building the app's preview"), .calm)
        case "PREVIEW-BUILT": return ("hammer", L("önizleme hazır (Flarmony Preview)", "preview ready (Flarmony Preview)"), .off)
        case "PREVIEW-FAILED": return ("hammer", L("önizleme derlenemedi", "the preview could not be built"), .warn)
        case "PREVIEW-STOP": return ("hammer", L("önizleme kapatıldı", "preview closed"), .off)
        case "PROJECT-SET": return ("slider.horizontal.3", L("proje ayarı değişti", "project setting changed"), .off)
        case "INIT": return ("wrench.and.screwdriver", L("Flarmony bu makineye kuruldu", "Flarmony was installed on this machine"), .good)
        default: return HumanEvent.guardAndRuns(ev, v, fallback: fallback)
        }
    }

    /// Stops, guards, waits and the rest (3.0.3: every event Flarmony writes has words; a contract test checks it).
    static func guardAndRuns(_ ev: String, _ v: (String) -> String,
                             fallback: (String, String, Tone)) -> (String, String, Tone) {
        switch ev {
        case "HALT":
            return ("stop.octagon.fill", v("via").hasPrefix("chat") ? L("sohbetten hepsini durdurdun", "you stopped everything from a chat") : L("hepsini durdurdun", "you stopped everything"), .bad)
        case "RESUME": return ("play.circle", L("yeniden başlattın", "you resumed"), .good)
        case "GUARD-BLOCK": return ("hand.raised.fill", L("guard bir adımı engelledi (\(v("task")), \(v("tool")))", "the guard blocked a step (\(v("task")), \(v("tool")))"), .warn)
        case "GUARD-MISSING": return ("hand.raised.slash", L("\(v("project")): Antigravity çalışması projeyi değiştirdi ama guard hiçbir adımı görmedi; agy'de yeni çalışma başlamaz", "\(v("project")): an Antigravity run changed the project but the guard saw no step; no new run starts on agy"), .bad)   // M3
        case "GUARD-NOPARSER": return ("hand.raised.slash", L("guard çalışamadı: ne jq ne python3 var", "the guard could not run: neither jq nor python3 is there"), .bad)
        case "SECRET-SCAN-FAILED": return ("lock.trianglebadge.exclamationmark", L("\(v("task")) commit'leri taranamadı; kuyruk durdu, sana soruldu", "the commits of \(v("task")) could not be scanned; the queue stopped, you were asked"), .bad)   // 3.0.65
        case "SECRET-FOUND": return ("key.fill", L("\(v("task")) commit'lerinde anahtar ya da token görünüyor; sana soruldu", "a key or token shows in the commits of \(v("task")); you were asked"), .bad)
        case "ATTENTION", "ATTENTION-CLEARED":
            let a = AttentionItem(severity: v("level"), code: v("kind"), project: v("project"), a: v("value"), b: "")
            return ev == "ATTENTION" ? ("bell.badge", L("dikkat: ", "attention: ") + a.short, v("level") == "red" ? .bad : .warn)
                                     : ("bell.slash", L("düzeldi: ", "resolved: ") + a.short, .off)
        case "ASK-NEW":
            return ("questionmark.bubble", v("risk") == "high" ? L("\(v("q")) yüksek riskli; hemen sana gösterildi", "\(v("q")) is high-risk; shown to you at once")
                                                               : L("\(v("q")) soru saatini bekliyor", "\(v("q")) waits for the question time"), .calm)
        case "DEPLOY-VERIFIED":   // 3.0.57: the release's own check of the work it found running and of the app
            // 3.0.64: and how the tasks of those runs ended (tasks=<id>:<status>,…; none before 3.0.64)
            let notDone = Int(v("tasks_not_done")) ?? 0
            let fine = v("ended_failed") == "0" && v("still_running") == "0" && v("app") != "no" && notDone == 0
            let tasks = notDone > 0 ? L("; \(notDone) görev bitmedi (\(v("tasks")))", "; \(notDone) tasks did not finish (\(v("tasks")))") : ""
            return (fine ? "checkmark.seal" : "exclamationmark.triangle", L("\(v("version")) sürümü kontrol edildi: süren \(v("running")) çalışmadan \(v("ended_ok")) sorunsuz bitti, uygulama: \(v("app"))", "release \(v("version")) checked: \(v("ended_ok")) of \(v("running")) running runs ended fine, app: \(v("app"))") + tasks, fine ? .good : .warn)
        case "RANGES-RETRY":   // 3.0.56: git failed while the old tasks' commits were looked up
            return ("arrow.clockwise", L("\(v("project")): \(v("unknown")) eski görevin commit'leri bulunamadı (git hata verdi); bir saat sonra yeniden (\(v("try"))/5)", "\(v("project")): the commits of \(v("unknown")) old tasks were not found (git failed); again in an hour (\(v("try"))/5)"), .warn)
        case "DIGEST":   // 3.0.56: the scheduled digest, with what it listed
            return ("newspaper", L("sabah özeti hazırlandı: \(v("listed")) soru listelendi", "the morning digest was made: \(v("listed")) questions listed"), v("missing") == "0" || v("missing").isEmpty ? .calm : .warn)
        case "ASK-SHOWN": return ("questionmark.bubble.fill", L("\(v("q")) sana gösterildi", "\(v("q")) shown to you"), .mine)
        case "QUEUE-CAP": return ("calendar.badge.exclamationmark", L("bugünün görev sınırı doldu (\(v("today"))/\(v("cap")))", "today's task limit reached (\(v("today"))/\(v("cap")))"), .calm)
        case "QUEUE-MOVED": return ("arrow.up.arrow.down", L("\(v("task")) görevinin sırası değişti", "the place of \(v("task")) changed"), .mine)
        case "REVIEW-OUTCOME":
            return v("result") == "accepted" ? ("hand.thumbsup", L("reviewer \(v("task")) görevini kabul etti", "the reviewer accepted \(v("task"))"), .good)
                                              : ("hand.thumbsdown", L("reviewer \(v("task")) görevini kabul etmedi", "the reviewer did not accept \(v("task"))"), .warn)
        case "REASON-MISSING": return ("text.badge.xmark", L("reviewer \(v("task")) için gerekçe yazmadı", "the reviewer wrote no reason for \(v("task"))"), .warn)
        case "NET-DOWN": return ("wifi.slash", L("Claude'a ulaşılamıyor (internet ya da DNS); işler ağ gelene kadar bekliyor", "Claude cannot be reached (internet or DNS); the work waits for the network"), .warn)
        case "NET-UP": return ("wifi", L("ağ geri geldi; işler sürüyor (\(fmtDur(Int(v("after")) ?? 0)) sonra)", "the network is back; the work goes on (after \(fmtDur(Int(v("after")) ?? 0)))"), .good)
        case "RUN-DRY": return ("eye", L("deneme modu: \(v("task")) şimdi başlayacaktı", "trial mode: \(v("task")) would start now"), .calm)
        case "RUN-FAILED": return ("exclamationmark.triangle.fill", L("çalışma başlayamadı (\(v("reason")))", "the run could not start (\(v("reason")))"), .bad)
        case "RUN-LOST": return ("questionmark.circle", L("çalışmanın süreci kayboldu (Mac yeniden başlamış olabilir)", "the run's process was lost (the Mac may have restarted)"), .warn)
        case "WAIT-PARKED": return ("parkingsign", L("ağır adım beklemesi park edildi: \(v("step"))", "heavy step wait parked: \(v("step"))"), .calm)
        case "WAIT-ABANDONED": return ("hourglass.bottomhalf.filled", L("ağır adım beklemesi bırakıldı: \(v("step"))", "heavy step wait given up: \(v("step"))"), .warn)
        case "TAKEOVER-ABORT": return ("arrow.triangle.branch", L("eski kurulumdan devralma yarıda bırakıldı", "taking over from the old install was left half done"), .bad)
        case "RESIDENT-EXTEND": return ("clock.arrow.circlepath", L("açık kalma süresi uzatıldı: \(v("what"))", "time to stay on extended: \(v("what"))"), .off)
        case "RESIDENT-OVERDUE": return ("clock.badge.exclamationmark", L("açık kalma süresi geçti: \(v("what"))", "time to stay on is past: \(v("what"))"), .warn)
        case "REVIEWER-FIRE-FAILED": return ("paperplane.circle", L("reviewer başlatılamadı", "the reviewer could not be started"), .warn)
        case "REVIEWER-FIRE-SETUP": return ("paperplane", L("reviewer'ı hemen başlatma ayarlandı", "instant reviewer start set up"), .off)
        case "SESSION-END": return ("terminal", L("Terminal oturumu bitti", "Terminal session ended"), .off)
        case "SESSION-OPEN-FAILED": return ("terminal", L("Terminal oturumu açılamadı", "Terminal session could not open"), .warn)
        case "SESSION-REQUEST": return ("terminal", L("Terminal oturumu için istek: \(v("action"))", "request for the Terminal session: \(v("action"))"), .mine)
        case "SLEPT": return ("moon.zzz", L("Mac \(fmtDur(Int(v("for")) ?? 0)) uyudu", "the Mac slept \(fmtDur(Int(v("for")) ?? 0))"), .off)
        case "LOG-ROTATED": return ("archivebox", L("olay kaydı küçültüldü (eskiler events.log.old'da)", "event log trimmed (the old ones are in events.log.old)"), .off)
        case "LOG-RECOVERED": return ("arrow.uturn.backward", L("yarım kalan log dönüşünün satırları geri eklendi", "a broken log rotation's lines were put back"), .calm)
        case "MIGRATED", "MIGRATE-FINISHED": return ("arrow.right.circle", L("Flarmony \(v("version")) ayarlarını taşıdı", "Flarmony \(v("version")) moved its settings"), .off)
        case "AGENTS-INSTALLED": return ("wrench.and.screwdriver", L("Mac kontrolleri kuruldu", "Mac checks installed"), .off)
        case "PROJECT-RM": return ("minus.circle", L("proje çıkarıldı", "project removed"), .off)
        case "PROJECT-ARGS": return ("slider.horizontal.3", L("projenin çalışma ayarları değişti", "the project's run settings changed"), .off)
        case "PREVIEW-REFUSED", "SELFTEST-REFUSED": return ("hand.raised", L("geçersiz bir istek reddedildi", "an invalid request was refused"), .warn)
        case "PREVIEW-TIMEOUT": return ("timer", L("önizleme süresi doldu; kapatıldı", "the preview's time is up; closed"), .off)
        // the nightly push and its CI run (3.0.60)
        case "CI-SET": return ("gearshape.2", v("cleared") == "1" ? L("CI kaydı silindi", "CI record removed") : L("CI kaydı: \(v("repo"))", "CI record: \(v("repo"))"), .mine)
        case "CI-ALLOW": return ("checkmark.shield", L("\(v("sha")) commit'ine kadar anahtar uyarısını yanlış alarm saydın", "you counted the key warning up to \(v("sha")) as a false alarm"), .mine)
        case "CI-PUSH-START": return ("arrow.up.circle", L("gece push'u başladı (\(v("sha")))", "night push started (\(v("sha")))"), .calm)
        case "CI-PUSHED": return ("arrow.up.circle.fill", L("\(v("sha")) GitHub'a gönderildi", "\(v("sha")) pushed to GitHub"), .good)
        case "CI-PUSH-FAILED": return ("exclamationmark.arrow.triangle.2.circlepath", L("push olmadı (\(v("reason")))", "push failed (\(v("reason")))"), .warn)
        case "CI-PUSH-TIMEOUT": return ("timer", L("push \(fmtDur(Int(v("took")) ?? 0)) sürdü; durduruldu", "the push took \(fmtDur(Int(v("took")) ?? 0)); stopped"), .warn)
        case "CI-PUSH-SKIPPED": return ("arrow.up.circle", L("bu gece push yok (\(v("reason")))", "no push tonight (\(v("reason")))"), .off)
        case "CI-PUSH-HELD": return ("key.fill", L("push durdu: gidecek commit'lerde anahtar biçimi; sana soruldu", "push held: a key shows in the commits to send; you were asked"), .bad)
        case "CI-PASS": return ("checkmark.seal.fill", L("CI geçti (\(v("sha")))", "CI passed (\(v("sha")))"), .good)
        case "CI-FAIL": return ("xmark.seal.fill", L("CI kırmızı (\(v("sha"))); reviewer düzeltme yazıyor", "CI failed (\(v("sha"))); the reviewer writes a fix"), .bad)
        case "CI-NOWORKFLOW": return ("doc.badge.gearshape", L("\(v("sha")) push edildi; workflow yok, CI setup bekleniyor", "\(v("sha")) pushed; no workflow yet, waiting for CI setup"), .off)
        case "CI-NORUN": return ("questionmark.circle", L("\(v("sha")) için CI koşusu gelmedi", "no CI run came for \(v("sha"))"), .warn)
        case "CI-CHECK-FAILED": return ("questionmark.circle", L("CI sonucu okunamadı (gh)", "could not read the CI result (gh)"), .warn)
        default: return fallback
        }
    }
}

struct EventsTab: View {
    @ObservedObject var model: Model
    @State private var filter = "*"
    @State private var showTicks = false

    var shown: [HumanEvent] {
        model.events.map { HumanEvent.from($0) }.filter { e in
            (filter == "*" || e.project == filter) && (showTicks || !e.raw.hasPrefix("TICK "))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PageHeader(L("Olaylar", "Events"), subtitle: L("Flarmony'nin kaydı, en yenisi üstte.", "Flarmony's log, newest first.")) {
                HStack {
                    Toggle(L("Kontrolleri göster", "Show the checks"), isOn: $showTicks)
                        .toggleStyle(.checkbox)
                    Picker(L("Proje", "Project"), selection: $filter) {
                        Text(L("Tüm projeler", "All projects")).tag("*")
                        ForEach(model.projects) { p in
                            Text(p.name).tag(p.name)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 180)
                    Menu(L("Terminal'de izle", "Watch in Terminal")) {
                        Button(L("Canlı durum", "Live status")) { model.openLiveStatus() }
                        Button(L("Olay kaydı", "Event log")) { model.openLiveEvents() }
                    }
                    .fixedSize()
                }
            }
            LessonsBox(model: model)
            List(shown) { e in
                HStack(spacing: 10) {
                    Text(e.time)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                        .frame(width: 84, alignment: .leading)
                    Image(systemName: e.icon)
                        .foregroundColor(e.tone.color)
                        .frame(width: 18)
                    if !e.project.isEmpty {
                        Text(e.project)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(model.quotaColor(e.project))
                            .frame(width: 110, alignment: .leading)
                            .lineLimit(1)
                    } else {
                        // Flarmony's own events (a release, its tests, the backup, the app, sleep, the limits) belong
                        // to no project: the column says so (3.0.121, the owner 18 Dec 19:49)
                        Text("Flarmony")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .frame(width: 110, alignment: .leading)
                    }
                    Text(e.text)
                        .lineLimit(2)
                        .textSelection(.enabled)
                }
                .help(e.raw)
            }
            .listStyle(.inset(alternatesRowBackgrounds: true))
        }
        .padding(22)
    }
}

/// Lessons one project learned that the others may use; reviewers read them every run.
/// The box sits above the event list, outside any scrolling, so its height becomes part of the window's smallest size
/// (3.0.110, the owner 12 Dec 19:05: opening it made the window taller than the screen, its top and the sidebar went
/// off screen and only the list's empty rows showed). Its height has a ceiling whatever the lessons are: past
/// `unscrolled` lessons they scroll in `listHeight`, a lesson shows at most three lines (the whole text on hover), and
/// nothing here asks for its full height (no fixedSize).
struct LessonsBox: View {
    @ObservedObject var model: Model
    @State private var open = false
    @State private var project = ""
    @State private var text = ""
    /// Up to this many lessons show without scrolling (3.0.110).
    static let unscrolled = 4
    /// The height the lessons scroll in when there are more (3.0.110).
    static let listHeight: CGFloat = 220

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 8) {
                if model.lessons.isEmpty {
                    Text(L("Henüz ders yok. Reviewer'lar bir projede öğrendiklerini buraya yazar; diğer projelerin reviewer'ları okur.", "No lesson yet. The reviewers write here what they learned in one project; the other projects' reviewers read it."))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                } else if model.lessons.count <= Self.unscrolled {
                    rows
                } else {
                    ScrollView {
                        rows
                            .padding(.trailing, 14)
                    }
                    .frame(height: Self.listHeight)
                }
                HStack {
                    Picker(L("Proje", "Project"), selection: $project) {
                        ForEach(model.projects) { p in Text(p.name).tag(p.name) }
                    }
                    .labelsHidden()
                    .frame(width: 150)
                    TextField(L("Yeni ders (ör. pubspec düşürülünce önce flutter clean)", "New lesson (e.g. after lowering pubspec, flutter clean first)"), text: $text)
                    Button(L("Ekle", "Add")) {
                        model.addLesson(project, text)
                        text = ""
                    }
                    .disabled(project.isEmpty || text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(.top, 6)
        } label: {
            Text(L("Projeler arası dersler (\(model.lessons.count))", "Lessons across projects (\(model.lessons.count))"))
                .font(.headline)
        }
        .onAppear { if project.isEmpty { project = model.projects.first?.name ?? "" } }
    }

    /// One row per lesson, newest first; a lesson's text at most three lines, the whole of it in the tooltip (3.0.110).
    private var rows: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(model.lessons) { l in
                HStack(alignment: .top, spacing: 8) {
                    Text(l.project)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(model.quotaColor(l.project))
                        .lineLimit(1)
                        .frame(width: 110, alignment: .leading)
                    Text(l.text)
                        .font(.callout)
                        .lineLimit(3)
                        .textSelection(.enabled)
                        .help(l.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(localTime(l.at))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
