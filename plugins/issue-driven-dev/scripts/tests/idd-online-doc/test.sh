#!/usr/bin/env bash
# test.sh — docs/idd-online/SKILL.md, the cloud version of /idd-all (#752)
# spec-example: idd-online / when the texts are shown first
# spec-example: idd-online / what the mechanical privacy line prints
# spec-example: idd-online / which open pull requests belong to the issue
#
# Nothing loads this file: people save it as their own skill. What it copies from the plugin (the branch name, the pull
# request text, the paths and the Diagnosis sections) can therefore drift without anyone seeing it. This suite takes the
# privacy line, the pull request query and the branch name out of the file and runs them, and compares what is copied with the place it was copied from.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
PLUGIN="$HERE/../../.."
DOC="$PLUGIN/../../docs/idd-online/SKILL.md"
ALL="$PLUGIN/skills/idd-all/SKILL.md"
W=$(mktemp -d) || exit 1
trap 'rm -rf "$W"' EXIT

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
for place in '**貼出（A，預設不停）**' '**貼出與開 PR（B，預設不停）**' '第 2 輪還有 Blocking 就停，留著 branch' '6. CI gate（Phase 4.5）'; do
  assert_eq "this paragraph names the list: $place" "yes" "$(names_list x "$place")"
done
# the push sends one branch and no tag, and the commits are read one by one
assert_eq "one push of the branch, by the frozen commit, without tags" "1" "$(grep -cF 'push --no-follow-tags --recurse-submodules=no origin "$FROZEN_SHA:refs/heads/$BRANCH"' "$DOC")"
log=$(grep -oF 'git -C "$CWD" log -p -m --format=%B "origin/$DEFAULT..HEAD"' "$DOC" | head -1)
assert_true "the command that reads the commits was found" '[ -n "$log" ]'
(
  # a hook or a wrapper may have exported the caller's repository: none of it may reach this one (#452)
  for v in $(env | sed -n 's/^\(GIT_[A-Za-z_0-9]*\)=.*/\1/p'); do unset "$v"; done
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
  CWD="$W/repo"; DEFAULT=main; g() { git -C "$CWD" "$@"; }
  git init -q -b main "$CWD" && g commit -q --allow-empty -m base && g update-ref refs/remotes/origin/main HEAD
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

print_summary "idd-online-doc"
