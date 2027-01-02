#!/usr/bin/env bash
# Test: what the newest verify report says still holds for a run that stopped before verify (#882, verify round 1).
#
# Phase 5 of skills/idd-all/SKILL.md is run here as the skill has it, from its first line to the line about verify in the
# text of the pull request: with a real clone and origin, the record that the real `close-stage.py init` wrote, and GitHub
# replaced by the fake of the close-stage suite. The reports are the pages GitHub rendered for the verify-gate suite.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
SKILL="${PHASE5_SKILL:-$PLUGIN/skills/idd-all/SKILL.md}"   # override only to check the test against another text
W=$(git_fixture_mktemp) || exit 1
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
export FAKE_GH_DIR="$W/gh" FAKE_REMOTE="$W/o/r.git" CLAUDE_PLUGIN_ROOT="$PLUGIN" IDD_FIXTURES="$HERE/../verify-gate/fixtures"
C="$W/clone"; STATE="$C/.claude/.idd/state/idd-all-run-7.json"
mkdir -p "$W/bin" "$W/o" "$W/gh"
cat > "$W/bin/gh" <<GH
#!/usr/bin/env bash
# two answers the fake of the close-stage suite does not have; <name>.rc makes that read fail
case "\$1 \${2:-}" in
  "api repos/o/r") echo main; exit 0 ;;
  "api repos/o/r/pulls?"*) [ ! -f "\$FAKE_GH_DIR/pulls.rc" ] || { echo "gh: Server Error (HTTP 502)" >&2; exit 1; }
    printf '%s\n' "\$2" >> "\$FAKE_GH_DIR/pulls.log"; cat "\$FAKE_GH_DIR/pulls.json" 2> /dev/null || echo '[]'; exit 0 ;;
  "api repos/o/r/issues/7/comments") [ ! -f "\$FAKE_GH_DIR/comments.rc" ] || { echo "gh: Server Error (HTTP 502)" >&2; exit 1; } ;;
esac
exec python3 "$HERE/../close-stage/fake-gh.py" "\$@"
GH
chmod +x "$W/bin/gh"; export PATH="$W/bin:$PATH"
git_fixture_init "$W/o/r.git" -b main --bare; git_fixture_init "$C" -b main; git -C "$C" remote add origin "$W/o/r.git"
echo base > "$C/f"; git -C "$C" add f; git -C "$C" commit -q -m base; git -C "$C" push -q origin main 2> /dev/null
git -C "$C" checkout -q -b idd/7-x; echo work >> "$C/f"; git -C "$C" commit -q -am "feat: work (#7)"
printf '#!/bin/sh\necho %s >&2; exit 1\n' "'error: HTTP 429: {\"type\":\"usage_limit_reached\",\"resets_in_seconds\":60}'" > "$W/used-up"; chmod +x "$W/used-up"
init() { # --on-quota → the record of this run, by the real init with a used-up quota
  python3 "$PLUGIN/scripts/close-stage.py" init --cwd "$C" --repo o/r --issue 7 --path PR --requested-path PR --interaction unattended --branch idd/7-x \
    --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none --codex-call "$W/used-up" --on-quota "$1" > /dev/null; }

comments() { # one argument each, in the order of time: <page of the verify-gate suite>[,who=LOGIN][,assoc=A][,title=T][,edited][,buried] → the comments of #7
  python3 - "$W/gh/comments.json" "$@" <<'PY'
import json, os, sys
out = [{"id": 1, "node_id": "I1", "html_url": "u1", "user": {"login": "me", "type": "User"}, "author_association": "OWNER",
        "created_at": "2026-12-01T00:00:00Z", "updated_at": "2026-12-01T00:00:00Z", "body_html": "<h2>Diagnosis</h2>",
        "body": "## Diagnosis\n\n### Type\nbug\n\n### Complexity\n\nSimple\n"}]
for i, spec in enumerate(sys.argv[2:], 2):
    page, *more = spec.split(",")
    opt = dict(x.partition("=")[::2] for x in more)
    at = f"2026-12-{i:02d}T00:00:00Z"
    title = opt.get("title", "Verify: #7").replace("~", " ")
    out.append({"id": i, "node_id": f"I{i}", "html_url": f"https://example.test/c{i}", "user": {"login": opt.get("who", "me"), "type": "User"},
                "author_association": opt.get("assoc", "OWNER"), "created_at": at, "updated_at": "2026-12-30T00:00:00Z" if "edited" in opt else at,
                "body": ("text in front\n\n" if "buried" in opt else "") + f"## {title}\n\nthe report\n",
                "body_html": open(os.path.join(os.environ["IDD_FIXTURES"], page + ".html"), encoding="utf-8").read()})
json.dump(out, open(sys.argv[1], "w"))
PY
}
open_pr() { # body (none: no open pull request) → what GitHub lists for the branch
  if [ $# = 0 ]; then rm -f "$W/gh/pulls.json"; return; fi
  jq -n --arg b "$1" '[{number: 9, body: $b, html_url: "https://example.test/p9", user: {login: "me"}, head: {ref: "idd/7-x", repo: {id: 1}}, base: {repo: {id: 1}}}]' > "$W/gh/pulls.json"; }
# Phase 5 from its first line to the end of the part `no-verify-line`, then what it found out
awk '/^### Phase 5: Push/{f=1} f && !g && /^```bash$/{g=1; next} g{print} g && /^  # <<< no-verify-line$/{exit}' "$SKILL" > "$W/p5.sh"
printf '  printf "TEXT: %%s\\n" "$VERIFY_LINE"\nfi\n' >> "$W/p5.sh"
assert_true "Phase 5 is in the skill, with its push and its line about verify" "grep -q 'push --no-follow-tags' '$W/p5.sh' && grep -q 'VERIFY_LINE=' '$W/p5.sh'"
phase5() { # [the answer about a security vulnerability, filled in as the skill has the model do] → OUT, RC; origin has no branch before
  git -C "$W/o/r.git" update-ref -d refs/heads/idd/7-x 2> /dev/null; rm -f "$W/gh/calls.log"
  sed "s/^  SECURITY_LEFT=''/  SECURITY_LEFT='${1:-}'/" "$W/p5.sh" > "$W/filled.sh"
  OUT=$(N=7 CWD="$C" GITHUB_REPO=o/r PATH_AXIS=PR BRANCH=idd/7-x ${SH:-bash} "$W/filled.sh" 2>&1); RC=$?
  if git -C "$W/o/r.git" rev-parse -q --verify refs/heads/idd/7-x > /dev/null; then PUSHED=pushed; else PUSHED="not pushed"; fi
  case "${OUT##*TEXT: }" in
    "$OUT") WHO=- ;;
    "Verify gate: not run. **These commits are not verified**"*"a later /idd-all rest run may verify them"*) WHO=rest ;;
    "Verify gate: not run. **These commits are not verified**"*"will not merge this PR; a person decides"*) WHO=person ;;
    *) WHO="the text of the gate" ;;
  esac; }

init stop-before-verify; open_pr
# spectra-scenario: idd-pr-hitl-modes / An earlier verify found a security vulnerability / what Phase 5 pushes
pushes() { # the rows on stdin
  while IFS='|' read -r what reports answer want who; do
    # shellcheck disable=SC2086
    comments $reports; phase5 "$answer"
    assert_eq "${SH:-bash}: $what: $want" "$want $who" "$PUSHED $WHO"
    [ "$want" = pushed ] || assert_eq "… and the block stops" 1 "$RC"
  done; }
pushes <<'ROWS'
no verify report on the issue|||pushed|rest
a clean report|clean-empty||pushed|rest
a report with Follow-up rows only|followup-only||pushed|rest
a Blocking row that is a security vulnerability|blocking|yes|not pushed|-
an In-scope fix row that is one|inscope-medium|yes|not pushed|-
a LOW In-scope fix row that is one, in a report the gate calls clean|inscope-low|yes|not pushed|-
a Needs decision row that is one|needs-decision|yes|not pushed|-
a Blocking row that is none|blocking|no|pushed|rest
a Blocking row, and nobody looked at it|blocking||not pushed|-
a LOW In-scope fix row, and nobody looked at it|inscope-low||not pushed|-
another word for an answer|blocking|maybe|not pushed|-
the newest report was edited|blocking,edited|no|not pushed|-
the newest report has text in front of its heading|clean-empty blocking,buried|no|not pushed|-
the newest one is a pointer to the report on a pull request|clean-empty clean-empty,title=Verify~(via~PR~#9)|no|not pushed|-
the newest report has no verdict|clean-empty no-verdict|no|not pushed|-
an older report has the row, the newest is clean|blocking clean-empty||pushed|rest
the row is in the report of another writer|clean-empty blocking,who=bob,assoc=MEMBER|yes|not pushed|-
a report by somebody who cannot write here|clean-empty blocking,who=eve,assoc=NONE||pushed|rest
this account without write access, in a fork workflow|blocking,assoc=NONE|yes|not pushed|-
ROWS
if command -v zsh > /dev/null; then SH="zsh -f"; pushes <<'ROWS'; SH=bash; fi
a clean report|clean-empty||pushed|rest
a Blocking row that is a security vulnerability|blocking|yes|not pushed|-
a Blocking row, and nobody looked at it|blocking||not pushed|-
ROWS
comments blocking; phase5
assert_grep "nobody looked: the line names the report" "https://example.test/c2" "$OUT"
assert_grep "… and what to fill in" "SECURITY_LEFT" "$OUT"
phase5 yes; assert_grep "a security vulnerability: the line says why nothing left the clone" "security vulnerability" "$OUT"
assert_grep "… and that nothing was pushed" "nothing was pushed and no PR opened" "$OUT"
TOKEN=x phase5 yes; assert_eq "an issue of a rest run stops there as well, before its push" "1 -" "$RC $WHO"
comments clean-empty; echo '{"data":{"node":{"isMinimized":true}}}' > "$W/gh/minimized.json"; phase5 no
assert_eq "the newest report is hidden: not pushed" "not pushed 1" "$PUSHED $RC"; rm "$W/gh/minimized.json"
: > "$W/gh/pulls.rc"; phase5; assert_eq "the open pull requests cannot be read: not pushed" "not pushed 1" "$PUSHED $RC"; rm "$W/gh/pulls.rc"
echo 'not JSON' > "$W/gh/perm-bob.json"; comments clean-empty,who=bob,assoc=MEMBER; phase5
assert_eq "whether the author may write cannot be read: not pushed" "not pushed 1" "$PUSHED $RC"; rm "$W/gh/perm-bob.json"
python3 "$PLUGIN/scripts/earlier-verify.py" --repo o/r --issue 7 --branch idd/7-x > "$W/out" 2> /dev/null; assert_exit "the script alone: a clean report" 0 $?
: > "$W/gh/comments.rc"; OUT=$(python3 "$PLUGIN/scripts/earlier-verify.py" --repo o/r --issue 7 --branch idd/7-x 2>&1); assert_exit "… the comments cannot be read" 3 $?; rm "$W/gh/comments.rc"
assert_grep "… and it says so" "could not read the comments of #7" "$OUT"

# spectra-scenario: idd-pr-hitl-modes / An earlier verify found a security vulnerability / who merges the pull request
DECIDES="Refs #7

Verify gate: not_clean (see the latest verify report on issue #7). /idd-all will not merge this PR; a person decides."
MAY="Refs #7

Verify gate: not run. This run did not merge this PR; a later /idd-all rest run may verify them on this branch and merge it."
while IFS='|' read -r what reports text answer who; do
  # shellcheck disable=SC2086
  comments $reports; case "$text" in decides) open_pr "$DECIDES" ;; may) open_pr "$MAY" ;; own) open_pr "Refs #7" ;; *) open_pr ;; esac
  phase5 "$answer"; assert_eq "$what: $who" "pushed $who" "$PUSHED $WHO"
done <<'ROWS'
no report, no pull request||||rest
a clean report, and a text that lets a rest run go on|clean-empty|may||rest
a text that says nothing of it|clean-empty|own||rest
a Needs decision row|needs-decision||no|person
a Needs decision row, and a text that lets a rest run go on|needs-decision|may|no|person
a Rejected row|rejected|may||person
a text that says that a person decides|clean-empty|decides||person
ROWS
open_pr

# the record of the run cannot be read: whether it has a stop mode is not known (row 6 of the same round)
comments clean-empty; cp "$STATE" "$W/keep.json"
while IFS='|' read -r what edit who; do
  jq "$edit" "$W/keep.json" > "$STATE"; phase5; assert_eq "$what: $who" "$who" "$WHO"
done <<'ROWS'
no stop mode|.|rest
a stop mode|.verify_stop = "early"|person
a stop mode nobody knows|.verify_stop = "earlyy"|person
no such field|del(.verify_stop)|person
ROWS
cp "$W/keep.json" "$STATE"

# a run that verifies asks nothing here: its own round decides, as before
init continue; comments blocking; rm -f "$W/gh/pulls.log"; phase5
assert_eq "set to continue: an earlier report holds nothing back" "pushed the text of the gate" "$PUSHED $WHO"
assert_file_absent "… and no open pull request is read for it" "$W/gh/pulls.log"

print_summary earlier-verify
