# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # ok() evals single-quoted conditions (as in run_tests.sh): the names they read look unused
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, cs, at, $DAY, $T, $CS, $ROOT, $LOGF): 3.0.138 (the
# owner, 30 Dec 2026: "there is an error on the Send button, where does this nonsense come from"). An auditor's reasons were
# cut inside a letter and written into the questions file; in the app's UTF-8 locale the Mac's awk ends at such a byte, so
# no answer of that project could be written, while the dispatch job (no locale) read the same file without a word.
echo "== 3.0.138: half a letter stops nothing, and none is written"
reset; mkdir -p "$FLARMONY_STATE_DIR"; G138="$HOME/gm/.flarmony-reports"; A138="$G138/ASK_DENIZ.md"; mkdir -p "$G138/denetim" "$G138/queue"
U138="$(locale -a 2> /dev/null | grep -iE '^(en_US|C)\.utf-?8$' | head -n 1)"; [ -n "$U138" ] || U138=en_US.UTF-8
valid138() { iconv -f UTF-8 -t UTF-8 "$1" > /dev/null 2>&1; }
# the Mac's awk, sed, tr and cut on every system: in a UTF-8 locale they refuse input that is not UTF-8
B138="$T/b138"; mkdir -p "$B138"
for t in awk sed tr cut; do
  printf '#!/bin/sh\ncase "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in *[Uu][Tt][Ff]*) echo "%s: a UTF-8 locale" >&2; echo %s >> "%s/used"; exit 2 ;; esac\nexec "%s" "$@"\n' \
    "$t" "$t" "$B138" "$(command -v "$t")" > "$B138/$t"
done
chmod +x "$B138"/*
app138() { env LANG="$U138" LC_CTYPE="$U138" PATH="$B138:$PATH" "$CS" "$@"; }   # as the app or a terminal starts it
{ printf '# Ask Deniz — gamma\n'
  printf '\n## Q1 · 2026-12-30 · G1 · open\n**Question:** Önce mi?\n**Options:** A) Şimdi. B) Sonra.\n**Risk:** medium\n**Answer:**\n'
  printf '\n## Q2 · 2026-12-30 · G2 · open\n**Question:** Denetim: Codex G2 için "kötü" dedi. Senin notun ne?\n**Why it matters:** yeterli say\304. Senin cevabın son not olur.\n**Options:** A) Kötü. B) İdare eder. C) İyi.\n**Risk:** medium\n**Audit:** G2 codex bad\n**Asked by:** Flarmony\n**Answer:**\n'
  printf '\n## Q3 · 2026-12-30 · G3 · open\n**Question:** Sonraki?\n**Options:** A) Evet. B) Hayır.\n**Risk:** medium\n**Answer:**\n'; } > "$A138"
printf 'x t=%s AUDIT-ASKED project=gamma task=G2 q=Q2 auditor=codex\n' "$(( DAY - 60 ))" >> "$LOGF"
ok "the questions file holds half a letter"                    '! valid138 "$A138"'
check "the app's locale: every question is read, the broken one and those after it" 0 '^3$' sh -c "env LANG='$U138' LC_CTYPE='$U138' PATH='$B138:$PATH' '$CS' asks full gamma | grep -a -c '^A.gamma.Q'"
check "… an answer is written"                                 0 '^ANSWERED gamma Q1$' app138 asks answer gamma Q1 "A) Şimdi."
check "… in the file, with its letters"                        0 '^\*\*Answer:\*\* A\) Şimdi\. \(Deniz,' grep -a '^\*\*Answer' "$A138"
check "… also with LC_ALL"                                     0 '^ANSWERED gamma Q3$' env LC_ALL="$U138" PATH="$B138:$PATH" "$CS" asks answer gamma Q3 "B) Hayır."
check "… a rating on the audit card closes its question"       0 '^RATED gamma G2 bad$' app138 rate gamma G2 bad
check "… in the file"                                          0 '^## Q2 .* answered$' grep -a '^## Q2' "$A138"
app138 snapshot > /dev/null 2> "$T/snap138.err"
ok "… the app's whole reading: nothing complains"              '[ ! -s "$T/snap138.err" ]' "$T/snap138.err"
ok "no program was started in the caller's locale"             '[ ! -e "$B138/used" ]' "$B138/used"
check "a heavy step's command has its caller's locale back"    0 "^$U138 $U138\$" env LANG="$U138" LC_CTYPE="$U138" "$CS" run gamma G1 build --wait 0 -- sh -c 'echo "$LANG $LC_CTYPE"'
check "… none when the caller had none"                        0 '^-$' env -u LANG -u LC_ALL -u LC_CTYPE "$CS" run gamma G1 build --wait 0 -- sh -c 'echo "${LANG:-}${LC_CTYPE:-}-"'
check "… and its exit status"                                  7 '' env LANG="$U138" "$CS" run gamma G1 build --wait 0 -- sh -c 'exit 7'

# what Flarmony shortens itself ends with a whole letter, wherever the limit falls
sed -n -e "s|^ROOT=.*|ROOT='$ROOT'|" -e "s|^SELF=.*|SELF='$CS'|" -e '1,/^# -* main$/p' "$CS" > "$T/fl-lib138.sh"
L138() { bash -c ". '$T/fl-lib138.sh'; $1" _ "${2:-}"; }
: > "$T/cut138"; for n in 1 2 3 4 5 6 7 8 9 10 11 12 13; do L138 'printf "aığ–€😀b\n" | cut_text "$1"' "$n" >> "$T/cut138"; done
ok "cut_text: whole letters at every length"                   'valid138 "$T/cut138" && [ "$(wc -l < "$T/cut138" | tr -d " ")" = 13 ]' "$T/cut138"
check "… a text that fits stays as it is, its last letter too" 0 '^kısa ı$' L138 'printf "kısa ı\n" | cut_text 60'
check "… plain text to the last byte"                          0 '^abcd$' L138 'printf "abcdef\n" | cut_text 4'
bad138=""
for n in 0 1 2 3; do   # the auditor's reasons, with the limit on each byte of a letter
  { echo "RATING: bad"; printf '%*s' "$n" '' | tr ' ' x; i=0; while [ $i -lt 80 ]; do printf 'ığşçö ünü '; i=$((i + 1)); done; echo; } > "$G138/denetim/H$n.md"
  L138 'audit_ask gamma "$1" codex' "H$n"
  valid138 "$A138" || bad138="$bad138 H$n"
done
ok "the reasons of a bad rating, too long: shortened between letters" '[ "$(grep -a -c "^\*\*Audit:\*\* H[0-3] codex bad" "$A138")" = 4 ]' "$A138"
check "… and say so"                                           0 '^4$' sh -c "grep -a -c 'gerekçesi: .* … Senin cevabın son not olur' '$A138'"
sed "s/say$(printf '\304')\\./say./" "$A138" > "$T/a138"; bad138b=ok; valid138 "$T/a138" || bad138b=no
ok "… no half letter among them"                               '[ "$bad138b" = ok ]' "$T/a138"
printf 'RATING: bad\nBoş liste düşüyor.\n' > "$G138/denetim/H5.md"; L138 'audit_ask gamma H5 codex'
check "short reasons: whole, one full stop"                    0 'gerekçesi: Boş liste düşüyor\. Senin cevabın' grep -a 'Boş liste' "$A138"
: > "$G138/denetim/H6.md"; L138 'audit_ask gamma H6 codex'
check "… none written: said"                                   0 'gerekçesi: yazmadı\. Senin cevabın' grep -a 'yazmadı' "$A138"

# a close that could not be written is not said to be one
printf '\n## Q90 · 2026-12-30 · K9 · open\n**Question:** Denetim?\n**Audit:** K9 codex bad\n**Asked by:** Flarmony\n**Answer:**\n' >> "$A138"
printf 'x t=%s AUDIT-ASKED project=gamma task=K9 q=Q90 auditor=codex\n' "$(( $(date +%s) - 60 ))" >> "$LOGF"
mkdir "$A138.lock"; echo $$ > "$A138.lock/pid"
FLARMONY_KV_TRIES=2 cs rate gamma K9 good > /dev/null 2>&1
absent "the file is held by another writer: no AUDIT-CLOSED"   'AUDIT-CLOSED project=gamma q=Q90' cat "$LOGF"
check "… it is said"                                           0 'STATE-WRITE-FAILED .*key=ask project=gamma pending=1 reason=close q=Q90$' cat "$LOGF"
ok "… nothing torn is left beside it"                          '! ls -a "$G138" | grep -q "ASK_DENIZ.md.tmp"'
rm -rf "$A138.lock"; cs dispatch > /dev/null 2>&1
check "the next dispatch closes it"                            0 'AUDIT-CLOSED project=gamma q=Q90 task=K9 via=rating$' cat "$LOGF"
check "… in the file"                                          0 '^## Q90 .* answered$' grep -a '^## Q90' "$A138"

# free text goes through cut_text or ucut: cut -c is for names, dates and what clean() makes plain
grep -nE 'cut -c1-[0-9]{2,}' "$ROOT"/lib/*.sh | grep -vE 'clean "|cut -c1-10\)|reason=//p|LC_ALL=C cut|^[^:]*:[0-9]+: *#|cut -c1-10;' > "$T/cuts138"
ok "no free text is cut by bytes in lib/"                      '[ ! -s "$T/cuts138" ]' "$T/cuts138"
rm -rf "$A138" "$G138/denetim"
