#!/usr/bin/env bash
# test.sh — a clone of someone else's repository is recognised, and its configuration stays out of it (#192, #193).
#
# The blocks are cut out of the SKILL.md files and run as written, under bash, /bin/bash and zsh (the shell of
# Claude Code's Bash tool), outside a Claude Code cloud session:
#
#   idd-issue   Step 0.5.E and the gate of Stage 4.5
#   idd-config  `init`, the detection and the files it writes for someone else's clone
#   idd-all     Phase 0.5, the path and the interaction of a run
#
# `gh` is a stub that answers from the environment, with jq behind -q and --jq. What the person is asked is prose
# for the model: of it, only the wording is checked.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
REPO="$(cd "$PLUGIN/../.." && pwd)"
SK="$PLUGIN/skills"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup
TMP="$(git_fixture_mktemp)" || exit 1

# zsh runs without the user's startup files (-f), through a launcher so that every shell is one word
mkdir -p "$TMP/sh" "$TMP/bin"; printf '#!/bin/sh\nexec zsh -f "$@"\n' > "$TMP/sh/zsh"; chmod +x "$TMP/sh/zsh"
SHELLS="bash /bin/bash"; command -v zsh > /dev/null 2>&1 && SHELLS="$SHELLS $TMP/sh/zsh"

cat > "$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
q=""; what="$1 ${2:-}"
while [ $# -gt 0 ]; do case "$1" in -q|--jq) q="$2"; shift ;; esac; shift; done
case "$what" in
  "api user")  [ "${S_LOGIN:-me}" != unreadable ] || { echo "HTTP 403" >&2; exit 1; }
               j="{\"login\":\"${S_LOGIN:-me}\"}" ;;
  "repo view") [ "${S_VIEW:-ok}" = ok ] || { echo "GraphQL is not reachable" >&2; exit 1; }
               j="{\"isFork\":${S_FORK:-false},\"isPrivate\":false,\"viewerPermission\":\"${S_PERM-READ}\",\"parent\":"
               if [ "${S_FORK:-false}" = true ]; then j="$j{\"nameWithOwner\":\"them/up\"}}"; else j="${j}null}"; fi ;;
  *) echo "unexpected gh call: $what" >&2; exit 1 ;;
esac
if [ -n "$q" ]; then printf '%s\n' "$j" | jq -r "$q"; else printf '%s\n' "$j"; fi
STUB
chmod +x "$TMP/bin/gh"
export PATH="$TMP/bin:$PATH" CLAUDE_PLUGIN_ROOT="$PLUGIN" IDD_GH_BIN="$TMP/bin/gh"
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED

clone() { git_fixture_init "$TMP/$1"; git -C "$TMP/$1" remote add origin "https://github.com/$2.git"; }
clone own me/own; clone org org/x; clone up them/up; clone fork org/up

block() { # file needle out → the first fenced bash block of file that holds needle
  awk -v needle="$2" '
    /^```bash[[:space:]]*$/ { infence = 1; buf = ""; next }
    infence && /^```[[:space:]]*$/ { if (index(buf, needle)) { printf "%s", buf; found = 1; exit } infence = 0; next }
    infence { buf = buf $0 "\n" }
    END { exit found ? 0 : 1 }' "$1" > "$3"
}
IS="$SK/idd-issue/SKILL.md"; CF="$SK/idd-config/SKILL.md"; AL="$SK/idd-all/SKILL.md"
kind='if [ "$IS_FORK" = true ] && [ -n "$UPSTREAM" ]; then echo "kind=fork"; elif [ "$IS_THIRD_PARTY" = true ]; then echo "kind=third-party"; else echo "kind=own"; fi'

block "$IS" 'ORIGIN=$(git remote get-url origin' "$TMP/issue.sh"; RC=$?
assert_exit "the detection of idd-issue is found" 0 "$RC"; printf '%s\n' "$kind" >> "$TMP/issue.sh"
# `init` mixes its questions into the same block, so only the part before them is cut out
block "$CF" 'REPO_JSON=$(gh repo view "$ORIGIN"' "$TMP/init.raw"
awk '/^ORIGIN=/ { print } /^REPO_JSON=/ { on = 1 } /^# 解析順序/ { exit } on' "$TMP/init.raw" > "$TMP/config.sh"
require "the detection of idd-config is found" grep -q 'IS_THIRD_PARTY=true' "$TMP/config.sh"; printf '%s\n' "$kind" >> "$TMP/config.sh"
block "$AL" 'PR_POLICY="absent"' "$TMP/all.sh"; RC=$?
assert_exit "Phase 0.5 of idd-all is found" 0 "$RC"; printf '%s\n' 'echo "$PATH_AXIS|$INTERACTION|$REASON"' >> "$TMP/all.sh"
awk '/^      GATE_ORIGIN=/ { on = 1 } on { print } on && /^      fi$/ { exit }' "$IS" > "$TMP/gate.sh"
require "the detection of the Stage 4.5 gate is found" grep -q 'viewerPermission' "$TMP/gate.sh"; printf '%s\n' 'echo "third=$IS_THIRD_PARTY"' >> "$TMP/gate.sh"

NOTICE="push-permission probe unavailable"
say() { # file clone [VAR=value…] → the last line of stdout; stderr goes to $TMP/err
  local f="$1" c="$2"; shift 2
  (cd "$TMP/$c" && env "$@" "$sh" "$TMP/$f.sh" 2> "$TMP/err") | tail -1
}
noticed() { if [ ! -s "$TMP/err" ]; then echo quiet; elif grep -q "$NOTICE" "$TMP/err"; then echo notice; else echo "stderr: $(cat "$TMP/err")"; fi; }

echo "── which kind of clone it is ──"
# spectra-scenario: third-party-target / The kind of clone decides which question comes / whose clone it is
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"; for f in issue config; do
  assert_eq "[$L] $f: the user's own repository" "kind=own quiet"                "$(say $f own S_PERM=ADMIN) $(noticed)"
  for p in WRITE MAINTAIN ADMIN; do
    assert_eq "[$L] $f: a repository of an organization, $p" "kind=own quiet"    "$(say $f org S_PERM=$p) $(noticed)"
  done
  for p in READ TRIAGE; do
    assert_eq "[$L] $f: someone else's repository, $p" "kind=third-party quiet"  "$(say $f up S_PERM=$p) $(noticed)"
  done
  assert_eq "[$L] $f: a fork is a fork first, whatever the permission" "kind=fork quiet" "$(say $f fork S_FORK=true S_PERM=READ) $(noticed)"
done; done
# spectra-scenario: third-party-target / A permission that cannot be read / the permission is missing
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"; for f in issue config; do
  assert_eq "[$L] $f: an empty permission counts as someone else's, and it says so" "kind=third-party notice" "$(say $f up S_PERM=) $(noticed)"
  assert_eq "[$L] $f: gh repo view failed: the same" "kind=third-party notice"   "$(say $f up S_VIEW=down) $(noticed)"
  assert_eq "[$L] $f: ...also in a repository of an organization" "kind=third-party notice" "$(say $f org S_VIEW=down) $(noticed)"
  assert_eq "[$L] $f: ...but not in the user's own repository" "kind=own quiet"  "$(say $f own S_VIEW=down) $(noticed)"
  assert_eq "[$L] $f: the login cannot be read: nothing tells it is someone else's" "kind=own quiet" "$(say $f up S_LOGIN=unreadable) $(noticed)"
done; done

assert_eq "idd-issue names the three targets of someone else's clone" "Upstream 自己的 tracking repo Local-only" \
  "$(awk '/^\*\*E-TP\. / { on = 1 } /^\*\*E1\. / { exit } on && /^\| \*\*/ { split($0, t, /[*][*]/); printf "%s%s", sep, t[2]; sep = " " }' "$IS")"
assert_eq "idd-config names the same three" "Upstream Your own tracking repo Local-only" \
  "$(awk '/^elif \[ "\$IS_THIRD_PARTY" = "true" \]/ { on = 1 } /^else/ { on = 0 } on && /^      "/ { split($0, t, "\""); sub(/ (\(|—).*/, "", t[2]); printf "%s%s", sep, t[2]; sep = " " }' "$TMP/init.raw")"
assert_eq "neither skill makes the tracking repository" "" "$(grep -n 'gh repo create' "$IS" "$CF")"

echo "── the gate of Stage 4.5 asks again (#193) ──"
# spectra-scenario: git-ignore-block-writer-helper / The run log is ignored in someone else's clone / whose clone the gate is in
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"
  assert_eq "[$L] no write access"                "third=true"  "$(say gate up S_PERM=READ)"
  assert_eq "[$L] the permission cannot be read"  "third=true"  "$(say gate up S_VIEW=down)"
  assert_eq "[$L] the login cannot be read"       "third=false" "$(say gate up S_PERM=READ S_LOGIN=unreadable)"
  assert_eq "[$L] write access"                   "third=false" "$(say gate org S_PERM=WRITE)"
  assert_eq "[$L] the user's own repository"      "third=false" "$(say gate own S_PERM=ADMIN)"
done
assert_eq "in someone else's clone the gate offers two answers, and the carve-out is neither" \
  '`Skip commit (local-only)` `Abort`' \
  "$(awk '/^\*\*Case A-TP/ { on = 1 } /^If NOT a third-party clone/ { exit } on && /^> - / { split($0, t, /[*][*]/); printf "%s%s", sep, t[2]; sep = " " }' "$IS")"

echo "── the path of a run in someone else's clone ──"
run_all() { # repo policy flag [VAR=value…] → path|interaction|reason
  local cfg=""; [ "$2" = absent ] || { cfg="$TMP/policy.json"; printf '{"pr_policy":"%s"}\n' "$2" > "$cfg"; }
  local r="$1" flag="$3"; shift 3
  say all own GITHUB_REPO="$r" CONFIG_PATH="$cfg" PR_FLAG="$flag" IN_CHAIN= "$@"
}
LOCAL='direct-commit|attended|third-party clone, no push access (#192)'
DEFAULT='PR|unattended|pr_policy absent (v2.40.0 default)'
# spectra-scenario: idd-pr-hitl-modes / someone else's clone and no pr_policy / only an absent pr_policy gives way
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"
  assert_eq "[$L] no write access, no pr_policy"           "$LOCAL"   "$(run_all them/up absent '' S_PERM=READ)"
  assert_eq "[$L] the permission cannot be read"           "$LOCAL"   "$(run_all them/up absent '' S_PERM=)"
  assert_eq "[$L] ...and this block prints no notice"      "quiet"    "$(noticed)"
  assert_eq "[$L] the user's own repository"               "$DEFAULT" "$(run_all me/own absent '' S_PERM=ADMIN)"
  assert_eq "[$L] an organization, write access"           "$DEFAULT" "$(run_all org/x absent '' S_PERM=WRITE)"
  assert_eq "[$L] the login cannot be read"                "$DEFAULT" "$(run_all them/up absent '' S_PERM=READ S_LOGIN=unreadable)"
  assert_eq "[$L] pr_policy: always wins"  'PR|unattended|pr_policy=always'          "$(run_all them/up always '' S_PERM=READ)"
  assert_eq "[$L] pr_policy: never wins"   'direct-commit|attended|pr_policy=never'  "$(run_all them/up never '' S_PERM=READ)"
  assert_eq "[$L] --pr wins"               'PR|unattended|flag=--pr'                 "$(run_all them/up absent --pr S_PERM=READ)"
  assert_eq "[$L] --no-pr wins"            'direct-commit|attended|flag=--no-pr'     "$(run_all them/up absent --no-pr S_PERM=READ)"
  assert_eq "[$L] a fork comes first"      'PR|unattended|fork detected (override pr_policy=absent)' "$(run_all org/up absent '' S_FORK=true S_PERM=READ)"
  assert_eq "[$L] gh repo view failed: taken for a fork"   'PR|unattended|fork detected (override pr_policy=absent)' "$(run_all them/up absent '' S_VIEW=down)"
  assert_eq "[$L] ...as before in a Claude Code cloud session" 'PR|unattended|cloud session (#416)' "$(run_all them/up absent '' S_PERM=READ CLAUDE_CODE_REMOTE=true)"
done

echo "── where the configuration goes ──"
block "$CF" '"pr_policy": "never"' "$TMP/files.sh"; RC=$?
assert_exit "the configuration idd-config writes is found" 0 "$RC"
block "$CF" 'IDD third-party clone config' "$TMP/excl-config.sh"; RC=$?
assert_exit "the exclude call of idd-config is found" 0 "$RC"
block "$IS" 'IDD third-party clone config' "$TMP/excl-issue.sh"; RC=$?
assert_exit "the exclude call of idd-issue is found" 0 "$RC"
# spectra-scenario: third-party-target / The configuration of someone else's clone / git does not see the configuration
n=0
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"; for f in excl-config excl-issue; do
  n=$((n + 1)); R="$TMP/place$n"; git_fixture_init "$R"
  printf 'dist/\n' > "$R/.gitignore"; git -C "$R" add .gitignore; git -C "$R" commit -qm x
  (cd "$R" && TARGET=me/track "$sh" "$TMP/files.sh" && "$sh" "$TMP/$f.sh") > /dev/null 2>&1
  C="$R/.claude/.idd/local.json"
  assert_eq "[$L] $f: the chosen target, and no pull requests" "me/track me never" "$(jq -r '"\(.github_repo) \(.github_owner) \(.pr_policy)"' "$C")"
  require   "[$L] $f: git ignores the configuration" git -C "$R" check-ignore -q .claude/.idd/local.json
  require   "[$L] $f: ...the older name too" git -C "$R" check-ignore -q .claude/issue-driven-dev.local.json
  assert_eq "[$L] $f: git status is empty, so the tracked .gitignore is as it was" "" "$(git -C "$R" status --porcelain)"
  assert_eq "[$L] $f: the block is in the exclude file of the clone" 1 "$(grep -c '^# >>> IDD third-party clone config (#192) >>>$' "$R/.git/info/exclude")"
done; done
assert_eq "both skills write the same block" "" "$(diff "$TMP/excl-config.sh" "$TMP/excl-issue.sh")"

echo "── what the documents say ──"
require "pr-flow.md: the default of idd-all gives way in someone else's clone" \
  awk '/^7\. Default/ { on = 1 } /^```/ { on = 0 } on && /#192/ { ok = 1 } END { exit ok ? 0 : 1 }' "$PLUGIN/references/pr-flow.md"
for d in "$PLUGIN/references/pr-flow.md" "$REPO/docs/commands.md"; do
  row=$(grep -E '^\| .*(#192).*\| `\(direct-commit, attended\)` \|' "$d")
  assert_grep "$(basename "$d"): the table has the row of someone else's clone" '`pr_policy` absent' "$row"
done
refute_output_grep "config-protocol.md: idd-all follows pr_policy, it does not enforce --pr" 'always enforces `--pr`' "$PLUGIN/references/config-protocol.md"

print_summary third-party-clone
