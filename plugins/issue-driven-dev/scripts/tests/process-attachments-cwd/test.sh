#!/usr/bin/env bash
# test.sh — process-attachments.sh works in the clone named by --cwd, and the
# four skills hand their resolved $CWD to it (PsychQuant/issue-driven-development#325)
#
# A skill run as `/idd-all #383 --cwd <clone>` from a session in another repo
# called the helper with no directory. The helper then asked the SESSION's repo
# for the issue ("Could not resolve to an issue…") and looked for
# `.claude/.idd/attachments/` in the session directory. An issue that has
# attachments went through diagnose → implement → verify → close as if it had
# none, and no step said so.
#
# Layout used below:
#   $W/session   where the caller stands; its IDD config names wrong/repo
#   $W/target    the clone passed as --cwd; its IDD config names octo/target
# `gh` is a stub that logs its arguments and the directory it was run in.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
HELPER="$PLUGIN/scripts/process-attachments.sh"

. "$HERE/../../lib/assert-helpers.sh"

W="$(mktemp -d)" || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf -- "$W"' EXIT
W="$(cd "$W" && pwd -P)"

mkdir -p "$W/bin" "$W/session/.claude/.idd" "$W/target/.claude/.idd"
printf '{"github_repo": "wrong/repo"}\n'  > "$W/session/.claude/.idd/local.json"
printf '{"github_repo": "octo/target"}\n' > "$W/target/.claude/.idd/local.json"

cat > "$W/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\t%s\n' "$PWD" "$*" >> "$GH_LOG"
case "$1 $2" in
  "api repos/"*/issues/*/comments\?*) jq '[.comments[] | {body}]' "$GH_BODY" ;;   # the issue is read over REST (#416)
  "api repos/"*/issues/*) jq '{body}' "$GH_BODY" ;;
  *) echo "stub gh: unexpected call: $*" >&2; exit 1 ;;
esac
STUB
chmod +x "$W/bin/gh"
export GH_LOG="$W/gh.log" GH_BODY="$W/body.json"
printf '{"body": "no attachments here", "comments": []}\n' > "$GH_BODY"

# run_from <dir> args… → runs the helper standing in <dir>; output in $W/out, sets RC
run_from() {
  local dir="$1"; shift
  : > "$GH_LOG"
  ( cd "$dir" && PATH="$W/bin:$PATH" IDD_CALLER=idd-diagnose bash "$HELPER" "$@" ) > "$W/out" 2>&1; RC=$?
}
ATT=".claude/.idd/attachments/issue-7"
# An issue without attachments gets no manifest of its own (#404); one that is there is brought up to date, and that
# shows where the helper writes.
old_manifest() { mkdir -p "$1/$ATT"; printf '{"issue":7,"files":[{"filename":"a","url":"u"}]}\n' > "$1/$ATT/_manifest.json"; }
files_in() { jq -c .files "$1/$ATT/_manifest.json" 2>/dev/null; }

# ── download: asks the target's repo, writes in the target ───────────────────
old_manifest "$W/target"; run_from "$W/session" download 7 --cwd "$W/target"
assert_eq "download --cwd: exit 0" 0 "$RC"
assert_eq "download --cwd: the manifest of the target clone is written" "[]" "$(files_in "$W/target")"
assert_file_absent "download --cwd: nothing written in the session directory" "$W/session/.claude/.idd/attachments"
assert_output_grep "download --cwd: the issue is asked of the target's repo" 'api repos/octo/target/issues/7' "$GH_LOG"
refute_output_grep "download --cwd: the session's repo is never asked" 'wrong/repo' "$GH_LOG"
assert_eq "download --cwd: gh runs in the target clone" "$W/target" "$(cut -f1 "$GH_LOG" | sort -u)"

# --repo still wins over the target's configuration
run_from "$W/session" download 7 --cwd "$W/target" --repo octo/explicit
assert_output_grep "download --cwd --repo: the explicit repo is asked" 'api repos/octo/explicit/issues/7' "$GH_LOG"
refute_output_grep "download --cwd --repo: not the configured one"     'octo/target'          "$GH_LOG"
old_manifest "$W/target"; run_from "$W/session" download 7 --repo octo/explicit --cwd "$W/target"
assert_eq "flag order does not matter" "[]" "$(files_in "$W/target")"
assert_file_absent "flag order: still nothing in the session directory" "$W/session/.claude/.idd/attachments"

# what the fix removes: the same call without --cwd works on the session's repo
rm -rf -- "$W/target/.claude/.idd/attachments"
run_from "$W/session" download 7
assert_output_grep "without --cwd: the session's repo is asked (the case #325 hit)" 'api repos/wrong/repo/issues/7' "$GH_LOG"
assert_file_absent "without --cwd: the target clone gets no manifest" "$W/target/$ATT/_manifest.json"
rm -rf -- "$W/session/.claude/.idd/attachments"

# ── check: reads the target's manifest ───────────────────────────────────────
mkdir -p "$W/target/$ATT"
printf 'x' > "$W/target/$ATT/shot.png"
printf '{"issue": 7, "files": [{"url": "https://github.com/user-attachments/files/1/shot.png", "filename": "shot.png"}]}\n' > "$W/target/$ATT/_manifest.json"
printf '{"body": "see https://github.com/user-attachments/files/1/shot.png", "comments": []}\n' > "$GH_BODY"
run_from "$W/session" check 7 --cwd "$W/target" --repo octo/target
assert_eq "check --cwd: manifest in the target covers the issue → exit 0" 0 "$RC"
assert_output_grep "check --cwd: says up-to-date" 'Manifest up-to-date for #7' "$W/out"
run_from "$W/session" check 7 --repo octo/target
assert_eq "check without --cwd: the manifest is not found from the session → exit 1" 1 "$RC"

# ── verify: reads the target's manifest and files ────────────────────────────
run_from "$W/session" verify 7 --cwd "$W/target" --repo octo/target
assert_eq "verify --cwd: files present in the target → exit 0" 0 "$RC"
assert_output_grep "verify --cwd: says all present" 'All attachments present for #7' "$W/out"
rm -f -- "$W/target/$ATT/shot.png"
run_from "$W/session" verify 7 --cwd "$W/target" --repo octo/target
assert_eq "verify --cwd: a file gone from the target → exit 1" 1 "$RC"
run_from "$W/session" verify 7 --repo octo/target
assert_eq "verify without --cwd: exit 0 …" 0 "$RC"
assert_output_grep "… because it finds no manifest and skips (the quiet miss)" 'No manifest for #7' "$W/out"
printf 'x' > "$W/target/$ATT/shot.png"

# ── a --cwd that cannot be used is "cannot tell", never a run somewhere else ──
run_from "$W/session" verify 7 --cwd "$W/no-such-dir" --repo octo/target
assert_eq "--cwd to a missing directory → exit 2" 2 "$RC"
assert_output_grep "…and says which path" "cannot enter '$W/no-such-dir'" "$W/out"
assert_eq "…and gh is not called" "" "$(cat "$GH_LOG")"
run_from "$W/session" download 7 --cwd "$W/no-such-dir" --repo octo/target
assert_eq "download --cwd to a missing directory → exit 2" 2 "$RC"
assert_file_absent "…and nothing is written in the session directory" "$W/session/.claude/.idd/attachments"
run_from "$W/session" verify 7 --cwd
assert_eq "--cwd with no value → exit 2" 2 "$RC"
run_from "$W/session" verify 7 --cwd ""
assert_eq "--cwd with an empty value → exit 2" 2 "$RC"

# a relative --cwd is taken from where the caller stands. Exit 0 alone does not show it: a helper that
# ignored --cwd would find no manifest in $W, skip, and exit 0 as well (#784)
run_from "$W" verify 7 --cwd target --repo octo/target
assert_eq "relative --cwd → exit 0" 0 "$RC"
assert_output_grep "relative --cwd: …and the target's files were checked" 'All attachments present for #7' "$W/out"

# ── the four skills pass their resolved values ───────────────────────────────
for pair in "idd-diagnose:download" "idd-implement:check" "idd-verify:check" "idd-close:verify"; do
  skill="${pair%%:*}"; cmd="${pair##*:}"
  line=$(grep -v '^[[:space:]]*#' "$PLUGIN/skills/$skill/SKILL.md" | grep -F "IDD_CALLER=$skill " | grep -F 'process-attachments.sh')
  assert_eq   "$skill: one executable call of the helper" 1 "$(printf '%s\n' "$line" | grep -c .)"
  number='$NUMBER'; [ "$skill" != idd-verify ] || number='$I'   # verify asks for each issue it was given (#914)
  assert_grep "$skill: it is the $cmd call"               "process-attachments.sh\" $cmd \"$number\"" "$line"
  assert_grep "$skill: passes --cwd \"\${CWD:-\$PWD}\""    '--cwd "${CWD:-$PWD}"' "$line"
  assert_grep "$skill: passes --repo \"\$GITHUB_REPO\""    '--repo "$GITHUB_REPO"' "$line"
done

# idd-close's Step 1.4 block, run as written from the session directory with $CWD set
awk '
  /^[[:space:]]*# <<< attachments-verify[[:space:]]*$/ { exit }
  inblk { print }
  /^[[:space:]]*# >>> attachments-verify[[:space:]]*$/ { inblk = 1 }
' "$PLUGIN/skills/idd-close/SKILL.md" > "$W/verify.sh"
assert_true "idd-close: Step 1.4 block found" '[ -s "$W/verify.sh" ]'
rc=$( cd "$W/session" && PATH="$W/bin:$PATH" CLAUDE_PLUGIN_ROOT="$PLUGIN" NUMBER=7 GITHUB_REPO=octo/target CWD="$W/target" \
        bash "$W/verify.sh" > "$W/out" 2>&1; echo $? )
assert_eq "idd-close Step 1.4 with \$CWD: reads the target's manifest → exit 0" 0 "$rc"
assert_output_grep "…and reports the files present" 'All attachments present for #7' "$W/out"
rc=$( cd "$W/target" && PATH="$W/bin:$PATH" CLAUDE_PLUGIN_ROOT="$PLUGIN" NUMBER=7 GITHUB_REPO=octo/target \
        bash "$W/verify.sh" > "$W/out" 2>&1; echo $? )
assert_eq "idd-close Step 1.4 without \$CWD: the current directory is used → exit 0" 0 "$rc"
assert_output_grep "…and reports the files present there (a skip for no manifest exits 0 too, #784)" 'All attachments present for #7' "$W/out"

# #914: idd-verify's Step 1.5 block asks for every issue it reviews; the exit code is the worst one
awk '/^### Step 1.5: / {f = 1} f && /^```bash/ {b = 1; next} b && /^```/ {exit} b' "$PLUGIN/skills/idd-verify/SKILL.md" > "$W/check.sh"
mkdir -p "$W/stub/scripts"; printf '#!/usr/bin/env bash\necho "$1 $2" >> "$CALLS"; exit "$(cat "$CALLS.$2" 2>/dev/null || echo 0)"\n' > "$W/stub/scripts/process-attachments.sh"
checked() { # the issues given  those the pull request names → what was asked | the exit code | what was said
  : > "$W/calls"; local out rc
  out=$(CALLS="$W/calls" CLAUDE_PLUGIN_ROOT="$W/stub" CWD="$W" GITHUB_REPO=octo/target NUMBER="${1%% *}" USER_ISSUES="$1" REFD_ISSUES="$2" bash "$W/check.sh" 2>&1); rc=$?
  printf '%s|%s|%s' "$(tr '\n' ' ' < "$W/calls")" "$rc" "$out"
}
echo 1 > "$W/calls.82"; echo 2 > "$W/calls.8"
assert_eq "idd-verify Step 1.5: every issue is asked for, and the worst answer is the exit code" \
  "check 80 check 82 check 8 |2|attachments of #82: exit 1
attachments of #8: exit 2" "$(checked "80 82 8" "80 82 8")"
assert_eq "… one issue as before" "check 82 |1|" "$(checked 82 82)"
assert_eq "… nothing to say when it is complete" "check 80 |0|" "$(checked 80 "80 9")"
assert_eq "… with --pr alone, the issues of the pull request" "check 80 check 9 |0|" "$(checked "" "80 9")"
assert_eq "… and no issue at all is not \"nothing is missing\"" "|2|no issue: the list of Step 0.5 was lost" "$(checked "" "")"

# the convention says so where the --cwd rule is written down
assert_output_grep "cross-repo-cwd.md: helper scripts are outside the substitution rule" \
  'A helper script the skill calls is outside this rule (#325)' "$PLUGIN/references/cross-repo-cwd.md"

print_summary "process-attachments-cwd"
