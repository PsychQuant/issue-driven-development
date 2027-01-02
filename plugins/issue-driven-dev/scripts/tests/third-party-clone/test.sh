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
# `gh` is a stub that answers from the environment, with jq behind -q and --jq. It prints what the real one prints
# (gh 2.89.0, seen against a local server), also where that is surprising: see the two notes in it. What the person is
# asked is prose for the model: of it, only the wording is checked.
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
printf '%s\n' "$*" >> "$GH_LOG"
q=""; fields=""; what="$1 ${2:-}"
while [ $# -gt 0 ]; do case "$1" in -q|--jq) q="$2"; shift ;; --json) fields="$2"; shift ;; esac; shift; done
case "$what" in
  "api user")  # an HTTP error: the answer of GitHub goes to stdout, as it came, and --jq is not applied. offline: nothing
               case "${S_LOGIN:-me}" in
                 refused) echo '{"message": "Resource not accessible by integration", "status": "403"}'
                          echo "gh: Resource not accessible by integration (HTTP 403)" >&2; exit 1 ;;
                 offline) echo "error connecting to api.github.com" >&2; exit 1 ;;
               esac
               j="{\"login\":\"${S_LOGIN:-me}\"}" ;;
  "repo view") case "${S_VIEW:-ok} $fields" in
                 down\ *|"noperm viewerPermission") echo "HTTP 502: Bad Gateway (https://api.github.com/graphql)" >&2; exit 1 ;;
               esac
               # the parent has an id, a name and an owner, and no nameWithOwner; gh-rest.sh, which answers in a Claude
               # Code cloud session, prints one (S_FORK=rest)
               fork=true
               case "${S_FORK:-false}" in
                 false) fork=false; parent=null ;;
                 rest)  parent='{"name":"up","nameWithOwner":"them/up","owner":{"login":"them"}}' ;;
                 *)     parent='{"id":"R_1","name":"up","owner":{"id":"U_1","login":"them"}}' ;;
               esac
               j=$(printf '{"isFork":%s,"isPrivate":false,"parent":%s,"viewerPermission":"%s"}' "$fork" "$parent" "${S_PERM-READ}" |
                 jq -c --arg f ",$fields," 'with_entries(select(.key as $k | $f | contains(",\($k),")))') ;;
  *) echo "unexpected gh call: $what" >&2; exit 1 ;;
esac
if [ -n "$q" ]; then printf '%s\n' "$j" | jq -r "$q"; else printf '%s\n' "$j"; fi
STUB
chmod +x "$TMP/bin/gh"
export PATH="$TMP/bin:$PATH" CLAUDE_PLUGIN_ROOT="$PLUGIN" IDD_GH_BIN="$TMP/bin/gh" GH_LOG="$TMP/gh.log"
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

# Which of the three cases comes is read from the skills as well. idd-config has an `if` for it, whose branches start
# with a comment that names the case; idd-issue names the order in a sentence, and the condition of each case in its
# heading (`**E-TP. `IS_FORK=false` 且 `IS_THIRD_PARTY=true`**`). Both become `echo kind=<case>`: E2 is a fork, E-TP
# someone else's repository, E1 the user's own; `none` when no condition of idd-issue holds.
block "$IS" 'ORIGIN=$(git remote get-url origin' "$TMP/issue.sh"; RC=$?
assert_exit "the detection of idd-issue is found" 0 "$RC"
ORDER=$(grep '^\*\*解析順序' "$IS" | grep -oE 'E2|E-TP|E1' | tr '\n' ' ')
assert_eq "idd-issue names the fork first, then someone else's repository" "E2 E-TP E1 " "$ORDER"
for k in $ORDER; do
  awk -v k="$k" 'index($0, "**" k ". ") == 1 { split($0, t, /[*][*]/); print t[2] }' "$IS" |
    sed -E 's/^[^ ]* //; s/`([A-Z_]+)=([a-z]+)`/[ "$\1" = \2 ]/g; s/`([A-Z_]+)` 存在/[ -n "$\1" ]/g; s/ 且 / \&\& /g; s/$/ \&\& { echo kind='"$k"'; exit; }/'
done > "$TMP/issue.cases"; echo 'echo kind=none' >> "$TMP/issue.cases"
# `init` mixes its questions into the same block, so only the part before them and the conditions are cut out
block "$CF" 'REPO_JSON=$(gh repo view "$ORIGIN"' "$TMP/init.raw"
awk '/^ORIGIN=/ { print } /^REPO_JSON=/ { on = 1 } /^# 解析順序/ { exit } on' "$TMP/init.raw" > "$TMP/config.sh"
require "the detection of idd-config is found" grep -q 'IS_THIRD_PARTY=true' "$TMP/config.sh"
awk '/^# 解析順序/ { on = 1 } on && /^(if|elif|else|fi)( |$)/ { print }
     on && /^  # E[^:]*:/ { sub(/^  # /, ""); sub(/:.*/, ""); print "  echo kind=" $0 } on && /^fi$/ { exit }' "$TMP/init.raw" > "$TMP/config.cases"
for f in issue config; do
  assert_eq "the three cases of idd-$f are found" 3 "$(grep -cE 'kind=(E2|E-TP|E1)' "$TMP/$f.cases")"
  cat "$TMP/$f.cases" >> "$TMP/$f.sh"
done
block "$AL" 'PR_POLICY="absent"' "$TMP/all.sh"; RC=$?
assert_exit "Phase 0.5 of idd-all is found" 0 "$RC"; printf '%s\n' 'echo "$PATH_AXIS|$INTERACTION|$REASON"' >> "$TMP/all.sh"
awk '/^      GATE_ORIGIN=/ { on = 1 } on { print } on && /^      fi$/ { exit }' "$IS" > "$TMP/gate.sh"
require "the detection of the Stage 4.5 gate is found" grep -q 'viewerPermission' "$TMP/gate.sh"; printf '%s\n' 'echo "third=$IS_THIRD_PARTY"' >> "$TMP/gate.sh"

NOTICE="push-permission probe unavailable"
say() { # file clone [VAR=value…] → the last line of stdout; all of it is in $TMP/out, stderr in $TMP/err, the calls of gh in $GH_LOG
  local f="$1" c="$2"; shift 2; : > "$GH_LOG"
  (cd "$TMP/$c" && env "$@" "$sh" "$TMP/$f.sh" > "$TMP/out" 2> "$TMP/err"); tail -1 "$TMP/out"
}
noticed() { # quiet, notice (that one line and no other), or what stderr holds
  case "$(grep -c '' "$TMP/err") $(grep -c "$NOTICE" "$TMP/err")" in "0 0") echo quiet ;; "1 1") echo notice ;; *) echo "stderr: $(cat "$TMP/err")" ;; esac
}

echo "── which kind of clone it is ──"
# spectra-scenario: third-party-target / The kind of clone decides which question comes / whose clone it is
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"; for f in issue config; do
  assert_eq "[$L] $f: the user's own repository" "kind=E1 quiet"                 "$(say $f own S_PERM=ADMIN) $(noticed)"
  for p in WRITE MAINTAIN ADMIN; do
    assert_eq "[$L] $f: a repository of an organization, $p" "kind=E1 quiet"     "$(say $f org S_PERM=$p) $(noticed)"
  done
  for p in READ TRIAGE; do
    assert_eq "[$L] $f: someone else's repository, $p" "kind=E-TP quiet"         "$(say $f up S_PERM=$p) $(noticed)"
  done
  assert_eq "[$L] $f: ...the permission came with the answer about the fork" "1" "$(grep -c '^repo view' "$GH_LOG")"
  case $f in config) read=E-TP admin=E1 ;; issue) read=none admin=none ;; esac   # idd-issue: E-TP and E1 only for "no fork"
  assert_eq "[$L] $f: a fork is not taken for one, because gh names no nameWithOwner" "kind=$read quiet" "$(say $f fork S_FORK=true S_PERM=READ) $(noticed)"
  assert_eq "[$L] $f: ...nor is one the user may write to" "kind=$admin quiet"   "$(say $f fork S_FORK=true S_PERM=ADMIN) $(noticed)"
  for p in READ ADMIN; do
    assert_eq "[$L] $f: a fork whose parent the answer names, $p" "kind=E2 quiet" "$(say $f fork S_FORK=rest S_PERM=$p) $(noticed)"
  done
done; done
# spectra-scenario: third-party-target / A permission that cannot be read / the permission is missing
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"; for f in issue config; do
  case $f in config) tp=E-TP own=E1 ;; issue) tp=none own=none ;; esac           # no answer: not "no fork" either
  assert_eq "[$L] $f: an empty permission counts as someone else's, and it says so" "kind=E-TP notice" "$(say $f up S_PERM=) $(noticed)"
  assert_eq "[$L] $f: gh repo view failed: the same" "kind=$tp notice"           "$(say $f up S_VIEW=down) $(noticed)"
  assert_eq "[$L] $f: ...also in a repository of an organization" "kind=$tp notice" "$(say $f org S_VIEW=down) $(noticed)"
  assert_eq "[$L] $f: ...but not in the user's own repository" "kind=$own quiet" "$(say $f own S_VIEW=down) $(noticed)"
done; done
# spectra-scenario: third-party-target / The login cannot be read / no answer and an HTTP error
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"; for f in issue config; do
  case $f in config) tp=E-TP ;; issue) tp=none ;; esac
  assert_eq "[$L] $f: no connection for the login: nothing tells it is someone else's" "kind=E1 quiet" "$(say $f up S_LOGIN=offline) $(noticed)"
  assert_eq "[$L] $f: an HTTP error is taken for a login: the permission READ decides" "kind=E-TP quiet" "$(say $f up S_LOGIN=refused) $(noticed)"
  assert_eq "[$L] $f: ...and ADMIN in the user's own repository" "kind=E1 quiet" "$(say $f own S_LOGIN=refused S_PERM=ADMIN) $(noticed)"
  assert_eq "[$L] $f: ...which is someone else's when the permission is missing too" "kind=$tp notice" "$(say $f own S_LOGIN=refused S_VIEW=down) $(noticed)"
done; done

echo "── what the two skills write down for the question and the configuration ──"
awk '/^elif \[ "\$IS_THIRD_PARTY" = "true" \]/ { on = 1 } /^else/ { on = 0 } on' "$TMP/init.raw" > "$TMP/etp-config"
assert_eq "idd-issue names three choices in someone else's clone: the target of each, what is written, the warning upstream, and what does not work without one" \
'| **Upstream**（原作者 `$ORIGIN`） | origin | config `github_repo=$ORIGIN`；⚠ **警示:issue 在原作者公開 repo 上人人可見** |
| **自己的 tracking repo** | 使用者給的 `--target you/repo`（**不自動建**;缺則問） | config `github_repo=<該 repo>` |
| **Local-only** | — | 不開 GitHub issue;提示 GitHub-backed idd-* 暫不可用 |' \
  "$(awk '/^\*\*E-TP\. / { on = 1 } /^\*\*E1\. / { exit } on && /^\| \*\*/' "$IS")"
assert_eq "idd-config names the same three" "Upstream Your own tracking repo Local-only" \
  "$(awk '/^      "/ { split($0, t, "\""); sub(/ (\(|—).*/, "", t[2]); printf "%s%s", sep, t[2]; sep = " " }' "$TMP/etp-config")"
assert_output_grep "idd-config warns that everybody can see an issue upstream" '"Upstream ($ORIGIN) — ⚠ public, visible to the author"' "$TMP/etp-config"
assert_output_grep "idd-config: the tracking repository is the user's to name" '"Your own tracking repo (enter owner/repo) — not auto-created"' "$TMP/etp-config"
assert_eq "neither skill makes the tracking repository" "" "$(grep -n 'gh repo create' "$IS" "$CF")"
assert_eq "idd-config: the target of each choice, none for Local-only" 'Upstream="$ORIGIN" Your tracking repo="<entered owner/repo>" Local-only=""' \
  "$(sed -nE 's/^    "([^"]+)": *TARGET=("[^"]*").*/\1=\2/p' "$TMP/etp-config" | tr '\n' ' ' | sed 's/ $//')"
assert_grep "...and the user is told what does not work" 'GitHub-backed idd-* 暫不可用' "$(grep '"Local-only":' "$TMP/etp-config")"
# a question in someone else's clone, and none in the user's own repository: there the target is origin
behind() { awk -v k="**$1. " 'index($0, k) == 1' "$IS" | sed 's/^.* → //'; }   # case → what its heading says to do
assert_eq "idd-issue asks in someone else's clone" '**強制使用 `AskUserQuestion` 呈現三選項**：' "$(behind E-TP)"
assert_eq "...and not in the user's own repository" '直接用 origin,**寫 config（同既有）**,不需要詢問。與既有行為相同。' "$(behind E1)"
assert_eq "idd-config asks in someone else's clone" 1 "$(grep -c '^  AskUserQuestion($' "$TMP/etp-config")"
assert_eq "...and not in the user's own repository" '  TARGET="$ORIGIN"' \
  "$(awk '/^# 解析順序/ { on = 1 } on && /^fi$/ { exit } own && !/^  #/ { print } on && /^else$/ { own = 1 }' "$TMP/init.raw")"
assert_eq "idd-issue: the configuration of someone else's clone holds pr_policy never" '"pr_policy": "never"' \
  "$(awk '/^\*\*E-TP（third-party clone）額外寫入/ { on = 1 } on && /^1\. / { print; exit }' "$IS" | grep -oE '"pr_policy": "[a-z]+"')"
assert_grep "...and stands at the new path" '`$PWD/.claude/.idd/local.json`' "$(grep '^無論 E1/E2/E-TP 選了什麼' "$IS")"

echo "── the gate of Stage 4.5 asks again (#193) ──"
# spectra-scenario: git-ignore-block-writer-helper / The run log is ignored in someone else's clone / whose clone the gate is in
for sh in $(printf '%s' "$SHELLS"); do L="${sh#"$TMP"/sh/}"
  assert_eq "[$L] no write access"                "third=true"  "$(say gate up S_PERM=READ)"
  assert_eq "[$L] the permission cannot be read"  "third=true"  "$(say gate up S_VIEW=down)"
  assert_eq "[$L] no connection for the login"    "third=false" "$(say gate up S_PERM=READ S_LOGIN=offline)"
  assert_eq "[$L] an HTTP error for the login"    "third=true"  "$(say gate up S_PERM=READ S_LOGIN=refused)"
  assert_eq "[$L] ...and for the permission, in the user's own repository" "third=true" "$(say gate own S_VIEW=down S_LOGIN=refused)"
  for p in WRITE MAINTAIN ADMIN; do
    assert_eq "[$L] write access, $p"             "third=false" "$(say gate org S_PERM=$p)"
  done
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
  assert_eq "[$L] the permission cannot be read"           "$LOCAL"   "$(run_all org/x absent '' S_VIEW=noperm S_PERM=WRITE)"
  assert_eq "[$L] ...and this block prints no notice"      "quiet"    "$(noticed)"
  assert_eq "[$L] the permission is empty"                 "$LOCAL"   "$(run_all them/up absent '' S_PERM=)"
  assert_eq "[$L] the user's own repository"               "$DEFAULT" "$(run_all me/own absent '' S_PERM=ADMIN)"
  for p in WRITE MAINTAIN; do
    assert_eq "[$L] an organization, $p"                   "$DEFAULT" "$(run_all org/x absent '' S_PERM=$p)"
  done
  assert_eq "[$L] no connection for the login"             "$DEFAULT" "$(run_all them/up absent '' S_PERM=READ S_LOGIN=offline)"
  assert_eq "[$L] an HTTP error for the login"             "$LOCAL"   "$(run_all them/up absent '' S_PERM=READ S_LOGIN=refused)"
  assert_eq "[$L] ...in the user's own repository"         "$DEFAULT" "$(run_all me/own absent '' S_PERM=ADMIN S_LOGIN=refused)"
  assert_eq "[$L] pr_policy: always wins"  'PR|unattended|pr_policy=always'          "$(run_all them/up always '' S_PERM=READ)"
  assert_eq "[$L] pr_policy: never wins"   'direct-commit|attended|pr_policy=never'  "$(run_all them/up never '' S_PERM=READ)"
  assert_eq "[$L] --pr wins"               'PR|unattended|flag=--pr'                 "$(run_all them/up absent --pr S_PERM=READ)"
  assert_eq "[$L] --no-pr wins"            'direct-commit|attended|flag=--no-pr'     "$(run_all them/up absent --no-pr S_PERM=READ)"
  assert_eq "[$L] a fork comes first"      'PR|unattended|fork detected (override pr_policy=absent)' "$(run_all org/up absent '' S_FORK=true S_PERM=READ)"
  assert_eq "[$L] gh repo view failed: taken for a fork"   'PR|unattended|fork detected (override pr_policy=absent)' "$(run_all them/up absent '' S_VIEW=down)"
  assert_eq "[$L] ...and it says so, and what to do"       2 "$(grep -cE '^⚠ Could not query fork status|^  Defaulting to PR mode for safety. Pass --no-pr' "$TMP/out")"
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
  for old in json md; do require "[$L] $f: ...the older name too, .$old" git -C "$R" check-ignore -q ".claude/issue-driven-dev.local.$old"; done
  assert_eq "[$L] $f: git status is empty, so the tracked .gitignore is as it was" "" "$(git -C "$R" status --porcelain -uall)"
  assert_eq "[$L] $f: the block is in the exclude file of the clone" 1 "$(grep -c '^# >>> IDD third-party clone config (#192) >>>$' "$R/.git/info/exclude")"
  mkdir -p "$R/pkg/a"; (cd "$R/pkg/a" && TARGET=me/track "$sh" "$TMP/files.sh" && "$sh" "$TMP/$f.sh") > /dev/null 2>&1
  assert_eq "[$L] $f: below the top of the clone git lists it: the patterns count from the top" "?? pkg/a/.claude/.idd/local.json" "$(git -C "$R" status --porcelain -uall)"
done; done
R="$TMP/tracked"; git_fixture_init "$R"; mkdir -p "$R/.claude/.idd"; echo '{}' > "$R/.claude/.idd/local.json"
git -C "$R" add -A; git -C "$R" commit -qm x
(cd "$R" && TARGET=me/track bash "$TMP/files.sh" && bash "$TMP/excl-config.sh") > /dev/null 2>&1
assert_eq "a configuration file that the clone tracks is changed: the exclude file does not count for it" " M .claude/.idd/local.json" "$(git -C "$R" status --porcelain)"
assert_eq "both skills write the same block" "" "$(diff "$TMP/excl-config.sh" "$TMP/excl-issue.sh")"

echo "── what the documents say ──"
require "pr-flow.md: the default of idd-all gives way in someone else's clone" \
  awk '/^7\. Default/ { on = 1 } /^```/ { on = 0 } on && /#192/ { ok = 1 } END { exit ok ? 0 : 1 }' "$PLUGIN/references/pr-flow.md"
for d in "$PLUGIN/references/pr-flow.md" "$REPO/docs/commands.md"; do
  row=$(grep -E '^\| .*(#192).*\| `\(direct-commit, attended\)` \|' "$d")
  assert_grep "$(basename "$d"): the table has the row of someone else's clone" '`pr_policy` absent' "$row"
done
refute_output_grep "config-protocol.md: idd-all follows pr_policy, it does not enforce --pr" 'always enforces `--pr`' "$PLUGIN/references/config-protocol.md"
refute_output_grep "README.md: nor does it say so there" 'explicitly enforces `--pr`' "$PLUGIN/README.md"
# file | the start of the line | what it is about
while IFS='|' read -r d start what; do
  line=$(grep -F -- "$start" "$d")
  assert_grep "$(basename "$d"): $what names the exception of #192" "#192" "$line"
  case "$what" in "the path of a rest run"*)   # a rest run that could work needs write access, so only this is left of it
    require "$(basename "$d"): ...and only for a permission that was not read" grep -qE '(could not be read|讀不到你有沒有寫入權)[^#]*#192' <<< "$line" ;;
  esac
done <<LINES
$PLUGIN/README.md|\`idd-close\` adds a Step 1.5 **PR Gate Check**|the path of idd-all
$PLUGIN/CLAUDE.md|4. Config 缺省|the order of decisions
$PLUGIN/CLAUDE.md|\`scripts/rest-queue.py\` 把每張 open issue|the path of a rest run
$PLUGIN/references/usecase-routing.md|**11** |the unattended run
$PLUGIN/references/usecase-routing.md|**27** |the path of a rest run
$PLUGIN/references/usecase-routing.md|> - **bulk-solve = |the path of a rest run
$PLUGIN/references/parallel-orchestration.md|**Rest mode** (|the path of a rest run
$AL|整個 run 走同一條 path（#583）|the path of a rest run
$AL|整個 run 走同一條 path（預設 PR|the path of a rest run, in the usage
$AL|> - **attended 是依 path 推出來的**|which runs are attended
$REPO/docs/commands.md|**Rest mode (#478)**|the path of a rest run
LINES
for d in "$PLUGIN/references/pr-flow.md" "$REPO/docs/commands.md"; do
  refute_output_grep "$(basename "$d"): a permission that was not read does not say that a push fails" 'a branch could not be pushed' "$d"
done

print_summary third-party-clone
