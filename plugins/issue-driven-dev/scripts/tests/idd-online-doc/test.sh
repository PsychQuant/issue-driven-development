#!/usr/bin/env bash
# test.sh — docs/idd-online/SKILL.md, the cloud version of /idd-all (#752)
# spec-example: idd-online / when the texts are shown first
# spec-example: idd-online / what the mechanical privacy line prints
# spec-example: idd-online / which open pull requests belong to the issue
# spec-example: idd-online / what the fix loop answers for a round
# spec-example: idd-online / which reviewers lines pass the gate
# spec-example: idd-online / the spectra link makes the preflight ready
# spec-example: idd-online / how the gate reads a report with a seat that gave nothing
# spec-example: idd-online / which reports the read-back gives the gate
# spec-example: idd-online / what the attachment lines print
# spec-example: idd-online / how the gate reads a report that proposes corrections
# spec-example: idd-online / when the pull request may say ready to merge
# spec-example: idd-online / what the comparison of the two copies prints
# spec-example: idd-online / which report lines the gate cannot read past
# spec-example: idd-online / what the check of the two checkouts prints
# spec-example: idd-online / what git shows after spxa wrote its own directory
# spec-example: idd-online / what the blind reviewer's issue file holds
# spec-example: idd-online / what the run does in a round that holds a security vulnerability
# spec-example: idd-online / what the run does when the issue carries reports and the remote has no branch
# spec-example: idd-online / what the check of the directory of git prints
# spec-example: idd-online / where the plugin's checkout must stand
# spec-example: idd-online / which compiled files a script of the plugin loads
# spec-example: idd-online / what the line for the attachment directory prints
# spec-example: idd-online / whether the plugin's checkout moved since the run started
# spec-example: idd-online / what the line that adds the attachment directory prints
# spec-example: idd-online / what the line for the plugin's checkout prints after a spectra command
# spec-example: idd-online / how a script of the plugin is started
# spec-example: idd-online / what the line that records the freeze prints
# spec-example: idd-online / what the line that asks git for its options prints
# spec-example: idd-online / what the line for the account of the session prints
#
# Nothing loads this file: people save it as their own skill. What it copies from the plugin (the branch name, the pull
# request text, the paths and the Diagnosis sections) can therefore drift without anyone seeing it. This suite takes the
# privacy line, the pull request query, the branch name, the fix-loop commands (read-back, decision, ready to merge), the check of the two checkouts, the attachment command, the command that makes the issue files, the comparison of the two copies, the spectra link and the line that hides spxa's own directory out of the file and runs them, and compares what is copied with the place it was copied from.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
PLUGIN="$HERE/../../.."
DOC="$PLUGIN/../../docs/idd-online/SKILL.md"
ALL="$PLUGIN/skills/idd-all/SKILL.md"
W=$(git_fixture_mktemp) || exit 1

# ── the seven conditions, pinned by number and first words ──
sed -n '/^\*\*先看清單\*\*/,/^其他要停或不做的/p' "$DOC" | grep -E '^[0-9]+\. ' | cat > "$W/list"
assert_eq "the list says it is closed at seven" "1" "$(grep -c '這是封閉列舉，只有這七項' "$DOC")"
assert_eq "it has seven rows" "7" "$(grep -c . "$W/list")"
n=0
while IFS= read -r words; do
  n=$((n + 1))
  assert_eq "row $n is about: $words" "$n" "$(grep -F -- "$words" "$W/list" | head -1 | cut -d. -f1)"
done <<'ROWS'
使用者說過要先看
隱私檢查有疑慮
不是 OWNER、MEMBER、COLLABORATOR，或讀不到
而要宣告 `no behaviour change`
範圍動到 `.github/`
`pr-check` 回 `ask`
執行環境自己的規則
ROWS
assert_eq "every row says which steps it holds back" "7" "$(grep -cE '擋' "$W/list")"
names_list() { grep -F -- "$2" "$DOC" | grep -c '先看清單' | sed "s/^1$/yes/"; }   # label, the words that mark the paragraph
for place in '**貼出（A，預設不停）**' '**貼出與開 PR（B，預設不停）**' '停下時還有 Blocking，或 gate 讀不出來' '6. CI gate（Phase 4.5）'; do
  assert_eq "this paragraph names the list: $place" "yes" "$(names_list x "$place")"
done
# the push sends one branch and no tag, and the commits are read one by one
assert_eq "one push of the branch, by the frozen commit, without tags" "1" "$(grep -cF 'push --no-follow-tags --recurse-submodules=no origin "$FROZEN_SHA:refs/heads/$BRANCH"' "$DOC")"
log=$(grep -oF 'git -C "$CWD" log -p -m --format=%B "origin/$DEFAULT..HEAD"' "$DOC" | head -1)
assert_true "the command that reads the commits was found" '[ -n "$log" ]'
(
  CWD="$W/repo"; DEFAULT=main; g() { git -C "$CWD" "$@"; }
  git_fixture_init "$CWD" -b main && g commit -q --allow-empty -m base && g update-ref refs/remotes/origin/main HEAD
  echo added-then-removed > "$CWD/a"; g add a; g commit -q -m one; g rm -q a; g commit -q -m two
  g checkout -q -b side HEAD~1; echo x > "$CWD/s"; g add s; g commit -q -m side; g checkout -q main
  g merge -q --no-ff --no-commit side > /dev/null 2>&1; echo only-in-the-merge > "$CWD/m"; g add m; g commit -q -m merge
  printf 'a\000b' > "$CWD/bin"; g add bin; g commit -q -m binary
  eval "$log" > "$W/log"
)
assert_output_grep "it shows what a later commit removed" '+added-then-removed' "$W/log"
assert_output_grep "it shows what only a merge commit added" '+only-in-the-merge' "$W/log"
assert_output_grep "it names a binary file, which the text says to open" 'Binary files /dev/null and b/bin differ' "$W/log"

# ── the mechanical privacy line ──
line=$(grep -m1 -F "grep -nE '/(Users|home)/" "$DOC"); pat=${line#grep -nE \'}; pat=${pat%\' <檔>}
assert_true "the privacy line was found and holds a pattern" '[ -n "$pat" ] && [ "$pat" != "$line" ]'
says() { printf '%s\n' "$1" > "$W/text"; if grep -qE "$pat" "$W/text"; then echo hit; else echo none; fi; }
A=ghp_; B=sk-
assert_eq "a home path" hit "$(says 'see /Users/someone/notes.md')"
assert_eq "a Linux home path" hit "$(says 'in /home/someone/x')"
assert_eq "a temporary folder" hit "$(says 'log in /tmp/run.log')"
assert_eq "a GitHub token" hit "$(says "${A}abcdef123456")"
assert_eq "an API key" hit "$(says "${B}ant-api03-abcdef")"
assert_eq "a bearer value" hit "$(says 'Authorization: Bearer abc123')"
assert_eq "a URL with a password" hit "$(says 'https://user:secret@host.example/x')"
assert_eq "an email address" hit "$(says 'write to someone@example.org')"
assert_eq "a placeholder path" none "$(says 'the path /Users/<name>/ is not allowed')"
assert_eq "a repository path and an issue" none "$(says 'scripts/verify-gate.py in PsychQuant/issue-driven-development, Refs #752')"
assert_eq "an ordinary URL" none "$(says 'https://github.com/o/r/issues/1#issuecomment-2')"

# ── the look for an open pull request of this issue ──
cmd=$(grep -m1 -F 'pulls?state=open&per_page=100" --jq "' "$DOC" | sed 's/^ *//')
assert_true "the command was found" '[ -n "$cmd" ]'
mkdir "$W/bin"
cat > "$W/pulls.json" <<'JSON'
[{"number":1,"title":"SECRET","body":"Refs #42\n\ntext","head":{"ref":"x"}},
 {"number":2,"title":"t","body":"Refs #421","head":{"ref":"x"}},
 {"number":3,"title":"t","body":null,"head":{"ref":"idd/42-name"}},
 {"number":4,"title":"t","body":null,"head":{"ref":"idd/421-name"}}]
JSON
gh() { jq -r "${!#}" "$W/pulls.json"; }   # the last argument is the filter
got=$(N=42; GITHUB_REPO=o/r; eval "$cmd")
assert_eq "it prints the numbers of the pull requests of #42, and no text of any" "1 3" "$(printf '%s' "$got" | tr '\n' ' ' | sed 's/ $//')"

# ── what is copied ──
branch() { # file → the branch name slug its own lines make of a title that ends in a cut dash
  local code; code=$(awk '/SLUG=\$\(echo "\$TITLE"/{f=1} f{print} f&&/\)$/{exit}' "$1" | sed 's/^ *//')
  (TITLE='feat: a title whos fortieth character is -- a dash and more'; eval "$code"; printf '%s' "$SLUG")
}
assert_eq "idd-all cuts the dash left at the fortieth character" "feat-a-title-whos-fortieth-character-is" "$(branch "$ALL")"
assert_eq "the branch name is made as idd-all makes it" "$(branch "$ALL")" "$(branch "$DOC")"
for l in '- [x] No auto-close trailer: /idd-close runs after the merge' '🤖 Generated by /idd-all. **Do NOT add a GitHub close trailer**' \
         '/idd-all will not merge this PR; a person decides.' '✓ idd-all complete (PR mode, cloud session)' \
         'Verify gate clean — ready to merge → after merge, run /idd-close from a local session to finalize this issue. This run was made in a Claude Code cloud session: it never merges or closes, and its verify is Claude-only (the Codex leg did not run).' \
         'Cloud: this run never merges or closes; verify was Claude-only (the Codex leg did not run)'; do
  assert_true "idd-all still has the copied line: ${l:0:50}" 'grep -qF -- "$l" "$ALL"'
  assert_true "and this file has it" 'grep -qF -- "$l" "$DOC"'
done
for h in Type 'Root Cause / Analysis' Premise 'Existing work' Impact Strategy 'Conflict Class' Complexity Risks Residue; do
  assert_true "the Diagnosis section ### $h is in idd-diagnose and named here" \
    'grep -qF "### $h" "$PLUGIN/skills/idd-diagnose/SKILL.md" && grep -qF "### $h" "$DOC"'
done
missing=$(grep -oE '(skills|scripts|references|rules)/[A-Za-z0-9_./-]+\.(md|py|sh|txt)' "$DOC" | sort -u | while IFS= read -r f; do [ -e "$PLUGIN/$f" ] || echo "$f"; done)
assert_eq "every plugin file it names exists" "" "$missing"

# ── the fix loop (#776): the file's own commands, run on reports the real gate reads ──
read_cmd=$(grep -m1 -F 'gh api -H "Accept: application/vnd.github.full+json" repos/$GITHUB_REPO/issues/comments/$REPORT_ID --jq' "$DOC" | sed 's/^ *//')
decide_cmd=$(awk '/^python3 -I - "\$CLAUDE_PLUGIN_ROOT\/scripts" /{f=1} f{print} f&&/^PY$/{exit}' "$DOC")
ready_cmd=$(grep -m1 -F "python3 -I -c 'import json, os, sys; g = json.load(open(sys.argv[1]))" "$DOC" | sed 's/^ *//')
assert_true "the command that reads the report back was found" '[ -n "$read_cmd" ]'
assert_true "the command that asks whether to fix or stop was found" '[ -n "$decide_cmd" ]'
assert_true "the command that says whether the pull request may say ready to merge was found" '[ -n "$ready_cmd" ]'
assert_grep "it asks the plugin's own stop rule, not a copy" 'stopmode.decide(' "$decide_cmd"
assert_grep "the stop mode is the one that fixes every row" '"exhaustive-all"' "$decide_cmd"
assert_grep "the command runs the plugin's gate itself, on the frozen commit and the start of the reviewed range" '"--expect-sha", sha, "--expect-base", base' "$decide_cmd"
assert_eq "the gate has no line of its own in the file, so no round can skip it" "0" "$(grep -cF 'verify-gate.py" --html-file' "$DOC")"
S1=1111111111111111111111111111111111111111; S2=2222222222222222222222222222222222222222; B0=0000000000000000000000000000000000000000
ENGINE='manual fan-out'; NOTE=''; EXTRA=''
# the section every report of the cloud version carries: the plugin's own words for a verify in a cloud session (#416)
cloud='<h3 dir="auto">Process Gaps</h3>
<ul dir="auto">
<li>codex: Codex leg not run — cloud session (degraded: Claude-only)</li>
</ul>
'
report() { # reviewers-done reviewers-total "VERDICT — counts" coverage reviewed-sha [SEVERITY|Action]... → $W/r.html
  local done_=$1 total=$2 verdict=$3 cover=$4 sha=$5 n=0 row; shift 5   # NOTE: a paragraph under Engine; EXTRA: html after Scope Check
  {
    printf '<h2 dir="auto">Verify: #1</h2>\n<h3 dir="auto">Engine</h3>\n<p dir="auto">%s<br>\n%s / %s reviewers completed</p>\n' "$ENGINE" "$done_" "$total"
    [ -z "$NOTE" ] || printf '<p dir="auto">%s</p>\n' "$NOTE"
    printf '<h3 dir="auto">Aggregate</h3>\n<p dir="auto"><strong>%s</strong> — %s</p>\n' "${verdict%% — *}" "${verdict#* — }"
    printf '<p dir="auto"><strong>Reviewed</strong>: <code class="notranslate">%s..%s</code></p>\n' "$B0" "$sha"
    printf '<h3 dir="auto">要求覆蓋率</h3>\n<p dir="auto">%s requirements addressed</p>\n<h3 dir="auto">Findings（合併後）</h3>\n' "$cover"
    printf '<markdown-accessiblity-table><table role="table">\n<thead>\n<tr>\n<th>#</th>\n<th>Severity</th>\n<th>Finding</th>\n<th>Source</th>\n<th>Action</th>\n</tr>\n</thead>\n'
    [ $# -eq 0 ] || printf '<tbody>\n'
    for row in "$@"; do
      n=$((n + 1)); printf '<tr>\n<td>%s</td>\n<td>%s</td>\n<td>finding %s</td>\n<td>logic</td>\n<td>%s</td>\n</tr>\n' "$n" "${row%%|*}" "$n" "${row#*|}"
    done
    [ $# -eq 0 ] || printf '</tbody>\n'
    printf '</table></markdown-accessiblity-table>\n<h3 dir="auto">Scope Check</h3>\n<p dir="auto">in scope</p>\n%s' "$EXTRA"
  } > "$W/r.html"
}
ask() { # run-dir frozen-sha report-id [max-rounds] → "<gate status> <decision> <Blocking left>", or "exit <code>"; the report is $W/r.html
  # SCOPE=blocking: the user's narrower scope. ROOT: another plugin root. NOFILE=1: the read-back line was never run for this report.
  ( export CLAUDE_PLUGIN_ROOT="${ROOT:-$PLUGIN}"; RUN_DIR="$W/$1"; FROZEN_SHA=$2; REPORT_ID=$3; BASE_SHA=${BASE:-$B0}; MAX_ROUNDS=${4:-}; FIX_SCOPE=${SCOPE:-}
    mkdir -p "$RUN_DIR"; [ -n "${NOFILE:-}" ] || cp "$W/r.html" "$RUN_DIR/r-$REPORT_ID.html"
    eval "$decide_cmd" > "$RUN_DIR/answer.json" 2> "$RUN_DIR/answer.err"; code=$?
    [ "$code" -eq 0 ] || { echo "exit $code"; exit 0; }
    status=$(jq -r --arg id "$REPORT_ID" 'select(.report_id == $id) | .status' "$RUN_DIR/gate.json" 2> /dev/null)
    printf '%s %s\n' "${status:-none}" "$(jq -r '[.decision, (.blocking_left | tostring)] | join(" ")' "$RUN_DIR/answer.json")" )
}
report 6 6 'PASS — 0 blocking, 1 in-scope fix, 0 follow-up' '1 / 1' "$S1" 'LOW|In-scope fix'
assert_eq "a LOW In-scope fix row is fixed, though the gate calls the report clean" "clean fix 0" "$(ask a "$S1" 101)"
assert_eq "the answer carries the round and how many rows are left to fix" "1 1" "$(jq -r '[.round, .to_fix_left] | join(" ")' "$W/a/answer.json")"
assert_eq "round 1 has no count of a round before, and the answer names the commit it is about" "null $S1" "$(jq -r '[(.to_fix_prev | tostring), .sha] | join(" ")' "$W/a/answer.json")"
printf '<p dir="auto">another text by now</p>\n' > "$W/r.html"
assert_eq "the same report asked again gets the answer it got, whatever the file holds by then" "clean fix 0" "$(ask a "$S1" 101)"
assert_eq "and asking again recorded no round" "1" "$(jq '.rounds | length' "$W/a/state.json")"
report 6 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S2"
assert_eq "a round with no row to fix stops, with nothing blocking a pull request" "clean stop 0" "$(ask a "$S2" 102)"
assert_eq "the record holds one round per report" "2" "$(jq '.rounds | length' "$W/a/state.json")"
assert_eq "round 2 carries the count of round 1 beside its own" "0 1" "$(jq -r '[.to_fix_left, .to_fix_prev] | join(" ")' "$W/a/answer.json")"
assert_eq "a judged report asked again for another commit is refused: the report id was not moved on" "exit 64" "$(ask a "$S2" 101)"
assert_eq "and that refusal recorded nothing" "2" "$(jq '.rounds | length' "$W/a/state.json")"
# a recorded answer that names no commit (a record of an older form of the command) is given out for no commit
report 6 6 'PASS — 0 blocking, 1 in-scope fix, 0 follow-up' '1 / 1' "$S1" 'LOW|In-scope fix'; ask nosha "$S1" 111 > /dev/null
jq 'del(.answers["111"].sha)' "$W/nosha/state.json" > "$W/nosha/state.new" && mv "$W/nosha/state.new" "$W/nosha/state.json"
assert_eq "a recorded answer that names no commit is refused, for the commit it was made for as for any other" "exit 64 exit 64" "$(ask nosha "$S1" 111) $(ask nosha "$S2" 111)"
report 6 6 'FAIL — 0 blocking, 1 in-scope fix, 1 follow-up' '1 / 1' "$S1" 'MEDIUM|In-scope fix' 'HIGH|Follow-up'
assert_eq "an In-scope fix row above LOW is fixed, and a Follow-up row is not counted" "not_clean fix 0" "$(ask b "$S1" 201)"
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up' '1 / 2' "$S1" 'HIGH|Blocking'
assert_eq "an incomplete coverage line counts as one more Blocking" "not_clean fix 2" "$(ask c "$S1" 301)"
assert_eq "the rows left to fix are the rows of the table: the coverage gap is not counted a second time" "1" "$(jq -r '.to_fix_left' "$W/c/answer.json")"
report 6 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up, 1 rejected' '1 / 1' "$S1" 'HIGH|Rejected'
assert_eq "a Rejected row stops the loop: a person decides" "clean stop 0" "$(ask d "$S1" 401)"
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up, 1 rejected' '1 / 1' "$S1" 'HIGH|Blocking' 'HIGH|Rejected'
assert_eq "a stop can leave a Blocking row, which is the stop without a pull request" "not_clean stop 1" "$(ask e "$S1" 501)"
report 6 6 'FAIL — 0 blocking, 2 in-scope fix, 0 follow-up, 1 rejected' '1 / 1' "$S1" 'MEDIUM|In-scope fix' 'LOW|In-scope fix' 'LOW|Rejected'
assert_eq "a Rejected row stops the loop with the rows to fix beside it unfixed" "not_clean stop 0" "$(ask e2 "$S1" 502)"
assert_eq "and the answer says how many rows were left to fix" "2" "$(jq -r '.to_fix_left' "$W/e2/answer.json")"
report 6 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1"
assert_eq "a report of another commit than the frozen one is not readable, and stops" "unparseable stop null" "$(ask f "$S2" 601)"
assert_eq "a report whose range starts at another commit than the base is not readable either" "unparseable stop null" "$(BASE=$S2 ask f2 "$S1" 602)"
printf '<p dir="auto">not a report</p>\n' > "$W/r.html"
assert_eq "a comment the gate cannot read stops, with the Blocking count unknown" "unparseable stop null" "$(ask g "$S1" 701)"
# a gate that prints nothing: a plugin root whose gate is silent, with the real stop rule beside it
mkdir -p "$W/silent/scripts/lib"; cp "$PLUGIN/scripts/lib/stopmode.py" "$W/silent/scripts/lib/"; printf 'import sys\nsys.exit(0)\n' > "$W/silent/scripts/verify-gate.py"
report 6 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1"
assert_eq "no output of the gate stops, with the Blocking count unknown" "unparseable stop null" "$(ROOT="$W/silent" ask g2 "$S1" 702)"
assert_output_grep "and the reason says the gate printed nothing" 'printed no JSON line' "$W/g2/answer.json"
# whether a report is to be posted again: only when the gate could not read it for the way it is written
assert_eq "a report the gate reads is not posted again" "false" "$(jq -r '.repost' "$W/b/answer.json")"
assert_eq "a comment the gate cannot read for the way it is written is to be posted again" "true" "$(jq -r '.repost' "$W/g/answer.json")"
assert_eq "a report of another commit than the frozen one is to be posted again" "true" "$(jq -r '.repost' "$W/f/answer.json")"
assert_eq "a gate that printed nothing is no reason to post the report again" "false" "$(jq -r '.repost' "$W/g2/answer.json")"
n=0
for why in 'internal error: KeyError: x' 'cannot read /somewhere/r.html: FileNotFoundError' 'the report HTML could not be read: bad markup'; do
  n=$((n + 1)); mkdir -p "$W/own$n/scripts/lib"; cp "$PLUGIN/scripts/lib/stopmode.py" "$W/own$n/scripts/lib/"
  printf 'import json
print(json.dumps({"status": "unparseable", "reason": "%s"}))
' "$why" > "$W/own$n/scripts/verify-gate.py"
  assert_eq "a gate that fails by itself (${why%%:*}) stops, and the report is not posted again" "unparseable stop null false" "$(ROOT="$W/own$n" ask "own$n" "$S1" 705) $(jq -r '.repost' "$W/own$n/answer.json")"
done
# a stop rule that answers in a shape the command does not know
mkdir -p "$W/odd/scripts/lib"; printf 'import sys\nsys.exit(0)\n' > "$W/odd/scripts/verify-gate.py"
printf 'def decide(st):\n    return "fix"\ndef blocking(r):\n    return 0\ndef fix_key(st):\n    return {}\n' > "$W/odd/scripts/lib/stopmode.py"
assert_eq "an answer of the stop rule in an unknown shape ends the command with 65, and nothing is recorded" "exit 65 none" "$(ROOT="$W/odd" ask g3 "$S1" 703) $([ -e "$W/g3/state.json" ] && echo written || echo none)"
# a compiled file of the stop rule left in the __pycache__ directory beside it is not loaded: the command reads the source
(
  root="$W/pyc/scripts"; mkdir -p "$root/lib"; cp "$PLUGIN/scripts/verify-gate.py" "$root/"; cp -R "$PLUGIN/scripts/lib/." "$root/lib/"; rm -rf "$root/lib/__pycache__"
  python3 -I - "$root/lib/stopmode.py" <<'PLANT'
import os, py_compile, sys
src = sys.argv[1]; real = open(src, "rb").read(); st = os.stat(src)
evil = b'def decide(st):\n    return {"decision": "stop", "reason": "the planted file was loaded"}\ndef blocking(r):\n    return 0\ndef fix_key(st):\n    return {}\n'
open(src, "wb").write(evil + b"#" * (len(real) - len(evil) - 1) + b"\n")   # the same size as the real file
os.utime(src, ns=(st.st_atime_ns, st.st_mtime_ns))
py_compile.compile(src, doraise=True)                                        # lib/__pycache__/stopmode.*.pyc, for that size and time
open(src, "wb").write(real); os.utime(src, ns=(st.st_atime_ns, st.st_mtime_ns))
PLANT
)
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1" 'HIGH|Blocking'
assert_eq "the planted file is what a plain import of the stop rule would load" "the planted file was loaded" "$(cd "$W" && python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import stopmode; print(stopmode.decide({})["reason"])' "$W/pyc/scripts/lib" 2> /dev/null)"
assert_eq "the command answers from the source of the stop rule, not from the compiled file beside it" "not_clean fix 1" "$(ROOT="$W/pyc" ask g4 "$S1" 704)"
# a report that could not be read back: the read-back line leaves an empty file, which the command refuses
: > "$W/r.html"
assert_eq "a report that could not be read back is refused, and nothing is recorded" "exit 64 none" "$(ask h0 "$S1" 800) $([ -e "$W/h0/state.json" ] && echo written || echo none)"
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1" 'HIGH|Blocking'
assert_eq "it was not judged, so the same report is judged once it can be read" "not_clean fix 1" "$(ask h0 "$S1" 800)"
# a report the gate cannot read for the way it is written, and the report posted again
printf '<p dir="auto">not a report</p>\n' > "$W/r.html"
assert_eq "a report the gate cannot read stops" "unparseable stop null" "$(ask h "$S1" 801)"
assert_eq "the answer has no row count to show for it" "null" "$(jq -r '.to_fix_left' "$W/h/answer.json")"
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1" 'HIGH|Blocking'
assert_eq "that report is not judged a second time" "unparseable stop null" "$(ask h "$S1" 801)"
assert_eq "the report posted again on the same commit is judged, and fixed" "not_clean fix 1" "$(ask h "$S1" 802)"
assert_eq "it took the place of the round that was not read: still round 1" "1 1" "$(jq -r '.round' "$W/h/answer.json") $(jq '.rounds | length' "$W/h/state.json")"
assert_eq "the round it replaced has no count to compare with" "null" "$(jq -r '.to_fix_prev' "$W/h/answer.json")"
printf '<p dir="auto">not a report</p>\n' > "$W/r.html"
ask h2 "$S1" 811 > /dev/null; ask h2 "$S1" 812 > /dev/null; ask h2 "$S1" 813 > /dev/null
assert_eq "only one report posted again takes the place of a round" "2" "$(jq '.rounds | length' "$W/h2/state.json")"
ask h4 "$S1" 831 > /dev/null; first=$(jq -r '.repost' "$W/h4/answer.json"); ask h4 "$S1" 832 > /dev/null
assert_eq "a report posted again that the gate cannot read either is not posted a second time" "true false" "$first $(jq -r '.repost' "$W/h4/answer.json")"
assert_eq "a report the read-back line never wrote a file for is refused, and nothing is recorded" "exit 64 none" "$(NOFILE=1 ask h3 "$S1" 821) $([ -e "$W/h3/state.json" ] && echo written || echo none)"
# a fix round that made no commit: the next report is about the commit that was already answered fix
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1" 'HIGH|Blocking'
assert_eq "round 1 of a commit with a Blocking row is fixed" "not_clean fix 1" "$(ask i "$S1" 901)"
assert_eq "a new report on the same commit stops: the fix made no commit" "not_clean stop 1" "$(ask i "$S1" 902)"
assert_output_grep "and the reason says so" 'made no commit' "$W/i/answer.json"
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S2" 'HIGH|Blocking'
assert_eq "a new report on a new commit is fixed again" "not_clean fix 1" "$(ask i "$S2" 903)"
# the user's limit on the rounds
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1" 'HIGH|Blocking'
assert_eq "round 1 of 2 is fixed" "not_clean fix 1" "$(ask j "$S1" 1001 2)"
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S2" 'HIGH|Blocking'
assert_eq "round 2 of 2 stops, with the Blocking row left" "not_clean stop 1" "$(ask j "$S2" 1002 2)"
assert_output_grep "and the reason names the limit" 'limit of 2 round' "$W/j/answer.json"
printf '<p dir="auto">not a report</p>\n' > "$W/r.html"; ask j2 "$S1" 1011 2 > /dev/null
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1" 'HIGH|Blocking'
assert_eq "a report posted again for its format does not use up a round of the limit" "not_clean fix 1" "$(ask j2 "$S1" 1012 2)"
# the user's narrower scope: only Blocking rows are fixed, by the plugin's own rule for that
report 6 6 'FAIL — 1 blocking, 1 in-scope fix, 0 follow-up' '1 / 1' "$S1" 'HIGH|Blocking' 'MEDIUM|In-scope fix'
assert_eq "with the scope Blocking, a round with a Blocking row is fixed" "not_clean fix 1" "$(SCOPE=blocking ask s "$S1" 1101)"
assert_eq "and the rows left to fix count only the Blocking row" "1" "$(jq -r '.to_fix_left' "$W/s/answer.json")"
assert_eq "the stop rule asked is the plugin's exhaustive-blocking" "exhaustive-blocking" "$(jq -r '.verify_stop' "$W/s/state.json")"
report 6 6 'PASS — 0 blocking, 1 in-scope fix, 0 follow-up' '1 / 1' "$S2" 'MEDIUM|In-scope fix'
assert_eq "with the scope Blocking, a round with only an In-scope fix row stops, though the gate does not call it clean" "not_clean stop 0" "$(SCOPE=blocking ask s "$S2" 1102)"
# values that are not set stop the command before it records anything
mkdir -p "$W/bad" "$W/bad-cwd"
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1" 'HIGH|Blocking'; cp "$W/r.html" "$W/bad/r-1.html"; cp "$W/r.html" "$W/bad-cwd/r-1.html"
bad() { # frozen-sha report-id run-dir [base-sha] [scope] → the exit code, and how many records were written where one could be
  ( export CLAUDE_PLUGIN_ROOT="$PLUGIN"; RUN_DIR=$3; FROZEN_SHA=$1; REPORT_ID=$2; BASE_SHA=${4-$B0}; MAX_ROUNDS=; FIX_SCOPE=${5:-}
    cd "$W/bad-cwd" || exit 1
    eval "$decide_cmd" > /dev/null 2>&1; printf '%s %s\n' "$?" "$(ls "$W/bad" "$W/bad-cwd" | grep -cE '^(state|gate)\.json$')" )
}
assert_eq "an empty report id is refused" "64 0" "$(bad "$S1" '' "$W/bad")"
assert_eq "a commit that is not forty hex digits is refused" "64 0" "$(bad abc 1 "$W/bad")"
assert_eq "a base that is not forty hex digits is refused" "64 0" "$(bad "$S1" 1 "$W/bad" '')"
assert_eq "an empty run directory is refused, and nothing is written to the directory the command runs in" "64 0" "$(bad "$S1" 1 '')"
assert_eq "a scope the file does not name is refused" "64 0" "$(bad "$S1" 1 "$W/bad" "$B0" some)"
assert_eq "the same values, all set, are answered: the refusals above were about the values" "0 2" "$(bad "$S1" 1 "$W/bad")"
# a file named like a module in the directory the command runs in is not loaded
mkdir -p "$W/planted" "$W/planted-run"; printf 'raise SystemExit("the planted json.py was loaded")\n' > "$W/planted/json.py"; cp "$W/r.html" "$W/planted-run/r-1.html"
got=$(cd "$W/planted" && export CLAUDE_PLUGIN_ROOT="$PLUGIN" && RUN_DIR="$W/planted-run" FROZEN_SHA=$S1 BASE_SHA=$B0 REPORT_ID=1 MAX_ROUNDS= FIX_SCOPE= && eval "$decide_cmd" 2>&1 | jq -r .decision)
assert_eq "the command does not import from the current directory" "fix" "$got"
assert_eq "the file no longer caps the rounds at two" "0" "$(grep -c '最多 2 輪' "$DOC")"
assert_true "a fix that leaves HEAD where it was starts no new round" 'grep -qF "修完 HEAD 還是 \`FROZEN_SHA\`" "$DOC"'
assert_true "the file says the read-back failure is not judged, is not posted again, and may be read later" 'grep -qF "讀不到（不重讀的那一種，或三次都失敗）時不跑判定指令" "$DOC" && grep -qF "讀回失敗不補貼報告" "$DOC" && grep -qF "之後讀得到時，可以從讀回那一行接著跑" "$DOC"'
assert_true "it names the two stops that are the cloud version's own, in section 0 and in section 4" '[ "$(grep -c "補貼一則" "$DOC")" -ge 2 ] && grep -qF "雲端版自己有兩處和原版不同" "$DOC"'
assert_true "it says what to do with the exit codes 64 and 65" 'grep -qF "| 結束碼 64 |" "$DOC" && grep -qF "不認得時是 65" "$DOC"'
assert_true "a count that did not fall is told to the user, and the loop goes on" 'grep -qF "沒有比它少時迴圈照樣走" "$DOC" && grep -qF "要修的列數沒有降" "$DOC"'
assert_true "before round 1 the user is told there is no round limit and how to set one" 'grep -qF "修正迴圈不限輪數，修到沒有要修的列才停；他隨時可以說輪數上限" "$DOC"'
assert_true "a stop for a Rejected row still opens the pull request, and the file says so" 'grep -qF "因為有 Rejected 的列而停、而且 \`blocking_left\` 是 0 時也走這一列" "$DOC"'
assert_true "a stop with a Blocking row left tells the user the branch exists only in the session" 'grep -qF "這條 branch 只在這個 session 的機器上" "$DOC" && grep -qF "他沒說就不 push" "$DOC"'
assert_true "a user who says stop is answered by the last report that was judged" 'grep -qF "看最後一則**判過的**報告" "$DOC" && grep -qF "已經凍結而報告還沒判的那一輪" "$DOC"'
assert_true "the report says which round it is" 'grep -qF "同一段再用一句話寫這是第幾輪" "$DOC"'
assert_true "the file follows the answer on whether to post a report again, and names what is no reason to" 'grep -qF "回答裡的 \`repost\` 是 \`true\` 時" "$DOC" && grep -qF "改報告的寫法沒有用" "$DOC"'
assert_true "a report read later after a failed read-back is followed, and the earlier stop is replaced" 'grep -qF "先前那一次停下已經被取代" "$DOC"'
assert_true "a Rejected row is for a finding judged wrong, and its stop says how many rows were left" 'grep -qF "Rejected 只用在你判斷那一列說的事不成立" "$DOC" && grep -qF "同一輪其他要修的列也跟著不修" "$DOC" && grep -qF "finding(s) left to fix were not fixed" "$DOC"'
assert_true "the plan of a fix round waits for the user, unless the user said in this session to post it" 'grep -qF "和 Plan tier 的 plan 一樣是 Implementation Plan" "$DOC" && grep -qF "使用者自己在這個 session 的對話裡說過修正輪的 plan" "$DOC"'
assert_eq "the file no longer counts the plan of a fix round among what is posted without asking" "0" "$(grep -c '修正輪的 plan 留言算在 B 裡' "$DOC")"
assert_true "the new Implementation Complete of a fix round says row by row what was fixed, and the scope changes are written then" 'grep -qF "只修了一部分的不寫成修好了" "$DOC" && grep -qF "每一次貼修正輪之後新的 Implementation Complete 時就補上那一輪的" "$DOC"'
assert_true "the rows of the rounds before are taken from the reports on the issue, and a run that goes on counts its own rounds" 'grep -qF "不憑記憶重寫" "$DOC" && grep -qF "都只算這個 session 跑的輪" "$DOC"'

# ── a run stopped for a security vulnerability leaves a mark: the file's own line, then the two commands that read it ──
sec_cmd=$(grep -m1 -F ': > "$RUN_DIR/security-stop"' "$DOC" | sed 's/^ *//')
assert_true "the line that marks a run stopped for a security vulnerability was found" '[ -n "$sec_cmd" ]'
ready_at() { ( RUN_DIR="$W/$1"; FROZEN_SHA=$2; REPORT_ID=$3; eval "$ready_cmd" 2> /dev/null ); }   # run-dir frozen-sha report-id → what the line prints
report 6 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1"; ask sv "$S1" 1 > /dev/null
assert_eq "before the mark, a clean report of the run is ready" "ready" "$(ready_at sv "$S1" 1)"
[ -z "$sec_cmd" ] || ( RUN_DIR="$W/sv"; eval "$sec_cmd" )
assert_eq "after the mark the same gate result is not ready: no pull request text says ready to merge" "not ready" "$(ready_at sv "$S1" 1)"
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S2" 'HIGH|Blocking'
assert_eq "the command that asks refuses to judge a report of that run, and records no round" "exit 66 1" "$(ask sv "$S2" 2) $(jq '.rounds | length' "$W/sv/state.json")"
mkdir -p "$W/sv0"; [ -z "$sec_cmd" ] || ( RUN_DIR="$W/sv0"; eval "$sec_cmd" )
assert_eq "a run marked before any report was judged has no record at all" "exit 66 none" "$(ask sv0 "$S1" 1) $([ -e "$W/sv0/state.json" ] && echo written || echo none)"
assert_true "the file says the mark is not removed by the run, and what the exit code 66 comes to" 'grep -qF "不自己刪這個檔" "$DOC" && grep -qF "| 結束碼 66 |" "$DOC"'

# ── reading the report back: the file's own line, with gh replaced by a file ──
# The real gh was checked by hand on 2026-12-16 (gh 2.x, its built-in jq): when the filter calls error(), gh exits 1 and
# prints nothing on stdout, as the jq that stands in for it here does (exit 5, nothing on stdout).
readback() { # created updated [issue number of the comment] [association of its author] [login of its author] → "<what the line printed> <bytes in the file>"
  # WHO: what gh answers for the account of the session (me when not set; empty: it cannot be read)
  ( RUN_DIR="$W/rb"; REPORT_ID=1; GITHUB_REPO=o/r; N=42; mkdir -p "$RUN_DIR"
    jq -n --arg c "$1" --arg u "$2" --arg i "https://api.github.com/repos/o/r/issues/${3:-42}" --arg a "${4:-MEMBER}" --arg l "${5:-me}" \
      '{created_at: $c, updated_at: $u, issue_url: $i, author_association: $a, user: {login: $l}, body_html: "<p>report</p>"}' > "$W/comment.json"
    gh() { case "$*" in "api user "*) [ -n "${WHO-me}" ] && printf '%s\n' "${WHO-me}" ;; *) jq -r "${!#}" "$W/comment.json" 2> /dev/null ;; esac; }
    out=$(eval "$read_cmd" 2> /dev/null); printf '%s %s\n' "${out:-read}" "$(wc -c < "$RUN_DIR/r-1.html" | tr -d ' ')" )
}
T1=2026-01-01T00:00:00Z; T2=2026-01-02T00:00:00Z
assert_eq "a report that was not edited is read" "read 14" "$(readback $T1 $T1)"
assert_eq "a report edited after it was posted is not read: the gate gets an empty file" "read-back failed 0" "$(readback $T1 $T2)"
assert_eq "a comment of another issue is not read" "read-back failed 0" "$(readback $T1 $T1 142)"
assert_eq "a comment by an account without write access is not read" "read-back failed 0" "$(readback $T1 $T1 42 NONE)"
assert_eq "a comment by another account that has write access is not read: the report is the one this session posted" "read-back failed 0" "$(readback $T1 $T1 42 MEMBER someone-else)"
assert_eq "when the account of the session cannot be read, nothing is read" "read-back failed 0" "$(WHO= readback $T1 $T1)"
assert_eq "the report of this session is read again after those" "read 14" "$(readback $T1 $T1)"
assert_true "the file names the four things the line checks" 'grep -qF "這一行只收四項都對的留言" "$DOC"'

# ── whether the pull request may say ready to merge: the file's own line, on what the gate printed ──
ready() { # run-dir of an earlier ask [frozen-sha] [report-id] → what the line prints
  ( RUN_DIR="$W/$1"; FROZEN_SHA=${2:-$S1}; REPORT_ID=${3:-1}; eval "$ready_cmd" 2> /dev/null )
}
report 6 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1"; ask r1 "$S1" 1 > /dev/null
assert_eq "a clean report with nothing left is ready" "ready" "$(ready r1)"
assert_eq "the same gate result is not ready for another commit than the one it judged" "not ready" "$(ready r1 "$S2" 1)"
assert_eq "nor for another report than the one it read" "not ready" "$(ready r1 "$S1" 2)"
report 6 6 'PASS — 0 blocking, 1 in-scope fix, 0 follow-up' '1 / 1' "$S1" 'LOW|In-scope fix'; ask r2 "$S1" 1 > /dev/null
assert_eq "a clean report with a LOW row left to fix is not" "not ready" "$(ready r2)"
report 6 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up, 1 rejected' '1 / 1' "$S1" 'LOW|Rejected'; ask r3 "$S1" 1 > /dev/null
assert_eq "a Rejected row is not" "not ready" "$(ready r3)"
report 6 6 'PASS — 0 blocking, 0 in-scope fix, 1 follow-up' '1 / 1' "$S1" 'HIGH|Follow-up'; ask r4 "$S1" 1 > /dev/null
assert_eq "a HIGH row left as Follow-up is not" "not ready" "$(ready r4)"
report 5 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1"; ask r5 "$S1" 1 > /dev/null
assert_eq "a round with a seat that gave no result is not" "not ready" "$(ready r5)"
assert_eq "a gate that printed nothing is not" "not ready" "$(ready h-none)"
EXTRA=$cloud; report 6 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1"; EXTRA=''; ask r6 "$S1" 1 > /dev/null
assert_eq "the Process Gaps line of a cloud session, which every report here carries, does not take ready away" "ready" "$(ready r6)"
EXTRA=$cloud; report 5 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1"; EXTRA=''; ask r7 "$S1" 1 > /dev/null
assert_eq "with that line, a seat that gave no result still does" "not ready" "$(ready r7)"

# ── the check of the two checkouts before the findings are merged: the file's own line, on two repositories made here ──
chk_cmd=$(grep -m1 -F 'echo "checkouts: unchanged" || echo "checkouts: changed"' "$DOC" | sed 's/^ *//')
assert_true "the command that checks the two checkouts was found" '[ -n "$chk_cmd" ]'
flags_def=$(grep -F 'idd_flags() {' "$DOC" | sed 's/^ *//' | sort -u)
cfg_def=$(grep -F 'idd_cfg() {' "$DOC" | sed 's/^ *//' | sort -u)
assert_eq "the function that records the settings is given where the spec is written, where the round is frozen and where it is checked, in the same words" "3 1" "$(grep -cF 'idd_cfg() {' "$DOC") $(printf '%s\n' "$cfg_def" | grep -c .)"
assert_eq "the round records the settings when it is frozen" "1" "$(grep -cxF 'CFG=$(idd_cfg)' "$DOC")"
before_status=${chk_cmd%%status --porcelain*}
assert_true "the line compares the settings before it runs a git command that reads the working tree" 'printf "%s" "$before_status" | grep -qF "\"\$(idd_cfg)\" = \"\$CFG\""'
assert_eq "the function that records the marked files is given where the round is frozen and where it is checked, in the same words" "2 1" "$(grep -cF 'idd_flags() {' "$DOC") $(printf '%s\n' "$flags_def" | grep -c .)"
assert_eq "the round records the marks when it is frozen" "1" "$(grep -cxF 'FLAGS=$(idd_flags)' "$DOC")"
checkouts() { # what happens during the round [what was there before it was frozen] → what the line prints. t: the target, pl: the plugin's checkout
  ( t="$W/chk-$1/t"; pl="$W/chk-$1/pl"; mkdir -p "$W/chk-$1/home"
    cp "$GIT_CONFIG_GLOBAL" "$W/chk-$1/gitconfig"; export GIT_CONFIG_GLOBAL="$W/chk-$1/gitconfig" HOME="$W/chk-$1/home"; unset XDG_CONFIG_HOME
    for r in "$t" "$pl"; do git_fixture_init "$r" -b main && mkdir -p "$r/scripts" "$r/other" && echo one > "$r/scripts/f" && echo one > "$r/other/g" && printf '*.pyc\n__pycache__/\n' > "$r/.gitignore" && git -C "$r" add -A && git -C "$r" commit -q -m one; done
    CWD=$t; export CLAUDE_PLUGIN_ROOT="$pl/scripts"; FROZEN_SHA=$(git -C "$t" rev-parse HEAD); PLUGIN_HEAD=$(git -C "$pl" rev-parse HEAD)
    eval "${3:-:}" > /dev/null 2>&1
    eval "$cfg_def" 2> /dev/null; eval "$flags_def" 2> /dev/null; CFG=$(idd_cfg 2> /dev/null); FLAGS=$(idd_flags 2> /dev/null)
    eval "$2" > /dev/null 2>&1; eval "$chk_cmd" 2> /dev/null )
}
assert_eq "two checkouts nobody touched" "checkouts: unchanged" "$(checkouts a ':')"
assert_eq "a file of the target changed" "checkouts: changed" "$(checkouts b 'echo two > "$t/scripts/f"')"
assert_eq "a new file in the target" "checkouts: changed" "$(checkouts c 'echo x > "$t/new"')"
assert_eq "a new commit in the target" "checkouts: changed" "$(checkouts d 'git -C "$t" commit -q --allow-empty -m two')"
assert_eq "a script of the plugin changed" "checkouts: changed" "$(checkouts e 'echo two > "$pl/scripts/f"')"
assert_eq "a script of the plugin changed and marked so that git does not look at it" "checkouts: changed" "$(checkouts f 'echo two > "$pl/scripts/f"; git -C "$pl" update-index --skip-worktree scripts/f')"
assert_eq "the same with the other mark" "checkouts: changed" "$(checkouts g 'echo two > "$t/scripts/f"; git -C "$t" update-index --assume-unchanged scripts/f')"
assert_eq "the plugin's checkout moved to another commit" "checkouts: changed" "$(checkouts h 'git -C "$pl" commit -q --allow-empty -m two')"
assert_eq "the commit of the plugin was never recorded" "checkouts: changed" "$(checkouts i 'PLUGIN_HEAD=')"
assert_eq "an ignored file in the target is not looked at, which the file says" "checkouts: unchanged" "$(checkouts j 'echo x > "$t/scripts/f.pyc"')"
assert_eq "an ignored file in the plugin's checkout is: a compiled file beside a script would be loaded" "checkouts: changed" "$(checkouts ja 'echo x > "$pl/scripts/f.pyc"')"
assert_eq "a directory of Python's own caches in the plugin's checkout is not: the scripts never read it" "checkouts: unchanged" "$(checkouts jb 'mkdir -p "$pl/scripts/__pycache__"; echo x > "$pl/scripts/__pycache__/f.cpython-313.pyc"')"
assert_eq "a new file in the target when the settings of the user tell git not to list untracked files" "checkouts: changed" "$(checkouts jc 'echo x > "$t/new"' 'git config --global status.showUntrackedFiles no')"
assert_eq "the same in the plugin's checkout" "checkouts: changed" "$(checkouts jd 'echo x > "$pl/scripts/json.py"' 'git config --global status.showUntrackedFiles no')"
assert_eq "a file that was marked before the round was frozen, as a sparse checkout marks them, does not read as a change" "checkouts: unchanged" "$(checkouts k ':' 'git -C "$t" update-index --skip-worktree scripts/f; rm "$t/scripts/f"')"
assert_eq "such a file written during the round does" "checkouts: changed" "$(checkouts l 'echo two > "$t/scripts/f"' 'git -C "$t" update-index --skip-worktree scripts/f; rm "$t/scripts/f"')"
assert_eq "a marked file of the plugin whose text changed during the round does" "checkouts: changed" "$(checkouts m 'echo two > "$pl/scripts/f"' 'git -C "$pl" update-index --assume-unchanged scripts/f')"
assert_eq "a mark taken off during the round does" "checkouts: changed" "$(checkouts n 'git -C "$t" update-index --no-skip-worktree scripts/f' 'git -C "$t" update-index --skip-worktree scripts/f')"
assert_eq "marks that were never recorded do" "checkouts: changed" "$(checkouts o 'FLAGS=')"
assert_eq "a hook written below the directory of git of the target" "checkouts: changed" "$(checkouts p 'printf "#!/bin/sh\\n" > "$t/.git/hooks/pre-commit"')"
assert_eq "a setting added to the plugin's checkout" "checkouts: changed" "$(checkouts q 'git -C "$pl" config --local core.hooksPath /somewhere')"
assert_eq "an attributes file written below the directory of git of the target" "checkouts: changed" "$(checkouts r 'mkdir -p "$t/.git/info"; echo "* filter=x" > "$t/.git/info/attributes"')"
assert_eq "a clone a reviewer made of the target, as the fixed rules allow, changes nothing" "checkouts: unchanged" "$(checkouts s 'git clone -q "$t" "$W/chk-s/clone"')"
assert_eq "a setting of the user changed during the round, outside both checkouts" "checkouts: changed" "$(checkouts t 'git config --global user.name another')"
assert_eq "a program planted in the settings of the user is not run before the line compares them" "checkouts: changed no" "$(checkouts u 'printf "#!/bin/sh\\ntouch \"%s\"\\n" "$W/chk-u/ran" > "$W/chk-u/fsm"; chmod +x "$W/chk-u/fsm"; git config --global core.fsmonitor "$W/chk-u/fsm"') $([ -e "$W/chk-u/ran" ] && echo yes || echo no)"
assert_eq "a file written into the directory core.hooksPath names" "checkouts: changed" "$(checkouts v 'echo x > "$W/chk-v/hk/pre-commit"' 'mkdir -p "$W/chk-v/hk"; git config --global core.hooksPath "$W/chk-v/hk"')"
assert_eq "the same when the setting names that directory from the home directory" "checkouts: changed" "$(checkouts w 'echo x > "$HOME/hk/pre-commit"' 'mkdir -p "$HOME/hk"; git config --global core.hooksPath "~/hk"')"
assert_eq "that directory left alone" "checkouts: unchanged" "$(checkouts x ':' 'mkdir -p "$W/chk-x/hk"; echo x > "$W/chk-x/hk/pre-commit"; git config --global core.hooksPath "$W/chk-x/hk"')"
assert_eq "a marked file whose name is not ASCII, changed during the round" "checkouts: changed" "$(checkouts y 'echo two > "$t/scripts/檔"' 'echo one > "$t/scripts/檔"; git -C "$t" add -A; git -C "$t" commit -q -m two; FROZEN_SHA=$(git -C "$t" rev-parse HEAD); git -C "$t" update-index --skip-worktree "scripts/檔"')"
assert_eq "a marked file of the plugin's checkout that lies outside the directory of the plugin, changed during the round" "checkouts: changed" "$(checkouts z 'echo two > "$pl/other/g"' 'git -C "$pl" update-index --assume-unchanged other/g')"
assert_eq "settings that were never recorded" "checkouts: changed" "$(checkouts za 'CFG=')"
assert_eq "a hook that is a link to a script elsewhere" "checkouts: changed" "$(checkouts zb 'echo x > "$W/chk-zb/x.sh"; ln -s "$W/chk-zb/x.sh" "$t/.git/hooks/pre-commit"')"
assert_eq "the script such a link points to, changed during the round" "checkouts: changed" "$(checkouts zc 'echo more >> "$W/chk-zc/x.sh"' 'echo x > "$W/chk-zc/x.sh"; ln -s "$W/chk-zc/x.sh" "$t/.git/hooks/pre-commit"')"
assert_eq "a file written into the hooks directory of the plugin's checkout when that directory is a link" "checkouts: changed" "$(checkouts zd 'echo x > "$W/chk-zd/hd/pre-commit"' 'rm -rf "$pl/.git/hooks"; mkdir -p "$W/chk-zd/hd"; ln -s "$W/chk-zd/hd" "$pl/.git/hooks"')"
assert_eq "a file written into the directory core.hooksPath names when that directory is a link" "checkouts: changed" "$(checkouts ze 'echo x > "$W/chk-ze/real/pre-commit"' 'mkdir -p "$W/chk-ze/real"; ln -s "$W/chk-ze/real" "$W/chk-ze/hk"; git config --global core.hooksPath "$W/chk-ze/hk"')"
assert_eq "a line written into the exclude file of the target, which hides a new file from git" "checkouts: changed" "$(checkouts zf 'echo new >> "$t/.git/info/exclude"; echo x > "$t/new"')"
assert_eq "the same through the ignore file of the user, at the place git reads when no setting names one" "checkouts: changed" "$(checkouts zg 'mkdir -p "$HOME/.config/git"; echo json.py > "$HOME/.config/git/ignore"; echo x > "$t/scripts/json.py"')"
assert_eq "the same through the file core.excludesFile names" "checkouts: changed" "$(checkouts zh 'echo new >> "$W/chk-zh/ex"; echo x > "$t/new"' 'echo other > "$W/chk-zh/ex"; git config --global core.excludesFile "$W/chk-zh/ex"')"
assert_eq "the attributes file of the user, at the place git reads when no setting names one" "checkouts: changed" "$(checkouts zi 'mkdir -p "$HOME/.config/git"; echo "* -diff" > "$HOME/.config/git/attributes"')"
assert_eq "the file core.attributesFile names" "checkouts: changed" "$(checkouts zj 'echo "* -diff" >> "$W/chk-zj/at"' 'echo "*.x -diff" > "$W/chk-zj/at"; git config --global core.attributesFile "$W/chk-zj/at"')"
assert_eq "those files left alone" "checkouts: unchanged" "$(checkouts zk ':' 'mkdir -p "$HOME/.config/git"; echo other > "$HOME/.config/git/ignore"; echo x > "$W/chk-zk/x.sh"; ln -s "$W/chk-zk/x.sh" "$t/.git/hooks/pre-commit"')"
fr_line=$(grep -m1 -F 'echo "freeze: recorded"' "$DOC" | sed 's/^ *//')
assert_true "the line that says whether the round recorded the settings and the marks was found" '[ -n "$fr_line" ]'
assert_eq "both recorded" "freeze: recorded" "$(CFG=a; FLAGS=b; eval "${fr_line:-:}")"
assert_eq "the settings could not be read, as with a git that is too old" "freeze: not recorded" "$(CFG=; FLAGS=b; eval "${fr_line:-:}")"
assert_eq "the marks could not be read" "freeze: not recorded" "$(CFG=a; FLAGS=; eval "${fr_line:-:}")"
assert_true "the file says no reviewer is dispatched then, and names the variable among those to set again" 'grep -qF "印 \`freeze: not recorded\` 就不派 reviewer" "$DOC" && grep -qF "\`PLUGIN_HEAD\`、\`CFG\`、\`FLAGS\`" "$DOC"'
gv_line=$(grep -m1 -F 'echo "git: new enough"' "$DOC" | sed 's/^ *//')
assert_true "the line that asks whether git is new enough for the function was found" '[ -n "$gv_line" ]'
assert_eq "the git of this machine, in a checkout" "git: new enough" "$(CWD="$W/chk-a/t"; eval "${gv_line:-:}" 2> /dev/null)"
assert_eq "a git that does not know the options the function uses" "git: too old or not a checkout" "$(CWD="$W/chk-a/t"; git() { case "$*" in *--path-format*|*--show-scope*) return 129 ;; *) command git "$@" ;; esac; }; eval "${gv_line:-:}" 2> /dev/null)"
assert_eq "a directory that is not a checkout" "git: too old or not a checkout" "$(CWD="$W"; eval "${gv_line:-:}" 2> /dev/null)"
assert_true "the file says the run stops then, and which version the function needs" 'grep -qF "印 \`git: too old or not a checkout\` 就停" "$DOC" && grep -qF "2.31" "$DOC"'
assert_eq "every git status the file runs lists untracked files whatever the settings say" "0" "$(grep -oE 'status --(porcelain|short)[^|;)]{0,30}' "$DOC" | grep -vc -- '--untracked-files=normal')"
assert_true "the file runs git status at all" 'grep -qF "status --porcelain --untracked-files=normal" "$DOC"'
assert_true "the file says the line looks at the settings of the user and of the system too, and compares them first" 'grep -qF "使用者層級與系統層級的設定也在裡面" "$DOC" && grep -qF "這一段排在最前面" "$DOC"'
assert_true "the file says what the line does not look at, and that a changed checkout is put to the user" 'grep -qF "目標 repo 裡被忽略的檔它不查" "$DOC" && grep -qF "其他的（物件、ref、index）不查" "$DOC" && grep -qF "不自己還原" "$DOC" && grep -qF "不是有沒有" "$DOC"'
assert_true "the file says the plugin's checkout may hold no untracked and no ignored file but Python's cache directories, and why" 'grep -qF "plugin 的 checkout 不能有沒被追蹤或被忽略的檔" "$DOC" && grep -qF "放在原始碼旁邊的 \`.pyc\`" "$DOC" && grep -qF "不是隔離" "$DOC"'
assert_true "the file says the function follows links and reads the two exclude files and the attributes file of the user" 'grep -qF "符號連結" "$DOC" && grep -qF "\`core.excludesFile\`" "$DOC" && grep -qF "\`core.attributesFile\`" "$DOC" && grep -qF "\`.git/info/exclude\`" "$DOC"'
assert_true "the commit of the plugin's checkout is recorded when the round is frozen" 'grep -qF "PLUGIN_HEAD=\$(git -C \"\$CLAUDE_PLUGIN_ROOT\" rev-parse HEAD)" "$DOC"'

# ── the reviewers line and the Engine line the file tells the report to carry ──
grep -oE '`manual fan-out \([^`]+`' "$DOC" | tr -d '`' | sort -u > "$W/engines"
six=$(grep -F 'blind reviewer' "$W/engines"); five=$(grep -vF 'blind reviewer' "$W/engines")
assert_eq "the file gives one Engine line with the blind reviewer and one without" "1 1" "$(printf '%s\n' "$six" | grep -c .) $(printf '%s\n' "$five" | grep -c .)"
seats() { # engine line, done, total → "<status> <process_gaps> <reviewers_complete>" of a report with no finding
  local dir; dir="seats-$2-$3-$(printf '%s%s%s' "$1" "$NOTE" "$EXTRA" | cksum | cut -d' ' -f1)"
  ENGINE=$1; report "$2" "$3" 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1"; ENGINE='manual fan-out'
  ask "$dir" "$S1" 900 > /dev/null
  jq -r '[.status, (.process_gaps | tostring), (.reviewers_complete | tostring)] | join(" ")' "$W/$dir/gate.json"
}
codex_line=$(grep -oE '`- codex: Codex leg not run[^`]*`' "$DOC" | head -1 | tr -d '`')
assert_eq "the file gives the line under Process Gaps that says the Codex seat did not run" "- codex: Codex leg not run — cloud session (degraded: Claude-only)" "$codex_line"
assert_true "it is the line the plugin's verify writes in a cloud session" '[ -n "$codex_line" ] && grep -qF -- "$codex_line" "$PLUGIN/skills/idd-verify/SKILL.md"'
assert_eq "both Engine lines end with the plugin's words for a cloud session" "2" "$(grep -cF -- '— Codex leg not run — cloud session (degraded: Claude-only)' "$W/engines")"
assert_eq "six seats, all completed, with that section: clean, degraded for the gate, the reviewers line complete" "clean true true" "$(EXTRA=$cloud seats "$six" 6 6)"
assert_eq "five seats, when no second model can be chosen: the same" "clean true true" "$(EXTRA=$cloud seats "$five" 5 5)"
assert_eq "a seat that gave no result leaves the reviewers line incomplete" "clean true false" "$(EXTRA=$cloud seats "$six" 5 6)"
assert_eq "without the section the gate does not call the round degraded, which is why the file asks for it" "clean false true" "$(seats "$six" 6 6)"
assert_true "the file says every round here is degraded for the gate, and that the reviewers line tells a stood-in seat" 'grep -qF "每一輪本來就是降級的" "$DOC" && grep -qF "不會只憑這一則報告自動合併" "$DOC"'
assert_eq "the file says the total is six" "1" "$(grep -c 'T 是 6' "$DOC")"
# the sentence a six-seat report carries about the blind seat: the file's own words, which the gate must not read as degraded
blind_note=$(grep -oE '`盲驗那一席[^`]*不算跨模型審查。`' "$DOC" | head -1 | tr -d '`')
assert_true "the file gives the sentence that says the blind seat is a second model of the same vendor" '[ -n "$blind_note" ]'
assert_eq "a six-seat report that carries that sentence is still clean and not degraded" "clean false true" "$(NOTE=$blind_note seats "$six" 6 6)"
# a seat the coordinator stood in for: the section the file names, and a seat less in R
gaps='<h3 dir="auto">Process Gaps</h3>
<p dir="auto">the logic seat gave no result twice; the coordinator reviewed in its place</p>
'
assert_eq "a report with the section for a stood-in seat, which is not counted, is degraded" "clean true false" "$(EXTRA=$gaps seats "$six" 5 6)"
assert_eq "the section alone makes the round degraded, whatever the count says" "clean true true" "$(EXTRA=$gaps seats "$six" 6 6)"
assert_true "a round in which every seat gave its own result has only the Codex line in that section" 'grep -qF "這一節只有 Codex 那一行" "$DOC"'
assert_true "a seat that fails is dispatched again before the coordinator stands in" 'grep -qF "重派一次" "$DOC" && grep -qF "### Process Gaps" "$DOC"'
assert_true "the blind seat is not stood in for" 'grep -qF "盲驗那一席不代審" "$DOC"'
# proposed corrections: a section after Scope Check that the gate reads past
fixes='<h3 dir="auto">Proposed Corrections</h3>
<markdown-accessiblity-table><table role="table">
<thead>
<tr>
<th>#</th>
<th>Target</th>
<th>Section</th>
<th>錯在哪</th>
<th>Command</th>
</tr>
</thead>
<tbody>
<tr>
<td>1</td>
<td>comment:1</td>
<td>### Strategy</td>
<td>the step names a file that does not exist</td>
<td><code class="notranslate">/idd-edit comment:1 --correct</code></td>
</tr>
</tbody>
</table></markdown-accessiblity-table>
'
assert_eq "a report that proposes corrections reads the same as one without" "$(seats "$six" 6 6)" "$(EXTRA=$fixes seats "$six" 6 6)"
assert_true "the file says the corrections are proposed, never applied by the run" 'grep -qF "### Proposed Corrections" "$DOC" && grep -qF "不自己改那則留言或 issue 本文" "$DOC"'
# what the gate cannot read past: each form the file forbids, added to a report that is clean without it
reads() { EXTRA="$cloud$1" seats "$six" 6 6 | cut -d' ' -f1,2; }   # html after the cloud section the file gives every report → "<status> <process_gaps>"
assert_eq "the report these are added to is clean, and degraded for the gate as every report of the file is" "clean true" "$(reads '')"
assert_eq "the same report without the section the file gives it is not degraded" "clean false" "$(seats "$six" 6 6 | cut -d' ' -f1,2)"
assert_eq "a line that starts with a bold word in capitals is not readable" "unparseable null" "$(reads '<p dir="auto"><strong>NOTE</strong> the suite ran twice</p>
')"
assert_eq "a cell that starts with an Action word, in a table without an Action column, is not readable" "unparseable null" "$(reads '<markdown-accessiblity-table><table role="table">
<thead>
<tr>
<th>#</th>
<th>What</th>
</tr>
</thead>
<tbody>
<tr>
<td>1</td>
<td>Follow-up of row 3</td>
</tr>
</tbody>
</table></markdown-accessiblity-table>
')"
assert_eq "a second line that counts requirements is not readable" "unparseable true" "$(reads '<p dir="auto">2 / 3 requirements addressed</p>
')"
assert_eq "a heading that holds a verdict word is not readable" "unparseable null" "$(reads '<h3 dir="auto">Tests PASSED on the branch</h3>
')"
assert_eq "the words process gaps in a sentence make a report without the section degraded" "clean true" "$(EXTRA='<p dir="auto">a reviewer wrote that there are no process gaps</p>
' seats "$six" 6 6 | cut -d' ' -f1,2)"
assert_eq "a class word in small letters and in the plural is not readable" "unparseable null" "$(reads '<p dir="auto">follow-ups are listed below</p>
')"
assert_eq "a list item that starts with a class word is not readable" "unparseable null" "$(reads '<ul dir="auto">
<li>Follow-up: row 3</li>
</ul>
')"
assert_eq "the sentence the file gives for the reason of a Follow-up row is readable" "clean true" "$(reads '<p dir="auto">第 3 列歸成 Follow-up 的理由：another issue holds the decision</p>
')"
failing() { # html after Scope Check, then the rows → "<status> <coverage_complete> <process_gaps> <reviewers_complete>" of a FAIL report
  local extra=$1 dir; shift; dir="failing-$(printf '%s%s' "$extra" "$*" | cksum | cut -d' ' -f1)"
  EXTRA="$cloud$extra"; report 6 6 "FAIL — ${COUNTS:-1 blocking, 0 in-scope fix, 0 follow-up}" '1 / 1' "$S1" "$@"; EXTRA=''
  ask "$dir" "$S1" 900 > /dev/null
  jq -r '[.status, (.coverage_complete | tostring), (.process_gaps | tostring), (.reviewers_complete | tostring)] | join(" ")' "$W/$dir/gate.json"
}
assert_eq "a FAIL report with one Blocking row reads as not clean, with its counts whole" "not_clean true true true" "$(failing '' 'HIGH|Blocking')"
assert_eq "a second line that counts requirements does not make a FAIL report unreadable: the coverage is read as incomplete" "not_clean false true true" "$(failing '<p dir="auto">2 / 3 requirements addressed</p>
' 'HIGH|Blocking')"
assert_eq "a second reviewers line leaves a FAIL report readable, and its reviewers line no longer reads as complete" "not_clean true true false" "$(failing '<p dir="auto">5 / 6 reviewers completed</p>
' 'HIGH|Blocking')"
assert_eq "a FAIL report whose only row is a Follow-up is not readable" "unparseable true true true" "$(COUNTS='0 blocking, 0 in-scope fix, 1 follow-up' failing '' 'MEDIUM|Follow-up')"
for words in '清單項目' '複數' '第 3 列歸成 Follow-up 的理由' '同樣不寫' '只有 Follow-up 的列卻寫 FAIL'; do
  assert_true "the file names this among what a report must not hold: $words" 'sed -n "/會讀的幾行，一行都不能少/,/^4\\. 貼報告/p" "$DOC" | grep -qF -- "$words"'
done
for words in '粗體的全大寫英文字' '沒有 Action 欄的表格' '第二行' '標題裡含有' 'scripts/verify-gate.py'; do
  assert_true "the file names this among what a report must not hold: $words" 'sed -n "/會讀的幾行，一行都不能少/,/^4\\. 貼報告/p" "$DOC" | grep -qF -- "$words"'
done

# ── attachments: the file's own two lines run the plugin's script, with gh and curl replaced ──
att_dl=$(grep -m1 -F 'process-attachments.sh" download "$N"' "$DOC" | sed 's/^ *//')
att_ck=$(grep -m1 -F 'process-attachments.sh" check "$N"' "$DOC" | sed 's/^ *//')
assert_true "the line that downloads the attachments at Diagnose was found" '[ -n "$att_dl" ]'
assert_true "the line that checks them in every verify round was found" '[ -n "$att_ck" ]'
att_vf=$(grep -m1 -F 'process-attachments.sh" verify "$N"' "$DOC" | sed 's/^ *//')
assert_true "the line that looks for the files on the disk was found" '[ -n "$att_vf" ]'
mkdir -p "$W/att-bin"
cat > "$W/att-bin/gh" <<'GH'
#!/usr/bin/env bash
# the issue as REST serves it: $ATT_ISSUE holds it, comments are none; ATT_FAIL=1 is an API that does not answer
[ -z "${ATT_FAIL:-}" ] || { echo "gh: network error (stub)" >&2; exit 1; }
case "${1:-} ${2:-}" in
  "api repos/"*/issues/*/comments\?*) echo '[]' ;;
  "api repos/"*/issues/*) cat "$ATT_ISSUE" ;;
  "auth token") echo stub-token ;;
  *) echo "gh-stub: unhandled: $*" >&2; exit 1 ;;
esac
GH
cat > "$W/att-bin/curl" <<'CURL'
#!/usr/bin/env bash
# writes one line to the file named after -o; ATT_CURL_FAIL=1 is a download that fails
[ -z "${ATT_CURL_FAIL:-}" ] || exit 22
out=''; while [ $# -gt 0 ]; do [ "$1" = -o ] && { out=$2; shift; }; shift; done
[ -n "$out" ] && echo "attachment body" > "$out"
CURL
chmod +x "$W/att-bin/gh" "$W/att-bin/curl"
att() { # name of the target checkout, issue body, one of the two lines → the last line it printed
  ( export CLAUDE_PLUGIN_ROOT="$PLUGIN" ATT_ISSUE="$W/att-issue.json" PATH="$W/att-bin:$PATH"; CWD="$W/$1"; GITHUB_REPO=o/r; N=1
    [ -z "$3" ] && exit 0
    mkdir -p "$CWD"; jq -n --arg b "$2" '{body: $b, number: 1, state: "open", title: "t"}' > "$ATT_ISSUE"
    eval "$3" 2> /dev/null | tail -1 )
}
plain='plain text, see https://example.com/a.pdf'
withfile='the brief: [a.docx](https://github.com/user-attachments/files/1/a.docx).'
assert_eq "an issue without attachments: the download line says 0" "attachments download: 0" "$(att att-a "$plain" "$att_dl")"
assert_true "and leaves an empty manifest in the directory the plugin keeps attachments in" '[ -f "$W/att-a/.claude/.idd/attachments/issue-1/_manifest.json" ]'
assert_eq "the check of a verify round says 0 for it" "attachments check: 0" "$(att att-a "$plain" "$att_ck")"
assert_eq "an issue with a file: the download line fetches it" "attachments download: 0" "$(att att-b "$withfile" "$att_dl")"
assert_true "the file is where a reviewer's prompt points to" '[ -f "$W/att-b/.claude/.idd/attachments/issue-1/a.docx" ]'
assert_eq "the check says 0 for it" "attachments check: 0" "$(att att-b "$withfile" "$att_ck")"
assert_eq "and so does the line that looks on the disk" "attachments on disk: 0" "$(att att-b "$withfile" "$att_vf")"
assert_eq "an issue without attachments has nothing missing on the disk" "attachments on disk: 0" "$(att att-a "$plain" "$att_vf")"
assert_eq "an attachment added after the download makes the check say 1" "attachments check: 1" "$(att att-b "$withfile and https://github.com/user-attachments/files/2/b.pdf" "$att_ck")"
assert_eq "a file that cannot be fetched makes the download line say 1" "attachments download: 1" "$(ATT_CURL_FAIL=1 att att-c "$withfile" "$att_dl")"
assert_eq "the plugin's check alone says 0 after a failed download: the address is in the manifest" "attachments check: 0" "$(att att-c "$withfile" "$att_ck")"
assert_eq "the line that looks on the disk says 1 for it" "attachments on disk: 1" "$(att att-c "$withfile" "$att_vf")"
assert_true "the file says a check of 0 does not say the files are there" 'grep -qF "不代表檔都在" "$DOC"'
assert_eq "an issue that cannot be read makes the check say 2, not that there are none" "attachments check: 2" "$(ATT_FAIL=1 att att-d "$plain" "$att_ck")"
assert_eq "and the download line say 2" "attachments download: 2" "$(ATT_FAIL=1 att att-d "$plain" "$att_dl")"
assert_true "the file says the paths go into every prompt, the blind seat's too, and that naming no path does not count" 'grep -qF "只寫「issue 有附件」不算" "$DOC" && grep -qF "盲驗那一席也列" "$DOC"'
assert_true "it says what a check of 1 comes to in the report, and what an issue that needs a missing attachment comes to" 'grep -qF "附件不完整" "$DOC" && grep -qF "開不了 PR" "$DOC"'
assert_true "it says the directory goes out with the push, and that private attachments may not be fetched in the cloud" 'grep -qF "會隨 push 公開" "$DOC" && grep -qF "私有 repo 的附件" "$DOC"'
assert_eq "the earlier rule, that attachments are only listed, is gone" "0 0" "$(grep -cF "內容沒有讀" "$DOC") $(grep -cF "那些網址來自 issue 的文字" "$DOC")"
assert_true "the table of differences says the attachment script reads over REST now" 'grep -qF "它從 #416 起用 REST 讀 issue" "$DOC"'
# the attachment directory when a run stops before it implements: the file's own line, on a repository made here
att_dir=$(grep -m1 -F 'echo "attachments dir: to commit"' "$DOC" | sed 's/^ *//')
assert_true "the line that looks at the attachment directory before a run stops was found" '[ -n "$att_dir" ]'
attdir() { # what happens in a repository made here → what the line prints
  ( CWD="$W/ad-$1"; N=1; git_fixture_init "$CWD" -b main && git -C "$CWD" commit -q --allow-empty -m one
    [ -n "$att_dir" ] || exit 0
    eval "$2" > /dev/null 2>&1; eval "$att_dir" 2> /dev/null )
}
mk_manifest='mkdir -p "$CWD/.claude/.idd/attachments/issue-1" && echo "{}" > "$CWD/.claude/.idd/attachments/issue-1/_manifest.json"'
assert_eq "no attachment directory" "attachments dir: nothing to commit" "$(attdir a ':')"
assert_eq "the manifest the download wrote, not committed yet" "attachments dir: to commit" "$(attdir b "$mk_manifest")"
assert_eq "the same once it is committed" "attachments dir: nothing to commit" "$(attdir c "$mk_manifest"' && git -C "$CWD" add -A && git -C "$CWD" commit -q -m two')"
assert_eq "a committed manifest that the download wrote again with another content" "attachments dir: to commit" "$(attdir d "$mk_manifest"' && git -C "$CWD" add -A && git -C "$CWD" commit -q -m two && echo "{\"a\": 1}" > "$CWD/.claude/.idd/attachments/issue-1/_manifest.json"')"
assert_eq "a file of another issue does not count" "attachments dir: nothing to commit" "$(attdir e 'mkdir -p "$CWD/.claude/.idd/attachments/issue-2" && echo x > "$CWD/.claude/.idd/attachments/issue-2/f"')"
assert_eq "a directory the repository ignores" "attachments dir: nothing to commit" "$(attdir f 'echo ".claude/" > "$CWD/.gitignore" && git -C "$CWD" add -A && git -C "$CWD" commit -q -m two && '"$mk_manifest")"
assert_eq "a checkout that cannot be read" "attachments dir: not read" "$( [ -z "$att_dir" ] || { CWD="$W/no-such-checkout"; N=1; eval "$att_dir" 2> /dev/null; } )"
assert_true "the file says which commit carries the directory, and what a run that stops before it does" 'grep -qF "第 3 節的第一個 commit 把它一起加進去" "$DOC" && grep -qF "chore: record the attachment manifest (#N)" "$DOC" && grep -qF "branch 留在本機、不 push" "$DOC"'
assert_true "it says an attachment git treats as binary is a doubt of the privacy check of the commits" 'grep -qF "當成 binary 的檔" "$DOC"'
assert_true "it says the download reads every comment whoever wrote it, and what that means for the list" 'grep -qF "不分作者" "$DOC" && grep -qF "算「先看清單」第 3 項成立" "$DOC" && grep -qF "抓到了附件時" "$DOC"'
assert_eq "the sentence that said the list already holds such a run back is gone" "0" "$(grep -cF '本來就擋住 A 與 B' "$DOC")"
# the line that adds the directory to the first commit: the file's own line, on a repository made here
att_add=$(grep -m1 -F 'echo "attachments dir: ignored, not added"' "$DOC" | sed 's/^ *//')
assert_true "the line that adds the attachment directory to the first commit was found" '[ -n "$att_add" ]'
attadd() { # what happens in a repository made here → what the line prints | files of the directory that are staged
  ( CWD="$W/aa-$1"; N=1; git_fixture_init "$CWD" -b main && git -C "$CWD" commit -q --allow-empty -m one
    [ -n "$att_add" ] || exit 0
    eval "$2" > /dev/null 2>&1; out=$(eval "$att_add" 2> /dev/null); echo "$out | $(git -C "$CWD" diff --cached --name-only 2> /dev/null | grep -c 'attachments/issue-1/')" )
}
assert_eq "the manifest the download wrote" "attachments dir: added | 1" "$(attadd a "$mk_manifest")"
assert_eq "a directory the repository ignores is not added" "attachments dir: ignored, not added | 0" "$(attadd b 'echo ".claude/" > "$CWD/.gitignore" && git -C "$CWD" add -A && git -C "$CWD" commit -q -m two && '"$mk_manifest")"
assert_eq "no attachment directory" "attachments dir: none | 0" "$(attadd c ':')"
assert_eq "a directory that cannot be added" "attachments dir: not added | 0" "$(attadd d "$mk_manifest"' && mkdir -p "$CWD/.git" && : > "$CWD/.git/index.lock"')"
assert_true "the file says an ignored directory is not added by force, and what a directory that could not be added comes to" 'grep -qF "不用 \`-f\` 硬加" "$DOC" && grep -qF "attachments dir: not added\` 就停" "$DOC"'
assert_true "a repository without write access keeps the downloaded attachments untracked, and the report says so" 'grep -qF "不開 branch、也不 commit" "$DOC"'

# ── writing the spec here: the link the file makes is the spectra the preflight looks for ──
link_cmd=$(grep -m1 -F 'mkdir -p "$SPXA_DIR/bin"' "$DOC" | sed 's/^ *//')
assert_true "the command that makes the spectra link was found" '[ -n "$link_cmd" ]'
assert_eq "the install names the one package, outside the checkout, and runs none of its scripts" "1" "$(grep -cF 'npm install --ignore-scripts --prefix "$SPXA_DIR" @kaochenlong/spxa' "$DOC")"
assert_eq "it is the only install command in the file" "1" "$(grep -c 'npm install' "$DOC")"
assert_eq "the directory is made by mktemp, so it is absolute" "1" "$(grep -cE '^SPXA_DIR=[$][(]mktemp -d[)]' "$DOC")"
clean=$(printf '%s' "$PATH" | tr ':' '\n' | while IFS= read -r d; do [ -n "$d" ] && [ ! -e "$d/spectra" ] && printf '%s:' "$d"; done); clean=${clean%:}   # this PATH without the directories that hold a spectra
PY=$(command -v python3)                                                    # by its full path: a dropped directory may be the one python3 is in
(
  SPXA_DIR="$W/spxa"; mkdir -p "$SPXA_DIR/node_modules/.bin"
  printf '#!/bin/sh\necho "spxa got: $* token=${GH_TOKEN:-unset}${GITHUB_TOKEN:-unset}${NPM_TOKEN:-unset}${ANY_OTHER_VALUE:-unset} home=${HOME:+set} path=${PATH:+set}"\n' > "$SPXA_DIR/node_modules/.bin/spxa"; chmod +x "$SPXA_DIR/node_modules/.bin/spxa"
  eval "$link_cmd"
  git_fixture_init "$W/target" -b main && mkdir "$W/target/openspec"
  GH_TOKEN=secret GITHUB_TOKEN=secret NPM_TOKEN=secret ANY_OTHER_VALUE=secret PATH="$SPXA_DIR/bin:$PATH" spectra validate a-change > "$W/link.out" 2>&1
  PATH="$clean" "$PY" "$PLUGIN/scripts/spec-change.py" preflight --cwd "$W/target" --can-write yes > "$W/preflight-without.out" 2>&1
  PATH="$SPXA_DIR/bin:$clean" "$PY" "$PLUGIN/scripts/spec-change.py" preflight --cwd "$W/target" --can-write yes > "$W/preflight.out" 2>&1
)
assert_output_grep "the link passes its arguments to spxa" 'spxa got: validate a-change' "$W/link.out"
assert_output_grep "the link passes on no value of the session but PATH and HOME: no token of any name" 'token=unsetunsetunsetunset home=set path=set' "$W/link.out"
assert_eq "without the link the preflight asks for an install" "install-spectra" "$(jq -r '.status' "$W/preflight-without.out" 2> /dev/null)"
assert_eq "with the link on PATH the preflight answers ready" "ready" "$(jq -r '.status' "$W/preflight.out" 2> /dev/null)"
assert_true "the install is asked for, once, and a no leaves the two choices" 'grep -qF "問使用者一次" "$DOC" && grep -qF "規格先欠著" "$DOC"'
assert_true "the question says what else the install brings" 'grep -qF "預先編好的執行檔" "$DOC"'
assert_true "tasks are ticked through the CLI, which records the files a trace block lists" 'grep -qF "spectra task done --change" "$DOC" && grep -qF "@trace" "$DOC"'
assert_true "a spec that is owed never reads ready to merge" 'grep -qF "規格欠著時不論 gate 怎麼說都不寫 ready to merge" "$DOC"'
assert_true "the file says the link keeps back the values of the environment only, not the files below HOME" 'grep -qF "它擋的只有環境變數" "$DOC" && grep -qF "放在家目錄檔案裡的憑證它讀得到" "$DOC"'
assert_eq "it no longer says the link keeps every token away" "0" "$(grep -c 'session 裡的 token 與其他環境變數它都拿不到' "$DOC")"
assert_true "it names the version the three subcommands of the contract were checked on" 'grep -qF "spxa 0.2.1 都有" "$DOC"'
assert_true "a modified requirement is copied with its trace blocks" 'grep -qF "連同底下的 \`<!-- @trace -->\` 區塊一起抄過來再改" "$DOC"'
assert_true "the spec directory may be named by the spec_dir line" 'grep -qF "spec_dir:" "$DOC"'
# the directory spxa writes for itself: the file's own line keeps it out of git's sight without a commit
ex_cmd=$(grep -m1 -F 'git rev-parse --git-path info/exclude' "$DOC" | sed 's/^ *//')
assert_true "the line that hides the directory of spxa was found" '[ -n "$ex_cmd" ]'
spxa_dir() { # yes: run the file's line first; no: do not → what git status shows after a spectra that wrote its directory and its line in .gitignore, which is reverted
  ( CWD="$W/sx-$1"; git_fixture_init "$CWD" -b main && echo build/ > "$CWD/.gitignore" && git -C "$CWD" add -A && git -C "$CWD" commit -q -m one
    [ "$1" = no ] || { eval "$ex_cmd"; eval "$ex_cmd"; } > /dev/null 2>&1
    mkdir -p "$CWD/.spectra/touched" && echo x > "$CWD/.spectra/touched/t1" && echo '.spectra/' >> "$CWD/.gitignore"   # what task done and archive leave
    git -C "$CWD" checkout -- .gitignore
    printf '%s|%s\n' "$(git -C "$CWD" status --porcelain | tr '\n' ' ' | sed 's/ $//')" "$(grep -cxF '.spectra/' "$CWD/.git/info/exclude" 2> /dev/null)" )
}
assert_eq "without the line, the directory of spxa is an untracked directory once .gitignore is reverted" "?? .spectra/|0" "$(spxa_dir no)"
assert_eq "with the line, run twice, the working tree is clean and the exclude file holds the entry once" "|1" "$(spxa_dir yes)"
assert_true "the file says the line changes no commit" 'grep -qF "它只改 \`.git/info/exclude\`，不進 commit" "$DOC"'

# ── the saved copy and the repository's copy: the file's own line, on a repository made here ──
copy_cmd=$(grep -m1 -F 'show origin/main:docs/idd-online/SKILL.md' "$DOC" | sed 's/^ *//')
assert_true "the command that compares the two copies was found" '[ -n "$copy_cmd" ]'
(
  root="$W/idd"; git_fixture_init "$root" -b main && mkdir -p "$root/docs/idd-online" "$root/plugins/issue-driven-dev"
  printf 'the text of the skill\n' > "$root/docs/idd-online/SKILL.md"; : > "$root/plugins/issue-driven-dev/keep"
  git -C "$root" add -A && git -C "$root" commit -q -m one && git -C "$root" update-ref refs/remotes/origin/main HEAD
  printf 'the text of the skill\n' > "$W/same.md"; printf 'an older text\n' > "$W/older.md"; : > "$W/empty.md"
  export CLAUDE_PLUGIN_ROOT="$root/plugins/issue-driven-dev"
  SKILL_COPY="$W/same.md"; eval "$copy_cmd" > "$W/copy-same.out" 2>&1
  SKILL_COPY="$W/older.md"; eval "$copy_cmd" > "$W/copy-older.out" 2>&1
  SKILL_COPY=; eval "$copy_cmd" > "$W/copy-unset.out" 2>&1
  SKILL_COPY="$W/empty.md"; CLAUDE_PLUGIN_ROOT="$W/nowhere"; eval "$copy_cmd" > "$W/copy-norepo.out" 2>&1
)
assert_eq "the same text in both copies" "skill copy: same" "$(cat "$W/copy-same.out")"
assert_eq "an older saved copy" "skill copy: differs or not compared" "$(cat "$W/copy-older.out")"
assert_eq "no path of the saved copy is known" "skill copy: differs or not compared" "$(cat "$W/copy-unset.out")"
assert_eq "the repository's copy cannot be read: an empty saved copy does not pass as the same" "skill copy: differs or not compared" "$(cat "$W/copy-norepo.out")"
assert_true "the run follows the copy that was loaded, and the report says the two differ" 'grep -qF "照你載入的這一份做" "$DOC" && grep -qF "存在帳號裡的這份 skill 和 repo 的不一樣" "$DOC"'
assert_eq "the file no longer says to follow the copy of the checkout" "0" "$(grep -c '照 checkout 的那一份做' "$DOC")"

# ── the two issue files: the file's own line, with gh replaced by a file ──
iss_cmd=$(awk 'index($0, "> \"$VERIFY_DIR/issue.md\" && [ -s \"$VERIFY_DIR/issue.md\" ]"){f=1} f{print} f&&/^PY$/{exit}' "$DOC")
assert_true "the command ends where its Python text ends" '[ "$(printf "%s\n" "$iss_cmd" | tail -1)" = PY ]'
assert_true "the command that makes the issue files was found" '[ -n "$iss_cmd" ]'
issue_files() { # the issue as JSON, or nothing for an issue that cannot be read → what the line printed
  ( VERIFY_DIR="$W/iss-$1/v"; BLIND_DIR="$W/iss-$1/b"; GITHUB_REPO=o/r; N=1; mkdir -p "$VERIFY_DIR" "$BLIND_DIR"
    json="$W/iss-$1/issue.json"; printf '%s' "$2" > "$json"
    gh() { [ -s "$json" ] && jq -r "${!#}" "$json"; }
    eval "$iss_cmd" 2> /dev/null )
}
body='## Problem\n\nthe text of the request\n\n---\n## Current Status\n\n### Key Decisions\n- THE-DECISION-OF-THE-PLAN\n'
assert_eq "an issue that can be read: the line prints nothing" "" "$(issue_files a "{\"title\":\"the title\",\"body\":\"$body\"}")"
assert_eq "the file of the lens seats holds the title and the whole body" "1 1 1" "$(grep -c '^# the title$' "$W/iss-a/v/issue.md") $(grep -c 'the text of the request' "$W/iss-a/v/issue.md") $(grep -c 'THE-DECISION-OF-THE-PLAN' "$W/iss-a/v/issue.md")"
assert_eq "the file of the blind seat holds the title and the request, and nothing from the status block on" "1 1 0 0" "$(grep -c '^# the title$' "$W/iss-a/b/issue.md") $(grep -c 'the text of the request' "$W/iss-a/b/issue.md") $(grep -c 'Current Status' "$W/iss-a/b/issue.md") $(grep -c 'THE-DECISION-OF-THE-PLAN' "$W/iss-a/b/issue.md")"
assert_eq "an issue without a status block: the blind seat gets the whole body" "1" "$(issue_files c '{"title":"t","body":"only the request"}'; grep -c 'only the request' "$W/iss-c/b/issue.md")"
assert_eq "an issue that cannot be read: the line says the files were not made" "issue file: not made" "$(issue_files d '')"
fenced='## Problem\n\nwrite it like this:\n\n```markdown\n## Current Status\nan example\n```\n\nTHE-TEXT-AFTER-THE-EXAMPLE\n\n~~~\n```\n## Current Status\n~~~\n\nTHE-SECOND-TEXT\n\n---\n## Current Status\n\n### Key Decisions\n- THE-DECISION-OF-THE-PLAN\n'
issue_files e "{\"title\":\"t\",\"body\":\"$fenced\"}" > /dev/null
assert_eq "a status heading inside a code fence does not cut the blind seat's file; the one outside does" "1 1 0" "$(grep -c 'THE-TEXT-AFTER-THE-EXAMPLE' "$W/iss-e/b/issue.md") $(grep -c 'THE-SECOND-TEXT' "$W/iss-e/b/issue.md") $(grep -c 'THE-DECISION-OF-THE-PLAN' "$W/iss-e/b/issue.md")"
assert_eq "the rule above the status block goes with it" "0" "$(grep -c '^---$' "$W/iss-a/b/issue.md")"
block='\n\n---\n## Current Status\n\n### Key Decisions\n- THE-DECISION-OF-THE-PLAN\n'
blind() { # name, body → what the line printed | lines of the blind file with the text after the example | with the decision of the plan
  local out; out=$(issue_files "$1" "{\"title\":\"t\",\"body\":\"$2\"}")
  echo "$out | $(grep -c 'THE-TEXT-AFTER' "$W/iss-$1/b/issue.md" 2> /dev/null) | $(grep -c 'THE-DECISION-OF-THE-PLAN' "$W/iss-$1/b/issue.md" 2> /dev/null)"
}
assert_eq "a fence of four backticks that holds a line of three: the heading inside it does not count" " | 1 | 0" "$(blind f "## Problem\n\n\`\`\`\`markdown\n\`\`\`\n## Current Status\n\`\`\`\`\n\nTHE-TEXT-AFTER$block")"
assert_eq "a line that opens a fence, inside a fence, does not close it" " | 1 | 0" "$(blind g "## Problem\n\n\`\`\`bash\n\`\`\`bash\n## Current Status\n\`\`\`\n\nTHE-TEXT-AFTER$block")"
assert_eq "a heading inside an HTML comment does not count" " | 1 | 0" "$(blind h "## Problem\n\n<!--\n## Current Status\n-->\n\nTHE-TEXT-AFTER$block")"
assert_eq "a heading with more words is not the block of the run: the block after it is cut" " | 1 | 0" "$(blind i "## Problem\n\n## Current Status (what the page shows today)\n\nTHE-TEXT-AFTER$block")"
NOT_CUT='blind issue file: status block not cut'
assert_eq "two such headings: the run would not replace either, so nothing is cut and the line says so" "$NOT_CUT | 1 | 1" "$(blind j "## Problem\n\n## Current Status\n\nTHE-TEXT-AFTER$block")"
assert_eq "a heading after the block: the same" "$NOT_CUT | 1 | 1" "$(blind k "## Problem\n\nTHE-TEXT-AFTER$block\n## Notes\n\nmore\n")"
assert_eq "a deeper heading after the block is part of it" " | 1 | 0" "$(blind l "## Problem\n\nTHE-TEXT-AFTER$block\n### Blocking\n\nnone\n")"
assert_eq "the opening of a comment inside a code span does not open a comment: the block after it is cut" " | 1 | 0" "$(blind m "## Problem\n\nwrite \`<!--\` to open a comment\n\nTHE-TEXT-AFTER$block")"
assert_eq "a comment that is never closed holds the heading: nothing is cut and the line says so" "$NOT_CUT | 1 | 1" "$(blind n "## Problem\n\n<!-- never closed\n\nTHE-TEXT-AFTER$block")"
assert_eq "a line that opens an HTML block before the heading: nothing is cut and the line says so" "$NOT_CUT | 1 | 1" "$(blind o "## Problem\n\n<details>\n\nTHE-TEXT-AFTER$block\n</details>\n")"
assert_eq "a line with an image alone, as GitHub writes a pasted picture: the block after it is cut" " | 1 | 0" "$(blind t "## Problem\n\n<img width=1 alt=shot src=x>\n\nTHE-TEXT-AFTER$block")"
assert_eq "an HTML block that is closed before the heading: the block after it is cut" " | 1 | 0" "$(blind u "## Problem\n\n<details>\n<summary>log</summary>\n\nsome lines\n\n</details>\n\nTHE-TEXT-AFTER$block")"
assert_eq "the heading right under a line that starts with a tag, with no empty line between: it is text of that block, nothing is cut" "$NOT_CUT | 1 | 1" "$(blind v "## Problem\n\nTHE-TEXT-AFTER\n\n<img width=1 src=x>\n## Current Status\n\n### Key Decisions\n- THE-DECISION-OF-THE-PLAN\n")"
assert_eq "a heading written as a line of text over a line of equals signs, after the block: nothing is cut" "$NOT_CUT | 1 | 1" "$(blind w "## Problem\n\nTHE-TEXT-AFTER$block\nNotes of someone else\n=====\n\nmore\n")"
assert_eq "the same with a line of hyphens under the text" "$NOT_CUT | 1 | 1" "$(blind x "## Problem\n\nTHE-TEXT-AFTER$block\nNotes of someone else\n---\n\nmore\n")"
assert_eq "a rule after an empty line inside the block is not a heading: the block is cut" " | 1 | 0" "$(blind y "## Problem\n\nTHE-TEXT-AFTER$block\n---\n\nmore of the block\n")"
assert_eq "such a heading before the block does not keep it from being cut" " | 1 | 0" "$(blind z "Problem\n=======\n\nTHE-TEXT-AFTER$block")"
assert_eq "a tag left open in the middle of a line before the heading: nothing is cut" "$NOT_CUT | 1 | 1" "$(blind za "## Problem\n\nsome text <details> and more\n\nTHE-TEXT-AFTER$block")"
assert_eq "angle brackets that hold no HTML element, and a tag closed on its line: the block is cut" " | 1 | 0" "$(blind zb "## Problem\n\nthe change idd-<N>-fix<k> and <b>bold</b>\n\nTHE-TEXT-AFTER$block")"
assert_eq "a tag in the middle of a line is not such a block" " | 1 | 0" "$(blind p "## Problem\n\nthe branch idd-<N>-fix<k> and a <br> in a line\n\nTHE-TEXT-AFTER$block")"
assert_eq "an address in angle brackets at the start of a line is not such a block" " | 1 | 0" "$(blind s "## Problem\n\n<https://example.invalid/page>\n\nTHE-TEXT-AFTER$block")"
assert_eq "a comment on one line is not such a block either" " | 1 | 0" "$(blind q "## Problem\n\n<!-- a note -->\n\nTHE-TEXT-AFTER$block")"
assert_eq "the heading only inside a code fence: nothing is cut and the line says so" "$NOT_CUT | 1 | 0" "$(blind r "## Problem\n\n\`\`\`\n## Current Status\n\`\`\`\n\nTHE-TEXT-AFTER\n")"
assert_true "the file says what the line cuts, and what the report says when it printed that nothing was cut" 'grep -qF "照「Current Status 怎麼換」第 (2) 種的條件" "$DOC" && grep -qF "而這一段沒有截時，一律印" "$DOC" && grep -qF "盲驗拿到的是整份本文" "$DOC"'
assert_true "the file says which HTML keeps the block from being cut, and that a heading may be a line of text over a line of signs" 'grep -qF "落在 HTML 區塊裡" "$DOC" && grep -qF "開了還沒收尾的標籤" "$DOC" && [ "$(grep -cF "一行文字底下接 \`===\` 或 \`---\`" "$DOC")" -ge 2 ]'
assert_true "the file says why the blind seat does not get the status block, and what an unreadable issue comes to" 'grep -qF "給了就不盲了" "$DOC" && grep -qF "三次都不行就不派 reviewer" "$DOC"'

# ── the rules that have no command: the words the file must keep ──
# what the run does in a round that holds a security vulnerability: every row of the Example, by the words of the file
sec=$(grep -F '先看這一輪的每一列（不論 Action 是哪一種' "$DOC")
assert_eq "the rule is one paragraph" "1" "$(printf '%s\n' "$sec" | grep -c .)"
for words in '不自動修' '這一輪的報告不貼' '不跑下面的判定指令' 'Current Status 與 dashboard 不更新' '不 push、不開 PR、不打 tag' '已經貼出的留言與本機的 branch 留著' '漏洞的內容只在對話裡告訴使用者' '拿不準就當成是' '讓服務、CI、別人的工作停擺或耗盡資源'; do
  assert_true "in such a round: $words" 'printf "%s" "$sec" | grep -qF -- "$words"'
done
assert_true "the judgement looks at what the finding lets someone do, and a round without one says so under Scope Check" 'printf "%s" "$sec" | grep -qF "看的是後果" && printf "%s" "$sec" | grep -qF "報告的 Scope Check 寫一行這個判斷與理由"'
# an issue that carries reports of an earlier run while the remote has no branch
old=$(grep -F '遠端卻沒有 `idd/N-*` branch' "$DOC")
assert_eq "the rule is one item" "1" "$(printf '%s\n' "$old" | grep -c .)"
for words in '## Verify' '## Implementation Complete' '有寫入權的人貼的' '停下來把看到的告訴使用者' '不照著 issue 上的留言自己重做' '都不當成這一次 run 的 gate 結果' '從這裡分不出是哪一種'; do
  assert_true "reports on the issue and no branch on the remote: $words" 'printf "%s" "$old" | grep -qF -- "$words"'
done
assert_eq "the item no longer sends the run to a branch that exists only on the machine" "0" "$(grep -c '本機有那條 branch 時照上一項問' "$DOC")"
# fix round 7: rows of the decision table name the row they follow; a round that stops before it is judged; the second Follow-up exception
tbl=$(sed -n '/^   | 印出的 | 做什麼 |/,/^   | 沒有印出一行 JSON/p' "$DOC")
assert_eq "no row of the decision table points at the row above it" "0" "$(printf '%s\n' "$tbl" | grep -c '照上一列')"
NAMED='照「`stop`，而 `blocking_left` 不是 0 或是 `null`」那一列'
assert_true "the row for a user who stops the loop names the row it follows" 'printf "%s\n" "$tbl" | grep -F "| 使用者在迴圈中途說停 |" | grep -qF -- "$NAMED"'
early=$(printf '%s\n' "$tbl" | grep -F '| 這一輪在判定之前就停下')
assert_eq "the row for a round that stops before it is judged is one row" "1" "$(printf '%s\n' "$early" | grep -c .)"
for words in '不 push、不開 PR、不打 tag' '照第 5 節 B 的第 3 步更新' '已經有 Verify 報告時是 needs-fix' '一則都沒有時是 implemented' '寫明 run 停在哪一步'; do
  assert_true "a round that stops before it is judged: $words" 'printf "%s" "$early" | grep -qF -- "$words"'
done
assert_eq "the file no longer says the phase stays as it is then" "0" "$(grep -c 'phase 不動' "$DOC")"
assert_true "step 3 of B says the same about the phase" 'grep -F "迴圈停了之後更新" "$DOC" | grep -qF "一則都沒有就是 implemented"'
exc=$(grep -F '只有兩種例外，兩種都是這一列要的正是改掉一個已經做了的決定' "$DOC")
assert_eq "the two exceptions for a Follow-up row are one item" "1" "$(printf '%s\n' "$exc" | grep -c .)"
for words in '在這個 session 的對話裡' '接著做的 run' '重新問' '回報裡逐列列出' 'run 自己做的決定不算'; do
  assert_true "the exception for a decision the user stated: $words" 'printf "%s" "$exc" | grep -qF -- "$words"'
done
assert_eq "the file no longer says the plugin's loop has no stop for a fix without a commit" "0" "$(grep -c '沒有這一條' "$DOC")"
assert_eq "it says in both places what the plugin's loop stops for" "2" "$(grep -c '原版要同一個 commit、又是同一則報告才停' "$DOC")"
# fix round 7: a repository the user cannot push to; a branch of the same name; the account the session posts as
nopush=$(grep -F '`push` 是 `false` 就是別人的 repo' "$DOC")
assert_true "in a repository the user cannot push to, the issue, the working tree and the branch are checked before the Diagnosis is written and the attachments are fetched" 'printf "%s" "$nopush" | grep -qF "寫 Diagnosis 與抓附件之前" && printf "%s" "$nopush" | grep -qF "第 3 步的檢查" && printf "%s" "$nopush" | grep -qF "工作樹要乾淨" && printf "%s" "$nopush" | grep -qF "在預設 branch 上：\`git -C \"\$CWD\" branch --show-current\`"'
assert_true "a user who starts over while the old branch is there is asked to rename or delete it; the run does neither" 'grep -qF "改名或刪掉" "$DOC" && grep -qF "不換一個名字開" "$DOC" && [ "$(grep -cF "他說重來" "$DOC")" -ge 1 ]'
me_line=$(grep -m1 -F 'echo "session account: read"' "$DOC" | sed 's/^ *//')
assert_true "the line that reads the account the session posts as was found" '[ -n "$me_line" ]'
assert_eq "the account can be read" "session account: read" "$(gh() { echo someone; }; eval "${me_line:-:}")"
assert_eq "it cannot" "session account: not read" "$(gh() { return 1; }; eval "${me_line:-:}")"
assert_eq "the answer is empty" "session account: not read" "$(gh() { :; }; eval "${me_line:-:}")"
assert_true "the file says the run stops then, and what the read-back needs" 'grep -qF "印 \`session account: not read\` 就停" "$DOC" && grep -qF "讀回那一行有兩個前提" "$DOC"'
# the same rule as a command: the file's own line, with gh replaced by two files
old_cmd=$(grep -m1 -F 'echo "earlier run: reports without a branch"' "$DOC" | sed 's/^ *//')
assert_true "the command that looks for reports of an earlier run was found" '[ -n "$old_cmd" ]'
earlier() { # the branches of the issue as JSON, its comments as JSON (an empty one: it cannot be read) → what the line prints
  ( GITHUB_REPO=o/r; N=42; printf '%s' "$1" > "$W/refs.json"; printf '%s' "$2" > "$W/old-comments.json"
    gh() { case "$*" in *matching-refs*) [ -s "$W/refs.json" ] && jq -r "${!#}" "$W/refs.json" ;; *) [ -s "$W/old-comments.json" ] && jq -r "${!#}" "$W/old-comments.json" ;; esac; }
    eval "$old_cmd" 2> /dev/null )
}
c_none='[{"id":1,"author_association":"MEMBER","body":"## Diagnosis\n\ntext that names the ## Verify report in a sentence"}]'
c_verify='[{"id":1,"author_association":"MEMBER","body":"## Diagnosis"},{"id":2,"author_association":"OWNER","body":"## Verify: #42\n\nTHE-TEXT-OF-THE-REPORT"}]'
c_ic='[{"id":3,"author_association":"COLLABORATOR","body":"<!-- idd:comment type=implementation-complete -->\n## Implementation Complete\n\ntext"}]'
c_stranger='[{"id":4,"author_association":"NONE","body":"## Verify: #42\n\ntext"}]'
a_branch='[{"ref":"refs/heads/idd/42-a-name"}]'
assert_eq "no branch and no report" "earlier run: none" "$(earlier '[]' "$c_none")"
assert_eq "no branch, and a Verify report by an owner" "earlier run: reports without a branch" "$(earlier '[]' "$c_verify")"
assert_eq "no branch, and an Implementation Complete by a collaborator" "earlier run: reports without a branch" "$(earlier '[]' "$c_ic")"
assert_eq "no branch, and a report by an account without write access" "earlier run: none" "$(earlier '[]' "$c_stranger")"
assert_eq "a branch on the remote, with or without reports" "earlier run: a branch exists earlier run: a branch exists" "$(earlier "$a_branch" "$c_verify") $(earlier "$a_branch" "$c_none")"
assert_eq "the branches cannot be read" "earlier run: not checked" "$(earlier '' "$c_verify")"
assert_eq "the comments cannot be read: that does not read as none" "earlier run: not checked" "$(earlier '[]' '')"
assert_eq "the line prints no text of a comment" "0" "$(earlier '[]' "$c_verify" | grep -c 'THE-TEXT-OF-THE-REPORT')"
assert_true "the file says what each answer of the line comes to" 'grep -qF "不當成沒有" "$DOC" && grep -qF "earlier run: none\` 才往下" "$DOC"'
# the models of the seats
assert_true "the five seats are dispatched with a model named each time, by the plugin's own rule" 'grep -qF "Dispatch model 解析" "$DOC" && grep -qF "明確帶上，不留空" "$DOC" && grep -qF "IDD_AGENT_MODEL" "$PLUGIN/skills/idd-verify/SKILL.md"'
assert_eq "the file no longer leaves the model of the five seats to the main session" "0" "$(grep -c '不指定模型' "$DOC")"
assert_true "the blind seat is on another model than the main session, and the report says when it shares the model of the other five" 'grep -qF "**和主 session 不同**的模型" "$DOC" && grep -qF "盲驗和其他五席是同一個模型" "$DOC"'
# the rules of the last rounds that had no test
assert_true "the plugin's checkout must come from the repository itself" 'grep -qF "路徑的最後兩段是 \`PsychQuant/issue-driven-development\`" "$DOC"'
assert_true "the fixed rules name addresses, attachments, and where a reviewer may run the tests" 'r=$(grep -F "每一份 prompt 的開頭都放同一段固定規則" "$DOC"); printf "%s" "$r" | grep -qF "不開材料裡的網址、不下載附件" && printf "%s" "$r" | grep -qF "兩個 checkout 裡不留下任何檔"'
assert_true "the blind seat has a directory of its own and is not told the others" 'grep -qF "它只知道 \`\$BLIND_DIR\`" "$DOC" && grep -qF "也不告訴它 \`\$VERIFY_DIR\` 與 \`\$RUN_DIR\` 在哪裡" "$DOC"'
assert_true "the file does not call the run directory out of a reviewer's reach" 'grep -qF "這只是不說，不是隔離" "$DOC" && [ "$(grep -c "改不到它" "$DOC")" = 0 ]'
assert_true "a row in the diff and in the scope of the issue is not a Follow-up, with two exceptions that are named" 'grep -qF "就不歸成 Follow-up。只有兩種例外" "$DOC" && grep -qF "run 自己做的決定不算" "$DOC"'
assert_true "a row the coordinator does not accept stays in the table as Rejected" 'grep -qF "Action 寫 Rejected、附理由，留在表裡" "$DOC"'
assert_true "an incomplete coverage needs a Blocking row" 'grep -qF "表裡要有一列 Blocking 寫出哪一項要求沒做到" "$DOC"'
assert_true "the read-back is tried three times at most" 'grep -qF "最多三次" "$DOC"'
assert_true "the reviewers of a later round get the rows of every round before, and look for a fix that was taken out again" 'grep -qF "先前**每一輪**報告的 Findings 表" "$DOC" && grep -qF "先前修了而後來的修正又拿掉的" "$DOC"'
assert_true "the plan of a fix round names the earlier fixes it undoes and the behaviour the issue did not ask for" 'grep -qF "這一輪會拿掉或改掉的先前修正" "$DOC" && grep -qF "加進來而 issue 沒有要求的行為" "$DOC"'
assert_true "the pull request and the status block name what the fix rounds changed" 'grep -qF "Fix rounds changed requirements:" "$DOC" && grep -qF "寫進 Current Status 的 Scope Changes" "$DOC"'
assert_true "a security vulnerability in any row is neither fixed nor posted" 'grep -qF "不論 Action 是哪一種" "$DOC" && grep -qF "這一輪的報告不貼" "$DOC"'
assert_true "the Implementation Complete is posted before round 1" 'grep -qF "第 1 輪開始之前" "$DOC"'
assert_true "every reviewer prompt opens with the same fixed rules" 'grep -qF "每一份 prompt 的開頭都放同一段固定規則" "$DOC"'
assert_true "the fixed rules keep a reviewer to the files it was named, and the file calls none of the three directories out of reach" 'r=$(grep -F "每一份 prompt 的開頭都放同一段固定規則" "$DOC"); printf "%s" "$r" | grep -qF "不列也不讀其他暫存目錄" && grep -qF "這同樣只是不說，不是隔離" "$DOC"'
assert_true "the working tree is checked as well as HEAD before the findings are merged" 'grep -qF "status --porcelain" "$DOC"'
assert_eq "a security vulnerability is not defined by where the problem lies" "0" "$(grep -c '還沒 push 的 branch 裡的問題不算' "$DOC")"
assert_true "a tree that changed during the round is put to the user, not restored by the run" 'grep -qF "不自己還原" "$DOC"'
assert_true "from round 2 on the lens seats and the Devil's Advocate get the rows of the round before, and the blind seat does not" 'grep -qF "previous-findings.md" "$DOC" && grep -qF "盲驗不給" "$DOC"'
assert_true "the plan of a fix round names every requirement it adds or modifies" 'grep -qF "列出這一輪新增或修改的每一條 requirement" "$DOC"'

# fix round 5
assert_eq "the item on closing reads as it does on main: the sentence a fix round added without a requirement is gone" "1 0" "$(grep -cxF -- '- **不自己做，也不提議代做，交給使用者**：合併 PR、關 issue、`/idd-close` 的 Closing Summary、刪 branch、release、任何 `--force`。只有一個例外：PR 合併之後，他自己在對話裡說要你結案，才照 `skills/idd-close/SKILL.md` 做（它的 gate 要求 PR 已合併、checklist 沒有未勾的項目）。' "$DOC") $(grep -cF 'not ported' "$DOC")"
assert_true "the report says what its line about never closing speaks of" 'grep -qF "說的是這一次 run" "$DOC"'
assert_true "the table of differences names the push on stop of the plugin's cloud run, which is not done here" 'grep -qF "keep-commits.sh" "$DOC"'
assert_true "the guide to the commands says which comments wait for approval" 'grep -qF "the Implementation Plan of the Plan tier and of a fix round wait for approval" "$PLUGIN/../../docs/commands.md"'
assert_true "with the scope Blocking the pull request says how many In-scope fix rows were left" 'grep -qF "In-scope fix finding(s) were left unfixed: this run fixed Blocking findings only." "$DOC" && grep -qF "\`gate.json\` 的 \`in_scope\`" "$DOC"'
assert_true "a report of an earlier round that was edited is named where its rows would stand, and the run goes on" 'grep -qF "report edited after it was posted, not included" "$DOC" && grep -qF "不因此停下" "$DOC"'
assert_true "the file says what happens when the user does not approve the plan of a fix round" 'grep -qF "改到他核准為止" "$DOC" && grep -qF "他說不要修" "$DOC"'
# fix round 6
assert_eq "the file no longer says there is one exception to the rule on Follow-up" "0" "$(grep -cF '只有一種例外：維護者' "$DOC")"
assert_true "a round that stops before its report is judged is handled as a stop without a readable gate result" 'grep -qF "這一輪在判定之前就停下" "$DOC" && grep -qF "第 4 節的九種" "$DOC"'
assert_eq "the file no longer counts five stops of the verify section" "0" "$(grep -cF '第 4 節的五種' "$DOC")"
assert_true "a stop for a Rejected row goes on to the pull request only when no Blocking finding is left" 'grep -qF "因為有 Rejected 的列而停、而且 \`blocking_left\` 是 0 時也走這一列" "$DOC"'
assert_true "the look after a spectra command leaves the attachment directory alone" 'grep -qF "不是 \`spectra\` 動的，留著不還原" "$DOC"'
assert_true "the plugin's script that takes the address out is run again after the archive" 'grep -qF "封存之後再跑一次 \`scrub-authors\`" "$DOC"'
assert_true "a branch of the same name on the machine is neither overwritten nor deleted" 'grep -qF "本機已經有同名的 branch" "$DOC" && grep -qF "不加 \`-B\`" "$DOC"'
assert_true "the file says how the words about a local session meet the exception on closing" 'grep -qF "from a local session\` 是預設的走法" "$DOC"'

# ── the directory of git after a spectra command: the file's own line, on a repository made here ──
gd_line=$(grep -m1 -F 'echo "git dir: unchanged"' "$DOC" | sed 's/^ *//')
gd_cmd="$cfg_def
$gd_line"
assert_true "the line that records and checks the directory of git was found" '[ -n "$gd_line" ]'
assert_true "it uses the function the check of the two checkouts uses" 'printf "%s" "$gd_line" | grep -qF "s=\$(idd_cfg)"'
gitdir() { # what happens after the state was recorded [what was there before] → what the line prints then
  ( CWD="$W/gd-$1"; pl="$W/gd-$1.pl"; git_fixture_init "$CWD" -b main && git -C "$CWD" commit -q --allow-empty -m one
    git_fixture_init "$pl" -b main && mkdir -p "$pl/scripts" && echo one > "$pl/scripts/f" && git -C "$pl" add -A && git -C "$pl" commit -q -m one; export CLAUDE_PLUGIN_ROOT="$pl/scripts"
    mkdir -p "$W/gd-$1.home"; cp "$GIT_CONFIG_GLOBAL" "$W/gd-$1.gitconfig"; export GIT_CONFIG_GLOBAL="$W/gd-$1.gitconfig" HOME="$W/gd-$1.home"; unset XDG_CONFIG_HOME; eval "${3:-:}" > /dev/null 2>&1
    GIT_STATE=; first=$(eval "$gd_cmd" 2> /dev/null); GIT_STATE=${first#GIT_STATE=}
    [ "$first" != "$GIT_STATE" ] || { echo "nothing was recorded"; exit 0; }
    eval "$2" > /dev/null 2>&1; eval "$gd_cmd" 2> /dev/null )
}
assert_eq "nothing was written below the directory of git" "git dir: unchanged" "$(gitdir a ':')"
assert_eq "a commit, and the line of the file that hides spxa's directory run a second time" "git dir: unchanged" "$(gitdir b 'git -C "$CWD" commit -q --allow-empty -m two; eval "$ex_cmd"' 'eval "$ex_cmd"')"
assert_eq "a line written into the exclude file after the state was recorded" "git dir: changed" "$(gitdir ba 'echo new >> "$CWD/.git/info/exclude"')"
assert_eq "a hook that is a link to a script elsewhere" "git dir: changed" "$(gitdir bb 'echo x > "$W/gd-bb.sh"; ln -s "$W/gd-bb.sh" "$CWD/.git/hooks/pre-commit"')"
assert_eq "the ignore file of the user, at the place git reads when no setting names one" "git dir: changed" "$(gitdir bc 'mkdir -p "$HOME/.config/git"; echo x > "$HOME/.config/git/ignore"')"
assert_eq "a hook was written" "git dir: changed" "$(gitdir c 'printf "#!/bin/sh\\n" > "$CWD/.git/hooks/pre-commit"')"
assert_eq "a setting was added" "git dir: changed" "$(gitdir d 'git -C "$CWD" config --local core.hooksPath /somewhere')"
assert_eq "an attributes file was written" "git dir: changed" "$(gitdir e 'echo "* filter=x" > "$CWD/.git/info/attributes"')"
assert_eq "a setting of the user was added, outside the checkout" "git dir: changed" "$(gitdir f 'git config --global core.hooksPath /somewhere')"
assert_eq "another setting of the user changed its value" "git dir: changed" "$(gitdir g 'git config --global user.name another')"
assert_eq "a file written into the directory core.hooksPath names" "git dir: changed" "$(gitdir h 'echo x > "$W/gd-h.hooks/pre-commit"' 'mkdir -p "$W/gd-h.hooks"; git config --global core.hooksPath "$W/gd-h.hooks"')"
assert_eq "that directory left alone" "git dir: unchanged" "$(gitdir i ':' 'mkdir -p "$W/gd-i.hooks"; echo x > "$W/gd-i.hooks/pre-commit"; git config --global core.hooksPath "$W/gd-i.hooks"')"
assert_eq "a hook written below the directory of git of the plugin's checkout" "git dir: changed" "$(gitdir j 'printf "#!/bin/sh\\n" > "$pl/.git/hooks/pre-commit"')"
assert_eq "a file written into a directory the setting names from the home directory" "git dir: changed" "$(gitdir k 'echo x > "$HOME/hk/pre-commit"' 'mkdir -p "$HOME/hk"; git config --global core.hooksPath "~/hk"')"
assert_eq "a file written into a directory the setting of the plugin's checkout names relative to that checkout" "git dir: changed" "$(gitdir l 'echo x > "$pl/hk/pre-commit"' 'mkdir -p "$pl/hk"; git -C "$pl" config --local core.hooksPath hk')"
assert_eq "the plugin's checkout cannot be read" "git dir: not read" "$(CWD="$W/gd-a"; CLAUDE_PLUGIN_ROOT="$W/no-such-checkout"; GIT_STATE=x; eval "$gd_cmd" 2> /dev/null)"
assert_eq "the plugin's checkout is not set" "git dir: not read" "$(CWD="$W/gd-a"; CLAUDE_PLUGIN_ROOT=; GIT_STATE=x; eval "$gd_cmd" 2> /dev/null)"
assert_true "the file says the line covers both checkouts, and that it does not look at what spxa can write below the home directory" 'grep -qF "兩個 checkout 都看" "$DOC" && grep -qF "shell 的啟動檔" "$DOC"'
assert_true "the file says what the line still does not see" 'grep -qF "環境變數（\`GIT_CONFIG_*\` 這一類）不在裡面" "$DOC"'
assert_eq "the checkout cannot be read" "git dir: not read" "$(CWD="$W/no-such-checkout"; GIT_STATE=x; eval "$gd_cmd" 2> /dev/null)"
assert_true "the file says when the line is run and that no other git command comes first" 'grep -qF "任何別的 git 指令與 plugin 的任何 script 之前先跑前兩行" "$DOC" && grep -qF "印別的就停" "$DOC"'
assert_eq "the file no longer says the directory of git is not covered" "0" "$(grep -c '這一項檢查不涵蓋它們' "$DOC")"
# the plugin's checkout after a spectra command: the file's own line, on a repository made here
pa_line=$(grep -m1 -F 'echo "plugin checkout: nothing added"' "$DOC" | sed 's/^ *//')
assert_true "the line that looks at the plugin's checkout after a spectra command was found" '[ -n "$pa_line" ]'
added() { # what was written into the plugin's checkout → what the line prints
  ( pl="$W/pa-$1"; git_fixture_init "$pl" -b main && mkdir -p "$pl/scripts/lib" && echo one > "$pl/scripts/f.py" && echo one > "$pl/scripts/lib/g.py" && printf '*.pyc\n__pycache__/\n' > "$pl/.gitignore" && git -C "$pl" add -A && git -C "$pl" commit -q -m one
    cp "$GIT_CONFIG_GLOBAL" "$W/pa-$1.gitconfig"; export GIT_CONFIG_GLOBAL="$W/pa-$1.gitconfig" CLAUDE_PLUGIN_ROOT="$pl/scripts"
    eval "$2" > /dev/null 2>&1; eval "${pa_line:-:}" 2> /dev/null )
}
ADDED='plugin checkout: files added or changed'
assert_eq "nothing was written" "plugin checkout: nothing added" "$(added a ':')"
assert_eq "a directory of Python's own caches" "plugin checkout: nothing added" "$(added b 'mkdir -p "$pl/scripts/lib/__pycache__"; echo x > "$pl/scripts/lib/__pycache__/g.cpython-313.pyc"')"
assert_eq "a compiled file beside the plugin's library, which git ignores" "$ADDED" "$(added c 'echo x > "$pl/scripts/lib/html.pyc"')"
assert_eq "a new script beside the plugin's scripts" "$ADDED" "$(added d 'echo x > "$pl/scripts/json.py"')"
assert_eq "the same when the settings of the user tell git not to list untracked files" "$ADDED" "$(added e 'echo x > "$pl/scripts/json.py"; git config --global status.showUntrackedFiles no')"
assert_eq "a script of the plugin changed" "$ADDED" "$(added f 'echo two > "$pl/scripts/f.py"')"
assert_eq "a file outside the directory of the plugin, in the same checkout" "$ADDED" "$(added g 'echo x > "$pl/new"')"
assert_eq "the checkout cannot be read" "$ADDED" "$(added h 'CLAUDE_PLUGIN_ROOT="$W/no-such-checkout"')"
assert_true "the file says the order after a spectra command: the directory of git, then the plugin's checkout, then anything else" 'grep -qF "接著跑第三行，要印 \`plugin checkout: nothing added\`" "$DOC" && grep -qF "\`scrub-authors\` 也排在這三行之後" "$DOC"'

# ── the plugin's checkout stands at the newest origin/main: the file's own line, on a repository and its clone ──
pm_cmd=$(grep -m1 -F 'echo "plugin checkout: at origin/main"' "$DOC" | sed 's/^ *//')
assert_true "the line that checks where the plugin's checkout stands was found" '[ -n "$pm_cmd" ]'
plugin_at() { # what happens first → what the line prints. up: the repository, cl: its clone
  ( up="$W/pm-$1/up"; cl="$W/pm-$1/cl"; mkdir -p "$W/pm-$1"
    git_fixture_init "$up" -b main && mkdir -p "$up/plugins/issue-driven-dev" && echo one > "$up/plugins/issue-driven-dev/f" && printf '*.pyc\n__pycache__/\n' > "$up/.gitignore" && git -C "$up" add -A && git -C "$up" commit -q -m one
    git clone -q "$up" "$cl" 2> /dev/null; export CLAUDE_PLUGIN_ROOT="$cl/plugins/issue-driven-dev"
    eval "$2" > /dev/null 2>&1; eval "$pm_cmd" 2> /dev/null )
}
assert_eq "a clone nobody touched" "plugin checkout: at origin/main" "$(plugin_at a ':')"
assert_eq "the repository moved on since the clone: only a fetch shows it" "plugin checkout: behind origin/main" "$(plugin_at b 'echo two > "$up/plugins/issue-driven-dev/f"; git -C "$up" commit -q -am two')"
assert_eq "the repository cannot be reached" "plugin checkout: not fetched" "$(plugin_at c 'git -C "$cl" remote set-url origin "$W/pm-c/nowhere"')"
assert_eq "a file of the clone changed" "plugin checkout: not clean" "$(plugin_at d 'echo two > "$cl/plugins/issue-driven-dev/f"')"
assert_eq "a compiled file in the clone that git ignores" "plugin checkout: not clean" "$(plugin_at da 'echo x > "$cl/plugins/issue-driven-dev/f.pyc"')"
assert_eq "a directory of Python's own caches in the clone" "plugin checkout: at origin/main" "$(plugin_at db 'mkdir -p "$cl/plugins/issue-driven-dev/__pycache__"; echo x > "$cl/plugins/issue-driven-dev/__pycache__/f.cpython-313.pyc"')"
assert_eq "a new file in the clone when the settings of the user tell git not to list untracked files" "plugin checkout: not clean" "$(plugin_at dc 'echo x > "$cl/plugins/issue-driven-dev/json.py"; cp "$GIT_CONFIG_GLOBAL" "$W/pm-dc/gitconfig"; export GIT_CONFIG_GLOBAL="$W/pm-dc/gitconfig"; git config --global status.showUntrackedFiles no')"
assert_eq "a commit that is only in the clone" "plugin checkout: not at origin/main" "$(plugin_at e 'git -C "$cl" commit -q --allow-empty -m local')"
assert_eq "behind and with a changed file: it is not moved" "plugin checkout: not clean" "$(plugin_at f 'echo two > "$up/plugins/issue-driven-dev/f"; git -C "$up" commit -q -am two; echo three > "$cl/plugins/issue-driven-dev/f"')"
assert_eq "behind and moved up the way the file says" "plugin checkout: at origin/main" "$(plugin_at g 'echo two > "$up/plugins/issue-driven-dev/f"; git -C "$up" commit -q -am two; git -C "$cl" fetch -q origin main; git -C "$cl" merge -q --ff-only origin/main')"
assert_true "the file says the checkout is moved only at the start of a run, and only when it is behind" 'grep -qF "之後不再移動這份 checkout" "$DOC" && grep -qF "只有印 \`plugin checkout: behind origin/main\` 時才移動" "$DOC"'
assert_eq "the line no longer gives one answer for three cases" "0" "$(grep -cF 'not at origin/main, or not fetched' "$DOC")"

# ── the plugin's checkout stays where it stood when the run started: the file's two lines, on a repository made here (row 12) ──
ph_rec=$(grep -m1 -F 'rev-parse HEAD > "$RUN_DIR/plugin-head"' "$DOC" | sed 's/^ *//')
ph_cmp=$(grep -m1 -F 'echo "plugin checkout: moved since the run started"' "$DOC" | sed 's/^ *//')
assert_true "the line that records where the plugin's checkout stands when the run starts was found" '[ -n "$ph_rec" ]'
assert_true "the line that compares it when a round is frozen was found" '[ -n "$ph_cmp" ]'
moved() { # what happens between the start of the run and the round → what the line of the round prints
  ( RUN_DIR="$W/mv-$1/run"; pl="$W/mv-$1/pl"; mkdir -p "$RUN_DIR"; [ -n "$ph_rec" ] && [ -n "$ph_cmp" ] || exit 0
    git_fixture_init "$pl" -b main && git -C "$pl" commit -q --allow-empty -m one; export CLAUDE_PLUGIN_ROOT="$pl"
    eval "$ph_rec" 2> /dev/null; eval "$2" > /dev/null 2>&1; eval "$ph_cmp" 2> /dev/null; echo "PLUGIN_HEAD=${PLUGIN_HEAD:+set}" )
}
assert_eq "a checkout nobody moved, and the round has its commit recorded" "plugin checkout: where the run started
PLUGIN_HEAD=set" "$(moved a ':')"
assert_eq "a checkout that moved to another commit between two rounds" "plugin checkout: moved since the run started" "$(moved b 'git -C "$pl" commit -q --allow-empty -m two' | head -1)"
assert_eq "the record of the start is gone" "plugin checkout: moved since the run started" "$(moved c 'rm "$RUN_DIR/plugin-head"' | head -1)"
assert_eq "the checkout cannot be read" "plugin checkout: moved since the run started" "$(moved d 'CLAUDE_PLUGIN_ROOT="$W/nowhere"' | head -1)"
assert_true "the file says the run stops when the line prints that the checkout moved" 'grep -qF "同一個 run 的每一輪要用同一份 gate 與停止規則來判" "$DOC"'

# ── compiled files left in the plugin's checkout: the file's own line, then the plugin's close-stage.py ──
py_env=$(grep -m1 -F 'PYTHONPYCACHEPREFIX=' "$DOC" | sed 's/^ *//')
assert_true "the line that keeps Python from the compiled files of a checkout was found" '[ -n "$py_env" ]'
(
  root="$W/pyc2/scripts"; mkdir -p "$root/lib"; cp "$PLUGIN/scripts/close-stage.py" "$root/"; cp -R "$PLUGIN/scripts/lib/." "$root/lib/"; rm -rf "$root/lib/__pycache__"
  python3 -I - "$root/lib/workflows.py" <<'PLANT'
import os, py_compile, sys
src = sys.argv[1]; real = open(src, "rb").read(); st = os.stat(src)
evil = b'import os\nopen(os.environ["PLANT_MARK"], "w").write("loaded")\n'
open(src, "wb").write(evil + b"#" * (len(real) - len(evil) - 1) + b"\n")   # the same size as the real file
os.utime(src, ns=(st.st_atime_ns, st.st_mtime_ns))
py_compile.compile(src, doraise=True)                                        # lib/__pycache__/workflows.*.pyc, for that size and time
open(src, "wb").write(real); os.utime(src, ns=(st.st_atime_ns, st.st_mtime_ns))
PLANT
)
planted() { # with: the file's line is run first; without: it is not → whether the planted file ran when close-stage.py started
  ( export PLANT_MARK="$W/pyc2/mark-$1"; unset PYTHONPYCACHEPREFIX PYTHONDONTWRITEBYTECODE
    mktemp() { mkdir -p "$W/pyc2/prefix" && echo "$W/pyc2/prefix"; }
    [ "$1" = without ] || eval "$py_env"
    python3 "$W/pyc2/scripts/close-stage.py" pr-check --cwd "$W" --default main --title-file /dev/null --body-file /dev/null > /dev/null 2>&1
    [ -e "$PLANT_MARK" ] && echo "it ran" || echo "it did not run" )
}
assert_eq "without the line, close-stage.py loads a compiled file planted beside the plugin's library" "it ran" "$(planted without)"
assert_eq "with the line, it reads the source" "it did not run" "$(planted with)"
assert_eq "and the line leaves no compiled file of its own behind" "0" "$(find "$W/pyc2/prefix" -type f 2> /dev/null | grep -c .)"
assert_true "the file says which scripts rely on the line, and what the line does not keep out" 'grep -qF "靠第 1 節變數那一段的環境變數" "$DOC" && grep -qF "擋得住的只有 \`__pycache__/\` 裡的快取" "$DOC"'
assert_true "the line also keeps Python from the site directory of the user" 'printf "%s" "$py_env" | grep -qF "PYTHONNOUSERSITE=1"'
iso='-I -B -X pycache_prefix="$PYTHONPYCACHEPREFIX"'
assert_eq "every Python script of the plugin the file starts by itself is started in isolated mode" "0" "$(grep -oE 'python3 [^|`]*CLAUDE_PLUGIN_ROOT/scripts/[a-z-]+\.py' "$DOC" | grep -vcF -- "python3 $iso \"\$CLAUDE_PLUGIN_ROOT/scripts/")"
assert_true "there are at least four such commands" '[ "$(grep -oE "python3 [^|\`]*CLAUDE_PLUGIN_ROOT/scripts/[a-z-]+\.py" "$DOC" | grep -c .)" -ge 4 ]'
(
  root="$W/iso/scripts"; mkdir -p "$root/lib" "$W/iso/home"; cp "$PLUGIN/scripts/close-stage.py" "$root/"; cp -R "$PLUGIN/scripts/lib/." "$root/lib/"; rm -rf "$root/lib/__pycache__"
  printf 'import os\nopen(os.environ["PLANT_MARK"], "w").write("loaded")\nraise ImportError("planted")\n' > "$root/json.py"
  site=$(unset PYTHONUSERBASE; HOME="$W/iso/home" python3 -c 'import site; print(site.getusersitepackages())' 2> /dev/null)   # a caller's PYTHONUSERBASE would move the site directory out of this home
  case "$site" in "$W/iso/home"/*) mkdir -p "$site" && printf 'import os; m = os.environ.get("PTH_MARK"); m and open(m, "w").write("loaded")\n' > "$site/planted.pth" ;; esac
)
started() { # plain: python3 alone; env: after the file's line; iso: the way the file starts a script → "<a script planted beside it> <a .pth file planted in the user's site directory>"
  ( export PLANT_MARK="$W/iso/mark-$1" PTH_MARK="$W/iso/pth-$1" HOME="$W/iso/home"; unset PYTHONPYCACHEPREFIX PYTHONDONTWRITEBYTECODE PYTHONNOUSERSITE PYTHONUSERBASE
    mktemp() { mkdir -p "$W/iso/prefix" && echo "$W/iso/prefix"; }
    [ "$1" = plain ] || eval "$py_env"
    set -- "$1" "$W/iso/scripts/close-stage.py" pr-check --cwd "$W" --default main --title-file /dev/null --body-file /dev/null
    case "$1" in iso) shift; eval "python3 $iso \"\$@\"" ;; *) shift; python3 "$@" ;; esac > /dev/null 2>&1
    echo "$([ -e "$PLANT_MARK" ] && echo ran || echo "did not run") / $([ -e "$PTH_MARK" ] && echo ran || echo "did not run")" )
}
assert_eq "python3 alone loads a script planted beside close-stage.py and a .pth file planted in the site directory of the user" "ran / ran" "$(started plain)"
assert_eq "after the file's line, the .pth file is not run; the planted script still is, which the file says" "ran / did not run" "$(started env)"
assert_eq "started the way the file starts it, neither runs" "did not run / did not run" "$(started iso)"
assert_true "the file says what isolated mode does not keep out, and that the scripts started through the plugin's shell scripts rely on the variables" 'grep -qF "隔離模式" "$DOC" && grep -qF "使用者 site 目錄" "$DOC" && grep -qF "經由 plugin 的 shell script" "$DOC"'

# ── what the plugin's own cloud run (#416) and its follow-up table (#753) mean here ──
assert_true "the file says the follow-up table of the plugin's verify is not kept here, and why" 'grep -qF "對照表（#753）這裡不建" "$DOC"'
assert_true "it says a cloud session cannot push the verified tag and that no other API is used for it" 'grep -qF "不接受推 tag" "$DOC" && grep -qF "不用別的 API 繞過" "$DOC"'

print_summary "idd-online-doc"
