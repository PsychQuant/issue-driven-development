#!/usr/bin/env bash
# diagnosis-resume — /idd-all #N goes on from a Diagnosis that still holds, and diagnoses again on any doubt (#350).
# The blocks of idd-diagnose, idd-update and idd-all are cut out of their SKILL.md and run against a stub GitHub: one issue
# body, its comments, and gh-egress writes that land in them. scripts/diagnosis-resume.py reads what they left.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
W="$(mktemp -d "${TMPDIR:-/tmp}/idd-diagnosis-resume-XXXXXX")" || exit 1
trap 'rm -rf "$W"' EXIT
python3 -c 'import markdown_it' 2>/dev/null || { echo "✗ markdown-it-py missing (scripts/requirements-egress.txt)" >&2; exit 1; }
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED
ALL="$PLUGIN/skills/idd-all/SKILL.md"; DIAG="$PLUGIN/skills/idd-diagnose/SKILL.md"; UPD="$PLUGIN/skills/idd-update/SKILL.md"
HELPER="$PLUGIN/scripts/diagnosis-resume.py"

# ── the stub GitHub: $S/body, $S/comments.json (REST shape), $S/issue.json (the other fields of the issue), $S/events.json,
#    $S/commits (how many since the Diagnosis), $S/fail (one path that answers 502 per line) ──
S="$W/state"; BIN="$W/bin"; ROOT="$W/root"; WORK="$W/clone"; mkdir -p "$S" "$BIN" "$ROOT/scripts" "$WORK" "$W/home"
export S HOME="$W/home" REAL_NET="$PLUGIN/scripts/gh-egress.sh"
cat > "$BIN/gh" <<'STUB'
#!/usr/bin/env bash
[ "$1" = api ] || { echo "unexpected gh $*" >&2; exit 1; }
path="$2"; shift 2; jqe=""
while [ $# -gt 0 ]; do case "$1" in --jq) jqe="$2"; shift 2 ;; *) shift ;; esac; done
printf '%s\n' "$path" >> "$S/calls"
if grep -qxF -- "$path" "$S/fail" 2>/dev/null; then echo '{"message":"Server Error"}'; echo "gh: HTTP 502" >&2; exit 1; fi
case "$path" in
  repos/o/r) printf '{"full_name":"o/r","permissions":{"push":%s,"pull":true}}' "$(cat "$S/push")" ;;
  user) echo '{"login":"me"}' ;;
  repos/o/r/issues/7) jq -Rs --slurpfile f "$S/issue.json" '{number: 7, title: "t", body: .} + $f[0]' < "$S/body" ;;
  repos/o/r/issues/7/comments|repos/o/r/issues/7/comments\?per_page=100\&page=1) cat "$S/comments.json" ;;
  repos/o/r/issues/7/events) cat "$S/events.json" ;;
  repos/o/r/commits\?since=*) jq -n --argjson n "$(cat "$S/commits")" '[range($n) | {sha: "\(.)"}]' ;;
  repos/o/r/issues/comments/*) jq --argjson id "${path##*/}" '.[] | select(.id == $id)' "$S/comments.json" ;;
  *) echo "unexpected path $path" >&2; exit 1 ;;
esac > "$S/answer" || exit 1
if [ -n "$jqe" ]; then jq -r "$jqe" "$S/answer"; else cat "$S/answer"; fi
STUB
chmod +x "$BIN/gh"
for f in "$PLUGIN/scripts/"*; do case "${f##*/}" in gh-egress.sh|process-attachments.sh|tests) ;; *) ln -s "$f" "$ROOT/scripts/${f##*/}" ;; esac; done
cat > "$ROOT/scripts/gh-egress.sh" <<'STUB'
#!/usr/bin/env bash
verb="$1" target="$2"; shift 2; [ ! -e "$S/refuse" ] || { echo "gh-egress: refused" >&2; exit 17; }
# with $S/net the real checks of the script run first, on what the block passes (all but --repo and its value)
if [ -e "$S/net" ] && [ "$verb" = edit-comment ]; then [ "$1" = --repo ] || exit 2; bash "$REAL_NET" check "${@:3}" || exit; fi
while [ $# -gt 0 ]; do case "$1" in --body) printf '%s' "$2" > "$S/new"; shift 2 ;; --body-file) cp "$2" "$S/new"; shift 2 ;; *) shift ;; esac; done
case "$verb" in
  edit) cp "$S/new" "$S/body" ;;
  edit-comment) jq --argjson id "$target" --arg b "$(cat "$S/new")" 'map(if .id == $id then .body = $b else . end)' "$S/comments.json" > "$S/c2" && mv "$S/c2" "$S/comments.json" ;;
  *) echo "unexpected $verb" >&2; exit 1 ;;
esac
STUB
# the real script, unless $S/files-<command> gives the exit code to answer with; what was called is in $S/files
cat > "$ROOT/scripts/process-attachments.sh" <<STUB
#!/usr/bin/env bash
echo "\$1 \$2 \${IDD_CALLER:-}" >> "\$S/files"
[ ! -e "\$S/files-\$1" ] || exit "\$(cat "\$S/files-\$1")"
exec bash "$PLUGIN/scripts/process-attachments.sh" "\$@"
STUB
export PATH="$BIN:$PATH" IDD_GH_BIN="$BIN/gh" CLAUDE_PLUGIN_ROOT="$ROOT"

cut_block() { # file, the text that names the block → its commands, with the values of issue #7 in place of the placeholders
  awk -v k="$2" '/^ *```bash$/{buf=""; f=1; next} f && /^ *```$/{if (index(buf, k)) {printf "%s", buf; exit} f=0; next} f{buf=buf $0 "\n"}' "$1" \
    | sed -e "s#'<N>'#'7'#; s#'<OWNER/REPO>'#'o/r'#; s#'<enforce|warn|light>'#'warn'#; s#'<CWD>'#'$WORK'#"
}
comment() { # association, login, body [, date] → a new comment; its id in $ID
  ID=$(jq 'length + 101' "$S/comments.json")
  jq --argjson id "$ID" --arg a "$1" --arg l "$2" --arg b "$3" '. + [{id: $id, html_url: "https://github.com/o/r/issues/7#issuecomment-\($id)",
    user: {login: $l}, author_association: $a, created_at: "2026-12-01T08:00:00Z", body: $b}]' "$S/comments.json" > "$S/c2" && mv "$S/c2" "$S/comments.json"
}
ORIGINAL=$'## Problem\n\nThe login crashes.\n\n## Type\nbug\n\n## Expected\n\nIt does not.'
swap() { printf '%s' "$1" | python3 -c 'import sys; a, b = (x.encode().decode("unicode_escape") for x in sys.argv[1:]); s = sys.stdin.read(); assert a in s, a; sys.stdout.write(s.replace(a, b, 1))' "$2" "$3"; }   # text, from, to (with \n)
REPORT=$'## Diagnosis\n\n### Type\nbug\n\n### Root Cause / Analysis\nA missing check.\n\n### Strategy\n- [ ] add it\n\n### Complexity\nSimple\n\n### Residue\n(none)'
read_digest() { # idd-diagnose Step 1 → $VALUE
  VALUE=$(bash -c "$(cut_block "$DIAG" '>>> diagnosed-body')" 2>&1 | sed -n 's/^#7 diagnosed-body: //p'); }
stamp() { # the id of the comment → idd-diagnose Step 5
  OUT=$(bash -c "$(cut_block "$DIAG" '>>> stamp-diagnosis' | sed -e "s/^COMMENT_ID='[^']*'/COMMENT_ID='$1'/" -e "s/DIAGNOSED_BODY='[^']*'/DIAGNOSED_BODY='$VALUE'/")" 2>&1); RC=$?; }
update() { # phase → idd-update Step 5
  OUT=$(NUMBER=7 GITHUB_REPO=o/r SCRUB_LEVEL=warn NEW_STATUS=$'---\n\n## Current Status\n\n**Phase**: '"$1"$'\n**Last updated**: 2026-12-01\n\n### Key Decisions\n- d\n\n### Blocking\n- (none)\n\n### Commits\n- (none)' \
    bash -c "$(cut_block "$UPD" 'current_status_splice.py')" 2>&1); RC=$?; }
phase2() { # [the directory] → idd-all Phase 2: $OUT, and what it says about the exit code in $SAYS
  : > "$S/calls"; : > "$S/files"; OUT=$(GITHUB_REPO=o/r N=7 CWD="${1:-$WORK}" bash -c "$(cut_block "$ALL" '>>> diagnosis-resume')" 2>&1)
  SAYS=$(printf '%s\n' "$OUT" | sed -n 's/^→ Phase 2: diagnosis-resume exited //p'); REASON=$(printf '%s\n' "$OUT" | sed -n 's/^resume #7: .*REASON=\([a-z-]*\) .*/\1/p'); }
issue_is() { jq --argjson f "$1" '. + $f' "$S/issue.json" > "$S/i2" && mv "$S/i2" "$S/issue.json"; }   # fields of the issue
labels() { issue_is "$(jq -cn '{labels: [$ARGS.positional[] | {name: .}]}' --args "$@")"; }
reopened() { issue_is '{"state_reason": "reopened"}'; printf '[{"event": "closed", "created_at": "%s"}, {"event": "reopened", "created_at": "%s"}]' "$1" "$1" > "$S/events.json"; }
fresh() { rm -f "$S/fail" "$S/refuse" "$S"/files-*; echo true > "$S/push"; echo '[]' > "$S/comments.json"; echo '[]' > "$S/events.json"; echo 3 > "$S/commits"
  echo '{"state": "open", "state_reason": null, "labels": [], "author_association": "MEMBER", "user": {"login": "me"}}' > "$S/issue.json"
  printf '%s' "${1:-$ORIGINAL}" > "$S/body"; }
diagnosed() { # [body [report]] → an issue as a finished idd-diagnose leaves it
  fresh "${1:-$ORIGINAL}"; read_digest; comment MEMBER me "${2:-$REPORT}"; DID="$ID"; stamp "$DID"; update diagnosed; }
sub() { python3 - "$S/body" "$1" "$2" <<'PY'
import sys
p, a, b = sys.argv[1:]
s = open(p, encoding="utf-8", newline="").read(); assert a in s, a
open(p, "w", encoding="utf-8", newline="").write(s.replace(a, b, 1))
PY
}
is() { # name, exit code, reason
  phase2 "${4:-}"; assert_eq "$1: $3" "$2 $3" "$SAYS $REASON"; }

echo "diagnosis-resume: the blocks are there"
for b in "$ALL|>>> diagnosis-resume" "$DIAG|>>> diagnosed-body" "$DIAG|>>> stamp-diagnosis"; do
  assert_true "${b#*|} can be cut out" '[ -n "$(cut_block "${b%%|*}" "${b#*|}")" ]'; done

echo "diagnosis-resume: a finished diagnosis is not made again"
# spectra-scenario: idd-pr-hitl-modes / a second run on an issue that was diagnosed / what happened after the diagnosis
diagnosed; assert_eq "idd-diagnose Step 5 writes the stamp" "0 1" "$RC $(jq -r '.[0].body' "$S/comments.json" | sed -n 2p | grep -c '^<!-- idd:diagnosed-body sha256=[0-9a-f]\{64\} -->$')"
is "nothing happened" 0 unchanged
assert_grep "… the text of the Diagnosis is printed for the phases after it" "  │ A missing check." "$OUT"
assert_grep "… and where it stands" "https://github.com/o/r/issues/7#issuecomment-101" "$OUT"
assert_eq "… only REST was asked" "repos/o/r/commits?since=2026-12-01T08:00:00Z&per_page=100 repos/o/r/issues/7 repos/o/r/issues/7/comments repos/o/r/issues/7/comments?per_page=100&page=1" "$(sort -u "$S/calls" | tr '\n' ' ' | sed 's/ $//')"
assert_eq "… the last line is the exit code that counts" "→ Phase 2: diagnosis-resume exited 0" "$(printf '%s\n' "$OUT" | tail -1)"
DAYS=$(python3 -c 'import calendar, time; print(int((time.time() - calendar.timegm((2026, 12, 1, 8, 0, 0))) // 86400))')
assert_grep "… how old it is, and what came to the default branch since" "it is $DAYS days old, and 3 commits came to the default branch since" "$OUT"
echo 100 > "$S/commits"; is "a hundred commits since" 0 unchanged; assert_grep "… it says so without paging" "and 100 or more commits came" "$OUT"
echo x > "$S/commits"; is "their number cannot be read" 0 unchanged; assert_grep "… it says that" "and an unknown number of commits came" "$OUT"
for p in implemented needs-fix verified; do update "$p"; is "idd-update wrote $p" 0 unchanged; done
update diagnosed; python3 -c 'import sys; p=sys.argv[1]; s=open(p, newline="").read(); open(p,"w",newline="").write(s.replace("\n","\r\n")+"\r\n")' "$S/body"
is "the web editor saved the body with CRLF, no word changed" 0 unchanged
diagnosed; sub "It does not." "It does not, and it logs the error."; is "the Expected was edited" 1 body-changed
diagnosed; sub "It does not." "It does not, and it logs the error."; update diagnosed; is "… and idd-update ran after that" 1 body-changed
MORE=$'\n\n### One more thing\n\nIt must log the error.'
diagnosed; printf '%s' "$MORE" >> "$S/body"; is "a section was added at the end, below Current Status" 1 status-changed
update implemented; refute_grep "idd-update wrote over it" "One more thing" "$(cat "$S/body")"; is "… and the run does not go on as if nothing had been there" 1 status-changed
update verified; is "… nor after the next idd-update" 1 status-changed
read_digest; comment MEMBER me "$REPORT"; stamp "$ID"; update diagnosed; is "… until it was diagnosed again" 0 unchanged
update implemented; is "… and idd-update ran after that" 0 unchanged
printf '%s' "$MORE" >> "$S/body"; update implemented; is "… and a person wrote there once more" 1 body-changed
diagnosed; printf '%s' "$MORE" >> "$S/body"; read_digest; comment MEMBER me "$REPORT"; stamp "$ID"; update diagnosed; is "diagnosed from the body that still had the addition" 0 unchanged
diagnosed; printf '%s' "$MORE" >> "$S/body"; read_digest; printf '\nand more' >> "$S/body"; comment MEMBER me "$REPORT"; stamp "$ID"; update diagnosed; is "… and more was added while it was diagnosed" 1 body-changed
# The table `### Unsourced claims` (#625): where an issue asks for sources, idd-diagnose adds its rows after it read the body,
# and a row that is settled asks for nothing new. What else a person writes there counts, and so does all of it elsewhere.
# spectra-scenario: idd-pr-hitl-modes / a second run on an issue that was diagnosed / rows of the table of claims without a source
claim() { printf '[{"claim": "%s", "why": "not looked up"}]' "$1" > "$S/claims"; python3 -I "$PLUGIN/scripts/evidence.py" rows add --file "$S/claims" < "$S/body" > "$S/b2" && mv "$S/b2" "$S/body"; }
settle() { python3 -I "$PLUGIN/scripts/evidence.py" rows set --row "$1" --status withdrawn < "$S/body" > "$S/b2" && mv "$S/b2" "$S/body"; }
fresh; read_digest; assert_eq "credible: a body has the digest it had before there were two modes" 216f3ea36895 "${VALUE:0:12}"
claim "it is slow"; read_digest; assert_eq "… and so has one with such a table: all of it counts" 0ce6f666a609 "${VALUE:0:12}"
fresh; read_digest; comment MEMBER me "$REPORT"; claim "it is slow"; stamp "$ID"; update diagnosed; is "credible: a row that came after it is a change like any other" 1 body-changed
slow() { fresh; labels evidence:sourced; read_digest; comment MEMBER me "$REPORT"; claim "it is slow"; stamp "$ID"; update diagnosed; }   # an issue that asks for sources, with one row
slow; is "sourced: rows were added while it was diagnosed" 0 unchanged
claim "it is old"; settle 1; update implemented; is "… one more row, and one settled" 0 unchanged
refute_grep "… the author can write: nothing about the table" "Unsourced claims" "$OUT"
issue_is '{"author_association": "NONE", "user": {"login": "stranger"}}'; is "… the author cannot" 0 unchanged
assert_grep "… then nothing is decided from its rows" 'can change the table `### Unsourced claims`: nothing is decided from its text' "$OUT"
slow; sub "| open |" "| open |"$'\n\n'"And it must log the error."; is "… and a sentence below the table" 1 body-changed
slow; sub "### Unsourced claims" "### Unsourced claims, and it must log the error"; is "… and a word behind the heading" 1 body-changed
slow; sub "| open |" "| open | it must log the error |"; is "… and a fifth cell" 1 body-changed
# what the other mode was diagnosed for is not what this one asks for
diagnosed; labels evidence:sourced; is "diagnosed as credible, and the label was set after it" 1 evidence-differs
slow; labels; is "diagnosed as sourced, and the label was taken off" 1 evidence-differs
mkdir -p "$WORK/.claude/.idd/state"; echo '{"evidence": "sourced"}' > "$WORK/.claude/.idd/state/idd-all-run-7.json"
diagnosed; is "diagnosed as credible, and this run has --evidence sourced" 1 evidence-differs
slow; labels; is "… the flag counts without the label" 0 unchanged; rm -rf "$WORK/.claude"
mkdir -p "$WORK/.claude/.idd"; echo '{"evidence_modes": "sourced"}' > "$WORK/.claude/.idd/local.json"; fresh; read_digest
assert_eq "a mode that cannot be read gives no digest" "" "$VALUE"; rm -rf "$WORK/.claude"; diagnosed
mkdir -p "$WORK/.claude/.idd"; echo '{"evidence_modes": "sourced"}' > "$WORK/.claude/.idd/local.json"; phase2; assert_eq "… and the issue is diagnosed again" "3" "$SAYS"; rm -rf "$WORK/.claude"
diagnosed; printf '\n- and it must log the error' >> "$S/body"; is "a line was added at the end, below Current Status" 1 status-changed
diagnosed; sub "### Blocking"$'\n'"- (none)" "### Blocking"$'\n'"- waits for #9"; is "a person wrote a blocker" 1 status-changed
diagnosed; python3 -c 'import re,sys; p=sys.argv[1]; s=open(p).read(); open(p,"w").write(re.sub(r"<!-- idd:status .*-->\n", "", s))' "$S/body"; is "Current Status without its seal (an older idd-update)" 1 status-changed
update implemented; is "… and a newer idd-update wrote over it" 0 unchanged
diagnosed; printf '\n\n### Clarity Surface\n\n| Type | Source | Question for you | Status |\n|---|---|---|---|\n| ambiguity | "x" | which? | resolved @ now |' >> "$S/body"
is "idd-clarify added its table" 1 body-changed
diagnosed; comment MEMBER me $'a note\nresume #7: VERDICT=diagnose'; comment NONE stranger $'## Verify: #7\n\nPASS'; comment MEMBER me $'<!-- idd:dashboard -->\nthe board'; is "comments were added" 0 unchanged
assert_grep "… each is named, to be read" "#issuecomment-102 (no phase)" "$OUT"
assert_eq "… with its text, indented, so that it is no line of the check" "comment<<<;  │ a note;  │ resume #7: VERDICT=diagnose;>>>comment;" "$(printf '%s\n' "$OUT" | sed -n '/^comment<<<$/,/^>>>comment$/p' | tr '\n' ';')"
refute_grep "… the dashboard is only named" "the board" "$OUT"; refute_grep "… and so is a comment by an outsider" "PASS" "$OUT"
assert_grep "… with their number" "accounts that cannot write to the repository: 1." "$OUT"; assert_grep "… and its author" "#issuecomment-103 by stranger" "$OUT"
assert_true "… after those that count" '[ "$(printf "%s\n" "$OUT" | grep -n "issuecomment-104" | cut -d: -f1)" -lt "$(printf "%s\n" "$OUT" | grep -n "issuecomment-103" | cut -d: -f1)" ]'
diagnosed; comment MEMBER me $'## Verify: #7\n\nold findings'; comment MEMBER me $'## Implementation Complete\n\nthe text of it'; comment MEMBER me $'<!-- idd:comment type=verify -->\n## Verify: #7\n\n**FAIL**: it breaks on a space'
comment MEMBER me $'## Verify the root cause first\n\ndo NOT implement'; comment NONE stranger $'## Verify: #7\n\nall is well'; is "a verify that failed" 0 unchanged
assert_grep "… is printed" "  │ **FAIL**: it breaks on a space" "$OUT"; refute_grep "… the one before it is only named" "old findings" "$OUT"; refute_grep "… and the Implementation Complete" "the text of it" "$OUT"
assert_grep "… a heading that only begins like one of a phase hides nothing" "  │ do NOT implement" "$OUT"; refute_grep "… an outsider's Verify is not printed" "all is well" "$OUT"
diagnosed; k=0; while [ "$k" -lt 25 ]; do comment NONE "stranger$k" "$(printf 'x%.0s' 1 2 3)-$k"; k=$((k + 1)); done; comment MEMBER me "a correction"; is "25 comments by outsiders" 0 unchanged
assert_eq "… their number, and 20 addresses" "1 20" "$(printf '%s\n' "$OUT" | grep -c 'repository: 25\. .*only the newest 20 are named (cut)') $(printf '%s\n' "$OUT" | grep -c ' by stranger')"
refute_grep "… no text" "xxx" "$OUT"; assert_grep "… the correction is there" "  │ a correction" "$OUT"
diagnosed; is "the author can write" 0 unchanged; refute_grep "… nothing about Current Status" "seal it again" "$OUT"
issue_is '{"author_association": "NONE", "user": {"login": "stranger"}}'; is "the author cannot" 0 unchanged; assert_grep "… then its text decides nothing" "can change Current Status and seal it again: nothing is decided from its text" "$OUT"

echo "diagnosis-resume: the type"
diagnosed; labels enhancement; is "a label of another type" 1 type-differs
diagnosed; labels bug P1; is "a label of the same type, and one of none" 0 unchanged
diagnosed; labels meeting; is "the label meeting" 1 type-differs
diagnosed; labels bug meeting; is "… next to bug" 1 type-differs
# spectra-scenario: idd-pr-hitl-modes / a second run on an issue that was diagnosed / the diagnosis itself
fresh; is "never diagnosed" 1 no-diagnosis
fresh; read_digest; comment NONE stranger "$REPORT"$'\n\n'"<!-- idd:diagnosed-body sha256=$VALUE -->"; is "only an outsider's Diagnosis, with a stamp that agrees" 1 no-diagnosis
diagnosed; comment NONE stranger "$REPORT"; is "an outsider's Diagnosis after the trusted one" 0 unchanged
fresh; read_digest; comment MEMBER me "$REPORT"; update diagnosed; is "a diagnosis that was broken off before its last step" 1 not-stamped
diagnosed; comment MEMBER peer "$REPORT"; is "a newer trusted Diagnosis without a stamp" 1 not-stamped
diagnosed "" "$(swap "$REPORT" '### Complexity\nSimple\n\n' '')"; is "a Diagnosis without a Complexity" 1 no-tier
diagnosed "" "$(swap "$REPORT" Simple 'Simple when triggered')"; is "a Complexity that defers" 1 no-tier
MEET="$(swap "$REPORT" 'Type\nbug' 'Type\nmeeting')"; diagnosed "" "$MEET"; labels meeting; is "a meeting" 0 unchanged
labels; is "… whose label was taken off" 1 type-differs
diagnosed "" "$(swap "$MEET" '### Complexity\nSimple\n\n' '')"; labels meeting; is "a meeting, which has no Complexity" 0 unchanged
SAYS_MEETING="$(swap "$ORIGINAL" 'Type\nbug' 'Type\nmeeting')"
diagnosed "$SAYS_MEETING" "$MEET"; is "the body says meeting, and its author can write" 0 unchanged
issue_is '{"author_association": "NONE"}'; is "… and cannot" 1 type-differs
diagnosed "$SAYS_MEETING"; issue_is '{"author_association": "NONE"}'; is "… and was diagnosed as a bug" 0 unchanged
issue_is '{"author_association": null}'; is "… and who its author is cannot be told" 1 type-differs
NO_TYPE=$'## Problem\n\nThe login crashes.'; diagnosed "$NO_TYPE"; is "no signal, a bug" 0 unchanged
diagnosed "$NO_TYPE" "$MEET"; is "no signal, a meeting" 1 type-differs
diagnosed "" "$(swap "$REPORT" '### Type\nbug\n\n' '')"; is "a Diagnosis without a type" 1 type-differs
diagnosed; comment MEMBER me $'## Closing Summary\n\ndone'; is "closed, and opened again" 1 closed-before
comment MEMBER me $'## Implementation Complete\n\nx'; is "… and a phase went on after that" 1 closed-before
diagnosed; comment MEMBER me $'## Implementation Complete\n\nx\n\n### Closing Summary\n\ndone'; is "a Closing Summary inside another comment" 1 closed-before
diagnosed "" "$REPORT"$'\n\n## Closing Summary\n\ndone'; is "… inside the Diagnosis" 1 closed-before
diagnosed; reopened 2026-12-02T00:00:00Z; is "closed without a summary, and opened again" 1 closed-before
assert_grep "… it read the events" "repos/o/r/issues/7/events" "$(cat "$S/calls")"
reopened 2026-12-01T08:00:00Z; is "… in the second of the Diagnosis" 1 closed-before
reopened not-a-time; is "… at a time that cannot be read" 1 closed-before
reopened 2026-11-30T00:00:00Z; is "opened again before the Diagnosis" 0 unchanged
echo '[]' > "$S/events.json"; is "opened again, and no event says when" 1 closed-before
echo repos/o/r/issues/7/events > "$S/fail"; is "the events cannot be read" 3 ""
diagnosed; jq 'del(.state_reason)' "$S/issue.json" > "$S/i2" && mv "$S/i2" "$S/issue.json"; is "a server that gives no reason, and no such event" 0 unchanged
diagnosed; issue_is '{"state": "closed", "state_reason": "completed"}'; is "closed now" 1 closed-before
issue_is '{"state_reason": null}'; is "… and GitHub gives no reason" 1 closed-before
diagnosed $'## Problem\n\nx\n\n### Clarity Surface\n\n| Type | Source | Question for you | Status |\n|---|---|---|---|\n| ambiguity | "x" | which? | surfaced |'
is "a question of the body is open" 1 clarity-open
mkdir -p "$W/.claude/worktrees/rest-7"; diagnosed; is "a rest run, which names no issue" 1 rest "$W/.claude/worktrees/rest-7"
# HTML above Current Status: idd-update does not write such a body, so all of it is compared
diagnosed $'## Problem\n\n<details>\n\nlog\n\n</details>'; is "a body idd-update does not write" 0 unchanged
printf '\nmore' >> "$S/body"; is "… after an edit of it" 1 body-changed
diagnosed $'## Problem\n\n<details>\n\nlog\n\n</details>\n\n## Current Status\n\nold'; is "… with a Current Status in it that has no seal" 0 unchanged
# an audit block that stood below Current Status moves up when idd-update runs (#791): no word of it changes
SIBS=$'### Linked-Context Siblings Filed\n\nFiled: #8'
diagnosed "$ORIGINAL"$'\n\n---\n\n## Current Status\n\n**Phase**: created\n\n'"$SIBS"; is "idd-update moved an audit block up" 0 unchanged
assert_true "… it did move" '[ "$(grep -n "^### Linked" "$S/body" | cut -d: -f1)" -lt "$(grep -n "^## Current Status" "$S/body" | cut -d: -f1)" ]'

echo "diagnosis-resume: the files of the issue"
diagnosed; is "an issue without files" 0 unchanged; assert_eq "… was asked for them" "check 7 idd-all;verify 7 idd-all;" "$(tr '\n' ';' < "$S/files")"
WITH="$ORIGINAL"$'\n\n[log](https://github.com/user-attachments/files/1/log.txt)'
diagnosed "$WITH"; echo 0 > "$S/files-download"; is "a new clone, which has none of them" 0 unchanged; assert_eq "… fetches them" "check 7 idd-all;download 7 idd-all;" "$(tr '\n' ';' < "$S/files")"
echo 1 > "$S/files-download"; is "… and cannot" 1 unchanged; assert_grep "… it says why the issue is diagnosed again" "diagnosed again, REASON=files" "$OUT"
D="$WORK/.claude/.idd/attachments/issue-7"; mkdir -p "$D"; jq -n '{issue: 7, files: [{filename: "log.txt", url: "https://github.com/user-attachments/files/1/log.txt"}]}' > "$D/_manifest.json"
echo 0 > "$S/files-download"; is "the list of the files is there and a file is not" 0 unchanged; assert_eq "… fetches them" "check 7 idd-all;verify 7 idd-all;download 7 idd-all;" "$(tr '\n' ';' < "$S/files")"
echo x > "$D/log.txt"; is "every file is there" 0 unchanged; assert_eq "… fetches none" "check 7 idd-all;verify 7 idd-all;" "$(tr '\n' ';' < "$S/files")"
: > "$D/_manifest.json"; is "a list that cannot be read" 1 unchanged; assert_eq "… fetches none" "check 7 idd-all;" "$(tr '\n' ';' < "$S/files")"; rm -r "$WORK/.claude"
fresh; is "no diagnosis to go on from" 1 no-diagnosis; assert_eq "… asks for no files" "" "$(cat "$S/files")"

echo "diagnosis-resume: idd-diagnose was called and posted nothing (#397, #422)"
# spectra-scenario: idd-pr-hitl-modes / idd-diagnose refuses on an issue that has an old Diagnosis / what idd-diagnose left behind
before() { sed -n 's/^#7 newest Diagnosis: //p' <<<"$OUT"; }
posted() { # the value of BEFORE → what the block after idd-diagnose says about its exit code
  POUT=$(GITHUB_REPO=o/r N=7 bash -c "$(cut_block "$ALL" '>>> diagnosis-posted' | sed "s|^BEFORE='[^']*'|BEFORE='$1'|")" 2>&1); sed -n 's/^→ Phase 2: a new Diagnosis: exited //p' <<<"$POUT"; }
U=https://github.com/o/r/issues/7#issuecomment
diagnosed; sub "crashes" "stops"; phase2; assert_eq "diagnosed again: the block names the Diagnosis there is" "1 $U-101" "$SAYS $(before)"
assert_eq "nothing was posted" 1 "$(posted "$U-101")"
comment MEMBER me "Which of the two is it?"; assert_eq "only a question was posted" 1 "$(posted "$U-101")"
comment NONE stranger "$REPORT"; assert_eq "only an outsider posted a Diagnosis" 1 "$(posted "$U-101")"
comment MEMBER me "$REPORT"; assert_eq "a new one was posted, with the same words" 0 "$(posted "$U-101")"
echo repos/o/r/issues/7/comments > "$S/fail"; assert_eq "the comments cannot be read" 3 "$(posted "$U-101")"; rm "$S/fail"
assert_eq "the value was not filled in" 2 "$(posted '<URL>')"
# spectra-scenario: idd-pr-hitl-modes / idd-diagnose refuses on an issue that has an old Diagnosis / what Phase 2 says when it cannot read which Diagnosis is the newest
UNSURE="whether #7 has a new Diagnosis cannot be confirmed: put GITHUB_REPO, N and BEFORE back and run this block again"
posted '<URL>' > /dev/null; assert_grep "… that is not said to be none" "$UNSURE" "$POUT"; refute_grep "… nor by the script" "no new Diagnosis was posted" "$POUT"
echo repos/o/r/issues/7/comments > "$S/fail"; posted "$U-101" > /dev/null; rm "$S/fail"; assert_grep "… nor when the comments cannot be read" "$UNSURE" "$POUT"
posted "$(jq -r '.[-1].html_url' "$S/comments.json")" > /dev/null; refute_grep "none was posted: that is sure" "cannot be confirmed" "$POUT"
mkdir "$S/none"; echo 'raise ImportError("no parser")' > "$S/none/markdown_it.py"
PNEW=$(PYTHONPATH="$S/none" python3 "$PLUGIN/scripts/diagnosis-resume.py" newest --repo o/r --issue 7 2>&1); assert_eq "it is found without the Markdown parser" "0 #7 newest Diagnosis: " "$? ${PNEW%http*}"
PYTHONPATH="$S/none" python3 "$PLUGIN/scripts/diagnosis-resume.py" check --repo o/r --issue 7 --cwd "$WORK" > /dev/null 2>&1; assert_eq "… and check still needs it" 3 "$?"
fresh; phase2; assert_eq "an issue without a Diagnosis" "1 none" "$SAYS $(before)"; assert_eq "… and still none" 1 "$(posted none)"
comment MEMBER me "$REPORT"; assert_eq "… and its first one" 0 "$(posted none)"
diagnosed; phase2; assert_eq "not diagnosed again: nothing to compare" "0 " "$SAYS $(before)"

echo "diagnosis-resume: what cannot be read is no answer"
diagnosed; echo repos/o/r/issues/7/comments > "$S/fail"; is "the comments cannot be read" 3 ""
echo repos/o/r/issues/7 > "$S/fail"; is "the body cannot be read" 3 ""
rm "$S/fail"; is "a directory that is not there (CWD lost)" 2 "" "$W/none"
AGAIN="put GITHUB_REPO, N, CWD and CLAUDE_PLUGIN_ROOT back and run this block again before any diagnosis"
assert_grep "… it asks for the values, not for a diagnosis" "$AGAIN" "$OUT"
echo repos/o/r/issues/7/comments > "$S/fail"; phase2; assert_grep "the newest Diagnosis is not known: no diagnosis yet" "is not known: run this block again before any diagnosis" "$OUT"; rm "$S/fail"
OUT=$(bash -c "$(cut_block "$ALL" '>>> diagnosis-resume')" 2>&1); assert_grep "every value lost" "diagnosis-resume exited 2" "$OUT"; assert_grep "… it asks for them" "$AGAIN" "$OUT"

echo "diagnosis-resume: the newest trusted comment says which phase it is"
# spectra-scenario: idd-pr-hitl-modes / the Phase field and the newest comment disagree / the Phase field against the newest comment
while IFS='|' read -r field heading want newest says; do
  diagnosed; [ "$heading" = - ] || comment MEMBER me "$heading"$'\n\ntext'
  update "$field"; phase2; assert_eq "field $field, then '$heading'" "$want $newest $field" "$SAYS $(printf '%s\n' "$OUT" | sed -n 's/^resume .*NEWEST=\([a-z-]*\) BODY_PHASE=\([a-z-]*\)$/\1 \2/p')"
  assert_eq "… and the disagreement is $says" "$says" "$(printf '%s\n' "$OUT" | grep -q 'disagree: the comment counts' && echo said || echo silent)"
done <<'ROWS'
diagnosed|-|0|diagnosis|silent
created|-|0|diagnosis|said
closed|-|0|diagnosis|said
diagnosed|## Implementation Complete|0|implementation-complete|said
implemented|## ✅ implementation complete|0|diagnosis|said
planned|## Implementation Plan (Plan tier)|0|implementation-plan|silent
planning|## Meeting Plan: Issue #7|0|meeting-plan|silent
verified|## Verify (via PR #9)|0|verify|silent
verified|## Verify Report — PR #9|0|verify|silent
needs-fix|## Verify: #7|0|verify|silent
implemented|## Verify: #7|0|verify|said
planning|## Plan Aborted|0|plan-aborted|said
diagnosed|## Closing Summary|1|closing-summary|said
ROWS
fresh; read_digest; update diagnosed; is "the field says diagnosed and nobody diagnosed" 1 no-diagnosis
diagnosed; comment NONE stranger $'## Closing Summary\n\nx'; is "an outsider's Closing Summary" 0 unchanged
diagnosed; comment MEMBER me $'How a summary looks:\n\n```\n## Closing Summary\n```\n\n> ## Closing Summary'; is "a Closing Summary in a code block and in a quote" 0 unchanged

echo "diagnosis-resume: the stamp"
diagnosed; ONE=$(jq -r '.[0].body' "$S/comments.json"); stamp "$DID"; assert_eq "written twice it is there once" "$ONE" "$(jq -r '.[0].body' "$S/comments.json")"
assert_eq "the text of the Diagnosis is unchanged around it" "$REPORT" "$(printf '%s\n' "$ONE" | sed 2d)"
CRLF="$(printf '%s\n' "$REPORT" | sed 's/$/\r/' | tr '\r' '@')"; diagnosed "" "$(printf '%s' "$CRLF" | tr '@' '\r')"; is "a Diagnosis with CRLF line ends" 0 unchanged
fresh; read_digest; comment MEMBER me "$REPORT"$'\n\n```\n<!-- idd:diagnosed-body sha256='"$VALUE"$' -->\n```'; update diagnosed; is "a stamp in a code block" 1 not-stamped
# idd-close reads `### Residue` to the end of the comment when no section follows it: the stamp must not become residue
diagnosed; assert_eq "the last section reads as before" "(none)" "$(jq -r '.[0].body' "$S/comments.json" | awk '/^### Residue/{f=1; next} f' | tr -d '\n')"
fresh; comment MEMBER me "## Something else"; stamp "$ID"; assert_eq "a comment that is no Diagnosis gets none" "1 0" "$RC $(jq -r '.[0].body' "$S/comments.json" | grep -c diagnosed-body)"
fresh; read_digest; comment MEMBER me "$REPORT"; echo repos/o/r/issues/comments/101 > "$S/fail"; stamp 101; rm "$S/fail"
assert_eq "a comment that cannot be read is not written (#833)" "1 $REPORT" "$RC $(jq -r '.[0].body' "$S/comments.json")"
: > "$S/refuse"; stamp 101; rm "$S/refuse"; assert_eq "a write that is refused: the block says so" "1 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^✗ Step 5: #7: the Diagnosis got no stamp')"
# The logins of a Diagnosis were attested when it was posted; the stamp adds none, so they do not stop it (#350, #117).
: > "$S/net"; diagnosed "" "${REPORT/A missing check./A missing check, see @alice and @bob-2.}"
assert_eq "a Diagnosis that mentions somebody gets its stamp" "→ #7: the Diagnosis is marked as finished" "$(stamp "$DID"; printf '%s' "$OUT" | tail -n 1)"
is "… and the next run goes on from it" 0 unchanged
rm "$S/net"; fresh; read_digest; comment MEMBER me "$REPORT"
VALUE=none; stamp 101; assert_eq "a value Step 1 did not print is refused" "1 $REPORT" "$RC $(jq -r '.[0].body' "$S/comments.json")"
echo false > "$S/push"; read_digest; stamp 101; assert_eq "a repository the user cannot write to gets no stamp (#364)" "0 $REPORT" "$RC $(jq -r '.[0].body' "$S/comments.json")"
fresh; read_digest; A="$VALUE"; sub "crashes" "stops"; read_digest; assert_true "another body has another digest" '[ -n "$A" ] && [ -n "$VALUE" ] && [ "$A" != "$VALUE" ]'
L1=$(awk '/>>> diagnosed-body/{print NR; exit}' "$DIAG"); L2=$(awk '/^gh issue view \$NUMBER/{print NR; exit}' "$DIAG")
assert_true "the digest is taken before the issue is read" '[ "$L1" -lt "$L2" ]'

echo "diagnosis-resume: the seal of Current Status"
# spectra-scenario: append-vs-modify-discipline / something else writes below Current Status / the seal and the block
sealed() { python3 - "$PLUGIN/scripts/lib" "$S/body" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import current_status_splice as s
print({True: "agrees", False: "does not agree", None: "no block"}[s.status_is_sealed(open(sys.argv[2], encoding="utf-8", newline="").read())])
PY
}
fresh; assert_eq "no Current Status" "no block" "$(sealed)"
update diagnosed; assert_eq "as idd-update wrote it" "agrees" "$(sealed)"
assert_eq "… right below the heading" "## Current Status" "$(grep -B1 '^<!-- idd:status sha256=' "$S/body" | head -1)"
B=$(cat "$S/body"); update diagnosed; assert_eq "the same update again changes nothing" "$B" "$(cat "$S/body")"
NS="$(sed -n '/^---$/,$p' "$S/body")"; NS="${NS/diagnosed/implemented}"
printf '%s\n' "$B" | IDD_NEW_STATUS="$NS" python3 "$PLUGIN/scripts/lib/current_status_splice.py" > "$S/body"
assert_eq "a seal copied along with the text is replaced" "agrees 1" "$(sealed) $(grep -c 'idd:status' "$S/body")"
sub "- d" "- e"; assert_eq "one character changed" "does not agree" "$(sealed)"
marks() { grep -c '^<!-- idd:status-changed sha256=[0-9a-f]\{64\} -->$' "$S/body"; }
update diagnosed; assert_eq "idd-update wrote over it" "agrees 1" "$(sealed) $(marks)"; B=$(cat "$S/body")
update diagnosed; assert_eq "… and once more: the same mark" "agrees $B" "$(sealed) $(cat "$S/body")"
python3 -c 'import re,sys; p=sys.argv[1]; s=open(p).read(); open(p,"w").write(re.sub(r"<!-- idd:status-changed .*-->\n", "", s))' "$S/body"; assert_eq "the mark was taken out" "does not agree" "$(sealed)"
fresh; update diagnosed; sub "<!-- idd:status sha256=" $'a line\n<!-- idd:status sha256='; update diagnosed; assert_eq "a line between the heading and the seal" "agrees 1" "$(sealed) $(marks)"
fresh $'## Problem\n\nx\n\n## Current Status\n\nIt hangs.'; assert_eq "a block nobody sealed" "does not agree" "$(sealed)"
update diagnosed; assert_eq "… idd-update wrote over it, and leaves no mark" "agrees 0" "$(sealed) $(marks)"

echo "diagnosis-resume: the text around it"
P2="$(sed -n '/^### Phase 2: Diagnose/,/^#### meeting 分派前/p' "$ALL")"
line_of() { printf '%s\n' "$P2" | grep -nF -- "$1" | head -1 | cut -d: -f1; }
assert_true "the check stands before the gate, and the gate before the guard of a run without a branch" \
  '[ "$(line_of ">>> diagnosis-resume")" -lt "$(line_of "scripts/actionability-gate.sh\" --repo")" ] && [ "$(line_of "scripts/actionability-gate.sh\" --repo")" -lt "$(line_of ">>> no-branch-guard")" ]'
assert_true "the comparison stands before the gate" '[ "$(line_of ">>> diagnosis-posted")" -lt "$(line_of "scripts/actionability-gate.sh\" --repo")" ]'
assert_grep "lost values cost no diagnosis" '| `2`：引數遺失 | **不呼叫** `idd-diagnose`' "$P2"
assert_grep "a diagnosis is made only when its result can be told afterwards" '**呼叫之前要有 `#N newest Diagnosis:` 那一行**' "$P2"
assert_grep "no exit line is no go" '或輸出裡沒有 `diagnosis-resume exited 0` 這一行' "$P2"
assert_grep "Phase 3 takes up the findings of the Verify" 'Phase 3 先修那些列' "$P2"
assert_grep "the score of the premise can be old" '沿用舊的 Diagnosis 時（#350）可以是很久以前的' "$P2"
assert_grep "no check after it is left out" '不管有沒有重新診斷，下面從 gate 起的每一個檢查都照跑' "$P2"
assert_grep "rest mode names it as a difference" '每一張都重新診斷' "$(sed -n '/^## Rest mode/,/^## Configuration/p' "$ALL")"
print_summary "diagnosis-resume (#350)"
