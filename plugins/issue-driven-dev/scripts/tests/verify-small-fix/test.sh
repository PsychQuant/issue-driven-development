#!/usr/bin/env bash
# verify-small-fix suite: `verify-round.py shape`, which says whether a verify round is a full one or the small one that
# follows a small fix, when the user turned such rounds on, and what the other commands make of its answer (#578, #981).
# What the prompts of a small-fix round hold is in verify-round/prompts.sh, beside those of a full one.
# `gh` is a stand-in: it gives the comments of $COMMENTS and renders markdown with the pinned parser, line ends as breaks.
set -uo pipefail
umask 022   # a configuration that others can write does not count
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
config() { mkdir -p "$1/.claude/.idd"; printf '%s\n' "$2" > "$1/.claude/.idd/local.json"; }   # folder, content
context() { # title, body: the requirements of this round
  python3 -c 'import json, sys; json.dump({"title": sys.argv[2], "body": sys.argv[3]}, open(sys.argv[1], "w"))' "$D/issue_7.json" "$1" "$2"
  vr context --dir "$D" --issues 7; }
scope() { python3 -c 'import json, sys; v = json.load(open(sys.argv[1])).get(sys.argv[2]); print(*v if isinstance(v, list) else [v])' "$D/scope.json" "$1"; }

# ── when a round is the small one ──────────────────────────────────────────
echo "verify-small-fix: full or small"
Z="$(git_fixture_mktemp)" || exit 1; git_fixture_init "$Z"; echo .claude/ >> "$Z/.git/info/exclude"
ON='{"github_repo": "o/r", "verify_fix_rounds": "small"}'; config "$Z" "$ON"
ci() { git -C "$Z" add -A; git -C "$Z" commit -q --allow-empty -m "$1"; git -C "$Z" rev-parse HEAD; }
on() { git -C "$Z" checkout -q --detach "$1"; }
fix() { on "$1"; seq 1 "$2" | sed "s/^/$2 /" >> "$Z/fix.txt"; H=$(ci "fix: $2 lines"); }   # from a commit, so many lines; then $H is the head
echo old > "$Z/old.txt"; Z0=$(ci base); seq 1 600 > "$Z/new.txt"; ZF=$(ci "feat: new")
# a report as `check` leaves it, by default one of a full and complete round about $ZF
written() { # file [rows…]; HEAD_OF SHAPE LOOP change one thing each
  local f="$1"; shift; [ $# -gt 0 ] || set -- '| 1 | HIGH | wrong | logic | Blocking |'
  { printf '## Verify: #7\n\n### Engine\nmanual\n6 / 6 reviewers completed\nRound check: cross-model completed; severity 0 / 0 covered\n'
    printf '%s\n' "${SHAPE-Review shape: full; requirements $REQ}"
    printf '\n### Aggregate\n**FAIL** — x\n\n**Reviewed**: `%s..%s`\n\n| # | Severity | Finding | Source | Action |\n|---|---|---|---|---|\n' "$Z0" "${HEAD_OF:-$ZF}"
    printf '%s\n' "$@"; printf '\n### Rounds so far\n\nConvergence: %s\n' "${LOOP:-first round}"; } > "$f"; }
shape() { vr shape --dir "$D" --profile code --cwd "$Z" "$@"; }
look() { # the head; then arguments of shape
  local head="$1"; shift; vr history --dir "$D" --repo o/r --issues 7 --base "${BASE:-$Z0}" --head "$head" --cwd "$Z"; shape "$@"; }
small() { assert_exit "$1: the command answers" 0 "$RC"; assert_eq "… a small-fix round" "small-fix (since ${2:0:12}; seats: fix-check, requirements, devils-advocate)" "$OUT"; }
full() { assert_exit "$1: the command answers" 0 "$RC"; assert_grep "… a full round: $2" "full ($2" "$OUT"; assert_eq "… and scope.json says so" full "$(scope kind)"; }

fix "$ZF" 50; F50="$H"; new_round; post; look "$F50"; REQ="$(scope requirements)"
assert_grep_re "a digest of what was asked for" '^[0-9a-f]{64}$' "$REQ"
written "$W/r1"; post "$W/r1"
# spectra-scenario: idd-verify / A small fix after a full round / when a round is a small-fix round
look "$F50"; small "a full round, then a fix of 50 lines" "$ZF"
assert_eq "… since the head of that round" "$ZF" "$(scope since)"; assert_eq "… which its report names" "https://github.com/o/r/issues/7#issuecomment-1" "$(scope url)"
assert_eq "… fix.patch is what changed since then" "$(git -C "$Z" diff "$ZF" "$F50")" "$(cat "$D/fix.patch")"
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
SHAPE="Review shape: full, incomplete; requirements $REQ" written "$W/r2"; other "a full round that was not complete" "$NONE"
SHAPE="Review shape: full; requirements $REQ"$'\n'"Review shape: full; requirements $REQ" written "$W/r2"; other "two lines about the shape" "$NONE"
SMALL_SHAPE="Review shape: small-fix since \`$ZF\` (https://github.com/o/r/issues/7#issuecomment-1); requirements $REQ"
SHAPE="$SMALL_SHAPE" written "$W/r2"; other "the report of a small-fix round" "$NONE"
SHAPE="$SMALL_SHAPE"$'\n'"Review shape: full; requirements $REQ" written "$W/r2"; other "one of two lines says full" "$NONE"
# 5: what a later report says is never lost
GONE="a report after that round was replaced, or is not about an earlier commit of this change"
on "$Z0"; echo x > "$Z/side.txt"; SIDE=$(ci "another change")
later() { post "$W/r1" "$@"; look "$F110"; }; fix "$F50" 60; F110="$H"
SHAPE="$SMALL_SHAPE" HEAD_OF="$F50" LOOP="no loop seen" written "$W/s1"; later "$W/s1"; small "the report of the round after it, about a commit in between" "$ZF"
SHAPE="$SMALL_SHAPE" HEAD_OF="$F110" written "$W/r2" '| 1 | CRITICAL | bad | logic | Blocking |'; later "$W/r2"; full "a later report about the very head" "$GONE"
SHAPE="$SMALL_SHAPE" HEAD_OF="$SIDE" written "$W/r2"; later "$W/r2"; full "… about a commit that was amended since" "$GONE"
post "$W/r2" "$W/r1"; look "$F110"; small "… the same report, but before the full round" "$ZF"
HEAD_OF=none written "$W/r2"; later "$W/r2"; full "… that does not say what it reviewed" "$GONE"
SHAPE="$SMALL_SHAPE" HEAD_OF="$F50" written "$W/r2" '| 1 | CRITICAL | bad | logic | Blocking |'; later "$W/r2" "$W/s1"; full "… that another one about the same commit replaced" "$GONE"
HEAD_OF="$F50" written "$W/r3"; written "$W/r4" '| 1 | CRITICAL | bad | logic | Blocking |'; post "$W/r3" "$W/r4"; look "$F110"; full "a later report about an older commit counts too" "that round or a later one has a CRITICAL or P0 row"
post "$W/r1"; python3 -c 'import json, sys; p = sys.argv[1]; h = json.load(open(p)); del h["left_out"]; json.dump(h, open(p, "w"))' "$D/history.json"; shape; full "a history.json that does not name such reports" "history.json does not read"
# 6, 7
BASE="$SIDE" look "$F50"; full "another base" "the change starts at another commit than in that round"
on "$F50"; git -C "$Z" merge -q -m "merge" "$SIDE"; look "$(git -C "$Z" rev-parse HEAD)"; full "a merge since that round" "there is a merge since that round"
# 8
fix "$ZF" 150; F150="$H"; look "$F150"; small "150 changed lines" "$ZF"
fix "$ZF" 151; look "$H"; full "151" "151 lines changed since that round, more than 150"
on "$Z0"; seq 1 200 > "$Z/new.txt"; Z200=$(ci "feat: a smaller one"); HEAD_OF="$Z200" written "$W/r2"; post "$W/r2"
fix "$Z200" 100; look "$H"; small "exactly a third of the change" "$Z200"
fix "$Z200" 101; look "$H"; full "more than a third" "101 lines changed since that round, more than one in 3 of the 301 of the whole change"
post "$W/r1"; on "$F50"; mkdir -p "$Z/openspec/changes/archive/x" "$Z/sub"; seq 1 2000 > "$Z/openspec/changes/archive/x/tool.sh"; look "$(ci "chore: archive")"
full "what is below openspec/changes counts like the rest" "2050 lines changed since that round, more than 150"
on "$F50"; mkdir -p "$Z/openspec/changes/archive/x"; echo x > "$Z/openspec/changes/archive/x/a.md"; ARCHIVED=$(ci "chore: archive"); look "$ARCHIVED"; small "… and a small archived document" "$ZF"
git -C "$Z" diff "$ZF" "$ARCHIVED" | cmp -s - "$D/fix.patch"; assert_exit "… fix.patch holds every line that changed, that one too" 0 $?
mkdir -p "$Z/sub"; vr shape --dir "$D" --profile code --cwd "$Z/sub"; small "the same, asked from a folder of the repository" "$ZF"; assert_output_grep "… with all of the fix" "fix.txt" "$D/fix.patch"
# 9
on "$ZF"; look "$(ci "chore: nothing")"; full "an empty commit" "nothing changed since that round"
HIDES="the diff since that round does not show the content of every file that changed"
on "$ZF"; printf 'a\0b' > "$Z/pic"; look "$(ci "fix: a picture")"; full "a picture" "$HIDES"
on "$ZF"; printf 'a\0b' > "$Z/pic"; echo "pic diff" > "$Z/.gitattributes"; look "$(ci "fix: a picture as text")"; full "… that an attribute calls text" "$HIDES"
on "$ZF"; git -C "$Z" update-index --add --cacheinfo "160000,$SIDE,dep"; git -C "$Z" commit -q -m "fix: a submodule"; look "$(git -C "$Z" rev-parse HEAD)"; full "another commit of a submodule" "$HIDES"
git -C "$Z" reset -q --hard; on "$ZF"; printf 'version https://git-lfs.github.com/spec/v1\noid sha256:%064d\nsize 9\n' 1 > "$Z/pic"; look "$(ci "fix: a picture in git-lfs")"; full "a pointer of git-lfs" "$HIDES"
on "$ZF"; printf '%060000d\n' 1 > "$Z/long.js"; look "$(ci "fix: one long line")"; full "one line of 60,000 characters" "the diff since that round is"; assert_grep "… and the reason names the limit" "more than 50000" "$OUT"
on "$ZF"; printf 'caf\351\n' > "$Z/old-text"; look "$(ci "fix: bytes that are not UTF-8")"; small "a fix with other bytes than UTF-8" "$ZF"
# 10
rows() { written "$W/r2" "$@"; post "$W/r2"; look "$F50"; }   # the rows of the full round
L='| 1 | HIGH | wrong | logic | Blocking |'
rows '| 1 | HIGH | old | logic | Follow-up |'; full "a last report without a row to fix" "the last report has no row to fix"
HEAD_OF="$F50" SHAPE="$SMALL_SHAPE" written "$W/r2" '| 1 | LOW | odd | codex | Rejected |'; later "$W/r2"; full "… also when that is the small round" "the last report has no row to fix"
rows '| 1 | LOW | odd | agents:logic+devils-advocate | In-scope fix |'; small "a LOW row to fix" "$ZF"
rows "$L" '| 2 | CRITICAL | bad | logic | Rejected |'; full "a CRITICAL row" "that round or a later one has a CRITICAL or P0 row"
rows '| 1 | P0 | bad | codex | Blocking |'; full "a P0 row" "that round or a later one has a CRITICAL or P0 row"
SEC="that round or a later one has a row above LOW from the security reviewer, or one whose source is not only names of reviewers"
rows '| 1 | MEDIUM | leak | agents:logic+security | Blocking |'; full "a Blocking row of the security reviewer" "$SEC"
for action in "In-scope fix" "Follow-up" "Rejected" "Needs decision"; do rows "$L" "| 2 | MEDIUM | leak | security | $action |"; full "$action: a row of it beside a Blocking row of another one" "$SEC"; done
rows "$L" '| 2 | LOW | leak | security | In-scope fix |' '| 3 | INFO | old | security | Rejected |'; small "rows of it that are LOW or INFO" "$ZF"
for source in "-" "" "agents:all" "logic, somebody"; do rows "| 1 | HIGH | wrong | $source | Blocking |"; full "the source [$source]" "$SEC"; done
rows '| 1 | HIGH | wrong | Codex + agents:requirements+regression+devils-advocate+fix-check | Blocking |'; small "the other seats by name" "$ZF"
sed 's/| Source |/| Where |/' "$W/r1" > "$W/r2"; post "$W/r2"; look "$F50"; full "a table without that column" "$SEC"
# 11
LOOP="going round (x in a, b)" written "$W/r2"; other "the rounds go round" "the last round says: going round"
LOOP="not checked (x)" written "$W/r2"; other "it is not known whether they do" "the last round says: not checked"
sed '/^Convergence/d' "$W/r1" > "$W/r2"; other "a report that says nothing about it" "the last round says nothing about a loop"
# 12
ASKED="the requirements and the decisions are not those of that round"
post "$W/r1"; context "ask" "it must add, and subtract"; look "$F50"; full "another requirement in the body" "$ASKED"
context "ask for more" "it must add"; look "$F50"; full "another title" "$ASKED"
context "ask" $'it must add\n\n---\n\n## Current Status\n\n**Phase**: needs-fix\n\n- run round 2\n'; look "$F50"; small "only \`## Current Status\` is new" "$ZF"
context "ask" "it must add"; printf '<!-- idd:comment type=decision date=2026-01-01 -->\n## Decision\nsubtract too\n' > "$W/dec"
post "$W/r1" "$W/dec"; look "$F50"; full "a decision after that round" "$ASKED"; post "$W/dec" "$W/r1"; look "$F50"; full "one before its report that the round did not read" "$ASKED"
WITH="$(scope requirements)"; refute_grep "… it changes the digest" "$REQ" "$WITH"; SHAPE="Review shape: full; requirements $WITH" written "$W/r2"
post "$W/dec" "$W/r2"; look "$F50"; small "a decision the round read" "$ZF"
sed 's/subtract too/divide too/' "$W/dec" > "$W/dec2"; post "$W/dec2" "$W/r2"; look "$F50"; full "… and that was edited since" "$ASKED"
post "$W/r1"; look "$F50"; python3 -c 'import json, sys; p = sys.argv[1]; h = json.load(open(p)); del h["decisions"]; json.dump(h, open(p, "w"))' "$D/history.json"; shape; full "the decisions are not in history.json" "$ASKED"
look "$F50"; printf '\351\n' > "$D/requirements.sha256"; shape; full "a digest that does not read" "$ASKED"
rm "$D/requirements.sha256"; shape; full "no digest" "$ASKED"; context "ask" "it must add"

# spectra-scenario: idd-verify / Small fixes add up / from which round the size is counted
fix "$F110" 41; F151="$H"
later "$W/s1"; small "a second small fix: counted from the full round" "$ZF"
assert_output_grep "… fix.patch holds the first one too" "+50 50" "$D/fix.patch"
look "$F151"; full "a third one, of 41 lines: 151 in all" "151 lines changed since that round, more than 150"
SHAPE="$SMALL_SHAPE" HEAD_OF="$F50" LOOP="no loop seen" written "$W/s2" '| 1 | MEDIUM | leak | codex, security | Blocking |'; later "$W/s2"; full "a row of the security reviewer in the small round" "$SEC"
HEAD_OF="$F50" written "$W/r3"; post "$W/r1" "$W/r3"; look "$F151"; small "a full round in between: counted from that one" "$F50"

# spectra-scenario: idd-verify / No cross-model seat / which seats a small-fix round has
post "$W/r1"; SEVERAL="fix-check requirements devils-advocate "; FIVE="requirements logic security regression devils-advocate"
named() { vr seats --dir "$D"; assert_eq "$1" "$2" "$(printf '%s\n' "$OUT" | tr '\n' ' ')"; }
look "$F50"; named "a small-fix round: three Claude seats, one a line" "$SEVERAL"
look "$F50" --full-round; named "a full round: the five" "$FIVE "
look "$F50"; vr history --dir "$D" --repo o/r --issues 7 --base "$Z0" --head "$F110" --cwd "$Z"; assert_file_absent "the commits are read again: the answer about the old ones is gone" "$D/scope.json"
named "a round that was not asked about: the five" "$FIVE "
shape; context "ask" "something else"; assert_file_absent "… the requirements are: gone too" "$D/scope.json"; context "ask" "it must add"
look "$F50"; echo "FINDING HIGH: x" > "$W/said"; vr save --dir "$D" --role security --file "$W/said"; assert_exit "a report of a seat the round does not have is not saved" 64 "$RC"
assert_grep "… and the reason says which seats it has" "security is no seat of this round, which has fix-check, requirements, devils-advocate" "$ERR"; assert_file_absent "… nothing is written" "$D/findings_security.md"
vr save --dir "$D" --role fix-check --file "$W/said"; vr save --dir "$D" --role requirements --file "$W/said"; look "$F50" --full-round
assert_file_absent "the round becomes a full one: the report of fix-check is out of the way" "$D/findings_fix-check.md"; assert_eq "… but not deleted" 1 "$(grep -l "FINDING HIGH: x" "$D"/earlier_fix-check_*.md | wc -l | tr -d ' ')"
assert_file_exists "… that of a seat of both stays" "$D/findings_requirements.md"

# spectra-scenario: idd-verify / Nobody turned small-fix rounds on / what turns small-fix rounds on
OFF="full (small-fix rounds are off"
off() { assert_exit "$1: the command answers" 0 "$RC"; assert_grep "… small-fix rounds are off${2:+: $2}" "$OFF${2:+: $2}" "$OUT"; assert_file_absent "… and the round is as every round before" "$D/scope.json"; named "… with the five seats" "$FIVE "; }
set_to() { config "$Z" "$1"; shape; }
look "$F50"; rm -r "$Z/.claude"; shape; off "no configuration" 'turn them on with "verify_fix_rounds": "small"'
set_to '{"github_repo": "o/r"}'; off "a configuration without the field"
set_to '{"verify_fix_rounds": "full"}'; off "the value full"
set_to '{"verify_fix_rounds": true}'; off "another value"
set_to '{'; off "a configuration that does not read"
set_to '{"github_repo": "o/r"}'; echo "$ON" > "$Z/.claude/issue-driven-dev.local.json"; shape; off "the field in the file of the old name"; rm "$Z/.claude/issue-driven-dev.local.json"
set_to "$ON"; git -C "$Z" add -f .claude; shape; off "a file git tracks, which the reviewed commit can bring" "$Z/.claude/.idd/local.json does not count: it is tracked by git"; git -C "$Z" rm -q --cached -r .claude
chmod g+w "$Z/.claude/.idd/local.json"; shape; off "a file others can write" "$Z/.claude/.idd/local.json does not count: "; chmod g-w "$Z/.claude/.idd/local.json"
shape; small "the value small, in the user's own untracked file" "$ZF"
git -C "$Z" worktree add -q --detach "$W/linked" "$F50"; vr shape --dir "$D" --profile code --cwd "$W/linked"; small "… of the main working tree, asked from a linked one" "$ZF"
set_to '{"github_repo": "o/r"}'; config "$W/linked" "$ON"; vr shape --dir "$D" --profile code --cwd "$W/linked"; off "only the linked working tree has it"
mkdir "$W/outer"; config "$W/outer" "$ON"; git clone -q "$Z" "$W/outer/clone" 2>/dev/null; vr shape --dir "$D" --profile code --cwd "$W/outer/clone"; off "only a folder around the repository has it"
config "$Z" "$ON"

# ── the report and the findings of such a round ────────────────────────────
echo "verify-small-fix: the report"
report() { # R / T; then rows
  local n="$1"; shift
  { printf '## Verify: #7\n\n### Engine\nmanual\n%s reviewers completed\n\n### Aggregate\n**%s blocking\n\n**Reviewed**: `%s..%s`\n\n### 要求覆蓋率\n1 / 1 requirements addressed\n\n' "$n" "${VERDICT:-PASS** — 0}" "$Z0" "$NOW"
    printf '### Findings（合併後）\n| # | Severity | Finding | Source | Action |\n|---|---|---|---|---|\n'; [ $# -eq 0 ] || printf '%s\n' "$@"; } > "$D/master.md"; }
check() { vr check --dir "$D" --report "$D/master.md" --repo o/r --cwd "$Z" --expect-base "$Z0" --expect-sha "$NOW" "$@"; }
claude() { local r; for r in "$@"; do echo "NO FINDINGS" > "$D/findings_$r.md"; done; }
answered() { claude "$@"; echo "NO FINDINGS" > "$D/codex.md"; vr seat --dir "$D" --exit-code 0 --output "$D/codex.md"; }
line_after() { grep -A1 '^Round check:' "$D/master.md" | tail -1; }
says() { assert_eq "$1" "Review shape: $2; requirements $REQ" "$(line_after)"; }
# spectra-scenario: idd-verify / A small fix after a full round / what the report says of the round
echo '{"1": {"at": "new.txt:1", "kind": "wrong"}}' > "$W/places"
new_round; NOW="$ZF"; post; look "$ZF"; answered $FIVE; VERDICT="FAIL** — 1" report "6 / 6" "$L"; check --places "$W/places"; assert_exit "the report of a full round: posted" 0 "$RC"
says "… right after the Round check line: its shape and what was asked for" full
check --places "$W/places"; assert_eq "… checked again: still one such line" 1 "$(grep -c '^Review shape:' "$D/master.md")"
cp "$D/master.md" "$W/real1"
# a full round that no later round is counted from
NO="full, incomplete"
printf '## security review (coordinator self-review — process gap)\n\nNO FINDINGS\n' > "$D/findings_security.md"; report "6 / 6"; check; says "the coordinator wrote the report of a seat" "$NO"
echo "all is well" > "$D/findings_security.md"; report "6 / 6"; check; says "a report without a FINDING line" "$NO"
rm "$D/findings_security.md"; report "6 / 6"; check; says "a seat without a report" "$NO"; claude security
for n in "1 / 1" "5 / 6" "5 / 5"; do report "$n"; check; says "the report says $n" "$NO"; done
vr seat --dir "$D" --exit-code 1 --output "$D/codex.md"; report "6 / 6"; check; says "the cross-model seat failed, and the report says 6 / 6" "$NO"
rm "$D/codex.md"; vr seat --dir "$D" --skipped quota; report "5 / 6"; check; says "the cross-model seat is missing for its quota" "$NO"
vr seat --dir "$D" --skipped cloud; report "5 / 5"; check; says "a cloud session, where that seat is not counted" full
GH_DOWN=1 check; assert_exit "… GitHub does not render the report" 3 "$RC"; says "… the line is the same" full
look "$ZF" --profile prose; report "5 / 5"; check; says "another profile" "$NO"
# the round after it
post "$W/real1"; new_round; NOW="$F50"; look "$F50"; small "the next round reads it back" "$ZF"
answered $SEVERAL; report "4 / 4" '| 1 | LOW | odd | fix-check | In-scope fix |'; check; assert_exit "the report of a small-fix round: posted" 0 "$RC"
says "… since which commit, and where that round is" "small-fix since \`$ZF\` (https://github.com/o/r/issues/7#issuecomment-1)"
assert_grep "… with every reviewer" '"reviewers_complete": true' "$OUT"
cp "$D/master.md" "$W/real2"; post "$W/real1" "$W/real2"; look "$F110"; small "the round after it: since the full one still" "$ZF"
# spectra-scenario: idd-verify / No cross-model seat / which seats a small-fix round has
post "$W/real1"; look "$F50"   # how many reviewers it counts: four, or three without the cross-model seat
for n in "6 / 6" "3 / 3"; do report "$n"; check; assert_exit "$n in a small-fix round of four: not posted" 1 "$RC"; assert_grep "… and it says how many there are" "this small-fix round has 4 reviewers" "$ERR"; done
vr seat --dir "$D" --skipped cloud; report "4 / 4"; check; assert_exit "4 / 4 in a cloud session: not posted" 1 "$RC"; assert_grep "… which has three" "this small-fix round has 3 reviewers" "$ERR"
report "3 / 3"; check; assert_exit "… 3 / 3 is" 0 "$RC"; assert_grep "… and the gate calls it clean" '"status": "clean"' "$OUT"
rm "$D/seat-codex.jsonl"; check; assert_exit "nobody recorded that the cross-model seat was not sent: not posted" 1 "$RC"; assert_grep "… and the reason says how" "seat --skipped" "$ERR"
rm "$D/findings_fix-check.md"; vr sources --dir "$D"; assert_grep "a seat of the round without a report is named" "no FINDING line from fix-check\"" "$OUT"
claude fix-check; rm -f "$D/codex.md"; vr seat --dir "$D" --skipped quota
report "3 / 4"; printf '\n### Process Gaps\n- codex: cross-model pass incomplete — its quota is used up\n' >> "$D/master.md"; check
assert_exit "the cross-model seat is missing for its quota: posted" 0 "$RC"; assert_grep "… and nothing else is missing" '"only_quota_gap": true' "$OUT"
# a round nobody asked about, and one of a user who did not turn small-fix rounds on
new_round; NOW="$ZF"; post; vr history --dir "$D" --repo o/r --issues 7 --base "$Z0" --head "$ZF" --cwd "$Z"; answered $FIVE; report "6 / 6"; check
assert_exit "a round that was not asked about its shape: posted" 0 "$RC"; assert_eq "… without such a line" 0 "$(grep -c '^Review shape:' "$D/master.md")"
config "$Z" '{}'; shape; report "6 / 6"; check; assert_exit "small-fix rounds are off: posted" 0 "$RC"; assert_eq "… without such a line too" 0 "$(grep -c '^Review shape:' "$D/master.md")"

print_summary "verify-small-fix"
