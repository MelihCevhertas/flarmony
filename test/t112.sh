# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, $T, $CS, $ROOT, $FLARMONY_CONF_DIR): 3.0.112, the
# first Windows install (17 Dec 2026, a laptop with Codex alone) and the Windows app's "Add".
echo "== 3.0.112: a Codex-only install needs no Claude Code; Add takes ~ and a Windows path (the owner, 17 Dec 2026)"
E12="$T/e112"; mkdir -p "$E12/conf" "$E12/state" "$E12/home/proj one" "$E12/bin"
cp "$FLARMONY_CONF_DIR/policy.conf" "$E12/conf/policy.conf"
: > "$E12/conf/projects.conf"
# a wslpath that knows two Windows folders: C:\Work\p1 is "proj one" in the test's home; anything else it refuses
cat > "$E12/bin/wslpath" <<EOF_WP
#!/bin/sh
[ "\$1" = -u ] || exit 1
case "\$2" in 'C:\\Work\\p1'|'C:/Work/p1') printf '%s\n' "$E12/home/proj one" ;; *) exit 1 ;; esac
EOF_WP
chmod +x "$E12/bin/wslpath"
E12R() { env FLARMONY_CONF_DIR="$E12/conf" FLARMONY_STATE_DIR="$E12/state" HOME="$E12/home" FLARMONY_WSLPATH="$E12/bin/wslpath" "$@"; }
PL12=". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/07-platform-wsl.sh'"
check "plat_path_in: ~ and ~/x are the home folder"        0 "^\[$E12/home\]\[$E12/home/a b\]$" E12R bash -c "$PL12; printf '[%s][%s]\n' \"\$(plat_path_in '~')\" \"\$(plat_path_in '~/a b')\""
check "… on WSL, C:\\… through wslpath"                     0 "^\[$E12/home/proj one\]$" E12R env FLARMONY_PLATFORM=wsl bash -c "$PL12; printf '[%s]\n' \"\$(plat_path_in 'C:\\Work\\p1')\""
check "… \\\\wsl.localhost\\<distro>\\… when wslpath cannot" 0 '^\[/home/s/p q\]$' E12R env FLARMONY_PLATFORM=wsl bash -c "$PL12; printf '[%s]\n' \"\$(plat_path_in '\\\\wsl.localhost\\Ubuntu\\home\\s\\p q')\""
check "… a Windows path wslpath refuses: as it was"        0 '^\[D:\\x\]$' E12R env FLARMONY_PLATFORM=wsl bash -c "$PL12; printf '[%s]\n' \"\$(plat_path_in 'D:\\x')\""
check "… on plain Linux a Windows path is not translated"  0 '^\[C:\\Work\\p1\]$' E12R env FLARMONY_PLATFORM=linux bash -c "$PL12; printf '[%s]\n' \"\$(plat_path_in 'C:\\Work\\p1')\""
check "… Linux home as Windows sees it"                    0 '^\\\\wsl\.localhost\\Ubuntu\\home\\s$' env WSL_DISTRO_NAME=Ubuntu HOME=/home/s bash -c "$PL12; plat_home_win; echo"
# project add: the Windows app passed "~/…" as it is (no shell between): "is not a folder" for a folder that was there
# shellcheck disable=SC2088  # the literal "~/…" is the point: no shell expands it on the way in
check "project add --path ~/…: added"                      0 '^ADDED e12a$' E12R "$CS" project add e12a --path '~/proj one'
check "… kept as ~/… in projects.conf"                     0 '^e12a \| 2 \| ~/proj one \|' cat "$E12/conf/projects.conf"
E12R "$CS" project rm e12a > /dev/null 2>&1
check "… a Windows path on WSL: added at the folder it names" 0 '^ADDED e12b$' E12R env FLARMONY_PLATFORM=wsl "$CS" project add e12b --path 'C:\Work\p1'
check "… and kept as that folder"                          0 '^e12b \| 2 \| ~/proj one \|' cat "$E12/conf/projects.conf"
E12R "$CS" project rm e12b > /dev/null 2>&1
check "… one that is not there: said with the path given"  2 "is not a folder" E12R env FLARMONY_PLATFORM=wsl "$CS" project add e12c --path 'C:\Nope'
ok "… the Windows-disk note names Linux's home as Windows sees it" 'grep -q "plat_home_win" "$ROOT/lib/22-project.sh"'
# a machine set up for Codex alone (policy.conf EXECUTOR_DEFAULT and REVIEWER_DEFAULT, the Windows setup writes them)
printf 'EXECUTOR_DEFAULT=codex\nREVIEWER_DEFAULT=codex\n' >> "$E12/conf/policy.conf"
check "no project yet: what is needed is what a new one starts on" 0 '^codex$' E12R bash -c "cd '$ROOT' && . lib/04-platform.sh && . lib/10-core.sh && PROJECTS='$E12/conf/projects.conf' && . lib/12-projects.sh && . '$E12/conf/policy.conf' && . lib/77-motors.sh && motors_in_use"
absent "doctor, Codex alone and no Claude Code: no error about Claude" '^ERROR claude not found' sh -c "env -u FLARMONY_CLAUDE PATH=/usr/bin:/bin FLARMONY_PLATFORM=linux FLARMONY_CONF_DIR='$E12/conf' FLARMONY_STATE_DIR='$E12/state' HOME='$E12/home' '$CS' doctor; true"
check "… but about Codex, which it needs"                  0 '^ERROR codex not found' sh -c "env -u FLARMONY_CLAUDE -u FLARMONY_CODEX PATH=/usr/bin:/bin FLARMONY_PLATFORM=linux FLARMONY_CONF_DIR='$E12/conf' FLARMONY_STATE_DIR='$E12/state' HOME='$E12/home' '$CS' doctor; true"
check "… its line of the motors names the defaults"        0 '^INFO  motors \(executor/reviewer\): no project yet; a new one starts on Codex, its reviewer on Codex' sh -c "env -u FLARMONY_CLAUDE PATH=/usr/bin:/bin FLARMONY_PLATFORM=linux FLARMONY_CONF_DIR='$E12/conf' FLARMONY_STATE_DIR='$E12/state' HOME='$E12/home' '$CS' doctor; true"
absent "… the hourly health: no Claude fail"               '^H\|claude\|fail' env -u FLARMONY_CLAUDE PATH=/usr/bin:/bin FLARMONY_PLATFORM=linux FLARMONY_CONF_DIR="$E12/conf" FLARMONY_STATE_DIR="$E12/state" HOME="$E12/home" "$CS" health
printf '#!/bin/sh\nexit 0\n' > "$E12/bin/codex"; chmod +x "$E12/bin/codex"
env -u FLARMONY_CLAUDE HOME="$E12/home" PATH=/usr/bin:/bin FLARMONY_PLATFORM=linux FLARMONY_SYSTEMD_USER="$E12/sd" FLARMONY_SYSTEMCTL=true \
  FLARMONY_STATE_DIR="$E12/st2" FLARMONY_CONF_DIR="$E12/conf" FLARMONY_BIN_DIR="$E12/b" FLARMONY_CODEX="$E12/bin/codex" "$CS" init --no-agents > "$E12/init.out" 2>&1
check "init, Codex alone: Claude Code not needed, a note"  0 '^INFO  claude not found: no project here needs it \(a new one starts on Codex\)' cat "$E12/init.out"
absent "… no warning about it"                             '^WARN  claude not found' cat "$E12/init.out"
absent "… nor a left-to-do line"                           '^- claude not found' cat "$E12/init.out"
# the Windows app (desktop/), as on the Mac: its name, the sidebar with the projects, Ekle with a folder picker
D12="$ROOT/desktop"
check "the app's window is called Flarmony (not the runner's flarmony_desktop)" 0 "setTitle\('Flarmony'\)" cat "$D12/lib/src/desktop.dart"
check "… the Mac's look: one accent, amber"                0 'static const amber = Color\(0xFFF5A524\)' cat "$D12/lib/src/look.dart"
check "… a sidebar with the projects and Ekle above them"  0 "Key\('add-project'\)" cat "$D12/lib/src/app.dart"
absent "… no Material rail any more"                       'NavigationRail' cat "$D12/lib/src/app.dart"
check "… a project has its own page with tabs"             0 'class ProjectPage' cat "$D12/lib/src/project_page.dart"
check "… Ekle picks a folder (flutter.dev's file_selector)" 0 'getDirectoryPath\(' cat "$D12/lib/src/add_project.dart"
check "… at a version range, as the other plugins"         0 '^  file_selector: \^1\.0\.3$' cat "$D12/pubspec.yaml"
check "… its answer stays in its window: tested"           0 'what flarmony says stays in the window' cat "$D12/test/add_test.dart"
check "… brief's codes in words: tested"                   0 'not "Makine: health claude"' cat "$D12/test/add_test.dart"
check "… a tool nothing here needs: no tick: tested"       0 'not installed and not needed here: no warning' cat "$D12/test/add_test.dart"
absent "… the model never changes the page"                'page *=|HomeState' cat "$D12/lib/src/model.dart"
