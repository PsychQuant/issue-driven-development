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
# spec-example: idd-online / which attachments the command lists
# spec-example: idd-online / how the gate reads a report that proposes corrections
# spec-example: idd-online / when the pull request may say ready to merge
# spec-example: idd-online / what the comparison of the two copies prints
# spec-example: idd-online / which report lines the gate cannot read past
#
# Nothing loads this file: people save it as their own skill. What it copies from the plugin (the branch name, the pull
# request text, the paths and the Diagnosis sections) can therefore drift without anyone seeing it. This suite takes the
# privacy line, the pull request query, the branch name, the fix-loop commands (read-back, decision, ready to merge), the attachment command, the comparison of the two copies and the spectra link out of the file and runs them, and compares what is copied with the place it was copied from.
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
         '/idd-all will not merge this PR; a person decides.' '✓ idd-all complete (PR mode, --review)'; do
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
ready_cmd=$(grep -m1 -F "python3 -I -c 'import json, sys; g = json.load(open(sys.argv[1]))" "$DOC" | sed 's/^ *//')
assert_true "the command that reads the report back was found" '[ -n "$read_cmd" ]'
assert_true "the command that asks whether to fix or stop was found" '[ -n "$decide_cmd" ]'
assert_true "the command that says whether the pull request may say ready to merge was found" '[ -n "$ready_cmd" ]'
assert_grep "it asks the plugin's own stop rule, not a copy" 'stopmode.decide(' "$decide_cmd"
assert_grep "the stop mode is the one that fixes every row" '"exhaustive-all"' "$decide_cmd"
assert_grep "the command runs the plugin's gate itself, on the frozen commit and the start of the reviewed range" '"--expect-sha", sha, "--expect-base", base' "$decide_cmd"
assert_eq "the gate has no line of its own in the file, so no round can skip it" "0" "$(grep -cF 'verify-gate.py" --html-file' "$DOC")"
S1=1111111111111111111111111111111111111111; S2=2222222222222222222222222222222222222222; B0=0000000000000000000000000000000000000000
ENGINE='manual fan-out'; NOTE=''; EXTRA=''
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
: > "$W/r.html"
assert_eq "the same report asked again gets the answer it got, whatever the file holds by then" "clean fix 0" "$(ask a "$S1" 101)"
assert_eq "and asking again recorded no round" "1" "$(jq '.rounds | length' "$W/a/state.json")"
report 6 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S2"
assert_eq "a round with no row to fix stops, with nothing blocking a pull request" "clean stop 0" "$(ask a "$S2" 102)"
assert_eq "the record holds one round per report" "2" "$(jq '.rounds | length' "$W/a/state.json")"
report 6 6 'FAIL — 0 blocking, 1 in-scope fix, 1 follow-up' '1 / 1' "$S1" 'MEDIUM|In-scope fix' 'HIGH|Follow-up'
assert_eq "an In-scope fix row above LOW is fixed, and a Follow-up row is not counted" "not_clean fix 0" "$(ask b "$S1" 201)"
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up' '1 / 2' "$S1" 'HIGH|Blocking'
assert_eq "an incomplete coverage line counts as one more Blocking" "not_clean fix 2" "$(ask c "$S1" 301)"
assert_eq "the rows left to fix are the rows of the table: the coverage gap is not counted a second time" "1" "$(jq -r '.to_fix_left' "$W/c/answer.json")"
report 6 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up, 1 rejected' '1 / 1' "$S1" 'HIGH|Rejected'
assert_eq "a Rejected row stops the loop: a person decides" "clean stop 0" "$(ask d "$S1" 401)"
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up, 1 rejected' '1 / 1' "$S1" 'HIGH|Blocking' 'HIGH|Rejected'
assert_eq "a stop can leave a Blocking row, which is the stop without a pull request" "not_clean stop 1" "$(ask e "$S1" 501)"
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
# a report that could not be read back: the read-back line leaves an empty file
: > "$W/r.html"
assert_eq "a report that could not be read back stops" "unparseable stop null" "$(ask h "$S1" 801)"
assert_eq "the answer has no row count to show for it" "null" "$(jq -r '.to_fix_left' "$W/h/answer.json")"
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1" 'HIGH|Blocking'
assert_eq "that report is not judged a second time" "unparseable stop null" "$(ask h "$S1" 801)"
assert_eq "the report posted again on the same commit is judged, and fixed" "not_clean fix 1" "$(ask h "$S1" 802)"
assert_eq "it took the place of the round that was not read: still round 1" "1 1" "$(jq -r '.round' "$W/h/answer.json") $(jq '.rounds | length' "$W/h/state.json")"
: > "$W/r.html"
ask h2 "$S1" 811 > /dev/null; ask h2 "$S1" 812 > /dev/null; ask h2 "$S1" 813 > /dev/null
assert_eq "only one report posted again takes the place of a round" "2" "$(jq '.rounds | length' "$W/h2/state.json")"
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
: > "$W/r.html"; ask j2 "$S1" 1011 2 > /dev/null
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

# ── reading the report back: the file's own line, with gh replaced by a file ──
# The real gh was checked by hand on 2026-12-16 (gh 2.x, its built-in jq): when the filter calls error(), gh exits 1 and
# prints nothing on stdout, as the jq that stands in for it here does (exit 5, nothing on stdout).
readback() { # created updated [issue number of the comment] [association of its author] → "<what the line printed> <bytes in the file>"
  ( RUN_DIR="$W/rb"; REPORT_ID=1; GITHUB_REPO=o/r; N=42; mkdir -p "$RUN_DIR"
    jq -n --arg c "$1" --arg u "$2" --arg i "https://api.github.com/repos/o/r/issues/${3:-42}" --arg a "${4:-MEMBER}" \
      '{created_at: $c, updated_at: $u, issue_url: $i, author_association: $a, body_html: "<p>report</p>"}' > "$W/comment.json"
    gh() { jq -r "${!#}" "$W/comment.json" 2> /dev/null; }
    out=$(eval "$read_cmd" 2> /dev/null); printf '%s %s\n' "${out:-read}" "$(wc -c < "$RUN_DIR/r-1.html" | tr -d ' ')" )
}
T1=2026-01-01T00:00:00Z; T2=2026-01-02T00:00:00Z
assert_eq "a report that was not edited is read" "read 14" "$(readback $T1 $T1)"
assert_eq "a report edited after it was posted is not read: the gate gets an empty file" "read-back failed 0" "$(readback $T1 $T2)"
assert_eq "a comment of another issue is not read" "read-back failed 0" "$(readback $T1 $T1 142)"
assert_eq "a comment by an account without write access is not read" "read-back failed 0" "$(readback $T1 $T1 42 NONE)"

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
assert_eq "six seats, all completed: clean and not degraded" "clean false true" "$(seats "$six" 6 6)"
assert_eq "five seats, when no second model can be chosen: clean and not degraded" "clean false true" "$(seats "$five" 5 5)"
assert_eq "a seat that gave no result makes the round degraded" "clean true false" "$(seats "$six" 5 6)"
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
reads() { EXTRA=$1 seats "$six" 6 6 | cut -d' ' -f1,2; }   # html after Scope Check → "<status> <process_gaps>"
assert_eq "the report these are added to is clean" "clean false" "$(reads '')"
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
assert_eq "a second line that counts requirements is not readable" "unparseable false" "$(reads '<p dir="auto">2 / 3 requirements addressed</p>
')"
assert_eq "a heading that holds a verdict word is not readable" "unparseable null" "$(reads '<h3 dir="auto">Tests PASSED on the branch</h3>
')"
assert_eq "the words process gaps in a sentence make the round degraded" "clean true" "$(reads '<p dir="auto">a reviewer wrote that there are no process gaps</p>
')"
for words in '粗體的全大寫英文字' '沒有 Action 欄的表格' '第二行' '標題裡含有' 'scripts/verify-gate.py'; do
  assert_true "the file names this among what a report must not hold: $words" 'sed -n "/會讀的幾行，一行都不能少/,/^4\\. 貼報告/p" "$DOC" | grep -qF -- "$words"'
done

# ── attachments: the file's own command, with gh replaced by two files ──
att_cmd=$(awk '/^ *gh api repos\/\$GITHUB_REPO\/issues\/\$N --jq .\.body \/\/ "". > "\$VERIFY_DIR\/issue-texts\.md"/{f=1} f{print} f&&/echo "attachments: not read"/{exit}' "$DOC")
assert_true "the command that looks for attachments was found" '[ -n "$att_cmd" ]'
attachments() { # issue body, comments as JSON → what the command printed, then the list
  ( VERIFY_DIR="$W/att"; GITHUB_REPO=o/r; N=1; mkdir -p "$VERIFY_DIR"; : > "$VERIFY_DIR/attachments.txt"
    jq -n --arg b "$1" '{body: $b}' > "$W/issue.json"; printf '%s' "$2" > "$W/comments.json"
    gh() { case "$*" in *"/comments"*) jq -r "${!#}" "$W/comments.json" ;; *) jq -r "${!#}" "$W/issue.json" ;; esac; }
    { eval "$att_cmd" 2> /dev/null; cat "$VERIFY_DIR/attachments.txt"; } | tr '\n' ' ' )
}
none='[]'
assert_eq "an issue without attachments" "attachments: 0" "$(attachments 'plain text, see https://example.com/a.pdf' "$none" | sed 's/ *$//')"
got=$(attachments 'the brief: [a.docx](https://github.com/user-attachments/files/1/a.docx).' '[{"author_association":"MEMBER","body":"![shot](https://github.com/user-attachments/assets/abc-123)"},{"author_association":"NONE","body":"https://github.com/user-attachments/files/9/x.zip"}]')
assert_eq "a file in the body and a picture in a member's comment are found; a stranger's comment is not read" \
  "attachments: 2 https://github.com/user-attachments/assets/abc-123 https://github.com/user-attachments/files/1/a.docx " "$got"
got=$( VERIFY_DIR="$W/att2"; GITHUB_REPO=o/r; N=1; mkdir -p "$VERIFY_DIR"; gh() { return 1; }; eval "$att_cmd" 2> /dev/null )
assert_eq "when the issue cannot be read the command says so, and does not say there are none" "attachments: not read" "$got"
assert_eq "a file kept as a release asset, the form idd-issue writes, is found" "attachments: 1 https://github.com/o/r/releases/download/attachments/brief.pdf" \
  "$(attachments 'the brief is at https://github.com/o/r/releases/download/attachments/brief.pdf.' "$none" | sed 's/ *$//')"
# the same addresses as the plugin's process-attachments.sh finds (its own grep line, taken out of the script)
sample='see [a](https://github.com/user-attachments/files/1/a.docx), ![p](https://github.com/user-attachments/assets/abc-123) and https://github.com/o/r/files/22/b.pdf. Also https://github.com/o/r/releases/download/attachments/c.zip; https://user-images.githubusercontent.com/1/x.png, https://private-user-images.githubusercontent.com/2/y.png?jwt=abc and https://github.com/o/r/issues/5'
plug=$(grep -m1 -F '| grep -oE "https://(github\.com/(user-attachments' "$PLUGIN/scripts/process-attachments.sh" | sed -e 's/^ *| //' -e 's/ *\\$//')
assert_true "the plugin's line that finds attachment addresses was found" '[ -n "$plug" ]'
theirs=$(u='[^)<>"'"'"'[:space:]]'; printf '%s\n' "$sample" | eval "$plug" | sed 's/[.,;:!?]$//' | sort -u | tr '\n' ' ')
ours=$(attachments "$sample" "$none" | sed 's/^attachments: [0-9]* //')
assert_eq "the plugin finds six addresses in the sample" "6" "$(printf '%s' "$theirs" | wc -w | tr -d ' ')"
assert_eq "the command finds the addresses the plugin's script finds" "$theirs" "$ours"
assert_true "the file says attachments are not downloaded and the report says so" 'grep -qF "不下載" "$DOC" && grep -qF "內容沒有讀" "$DOC"'
assert_true "it says a count of 0 is about the texts that were read, and what an issue that needs an attachment comes to" 'grep -qF "讀過的文字裡沒有找到" "$DOC" && grep -qF "開不了 PR" "$DOC"'

# ── writing the spec here: the link the file makes is the spectra the preflight looks for ──
link_cmd=$(grep -m1 -F 'mkdir -p "$SPXA_DIR/bin"' "$DOC" | sed 's/^ *//')
assert_true "the command that makes the spectra link was found" '[ -n "$link_cmd" ]'
assert_eq "the install names the one package, outside the checkout, and runs none of its scripts" "1" "$(grep -cF 'npm install --ignore-scripts --prefix "$SPXA_DIR" @kaochenlong/spxa' "$DOC")"
assert_eq "it is the only install command in the file" "1" "$(grep -c 'npm install' "$DOC")"
assert_eq "the directory is made by mktemp, so it is absolute" "1" "$(grep -cE '^SPXA_DIR=[$][(]mktemp -d[)]' "$DOC")"
clean=$(printf '%s' "$PATH" | tr ':' '\n' | while IFS= read -r d; do [ -n "$d" ] && [ ! -e "$d/spectra" ] && printf '%s:' "$d"; done); clean=${clean%:}   # this PATH without the directories that hold a spectra
(
  SPXA_DIR="$W/spxa"; mkdir -p "$SPXA_DIR/node_modules/.bin"
  printf '#!/bin/sh\necho "spxa got: $* token=${GH_TOKEN:-unset}${GITHUB_TOKEN:-unset}${NPM_TOKEN:-unset}${ANY_OTHER_VALUE:-unset} home=${HOME:+set} path=${PATH:+set}"\n' > "$SPXA_DIR/node_modules/.bin/spxa"; chmod +x "$SPXA_DIR/node_modules/.bin/spxa"
  eval "$link_cmd"
  git_fixture_init "$W/target" -b main && mkdir "$W/target/openspec"
  GH_TOKEN=secret GITHUB_TOKEN=secret NPM_TOKEN=secret ANY_OTHER_VALUE=secret PATH="$SPXA_DIR/bin:$PATH" spectra validate a-change > "$W/link.out" 2>&1
  PATH="$clean" python3 "$PLUGIN/scripts/spec-change.py" preflight --cwd "$W/target" --can-write yes > "$W/preflight-without.out" 2>&1
  PATH="$SPXA_DIR/bin:$clean" python3 "$PLUGIN/scripts/spec-change.py" preflight --cwd "$W/target" --can-write yes > "$W/preflight.out" 2>&1
)
assert_output_grep "the link passes its arguments to spxa" 'spxa got: validate a-change' "$W/link.out"
assert_output_grep "the link passes on no value of the session but PATH and HOME: no token of any name" 'token=unsetunsetunsetunset home=set path=set' "$W/link.out"
assert_eq "without the link the preflight asks for an install" "install-spectra" "$(jq -r '.status' "$W/preflight-without.out" 2> /dev/null)"
assert_eq "with the link on PATH the preflight answers ready" "ready" "$(jq -r '.status' "$W/preflight.out" 2> /dev/null)"
assert_true "the install is asked for, once, and a no leaves the two choices" 'grep -qF "問使用者一次" "$DOC" && grep -qF "規格先欠著" "$DOC"'
assert_true "the question says what else the install brings" 'grep -qF "預先編好的執行檔" "$DOC"'
assert_true "tasks are ticked through the CLI, which records the files a trace block lists" 'grep -qF "spectra task done --change" "$DOC" && grep -qF "@trace" "$DOC"'
assert_true "a spec that is owed never reads ready to merge" 'grep -qF "規格欠著時不論 gate 怎麼說都不寫 ready to merge" "$DOC"'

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

# ── the rules that have no command: the words the file must keep ──
assert_true "a security vulnerability in any row is neither fixed nor posted" 'grep -qF "不論 Action 是哪一種" "$DOC" && grep -qF "這一輪的報告不貼" "$DOC"'
assert_true "the Implementation Complete is posted before round 1" 'grep -qF "第 1 輪開始之前" "$DOC"'
assert_true "every reviewer prompt opens with the same fixed rules" 'grep -qF "每一份 prompt 的開頭都放同一段固定規則" "$DOC"'
assert_true "the working tree is checked as well as HEAD before the findings are merged" 'grep -qF "status --porcelain" "$DOC"'
assert_eq "a security vulnerability is not defined by where the problem lies" "0" "$(grep -c '還沒 push 的 branch 裡的問題不算' "$DOC")"
assert_true "a tree that changed during the round is put to the user, not restored by the run" 'grep -qF "不自己還原" "$DOC"'
assert_true "from round 2 on the lens seats and the Devil's Advocate get the rows of the round before, and the blind seat does not" 'grep -qF "previous-findings.md" "$DOC" && grep -qF "盲驗不給" "$DOC"'
assert_true "the plan of a fix round names every requirement it adds or modifies" 'grep -qF "列出這一輪新增或修改的每一條 requirement" "$DOC"'

print_summary "idd-online-doc"
