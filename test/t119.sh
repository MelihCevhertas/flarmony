# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, $T, $ROOT): 3.0.119, the desktop app's events,
# audit and settings as the Mac app draws them (claude/PLAN-FLUTTER.md D2b). The Dart itself is built and tested on the
# Mac (selftest); here, what the Mac app's rules ask of its sources.
echo "== 3.0.119: the events, the audit and the settings as on the Mac"
D19="$ROOT/desktop/lib/src"
ok "desktop: 3.0.112's pages.dart is gone, each page has its file" '[ ! -e "$D19/pages.dart" ] && [ -s "$D19/events.dart" ] && [ -s "$D19/audit.dart" ] && [ -s "$D19/settings_page.dart" ]'
# 3.0.3 in the Flutter app: every event Flarmony writes has words (its case in event_words.dart)
EV19="$(grep -hE 'log_ev "?[A-Z][A-Z0-9-]*[A-Z0-9]"? ' "$ROOT"/lib/*.sh "$ROOT/bin/flarmony" | grep -v 'log_ev() ' | grep -oE 'log_ev "?[A-Z][A-Z0-9-]*[A-Z0-9]"? ' | awk '{ print $2 }' | tr -d '"' | sort -u)"
EV19="$(printf '%s\nDEPLOY\nROLLBACK\nNEXT\nSESSION-START\nSESSION-RESTART\nSESSION-STOP\n' "$EV19" | sort -u)"
NOW19=""
for e in $EV19; do
  grep -qE "case ('[A-Z0-9-]+' \|\| )*'$e'( when|:| \|\|)" "$D19/event_words.dart" || NOW19="$NOW19 $e"
done
ok "… every event has words in the Flutter app (missing:${NOW19:- none})" '[ -z "$NOW19" ] && [ "$(printf "%s\n" "$EV19" | grep -c .)" -ge 100 ]'
check "… an event it has no words for shows as it is"        0 "\?\? \('circle', e\.text, Tone\.off\);" cat "$D19/event_words.dart"
check "… the checks hidden unless asked for"                 0 "\(showTicks \|\| !e\.raw\.startsWith\('TICK '\)\)" cat "$D19/events.dart"
# the lessons box (3.0.110, the owner 12 Dec 19:05-19:06): above the list, outside its scrolling, with a ceiling
check "… the lessons box: four without scrolling"            0 "static const unscrolled = 4;" cat "$D19/events.dart"
check "… more scroll in 220 points"                          0 "static const listHeight = 220\.0;" cat "$D19/events.dart"
check "… a lesson at most three lines, the whole on hover"   0 "maxLines: 3, overflow: TextOverflow\.ellipsis" cat "$D19/events.dart"
# shellcheck disable=SC2034  # read by ok, in the condition it evals
LB="$(grep -nE "LessonsBox\(model: model\),|Expanded\(" "$D19/events.dart" | head -n 2 | cut -d: -f2- | tr -d ' ')"
ok "… the box comes before the list's own scrolling"         '[ "$(printf "%s\n" "$LB" | head -n 1)" = "LessonsBox(model:model)," ]'
# the audit (3.0.29, 3.0.73, 3.0.99): the owner's rating comes first, each project's auditor set on its page
check "audit: the owner's rating is the raised button"       0 "style: isOwner\(pick\.by\) && pick\.rating == r \? MacStyle\.prominent : MacStyle\.bordered," cat "$D19/audit.dart"
check "… the auditor's reasons and the reviewer's summary from their files" 0 "'\\\$f/denetim/\\\$\{pick\.task\}\.md'" cat "$D19/audit.dart"
check "… a project's auditor opens its Settings tab"         0 "model\.prefs\.projectSection = 'settings';" cat "$D19/audit.dart"
# the settings (3.0.31; PLAN-FLUTTER karar 5): Türkçe or English, the desktop's own rows off macOS, the owner's panel
absent "settings: no third language choice"                  "Sahibin dili|'owner'\)" cat "$D19/settings_page.dart"
check "… the desktop's own rows only off macOS"              0 "if \(!Platform\.isMacOS\) \.\.\.\[" cat "$D19/settings_page.dart"
check "… the title above the scrolling cards"                0 "Expanded\(child: ColumnsPage\(key: const Key\('settings'\)" cat "$D19/settings_page.dart"
