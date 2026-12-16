#!/usr/bin/env bash
# test.sh — docs/idd-online/SKILL.md, the cloud version of /idd-all (#752)
# spec-example: idd-online / when the texts are shown first
# spec-example: idd-online / what the mechanical privacy line prints
# spec-example: idd-online / which open pull requests belong to the issue
# spec-example: idd-online / what the fix loop answers for a round
# spec-example: idd-online / which reviewers lines pass the gate
# spec-example: idd-online / the spectra link makes the preflight ready
#
# Nothing loads this file: people save it as their own skill. What it copies from the plugin (the branch name, the pull
# request text, the paths and the Diagnosis sections) can therefore drift without anyone seeing it. This suite takes the
# privacy line, the pull request query, the branch name, the fix-loop command and the spectra link out of the file and runs them, and compares what is copied with the place it was copied from.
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

# ── the fix loop (#776): the file's own two commands, run on reports the real gate reads ──
gate_cmd=$(grep -m1 -F 'scripts/verify-gate.py" --html-file "$RUN_DIR/r.html"' "$DOC" | sed 's/^ *//')
decide_cmd=$(awk '/^python3 - "\$CLAUDE_PLUGIN_ROOT\/scripts\/lib" /{f=1} f{print} f&&/^PY$/{exit}' "$DOC")
assert_true "the command that runs the gate was found" '[ -n "$gate_cmd" ]'
assert_true "the command that asks whether to fix or stop was found" '[ -n "$decide_cmd" ]'
assert_grep "it asks the plugin's own stop rule, not a copy" 'stopmode.decide(' "$decide_cmd"
assert_grep "the stop mode is the one that fixes every row" '"verify_stop": "exhaustive-all"' "$decide_cmd"
S1=1111111111111111111111111111111111111111; S2=2222222222222222222222222222222222222222; B0=0000000000000000000000000000000000000000
ENGINE='manual fan-out'
report() { # reviewers-done reviewers-total "VERDICT — counts" coverage reviewed-sha [SEVERITY|Action]... → $W/r.html
  local done_=$1 total=$2 verdict=$3 cover=$4 sha=$5 n=0 row; shift 5
  {
    printf '<h2 dir="auto">Verify: #1</h2>\n<h3 dir="auto">Engine</h3>\n<p dir="auto">%s<br>\n%s / %s reviewers completed</p>\n' "$ENGINE" "$done_" "$total"
    printf '<h3 dir="auto">Aggregate</h3>\n<p dir="auto"><strong>%s</strong> — %s</p>\n' "${verdict%% — *}" "${verdict#* — }"
    printf '<p dir="auto"><strong>Reviewed</strong>: <code class="notranslate">%s..%s</code></p>\n' "$B0" "$sha"
    printf '<h3 dir="auto">要求覆蓋率</h3>\n<p dir="auto">%s requirements addressed</p>\n<h3 dir="auto">Findings（合併後）</h3>\n' "$cover"
    printf '<markdown-accessiblity-table><table role="table">\n<thead>\n<tr>\n<th>#</th>\n<th>Severity</th>\n<th>Finding</th>\n<th>Source</th>\n<th>Action</th>\n</tr>\n</thead>\n'
    [ $# -eq 0 ] || printf '<tbody>\n'
    for row in "$@"; do
      n=$((n + 1)); printf '<tr>\n<td>%s</td>\n<td>%s</td>\n<td>finding %s</td>\n<td>logic</td>\n<td>%s</td>\n</tr>\n' "$n" "${row%%|*}" "$n" "${row#*|}"
    done
    [ $# -eq 0 ] || printf '</tbody>\n'
    printf '</table></markdown-accessiblity-table>\n<h3 dir="auto">Scope Check</h3>\n<p dir="auto">in scope</p>\n'
  } > "$W/r.html"
}
ask() { # run-dir frozen-sha report-id → "<gate status> <decision> <Blocking left>", from the report in $W/r.html
  ( export CLAUDE_PLUGIN_ROOT="$PLUGIN"; RUN_DIR="$W/$1"; FROZEN_SHA=$2; REPORT_ID=$3
    mkdir -p "$RUN_DIR"; cp "$W/r.html" "$RUN_DIR/r.html"
    eval "$gate_cmd" > /dev/null 2>&1
    status=$(jq -r '.status' "$RUN_DIR/gate.json" 2> /dev/null)
    printf '%s %s\n' "${status:-none}" "$(eval "$decide_cmd" 2> /dev/null | jq -r '[.decision, (.blocking_left | tostring)] | join(" ")')" )
}
report 6 6 'PASS — 0 blocking, 1 in-scope fix, 0 follow-up' '1 / 1' "$S1" 'LOW|In-scope fix'
assert_eq "a LOW In-scope fix row is fixed, though the gate calls the report clean" "clean fix 0" "$(ask a "$S1" 101)"
assert_eq "the same result asked again, with no new commit or report, stops" "clean stop 0" "$(ask a "$S1" 101)"
report 6 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S2"
assert_eq "a round with no row to fix stops, with nothing blocking a pull request" "clean stop 0" "$(ask a "$S2" 102)"
assert_eq "the record holds one round per report" "2" "$(jq '.rounds | length' "$W/a/state.json")"
report 6 6 'FAIL — 0 blocking, 1 in-scope fix, 1 follow-up' '1 / 1' "$S1" 'MEDIUM|In-scope fix' 'HIGH|Follow-up'
assert_eq "an In-scope fix row above LOW is fixed, and a Follow-up row is not counted" "not_clean fix 0" "$(ask b "$S1" 201)"
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up' '1 / 2' "$S1" 'HIGH|Blocking'
assert_eq "an incomplete coverage line counts as one more Blocking" "not_clean fix 2" "$(ask c "$S1" 301)"
report 6 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up, 1 rejected' '1 / 1' "$S1" 'HIGH|Rejected'
assert_eq "a Rejected row stops the loop: a person decides" "clean stop 0" "$(ask d "$S1" 401)"
report 6 6 'FAIL — 1 blocking, 0 in-scope fix, 0 follow-up, 1 rejected' '1 / 1' "$S1" 'HIGH|Blocking' 'HIGH|Rejected'
assert_eq "a stop can leave a Blocking row, which is the stop without a pull request" "not_clean stop 1" "$(ask e "$S1" 501)"
report 6 6 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1"
assert_eq "a report of another commit than the frozen one is not readable, and stops" "unparseable stop null" "$(ask f "$S2" 601)"
printf '<p dir="auto">not a report</p>\n' > "$W/r.html"
assert_eq "a comment the gate cannot read stops, with the Blocking count unknown" "unparseable stop null" "$(ask g "$S1" 701)"
got=$(export CLAUDE_PLUGIN_ROOT="$PLUGIN"; RUN_DIR="$W/h"; FROZEN_SHA=$S1; REPORT_ID=801; mkdir -p "$RUN_DIR"; : > "$RUN_DIR/gate.json"
      eval "$decide_cmd" 2> /dev/null | jq -r '[.decision, (.blocking_left | tostring)] | join(" ")')
assert_eq "a gate that printed nothing stops too" "stop null" "$got"
assert_eq "the file no longer caps the rounds at two" "0" "$(grep -c '最多 2 輪' "$DOC")"

# ── the reviewers line and the Engine line the file tells the report to carry ──
grep -oE '`manual fan-out \([^`]+`' "$DOC" | tr -d '`' | sort -u > "$W/engines"
six=$(grep -F 'blind reviewer' "$W/engines"); five=$(grep -vF 'blind reviewer' "$W/engines")
assert_eq "the file gives one Engine line with the blind reviewer and one without" "1 1" "$(printf '%s\n' "$six" | grep -c .) $(printf '%s\n' "$five" | grep -c .)"
seats() { # engine line, done, total → "<status> <process_gaps> <reviewers_complete>" of a report with no finding
  ENGINE=$1; report "$2" "$3" 'PASS — 0 blocking, 0 in-scope fix, 0 follow-up' '1 / 1' "$S1"; ENGINE='manual fan-out'
  ask "seats-$2-$3-$(printf '%s' "$1" | cksum | cut -d' ' -f1)" "$S1" 900 > /dev/null
  jq -r '[.status, (.process_gaps | tostring), (.reviewers_complete | tostring)] | join(" ")' "$W/seats-$2-$3-$(printf '%s' "$1" | cksum | cut -d' ' -f1)/gate.json"
}
assert_eq "six seats, all completed: clean and not degraded" "clean false true" "$(seats "$six" 6 6)"
assert_eq "five seats, when no second model can be chosen: clean and not degraded" "clean false true" "$(seats "$five" 5 5)"
assert_eq "a seat that gave no result makes the round degraded" "clean true false" "$(seats "$six" 5 6)"
assert_eq "the file says the total is six" "1" "$(grep -c 'T 是 6' "$DOC")"
assert_true "a seat that fails is dispatched again before the coordinator stands in" 'grep -qF "重派一次" "$DOC" && grep -qF "### Process Gaps" "$DOC"'

# ── writing the spec here: the link the file makes is the spectra the preflight looks for ──
link_cmd=$(grep -m1 -F 'mkdir -p "$SPXA_DIR/bin"' "$DOC" | sed 's/^ *//')
assert_true "the command that makes the spectra link was found" '[ -n "$link_cmd" ]'
assert_eq "the install names the one package, outside the checkout" "1" "$(grep -cF 'npm install --prefix "$SPXA_DIR" @kaochenlong/spxa' "$DOC")"
(
  SPXA_DIR="$W/spxa"; mkdir -p "$SPXA_DIR/node_modules/.bin"
  printf '#!/bin/sh\necho "spxa got: $*"\n' > "$SPXA_DIR/node_modules/.bin/spxa"; chmod +x "$SPXA_DIR/node_modules/.bin/spxa"
  eval "$link_cmd"
  git_fixture_init "$W/target" -b main && mkdir "$W/target/openspec"
  PATH="$SPXA_DIR/bin:$PATH" spectra validate a-change > "$W/link.out" 2>&1
  PATH="$SPXA_DIR/bin:$PATH" python3 "$PLUGIN/scripts/spec-change.py" preflight --cwd "$W/target" --can-write yes > "$W/preflight.out" 2>&1
)
assert_output_grep "the link passes its arguments to spxa" 'spxa got: validate a-change' "$W/link.out"
assert_eq "with the link on PATH the preflight answers ready" "ready" "$(jq -r '.status' "$W/preflight.out" 2> /dev/null)"
assert_true "the install is asked for, once, and a no leaves the two choices" 'grep -qF "問一次" "$DOC" && grep -qF "規格先欠著" "$DOC"'
assert_true "tasks are ticked through the CLI, which records the files a trace block lists" 'grep -qF "spectra task done --change" "$DOC" && grep -qF "@trace" "$DOC"'

print_summary "idd-online-doc"
