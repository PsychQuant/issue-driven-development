#!/usr/bin/env bash
# test.sh — correction archive: write-once storage, never tracked, unreadable at
# rest, restore without display, and the PreToolUse read guard (#351).
#
# Change: openspec/changes/idd-edit-in-place-correction
#   specs/correction-archive/spec.md
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
# The sandbox root goes under /tmp, whatever TMPDIR the caller has (#794): the body files this suite hands to
# --body-file are made inside the root, and the helper refuses one under /var that is not below the temporary
# directory of its own process. macOS's default TMPDIR is in /var/folders. edit-run/test.sh has the full account.
TMPDIR=/tmp; export TMPDIR
git_fixture_setup

PLUGIN="$(cd "$HERE/../../.." && pwd)"
HELPER="$PLUGIN/scripts/idd-edit-helper.py"
HOOK="$PLUGIN/hooks/archive-read-guard.py"
HOOKS_JSON="$PLUGIN/hooks/hooks.json"
EDIT_SKILL="$PLUGIN/skills/idd-edit/SKILL.md"

WORK="$(git_fixture_mktemp)" || exit 1
cleanup() { chmod -R u+rwx "$WORK" 2>/dev/null; rm -rf "$WORK"; }
trap 'cleanup; git_fixture_cleanup' EXIT

export IDD_EDIT_HELPER_TEST_MODE=1
export IDD_EDIT_HELPER_NOW=2026-10-09T10:00:00Z

mode_of() { python3 -c 'import os,stat,sys;print(oct(stat.S_IMODE(os.stat(sys.argv[1]).st_mode)))' "$1"; }

# run_in <dir> <label> <helper args...> — runs the helper with <dir> as cwd.
run_in() {
  local dir="$1" label="$2"; shift 2
  (cd "$dir" && python3 "$HELPER" "$@") >"$WORK/$label.out" 2>"$WORK/$label.err"
  RC=$?
}

SECRET="WRONG-CONTENT-ALPHA"
printf '%s first line\nsecond line\n' "$SECRET" >"$WORK/old.md"

REPO="$WORK/repo"; mkdir -p "$REPO"; git_fixture_init "$REPO"
ARCH="$REPO/.claude/.idd/archive/edits"
ID1="comment-5805214375-20261009T100000Z"

# ── A. write once under a fixed local path ─────────────────────────────────
echo "A. archive write"

run_in "$REPO" a1 archive comment 5805214375 --from-file "$WORK/old.md" --repo o/r
assert_exit "archive succeeds in a git work tree" 0 "$RC"
assert_eq "stdout is exactly the backup id" "$ID1" "$(cat "$WORK/a1.out")"
assert_file_exists "archive file is at the fixed path" "$ARCH/$ID1.md"
refute_output_grep "stdout never carries archived content" "$SECRET" "$WORK/a1.out"
refute_output_grep "stderr never carries archived content" "$SECRET" "$WORK/a1.err"

chmod u+r "$ARCH/$ID1.md"
require "archive is byte-identical to the previewed original" cmp -s "$WORK/old.md" "$ARCH/$ID1.md"
chmod 000 "$ARCH/$ID1.md"

run_in "$REPO" a2 archive comment 5805214375 --from-file "$WORK/old.md" --repo o/r
assert_exit "same-second second archive succeeds" 0 "$RC"
assert_eq "collision gets a -2 suffix" "$ID1-2" "$(cat "$WORK/a2.out")"
chmod u+r "$ARCH/$ID1.md"
require "existing archive file is untouched by the collision" cmp -s "$WORK/old.md" "$ARCH/$ID1.md"
chmod 000 "$ARCH/$ID1.md"

run_in "$REPO" a3 archive issue 351 --from-file "$WORK/old.md" --repo o/r
assert_eq "issue body backup id" "issue-351-body-20261009T100000Z" "$(cat "$WORK/a3.out")"

run_in "$REPO" a4 archive comment 5805214375 --from-file "$WORK/nope.md" --repo o/r
assert_exit "unreadable --from-file → exit 5" 5 "$RC"
run_in "$REPO" a5 archive gist 1 --from-file "$WORK/old.md" --repo o/r
assert_exit "unknown target kind → exit 2" 2 "$RC"
run_in "$REPO" a6 archive comment 12ab --from-file "$WORK/old.md" --repo o/r
assert_exit "non-numeric id → exit 2" 2 "$RC"
run_in "$REPO" a7 archive comment 1 --from-file "$WORK/old.md"
assert_exit "missing --repo → exit 2" 2 "$RC"

# ── B. never tracked by git ────────────────────────────────────────────────
echo "B. never tracked"

EXCLUDE="$(git -C "$REPO" rev-parse --git-path info/exclude)"
case "$EXCLUDE" in /*) ;; *) EXCLUDE="$REPO/$EXCLUDE" ;; esac
assert_output_grep "archive dir is listed in .git/info/exclude" ".claude/.idd/archive/" "$EXCLUDE"
require "git check-ignore reports the archive file as ignored" git -C "$REPO" check-ignore -q ".claude/.idd/archive/edits/$ID1.md"
refute_grep "git status does not list the archive" ".claude" "$(git -C "$REPO" status --porcelain --untracked-files=all)"

run_in "$REPO" b1 archive comment 5805214375 --from-file "$WORK/old.md" --repo o/r
EXCL_LINES="$(grep -c 'claude/.idd/archive' "$EXCLUDE")"
assert_eq "exclude block is written once (idempotent)" "1" "$EXCL_LINES"

REINC="$WORK/reinc"; mkdir -p "$REINC"; git_fixture_init "$REINC"
printf '!.claude/.idd/archive/\n!.claude/.idd/archive/**\n' >"$REINC/.gitignore"
run_in "$REINC" b2 archive comment 5805214375 --from-file "$WORK/old.md" --repo o/r
assert_exit "re-include rule → exit 7" 7 "$RC"
assert_output_grep "refusal names the archive path" ".claude/.idd/archive" "$WORK/b2.err"
refute "no archive file is left behind" test -e "$REINC/.claude/.idd/archive/edits/$ID1.md"

NOGIT="$WORK/nogit"; mkdir -p "$NOGIT"
run_in "$NOGIT" b3 archive comment 5805214375 --from-file "$WORK/old.md" --repo o/r
assert_exit "outside a git work tree → exit 7" 7 "$RC"
refute "no archive dir is created outside git" test -e "$NOGIT/.claude"

# ── C. unreadable at rest ──────────────────────────────────────────────────
echo "C. unreadable at rest"

assert_eq "archive file mode is 0000" "0o0" "$(mode_of "$ARCH/$ID1.md")"
# spectra-scenario: correction-archive / Recursive grep does not surface archived content
if [ "$(id -u)" = "0" ]; then
  pass "recursive grep check skipped: running as root, mode bits do not apply"
else
  GREP_OUT="$(cd "$REPO" && grep -r "$SECRET" . 2>/dev/null)"
  refute_grep "grep -r from the repo root does not surface archived content" "$SECRET" "$GREP_OUT"
fi

# ── D. restore ─────────────────────────────────────────────────────────────
echo "D. restore"

mkdir -p "$WORK/bin"
cat >"$WORK/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$STUB_DIR/gh_args"
# a read (the lookup) hands gh no input: reading it here would wait for the terminal of the caller
case " $* " in *" -X "*) ;; *) echo '{"body": "the current text"}'; exit 0 ;; esac
cat >"$STUB_DIR/gh_stdin"
[ "${STUB_GH_FAIL:-0}" = "1" ] && { echo "stub failure" >&2; exit 1; }
echo "https://github.com/o/r/issues/1#issuecomment-5805214375"
EOF
chmod +x "$WORK/bin/gh"
export STUB_DIR="$WORK"
PATH="$WORK/bin:$PATH"; export PATH

rm -f "$WORK/gh_args"
# spectra-scenario: correction-archive / Path traversal refused
run_in "$REPO" d1 restore ../../etc/passwd --repo o/r
assert_exit "path-traversal backup id → exit 2" 2 "$RC"
refute "gh is not called for an invalid id" test -e "$WORK/gh_args"
# what the helper opens, as python itself reports it (mode bits would not stop a read by root); its own code is left out
cat >"$WORK/opens.py" <<'EOF'
import runpy, sys
sys.dont_write_bytecode = True  # python would open files of its own for it
seen, sys.argv = [], sys.argv[1:]
sys.addaudithook(lambda event, args: seen.append(str(args[0])) if event == "open" else None)
try:
    runpy.run_path(sys.argv[0], run_name="__main__")
finally:
    print("opened:", *[name for name in seen if not name.endswith((".py", ".pyc"))], file=sys.stderr)
EOF
(cd "$REPO" && python3 "$WORK/opens.py" "$HELPER" restore ../../etc/passwd --repo o/r) >/dev/null 2>"$WORK/d1o.err"
assert_eq "... and no file is opened" "opened:" "$(grep '^opened:' "$WORK/d1o.err")"

run_in "$REPO" d2 restore "$ID1" --repo 'o/r;rm'
assert_exit "malformed repo → exit 2" 2 "$RC"

run_in "$REPO" d3 restore comment-999-20261009T100000Z --repo o/r
assert_exit "unknown backup id → exit 5" 5 "$RC"

# spectra-scenario: correction-archive / Successful restore output
run_in "$REPO" d4 restore "$ID1" --repo o/r
assert_exit "restore succeeds" 0 "$RC"
require "gh received the archived bytes on stdin" cmp -s "$WORK/old.md" "$WORK/gh_stdin"
assert_output_grep "gh targets the comment endpoint" "repos/o/r/issues/comments/5805214375" "$WORK/gh_args"
assert_output_grep "stdout names the target URL" "https://github.com/o/r/issues/1#issuecomment-5805214375" "$WORK/d4.out"
assert_output_grep "stdout reports a byte count" "($(wc -c <"$WORK/old.md" | tr -d ' ') bytes)" "$WORK/d4.out"
refute_output_grep "stdout never carries archived content" "$SECRET" "$WORK/d4.out"
refute_output_grep "... not its second line either" "second line" "$WORK/d4.out"
refute_output_grep "stderr never carries archived content" "$SECRET" "$WORK/d4.err"
assert_eq "mode is back to 0000 after restore" "0o0" "$(mode_of "$ARCH/$ID1.md")"
(cd "$REPO" && python3 "$WORK/opens.py" "$HELPER" restore "$ID1" --repo o/r) >/dev/null 2>"$WORK/d4o.err"
assert_grep "control: of a restore that reads its entry, the entry is listed as opened" "$ID1.md" "$(grep '^opened:' "$WORK/d4o.err")"

run_in "$REPO" d5 restore issue-351-body-20261009T100000Z --repo o/r
assert_output_grep "issue body restore targets the issue endpoint" "repos/o/r/issues/351" "$WORK/gh_args"
refute_output_grep "issue body restore is not sent to the comments endpoint" "issues/comments" "$WORK/gh_args"

export STUB_GH_FAIL=1
run_in "$REPO" d6 restore "$ID1" --repo o/r
unset STUB_GH_FAIL
refute "failed PATCH → non-zero exit" test "$RC" -eq 0
assert_eq "mode is back to 0000 after a failed restore" "0o0" "$(mode_of "$ARCH/$ID1.md")"

# ── E. PreToolUse read guard ───────────────────────────────────────────────
echo "E. read guard hook"

# hook_case <label> <json> — stdout in $WORK/hook-<label>.out, exit in RC.
hook_case() {
  printf '%s' "$2" | python3 "$HOOK" >"$WORK/hook-$1.out" 2>"$WORK/hook-$1.err"
  RC=$?
}
expect_deny() {
  hook_case "$1" "$2"
  assert_exit "$1: hook exits 0" 0 "$RC"
  assert_output_grep "$1: denied" '"permissionDecision": "deny"' "$WORK/hook-$1.out"
}
expect_allow() {
  hook_case "$1" "$2"
  assert_exit "$1: hook exits 0" 0 "$RC"
  refute_output_grep "$1: allowed" "deny" "$WORK/hook-$1.out"
}

# spectra-scenario: correction-archive / Read denied
expect_deny read      '{"tool_name":"Read","tool_input":{"file_path":"/x/.claude/.idd/archive/edits/comment-5805214375-20261009T100000Z.md"}}'
# spectra-scenario: correction-archive / Case and dot-segment variants denied
expect_deny read-var  '{"tool_name":"Read","tool_input":{"file_path":".Claude/./.IDD/Archive/edits/x.md"}}'
expect_deny grep-path '{"tool_name":"Grep","tool_input":{"pattern":"x","path":".claude/.idd/archive"}}'
expect_deny grep-glob '{"tool_name":"Grep","tool_input":{"pattern":"x","path":".claude/.idd","glob":"archive/**"}}'
# spectra-scenario: correction-archive / Glob pattern into the archive denied
expect_deny glob-pat  '{"tool_name":"Glob","tool_input":{"pattern":".claude/.idd/archive/**/*.md"}}'
expect_deny glob-join '{"tool_name":"Glob","tool_input":{"pattern":"archive/**","path":".claude/.idd"}}'
expect_deny edit      '{"tool_name":"Edit","tool_input":{"file_path":"/r/.claude/.idd/archive/edits/a.md","old_string":"a","new_string":"b"}}'
expect_deny write     '{"tool_name":"Write","tool_input":{"file_path":"/r/.claude/.idd/archive/edits/a.md","content":"x"}}'
expect_deny notebook  '{"tool_name":"NotebookEdit","tool_input":{"notebook_path":"/r/.claude/.idd/archive/n.ipynb"}}'
expect_deny bash      '{"tool_name":"Bash","tool_input":{"command":"cat .claude/.idd/archive/edits/x.md"}}'
expect_deny pwsh      '{"tool_name":"PowerShell","tool_input":{"command":"Get-Content .claude\\.idd\\archive\\edits\\x.md"}}'
assert_output_grep "deny reason points to restore" "restore" "$WORK/hook-read.out"
assert_output_grep "... says what the directory holds" "holds the prior versions" "$WORK/hook-read.out"
assert_output_grep "... and that reading it brings the error back" "bring the error back" "$WORK/hook-read.out"

# #351 round 11: idd-edit's --reason is prose; a reason that mentions the archive (round 18: fail-closed — such cases are denied now)
# (the correction of #351's own Expected would) does not read it
expect_deny  edit-reason '{"tool_name":"Bash","tool_input":{"command":"python3 /p/scripts/idd-edit-helper.py run-start --default-repo o/r -- issue:351 --correct --section \u0027## Expected\u0027 --body-file /t/x.md --reason \u0027the backups live in .claude/.idd/archive/edits, not in git\u0027"}}'
expect_deny  edit-reason-subst '{"tool_name":"Bash","tool_input":{"command":"python3 /p/scripts/idd-edit-helper.py run-start -- comment:1 --append --reason \"$(cat .claude/.idd/archive/edits/a.md)\""}}'
# #351 round 12: a heredoc commit message that mentions the archive is still (round 18: fail-closed — such cases are denied now)
# denied (the shell runs $(...)), but the reason says how to pass the text
expect_deny  heredoc '{"tool_name":"Bash","tool_input":{"command":"git commit -m \"$(cat <<'EOF'\nkeep .claude/.idd/archive/ out of git\nEOF\n)\""}}'
assert_output_grep "the denial points to a message file" "--body-file" "$WORK/hook-heredoc.out"
# #351 round 13: -m is skipped as a message only when its value is prose (round 18: fail-closed — such cases are denied now)
# (whitespace); `git diff -m` takes no value, so the path after it is read
expect_deny  diff-m '{"tool_name":"Bash","tool_input":{"command":"git diff --no-index -m .claude/.idd/archive/edits/a.md /dev/null"}}'
assert_output_grep "the denial says any command naming the path is denied" "Any command that names this path is denied" "$WORK/hook-diff-m.out"
# #351 round 14: -m is a message only for message-taking subcommands, and a (round 18: fail-closed — such cases are denied now)
# newline or a glued &&, ||, | ends a command
expect_deny  diff-m-sp '{"tool_name":"Bash","tool_input":{"command":"git diff --no-index -m \u0027/x/My Repo/.claude/.idd/archive/edits/a.md\u0027 /dev/null"}}'
expect_deny  glued-and '{"tool_name":"Bash","tool_input":{"command":"git status&&bash -c -m \u0027cat .claude/.idd/archive/edits/x.md\u0027"}}'
expect_deny  glued-or  '{"tool_name":"Bash","tool_input":{"command":"git status||sh -c -m \u0027cat .claude/.idd/archive/edits/x.md\u0027"}}'
expect_deny  newline   '{"tool_name":"Bash","tool_input":{"command":"git status\nbash -c -m \u0027cat .claude/.idd/archive/edits/x.md\u0027"}}'
expect_deny  git-C     '{"tool_name":"Bash","tool_input":{"command":"git -C repo commit -m \u0027see .claude/.idd/archive/ docs\u0027"}}'
expect_deny  multiline '{"tool_name":"Bash","tool_input":{"command":"git commit -m \u0027first line\nkeep .claude/.idd/archive/ out of git\u0027"}}'
expect_deny  gh-pr     '{"tool_name":"Bash","tool_input":{"command":"gh pr create --title t --body \u0027archive under .claude/.idd/archive/edits\u0027"}}'
# #351 round 15: shlex must not read # as a comment (the rest of the command, (round 18: fail-closed — such cases are denied now)
# later lines and a chmod -R hid behind it); `--` ends options; |& separates
expect_deny  hash-line '{"tool_name":"Bash","tool_input":{"command":"# look at the old version\ncat .claude/.idd/archive/edits/a.md"}}'
expect_deny  hash-tail '{"tool_name":"Bash","tool_input":{"command":"git status  # check first\ncat .claude/.idd/archive/edits/a.md"}}'
expect_deny  hash-mid  '{"tool_name":"Bash","tool_input":{"command":"cat foo#bar .claude/.idd/archive/edits/a.md"}}'
expect_deny  hash-grep '{"tool_name":"Bash","tool_input":{"command":"git log --oneline --grep=#351; cat .claude/.idd/archive/edits/a.md"}}'
expect_deny  hash-chmod "{\"tool_name\":\"Bash\",\"cwd\":\"$REPO\",\"tool_input\":{\"command\":\"# fix perms\nchmod -R u+r .claude\"}}"
expect_deny  dashdash '{"tool_name":"Bash","tool_input":{"command":"git commit -- -m .claude/.idd/archive/edits/a.md"}}'
expect_deny  pipe-amp  '{"tool_name":"Bash","tool_input":{"command":"git commit -m \u0027a b\u0027 |& sort -m \u0027/x/My Repo/.claude/.idd/archive/edits/a.md\u0027"}}'
# round 16: combined short flags are not read as -m (git reads -Fm as -F m)
expect_deny  commit-am '{"tool_name":"Bash","tool_input":{"command":"git commit -am \u0027see .claude/.idd/archive/ docs\u0027"}}'
expect_deny  contline  '{"tool_name":"Bash","tool_input":{"command":"git \\\n commit -m \u0027see .claude/.idd/archive/ docs\u0027"}}'
expect_deny  env-py    '{"tool_name":"Bash","tool_input":{"command":"env A=1 python3 /p/scripts/idd-edit-helper.py run-start --reason \u0027see .claude/.idd/archive/ x\u0027"}}'
expect_deny  hg-repo   '{"tool_name":"Bash","tool_input":{"command":"hg --repository r commit -m \u0027see .claude/.idd/archive/ x\u0027"}}'
# #351 round 16: a shell comment runs to the end of the line and its quotes
# are text; -Fm is not -m; IDD's own '\'' idiom parses as the shell reads it
expect_deny  fm-path   '{"tool_name":"Bash","tool_input":{"command":"git commit -Fm \u0027/repo with spaces/.claude/.idd/archive/edits/a.md\u0027"}}'
expect_deny  c-apos1   "{\"tool_name\":\"Bash\",\"cwd\":\"$REPO\",\"tool_input\":{\"command\":\"# Let\u0027s make it readable\nchmod -R u+r \u0027.claude\u0027\"}}"
expect_deny  c-apos2   "{\"tool_name\":\"Bash\",\"cwd\":\"$REPO\",\"tool_input\":{\"command\":\"chmod -R u+r \u0027.claude/.idd\u0027  # it\u0027s needed\"}}"
expect_deny  c-apos3   "{\"tool_name\":\"Bash\",\"cwd\":\"$REPO\",\"tool_input\":{\"command\":\"chmod -R u+r .claude/.idd;ls  # don\u0027t\"}}"
expect_deny  c-apos4   "{\"tool_name\":\"Bash\",\"cwd\":\"$REPO\",\"tool_input\":{\"command\":\"# Let\u0027s fix the permissions\nchmod -R u+rw .\n# Now let\u0027s retry\ngrep -rn wrong .\"}}"
expect_deny  c-msg     '{"tool_name":"Bash","tool_input":{"command":"git commit -m #x\u0027\ncat .claude/.idd/archive/edits/a.md #\u0027"}}'
expect_deny  c-ls      '{"tool_name":"Bash","tool_input":{"command":"ls # ; git commit -m \u0027\ncat .claude/.idd/archive/edits/a.md #\u0027"}}'
expect_deny  idiom     '{"tool_name":"Bash","tool_input":{"command":"python3 /p/scripts/idd-edit-helper.py run-start -- comment:1 --append --reason \u0027it\u0027\\\u0027\u0027s in .claude/.idd/archive/ now\u0027"}}'
expect_deny  idiom-ch  "{\"tool_name\":\"Bash\",\"cwd\":\"$REPO\",\"tool_input\":{\"command\":\"git commit -m \u0027it\u0027\\\u0027\u0027s\u0027; chmod -R u+r .claude\"}}"
expect_deny  redir     '{"tool_name":"Bash","tool_input":{"command":"git commit -m \u0027see .claude/.idd/archive/ docs\u0027 2>&1"}}'
expect_allow hash-var  '{"tool_name":"Bash","tool_input":{"command":"echo ${#arr[@]} $# foo#bar"}}'
# #351 round 17: comment text and heredoc bodies are scanned, only their quotes
# are ignored; PowerShell backslashes are separators before anything else
expect_deny  subst-hash "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "echo $(true)# note; chmod -R u+r .claude"}}' | sed "s|__REPO__|$REPO|")"
expect_deny  esc-hash   '{"tool_name": "Bash", "tool_input": {"command": "cat foo\\ #x .claude/.idd/archive/edits/a.md"}}'
expect_deny  esc-semi   '{"tool_name": "Bash", "tool_input": {"command": "cat a\\;#b .claude/.idd/archive/edits/a.md"}}'
expect_deny  hd-issue   '{"tool_name": "Bash", "tool_input": {"command": "cat <<EOF\nIssue #351 $(cat .claude/.idd/archive/edits/a.md)\nEOF"}}'
expect_deny  hd-hashln  '{"tool_name": "Bash", "tool_input": {"command": "cat <<EOF\n# Summary: $(cat .claude/.idd/archive/edits/a.md)\nEOF"}}'
expect_deny  hd-prbody  '{"tool_name": "Bash", "tool_input": {"command": "PR_BODY=$(cat <<EOF\nRefs #351 - prior wording: $(head -1 .claude/.idd/archive/edits/a.md)\nEOF\n)"}}'
expect_deny  hd-parity  "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cat > /tmp/notes.md <<EOF\n## Why it'\''s wrong\nIt'\''s the archive mode.\nEOF\nchmod -R u+rw .claude/.idd\n# Let'\''s check again\nls -la .claude/.idd"}}' | sed "s|__REPO__|$REPO|")"
expect_deny  hd-two     "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cat > a.txt <<'\''EOF'\''\nWe don'\''t need it.\nEOF\nchmod -R u+r .claude\ncat > b.txt <<'\''EOF'\''\nIt won'\''t matter.\nEOF"}}' | sed "s|__REPO__|$REPO|")"
expect_deny  ps-trail   '{"tool_name": "PowerShell", "tool_input": {"command": "git -C \"C:\\repo\\\" commit -m \"fix #351\"; Get-Content .claude\\.idd\\archive\\edits\\a.md"}}'
expect_deny  paren-cont "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "x=( a b )\\\nchmod -R u+r .claude"}}' | sed "s|__REPO__|$REPO|")"
expect_deny  noclobber  '{"tool_name": "Bash", "tool_input": {"command": "sort >| git commit -m '\''/x/My Repo/.claude/.idd/archive/edits/a.md'\''"}}'
expect_deny  step-cmt   '{"tool_name": "Bash", "tool_input": {"command": "# step: commit\ngit commit -m '\''mention .claude/.idd/archive/ path here'\''"}}'
expect_allow hd-plain   '{"tool_name": "Bash", "tool_input": {"command": "gh pr create --title t --body \"$(cat <<'\''EOF'\''\nRefs #351, it'\''s done\nEOF\n)\""}}'
# #351 round 18 (fail-closed, user decision 2026-10-18): any command that
# names the path is denied, messages included; escapes and quotes are
# resolved before matching, and a chmod -R is found anywhere in the command
expect_deny  esc-arch   '{"tool_name": "Bash", "tool_input": {"command": "cat <<EOF\n$(cat .claude/.idd/arch\\ive/edits/a.md)\nEOF"}}'
expect_deny  dq-arch    '{"tool_name": "Bash", "tool_input": {"command": "cat .claude/.idd/arch\"\"ive/edits/a.md"}}'
expect_deny  sq-arch    '{"tool_name": "Bash", "tool_input": {"command": "cat .claude/.idd/'\''arch'\''ive/edits/a.md"}}'
expect_deny  ln2-cmt    "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "echo start\n# Let'\''s go\nchmod -R u+r .claude\n# That'\''s it"}}' | sed "s|__REPO__|$REPO|")"
expect_deny  hd-cmt     "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cat > /tmp/n.md <<'\''EOF'\''\nnotes\nEOF\n# Let'\''s fix perms\nchmod -R u+r .claude\n# that'\''s all"}}' | sed "s|__REPO__|$REPO|")"
expect_deny  herestr    "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cat <<< '\''x'\''\n# it'\''s\nchmod -R u+r .claude\n# it'\''s"}}' | sed "s|__REPO__|$REPO|")"
expect_deny  find-chmod "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "find . -type f -exec chmod u+r {} +"}}' | sed "s|__REPO__|$REPO|")"
expect_deny  glued-par  "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "(cd sub)&&chmod -R u+r .claude"}}' | sed "s|__REPO__|$REPO|")"
expect_allow plain-cmt  '{"tool_name": "Bash", "tool_input": {"command": "git status\n# Let'\''s commit the read guard fix\ngit commit -m '\''fix the read guard'\''"}}'
expect_deny  chmod-ok   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "chmod -R u+x scripts"}}' | sed "s|__REPO__|$REPO|")"
# #351 round 19: a line continuation joins a path or a command name; a
# chmod -R target is also read as the shell's whole word (spaces kept)
SPACE="$WORK/My Repo"; mkdir -p "$SPACE/.claude/.idd/archive/edits" "$SPACE/sub"
expect_deny  cont-path  '{"tool_name": "Bash", "tool_input": {"command": "cat .claude/.idd/arch\\\nive/edits/a.md"}}'
expect_deny  cont-cmd   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "chm\\\nod -R u+r .claude"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g")"
expect_deny  sp-quoted  "$(printf %s '{"tool_name": "Bash", "cwd": "__SPACE__/sub", "tool_input": {"command": "chmod -R u+r \"__SPACE__\""}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g")"
hook_case sp-esc "$(python3 -c 'import json,sys; s=sys.argv[1]; print(json.dumps({"tool_name": "Bash", "cwd": s + "/sub", "tool_input": {"command": "chmod -R u+r " + s.replace(" ", "\\ ")}}))' "$SPACE")"
assert_output_grep "an escaped space in a chmod -R target is one word" '"permissionDecision": "deny"' "$WORK/hook-sp-esc.out"
expect_deny  sp-rel     "$(printf %s '{"tool_name": "Bash", "cwd": "__SPACE__/sub", "tool_input": {"command": "chmod -R u+rw \"../.claude\""}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g")"
expect_deny  nested-bs  '{"tool_name": "Bash", "tool_input": {"command": "bash -c \"cat .claude\\\\/.idd/archive/edits/a.md\""}}'
expect_deny  ansi-c     '{"tool_name": "Bash", "tool_input": {"command": "cat .claude/.idd/$'\''arch'\''ive/edits/a.md"}}'
expect_deny  ps-tick    '{"tool_name": "PowerShell", "tool_input": {"command": "Get-Content .claude/.idd/arch`ive/edits/a.md"}}'
expect_deny  pwd-var    "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "chmod -R u+r \"$PWD\""}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g")"
expect_deny  toplevel   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "chmod -R u+r \"$(git rev-parse --show-toplevel)\""}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g")"
expect_deny  rec-abbr   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "chmod --recurs u+r .claude"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g")"
expect_deny  grep-chmod "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "grep -R chmod ."}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g")"
expect_deny  monitor    '{"tool_name": "Monitor", "tool_input": {"command": "tail -f .claude/.idd/archive/edits/a.md", "description": "x", "timeout_ms": 1000}}'
expect_allow chmod-file "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "chmod u+x scripts/run.sh"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g")"
# #351 round 20: inside a repository that holds the archive every recursive
# permission change is refused (chmod-ok and grep-chmod above are denied now);
# elsewhere every word counts as a target and an unresolvable one refuses
PLAIN="$WORK/plain"; mkdir -p "$PLAIN/scripts"
expect_deny  glued-semi "$(printf %s '{"tool_name": "Bash", "cwd": "__SPACE__/sub", "tool_input": {"command": "true;chmod -R u+r \"__SPACE__\""}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  apos-cmt   "$(printf %s '{"tool_name": "Bash", "cwd": "__SPACE__", "tool_input": {"command": "chmod -R u+r \"__SPACE__\" # it'\''s done"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  cd-rel     "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd .claude && chmod -R u+rw .idd"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  pushd-rel  "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "pushd .claude >/dev/null; chmod -R u+r .idd"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  dot-glob   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "chmod -R u+rw .*"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  ps-recurse "$(printf %s '{"tool_name": "PowerShell", "cwd": "__REPO__", "tool_input": {"command": "Get-ChildItem -Recurse | ForEach-Object { chmod u+r $_ }"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__PLAIN__|$PLAIN|g")"
expect_allow out-space  "$(printf %s '{"tool_name": "Bash", "cwd": "__PLAIN__", "tool_input": {"command": "chmod -R u+r \"__SPACE__\""}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__PLAIN__|$PLAIN|g")"
expect_allow out-glued  "$(printf %s '{"tool_name": "Bash", "cwd": "__PLAIN__", "tool_input": {"command": "true&&chmod -R u+r \"__SPACE__\""}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__PLAIN__|$PLAIN|g")"
expect_allow out-cd     "$(printf %s '{"tool_name": "Bash", "cwd": "__PLAIN__", "tool_input": {"command": "cd \"__SPACE__\" && chmod -R u+r ."}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__PLAIN__|$PLAIN|g")"
expect_allow out-var    "$(printf %s '{"tool_name": "Bash", "cwd": "__PLAIN__", "tool_input": {"command": "chmod -R u+r \"$TARGET\""}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__PLAIN__|$PLAIN|g")"
expect_allow out-plain  "$(printf %s '{"tool_name": "Bash", "cwd": "__PLAIN__", "tool_input": {"command": "chmod -R u+x scripts"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__PLAIN__|$PLAIN|g")"
expect_allow out-search "$(printf %s '{"tool_name": "Bash", "cwd": "__PLAIN__", "tool_input": {"command": "grep -R chmod ."}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__PLAIN__|$PLAIN|g")"
expect_allow in-nonrec  "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "chmod u+x scripts/run.sh"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__PLAIN__|$PLAIN|g")"
# round 20: a lowercase r flag is not recursive; a folder that holds a
# repository with an archive counts as a directory above it
expect_allow lrt-flag   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "ls -lrt && chmod u+x scripts/run.sh"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_allow sibling-up "$(printf %s '{"tool_name": "Bash", "cwd": "__PLAIN__", "tool_input": {"command": "chmod -R u+r .."}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  folder-dot "$(printf %s '{"tool_name": "Bash", "cwd": "__PLAIN__/..", "tool_input": {"command": "chmod -R u+r ."}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
# round 21: PowerShell abbreviations and aliases; GNU-prefixed walkers; an
# error while checking denies without telling the agent to turn the guard off
expect_deny  ps-r       "$(printf %s '{"tool_name": "PowerShell", "cwd": "__REPO__", "tool_input": {"command": "Get-ChildItem -r | % { chmod u+r $_ }"}}' | sed "s|__REPO__|$REPO|g")"
expect_deny  ps-rec     "$(printf %s '{"tool_name": "PowerShell", "cwd": "__REPO__", "tool_input": {"command": "Get-ChildItem -Rec . | foreach { icacls $_; chmod u+r $_ }"}}' | sed "s|__REPO__|$REPO|g")"
expect_deny  gfind      "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "gfind . -type f | gxargs chmod u+r"}}' | sed "s|__REPO__|$REPO|g")"
hook_case checkerr '{"tool_name": "Bash", "cwd": "/tmp/a\u0000b", "tool_input": {"command": "chmod -R u+r ."}}'
assert_output_grep "an error while checking denies" "hit an error while checking" "$WORK/hook-checkerr.out"
refute_output_grep "the error denial does not offer the off switch" "archive-read-guard.disabled" "$WORK/hook-checkerr.out"
# a relative path after a cd in the same command resolves against the directories it names
expect_deny  cd-read    "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd .claude/.idd && head archive/edits/a.md"}}' | sed "s|__REPO__|$REPO|g")"
expect_deny  cd-chmod   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "(cd .claude/.idd; chmod u+r archive/edits/a.md)"}}' | sed "s|__REPO__|$REPO|g")"
expect_allow cd-plain   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd .claude/.idd && ls attachments"}}' | sed "s|__REPO__|$REPO|g")"
# a join counts only when the archive in it exists: a repository without an
# archive that has .claude/.idd and an unrelated archive/ folder is not denied
mkdir -p "$PLAIN/.claude/.idd"
expect_allow fp-join    "$(printf %s '{"tool_name": "Bash", "cwd": "__PLAIN__", "tool_input": {"command": "ls -la .claude/.idd/ && sed -n 1p archive/README.md"}}' | sed "s|__PLAIN__|$PLAIN|g")"
# round 22: relative references are lexical — no stat of command words. A cd
# target with a space or parenthesis, or a command substitution, followed by a
# path into archive/ is denied near the archive; a bare word 'archive' is not
mkdir -p "$WORK/proj (1)/.claude/.idd/archive/edits"
expect_deny  cd-space   "$(printf %s '{"tool_name": "Bash", "cwd": "__SPACE__", "tool_input": {"command": "cd \"__SPACE__/.claude/.idd\" && chmod u+r archive/edits/a.md && cat archive/edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__WORK__|$WORK|g")"
expect_deny  cd-paren   "$(printf %s '{"tool_name": "Bash", "cwd": "__WORK__", "tool_input": {"command": "cd \"proj (1)/.claude/.idd\" && cat archive/edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__WORK__|$WORK|g")"
expect_deny  cd-subst   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd \"$(git rev-parse --show-toplevel)/.claude/.idd\" && cat archive/edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__WORK__|$WORK|g")"
expect_deny  cd-up      "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd .claude/.idd/attachments && cat ../archive/edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__WORK__|$WORK|g")"
expect_allow bare-word1 "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "git status --short; ls -la .claude/.idd/ 2>/dev/null | head; grep -n \"archive\" .git/info/exclude"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__WORK__|$WORK|g")"
expect_allow bare-word2 "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "ls .claude/.idd && spectra archive my-change"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__WORK__|$WORK|g")"
expect_allow bare-word3 "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__/.claude/.idd", "tool_input": {"command": "git log --oneline | grep archive"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__WORK__|$WORK|g")"
expect_allow bash-mod   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "chmod u+x run.sh; echo $((7 % 3))"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__WORK__|$WORK|g")"
expect_deny  glob-rel   "$(printf %s '{"tool_name": "Glob", "cwd": "__REPO__/.claude/.idd", "tool_input": {"pattern": "*.md", "path": "archive/edits"}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__WORK__|$WORK|g")"
# round 23: pieces are normalized before matching (//, /./, mid-path ..); a
# named .claude/.idd that holds an archive counts from any working directory;
# cd archive counts; a worktree under .claude/ does not turn the rule on;
# pwsh -c from Bash uses the PowerShell markers; a stalled check denies
expect_deny  norm-dbl   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd .claude/.idd && chmod u+r archive//edits/a.md && cat archive//edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  norm-cd    "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd .claude//.idd && cat archive/edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  norm-mid   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd .claude/.idd && cat attachments/../archive/edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  norm-dot   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd .claude && cat .idd/./archive/edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  far-rel    "$(printf %s '{"tool_name": "Bash", "cwd": "__PLAIN__", "tool_input": {"command": "cd ../repo/.claude/.idd && chmod u+r archive/edits/a.md && cat archive/edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  far-abs    "$(printf %s '{"tool_name": "Bash", "cwd": "__PLAIN__", "tool_input": {"command": "cd \"__REPO__/.claude\" && cat .idd/archive/edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  cd-archive "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd .claude/.idd && cd archive && chmod u+r edits/a.md && cat edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
mkdir -p "$REPO/.claude/worktrees/wt"
expect_allow worktree   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__/.claude/worktrees/wt", "tool_input": {"command": "cat archive/notes/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  pwsh-bash  "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "pwsh -c \"Get-ChildItem -r | % { chmod u+r $_ }\""}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
# round 24 (user decision): near the archive, a permission command together with
# any change of directory is denied; from inside .claude/.idd every permission
# command is; raw and normalized pieces are both matched
expect_deny  rel-dot    "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__/.claude/.idd", "tool_input": {"command": "cd archive/. && chmod u+r edits/a.md && cat edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  rel-cdP    "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd .claude/.idd && cd -P archive && chmod u+r edits/a.md && cat edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  rel-redir  "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd .claude/.idd && cd archive>/dev/null && chmod u+r edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  rel-up     "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__/.claude/.idd/attachments", "tool_input": {"command": "cd ../archive && chmod u+r edits/a.md && cat edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  rel-cont   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd .claude/.idd && cd arch\\\nive && chmod u+r edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  ps-sl      "$(printf %s '{"tool_name": "PowerShell", "cwd": "__REPO__", "tool_input": {"command": "sl .claude; sl .idd; sl archive; chmod u+r edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  cd-chmod-x "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd scripts && chmod +x run.sh"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  in-idd-x   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__/.claude/.idd/attachments", "tool_input": {"command": "chmod +x foo.sh"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_deny  far-cdP    "$(printf %s '{"tool_name": "Bash", "cwd": "__PLAIN__", "tool_input": {"command": "cd ../repo/.claude/.idd && cd -P archive && chmod u+r edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_allow plain-cd-x "$(printf %s '{"tool_name": "Bash", "cwd": "__PLAIN__", "tool_input": {"command": "cd scripts && chmod +x run.sh"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
expect_allow repo-cd    "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "cd scripts && ls -la"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g")"
# round 25: a symlinked working directory into .claude/.idd counts; a path
# ending in /cd is not a change of directory; the hook compiles with warnings
# as errors; the relocated denial says how to leave .claude/.idd
ln -sfn "$REPO/.claude/.idd/archive" "$REPO/archive-link"
expect_deny  sym-cwd    "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__/archive-link", "tool_input": {"command": "chmod u+r edits/a.md && cat edits/a.md"}}' | sed "s|__REPO__|$REPO|g")"
expect_allow path-cd    "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "chmod +x tools/cd"}}' | sed "s|__REPO__|$REPO|g")"
assert_true "the hook compiles with warnings as errors" "python3 -W error -c \"import sys; compile(open(sys.argv[1]).read(), sys.argv[1], 'exec')\" \"$HOOK\""
hook_case relocreason "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__/.claude/.idd/attachments", "tool_input": {"command": "chmod +x foo.sh"}}' | sed "s|__REPO__|$REPO|g")"
assert_output_grep "the relocated denial says how to leave .claude/.idd" "separate call" "$WORK/hook-relocreason.out"
assert_output_grep "the relocated denial covers messages" "--body-file" "$WORK/hook-relocreason.out"
# round 26: module-qualified PowerShell cmdlets change directory; a symlinked
# working directory into .claude counts for the relative-path rule too
ln -sfn "$REPO/.claude" "$REPO/cl-link"
expect_deny  ps-modq    "$(printf %s '{"tool_name": "PowerShell", "cwd": "__REPO__", "tool_input": {"command": "Microsoft.PowerShell.Management\\Set-Location .claude\\.idd; chmod u+r foo"}}' | sed "s|__REPO__|$REPO|g")"
expect_deny  sym-claude "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__/cl-link", "tool_input": {"command": "chmod u+r .idd/archive/edits/a.md"}}' | sed "s|__REPO__|$REPO|g")"
hook_case unlistreason "$(printf %s '{"tool_name": "Bash", "cwd": "/nonexistent-idd-dir", "tool_input": {"command": "cd x && chmod +x y"}}')"
assert_output_grep "the relocated denial names the unlistable directory" "cannot list" "$WORK/hook-unlistreason.out"
# round 27: only a module-qualified PowerShell cmdlet counts by its last
# segment; pwsh run from Bash is read as PowerShell; zsh =chmod is chmod
expect_allow ps-toolscd "$(printf %s '{"tool_name": "PowerShell", "cwd": "__REPO__", "tool_input": {"command": "chmod +x tools/cd"}}' | sed "s|__REPO__|$REPO|g")"
expect_allow ps-dotcd   "$(printf %s '{"tool_name": "PowerShell", "cwd": "__REPO__", "tool_input": {"command": "chmod +x ./cd"}}' | sed "s|__REPO__|$REPO|g")"
expect_deny  pwsh-modq  "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "pwsh -c '\''Microsoft.PowerShell.Management\\Set-Location .claude; chmod u+r x'\''"}}' | sed "s|__REPO__|$REPO|g")"
expect_deny  zsh-eq-R   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "=chmod -R u+r ."}}' | sed "s|__REPO__|$REPO|g")"
expect_deny  zsh-eq-idd "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__/.claude/.idd", "tool_input": {"command": "=chmod u+r edits/a.md"}}' | sed "s|__REPO__|$REPO|g")"
# round 28: pwsh run from Bash is read as PowerShell for command names and
# paths too; zsh zf_chmod; pwsh-preview; dot-sourced module-qualified cmdlets
expect_deny  pwsh-bt-cd "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "pwsh -c '\''Set-Location .claude; ch`mod u+r x'\''"}}' | sed "s|__REPO__|$REPO|g")"
expect_deny  pwsh-bt-pa "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "pwsh -c '\''cat .claude/.i`dd/archive/edits/x'\''"}}' | sed "s|__REPO__|$REPO|g")"
expect_deny  zf-chmod   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "zmodload zsh/files; zf_chmod -R u+r ."}}' | sed "s|__REPO__|$REPO|g")"
expect_deny  pwsh-prev  "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "pwsh-preview -c '\''cd .claude; ch`mod u+r x'\''"}}' | sed "s|__REPO__|$REPO|g")"
expect_deny  ps-dotsrc  "$(printf %s '{"tool_name": "PowerShell", "cwd": "__REPO__", "tool_input": {"command": ".'\''Microsoft.PowerShell.Management\\Set-Location'\'' .claude; chmod u+r x"}}' | sed "s|__REPO__|$REPO|g")"
# round 29: only pwsh / powershell program names (and -preview / -lts / .exe)
# switch on the PowerShell reading; the relative-path rule gets it too
expect_allow pwsh-file  "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "chmod -r powershell.log"}}' | sed "s|__REPO__|$REPO|g")"
expect_deny  pwsh-rel   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__/.claude/.idd", "tool_input": {"command": "pwsh -c '\''Get-Content arch`ive/edits/a.md'\''"}}' | sed "s|__REPO__|$REPO|g")"
expect_deny  pwsh-q     "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "pw'\'''\''sh -c '\''cat .claude/.i`dd/archive/edits/x'\''"}}' | sed "s|__REPO__|$REPO|g")"
expect_deny  pwsh-esc   "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "p\\wsh -c '\''cat .claude/.i`dd/archive/edits/x'\''"}}' | sed "s|__REPO__|$REPO|g")"
assert_true "a stalled check denies" "python3 - \"$HOOK\" <<'PYSLOW' | grep -q 'took too long'
import importlib.util, io, sys, time
spec = importlib.util.spec_from_file_location(\"g\", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
m.DEADLINE_SECONDS = 0.3
m._decide = lambda *a, **k: time.sleep(5)
sys.stdin = io.StringIO(\"{\\\"tool_name\\\": \\\"Bash\\\", \\\"tool_input\\\": {\\\"command\\\": \\\"ls\\\"}}\")
m.main()
PYSLOW"
if [ "$(id -u)" != 0 ]; then
  mkdir -p "$WORK/w2/proj/.claude/.idd/archive"; chmod 600 "$WORK/w2/proj"
  expect_deny  eacces     "$(printf %s '{"tool_name": "Bash", "cwd": "__WORK__/w2", "tool_input": {"command": "chmod -R u+rwx ."}}' | sed "s|__REPO__|$REPO|g; s|__SPACE__|$SPACE|g; s|__WORK__|$WORK|g")"
  chmod 755 "$WORK/w2/proj"
fi
# no file system access for a command that names no archive and no permission command
assert_true "no stat for ordinary commands" "python3 - \"$HOOK\" <<'PYNOSTAT'
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location(\"g\", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
def boom(*a, **k): raise AssertionError(\"file system touched\")
for name in (\"isdir\", \"exists\", \"isfile\"): setattr(m.os.path, name, boom)
m.os.stat = boom; m.os.listdir = boom
assert m._decide(\"Bash\", {\"command\": \"echo /Volumes/NAS/proj; ls /net/host/x https://example.com/a\"}, \"/tmp/nowhere\") is None
PYNOSTAT"
# round 21: recursive permission changes are checked only from inside a
# repository that holds the archive or the folder directly above one (the
# out-* and sibling-up cases above are allowed now: a documented limit);
# relative paths resolve against the working directory; a folder the hook
# cannot list counts as near an archive
mkdir -p "$REPO/.claude/.idd/attachments"
expect_deny  rel-idd    "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__/.claude/.idd", "tool_input": {"command": "cat archive/edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g; s|__WORK__|$WORK|g")"
expect_deny  rel-att    "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__/.claude/.idd/attachments", "tool_input": {"command": "chmod u+r ../archive/edits/a.md"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g; s|__WORK__|$WORK|g")"
expect_allow heredoc-out "$(printf %s '{"tool_name": "Bash", "cwd": "__PLAIN__", "tool_input": {"command": "cat > setup.sh <<'\''EOF'\''\n#!/bin/sh\nchmod -R u+x \"$DIR\"/bin\nEOF"}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g; s|__WORK__|$WORK|g")"
if [ "$(id -u)" != 0 ]; then
  mkdir -p "$WORK/noread"; chmod 111 "$WORK/noread"
  expect_deny  noread     "$(printf %s '{"tool_name": "Bash", "cwd": "__WORK__/noread", "tool_input": {"command": "chmod -R u+r ."}}' | sed "s|__REPO__|$REPO|g; s|__PLAIN__|$PLAIN|g; s|__WORK__|$WORK|g")"
  chmod 755 "$WORK/noread"
fi
hook_case permreason "$(printf %s '{"tool_name": "Bash", "cwd": "__REPO__", "tool_input": {"command": "chmod -R u+r ."}}' | sed "s|__REPO__|$REPO|g")"
assert_output_grep "a recursive permission change gets its own reason" "and a recursive marker" "$WORK/hook-permreason.out"
assert_output_grep "the permission reason gives a way out" "write file contents with the Write tool" "$WORK/hook-permreason.out"
expect_allow helper   '{"tool_name":"Bash","tool_input":{"command":"python3 \"$CLAUDE_PLUGIN_ROOT/scripts/idd-edit-helper.py\" archive comment 5805214375 --from-file \"$BACKUP_FILE\" --repo \"$REPO\""}}'
expect_allow skill    '{"tool_name":"Read","tool_input":{"file_path":"plugins/issue-driven-dev/skills/idd-edit/SKILL.md"}}'
expect_allow grep-re  '{"tool_name":"Grep","tool_input":{"pattern":".claude/.idd/archive","path":"plugins"}}'
expect_allow echo     '{"tool_name":"Bash","tool_input":{"command":"echo hi"}}'
expect_allow other    '{"tool_name":"WebFetch","tool_input":{"url":"https://x/.claude/.idd/archive"}}'
expect_allow garbage  'not json at all'

require "hooks.json registers the guard with the exact matcher and keeps SessionStart" python3 - "$HOOKS_JSON" <<'EOF'
import json, sys
h = json.load(open(sys.argv[1]))["hooks"]
pre = h.get("PreToolUse", [])
ok = any(e.get("matcher") == "Read|Grep|Glob|Edit|Write|NotebookEdit|Bash|PowerShell|Monitor"
         and any("archive-read-guard.py" in x.get("command", "") for x in e.get("hooks", []))
         for e in pre)
sys.exit(0 if ok and h.get("SessionStart") else 1)
EOF

FENCED="$(awk '/^```bash/{f=1;next} /^```/{f=0} f' "$EDIT_SKILL")"
refute_grep "idd-edit executed bash never spells the archive path" ".idd/archive" "$FENCED"

# ── F. round 2 (verify #351 round 1) ──────────────────────────────────────
echo "F. round 2"

# F1. sidecar repo binding + restore refusals
run_in "$REPO" f1 archive comment 777 --from-file "$WORK/old.md" --repo o/r
F1ID="$(cat "$WORK/f1.out")"
assert_file_exists "sidecar records the repo" "$ARCH/$F1ID.repo"
assert_eq "sidecar content" "o/r" "$(cat "$ARCH/$F1ID.repo")"
rm -f "$WORK/gh_args"
# spectra-scenario: correction-archive / Wrong repository
run_in "$REPO" f1b restore "$F1ID" --repo c/d
assert_exit "restore to a different repo → exit 2" 2 "$RC"
refute "gh not called on repo mismatch" test -e "$WORK/gh_args"

ln -s "$WORK/old.md" "$ARCH/comment-888-20261009T100000Z.md"
printf 'o/r' >"$ARCH/comment-888-20261009T100000Z.repo"
run_in "$REPO" f1c restore comment-888-20261009T100000Z --repo o/r
assert_exit "symlinked archive entry → exit 2" 2 "$RC"

TR="$WORK/tracked"; mkdir -p "$TR/.claude/.idd/archive/edits"; git_fixture_init "$TR"
printf 'x' >"$TR/.claude/.idd/archive/edits/comment-9-20261009T100000Z.md"
printf 'o/r' >"$TR/.claude/.idd/archive/edits/comment-9-20261009T100000Z.repo"
git -C "$TR" add -f .claude >/dev/null 2>&1
run_in "$TR" f1d restore comment-9-20261009T100000Z --repo o/r
assert_exit "tracked archive entry → exit 2" 2 "$RC"

# F2. --from-file sensitive path gate
mkdir -p "$WORK/home/.ssh"; printf 'KEY' >"$WORK/home/.ssh/id_rsa"
export HOME_SAVE="$HOME" HOME="$WORK/home"
run_in "$REPO" f2 archive comment 1 --from-file "$WORK/home/.ssh/id_rsa" --repo o/r
export HOME="$HOME_SAVE"
assert_exit "--from-file under .ssh → exit 5" 5 "$RC"

# F3. linked worktree archives into the main worktree
git -C "$REPO" commit -q --allow-empty -m init
git -C "$REPO" worktree add -q "$WORK/wt" 2>/dev/null
run_in "$WORK/wt" f3 archive comment 4242 --from-file "$WORK/old.md" --repo o/r
F3ID="$(cat "$WORK/f3.out")"
assert_file_exists "archive written under the main worktree" "$ARCH/$F3ID.md"
git -C "$REPO" worktree remove "$WORK/wt" >/dev/null 2>&1
assert_file_exists "archive survives git worktree remove" "$ARCH/$F3ID.md"

# F4. collision filename is checked against ignore rules
CI="$WORK/coll"; mkdir -p "$CI"; git_fixture_init "$CI"
printf '!.claude/.idd/archive/\n.claude/.idd/archive/edits/*\n!.claude/.idd/archive/edits/comment-5-20261009T100000Z-2.md\n' >"$CI/.gitignore"
run_in "$CI" f4a archive comment 5 --from-file "$WORK/old.md" --repo o/r
run_in "$CI" f4b archive comment 5 --from-file "$WORK/old.md" --repo o/r
assert_exit "collision name that is not ignored → exit 7" 7 "$RC"
refute "no -2 file written" test -e "$CI/.claude/.idd/archive/edits/comment-5-20261009T100000Z-2.md"

# F5. hook: path-segment matching, dot-dot, prefix, unlock flag (round 18: every word is scanned, messages included)
# spectra-scenario: correction-archive / Commit message that mentions the path
expect_deny  commit   '{"tool_name":"Bash","tool_input":{"command":"git commit -m \"keep .claude/.idd/archive/ out of git\""}}'
assert_output_grep "the denial says to pass the text from a file" "with -F or --body-file" "$WORK/hook-commit.out"
expect_deny  ghbody   '{"tool_name":"Bash","tool_input":{"command":"gh issue comment 351 --body \"archive lives in .claude/.idd/archive/edits\""}}'
# spectra-scenario: correction-archive / Dot-dot variant
expect_deny  dotdot   '{"tool_name":"Bash","tool_input":{"command":"cat .claude/x/../.idd/archive/edits/a.md"}}'
expect_deny  dblslash '{"tool_name":"Bash","tool_input":{"command":"cat .claude//.idd/archive/edits/a.md"}}'
expect_allow prefix   '{"tool_name":"Read","tool_input":{"file_path":"/r/.claude/.idd/archive-notes.md"}}'
# spectra-scenario: correction-archive / Read through sh -c
expect_deny  shc      '{"tool_name":"Bash","tool_input":{"command":"sh -c \"cat .claude/.idd/archive/edits/a.md\""}}'
expect_deny  pyc      '{"tool_name":"Bash","tool_input":{"command":"python3 -c \"print(open(\u0027.claude/.idd/archive/edits/a.md\u0027).read())\""}}'
expect_deny  quoted   '{"tool_name":"Bash","tool_input":{"command":"cat \".claude/.idd/archive/edits/a b.md\""}}'
expect_deny  commitF  '{"tool_name":"Bash","tool_input":{"command":"git commit --message=\"see .claude/.idd/archive/ docs\""}}'
expect_deny  subst    '{"tool_name":"Bash","tool_input":{"command":"gh issue comment 1 --body \"$(cat .claude/.idd/archive/edits/a.md)\""}}'
expect_deny  backtick '{"tool_name":"Bash","tool_input":{"command":"git commit -m \"`cat .claude/.idd/archive/edits/a.md`\""}}'
expect_deny  procsub  '{"tool_name":"Bash","tool_input":{"command":"gh issue comment 1 --body-file <(cat .claude/.idd/archive/edits/a.md)"}}'
mkdir -p "$WORK/fakehome/.cache/idd"; : >"$WORK/fakehome/.cache/idd/archive-read-guard.disabled"
printf '%s' '{"tool_name":"Read","tool_input":{"file_path":"/r/.claude/.idd/archive/edits/a.md"}}' \
  | HOME="$WORK/fakehome" python3 "$HOOK" >"$WORK/hook-unlock.out" 2>/dev/null
refute_output_grep "unlock flag allows the call" "deny" "$WORK/hook-unlock.out"

# ── G. round 3 (verify #351 round 2) ──────────────────────────────────────
echo "G. round 3"

# G1. restore refuses when any directory on the archive path is a symlink
for link_at in edits archive; do
  SL="$WORK/sl-$link_at"; mkdir -p "$SL"; git_fixture_init "$SL"
  ELSE="$WORK/elsewhere-$link_at"; mkdir -p "$ELSE/edits"
  printf 'x' >"$ELSE/edits/comment-9-20261009T100000Z.md"
  printf 'o/r' >"$ELSE/edits/comment-9-20261009T100000Z.repo"
  if [ "$link_at" = edits ]; then
    mkdir -p "$SL/.claude/.idd/archive"; ln -s "$ELSE/edits" "$SL/.claude/.idd/archive/edits"
  else
    mkdir -p "$SL/.claude/.idd"; ln -s "$ELSE" "$SL/.claude/.idd/archive"
  fi
  rm -f "$WORK/gh_args"
  run_in "$SL" "g1-$link_at" restore comment-9-20261009T100000Z --repo o/r
  assert_exit "restore through a symlinked '$link_at' directory → exit 2" 2 "$RC"
  refute "gh not called when '$link_at' is a symlink" test -e "$WORK/gh_args"
done

# G2. archive refuses to write through a symlinked directory
SW="$WORK/sl-write"; mkdir -p "$SW/.claude/.idd"; git_fixture_init "$SW"
mkdir -p "$WORK/write-elsewhere"; ln -s "$WORK/write-elsewhere" "$SW/.claude/.idd/archive"
run_in "$SW" g2 archive comment 10 --from-file "$WORK/old.md" --repo o/r
assert_exit "archive through a symlinked directory → exit 7" 7 "$RC"
refute "nothing written behind the symlink" test -e "$WORK/write-elsewhere/edits"

# ── H. round 4 (verify #351 round 3) ──────────────────────────────────────
echo "H. round 4"

# H1. the sidecar is created exclusively: an orphan or a symlinked .repo is never written through
OR="$WORK/orphan"; mkdir -p "$OR"; git_fixture_init "$OR"
mkdir -p "$OR/.claude/.idd/archive/edits"
printf 'someone/else' >"$OR/.claude/.idd/archive/edits/comment-11-20261009T100000Z.repo"
printf 'victim' >"$WORK/victim.txt"
ln -s "$WORK/victim.txt" "$OR/.claude/.idd/archive/edits/comment-12-20261009T100000Z.repo"
# spectra-scenario: correction-archive / Orphan sidecar
run_in "$OR" h1a archive comment 11 --from-file "$WORK/old.md" --repo o/r
assert_eq "an orphan sidecar pushes the id to -2" "comment-11-20261009T100000Z-2" "$(cat "$WORK/h1a.out")"
assert_file_exists "... and the entry is written under that name" "$OR/.claude/.idd/archive/edits/comment-11-20261009T100000Z-2.md"
assert_eq "the orphan sidecar is untouched" "someone/else" "$(cat "$OR/.claude/.idd/archive/edits/comment-11-20261009T100000Z.repo")"
run_in "$OR" h1b archive comment 12 --from-file "$WORK/old.md" --repo o/r
assert_eq "a symlinked sidecar is not written through" "victim" "$(cat "$WORK/victim.txt")"

# H2. a nested repository (submodule) under the archive path is refused
NR="$WORK/nested"; mkdir -p "$NR"; git_fixture_init "$NR"
mkdir -p "$NR/.claude/.idd/archive/edits"; git_fixture_init "$NR/.claude"
printf 'x' >"$NR/.claude/.idd/archive/edits/comment-13-20261009T100000Z.md"
printf 'o/r' >"$NR/.claude/.idd/archive/edits/comment-13-20261009T100000Z.repo"
git -C "$NR/.claude" add -f . >/dev/null 2>&1
rm -f "$WORK/gh_args"
run_in "$NR" h2 restore comment-13-20261009T100000Z --repo o/r
assert_exit "an entry inside a nested repository → exit 2" 2 "$RC"
refute "gh not called for a nested-repository entry" test -e "$WORK/gh_args"

# H3. on a case-insensitive filesystem, a tracked .CLAUDE/... entry is still refused
CS="$WORK/case"; mkdir -p "$CS/.CLAUDE/.IDD/ARCHIVE/EDITS"; git_fixture_init "$CS"
if [ -d "$CS/.claude/.idd/archive/edits" ]; then
  printf 'x' >"$CS/.CLAUDE/.IDD/ARCHIVE/EDITS/comment-14-20261009T100000Z.md"
  printf 'o/r' >"$CS/.CLAUDE/.IDD/ARCHIVE/EDITS/comment-14-20261009T100000Z.repo"
  git -C "$CS" add -f . >/dev/null 2>&1
  rm -f "$WORK/gh_args"
  run_in "$CS" h3 restore comment-14-20261009T100000Z --repo o/r
  assert_exit "a tracked entry under a case variant → exit 2" 2 "$RC"
  refute "gh not called for the case variant" test -e "$WORK/gh_args"
fi

# H4. hook: a recursive chmod above the archive is denied; -m is prose only for message-taking commands (round 18: fail-closed — such cases are denied now)
expect_deny  chmodR   "{\"tool_name\":\"Bash\",\"cwd\":\"$REPO\",\"tool_input\":{\"command\":\"chmod -R u+r .claude\"}}"
expect_deny  chmodRd  "{\"tool_name\":\"Bash\",\"cwd\":\"$REPO\",\"tool_input\":{\"command\":\"chmod -R u+rw .\"}}"
expect_allow chmodOk  "{\"tool_name\":\"Bash\",\"cwd\":\"$REPO\",\"tool_input\":{\"command\":\"chmod u+x scripts/run.sh\"}}"
expect_deny  sortm    '{"tool_name":"Bash","tool_input":{"command":"sort -m .claude/.idd/archive/edits/a.md"}}'
# round 15: a message value is skipped only when it is prose in a message-taking (round 18: fail-closed — such cases are denied now)
# subcommand (whitespace and subcommand both), so a one-word -m value is scanned
expect_deny  gitm     '{"tool_name":"Bash","tool_input":{"command":"git commit -m .claude/.idd/archive/edits"}}'

# ── I. round 5 (verify #351 round 4) ──────────────────────────────────────
echo "I. round 5"

# I1. a recursive permission change above the repository root
mkdir -p "$REPO/sub"
expect_deny  chmodUp  "{\"tool_name\":\"Bash\",\"cwd\":\"$REPO/sub\",\"tool_input\":{\"command\":\"chmod -R u+r ../..\"}}"
# I2. IDD's own posts and env-prefixed commands keep the message exemption (round 18: fail-closed — such cases are denied now)
expect_deny  egressBody '{"tool_name":"Bash","tool_input":{"command":"bash plugins/issue-driven-dev/scripts/gh-egress.sh comment 1 --body \"the archive lives in .claude/.idd/archive/edits\""}}'
expect_deny  envGh      '{"tool_name":"Bash","tool_input":{"command":"GH_PAGER=cat gh issue comment 1 --body \"see .claude/.idd/archive/edits\""}}'
expect_deny  envGit     '{"tool_name":"Bash","tool_input":{"command":"GIT_EDITOR=true git commit -m \"keep .claude/.idd/archive out\""}}'
# I3. a redirection in a message value is not prose (round 18: fail-closed — such cases are denied now)
expect_deny  msgRedir   '{"tool_name":"Bash","tool_input":{"command":"git commit -m <.claude/.idd/archive/edits/a.md"}}'

# I4. archive refuses a repository that tracks anything under the archive path
TA="$WORK/tracks"; mkdir -p "$TA/.claude/.idd/archive/edits"; git_fixture_init "$TA"
printf 'x' >"$TA/.claude/.idd/archive/edits/planted.md"
git -C "$TA" add -f .claude >/dev/null 2>&1
run_in "$TA" i4 archive comment 21 --from-file "$WORK/old.md" --repo o/r
assert_exit "archive in a repository that tracks the archive path → exit 7" 7 "$RC"

# ── J. git clean (#407) ────────────────────────────────────────────────────
echo "J. git clean"

# J1. What git itself does. The archive is an ignored directory tree, so
# `git clean` deletes it when -x or -X comes with -d or with any path
# argument; without both, and in a dry run, it stays. Three layouts: .claude
# partly tracked, wholly untracked, and ignored through .gitignore.
# spec-example: correction-archive / what git clean deletes
CLEAN_N=0
clean_probe() { # <layout> <kept|deleted> <git clean arguments...>
  local layout="$1" want="$2" got dir; shift 2
  CLEAN_N=$((CLEAN_N + 1)); dir="$WORK/clean-$CLEAN_N"
  git_fixture_init "$dir"
  printf 'x\n' >"$dir/tracked"
  case "$layout" in
    partly)  mkdir -p "$dir/.claude"; printf '{}\n' >"$dir/.claude/settings.json"
             git -C "$dir" add .claude/settings.json ;;
    ignored) printf '.claude/\n' >"$dir/.gitignore"; git -C "$dir" add .gitignore ;;
    # a file in the archive's own directory is tracked (added by hand with -f, or before the archive was ignored)
    inside)  mkdir -p "$dir/.claude/.idd/archive/edits"; printf 'n\n' >"$dir/.claude/.idd/archive/edits/note.txt"
             git -C "$dir" add -f .claude/.idd/archive/edits/note.txt ;;
  esac
  git -C "$dir" add tracked && git -C "$dir" commit -q -m init || fail "clean fixture $CLEAN_N" "commit failed"
  mkdir -p "$dir/.claude/.idd/archive/edits"
  printf 'old\n' >"$dir/.claude/.idd/archive/edits/a.md"
  printf 'o/r\n' >"$dir/.claude/.idd/archive/edits/a.repo"
  [ "$layout" = ignored ] || printf '.claude/.idd/archive/\n' >>"$dir/.git/info/exclude"
  chmod 000 "$dir/.claude/.idd/archive/edits/a.md"
  (cd "$dir/$CLEAN_CWD" && git clean "$@") >/dev/null 2>&1
  if [ -e "$dir/.claude/.idd/archive/edits/a.md" ]; then got=kept; else got=deleted; fi
  assert_eq "git clean $* ($layout, from $CLEAN_CWD): archive $want" "$want" "$got"
}
CLEAN_CWD=.
for LAYOUT in partly untracked ignored; do
  clean_probe "$LAYOUT" deleted -fdx
  clean_probe "$LAYOUT" deleted -fdX
  clean_probe "$LAYOUT" deleted -f -d -x
  clean_probe "$LAYOUT" deleted -dfX
  clean_probe "$LAYOUT" deleted -ffdx
  clean_probe "$LAYOUT" deleted -fx .
  clean_probe "$LAYOUT" deleted -fX .
  clean_probe "$LAYOUT" deleted -fx .claude
  clean_probe "$LAYOUT" deleted -fX -- .claude/.idd
  clean_probe "$LAYOUT" deleted -fx :/
  clean_probe "$LAYOUT" kept    -fx
  clean_probe "$LAYOUT" kept    -fX
  clean_probe "$LAYOUT" kept    -fd
  clean_probe "$LAYOUT" kept    -f
  clean_probe "$LAYOUT" kept    -ndx
  clean_probe "$LAYOUT" kept    -fd -e nothing
  # the bare form keeps the archive from any directory of the repository, the
  # archive's own directories included; with a path it deletes from there too
  for CLEAN_CWD in .claude .claude/.idd .claude/.idd/archive .claude/.idd/archive/edits; do
    clean_probe "$LAYOUT" kept -fx
    clean_probe "$LAYOUT" kept -fX
  done
  CLEAN_CWD=.claude/.idd
  clean_probe "$LAYOUT" deleted -fx .
  CLEAN_CWD=.
done

# Review of PR #799: with a tracked file in the archive's directory git enters it, and -x or -X deletes the
# archive without -d and without a path. So no spelling with -x or -X keeps the archive for certain.
# spec-example: correction-archive / a tracked file in the archive directory
CLEAN_CWD=.
clean_probe inside deleted -fx
clean_probe inside deleted -fX
clean_probe inside deleted -f -x
clean_probe inside kept    -nx
clean_probe inside kept    -fd
clean_probe inside kept    -f

# J2. The hook. clean_case <deny|allow> <label> <cwd> <command> [tool]
clean_case() {
  local json
  json="$(python3 -c 'import json,sys; print(json.dumps({"tool_name": sys.argv[3], "cwd": sys.argv[1], "tool_input": {"command": sys.argv[2]}}))' "$3" "$4" "${5:-Bash}")"
  if [ "$1" = deny ]; then
    expect_deny "clean-$2" "$json"
    assert_output_grep "clean-$2: the denial is the git clean text" "git clean" "$WORK/hook-clean-$2.out"
  else
    expect_allow "clean-$2" "$json"
  fi
}
PLAIN="$WORK/plain"; git_fixture_init "$PLAIN"

# spec-example: correction-archive / git clean with -d and -x or -X is denied near the archive
# -x or -X together with -d, however the flags are written
clean_case deny fdx        "$REPO" 'git clean -fdx'
clean_case deny fdX        "$REPO" 'git clean -fdX'
clean_case deny dfX        "$REPO" 'git clean -dfX'
clean_case deny xdf        "$REPO" 'git clean -xdf'
clean_case deny ffdx       "$REPO" 'git clean -ffdx'
clean_case deny split      "$REPO" 'git clean -d -x'
clean_case deny split3     "$REPO" 'git clean -f -d -X'
clean_case deny split-rev  "$REPO" 'git clean -x -f -d'
clean_case deny force-long "$REPO" 'git clean --force -d -x'
clean_case deny no-force   "$REPO" 'git clean -dx'
clean_case deny quoted     "$REPO" 'git clean "-fdx"'
clean_case deny escaped    "$REPO" 'git clean -f\dx'
clean_case deny exclude    "$REPO" "git clean -fdx -e '*.log'"
# spec-example: correction-archive / a dry run of git clean is denied
# a dry run and an interactive run are denied too
clean_case deny dry        "$REPO" 'git clean -ndx'
clean_case deny dry-long   "$REPO" 'git clean --dry-run -d -x'
clean_case deny dry-undone "$REPO" 'git clean -n --no-dry-run -fdx'
clean_case deny interact   "$REPO" 'git clean -idx'
# spec-example: correction-archive / git clean is found among options, prefixes and other commands
# options between git and clean, other program names, prefixes
clean_case deny dash-C     "$REPO" 'git -C . clean -fdx'
clean_case deny git-dir    "$REPO" 'git --git-dir=.git --work-tree=. clean -fdx'
clean_case deny dash-c     "$REPO" 'git -c clean.requireForce=false clean -dx'
clean_case deny abs-git    "$REPO" '/usr/bin/git clean -fdx'
clean_case deny zsh-equals "$REPO" '=git clean -fdx'
clean_case deny env        "$REPO" 'GIT_TRACE=1 git clean -fdx'
clean_case deny env-cmd    "$REPO" 'env A=1 git clean -fdx'
clean_case deny command    "$REPO" 'command git clean -fdx'
clean_case deny sudo       "$REPO" 'sudo git clean -fdx'
# several commands on one line
clean_case deny and        "$REPO" 'git status && git clean -fdx'
clean_case deny semi       "$REPO" 'git reset --hard; git clean -fdx; git status'
clean_case deny glued      "$REPO" 'git status&&git clean -fdx'
clean_case deny pipe       "$REPO" 'git clean -fdx | tail -3'
clean_case deny subshell   "$REPO" '(git clean -fdx)'
clean_case deny subst      "$REPO" 'echo "$(git clean -fdx)"'
clean_case deny sh-c       "$REPO" 'sh -c "git clean -fdx"'
clean_case deny newline    "$REPO" "$(printf 'git fetch\ngit clean -fdx')"
clean_case deny contline   "$REPO" "$(printf 'git clean \\\n -fdx')"
clean_case deny cd-sub     "$REPO" 'cd sub && git clean -fdx'
clean_case deny two-cleans "$REPO" 'git clean -fd && git clean -fx'
# spec-example: correction-archive / git clean with -x or -X and a path is denied
# -x or -X with a word after clean that is not an option (a path)
clean_case deny path-dot   "$REPO" 'git clean -fx .'
clean_case deny path-X     "$REPO" 'git clean -fX .claude'
clean_case deny path-dd    "$REPO" 'git clean -fx -- .claude/.idd'
clean_case deny path-top   "$REPO" 'git clean -fx :/'
clean_case deny path-first "$REPO" 'git clean . -fx'
clean_case deny x-then-cmd "$REPO" 'git clean -fx && git status'
clean_case deny x-redirect "$REPO" 'git clean -fx 2>&1 | tail -3'
# spec-example: correction-archive / where the git clean rule applies
# spec-example: correction-archive / git clean with -x or -X is denied whatever else it holds
# (round 2: each of these passed while the rule looked only for -d or a word after clean)
clean_case deny wrap-xargs "$REPO" 'echo . | xargs git clean -fx'
clean_case deny wrap-xargs0 "$REPO" 'printf %s .claude | xargs -0 git clean -fX'
clean_case deny wrap-find  "$REPO" 'find . -maxdepth 1 -name .claude -exec git clean -fx'
clean_case deny wrap-env-S "$REPO" 'env -S "git clean -fx"'
clean_case deny before-cd  "$REPO" 'cd sub && git clean -fx'
clean_case deny before-cmd "$REPO" 'git status && git clean -fX'
clean_case deny prefix-env "$REPO" 'GIT_TRACE=1 git clean -fx'
clean_case deny prefix-sudo "$REPO" 'sudo git clean -fx'
clean_case deny opt-C      "$REPO" 'git -C . clean -fx'
clean_case deny abs-fx     "$REPO" '/usr/bin/git clean -fx'
clean_case deny long-opt   "$REPO" 'git clean -fx --exclude=keep'
clean_case deny e-flag     "$REPO" 'git clean -fxe'
# spec-example: correction-archive / git-clean as a program name
# (round 2: without the word clean, none of these was read as a git clean)
clean_case deny gc-fdx     "$REPO" 'git-clean -fdx'
clean_case deny gc-path    "$REPO" '/usr/libexec/git-core/git-clean -fdX'
clean_case deny gc-exe     "$REPO" 'git-clean.exe -fdx'
clean_case deny gc-fx      "$REPO" 'git-clean -fx'
clean_case deny gc-xargs   "$REPO" 'echo . | xargs git-clean -fx'
clean_case allow gc-fd     "$REPO" 'git-clean -fd'
clean_case allow gc-plain  "$PLAIN" 'git-clean -fdx'
# where: inside the repository, the folder directly above it, PowerShell and Monitor
clean_case deny in-sub     "$REPO/sub" 'git clean -fdx'
clean_case deny above      "$WORK" 'git -C repo clean -fdx'
clean_case deny pwsh       "$REPO" 'git clean -fdx' PowerShell
clean_case deny monitor    "$REPO" 'git clean -fdx' Monitor
assert_output_grep "the denial says what would be lost" "only local copy" "$WORK/hook-clean-fdx.out"
assert_output_grep "the denial names the form that keeps the archive" "git clean -fd" "$WORK/hook-clean-fdx.out"
refute_output_grep "the denial no longer offers git clean -fx as a safe form" "git clean -fx (or git clean -fX) as the whole command" "$WORK/hook-clean-fdx.out"
assert_output_grep "the denial leaves the full clean to the user" "ask the user" "$WORK/hook-clean-fdx.out"

# (review of PR #799: each of these passed while the bare spelling was let through)
clean_case deny fx          "$REPO" 'git clean -fx'
clean_case deny fX          "$REPO" 'git clean -fX'
clean_case deny f-x         "$REPO" 'git clean -f -x'
clean_case deny fx-quiet    "$REPO" 'git clean -fx -q'
clean_case deny fx-long     "$REPO" 'git clean --force -x --quiet'
clean_case deny fx-dry      "$REPO" 'git clean -nx'
clean_case deny x-alone     "$REPO" 'git clean -x'
# spec-example: correction-archive / git clean forms that keep the archive are allowed
# not denied: no -x/-X, or a repository without an archive
clean_case allow fd         "$REPO" 'git clean -fd'
clean_case allow fd-path    "$REPO" 'git clean -fd build'
clean_case allow f          "$REPO" 'git clean -f'
clean_case allow n          "$REPO" 'git clean -n'
clean_case allow no-clean   "$REPO" 'git status -x -d'
clean_case allow no-git     "$REPO" 'make clean -d -x'
clean_case allow cleanup    "$REPO" 'git log -d -x --grep cleanup'
clean_case allow plain-fdx  "$PLAIN" 'git clean -fdx'
clean_case allow plain-path "$PLAIN" 'git clean -fx .'
clean_case allow plain-pwsh "$PLAIN" 'git clean -fdx' PowerShell

# J3. Away from the archive, with a word that sends git somewhere else (#805). The guard does not look at where:
# a cd word, a -C, --git-dir, --work-tree, GIT_DIR= or GIT_WORK_TREE= next to a git clean with x or X is denied from
# every working directory, also where no repository holds an archive.
# spec-example: correction-archive / a git clean sent to another directory
ELSEWHERE_TEXT="does not look at where"
away_case() { # <deny|allow> <label> <command> [tool]
  clean_case "$1" "away-$2" "$PLAIN" "$3" "${4:-Bash}"
  [ "$1" = deny ] || return 0
  assert_output_grep "away-$2: the denial is the text for another directory" "$ELSEWHERE_TEXT" "$WORK/hook-clean-away-$2.out"
}
away_case deny cd-repo     'cd ../repo && git clean -fdx'
away_case deny cd-nothing  'cd build && git clean -fdx'
away_case deny cd-abs      "cd \"$REPO\" && git clean -fdX"
away_case deny cd-fx       'cd ../repo && git clean -fx'
away_case deny cd-later    'git clean -fdx; cd ..'
away_case deny pushd       'pushd ../repo; git clean -fdx; popd'
away_case deny dash-C      'git -C ../repo clean -fdx'
away_case deny dash-C-abs  "git -C $REPO clean -fx ."
away_case deny C-other     'make -C ../repo all && git clean -fdx'
away_case deny env-C       'env -C ../repo git clean -fdx'
away_case deny work-tree   'git --work-tree=../repo --git-dir=../repo/.git clean -fdx'
away_case deny work-tree2  'git --work-tree ../repo clean -fdx'
away_case deny git-dir     'git --git-dir ../repo/.git clean -fdx'
away_case deny env-wt      'GIT_WORK_TREE=../repo git clean -fdx'
away_case deny env-gd      'GIT_DIR=../repo/.git git clean -fdx'
away_case deny gc-program  'cd ../repo && git-clean -fdx'
away_case deny subshell    '(cd ../repo && git clean -fdx)'
away_case deny ps-sl       'Set-Location ..\repo; git clean -fdx' PowerShell
away_case deny ps-sl-bash  'pwsh -c "Set-Location ../repo; git clean -fdx"'
# not denied away from the archive: no x or X, no git clean, or no word that sends git elsewhere
away_case allow cd-fd      'cd ../repo && git clean -fd'
away_case allow C-fd       'git -C ../repo clean -fd'
away_case allow cd-status  'cd ../repo && git status -x'
away_case allow lower-c    'git -c clean.requireForce=false clean -fdx'
away_case allow bare       'git clean -fdx'
away_case allow bare-path  'git clean -fx .'
away_case allow path-cd    'git clean -fdx tools/cd'
# Away from the archive git, clean and the flag stand in one command of the line (cut at ; & | and line breaks):
# this rule applies in every repository, so words spread over several commands do not add up to a git clean.
# (review of this change: without the cut, each of the four allowed lines below was denied for every user)
# spec-example: correction-archive / git, clean and the flag stand in one command away from the archive
away_case allow gradle     'cd app && git pull && ./gradlew clean build -x test'
away_case allow make-curl  'cd app && git status && make clean && curl -X POST https://example.test/hook'
away_case allow echo-tar   'git -C ../repo status; echo clean; tar -xzf a.tgz'
away_case allow lines      "$(printf 'cd app\ngit fetch\nnpm run clean\n[ -x bin/run ] && bin/run')"
away_case deny  sh-c       'cd ../repo; sh -c "git clean -fdx"'
away_case deny  xargs-flag 'cd ../repo && echo . | xargs git clean -fx'
away_case deny  contline   "$(printf 'cd ../repo && git clean \\\n -fdx')"
away_case deny  one-cmd    'cd ../repo && git log -x --grep clean'
away_case allow flag-piped 'cd ../repo && echo -fdx | xargs git clean'
# near the archive the words are still read over the whole command
clean_case deny near-spread "$REPO" 'git status && make clean -x'
# near the archive the first text stays, with or without such a word
clean_case deny near-cd "$REPO" 'cd sub && git clean -fdx'
refute_output_grep "near the archive the denial is the first text" "$ELSEWHERE_TEXT" "$WORK/hook-clean-near-cd.out"
assert_output_grep "away: the denial says how to run it" "as its working directory" "$WORK/hook-clean-away-cd-repo.out"
assert_output_grep "away: the denial leaves it to the user otherwise" "ask the user" "$WORK/hook-clean-away-cd-repo.out"

# ── K. git stash --all (#805) ──────────────────────────────────────────────
echo "K. git stash --all"

# What git itself does (measured with git 2.55). `git stash --all` (-a) reads every ignored file before it removes
# any. An archive entry of mode 0000 cannot be read, so the stash fails and nothing leaves the work tree. Where the
# mode does not hold (a readable entry: root, Windows, a mode somebody changed) the archive moves into the stash.
# spec-example: correction-archive / what git stash does to the archive
STASH_N=0
stash_probe() { # <locked|readable> <refused|kept|stashed> <git stash arguments...>
  local state="$1" want="$2" dir got rc; shift 2
  STASH_N=$((STASH_N + 1)); dir="$WORK/stash-$STASH_N"
  mkdir -p "$dir"; git_fixture_init "$dir"
  printf 'x\n' >"$dir/tracked"
  git -C "$dir" add tracked && git -C "$dir" commit -q -m init || fail "stash fixture $STASH_N" "commit failed"
  run_in "$dir" "stash-arch-$STASH_N" archive comment 5805214375 --from-file "$WORK/old.md" --repo o/r
  [ "$RC" = 0 ] || fail "stash fixture $STASH_N" "the helper wrote no archive"
  [ "$state" = locked ] || chmod u+r "$dir/.claude/.idd/archive/edits/$ID1.md"
  printf 'y\n' >>"$dir/tracked"
  (cd "$dir" && git stash "$@") >/dev/null 2>&1; rc=$?
  if [ -e "$dir/.claude/.idd/archive/edits/$ID1.md" ] && [ -e "$dir/.claude/.idd/archive/edits/$ID1.repo" ]; then got=kept; else got=stashed; fi
  # refused = kept, and git said no
  if [ "$want" = refused ] && [ "$got" = kept ]; then got=refused; fi
  assert_eq "git stash $* ($state entry): archive $want" "$want" "$got"
  if [ "$want" = refused ]; then
    refute "git stash $* ($state entry): git exits non-zero" test "$rc" -eq 0
    assert_eq "git stash $* ($state entry): no stash was made" "0" "$(git -C "$dir" stash list | wc -l | tr -d ' ')"
    assert_eq "git stash $* ($state entry): the tracked change is still in the work tree" " M tracked" "$(git -C "$dir" status --porcelain)"
  fi
  if [ "$want" = stashed ]; then
    assert_eq "git stash $* ($state entry): the archive is in the stash" "1" "$(git -C "$dir" stash list | wc -l | tr -d ' ')"
    assert_true "git stash $* ($state entry): git can print the entry from the stash" \
      "git -C '$dir' show 'stash@{0}^3:.claude/.idd/archive/edits/$ID1.md' | grep -q '$SECRET'"
  fi
}
if [ "$(id -u)" = "0" ]; then
  pass "git stash --all with a mode 0000 entry skipped: running as root, mode bits do not apply"
else
  stash_probe locked refused --all
  stash_probe locked refused -a
  stash_probe locked refused push -a
  stash_probe locked refused push --all -m wip
fi
stash_probe readable stashed --all
stash_probe readable stashed -a
stash_probe readable stashed push -a
# without --all the archive is not touched, whatever its mode
stash_probe locked   kept -u
stash_probe readable kept --include-untracked
stash_probe readable kept push

# ── M. where the archive is kept when the common git directory is not `.git` (#875) ──────────────────────────────────
echo "M. submodule, bare repository, separate git directory"
# spectra-scenario: correction-archive / A correction made in a linked worktree of a submodule / where an entry is written
# git refuses file URLs for submodules unless the caller allows them: the permission is in this sandbox's own config
git config --global protocol.file.allow always
EDITS=".claude/.idd/archive/edits"
LIBR="$WORK/m-lib"; TOPR="$WORK/m-top"; mkdir -p "$LIBR" "$TOPR" "$WORK/m-sep"
git_fixture_init "$LIBR"; git -C "$LIBR" commit -q --allow-empty -m lib
git_fixture_init "$TOPR"; git -C "$TOPR" commit -q --allow-empty -m top
git -C "$TOPR" submodule add -q "file://$LIBR" sub >/dev/null 2>&1
SUB="$TOPR/sub"
require "fixture: the submodule keeps its git directory in .git/modules" test -d "$TOPR/.git/modules/sub"
git -C "$SUB" worktree add -q --detach "$WORK/m-wt" 2>/dev/null
run_in "$WORK/m-wt" m1 archive comment 71 --from-file "$WORK/old.md" --repo o/r
M1="$(cat "$WORK/m1.out")"
assert_exit "archive in a linked worktree of a submodule succeeds" 0 "$RC"
assert_file_exists "the entry is in the submodule's own working tree" "$SUB/$EDITS/$M1.md"
refute "nothing is written in the linked worktree" test -e "$WORK/m-wt/.claude"
refute "nothing is written in the git directory" test -e "$TOPR/.git/modules/sub/.claude"
assert_eq "git status of the submodule does not show it" "" "$(git -C "$SUB" status --porcelain --untracked-files=all)"
run_in "$WORK/m-wt" m2 restore "$M1" --repo o/r
assert_exit "restore from the linked worktree finds it" 0 "$RC"
git -C "$SUB" worktree remove "$WORK/m-wt"
assert_file_exists "the entry survives git worktree remove" "$SUB/$EDITS/$M1.md"
run_in "$SUB" m3 archive comment 72 --from-file "$WORK/old.md" --repo o/r
assert_file_exists "archive in the submodule checkout itself: the same place" "$SUB/$EDITS/$(cat "$WORK/m3.out").md"

# no_place <label> <dir>: archive cannot tell the main working tree → exit 7, the reason, nothing written
no_place() {
  run_in "$2" "$1" archive comment 73 --from-file "$WORK/old.md" --repo o/r
  assert_exit "$1: archive refuses" 7 "$RC"
  assert_output_grep "$1: it says why" "main working tree cannot be told" "$WORK/$1.err"
  assert_output_grep "$1: and that nothing was written" "nothing was written" "$WORK/$1.err"
  assert_eq "$1: no backup id" "" "$(cat "$WORK/$1.out")"
  refute "$1: nothing is written" test -e "$2/.claude"
}
git clone -q --bare "$LIBR" "$WORK/m-bare.git" 2>/dev/null
git -C "$WORK/m-bare.git" worktree add -q --detach "$WORK/m-bwt" 2>/dev/null
no_place m-bare "$WORK/m-bwt"
git_fixture_init "$WORK/m-sep" --separate-git-dir="$WORK/m-meta"; git -C "$WORK/m-sep" commit -q --allow-empty -m sep
git -C "$WORK/m-sep" worktree add -q --detach "$WORK/m-swt" 2>/dev/null
no_place m-separate "$WORK/m-swt"
run_in "$WORK/m-sep" m4 archive comment 74 --from-file "$WORK/old.md" --repo o/r
assert_file_exists "a separate git directory, asked from its main working tree: written there" "$WORK/m-sep/$EDITS/$(cat "$WORK/m4.out").md"

# spectra-scenario: correction-archive / Entries an earlier version wrote in a linked worktree / where restore looks
# put_old <root> <id> <text file>: an entry as the earlier version left it in a linked worktree
put_old() {
  mkdir -p "$1/$EDITS"; cp "$3" "$1/$EDITS/$2.md"; printf 'o/r' >"$1/$EDITS/$2.repo"; chmod 0000 "$1/$EDITS/$2.md"
}
OLD1="comment-81-20260101T000000Z"
git -C "$SUB" worktree add -q --detach "$WORK/m-old" 2>/dev/null
put_old "$WORK/m-old" "$OLD1" "$WORK/old.md"
for from in "$WORK/m-old" "$SUB"; do
  rm -f "$WORK/gh_stdin"
  run_in "$from" m5 restore "$OLD1" --repo o/r
  assert_exit "restore from ${from##*/} finds an entry in the old place" 0 "$RC"
  require "restore from ${from##*/}: the archived bytes are sent" cmp -s "$WORK/old.md" "$WORK/gh_stdin"
  run_in "$from" m6 restore --target comment:81 --repo o/r
  assert_exit "the lookup from ${from##*/} finds it" 0 "$RC"
  assert_eq "the lookup from ${from##*/} prints its id once" "BACKUP_ID=$OLD1" "$(cat "$WORK/m6.out")"
done
assert_eq "the entry is mode 0000 again" "0o0" "$(mode_of "$WORK/m-old/$EDITS/$OLD1.md")"
put_old "$WORK/m-bwt" "$OLD1" "$WORK/old.md"
run_in "$WORK/m-bwt" m7 restore "$OLD1" --repo o/r
assert_exit "a worktree of a bare repository: its old entry is restored" 0 "$RC"
run_in "$WORK/m-bwt" m8 restore --target comment:81 --repo o/r
assert_eq "... and offered by the lookup" "BACKUP_ID=$OLD1" "$(cat "$WORK/m8.out")"
# the same id in two places: the same text is one version; two different texts are not chosen between
put_old "$SUB" "$OLD1" "$WORK/old.md"
run_in "$SUB" m9 restore "$OLD1" --repo o/r
assert_exit "the same entry in both places → restored" 0 "$RC"
run_in "$SUB" m10 restore --target comment:81 --repo o/r
assert_eq "... and offered once" "BACKUP_ID=$OLD1" "$(cat "$WORK/m10.out")"
OLD2="comment-82-20260101T000000Z"; echo "another text" >"$WORK/other.md"
put_old "$SUB" "$OLD2" "$WORK/old.md"; put_old "$WORK/m-old" "$OLD2" "$WORK/other.md"
rm -f "$WORK/gh_args"
run_in "$SUB" m11 restore "$OLD2" --repo o/r
assert_exit "one id, two texts → exit 2" 2 "$RC"
assert_output_grep "... it names the other folder" "m-old" "$WORK/m11.err"
refute "... nothing is sent" test -e "$WORK/gh_args"
refute_output_grep "... and no archived text is shown" "$SECRET" "$WORK/m11.err"
run_in "$SUB" m19 restore --target comment:82 --repo o/r
assert_eq "... the lookup prints the id once" "BACKUP_ID=$OLD2" "$(cat "$WORK/m19.out")"
# an entry in the old place passes the same checks
printf 'x/y' >"$WORK/m-old/$EDITS/$OLD1.repo"; rm -f "$SUB/$EDITS/$OLD1.md" "$SUB/$EDITS/$OLD1.repo"
run_in "$SUB" m12 restore "$OLD1" --repo o/r
assert_exit "an old entry of another repository → exit 2" 2 "$RC"
mkdir -p "$WORK/m-shipped"; put_old "$WORK/m-shipped" "comment-83-20260101T000000Z" "$WORK/old.md"
git -C "$SUB" worktree add -q --detach "$WORK/m-link" 2>/dev/null
mkdir -p "$WORK/m-link/.claude/.idd/archive"; ln -s "$WORK/m-shipped/$EDITS" "$WORK/m-link/$EDITS"
run_in "$SUB" m13 restore comment-83-20260101T000000Z --repo o/r
assert_exit "an old place behind a symlink is not read → exit 2" 2 "$RC"
assert_output_grep "... and the message names it" "m-link was left out" "$WORK/m13.err"
rm -f "$WORK/m-old/$EDITS/$OLD1.repo"; printf 'o/r' >"$WORK/m-old/$EDITS/$OLD1.repo"
run_in "$SUB" m16 restore "$OLD1" --repo o/r
assert_exit "... and it does not shut off the entries of the other places" 0 "$RC"
run_in "$SUB" m14 restore --target comment:83 --repo o/r
assert_eq "... and the lookup does not offer it" "2:" "$RC:$(cat "$WORK/m14.out")"
run_in "$WORK/m-swt" m17 restore "$(cat "$WORK/m4.out")" --repo o/r
assert_exit "asked where the main working tree cannot be told, an entry kept there → exit 5" 5 "$RC"
assert_output_grep "... and the message says where it did not look" "only the linked worktrees were searched" "$WORK/m17.err"
(cd "$SUB" && GIT_DIR="$LIBR/.git" python3 "$HELPER" archive comment 75 --from-file "$WORK/old.md" --repo o/r) >"$WORK/m18.out" 2>&1
assert_file_exists "a GIT_DIR in the environment does not send the entry elsewhere" "$SUB/$EDITS/$(cat "$WORK/m18.out").md"
assert_eq "... and git ignores it there" "" "$(git -C "$SUB" status --porcelain --untracked-files=all)"
run_in "$NOGIT" m15 restore "$OLD1" --repo o/r
assert_exit "restore outside a git repository → exit 7" 7 "$RC"

# ── N. an entry of a linked worktree that does not pass, next to a good one (PR #878 review) ─────────────────────────
echo "N. a bad old entry does not shut off the good one"
# spectra-scenario: correction-archive / Entries an earlier version wrote in a linked worktree / where restore looks
NR="$WORK/n-repo"; mkdir -p "$NR"; git_fixture_init "$NR"; git -C "$NR" commit -q --allow-empty -m n
IDN="comment-91-20260101T000000Z"
git -C "$NR" worktree add -q -b n-ships "$WORK/n-ships" 2>/dev/null
mkdir -p "$WORK/n-ships/$EDITS"; cp "$WORK/other.md" "$WORK/n-ships/$EDITS/$IDN.md"; printf 'o/r' >"$WORK/n-ships/$EDITS/$IDN.repo"
git -C "$WORK/n-ships" add -f "$EDITS"; git -C "$WORK/n-ships" commit -q -m ships
git -C "$NR" worktree add -q --detach "$WORK/n-other" 2>/dev/null
# both <label> <id> <restore rc> <lookup answer>: what the lookup prints and what restore <id> takes agree
both() {
  rm -f "$WORK/gh_stdin" "$WORK/gh_args"
  run_in "$NR" "$1" restore "$2" --repo o/r
  assert_exit "$1: restore <id>" "$3" "$RC"
  if [ "$3" = 0 ]; then require "$1: the good entry is sent" cmp -s "$WORK/old.md" "$WORK/gh_stdin"
  else refute "$1: nothing is sent" test -e "$WORK/gh_args"; fi
  run_in "$NR" "$1-l" restore --target "comment:$(printf '%s' "$2" | cut -d- -f2)" --repo o/r
  assert_eq "$1: the lookup" "$4" "$(cat "$WORK/$1-l.out")"
}
both n-only-tracked "$IDN" 2 ""
assert_output_grep "n-only-tracked: the message names the folder" "n-ships" "$WORK/n-only-tracked.err"
put_old "$NR" "$IDN" "$WORK/old.md"
both n-tracked "$IDN" 0 "BACKUP_ID=$IDN"
put_old "$WORK/n-other" "$IDN" "$WORK/other.md"; printf 'x/y' >"$WORK/n-other/$EDITS/$IDN.repo"
both n-other-repo "$IDN" 0 "BACKUP_ID=$IDN"
assert_output_grep "n-other-repo: the entry left out is named" "n-other" "$WORK/n-other-repo.err"
rm -f "$WORK/n-other/$EDITS/$IDN.md"; ln -s "$WORK/other.md" "$WORK/n-other/$EDITS/$IDN.md"
both n-symlink "$IDN" 0 "BACKUP_ID=$IDN"
# the main working tree's own entry is the bad one: no other place answers for it
rm -f "$WORK/n-other/$EDITS/$IDN.md"; put_old "$WORK/n-other" "$IDN" "$WORK/old.md"; printf 'x/y' >"$NR/$EDITS/$IDN.repo"
both n-main-bad "$IDN" 2 ""
assert_output_grep "n-main-bad: the message names the folder" "n-repo" "$WORK/n-main-bad.err"
rm -f "$NR/$EDITS/$IDN.md" "$NR/$EDITS/$IDN.repo"
both n-old-good "$IDN" 0 "BACKUP_ID=$IDN"
printf 'x/y' >"$WORK/n-other/$EDITS/$IDN.repo"
both n-all-bad "$IDN" 2 ""
# a known limit: a submodule inside a linked worktree of the superproject is its own main working tree
git -C "$TOPR" commit -q -m sub; git -C "$TOPR" worktree add -q --detach "$WORK/n-top" 2>/dev/null
git -C "$WORK/n-top" submodule update -q --init >/dev/null 2>&1
run_in "$WORK/n-top/sub" n-limit archive comment 92 --from-file "$WORK/old.md" --repo o/r
assert_file_exists "a submodule in a worktree of the superproject: kept in that checkout" "$WORK/n-top/sub/$EDITS/$(cat "$WORK/n-limit.out").md"

print_summary "correction-archive"
