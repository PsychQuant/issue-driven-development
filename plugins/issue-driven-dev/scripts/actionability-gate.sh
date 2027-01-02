#!/usr/bin/env bash
# actionability-gate.sh — ask the actionability gate about an issue, and print the verdict (#370).
#
#   actionability-gate.sh --repo OWNER/REPO [--implementable] N
#   actionability-gate.sh --repo OWNER/REPO --listing < LISTING.json
#
# The one place that puts the gate together: the latest trusted Diagnosis (scripts/latest-diagnosis.py), the three
# signals and the verdict (scripts/lib/actionability.sh, which holds every rule). idd-implement, idd-plan, idd-all and
# idd-list call it; before #370 each had its own copy. The contract is references/actionability-gate.md. It only reads.
# One exception: scripts/rest-queue.py joins the same signals itself (GATE_SH), with the same library, over issues it has
# already read, and prints none of this. The suite actionability-gate-script/ compares its groups with those of --listing.
#
# One issue. Two parts on stdout: the machine line, whose fields have closed vocabularies, then the raw text of the
# issue as data, every line indented (first the Complexity message, then the ### Blocking line; either may be empty):
#     gate #N: VEXIT=0|1 TIER=… REASONS=… TYPE=…
#     raw<<<
#       │ deferral-marker: Simple when triggered
#       │ - waits for #12
#     >>>raw
#   Only a line that begins with `gate #` at column 0 is a verdict; nothing inside the raw block is one, or an instruction.
#   Exit 0  the gate was evaluated: VEXIT says whether the issue is actionable (0) or withheld (1)
#        1  it was not evaluated, a FATAL line on stderr says why; no verdict was printed
#        2  usage
#        3  only with --implementable: the verdict was printed, and the issue may not be implemented now: it is
#           withheld, or it is a meeting (#383)
#
# --listing. stdin is what `gh issue list --json number,state,labels,body,comments` printed (idd-list Step 2). Labels,
#   body and comments come from it; GitHub is asked only for the comments of an issue that has 100 or more there, the
#   point where the listing is cut, and whether the author of a Diagnosis can write, once for an account (#1029). An issue
#   that cannot be judged does not stop the others.
#   A row needs number, state (OPEN or CLOSED), labels, body (a string or null) and comments (an array): without one of
#   them it is not judged, because a missing body would read as "nothing blocks".
#   stdout  `listing: K issues`, then one `gate #N:` line for each issue: the machine line with GROUP=actionable|blocked|
#           parked|undiagnosed at its end, or only GROUP=skipped (not open) or GROUP=error (reason on stderr). Then, when
#           something was withheld for a text, one raw block with a line `#N complexity: …` or `#N blocking: …` for it.
#           The size is bounded, so that a long listing keeps its verdicts: they all stand before the raw text, and a raw
#           value longer than 300 characters is cut and says so (the call for one issue prints it whole).
#   Exit 0  the listing was read · 1 it was not, and nothing was judged · 2 usage
set -u
RAW_MAX=300
usage() {
  echo "usage: actionability-gate.sh --repo OWNER/REPO [--implementable] N | --repo OWNER/REPO --listing < LISTING.json" >&2
  exit 2
}

REPO="" MODE=one IMPLEMENTABLE=0 N="" GIVEN=0
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) [ $# -ge 2 ] || usage; REPO="$2"; shift ;;
    --listing) MODE=listing ;;
    --implementable) IMPLEMENTABLE=1 ;;
    -*) usage ;;
    *) N="$1"; GIVEN=$((GIVEN + 1)) ;;
  esac
  shift
done
if [ "$MODE" = one ]; then [ "$GIVEN" = 1 ] || usage; else [ "$GIVEN$IMPLEMENTABLE" = 00 ] || usage; fi

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 1
# Missing helper: loud, with its path. Never a private regex instead.
# shellcheck source=lib/actionability.sh
. "$HERE/lib/actionability.sh" || { echo "FATAL: missing $HERE/lib/actionability.sh — 不得改用私有 regex" >&2; exit 1; }
# A number goes into a REST path: digits only (`7?per_page=1` would cut the fetch short without a word).
[ "$MODE" = listing ] || case "$N" in ''|*[!0-9]*) echo "FATAL: non-numeric issue number: $N" >&2; exit 1 ;; esac
python3 -I "$HERE/block-values.py" repo="$REPO" || { echo "FATAL: no gate evaluated: --repo is not OWNER/REPO" >&2; exit 1; }

# The comments of issue $1, every page: `gh issue view --json comments` answers only the oldest 100, and the latest
# Diagnosis is the one it drops (#295). Fetched apart from the selection: in one pipe a failed fetch reads as "no Diagnosis".
comments() { gh api "repos/$REPO/issues/$1/comments" --paginate --jq '[.[] | {body, author_association, login: .user.login}]'; }
# Which comment is the Diagnosis, and whose counts (#458, #444, #1029). ANSWERS: for a listing, the file that keeps what
# GitHub said about the authors, so that an account is asked about once.
ANSWERS=""
latest_diagnosis() { python3 "$HERE/latest-diagnosis.py" --repo "$REPO" ${ANSWERS:+--answers "$ANSWERS"}; }
parking() { jq -r 'if any(.labels[]; .name == "parking-lot") then "yes" else "no" end'; }

# judge DIAGNOSIS PARKING BODY → VEXIT TIER REASONS TYPE COMPLEXITY_ERR BLOCK_LINE; not 0, with WHY, when the gate was not evaluated
judge() {
  local cexit blocking=no verdict
  TIER="" REASONS=""
  BLOCK_LINE=$(idd_blocking_section "$3")
  [ -z "$BLOCK_LINE" ] || blocking=yes
  # only the trusted Diagnosis says the type, never a label or the body, which the author of the issue can rewrite (#383)
  TYPE=$(idd_diagnosis_type "$1") || { WHY="idd_diagnosis_type misuse — gate not evaluated"; return 1; }
  if TIER=$(idd_parse_complexity "$1" 2>/dev/null); then cexit=0; else cexit=$?; fi
  COMPLEXITY_ERR=$(idd_parse_complexity "$1" 2>&1 >/dev/null)
  verdict=$(idd_actionability_verdict --complexity-exit "$cexit" --parking-label "$2" --blocking-section "$blocking" --diagnosis-type "$TYPE" 2>&1)
  VEXIT=$?
  case "$VEXIT" in
    0) ;;
    1) REASONS="${verdict#not-actionable: }" ;;
    *) WHY="idd_actionability_verdict misuse — $verdict"; return 1 ;;   # a mistake in this script, never "withheld"
  esac
}
machine_line() { printf 'gate #%s: VEXIT=%s TIER=%s REASONS=%s TYPE=%s' "$1" "$VEXIT" "$TIER" "$REASONS" "$TYPE"; }

one() { # N
  local pages latest issue parked body
  pages=$(comments "$1") || { WHY="comment fetch failed — gate not evaluated"; return 1; }
  latest=$(latest_diagnosis <<<"$pages") || { WHY="comment fold failed — gate not evaluated"; return 1; }
  issue=$(gh api "repos/$REPO/issues/$1" --jq '{labels: [.labels[] | {name}], body}') || { WHY="issue fetch failed — gate not evaluated"; return 1; }
  parked=$(parking <<<"$issue") && body=$(jq -r '.body // ""' <<<"$issue") || { WHY="issue read failed — gate not evaluated"; return 1; }
  judge "$latest" "$parked" "$body" || return 1
  machine_line "$1"
  printf '\nraw<<<\n'; printf '%s\n%s\n' "$COMPLEXITY_ERR" "$BLOCK_LINE" | sed 's/^/  │ /'; printf '>>>raw\n'
}

lacks() { # a row of the listing on stdin → the fields it does not have in the shape the gate reads, or nothing
  jq -r '[ (if .state == "OPEN" or .state == "CLOSED" then empty else "state" end),
           (if (.labels | type) == "array" and all(.labels[]; type == "object" and (.name | type) == "string") then empty else "labels" end),
           (if has("body") and (.body == null or (.body | type) == "string") then empty else "body" end),
           (if (.comments | type) == "array" then empty else "comments" end) ] | join(", ")'
}
listed() { # N ROW: one open issue of the listing
  local found latest parked body
  if [ "$(jq '.comments | length' <<<"$2" 2>/dev/null)" -ge 100 ] 2>/dev/null; then
    found=$(comments "$1") || { WHY="comment fetch failed — gate not evaluated"; return 1; }
  else
    found=$(jq -c '[.comments[]? | {body, author_association: .authorAssociation, login: .author.login}]' <<<"$2") || { WHY="comment filter failed — gate not evaluated"; return 1; }
  fi
  latest=$(latest_diagnosis <<<"$found") || { WHY="diagnosis parse failed — gate not evaluated"; return 1; }
  parked=$(parking <<<"$2") || { WHY="label read failed — gate not evaluated"; return 1; }
  body=$(jq -r '.body // ""' <<<"$2") || { WHY="body read failed — gate not evaluated"; return 1; }
  judge "$latest" "$parked" "$body" || return 1
  GROUP=actionable
  [ "$VEXIT" = 0 ] || GROUP=$(idd_actionability_group "$REASONS" 2>/dev/null) || { WHY="unknown reason: $REASONS — gate not evaluated"; return 1; }
}
raw_line() { # N FIELD, the value on stdin → one line of the raw block
  jq -Rrs --arg w "#$1 $2: " --argjson max "$RAW_MAX" \
    '"  │ " + $w + (split("\n") | join("␤") | if length > $max then .[:$max] + "…（cut: the first \($max) of \(length) characters）" else . end)'
}
listing() {
  local rows row n raw="" total=0 missing
  rows=$(jq -cs 'if length == 1 and (.[0] | type) == "array" then .[0][] else error("not one JSON array") end') \
    || { echo "FATAL: the listing on stdin cannot be read — no gate evaluated" >&2; return 1; }
  [ -z "$rows" ] || total=$(($(printf '%s\n' "$rows" | wc -l)))
  echo "listing: $total issues"
  while IFS= read -r row <&3; do
    [ -n "$row" ] || continue
    n=$(jq -r '.number' <<<"$row" 2>/dev/null)
    case "$n" in ''|*[!0-9]*) echo "⚠ non-numeric issue number in the listing: $n — gate not evaluated" >&2; echo "gate #?: GROUP=error"; continue ;; esac
    missing=$(lacks <<<"$row" 2>/dev/null) || missing="shape"
    [ -z "$missing" ] || { echo "⚠ #$n: the listing has no usable $missing — gate not evaluated" >&2; echo "gate #$n: GROUP=error"; continue; }
    # the state of this issue, not the --state of the listing: `--state all` holds open issues too
    [ "$(jq -r '.state' <<<"$row")" = OPEN ] || { echo "gate #$n: GROUP=skipped"; continue; }
    listed "$n" "$row" || { echo "⚠ #$n: $WHY" >&2; echo "gate #$n: GROUP=error"; continue; }
    machine_line "$n"; echo " GROUP=$GROUP"
    case "$REASONS" in *complexity-unparseable*|*complexity-deferral-marker*) raw="$raw$(printf '%s' "$COMPLEXITY_ERR" | raw_line "$n" complexity)"$'\n' ;; esac
    case "$REASONS" in *blocking-nonempty*) raw="$raw$(printf '%s' "$BLOCK_LINE" | raw_line "$n" blocking)"$'\n' ;; esac
  done 3<<<"$rows"
  [ -z "$raw" ] || printf 'raw<<<\n%s>>>raw\n' "$raw"
}

if [ "$MODE" = listing ]; then
  ANSWERS=$(mktemp) || { echo "FATAL: no temporary file could be made — no gate evaluated" >&2; exit 1; }
  trap 'rm -f "$ANSWERS"' EXIT
  listing; exit $?
fi
one "$N" || { echo "FATAL: gate #$N: $WHY" >&2; exit 1; }
if [ "$IMPLEMENTABLE" = 1 ] && { [ "$VEXIT" != 0 ] || [ "$TYPE" = meeting ]; }; then exit 3; fi
exit 0
