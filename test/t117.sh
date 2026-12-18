# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, $T, $CS, $ROOT, $FLARMONY_CONF_DIR): 3.0.117, the
# desktop app's project page and "Proje ekle" as the Mac app draws them (claude/PLAN-FLUTTER.md D1c).
echo "== 3.0.117: project new --in reads its folder as add --path does; the project page and Proje ekle as on the Mac"
E17="$T/e117"; mkdir -p "$E17/conf" "$E17/state" "$E17/home/dev one" "$E17/bin"
cp "$FLARMONY_CONF_DIR/policy.conf" "$E17/conf/policy.conf"
: > "$E17/conf/projects.conf"
# a wslpath that knows one Windows folder: C:\Dev is "dev one" in the test's home; anything else it refuses
cat > "$E17/bin/wslpath" <<EOF_WP
#!/bin/sh
[ "\$1" = -u ] || exit 1
case "\$2" in 'C:\\Dev'|'C:/Dev') printf '%s\n' "$E17/home/dev one" ;; *) exit 1 ;; esac
EOF_WP
chmod +x "$E17/bin/wslpath"
E17R() { env FLARMONY_CONF_DIR="$E17/conf" FLARMONY_STATE_DIR="$E17/state" HOME="$E17/home" FLARMONY_WSLPATH="$E17/bin/wslpath" "$@"; }
# "Konumu değiştir…" in the Windows app gives the folder as Windows sees it (\\wsl.localhost\…) or C:\…, and the
# Mac app's gives "~/…" from no shell: before 3.0.117 --in took them as they were ("is not a folder")
# shellcheck disable=SC2088  # the literal "~/…" is the point: no shell expands it on the way in
check "project new --in ~/…: made there"                    0 '^ADDED e17a$' E17R "$CS" project new e17a --in '~/dev one'
ok "… its folder is there"                                  '[ -d "$E17/home/dev one/e17a" ]'
check "… --in a Windows path on WSL: made in the folder it names" 0 '^ADDED e17b$' E17R env FLARMONY_PLATFORM=wsl "$CS" project new e17b --in 'C:\Dev'
ok "… there"                                                '[ -d "$E17/home/dev one/e17b" ]'
W17="\\\\wsl.localhost\\Ubuntu$(printf '%s' "$E17/home/dev one" | tr / '\134')"   # the folder as Windows sees it
check "… --in \\\\wsl.localhost\\…: the Linux folder"         0 '^ADDED e17c$' E17R env FLARMONY_PLATFORM=wsl "$CS" project new e17c --in "$W17"
ok "… there"                                                '[ -d "$E17/home/dev one/e17c" ]'
check "… one that is not there: said with the path given"  2 "is not a folder" E17R env FLARMONY_PLATFORM=wsl "$CS" project new e17d --in 'C:\Nope'
# the desktop app (Dart, built and tested on the Mac): what the Mac app's rules ask of the project page
D17="$ROOT/desktop/lib/src"
check "desktop: the project page's five tabs, kept across projects (3.0.31)" 0 "model\.prefs\.projectSection = v" cat "$D17/project_page.dart"
check "… its state's words in at most three lines (3.0.58)" 0 "Key\('project-detail'\), maxLines: 3" cat "$D17/project_page.dart"
check "… a mode change that ends a run asks first"          0 "key: 'mode-confirm'" cat "$D17/project_page.dart"
check "… a stop asks first, the card's and the page's"      0 "confirmStopRun\(context, model, name\)" cat "$D17/project_page.dart"
check "… a revert asks first"                               0 "key: 'revert-confirm'" cat "$D17/project_page.dart"
check "… a task's id shows its short name, its diff whole in pieces of 800" 0 "List<List<DiffRun>> diffChunks\(String s, \{int size = 800\}\)" cat "$D17/tasks.dart"
check "… a queued task moves by its menu or by a drag"      0 "onAcceptWithDetails: \(d\) => model\.moveTask" cat "$D17/tasks.dart"
check "… Codex for a role asks first (3.0.99)"              0 "key: const Key\('role-confirm'\)" cat "$D17/project_settings.dart"
check "Proje ekle: a new project's place can change (3.0.42)" 0 "Key\('pick-parent'\)" cat "$D17/add_project.dart"
check "… Gelişmiş with the rest"                            0 "Key\('add-advanced'\)" cat "$D17/add_project.dart"
