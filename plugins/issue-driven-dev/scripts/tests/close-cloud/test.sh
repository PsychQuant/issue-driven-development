#!/usr/bin/env bash
# close-cloud — /idd-close in a Claude Code cloud session (#779, capability cloud-session-runtime).
#
#   layer   scripts/lib/cloud-gh.sh: the porcelain of the skill's blocks over REST; a form it does not know is not answered
#   prep    scripts/cloud-close-prep.sh: who attends, the repository, the packages, the history
#   run     the bash blocks of skills/idd-close/SKILL.md as written, in their order, in a shallow clone, against the
#           stand-in of the cloud-session suite, which answers REST and refuses porcelain, GraphQL and search
#   text    every block of the skill that calls porcelain sources the layer
#
# As in a real run, ${CLAUDE_PLUGIN_ROOT} is replaced in the text of a block and is NOT in its environment (#401).
# The walk through the blocks posts with a stand-in for gh-egress.sh, whose gates have their own suite; the cases about a
# hold use the real one, which needs the packages of requirements-egress.txt. No network.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-close/SKILL.md"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"; git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
export IDD_CLAUDE_JSON=/nonexistent PYTHONDONTWRITEBYTECODE=1 IDD_CLOUD_HOLD="$W/cloud-hold"
unset CLAUDE_PLUGIN_ROOT IDD_GH_BIN GH_TOKEN GH_REPO GH_HOST CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED
mkdir -p "$W/bin" "$W/gh"
export CLOUD_GH="$W/gh"
# the stand-in; GH_LOST=1 answers a PATCH with the unchanged issue, as a renamed repository does
cat > "$W/bin/gh" <<GH
#!/usr/bin/env bash
case " \$* " in *" PATCH "*) [ "\${GH_LOST:-0}" = 0 ] || { echo "PATCH-LOST \$*" >> "$W/gh/calls.log"; echo open; exit 0; } ;; esac
exec python3 "$HERE/../cloud-session/fake-gh.py" "\$@"
GH
chmod +x "$W/bin/gh"; export PATH="$W/bin:$PATH"
calls() { cat "$CLOUD_GH/calls.log" 2>/dev/null; }

# ── a repository: #7 fixed on a branch, squash-merged as pull request 9; the head commit is on no branch ────────────
O="$W/o/r.git"; S="$W/seed"; mkdir -p "$W/o"
git_fixture_init "$O" --bare -b main; git_fixture_init "$S" -b main
git -C "$O" config uploadpack.allowAnySHA1InWant true   # as GitHub serves the head of a pull request
seed() { git -C "$S" "$@"; }
seed remote add origin "$O"; echo base > "$S/f.txt"; seed add -A; seed commit -q -m base
seed checkout -q -b idd/7-x; mkdir "$S/tests"; echo t > "$S/tests/a_test.sh"; echo fix > "$S/fix.txt"; seed add -A; seed commit -q -m "fix: crash (#7)"
HEAD7="$(seed rev-parse HEAD)"; seed push -q origin HEAD:refs/pull/9/head
seed checkout -q main; seed merge -q --squash idd/7-x; seed commit -q -m "fix: crash (#7) (#9)"
echo later > "$S/later.txt"; seed add -A; seed commit -q -m "chore: later"; seed push -q origin main
clone() { rm -rf "$W/$1"; git clone -q --depth 1 "file://$O" "$W/$1"; }   # name → a new container's clone

state() { # <state of #7> <open pull request that names #7: yes|no>
  : > "$CLOUD_GH/calls.log"
  python3 -I - "$CLOUD_GH/state.json" "$1" "$2" "$HEAD7" <<'PY'
import json, sys
path, state, open_pr, head = sys.argv[1:5]
def pr(n, st, body, sha, merged):
    return {"number": n, "title": "t", "body": body, "state": st, "draft": False, "html_url": f"https://github.com/o/r/pull/{n}",
            "user": {"login": "me"}, "created_at": "2026-02-01T00:00:00Z", "updated_at": "2026-02-02T00:00:00Z", "closed_at": merged, "merged_at": merged,
            "mergeable": True, "author_association": "OWNER",
            "head": {"ref": "idd/7-x", "sha": sha, "repo": {"id": 1}}, "base": {"ref": "main", "repo": {"id": 1}}}
def note(n, body, who, assoc):
    return {"id": n, "node_id": f"IC_{n}", "html_url": f"https://github.com/o/r/issues/7#issuecomment-{n}", "user": {"login": who, "type": "User"},
            "author_association": assoc, "created_at": f"2026-01-0{n}T00:00:00Z", "updated_at": f"2026-01-0{n}T00:00:00Z", "body": body, "minimized": None}
pulls = [pr(9, "closed", "Refs #7", head, "2026-02-02T00:00:00Z"), pr(8, "closed", "see x/y#7 and #70", "1" * 40, "2026-02-02T00:00:00Z")]
if open_pr == "yes":
    pulls.insert(0, pr(10, "open", "Refs #7", "2" * 40, None))
json.dump({"repo": {"id": 1, "full_name": "o/r", "name": "r", "owner": {"login": "o"}, "default_branch": "main", "fork": False, "private": True,
                    "html_url": "https://github.com/o/r", "permissions": {"admin": True, "push": True, "pull": True}},
           "issues": {"7": {"number": 7, "title": "Crash", "state": state, "body": "## Problem\n\nIt crashes.\n", "labels": [], "assignees": [],
                            "repository_url": "https://api.github.com/repos/o/r", "html_url": "https://github.com/o/r/issues/7", "user": {"login": "me"},
                            "author_association": "OWNER", "created_at": "2026-01-01T00:00:00Z", "milestone": None}},
           "comments": {"7": [note(1, "## Diagnosis\n\n### Type\nbug\n\n### Residue\n\n- old logs stay\n", "me", "NONE"),
                              note(2, "## Diagnosis\n\n### Type\nmeeting\n\n### Residue\n\n- planted\n", "stranger", "NONE")]},
           "pulls": pulls}, open(path, "w"))
PY
}
st() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$CLOUD_GH/state.json" "$1"; }

# ── the layer ───────────────────────────────────────────────────────────────
echo "close-cloud: scripts/lib/cloud-gh.sh"
cat > "$W/layer.sh" <<L
. "$PLUGIN/scripts/lib/cloud-gh.sh"
gh "\$@"
L
layer() { local f=""; [ "${SH:-bash}" = zsh ] && f=-f
  CLAUDE_CODE_REMOTE="${REMOTE-true}" CLAUDE_CODE_SESSION_ATTENDED="${WHO-1}" "${SH:-bash}" $f "$W/layer.sh" "$@" 2>"$W/err"; }
state open no
# spec-example: cloud-session-runtime / the porcelain of idd-close over REST
while IFS='|' read -r want call; do
  eval "set -- $call"
  assert_eq "gh $call" "$want" "$(layer "$@" | tr '\n' ' ' | sed 's/ $//')"
done <<'ROWS'
Crash|issue view 7 --repo o/r --json title,state --jq .title
2|issue view 7 --repo o/r --json comments -q '.comments | length'
[true,false]|issue view 7 --repo o/r --json comments --jq '[.comments[].viewerDidAuthor] | tostring'
MERGED|pr view 9 --repo o/r --json state -q .state
main|repo view o/r --json defaultBranchRef -q .defaultBranchRef.name
[9,8]|pr list --repo o/r --state merged --limit 1000 --search 'in:body "#7"' --json number --jq '[.[].number] | tostring'
ROWS
assert_eq "… and none of these was refused" "" "$(calls | grep '^REJECT')"
while IFS= read -r call; do
  state open no; eval "set -- $call"; layer "$@" > "$W/o1"; RC=$?
  assert_eq "not answered by a guess: gh $call" "1 1" "$RC $(calls | grep -c '^REJECT')"
done <<'ROWS'
issue list --repo o/r
issue view 7 --repo o/r
issue view 7 --repo o/r --json title --web
issue close 7 --repo o/r --comment done
issue close 7 --repo o/r --reason duplicate
pr list --repo o/r --search 'in:title "#7"' --json number
pr list --repo o/r --search 'in:body "#7" author:x' --json number
pr view 9 --repo o/r --state merged --json state
ROWS
assert_eq "… and #7 is still open" open "$(st 'd["issues"]["7"]["state"]')"

# spec-example: cloud-session-runtime / close and reopen say what GitHub answered
state open no; layer issue close 7 --repo o/r; assert_eq "close: exit 0, closed as completed" "0 closed completed" "$? $(st 'd["issues"]["7"]["state"]+" "+d["issues"]["7"]["state_reason"]')"
layer issue reopen 7 --repo o/r; assert_eq "reopen: exit 0, open" "0 open reopened" "$? $(st 'd["issues"]["7"]["state"]+" "+d["issues"]["7"]["state_reason"]')"
layer issue close 7 --repo o/r --reason "not planned"; assert_eq "close as not planned" "0 not_planned" "$? $(st 'd["issues"]["7"]["state_reason"]')"
layer issue close 7 --repo o/r; assert_eq "an issue that is closed already keeps its reason" "0 not_planned" "$? $(st 'd["issues"]["7"]["state_reason"]')"
state open no; GH_LOST=1 layer issue close 7 --repo o/r; assert_eq "a PATCH that changed nothing exits 1" "1 open" "$? $(st 'd["issues"]["7"]["state"]')"
for ok in "#7 --repo o/r" "7 --repo github.com/o/r"; do
  # shellcheck disable=SC2086
  state open no; layer issue close $ok; assert_eq "close takes '$ok', as the reads do" "0 closed" "$? $(st 'd["issues"]["7"]["state"]')"
done
for verb in close reopen; do
  state open no; WHO="" layer issue $verb 7 --repo o/r; assert_eq "$verb: nobody attends, and not every condition holds → refused, no request" "1 0" "$? $(calls | grep -c PATCH)"
  printf 'kind=security\nreason=r1\n' > "$IDD_CLOUD_HOLD"; layer issue $verb 7 --repo o/r; assert_eq "$verb: a security hold → refused, no request" "1 0" "$? $(calls | grep -c PATCH)"; rm -f "$IDD_CLOUD_HOLD"
done
assert_eq "a null answer prints an empty line, as gh does" "[]" "[$(layer issue view 7 --repo o/r --json closedAt --jq .closedAt)]"
# zsh: the shell of Claude Code's Bash tool on macOS
require "zsh is installed (the layer is checked under it too)" command -v zsh
if command -v zsh >/dev/null 2>&1; then
  state open no; assert_eq "zsh: a read with --jq" Crash "$(SH=zsh layer issue view 7 --repo o/r --json title --jq .title)"
  assert_eq "zsh: the list of pull requests" 2 "$(SH=zsh layer pr list --repo o/r --state merged --search 'in:body "#7"' --json number --jq length)"
  SH=zsh layer issue list --repo o/r; assert_eq "zsh: an unknown form goes to gh" "1 1" "$? $(calls | grep -c '^REJECT')"
  SH=zsh layer issue close 7 --repo o/r; assert_eq "zsh: close" "0 closed" "$? $(st 'd["issues"]["7"]["state"]')"
fi
for bad in "7/comments --repo o/r" "7 --repo o/r/../x" "7" "7 --repo o"; do
  state open no
  # shellcheck disable=SC2086
  layer issue close $bad; assert_eq "close refuses '$bad' without a request" "1 0" "$? $(calls | grep -c PATCH)"
done
# spec-example: cloud-session-runtime / outside a cloud session gh is gh
for r in "" 1 TRUE; do state open no; REMOTE="$r" layer issue view 7 --repo o/r --json title > /dev/null
  assert_eq "CLAUDE_CODE_REMOTE='$r': the porcelain goes to gh as it is" 1 "$(calls | grep -c '^REJECT issue view 7 --repo o/r --json title$')"; done

# an alias `gh` (a password manager's wrapper) does not break the parse of a block, in the cloud or outside it
for r in "" true; do state open no
  assert_eq "CLAUDE_CODE_REMOTE='$r', gh is an alias: no syntax error" "" "$(cd "$W" && CLAUDE_CODE_REMOTE="$r" bash -c 'shopt -s expand_aliases; alias gh="env gh"
. "$0/scripts/lib/cloud-gh.sh"' "$PLUGIN" 2>&1)"; done

# ── the preparation ─────────────────────────────────────────────────────────
echo "close-cloud: scripts/cloud-close-prep.sh"
PREP="$PLUGIN/scripts/cloud-close-prep.sh"
# A PATH with one python3, a stand-in: --probe fails until pip has run; everything else is the real one.
REAL_PY="$(command -v python3)"; B="$W/onepy"; mkdir -p "$B" "$W/hostile"
for t in bash git jq grep sed tr cut tail head cat env dirname; do ln -s "$(command -v "$t")" "$B/$t"; done; ln -s "$W/bin/gh" "$B/gh"
cat > "$B/python3" <<PY
#!/bin/bash
case " \$* " in
  *" --probe "*) [ -e "$W/installed" ] || { echo "ModuleNotFoundError: markdown_it"; exit 1; }; exit 0 ;;
  *" -m pip "*) echo "\$PWD|\${PYTHONPATH:-}|\$*" >> "$W/pip.log"
                case "\${PIP_MODE:-ok}" in
                  ok) : > "$W/installed" ;;
                  managed) case "\$*" in *--break-system-packages*) : > "$W/installed" ;; *) echo "error: externally-managed-environment" >&2; exit 1 ;; esac ;;
                  *) echo "ERROR: no matching distribution" >&2; exit 1 ;;
                esac; exit 0 ;;
esac
exec "$REAL_PY" "\$@"
PY
chmod +x "$B/python3"
prep() { # <attended> <directory> [arguments] → OUT, RC
  local who="$1" dir="$2"; shift 2
  OUT="$(cd "$dir" && PATH="$B" PYTHONPATH="$W/hostile" CLAUDE_CODE_REMOTE="${REMOTE-true}" CLAUDE_CODE_SESSION_ATTENDED="$who" bash "$PREP" "$@" 2>&1)"; RC=$?; }

# spec-example: cloud-session-runtime / a cloud session is made ready for idd-close
state open no; clone c1; rm -f "$W/installed" "$W/pip.log"
prep 1 "$W/c1" --repo o/r
assert_eq "attended, packages missing, shallow: ready" 0 "$RC"
assert_grep "… it names the pinned packages it installs" "markdown-it-py==4.0.0" "$OUT"
assert_eq "… pip ran once, from /, without the caller's PYTHONPATH, with the pinned file" "/||-m pip install -q --disable-pip-version-check --only-binary :all: -r $PLUGIN/scripts/requirements-egress.txt" "$(cat "$W/pip.log")"
assert_eq "… and the clone has its whole history" "false 3" "$(git -C "$W/c1" rev-parse --is-shallow-repository) $(git -C "$W/c1" rev-list --count HEAD)"
prep 1 "$W/c1" --repo o/r; assert_eq "again: ready, silent, no second install" "0||1" "$RC|$OUT|$(grep -c . "$W/pip.log")"
rm -f "$W/installed"; PIP_MODE=managed prep 1 "$W/c1" --repo o/r; assert_eq "a Python marked as managed: installed for the user" "0 1" "$RC $(grep -c -- '--user --break-system-packages' "$W/pip.log")"
rm -f "$W/installed"; PIP_MODE=broken prep 1 "$W/c1" --repo o/r
assert_eq "the install fails: stopped" 1 "$RC"; assert_grep "… with the reason on the line idd-close reads" "Close stopped: Step 0 — the Markdown parser could not be installed" "$OUT"
: > "$W/installed"; clone c2; rm -f "$W/pip.log"
for who in "" 0 true; do prep "$who" "$W/c2" --repo o/r
  assert_true "attended='$who': stopped before anything" "[ $RC = 1 ] && [ ! -e '$W/pip.log' ]"; assert_grep "… and says that nobody attends (no --issue, so no condition can be read)" "Close stopped: Step 0 — nobody attends" "$OUT"; done
assert_eq "… the clone was left as it was" true "$(git -C "$W/c2" rev-parse --is-shallow-repository)"
prep 1 "$W/c2" --repo x/other; assert_eq "a repository that is not attached: stopped" 1 "$RC"; assert_grep "… with the hint to attach it" "attach the repository" "$OUT"
REMOTE="" prep "" "$W/c2" --repo o/r; assert_eq "not a cloud session: silent, exit 0, nothing fetched" "0||true" "$RC|$OUT|$(git -C "$W/c2" rev-parse --is-shallow-repository)"
prep 1 "$W/c2" --repo ""; assert_eq "no repository: stopped, on the line idd-close reads" "1 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^Close stopped: Step 0')"
hold() { printf 'kind=%s\nreason=r1\n' "$1" > "$IDD_CLOUD_HOLD"; }
hold security; prep 1 "$W/c2" --repo o/r; assert_eq "a security hold of this session: stopped" "1 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^Close stopped: Step 0.*security')"
hold show-first; prep 1 "$W/c2" --repo o/r; assert_eq "a show-first hold: goes on" 0 "$RC"; assert_grep "… and says that the summary is shown first" "shows every text before it is posted (r1)" "$OUT"; rm -f "$IDD_CLOUD_HOLD"
# a single-branch clone of a branch that was deleted after its merge: the refspec names nothing on origin
seed push -q origin main:refs/heads/work; rm -rf "$W/c5"; git clone -q --depth 1 --branch work "file://$O" "$W/c5"; seed push -q origin :work
prep 1 "$W/c5" history; assert_eq "a deleted branch does not keep the history away" "0 false" "$RC $(git -C "$W/c5" rev-parse --is-shallow-repository)"
clone c2; git -C "$W/c2" remote set-url origin "$W/nowhere"
prep 1 "$W/c2" history; assert_eq "history that cannot be fetched: exit 3" 3 "$RC"; assert_grep "… and it does not say that there is no commit" "is not known to be missing" "$OUT"
prep 1 "$W/c2" --repo o/r; assert_eq "… and the close goes on, with that warning" 0 "$RC"

# ── the skill's own blocks ──────────────────────────────────────────────────
echo "close-cloud: the blocks of the skill"
ROOT="$W/plugin"; mkdir -p "$ROOT/scripts"
for f in "$PLUGIN"/scripts/*; do case "${f##*/}" in gh-egress.sh) ;; *) ln -s "$f" "$ROOT/scripts/${f##*/}" ;; esac; done
cat > "$ROOT/scripts/gh-egress.sh" <<'P'
#!/usr/bin/env bash
# comment N --repo R --body B … → POST, the URL on stdout
[ "$1" = comment ] || exit 14
gh api "repos/$4/issues/$2/comments" -X POST -f "body=$6" --jq .html_url
P
block() { # <a line the block holds> → that fenced bash block
  PLUGIN_AS_TEXT="${EGRESS_ROOT:-$ROOT}" python3 -I - "$SKILL" "$1" <<'PY'
import os, re, sys
text = open(sys.argv[1], encoding="utf-8").read().replace("${CLAUDE_PLUGIN_ROOT}", os.environ["PLUGIN_AS_TEXT"])
hits = [b for b in re.findall(r"^```bash\n(.*?)^```", text, re.S | re.M) if sys.argv[2] in b]
if len(hits) != 1:
    sys.exit(f"{len(hits)} blocks hold {sys.argv[2]!r}")
print(hits[0])
PY
}
filled() { # <directory> <file>: the values whoever runs Step 4 puts into its placeholders
  sed -i.bak "s#^CLOSE_CHECK='<[^']*>'; CLOSE_DIR='<CWD>'#CLOSE_CHECK='${CHECK-asked}'; CLOSE_DIR='$1'#" "$2"; }
step() { # <directory> <a line of the block> [appended text] → OUT, RC
  block "$2" > "$W/step.sh" || { fail "one block holds '$2'" "see above"; return; }
  filled "$1" "$W/step.sh"; printf '%s\n' "${3:-}" >> "$W/step.sh"
  OUT="$(cd "$1" && CLAUDE_CODE_REMOTE="${REMOTE-true}" CLAUDE_CODE_SESSION_ATTENDED="${WHO-1}" NUMBER=7 GITHUB_REPO=o/r \
         SCRUB_LEVEL=light CLOSING_COMMENT="${SUMMARY-## Closing Summary}" bash "$W/step.sh" 2>&1)"; RC=$?; }
semantic() { # Step 1.6 from the history line to the end of the final-state part; what follows it is pseudo-code
  block '# >>> issue-commits' | awk '/^# 1.5 /{f=1} f{print} /^# <<< added-then-deleted$/{exit}' > "$W/sem.sh"
  OUT="$(cd "$1" && CLAUDE_CODE_REMOTE=true NUMBER=7 bash -c '. "$0"; echo "COMMITS=$(printf "%s\n" "$COMMIT_LOG" | grep -c .) TESTS=$TEST_FILES_KEPT"' "$W/sem.sh" 2>&1)"; }

# spec-example: cloud-session-runtime / idd-close from its first step to the closed issue in a cloud session
state open no; clone c3
: > "$W/installed"; PATH_WAS="$PATH"; PATH="$W/bin:$B:$PATH"   # the stand-in python3: the packages count as installed
step "$W/c3" 'CLOSE_TYPE=$(idd_diagnosis_type'
assert_eq "Step 0: goes on" 0 "$RC"; assert_grep "… the type is the one of the account that runs this, not of a stranger" "close type #7: TYPE=bug" "$OUT"
step "$W/c3" '--json state,title,body'; assert_grep "Step 1: the issue is read" '"state": "OPEN"' "$OUT"
step "$W/c3" 'the commits of #$NUMBER were not checked'; assert_grep "Step 1: the commit is found below the shallow tip" "fix: crash (#7) (#9)" "$OUT"
step "$W/c3" 'EW_JSON=$(bash' 'echo "OPEN=$OPEN_PRS"'; assert_eq "Step 1.5: no open pull request" "0 OPEN=[]" "$RC $(printf '%s\n' "$OUT" | grep '^OPEN=')"
step "$W/c3" '# >>> merge-completeness' 'echo "CANDS=$CANDIDATES"'
assert_grep "Step 1.55: the merged pull request that names #7, not the one that names x/y#7 and #70" "CANDS=#9 $HEAD7" "$OUT"
assert_true "… its head, on no branch of the clone, was fetched" "git -C '$W/c3' cat-file -e '$HEAD7'"
refute_grep "… and it was checked, not skipped" "note: Step 1.55" "$OUT"
step "$W/c3" 'spec-change.py" ic --comments'; assert_grep "Step 1.57: the spec archive gate answers" "spec archive gate: pass" "$OUT"
semantic "$W/c3"; assert_eq "Step 1.6: the commit and its test file are seen" "COMMITS=1 TESTS=tests/a_test.sh" "$OUT"
step "$W/c3" 'DIAG_PICK=$(gh issue view' 'echo "RESIDUE=$RESIDUE_CONTENT"'
assert_grep "Step 3.6: the residue of the trusted Diagnosis" "RESIDUE=- old logs stay" "$OUT"; assert_grep "… and the stranger's was passed over" "passed over 1 newer" "$OUT"
step "$W/c3" 'gh issue close $NUMBER'
assert_eq "Step 4: one closing summary, and the issue is closed" "0 1 closed" "$RC $(st 'sum(c["body"].startswith("## Closing Summary") for c in d["comments"]["7"])') $(st 'd["issues"]["7"]["state"]')"
printf '#!/usr/bin/env bash\necho "$*" >> "%s/route.log"\n' "$W" > "$W/bin/idd-route"; chmod +x "$W/bin/idd-route"
step "$W/c3" '# >>> routing-outcome'; assert_grep "Step 4.5: the outcome is read over REST" "--issue 7 --issue-repo o/r --outcome merged" "$(cat "$W/route.log" 2>/dev/null)"
step "$W/c3" 'NOT_GREEN=""; TOTAL=0'; assert_grep "Step 6.5, the CI gate: what cannot be read is not green" "not green: UNREADABLE commit" "$OUT"
step "$W/c3" 'patch_closing_comment_append() {'; assert_eq "Step 6.5, the detection: runs to its end" 0 "$RC"
assert_eq "no call of any block was refused" "" "$(calls | grep '^REJECT')"

state open yes; step "$W/c3" 'EW_JSON=$(bash' 'echo "OPEN=$OPEN_PRS"'
assert_grep "Step 1.5: an open pull request is seen, with whether it can be merged" '"headRefName":"idd/7-x","mergeable":"MERGEABLE"}]' "$OUT"
state open no; GH_LOST=1 step "$W/c3" 'gh issue close $NUMBER'
assert_eq "Step 4: the issue was not closed → the block fails" 1 "$RC"; assert_grep "… and says that the summary is posted already" "is still open" "$OUT"
state open no; WHO="" step "$W/c3" 'gh issue close $NUMBER'
assert_eq "Step 4 with nobody there: refused before the summary, not after it" "1 0 open" "$RC $(st 'sum(c["body"].startswith("## Closing") for c in d["comments"]["7"])') $(st 'd["issues"]["7"]["state"]')"
state open no; WHO="" step "$W/c3" 'CLOSE_TYPE=$(idd_diagnosis_type'
assert_eq "nobody attends, and not every condition holds: Step 0 stops" 1 "$RC"
assert_grep_re "… on the line idd-close reads, with the first one that does not hold" '^Close stopped: Step [0-9.]+ \(item [0-9]+\) — ' "$(printf '%s\n' "$OUT" | tail -n 1)"
assert_eq "… and no write was asked for" 0 "$(calls | grep -cE -- '-X (POST|PATCH)')"
for CHECK in asked; do
  state open yes; step "$W/c3" 'gh issue close $NUMBER'; assert_eq "Step 4: an open pull request refuses, also when a person said to go on" "1 0 open 1" "$RC $(calls | grep -cE -- '-X (POST|PATCH)') $(st 'd["issues"]["7"]["state"]') $(printf '%s\n' "$OUT" | grep -c '^Close stopped: Step 1.5 (item 6)')"; done; unset CHECK
for CHECK in '<own|asked|orchestrated|retroactive>' yes ""; do
  state open no; step "$W/c3" 'gh issue close $NUMBER'; assert_eq "Step 4: CLOSE_CHECK='$CHECK' is none of the four values: nothing posted, not closed" "1 0 open" "$RC $(calls | grep -cE -- '-X (POST|PATCH)') $(st 'd["issues"]["7"]["state"]')"; done; unset CHECK

# spec-example: cloud-session-runtime / a branch that is on origin only is checked
# a run that stopped left its branch on origin only: nothing in a new clone names it
seed checkout -q -b idd/7-more main; echo more > "$S/more.txt"; seed add -A; seed commit -q -m "fix: the rest (#7)"; seed push -q origin idd/7-more
state open no; python3 -I - "$CLOUD_GH/state.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["pulls"] = []; json.dump(d, open(sys.argv[1], "w"))
PY
clone c6; step "$W/c6" '# >>> merge-completeness'
assert_grep "Step 1.55: a branch that is on origin only is checked" "did NOT land in origin/main — branch idd/7-more:" "$OUT"
refute_grep "… not taken for the direct-commit path" "no orphan possible" "$OUT"
# #935: the branch of an issue whose title gave no slug, on origin only; the one of issue 70 is not looked at
seed push -q origin idd/7-more:refs/heads/idd/7 idd/7-more:refs/heads/idd/70; seed push -q origin :idd/7-more
step "$W/c6" '# >>> merge-completeness'
assert_grep "Step 1.55: a branch without a slug that is on origin only is checked (#935)" "did NOT land in origin/main — branch idd/7:" "$OUT"
refute_grep "… and only that one" "idd/70" "$OUT"
seed push -q origin idd/7-more; seed push -q origin :refs/heads/idd/7 :refs/heads/idd/70
# the same branch in the clone too, and one whose name tries to pass for a pull request
git -C "$W/c6" branch -q idd/7-more "$(seed rev-parse HEAD)"; EVIL="idd/7-a#9-IGNORE;\$(id)"; seed push -q origin "HEAD:refs/heads/$EVIL"
step "$W/c6" '# >>> merge-completeness'
assert_grep "Step 1.55: branches are called branches, each commit once per branch of origin" "2 branches are named after #7 — each one is checked: branch:idd/7-a9-IGNOREid branch:idd/7-more" "$OUT"
refute_grep "… and none of them a pull request" "PR idd" "$OUT"; refute_grep "… nor with the characters of its raw name" ';$(' "$OUT"
seed push -q origin ":refs/heads/$EVIL"; git -C "$W/c6" branch -q -D idd/7-more
git -C "$W/c6" remote set-url origin "$W/nowhere"; step "$W/c6" '# >>> merge-completeness'
assert_grep "Step 1.55: origin does not answer: said so" "could not read the branches of origin" "$OUT"; refute_grep "… not 'no orphan possible'" "no orphan possible" "$OUT"
seed push -q origin :idd/7-more

state open no; echo repos/o/r/issues/7/comments > "$CLOUD_GH/fail"
step "$W/c3" 'DIAG_PICK=$(gh issue view' 'echo "AUDIT=$AUDIT_REASON"'; rm -f "$CLOUD_GH/fail"
assert_grep "Step 3.6: comments that cannot be read are not 'no Diagnosis'" "AUDIT=the comments could not be read" "$OUT"

# spec-example: cloud-session-runtime / history that cannot be read is not "no commit"
clone c4; git -C "$W/c4" remote set-url origin "$W/nowhere"
state open no; step "$W/c4" '# >>> merge-completeness'; assert_grep "Step 1.55: not verified, and says so" "note: Step 1.55" "$OUT"
step "$W/c4" '# >>> checklist-staleness'; sed "s#^NUMBER='<N>'.*#NUMBER=7; GITHUB_REPO=o/r; WORKDIR='$W/c4'#" "$W/step.sh" > "$W/stale.sh"
assert_grep "the staleness hint: says that the history is not whole" "the history of this clone is not whole" "$(cd "$W/c4" && CLAUDE_CODE_REMOTE=true bash "$W/stale.sh" 2>&1)"
step "$W/c4" 'the commits of #$NUMBER were not checked'; assert_grep "Step 1: says that the commits were not checked" "were not checked" "$OUT"
semantic "$W/c4"; assert_grep "Step 1.6: not run, and says so" "semantic gate not run" "$OUT"; refute_grep "… it does not say that no commit was found" "no commits referencing" "$OUT"

# a clone that is whole but older than the merge: the commit is on origin only
rm -rf "$W/c7"; git clone -q "file://$O" "$W/c7"; git -C "$W/c7" reset -q --hard HEAD~2; git -C "$W/c7" update-ref -d refs/remotes/origin/main
refute "the commit of #7 is not below HEAD (positive control)" sh -c "git -C '$W/c7' log --format=%s | grep -q '#7'"
step "$W/c7" 'the commits of #$NUMBER were not checked'; assert_grep "Step 1: a commit merged after the clone was made is found" "fix: crash (#7) (#9)" "$OUT"
semantic "$W/c7"; assert_eq "Step 1.6: so are its files" "COMMITS=1 TESTS=tests/a_test.sh" "$OUT"
python3 -I - "$CLOUD_GH/state.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["pulls"] = []
d["comments"]["7"].append(dict(d["comments"]["7"][0], id=5, author_association="OWNER", created_at="2020-01-01T00:00:00Z", body="## Implementation Complete\n\n### Checklist\n\n- [x] a\n"))
json.dump(d, open(sys.argv[1], "w"))
PY
step "$W/c7" '# >>> checklist-staleness'; sed "s#^NUMBER='<N>'.*#NUMBER=7; GITHUB_REPO=o/r; WORKDIR='$W/c7'#" "$W/step.sh" > "$W/stale.sh"
assert_grep "the staleness hint: that commit is listed too" "fix: crash (#7) (#9)" "$(cd "$W/c7" && CLAUDE_CODE_REMOTE=true bash "$W/stale.sh" 2>&1)"
# a path named HEAD makes `git log … HEAD` ambiguous without --
mkdir "$W/c7/HEAD"; step "$W/c7" 'the commits of #$NUMBER were not checked'; assert_grep "a folder named HEAD: Step 1 still finds the commit" "fix: crash (#7) (#9)" "$OUT"
semantic "$W/c7"; assert_eq "… and Step 1.6 its files" "COMMITS=1 TESTS=tests/a_test.sh" "$OUT"; rmdir "$W/c7/HEAD"
git -C "$W/c7" remote set-url origin "$W/nowhere"; semantic "$W/c7"; assert_grep "Step 1.6: origin does not answer → not taken for 'no commit'" "origin did not answer" "$OUT"

# more merged pull requests than the limit: the list ends before the issue was created, so nothing about it was cut off
CUTB="$W/cut.sh"; printf '. "%s/scripts/lib/cloud-gh.sh"\nidd_cloud_list_reaches "$1" 2026-01-01T00:00:00Z; echo $?\n' "$PLUGIN" > "$CUTB"
assert_eq "a full list that reaches back before the issue is whole for it; a newer or an empty one is not; never outside the cloud" "0 1 1 1" "$(
  for a in '[{"createdAt":"2026-02-01T00:00:00Z"},{"createdAt":"2025-12-31T00:00:00Z"}]' '[{"createdAt":"2026-02-01T00:00:00Z"}]' '[]'; do CLAUDE_CODE_REMOTE=true bash "$CUTB" "$a"; done | tr '\n' ' '
  bash "$CUTB" '[{"createdAt":"2025-12-31T00:00:00Z"}]')"

# spec-example: cloud-session-runtime / a text the person saw is the text that is sent
echo "close-cloud: a session that shows its texts first (the real gh-egress.sh)"
PATH="$PATH_WAS"
EGRESS_ROOT="$PLUGIN"; hold show-first; state open no
step "$W/c3" 'gh issue close $NUMBER'; assert_eq "Step 4: not posted, not closed" "1 0 open" "$RC $(st 'sum(c["body"].startswith("## Closing") for c in d["comments"]["7"])') $(st 'd["issues"]["7"]["state"]')"
SUM="$(printf '%s\n' "$OUT" | sed -n 's/.*send exactly this text again with --shown \([0-9a-f]\{64\}\)$/\1/p')"; assert_true "… and prints the digest of that text" "[ -n '$SUM' ]"
shown() { block 'gh issue close $NUMBER' | sed "s/^CLOSING_SHOWN=\"\"\$/CLOSING_SHOWN=$SUM/" > "$W/shown.sh"; filled "$W/c3" "$W/shown.sh"
  OUT="$(cd "$W/c3" && CLAUDE_CODE_REMOTE=true CLAUDE_CODE_SESSION_ATTENDED=1 NUMBER=7 GITHUB_REPO=o/r SCRUB_LEVEL=light CLOSING_COMMENT="$1" bash "$W/shown.sh" 2>&1)"; RC=$?; }
shown $'## Closing Summary\nand a line nobody saw'; assert_eq "another text with that digest is refused" "1 open" "$RC $(st 'd["issues"]["7"]["state"]')"
shown "## Closing Summary"; assert_eq "the text the person saw is posted, and the issue is closed" "0 closed" "$RC $(st 'd["issues"]["7"]["state"]')"
awk '/^patch_closing_comment_append\(\) \{$/{f=1} f{print} f && /^}$/{exit}' "$SKILL" | sed "s#\${CLAUDE_PLUGIN_ROOT}#$PLUGIN#g" > "$W/patch.sh"
CID="$(st 'd["comments"]["7"][-1]["id"]')"
patch() { printf '%s\n' "patch_closing_comment_append \"\$1\"" | cat "$W/patch.sh" - > "$W/patch2.sh"
  OUT="$(CLAUDE_CODE_REMOTE=true CLAUDE_CODE_SESSION_ATTENDED=1 GITHUB_REPO=o/r SCRUB_LEVEL=light CLOSING_COMMENT_ID="$CID" bash "$W/patch2.sh" "$1" 2>&1)"; }
patch $'\n\n### Distribution Sync\n\nrun x'
assert_grep "Step 6.5: refused, and says what to send after the person agreed" "show the person the whole text and, after they agree" "$OUT"
SUM="$(printf '%s\n' "$OUT" | sed -n 's/.*send exactly this text again with --shown \([0-9a-f]\{64\}\)$/\1/p')"
CMD="$(printf '%s\n' "$OUT" | sed -n 's/.*send exactly that file: gh-egress.sh //p' | sed "s/THAT_VALUE/$SUM/")"
( eval "set -- $CMD"; CLAUDE_CODE_REMOTE=true CLAUDE_CODE_SESSION_ATTENDED=1 bash "$PLUGIN/scripts/gh-egress.sh" "$@" >/dev/null 2>&1 )
assert_eq "… that command puts the block into the summary" "True" "$(st '"### Distribution Sync" in d["comments"]["7"][-1]["body"]')"
rm -f "$IDD_CLOUD_HOLD"; EGRESS_ROOT=""

# spec-example: cloud-session-runtime / an issue whose conditions hold is closed without a person
echo "close-cloud: nobody attends, and all twelve conditions hold"
( export IDD_CLOSE_STAGE_TEST=1 WHO="" CHECK=own PATH="$W/own/bin:$PATH_WAS" CLOUD_GH="$W/own/gh"; RUNS="$W"
  W="$W/own"; mkdir -p "$W/bin" "$W/gh"; : > "$W/results"; say() { printf '%s|%s|%s\n' "$1" "$2" "$3" >> "$W/results"; }
  . "$PLUGIN/scripts/tests/close-conditions/fixture.sh"; cond_repo >/dev/null 2>&1; ln -s "$RUNS/plugin" "$W/plugin"
  closed() { st '"%s %s" % (sum(c["body"].startswith("## Closing Summary") for c in d["comments"]["7"]), d["issues"]["7"]["state"])'; }
  cond_state; step "$W/clone" 'CLOSE_TYPE=$(idd_diagnosis_type'; say "Step 0 goes on" 0 "$RC"
  step "$W/clone" 'gh issue close $NUMBER'; say "Step 4 posts one summary and closes" "0 1 closed" "$RC $(closed)"
  cond_state 'comments.append(note("still crashes", "user1", "NONE", "2026-02-03T00:00:00Z"))'
  for CHECK in own asked orchestrated; do step "$W/clone" 'gh issue close $NUMBER'
    say "a condition that stopped holding: CLOSE_CHECK=$CHECK posts nothing and closes nothing" "1 0 open" "$RC $(closed)"; done
  say "… and names it" 1 "$(printf '%s\n' "$OUT" | grep -c '^Close stopped: Step 0.7 (item 11) — user1 commented')"
  cond_state; say "a bare close in another shell is checked too" "0 closed" "$(cd "$W/clone" && CLAUDE_CODE_REMOTE=true bash "$RUNS/layer.sh" issue close 7 --repo o/r > /dev/null 2>&1; echo "$?") $(st 'd["issues"]["7"]["state"]')"
  cond_state; printf 'kind=security\nreason=r1\n' > "$IDD_CLOUD_HOLD"; step "$W/clone" 'gh issue close $NUMBER'; say "a security hold: nothing" "1 0 open" "$RC $(closed)"; rm -f "$IDD_CLOUD_HOLD"
)
assert_eq "all eight checks ran" 8 "$(grep -c . "$W/own/results" 2>/dev/null)"
while IFS='|' read -r what want got; do assert_eq "nobody attends: $what" "$want" "$got"; done < "$W/own/results"

# the same blocks in a local session: gh stays gh
echo "close-cloud: the blocks outside a cloud session"
cat > "$W/bin/local-gh" <<'L'
#!/usr/bin/env bash
echo "LOCAL $*" >> "$CLOUD_GH/calls.log"
case "$1 $2" in "issue view") echo '{"state":"OPEN"}' ;; esac
L
chmod +x "$W/bin/local-gh"; mkdir -p "$W/lbin"; cp "$W/bin/local-gh" "$W/lbin/gh"
for s in '--json state,title,body' 'gh issue close $NUMBER'; do
  state open no
  # the poster of this walk calls gh api: here it only prints an address
  [ "$s" = '--json state,title,body' ] || printf '#!/usr/bin/env bash\necho https://github.com/o/r/issues/7#issuecomment-5\n' > "$ROOT/scripts/gh-egress.sh"
  PATH="$W/lbin:$PATH_WAS" REMOTE="" CHECK=orchestrated step "$W/c3" "$s"
  assert_eq "local, no CLAUDE_PLUGIN_ROOT in the environment: the block with '$s' runs, and calls gh itself" "0 1" "$RC $(calls | grep -cE '^LOCAL issue (view|close) 7 --repo o/r')"
done

# ── what the review of the last fixes found ─────────────────────────────────
echo "close-cloud: two histories, the git proxy, a cd that prints"
git_fixture_init "$W/two" -b main; t() { GIT_COMMITTER_DATE="$1" git -C "$W/two" commit -q --allow-empty --date "$1" -m "$2"; }
t 2026-01-01T00:00:00Z base; git -C "$W/two" branch origin-side
echo a > "$W/two/f"; git -C "$W/two" add f; t 2026-01-02T00:00:00Z "add f #7"; t 2026-01-09T00:00:00Z "later, local only"
git -C "$W/two" checkout -q origin-side; echo a > "$W/two/f"; git -C "$W/two" add f; t 2026-01-03T00:00:00Z "squash #7"
git -C "$W/two" rm -q f; echo t > "$W/two/new_test.sh"; git -C "$W/two" add new_test.sh; t 2026-01-04T00:00:00Z "drop f #7"
TIP2="$(git -C "$W/two" rev-parse HEAD)"; git -C "$W/two" checkout -q main
OUT="$(python3 -I "$PLUGIN/scripts/close-final-state.py" --grep '#7' --cwd "$W/two" --also "$TIP2" | cut -f2)"
assert_eq "a file deleted on origin is reported although HEAD has a newer commit" f "$OUT"
assert_eq "--at reads only that history" new_test.sh "$(git -C "$W/two" checkout -q origin-side; git -C "$W/two" rm -q new_test.sh; git -C "$W/two" commit -q -m "drop the test #7"
  python3 -I "$PLUGIN/scripts/close-final-state.py" --grep '#7' --cwd "$W/two" --at "$(git -C "$W/two" rev-parse HEAD)" | cut -f2 | grep new_; python3 -I "$PLUGIN/scripts/close-final-state.py" --grep '#7' --cwd "$W/two" --at "$TIP2" | cut -f2 | grep new_)"
git -C "$W/two" checkout -q main
git -C "$W/two" remote add origin http://local_proxy@127.0.0.1:41234/git/o/r
OUT="$(CLAUDE_CODE_REMOTE=true python3 -I "$PLUGIN/scripts/origin-repo.py" --cwd "$W/two" --repo o/r) $(CLAUDE_CODE_REMOTE=true python3 -I "$PLUGIN/scripts/origin-repo.py" --cwd "$W/two" --repo o/tracker)"
assert_eq "the git proxy of a cloud session reads as github.com" "same other github.com/o/r" "$OUT"
assert_eq "… and outside one as before" unknown "$(env -u CLAUDE_CODE_REMOTE python3 -I "$PLUGIN/scripts/origin-repo.py" --cwd "$W/two" --repo o/r)"
OUT="$(LAYER="$PLUGIN/scripts/lib/cloud-gh.sh" bash -c 'cd() { builtin cd "$@" && ls; }; . "$LAYER" && idd_is_cloud_session; echo "rc=$?"' 2>&1)"
assert_eq "a cd that prints does not keep the layer from loading" "rc=1" "$OUT"
# the list of test files that were only run is also read at origin's tip
sed -n '/^TEST_FILES_UNCHANGED=/p' "$SKILL" > "$W/unchanged.sh"
OUT="$(cd "$W/two" && CLOUD_TIP="$TIP2" TEST_FILE_RE='_test[.]sh$' CHANGED_FILES=f bash -c '. "$0"; printf %s "$TEST_FILES_UNCHANGED"' "$W/unchanged.sh")"
assert_eq "a test file that only origin has yet counts as there" new_test.sh "$OUT"

# ── text ────────────────────────────────────────────────────────────────────
echo "close-cloud: the text"
BARE="$(python3 -I - "$SKILL" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
for b in re.findall(r"^```bash\n(.*?)^```", text, re.S | re.M):
    lines = [re.sub(r"(^|\s)#.*$", "", x) for x in b.split("\n")]
    used = [x for x in lines if re.search(r"(^|[^A-Za-z0-9_`'\"-])gh (issue|pr|repo) [a-z]", x) and not re.match(r"\s*(echo|printf)\b", x)]
    if used and "/scripts/lib/cloud-gh.sh" not in b:
        print(used[0].strip()[:100])
PY
)"
assert_eq "every block that calls porcelain sources the layer" "" "$BARE"
assert_output_grep "the note has the closed list of what differs" '封閉列舉，不得依性質相似類推' "$SKILL"
assert_true "idd-all no longer sends the close to a local session" "! grep -rnE '/idd-close[^.]{0,20} from a local session' '$PLUGIN/skills/idd-all/SKILL.md' '$PLUGIN/scripts/lib/cloudsession.py' '$PLUGIN/README.md'"
print_summary "close-cloud (#779)"
