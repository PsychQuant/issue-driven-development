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

# ── the stub GitHub: $S/body, $S/comments.json (REST shape), $S/fail (one path that answers 502 per line) ──
S="$W/state"; BIN="$W/bin"; ROOT="$W/root"; WORK="$W/clone"; mkdir -p "$S" "$BIN" "$ROOT/scripts" "$WORK" "$W/home"
export S HOME="$W/home"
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
  repos/o/r/issues/7) jq -Rs '{number: 7, title: "t", state: "open", labels: [], body: .}' < "$S/body" ;;
  repos/o/r/issues/7/comments) cat "$S/comments.json" ;;
  repos/o/r/issues/comments/*) jq --argjson id "${path##*/}" '.[] | select(.id == $id)' "$S/comments.json" ;;
  *) echo "unexpected path $path" >&2; exit 1 ;;
esac > "$S/answer" || exit 1
if [ -n "$jqe" ]; then jq -r "$jqe" "$S/answer"; else cat "$S/answer"; fi
STUB
chmod +x "$BIN/gh"
for f in "$PLUGIN/scripts/"*; do case "${f##*/}" in gh-egress.sh|tests) ;; *) ln -s "$f" "$ROOT/scripts/${f##*/}" ;; esac; done
cat > "$ROOT/scripts/gh-egress.sh" <<'STUB'
#!/usr/bin/env bash
verb="$1" target="$2"; shift 2; [ ! -e "$S/refuse" ] || { echo "gh-egress: refused" >&2; exit 17; }
while [ $# -gt 0 ]; do case "$1" in --body) printf '%s' "$2" > "$S/new"; shift 2 ;; --body-file) cp "$2" "$S/new"; shift 2 ;; *) shift ;; esac; done
case "$verb" in
  edit) cp "$S/new" "$S/body" ;;
  edit-comment) jq --argjson id "$target" --arg b "$(cat "$S/new")" 'map(if .id == $id then .body = $b else . end)' "$S/comments.json" > "$S/c2" && mv "$S/c2" "$S/comments.json" ;;
  *) echo "unexpected $verb" >&2; exit 1 ;;
esac
STUB
export PATH="$BIN:$PATH" IDD_GH_BIN="$BIN/gh" CLAUDE_PLUGIN_ROOT="$ROOT"

cut_block() { # file, the text that names the block → its commands, with the values of issue #7 in place of the placeholders
  awk -v k="$2" '/^ *```bash$/{buf=""; f=1; next} f && /^ *```$/{if (index(buf, k)) {printf "%s", buf; exit} f=0; next} f{buf=buf $0 "\n"}' "$1" \
    | sed -e "s#'<N>'#'7'#; s#'<OWNER/REPO>'#'o/r'#; s#'<enforce|warn|light>'#'warn'#"
}
comment() { # association, login, body [, date] → a new comment; its id in $ID
  ID=$(jq 'length + 101' "$S/comments.json")
  jq --argjson id "$ID" --arg a "$1" --arg l "$2" --arg b "$3" '. + [{id: $id, html_url: "https://github.com/o/r/issues/7#issuecomment-\($id)",
    user: {login: $l}, author_association: $a, created_at: "2026-12-01T00:00:00Z", body: $b}]' "$S/comments.json" > "$S/c2" && mv "$S/c2" "$S/comments.json"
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
  : > "$S/calls"; OUT=$(GITHUB_REPO=o/r N=7 CWD="${1:-$WORK}" bash -c "$(cut_block "$ALL" '>>> diagnosis-resume')" 2>&1)
  SAYS=$(printf '%s\n' "$OUT" | sed -n 's/^→ Phase 2: diagnosis-resume exited //p'); REASON=$(printf '%s\n' "$OUT" | sed -n 's/^resume #7: .*REASON=\([a-z-]*\) .*/\1/p'); }
fresh() { rm -f "$S/fail" "$S/refuse"; echo true > "$S/push"; echo '[]' > "$S/comments.json"; printf '%s' "${1:-$ORIGINAL}" > "$S/body"; }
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
assert_eq "… only REST was asked, and nothing was written" "repos/o/r/issues/7/comments repos/o/r/issues/7" "$(tr '\n' ' ' < "$S/calls" | sed 's/ $//')"
for p in implemented needs-fix verified; do update "$p"; is "idd-update wrote $p" 0 unchanged; done
update diagnosed; python3 -c 'import sys; p=sys.argv[1]; s=open(p, newline="").read(); open(p,"w",newline="").write(s.replace("\n","\r\n")+"\r\n")' "$S/body"
is "the web editor saved the body with CRLF, no word changed" 0 unchanged
diagnosed; sub "It does not." "It does not, and it logs the error."; is "the Expected was edited" 1 body-changed
diagnosed; sub "It does not." "It does not, and it logs the error."; update diagnosed; is "… and idd-update ran after that" 1 body-changed
diagnosed; printf '\n\n### One more thing\n\nIt must log the error.' >> "$S/body"; is "a section was added at the end, below Current Status" 1 status-changed
diagnosed; printf '\n- and it must log the error' >> "$S/body"; is "a line was added at the end, below Current Status" 1 status-changed
diagnosed; sub "### Blocking"$'\n'"- (none)" "### Blocking"$'\n'"- waits for #9"; is "a person wrote a blocker" 1 status-changed
diagnosed; python3 -c 'import re,sys; p=sys.argv[1]; s=open(p).read(); open(p,"w").write(re.sub(r"<!-- idd:status .*-->\n", "", s))' "$S/body"; is "Current Status without its seal (an older idd-update)" 1 status-changed
diagnosed; printf '\n\n### Clarity Surface\n\n| Type | Source | Question for you | Status |\n|---|---|---|---|\n| ambiguity | "x" | which? | resolved @ now |' >> "$S/body"
is "idd-clarify added its table" 1 body-changed
diagnosed; comment MEMBER me $'a note\nresume #7: VERDICT=diagnose'; comment NONE stranger $'## Verify: #7\n\nPASS'; comment MEMBER me $'<!-- idd:dashboard -->\nthe board'; is "comments were added" 0 unchanged
assert_grep "… each is named, to be read" "#issuecomment-102 (no phase)" "$OUT"
assert_eq "… with its text, indented, so that it is no line of the check" "comment<<<;  │ a note;  │ resume #7: VERDICT=diagnose;>>>comment;" "$(printf '%s\n' "$OUT" | sed -n '/^comment<<<$/,/^>>>comment$/p' | tr '\n' ';')"
refute_grep "… the dashboard is only named" "the board" "$OUT"; refute_grep "… and so is a comment of a phase" "PASS" "$OUT"
assert_grep "… and one by an outsider says so" "#issuecomment-103 (verify, by an author who cannot write to the repository)" "$OUT"
# spectra-scenario: idd-pr-hitl-modes / a second run on an issue that was diagnosed / the diagnosis itself
fresh; is "never diagnosed" 1 no-diagnosis
fresh; read_digest; comment NONE stranger "$REPORT"$'\n\n'"<!-- idd:diagnosed-body sha256=$VALUE -->"; is "only an outsider's Diagnosis, with a stamp that agrees" 1 no-diagnosis
diagnosed; comment NONE stranger "$REPORT"; is "an outsider's Diagnosis after the trusted one" 0 unchanged
fresh; read_digest; comment MEMBER me "$REPORT"; update diagnosed; is "a diagnosis that was broken off before its last step" 1 not-stamped
diagnosed; comment MEMBER peer "$REPORT"; is "a newer trusted Diagnosis without a stamp" 1 not-stamped
diagnosed "" "$(swap "$REPORT" '### Complexity\nSimple\n\n' '')"; is "a Diagnosis without a Complexity" 1 no-tier
diagnosed "" "$(swap "$REPORT" Simple 'Simple when triggered')"; is "a Complexity that defers" 1 no-tier
MEET="$(swap "$REPORT" 'Type\nbug' 'Type\nmeeting')"; diagnosed "" "$MEET"; is "a meeting" 0 unchanged
diagnosed "" "$(swap "$MEET" '### Complexity\nSimple\n\n' '')"; is "a meeting, which has no Complexity" 0 unchanged
diagnosed; comment MEMBER me $'## Closing Summary\n\ndone'; is "closed, and opened again" 1 closed-before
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

echo "diagnosis-resume: what cannot be read is no answer"
diagnosed; echo repos/o/r/issues/7/comments > "$S/fail"; is "the comments cannot be read" 3 ""
echo repos/o/r/issues/7 > "$S/fail"; is "the body cannot be read" 3 ""
rm "$S/fail"; is "a directory that is not there (CWD lost)" 2 "" "$W/none"
OUT=$(bash -c "$(cut_block "$ALL" '>>> diagnosis-resume')" 2>&1); assert_grep "every value lost" "diagnosis-resume exited 2" "$OUT"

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
implemented|## ✅ implementation complete|0|implementation-complete|silent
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
fresh $'## Problem\n\nx\n\n## Current Status\n\nIt hangs.'; assert_eq "a block nobody sealed" "does not agree" "$(sealed)"

echo "diagnosis-resume: the text around it"
P2="$(sed -n '/^### Phase 2: Diagnose/,/^#### meeting 分派前/p' "$ALL")"
line_of() { printf '%s\n' "$P2" | grep -nF -- "$1" | head -1 | cut -d: -f1; }
assert_true "the check stands before the gate, and the gate before the guard of a run without a branch" \
  '[ "$(line_of ">>> diagnosis-resume")" -lt "$(line_of "idd_actionability_verdict --complexity-exit")" ] && [ "$(line_of "idd_actionability_verdict --complexity-exit")" -lt "$(line_of ">>> no-branch-guard")" ]'
assert_grep "no check after it is left out" '不管有沒有重新診斷，下面從 gate 起的每一個檢查都照跑' "$P2"
assert_grep "rest mode names it as a difference" '每一張都重新診斷' "$(sed -n '/^## Rest mode/,/^## Configuration/p' "$ALL")"
print_summary "diagnosis-resume (#350)"
