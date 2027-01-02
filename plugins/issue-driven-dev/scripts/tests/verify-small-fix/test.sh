#!/usr/bin/env bash
# verify-small-fix suite: `verify-round.py shape`, which says whether a verify round is a full one or the small one that
# follows a small fix, and what the other commands make of its answer (#578, #981). What the prompts of a small-fix round
# hold is in verify-round/prompts.sh, beside those of a full one.
# `gh` is a stand-in: it gives the comments of $COMMENTS and renders markdown with the pinned parser, line ends as breaks.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup
VR="$PLUGIN/scripts/verify-round.py"
W="$(git_fixture_mktemp)" || exit 1
export HOME="$W/home" XDG_CACHE_HOME="" COMMENTS="$W/comments.json"; mkdir -p "$HOME" "$W/bin"
cd "$W" || exit 1
cat > "$W/bin/gh" <<'PY'
#!/usr/bin/env python3
import os, sys
from markdown_it import MarkdownIt
said = " ".join(sys.argv[1:])
if os.environ.get("GH_DOWN"):
    sys.exit(1)
if "/permission" in said:
    print('{"permission":"write"}')
elif "/comments" in said:
    print(open(os.environ["COMMENTS"], encoding="utf-8").read())
else:
    path = next(a for a in sys.argv if a.startswith("text=@"))[6:]
    print(MarkdownIt("commonmark", {"breaks": True}).enable("table").render(open(path, encoding="utf-8").read()))
PY
chmod +x "$W/bin/gh"; export PATH="$W/bin:$PATH"
# the comments on the issue, in the order of time: one file each
post() { python3 - "$@" > "$COMMENTS" <<'PY'
import json, sys
from markdown_it import MarkdownIt
draw = MarkdownIt("commonmark", {"breaks": True}).enable("table").render
bodies = [open(path, encoding="utf-8").read() for path in sys.argv[1:]]
print(json.dumps([{"id": n, "node_id": "x", "html_url": f"https://github.com/o/r/issues/7#issuecomment-{n}", "login": "me", "type": "User",
                   "assoc": "OWNER", "created_at": f"2026-01-01T00:00:{n:02d}Z", "updated_at": "", "body": b, "body_html": draw(b)}
                  for n, b in enumerate(bodies, 1)]))
PY
}
vr() { OUT=$(python3 "$VR" "$@" 2> "$W/err"); RC=$?; ERR=$(cat "$W/err"); }
new_round() { vr new --issue 7; D="$OUT"; context "ask" "it must add"; }
context() { # title, body: the requirements of this round
  python3 -c 'import json, sys; json.dump({"title": sys.argv[2], "body": sys.argv[3]}, open(sys.argv[1], "w"))' "$D/issue_7.json" "$1" "$2"
  vr context --dir "$D" --issues 7; }
scope() { python3 -c 'import json, sys; v = json.load(open(sys.argv[1])).get(sys.argv[2]); print(*v if isinstance(v, list) else [v])' "$D/scope.json" "$1"; }

# ── when a round is the small one ──────────────────────────────────────────
echo "verify-small-fix: full or small"
Z="$(git_fixture_mktemp)" || exit 1; git_fixture_init "$Z"
ci() { git -C "$Z" add -A; git -C "$Z" commit -q -m "$1"; git -C "$Z" rev-parse HEAD; }
on() { git -C "$Z" checkout -q --detach "$1"; }
fix() { on "$1"; seq 1 "$2" | sed "s/^/$2 /" >> "$Z/fix.txt"; H=$(ci "fix: $2 lines"); }   # from a commit, so many lines; then $H is the head
echo old > "$Z/old.txt"; Z0=$(ci base); seq 1 600 > "$Z/new.txt"; ZF=$(ci "feat: new")
new_round; REQ="$(cat "$D/requirements.sha256" 2>/dev/null)"
assert_grep_re "context keeps a digest of the requirements" '^[0-9a-f]{64}$' "$REQ"
# a report as `check` leaves it, by default one of a full and complete round about $ZF
written() { # file [rows…]; HEAD_OF COUNTED SEAT SHAPE LOOP change one thing each
  local f="$1"; shift; [ $# -gt 0 ] || set -- '| 1 | HIGH | wrong | logic | Blocking |'
  { printf '## Verify: #7\n\n### Engine\nmanual\n%s reviewers completed\nRound check: cross-model %s; severity 0 / 0 covered\n' "${COUNTED:-6 / 6}" "${SEAT:-completed}"
    printf '%s\n' "${SHAPE-Review shape: full; requirements $REQ}"
    printf '\n### Aggregate\n**FAIL** — x\n\n**Reviewed**: `%s..%s`\n\n| # | Severity | Finding | Source | Action |\n|---|---|---|---|---|\n' "$Z0" "${HEAD_OF:-$ZF}"
    printf '%s\n' "$@"; printf '\n### Rounds so far\n\nConvergence: %s\n' "${LOOP:-first round}"; } > "$f"; }
shape() { vr shape --dir "$D" --profile code --cwd "$Z" --cross-model yes "$@"; }
look() { # the head; then arguments of shape
  local head="$1"; shift; vr history --dir "$D" --repo o/r --issues 7 --base "${BASE:-$Z0}" --head "$head" --cwd "$Z"; shape "$@"; }
small() { assert_exit "$1: the command answers" 0 "$RC"; assert_eq "… a small-fix round" "small-fix (since ${2:0:12}; seats: fix-check, devils-advocate; T = 3)" "$OUT"; }
full() { assert_exit "$1: the command answers" 0 "$RC"; assert_grep "… a full round: $2" "full ($2" "$OUT"; assert_eq "… and scope.json says so" full "$(scope kind)"; }

fix "$ZF" 50; F50="$H"; written "$W/r1"; post "$W/r1"
# spectra-scenario: idd-verify / A small fix after a full round / when a round is a small-fix round
look "$F50"; small "a full round, then a fix of 50 lines" "$ZF"
assert_eq "… since the head of that round" "$ZF" "$(scope since)"; assert_eq "… which its report names" "https://github.com/o/r/issues/7#issuecomment-1" "$(scope url)"
assert_eq "… fix.patch is what changed since then" "$(git -C "$Z" diff "$ZF" "$F50")" "$(cat "$D/fix.patch")"
# 1
look "$F50" --full-round; full "--full-round" "asked for with --full-round"; assert_file_absent "… and there is no fix.patch left" "$D/fix.patch"
# 2
look "$F50" --profile prose; full "another profile" "the profile is prose"
BASE="$F50" look "$F50"; full "a change that is not committed" "the change is not a range of commits"
rm "$D/history.json"; shape; full "a review of files" "the commits under review are not known"
# 3
GH_DOWN=1 look "$F50"; full "GitHub does not answer" "the earlier rounds could not be read"
# 4
post; look "$F50"; full "no earlier report" "no earlier report says that a full round was complete"
other() { post "$W/r2"; look "$F50"; full "$1" "$2"; }   # what differs in the one earlier report, the reason
NONE="no earlier report says that a full round was complete"
SHAPE="" written "$W/r2"; other "a report of an older version" "$NONE"
SHAPE="Review shape: full; requirements $REQ"$'\n'"Review shape: full; requirements $REQ" written "$W/r2"; other "two lines about the shape" "$NONE"
SHAPE="Review shape: small-fix since \`$Z0\` (x); requirements $REQ" COUNTED="3 / 3" written "$W/r2"; other "the report of a small-fix round" "$NONE"
COUNTED="5 / 6" SEAT="not completed (exit 1)" written "$W/r2"; other "a full round that lacks a seat" "$NONE"
COUNTED="4 / 6" SEAT="not run (its quota is used up)" written "$W/r2"; other "… that lacks two" "$NONE"
COUNTED="5 / 6" SEAT="not run (its quota is used up)" written "$W/r2"; post "$W/r2"; look "$F50"; small "… that lacks the cross-model seat alone, for its quota" "$ZF"
COUNTED="5 / 5" SEAT="not run (cloud session)" written "$W/r2"; post "$W/r2"; look "$F50"; small "a full round of a cloud session" "$ZF"
post "$W/r1"
# 5, 6
on "$Z0"; echo x > "$Z/side.txt"; SIDE=$(ci "another change")
BASE="$SIDE" look "$F50"; full "another base" "the change starts at another commit than in that round"
on "$F50"; git -C "$Z" merge -q -m "merge" "$SIDE"; look "$(git -C "$Z" rev-parse HEAD)"; full "a merge since that round" "there is a merge since that round"
# 7
fix "$ZF" 150; F150="$H"; look "$F150"; small "150 changed lines" "$ZF"
fix "$ZF" 151; look "$H"; full "151" "151 lines changed since that round, more than 150"
on "$Z0"; seq 1 200 > "$Z/new.txt"; Z200=$(ci "feat: a smaller one"); HEAD_OF="$Z200" written "$W/r2"; post "$W/r2"
fix "$Z200" 100; look "$H"; small "exactly a third of the change" "$Z200"
fix "$Z200" 101; look "$H"; full "more than a third" "101 of the 301 changed lines are new since that round, more than one in 3"
post "$W/r1"; on "$F150"; mkdir -p "$Z/openspec/changes/archive/x" "$Z/sub"; seq 1 500 > "$Z/openspec/changes/archive/x/tasks.md"; ARCHIVED=$(ci "chore: archive")
look "$ARCHIVED"; small "the documents of an archived change are not counted" "$ZF"; refute_output_grep "… and not in fix.patch" "openspec/changes/archive" "$D/fix.patch"
git -C "$Z" diff "$ZF" "$F150" | cmp -s - "$D/fix.patch"; assert_exit "… which is all the rest" 0 $?
vr shape --dir "$D" --profile code --cwd "$Z/sub" --cross-model yes; small "the same, asked from a folder of the repository" "$ZF"; assert_output_grep "… with all of the fix" "fix.txt" "$D/fix.patch"
on "$ZF"; mkdir -p "$Z/openspec/changes/archive/x"; echo x > "$Z/openspec/changes/archive/x/a.md"; look "$(ci "chore: archive")"; full "nothing but such documents" "nothing changed since that round but archived documents"
on "$ZF"; printf 'a\0b' > "$Z/pic"; look "$(ci "fix: a picture")"; full "a file without lines" "git does not count the lines of a file that changed since that round"
on "$ZF"; printf 'caf\351\n' > "$Z/old-text"; look "$(ci "fix: bytes that are not UTF-8")"; small "a fix with other bytes than UTF-8" "$ZF"
# 8
rows() { written "$W/r2" "$@"; post "$W/r2"; look "$F50"; }   # the rows of the full round
L='| 1 | HIGH | wrong | logic | Blocking |'
rows "$L" '| 2 | CRITICAL | bad | logic | Rejected |'; full "a CRITICAL row" "that round or a later one has a CRITICAL or P0 row"
rows '| 1 | P0 | bad | codex | Blocking |'; full "a P0 row" "that round or a later one has a CRITICAL or P0 row"
SEC="that round or a later one has a row to fix from the security reviewer"
rows '| 1 | MEDIUM | leak | agents:logic+security | Blocking |'; full "a Blocking row of the security reviewer" "$SEC"
rows "$L" '| 2 | MEDIUM | leak | security | In-scope fix |'; full "an In-scope fix row of it beside a Blocking row of another one" "$SEC"
rows "$L" '| 2 | LOW | leak | security | In-scope fix |' '| 3 | HIGH | old | security | Follow-up |'; small "rows of it that nobody has to fix" "$ZF"
sed 's/| Source |/| Where |/' "$W/r1" > "$W/r2"; post "$W/r2"; look "$F50"; full "a row to fix without a source" "$SEC"
# 9
LOOP="going round (x in a, b)" written "$W/r2"; other "the rounds go round" "the last round says: going round"
LOOP="not checked (x)" written "$W/r2"; other "it is not known whether they do" "the last round says: not checked"
sed '/^Convergence/d' "$W/r1" > "$W/r2"; other "a report that says nothing about it" "the last round says nothing about a loop"
# 10
post "$W/r1"; context "ask" "it must add, and subtract"; look "$F50"; full "another requirement in the body" "the requirements are not the text that round read"
context "ask for more" "it must add"; look "$F50"; full "another title" "the requirements are not the text that round read"
context "ask" $'it must add\n\n---\n\n## Current Status\n\n**Phase**: needs-fix\n\n- run round 2\n'; look "$F50"; small "only \`## Current Status\` is new" "$ZF"
context "ask" "it must add"; printf '<!-- idd:comment type=decision date=2026-01-01 -->\n## Decision\nsubtract too\n' > "$W/dec"
post "$W/r1" "$W/dec"; look "$F50"; full "a decision after that round" "a decision was posted after that round"
post "$W/dec" "$W/r1"; look "$F50"; small "a decision before it" "$ZF"
python3 -c 'import json, sys; h = json.load(open(sys.argv[1])); del h["decisions"]; json.dump(h, open(sys.argv[1], "w"))' "$D/history.json"; shape; full "the decisions are not in history.json" "a decision was posted after that round, or it is not known"
rm "$D/requirements.sha256"; look "$F50"; full "no digest of the requirements" "the requirements are not the text that round read"; context "ask" "it must add"

# spectra-scenario: idd-verify / Small fixes add up / from which round the size is counted
fix "$F50" 60; F110="$H"; fix "$F110" 41; F151="$H"
SHAPE="Review shape: small-fix since \`$ZF\` (https://github.com/o/r/issues/7#issuecomment-1); requirements $REQ" COUNTED="3 / 3" HEAD_OF="$F50" LOOP="no loop seen" written "$W/s1"
post "$W/r1" "$W/s1"; look "$F110"; small "a second small fix: counted from the full round" "$ZF"
assert_output_grep "… fix.patch holds the first one too" "+50 50" "$D/fix.patch"
look "$F151"; full "a third one, of 41 lines: 151 in all" "151 lines changed since that round, more than 150"
SHAPE="Review shape: small-fix since \`$ZF\` (x); requirements $REQ" COUNTED="3 / 3" HEAD_OF="$F50" LOOP="no loop seen" written "$W/s2" '| 1 | MEDIUM | leak | codex, security | Blocking |'
post "$W/r1" "$W/s2"; look "$F110"; full "a row of the security reviewer in the small round" "$SEC"
HEAD_OF="$F50" written "$W/r3"; post "$W/r1" "$W/r3"; look "$F151"; small "a full round in between: counted from that one" "$F50"

# spectra-scenario: idd-verify / No cross-model seat / which seats a small-fix round has
post "$W/r1"
for how in "yes|fix-check devils-advocate|3" "no|fix-check requirements devils-advocate|3" "quota|fix-check requirements devils-advocate|4"; do
  IFS='|' read -r sent want t <<< "$how"; look "$F50" --cross-model "$sent"; assert_eq "cross-model $sent: the Claude seats" "$want" "$(scope seats)"; assert_eq "… and how many reviewers in all" "$t" "$(scope reviewers)"
  vr seats --dir "$D"; assert_eq "… \`seats\` prints them, one a line" "$want" "$(printf '%s' "$OUT" | tr '\n' ' ')"; done
FIVE="requirements logic security regression devils-advocate"
look "$F50" --full-round --cross-model quota; vr seats --dir "$D"; assert_eq "a full round: the five" "$FIVE" "$(printf '%s' "$OUT" | tr '\n' ' ')"
look "$F50"; vr history --dir "$D" --repo o/r --issues 7 --base "$Z0" --head "$F110" --cwd "$Z"; assert_file_absent "the commits are read again: the answer about the old ones is gone" "$D/scope.json"
vr seats --dir "$D"; assert_eq "a round that was not asked about: the five" "$FIVE" "$(printf '%s' "$OUT" | tr '\n' ' ')"
shape; context "ask" "something else"; assert_file_absent "… the requirements are: gone too" "$D/scope.json"; context "ask" "it must add"
shape --cross-model maybe; assert_exit "another word about the cross-model seat: usage" 64 "$RC"

# spectra-scenario: idd-verify / The person asks for a full round / what asks for a full round
config() { mkdir -p "$Z/.claude/.idd"; printf '%s\n' "$1" > "$Z/.claude/.idd/local.json"; }
echo .claude/ >> "$Z/.git/info/exclude"; config '{"github_repo": "o/r"}'; look "$F50"; small "a configuration without the field" "$ZF"
ASKS="verify_fix_rounds is set in $Z/.claude/.idd/local.json"
config '{"github_repo": "o/r", "verify_fix_rounds": "full"}'; look "$F50"; full "verify_fix_rounds: full" "$ASKS"
git -C "$Z" worktree add -q --detach "$W/linked" "$F50"; vr shape --dir "$D" --profile code --cwd "$W/linked" --cross-model yes; full "… in the main working tree, asked from a linked one" "$ASKS"
config '{"github_repo": "o/r", "verify_fix_rounds": "small"}'; shape; full "another value asks for no fewer seats" "$ASKS"
config '{'; shape; full "a configuration that does not read" "the configuration could not be read"
config '{"github_repo": "o/r", "verify_fix_rounds": "full"}'; git -C "$Z" add -f .claude; shape; full "one that git tracks" "$ASKS"
git -C "$Z" rm -q --cached -r .claude; rm -r "$Z/.claude"; shape; small "none" "$ZF"

# ── the report and the findings of such a round ────────────────────────────
echo "verify-small-fix: the report"
report() { # R / T; then rows
  local n="$1"; shift
  { printf '## Verify: #7\n\n### Engine\nmanual\n%s reviewers completed\n\n### Aggregate\n**PASS** — 0 blocking\n\n**Reviewed**: `%s..%s`\n\n### 要求覆蓋率\n1 / 1 requirements addressed\n\n' "$n" "$Z0" "$NOW"
    printf '### Findings（合併後）\n| # | Severity | Finding | Source | Action |\n|---|---|---|---|---|\n'; [ $# -eq 0 ] || printf '%s\n' "$@"; } > "$D/master.md"; }
check() { vr check --dir "$D" --report "$D/master.md" --repo o/r --cwd "$Z" --expect-base "$Z0" --expect-sha "$NOW"; }
answered() { local r; for r in "$@"; do echo "NO FINDINGS" > "$D/findings_$r.md"; done; echo "NO FINDINGS" > "$D/codex.md"; vr seat --dir "$D" --exit-code 0 --output "$D/codex.md"; }
line_after() { grep -A1 '^Round check:' "$D/master.md" | tail -1; }
# spectra-scenario: idd-verify / A small fix after a full round / what the report says of the round
new_round; NOW="$ZF"; post; look "$ZF"; answered $FIVE; report "6 / 6"; check; assert_exit "the report of a full round: posted" 0 "$RC"
assert_eq "… right after the Round check line: its shape and the requirements" "Review shape: full; requirements $REQ" "$(line_after)"
check; assert_eq "… checked again: still one such line" 1 "$(grep -c '^Review shape:' "$D/master.md")"
cp "$D/master.md" "$W/real1"; post "$W/real1"; new_round; NOW="$F50"; look "$F50"; small "the next round reads it back" "$ZF"
answered fix-check devils-advocate; report "3 / 3"; check; assert_exit "the report of a small-fix round: posted" 0 "$RC"
assert_eq "… since which commit, and where that round is" "Review shape: small-fix since \`$ZF\` (https://github.com/o/r/issues/7#issuecomment-1); requirements $REQ" "$(line_after)"
assert_grep "… and the gate calls it clean" '"status": "clean"' "$OUT"; assert_grep "… with every reviewer" '"reviewers_complete": true' "$OUT"
cp "$D/master.md" "$W/real2"; post "$W/real1" "$W/real2"; look "$F110"; small "the round after it: since the full one still" "$ZF"
for n in "6 / 6" "2 / 2"; do look "$F50"; report "$n"; check; assert_exit "$n in a small-fix round of three: not posted" 1 "$RC"; assert_grep "… and it says how many there are" "this small-fix round has 3 reviewers" "$ERR"; done
rm "$D/findings_fix-check.md"; vr sources --dir "$D"; assert_grep "a seat of the round without a report is named" "no FINDING line from fix-check\"" "$OUT"
answered fix-check devils-advocate; echo "FINDING HIGH: of no seat of this round" > "$D/findings_logic.md"; vr sources --dir "$D"; assert_grep "… and the others are not waited for" '"findings": []' "$OUT"
new_round; NOW="$ZF"; post; vr history --dir "$D" --repo o/r --issues 7 --base "$Z0" --head "$ZF" --cwd "$Z"; answered $FIVE; report "6 / 6"; check
assert_exit "a round that was not asked about its shape: posted" 0 "$RC"; assert_eq "… without such a line" 0 "$(grep -c '^Review shape:' "$D/master.md")"
post "$W/real1"; look "$F50" --cross-model quota; rm -f "$D"/findings_* "$D/codex.md"; for r in fix-check requirements devils-advocate; do echo "NO FINDINGS" > "$D/findings_$r.md"; done; vr seat --dir "$D" --skipped quota
NOW="$F50"; report "3 / 4"; printf '\n### Process Gaps\n- codex: cross-model pass incomplete — its quota is used up\n' >> "$D/master.md"; check
assert_exit "the cross-model seat is missing for its quota: posted" 0 "$RC"; assert_grep "… and nothing else is missing" '"only_quota_gap": true' "$OUT"

print_summary "verify-small-fix"
