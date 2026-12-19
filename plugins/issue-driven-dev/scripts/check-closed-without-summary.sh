#!/usr/bin/env bash
# check-closed-without-summary.sh — retroactive audit for the direct-commit
# auto-close trap (#151). Classifies CLOSED issues by what their
# `## Closing Summary` marker looks like — issues with none may have been
# auto-closed by a commit / PR-body close keyword, bypassing the /idd-close gate
# (checklist / semantic / sister-sweep / residue / distribution-sync).
#
# Five destinations (#295, + `mentioned` in round 12) — this file is their
# NORMATIVE SOURCE:
#   missing    no heading-shaped line anywhere in any comment (RAW text)
#   present    such a line exists, but no comment leads with one, or the one that
#              does has nothing under it — UNVERIFIED
#   casing     a comment leads with it WITH content under it, non-canonical form
#   (quiet)    a comment leads with the canonical `## Closing Summary`, with
#              content under it
#
# Output: three sections, printed only when non-empty. MISSING and PRESENT both
# carry ⚠; only MISSING invites `--retroactive`. All-clear is a single ✓ line.
#
# No markdown parsing: the destructive gate turns on ABSENCE alone, so a quoted
# heading and a real one count the same. That under-reports on purpose — see the
# rationale above CLASSIFY.
#
# Advisory only in AUDIT mode — it ALWAYS exits 0 there.
#
# `--issue N` is the exception, and deliberately so. Audit mode reports to a
# human; `--issue N` guards `/idd-close --retroactive`, whose action is
# irreversible (it posts a second summary onto an issue that may already have
# one). A check that always exits 0 is not a check — the caller has to interpret
# prose, which is how seven rounds of work on this classifier stayed advisory
# while the destructive path went on deciding for itself.
#
# THIS MODE MAY VETO. IT MAY NOT PERMIT. (round 12)
#
# The two directions are not the same kind of statement:
#
#   "a marker IS here"      an OBSERVATION. The recogniser matched something.
#                           Wrong only by matching too much, and being wrong
#                           costs a missed remediation -- the cheap direction.
#
#   "a marker is NOT here"  an INFERENCE from a failure to recognise. Wrong
#                           whenever a real summary takes a shape the matcher
#                           cannot follow, and being wrong authorises an
#                           irreversible duplicate post -- the expensive one.
#
# Twelve consecutive verify rounds failed in the second direction and only the
# second. That is not a run of bad luck, it is the shape of the problem: "would
# a reader see a heading?" is a question about RENDERED output, the rendering
# function is many-to-one with unbounded preimage, and no matcher over source
# bytes can answer it in the negative. Round 10 replaced shape-matching with
# renderer-style normalisation and bought exactly one round -- normalisation is
# still a recogniser, and round 12 broke it with `## Clos<b>ing</b> Summary`
# (the tag-stripper writes a SPACE where a renderer concatenates) and with
# `## 結案摘要` (a summary hand-written in the language this repo is written in).
#
# So the power is split along the direction that is sound. What supplies the
# permit is the thing that can actually answer the question: a reader. See
# `idd-close --retroactive`, which must read the comment set itself and obtain
# human confirmation. This script only ever removes that option.
#
# Usage:
#   check-closed-without-summary.sh [--repo owner/repo] [--limit N] [--since YYYY-MM-DD]
#   check-closed-without-summary.sh --json-file <path>     # test / offline mode
#   check-closed-without-summary.sh --issue N [--repo …]   # single-issue VETO
#
# `--issue N` prints one JSON object and exits:
#   1   a marker WAS recognised (any class but `unrecognised`)  -> refuse
#   2   could not determine (not closed / truncated / fetch or  -> refuse
#       parse failure / no such issue / bad argument)
#   10  no marker was recognised. The veto did not fire. This is NOT permission
#       to post; it is the absence of a refusal. The caller still has to look.
#
# `authorises` is present on every reply and is the constant `false`. There is
# no input -- fixture, live, malformed or hostile -- for which this script exits
# 0 in gate mode. 10 rather than 0 is deliberate: a caller still reading
# "rc == 0 means go" breaks loudly instead of silently keeping the behaviour
# this contract exists to remove.
#
# The reported class is `unrecognised`, not `missing`. The old name asserted a
# fact the tool cannot establish, and prose written against it inherited the
# error -- that is how "0 才放行" came to be written down as a rule.
#
# Consumed by idd-list `--audit-closes`. The `## Closing Summary` heading is the
# same marker idd-list Step 3 keys on for phase inference.

set -u
# GitHub reads go through lib/gh-rest.sh (REST, porcelain field names): porcelain `gh repo view` /
# `gh issue view` / `gh issue list` are GraphQL, which Claude Code cloud sessions block (#416).
GH_REST="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/gh-rest.sh"

JSON_FILE=""
REPO=""
LIMIT=50
SINCE=""
DRY_RUN=0
GATE_ISSUE=""
# Whether `--issue` was PASSED, tracked separately from whether it has a value.
# Keying gate mode off `[ -n "$GATE_ISSUE" ]` meant `--issue ""` — which is what
# `--issue "$NUMBER"` expands to when NUMBER is unset — skipped the whole gate
# block and fell through to AUDIT mode, whose contract is to always exit 0. The
# caller read that 0 as "confirmed missing, go ahead and post". The validator's
# own `''` arm was unreachable for the same reason.
GATE_SEEN=0
GATE_ERR=""

# A MALFORMED command line must not become the advisory mode. That is not a
# style point -- it was the hole that survived round 12 with the whole
# architecture resting on it:
#
#   --issue=101          did not match the `--issue)` arm, fell to `*)`, and the
#                        run continued into AUDIT mode, which always exits 0.
#   --repo --issue 101   `--repo` took `--issue` as its VALUE, then `101` fell to
#                        `*)` -- again audit, again 0.
#
# So the file could still answer 0 while its own header claimed it never does.
# A caller that typed `--issue` was asking the gate a question, and audit's 0
# answers a different one.
#
# Three rules, each closing a different half of that:
#   1. every value-taking flag accepts BOTH spellings, `--flag v` and `--flag=v`;
#   2. `--issue` in ANY spelling sets GATE_SEEN BEFORE its value is validated,
#      so a malformed issue argument is refused BY THE GATE (exit 2) instead of
#      falling through to a mode that cannot refuse;
#   3. a value-taking flag REFUSES a value beginning with `-`, and an unknown
#      argument is fatal. A usage error is not an audit result, and exiting
#      non-zero on one cannot be misread as authorisation -- which is what makes
#      refusal the safe direction here.
usage_error() {   # $1 = message
  echo "✗ $1" >&2
  echo "  (a malformed command line is refused rather than run as an audit — see the header)" >&2
  [ "$GATE_SEEN" = 1 ] && gate_out "" "" false "$1" 2
  exit 2
}
need_value() {    # $1 = flag  $2 = candidate  $3 = 1 if attached with `=`
  if [ "$3" = 1 ]; then printf '%s' "$2"; return 0; fi   # --flag= is explicit, even if empty
  case "$2" in
    '')   usage_error "$1 needs a value" ;;
    -*)   usage_error "$1 needs a value, but the next argument is another flag ($2)" ;;
  esac
  printf '%s' "$2"
}
while [ $# -gt 0 ]; do
  # Split `--flag=value` once, up front, so every arm below sees one shape.
  ARG="$1"; ATTACHED=0; VAL=""
  case "$ARG" in
    --*=*) VAL="${ARG#*=}"; ARG="${ARG%%=*}"; ATTACHED=1 ;;
    *)     VAL="${2:-}" ;;
  esac
  # `shift 2` with only one argument left is a no-op in some shells, so a
  # trailing value-taking flag looped forever — the advisory contract promises
  # exit 0, and never exiting breaks it harder than any wrong verdict.
  case "$ARG" in
    --json-file) JSON_FILE=$(need_value --json-file "$VAL" "$ATTACHED") || exit 2
                 shift; [ "$ATTACHED" = 0 ] && [ $# -gt 0 ] && shift ;;
    # GATE_SEEN is set from the FLAG, before the value is looked at. `--issue=`
    # and a trailing `--issue` both belong to the gate, which can refuse them;
    # neither may leak into audit mode.
    --issue)     GATE_SEEN=1
                 GATE_ISSUE=$(need_value --issue "$VAL" "$ATTACHED") || exit 2
                 shift; [ "$ATTACHED" = 0 ] && [ $# -gt 0 ] && shift ;;
    --repo)      REPO=$(need_value --repo "$VAL" "$ATTACHED") || exit 2
                 shift; [ "$ATTACHED" = 0 ] && [ $# -gt 0 ] && shift ;;
    --limit)     LIMIT=$(need_value --limit "$VAL" "$ATTACHED") || exit 2
                 shift; [ "$ATTACHED" = 0 ] && [ $# -gt 0 ] && shift ;;
    --since)     SINCE=$(need_value --since "$VAL" "$ATTACHED") || exit 2
                 shift; [ "$ATTACHED" = 0 ] && [ $# -gt 0 ] && shift ;;
    --dry-run)   DRY_RUN=1; shift ;;   # gh mode: print the composed gh command + exit (offline introspection / test seam)
    # Print the whole leading comment block, however long it grows. The old
    # fixed range (2,16p) silently dropped Usage and the "ALWAYS exits 0"
    # promise the moment the header grew past line 16.
    # Help is not a verdict, and it must not be ANSWERED until the whole command
    # line has been read. `--issue 101 -h` used to print the header and exit 0
    # while the gate was armed -- the third exit-0 path in this parser, and the
    # one the other two fixes walked past. Acting on it in place only moved the
    # hole: `-h --issue 101` still exited 0, because -h was reached before
    # --issue had set GATE_SEEN. A flag whose meaning depends on another flag
    # cannot be handled where it appears.
    -h|--help)   WANT_HELP=1; shift ;;
    *)           usage_error "unknown argument: $ARG" ;;
  esac
done

if [ "${WANT_HELP:-0}" = 1 ]; then
  sed -n '2,/^$/p' "$0" | sed 's/^#\{1,\} \{0,1\}//'
  if [ "$GATE_SEEN" = 1 ]; then
    echo "✗ --help does not answer a gate question; drop --issue or drop --help" >&2
    exit 2
  fi
  exit 0
fi

# ── Veto mode plumbing (--issue N) ──
# One JSON object on stdout, and an exit code the caller cannot misread. Every
# path that recognised a marker, and every path that could not determine
# anything, refuses (1 / 2). The one remaining code is 10, which withholds the
# refusal without granting anything -- see the contract at the top of the file.
#
# `authorises` is hard-coded `false` here rather than passed in. A caller that
# wants to know whether it may post is asking the wrong component, and there is
# no argument that makes this function say otherwise.
gate_out() {  # $1=class-or-empty  $2=state-or-empty  $3=complete(true/false)  $4=error-or-empty  $5=exit code
  case "${5:-}" in
    0) echo "✗ internal: gate mode must never exit 0" >&2; exit 2 ;;
  esac
  jq -n --arg n "$GATE_ISSUE" --arg c "${1:-}" --arg s "${2:-}" \
        --argjson complete "${3:-false}" --arg e "${4:-}" \
    '{number: ($n | tonumber? // null),
      state: (if $s == "" then null else $s end),
      class: (if $c == "" then null else $c end),
      comments_complete: $complete,
      authorises: false,
      error: (if $e == "" then null else $e end)}'
  exit "$5"
}
if [ "$GATE_SEEN" = 1 ]; then
  # Validated before it is interpolated into an API path, and before anything
  # downstream compares it numerically. Gated on GATE_SEEN, not on the value:
  # an empty value is exactly the case that must be refused, and testing the
  # value here would skip the refusal for it.
  case "$GATE_ISSUE" in
    ''|*[!0-9]*) gate_out "" "" false "--issue expects an integer issue number" 2 ;;
  esac
fi

# ── Acquire issue JSON ──
if [ -n "$JSON_FILE" ]; then
  if [ ! -f "$JSON_FILE" ]; then
    [ -n "$GATE_ISSUE" ] && gate_out "" "" false "--json-file not found: $JSON_FILE" 2
    echo "✗ --json-file not found: $JSON_FILE" >&2; exit 0
  fi
  ISSUES_JSON=$(cat "$JSON_FILE")
  if [ -n "$GATE_ISSUE" ]; then
    # Narrow to the one issue. An offline payload carries whatever comments the
    # fixture author put there, so completeness is whatever the fixture says.
    ISSUES_JSON=$(printf '%s' "$ISSUES_JSON" \
      | jq --argjson n "$GATE_ISSUE" '[.[] | select(.number == $n)]' 2>/dev/null) \
      || gate_out "" "" false "could not read the offline payload" 2
    [ "$(printf '%s' "$ISSUES_JSON" | jq 'length' 2>/dev/null)" = "1" ] \
      || gate_out "" "" false "issue #$GATE_ISSUE is not in the payload" 2
  fi
else
  # Resolve repo: --repo flag → the IDD configuration of this repository (find-idd-config.sh, #830) → gh default repo.
  if [ -z "$REPO" ]; then
    REPO=$(bash "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/find-idd-config.sh" repo --configured); rc=$?
    if [ "$rc" -gt 1 ]; then   # it cannot be told which repository: another one would be checked
      [ -n "$GATE_ISSUE" ] && gate_out "" "" false "the IDD configuration cannot be read (see stderr)" 2
      echo "✗ the IDD configuration cannot be read (see above): not checked" >&2; exit 0
    fi
    # The global layer (#302). Nothing read it before: the walk-up only ever
    # checked `local.json` and the legacy name, so the CHANGELOG's claim that
    # the path was "already on the walk-up route, just recognise one more
    # filename" described a change that had not been made. It is made here.
    #
    # It is a LAST resort and it is not a repo boundary: `$HOME` is not a repo,
    # which is exactly why the file is named `global.json` rather than
    # `local.json` — the latter would make the walk-up read `$HOME` as one.
    if [ -z "$REPO" ] && [ -f "$HOME/.claude/.idd/global.json" ]; then
      REPO=$(jq -r '.default_github_repo // .github_repo // empty' \
               "$HOME/.claude/.idd/global.json" 2>/dev/null)
      [ -n "$REPO" ] && echo "note: repo resolved from the global layer ($REPO) — no repo-local config found." >&2
    fi
  fi
  if [ -n "$GATE_ISSUE" ]; then
    # Gate mode fetches ONE issue, and fetches its comments through REST with
    # --paginate rather than the nested `--json comments` connection. That is
    # not a preference: the nested form is hard-capped at the OLDEST 100, and a
    # closing summary is by construction the NEWEST comment. The audit path
    # repairs that after the fact; the gate simply never takes the broken road.
    GATE_REPO="$REPO"
    [ -z "$GATE_REPO" ] && GATE_REPO=$(bash "$GH_REST" repo-view --json nameWithOwner 2>/dev/null | jq -r '.nameWithOwner // empty' 2>/dev/null)
    [ -n "$GATE_REPO" ] || gate_out "" "" false "could not resolve the target repo" 2
    META=$(bash "$GH_REST" issue-view "$GATE_ISSUE" --repo "$GATE_REPO" --allow-pr --json number,title,state 2>/dev/null) \
      || gate_out "" "" false "could not fetch issue #$GATE_ISSUE from $GATE_REPO" 2
    # `gh ... | jq -s 'add // []'` in one pipeline was the #320 CRITICAL, found
    # independently by four lenses. This script sets `set -u` and nothing else,
    # so `if !` observed JQ's status — and `jq -s 'add // []'` exits 0 on empty
    # stdin, printing `[]`. A 403, a 5xx, or a `--paginate` leg dying halfway
    # was therefore INDISTINGUISHABLE from "this issue has no comments", and the
    # classifier answered `missing` — the sole authorisation for an irreversible
    # duplicate post. The partial case is the worse one and is not exotic:
    # --paginate streams OLDEST first, so a mid-pagination failure keeps the old
    # comments and drops the newest, which is by construction where a closing
    # summary lives.
    #
    # Two syscalls, two checks. gh writes to a file; ITS status is tested; only
    # then is the text parsed, and jq's failure is a separate refusal.
    CMTS_RAW=$(mktemp) || gate_out "" "" false "could not create a temp file" 2
    if ! gh api "repos/$GATE_REPO/issues/$GATE_ISSUE/comments" --paginate \
           --jq '[.[] | {body, author_association}]' >"$CMTS_RAW" 2>/dev/null; then
      rm -f "$CMTS_RAW"
      gate_out "" "" false "could not fetch the comments of #$GATE_ISSUE (network / auth / rate limit / partial pagination)" 2
    fi
    if ! CMTS=$(jq -s 'add // []' <"$CMTS_RAW" 2>/dev/null); then
      rm -f "$CMTS_RAW"
      gate_out "" "" false "the comment fetch returned unparseable JSON" 2
    fi
    rm -f "$CMTS_RAW"
    printf '%s' "$CMTS" | jq -e 'type == "array"' >/dev/null 2>&1 \
      || gate_out "" "" false "the comment fetch returned something that is not an array" 2
    ISSUES_JSON=$(printf '%s' "$META" | jq --argjson c "$CMTS" '[. + {comments: $c}]' 2>/dev/null) \
      || gate_out "" "" false "could not assemble the issue payload" 2
  else
  # REST through gh-rest (#416). `--closed-since` keeps issues closed on/after the date and the limit
  # counts the kept ones — the same set the old `--search "closed:>=DATE"` asked GitHub search for.
  GH_ARGS=(issue-list --state closed --json number,title,state,comments --limit "$LIMIT")
  [ -n "$REPO" ]  && GH_ARGS+=(--repo "$REPO")
  [ -n "$SINCE" ] && GH_ARGS+=(--closed-since "$SINCE")
  if [ "$DRY_RUN" = "1" ]; then
    # Print the composed invocation + exit (no network). Lets the test suite
    # assert repo-resolution + arg composition for the live branch (#151 verify).
    printf 'gh-rest.sh %s\n' "${GH_ARGS[*]}"
    exit 0
  fi
  # gh-rest exits 2 for a usage error (a --since that is not a date, a --limit that is not a number) and 1
  # for a GitHub failure; say which, or a typo reads as an outage. Still exit 0 — audit mode is advisory.
  GH_REST_ERR=$(mktemp) || { echo "note: could not create a temp file — audit skipped." >&2; exit 0; }
  ISSUES_JSON=$(bash "$GH_REST" "${GH_ARGS[@]}" 2>"$GH_REST_ERR"); GH_REST_RC=$?
  GH_REST_MSG=$(grep -v '^usage:' "$GH_REST_ERR" | tail -1); rm -f "$GH_REST_ERR"
  if [ "$GH_REST_RC" -eq 2 ]; then
    echo "note: the arguments were refused (--since '$SINCE', --limit '$LIMIT'): ${GH_REST_MSG:-usage error} — audit skipped." >&2
    exit 0
  elif [ "$GH_REST_RC" -ne 0 ]; then
    echo "note: reading the closed issues failed (auth / network / repo not reachable) — audit skipped." >&2
    exit 0
  fi

  # ── The acquisition layer truncates, and it truncates the wrong end ──
  #
  # `gh issue list --json comments` resolves the nested GraphQL connection as
  # `comments(first: 100)`. It is hard-capped, it does NOT paginate, and the 100
  # it returns are the OLDEST. Verified against a public repo, not assumed:
  #
  #   gh issue list -R microsoft/vscode --state closed --search "comments:>150" \
  #     --json number,comments --limit 3   ->  every row returns exactly 100
  #   gh api repos/microsoft/vscode/issues/301011 --jq .comments   ->  155
  #   first returned comment createdAt == REST comments?page=1 created_at  ->  oldest
  #
  # A closing summary is by construction the NEWEST comment, so on any issue past
  # 100 comments it is precisely the element guaranteed to be dropped — and the
  # classifier then sees no heading and says `missing`, the one class that invites
  # the irreversible `--retroactive`. Six verify rounds worked on the classifier
  # and none of them could have found this: it is not in the classifier.
  #
  # It also falsified this file's own normative definition. "NO line in ANY
  # comment" is a property the filter could not evaluate, because it never had
  # all the comments.
  #
  # Fix: re-fetch in full, per issue, but only for the issues that are actually
  # at the cap. `length >= 100` is the truncation signal.
  TRUNCATED=$(printf '%s' "$ISSUES_JSON" | jq -r '[.[] | select((.comments | length) >= 100) | .number] | .[]' 2>/dev/null)
  if [ -n "$TRUNCATED" ]; then
    RESOLVED_REPO="$REPO"
    [ -z "$RESOLVED_REPO" ] && RESOLVED_REPO=$(bash "$GH_REST" repo-view --json nameWithOwner 2>/dev/null | jq -r '.nameWithOwner // empty' 2>/dev/null)
    for n in $TRUNCATED; do
      # `gh api --paginate --jq` emits ONE JSON ARRAY PER PAGE, concatenated —
      # NOT one value. Verified against microsoft/vscode#301011 (155 comments):
      # the output fails to parse ("Extra data: line 2 column 1"), so --argjson
      # rejected it, jq died, ISSUES_JSON became empty, and the empty-payload
      # guard silently disabled the WHOLE audit on any repo containing a long
      # issue. `jq -s add` folds the pages into one array. (`--slurp` is not an
      # option here: gh refuses it together with --jq.)
      #
      # `.number` is validated as an integer first: it is fetched data, and it
      # is being interpolated into an API path.
      case "$n" in
        ''|*[!0-9]*) echo "note: skipping non-numeric issue id in re-fetch" >&2; continue ;;
      esac
      FULL=$(gh api "repos/$RESOLVED_REPO/issues/$n/comments" --paginate \
               --jq '[.[] | {body, author_association}]' 2>/dev/null | jq -s 'add // []' 2>/dev/null)
      # An empty/!valid result must NOT be treated as success: a partial re-fetch
      # that SHRINKS the comment set would route a real summary to `missing`.
      if [ -n "$FULL" ] && printf '%s' "$FULL" | jq -e 'type == "array" and length > 0' >/dev/null 2>&1; then
        # Refuse a re-fetch that returns FEWER comments than we already had —
        # that is a partial page, and swapping it in would delete evidence.
        ISSUES_JSON=$(printf '%s' "$ISSUES_JSON" \
          | jq --argjson full "$FULL" --argjson n "$n" '
              map(if (.number | tostring) == ($n | tostring)
                  then (if ($full | length) >= (.comments | length)
                        then .comments = $full
                        else .idd_comments_truncated = true end)
                  else . end)') || ISSUES_JSON=""
        [ -z "$ISSUES_JSON" ] && { echo "note: re-fetch merge failed — audit skipped, no conclusion drawn." >&2; exit 0; }
      else
        # Could not complete the fetch. Do NOT let a partial comment set decide
        # the destructive class: mark it so the classifier can never call it
        # `missing`. Same fail-safe direction as the malformed-JSON guard.
        ISSUES_JSON=$(printf '%s' "$ISSUES_JSON" \
          | jq --argjson n "$n" 'map(if .number == $n then .idd_comments_truncated = true else . end)')
        echo "note: issue #$n has more comments than one page and the full fetch failed — it will never be reported as missing." >&2
      fi
    done
  fi
  fi
fi

# Fail-safe: if the acquired payload is NOT valid JSON (e.g. gh returned 0 with a
# truncated stream / proxy HTML, or a hand-edited fixture is malformed), do NOT
# fall through to the filter and print a false "✓ all-clear" — that's the worst
# direction for a safety-net audit (false reassurance). Warn + exit, no verdict.
# In gate mode the same conditions must exit 2, not 0: `exit 0` there would
# read as "confirmed missing, go ahead and post".
if [ -z "$(printf '%s' "$ISSUES_JSON" | tr -d '[:space:]')" ]; then
  [ -n "$GATE_ISSUE" ] && gate_out "" "" false "issue payload is empty" 2
  echo "note: issue payload is empty — audit skipped, no conclusion drawn." >&2
  exit 0
fi
if ! printf '%s' "$ISSUES_JSON" | jq -e 'type == "array"' >/dev/null 2>&1; then
  [ -n "$GATE_ISSUE" ] && gate_out "" "" false "issue payload is not a JSON array" 2
  echo "note: issue payload is not a JSON array — audit skipped, no conclusion drawn." >&2
  exit 0
fi

# ── Classify: may a human be told "this issue was closed with no summary"? ──
#
# NORMATIVE SOURCE (#295). The prose consumers — idd-list `--audit-closes` and
# idd-close `--retroactive` — follow these definitions; when they disagree with
# this filter, this filter is right.
#
#   missing    NO line in ANY comment looks like a closing-summary heading.
#              This is the only class that invites `--retroactive`.
#   present    Such a line exists, but no comment LEADS with one. Printed with a
#              warning and an explicit "do NOT run --retroactive" — the tool has
#              established nothing about it beyond its existence.
#   casing     A comment leads with the heading in a non-canonical form
#              (different casing, indented, `##closing summary`, `_v2`, …).
#              Actionable, but the action is to normalise the heading.
#   (quiet)    A comment leads with the canonical `## Closing Summary`.
#              Printed nowhere, so the report stays quiet for compliant repos.
#
# WHY THE DESTRUCTIVE GATE ASKS ONLY ABOUT ABSENCE (the round-5 rewrite).
#
# `idd-close --retroactive` shares this marker as its PRECONDITION, so a false
# positive here is not noise — it posts a duplicate summary onto an issue that
# already has one. The two error directions therefore cost wildly different
# amounts: over-flagging is irreversible, under-flagging is a missed detection
# in a tool that is advisory and reactive by design.
#
# Rounds 1 through 4 tried to earn precision by parsing markdown in jq — fenced
# blocks, HTML comments, indented code, section bounds, indent caps. Each new
# mechanism grew its own one-way failure, and every one of them failed in the
# SAME direction: a real summary the parser could not follow became `missing`,
# the one class that authorises the irreversible action. Four verify rounds
# found nine such shapes (h2 subsections, a `~~~` line closing a ``` fence, an
# empty decoy heading before a real one, a one-line summary on the heading line,
# an unclosed fence, an unclosed HTML comment, a space+tab indent, …), and the
# list was still growing when the parser was removed.
#
# So the parser is gone. Absence is judged on RAW TEXT: any line, any comment,
# any indentation, blockquote markers allowed, case-insensitive. Nothing about
# fences, HTML comments or section structure can change the answer, because a
# quoted heading and a real one are treated alike — deliberately. The price is
# stated plainly: an issue whose ONLY mention of the marker is a quotation is no
# longer reported as missing. That is a missed detection, and it is the cheap
# direction.
#
# HOW FAR THAT ACTUALLY GOES — round 5 claimed here that the expensive direction
# was "unreachable by construction". That was FALSE, and every lens said so: the
# recogniser had simply become the new single point of failure, and an emoji-
# decorated h2, an h3, a setext heading and a non-breaking space all still routed
# real summaries to `missing`. Round 6 widened the recogniser and split it in two
# (see CLASSIFY), which closes those. The honest statement is narrower: the
# destructive class is reached only when NO line in any comment resembles the
# heading, and the recogniser is deliberately generous about what resembles it.
# It is not a proof, and the shapes it still misses are listed in the tests.
#
# ONE KNOWN BLIND SPOT, stated rather than fixed: only COMMENTS are fetched, so a
# summary someone wrote into the ISSUE BODY instead of a comment reads as
# missing. Writing it there is not the documented flow (idd-close posts a
# comment), and widening the fetch would change the contract idd-list mirrors --
# but the consequence lands on the destructive path, so it is recorded here and
# in the idd-close precondition rather than left for a seventh round to find.
#
# `casing` and `present` keep the information the old two-way marker threw away
# (10 of 43 closed issues in a real repo had drifted to `## Closing summary`),
# but neither authorises anything. `casing` additionally requires content under
# the heading, so it can state that the summary is there; `present` states
# nothing at all beyond existence.
#
# The recognisers deliberately have no trailing `\b`: `_` is a word character, so
# a word boundary would refuse `## closing summary_v2` — a plausible way to head
# a revised summary — and misfile a present summary as missing.
#
# THE TITLE AND NUMBER ARE UNTRUSTED DATA. The record below is `class\t#N  title`,
# parsed positionally downstream. Both delimiters are in-band, so a newline in a
# title forged a whole row — including into the section that invites the
# irreversible `--retroactive`. `sanitize` collapses control characters AND the
# non-Cc characters that can forge or reorder a visual row (U+2028/U+2029 line
# and paragraph separators, and the bidi overrides and isolates). It stops short
# of all of `\p{Cf}`: that would eat zero-width joiners and split emoji
# sequences in ordinary titles.
CLASSIFY='
  # NOTE: this jq program lives inside a single-quoted shell string, so it must
  # contain no apostrophe anywhere -- not even in a comment. Writing a real
  # apostrophe here silently closes the string and produces a bash syntax error
  # further down. For the same reason every escape below is written as text:
  # pasting a literal control character here once left two NUL bytes in this
  # file, which made GitHub serve it as a binary blob (the whole diff rendered
  # as "Binary file not shown") and made plain grep skip it in silence.
  #
  # TWO PREDICATES, NOT ONE (round 6). Rounds 1-5 used a single heading regex to
  # answer two questions whose SAFE DIRECTIONS ARE OPPOSITE, and round 5 failed
  # on exactly that: blockquote prefixes and unlimited indentation were added to
  # make the presence test permissive, the same regex then decided the lead test,
  # and a comment that merely QUOTED the heading was announced as "the summary is
  # there" with the warning glyph withheld. That is the round-1 defect restored.
  #
  #   present_re / bare_re   Q1: could a reader see a closing-summary heading
  #     ANYWHERE? Over-detecting withholds the destructive action, so these are
  #     deliberately permissive: any indentation, blockquote markers, one to six
  #     hashes (fullwidth included), any non-letter decoration between the hashes
  #     and the words -- emoji headings are this plugin house style, idd-comment
  #     ships six of them -- and non-breaking or ideographic spaces inside the
  #     phrase. `bare_re` additionally catches a line that is ESSENTIALLY JUST the
  #     phrase, which covers setext headings and bold pseudo-headings.
  #
  #   lead_re   Q2: does this comment LEAD with a real heading? Over-detecting
  #     exonerates an issue with a positive claim, so this one is strict: a
  #     genuine ATX heading, no blockquote prefix, at most three spaces of indent.
  #
  # Hash count is 1-6, not 1-2. Excluding h3 bought nothing -- a subsection like
  # `### Problem` does not contain the phrase -- while sending a summary written
  # at h3 straight to the destructive class.
  # HTML_PFX: a run of inline HTML that renders to nothing visible before the
  # heading. GitHub renders `<!-- marker --> ## Closing Summary` and
  # `<a name="x"></a>## Closing Summary` exactly like a bare heading, but every
  # recogniser here starts by demanding a hash, so both went to `missing`.
  #
  # The first is the sharp one. The fixtures already carry `## Closing Summary
  # <!-- idd:closing-summary -->` (marker AFTER, #115) and the marker on its own
  # line (#121). Marker BEFORE the heading on the same line is the third
  # arrangement of the same three tokens — and it is the one that authorises a
  # duplicate post. Two of three arrangements were covered; the third was not,
  # which is what "we enumerated the shapes" is worth without someone else
  # checking.
  # Whitespace is allowed only AFTER an HTML tag, never on its own. The first
  # cut had a bare space/tab alternative at the top level, which quietly relaxed
  # the three-space indent cap in lead_re: a space+tab indent (fixture #129)
  # started matching, and a shape that must stay in the advisory bucket was
  # promoted to `casing` -- a positive claim. Widening one predicate loosened a
  # different guarantee two definitions away.
  #
  # NOTE the wording above avoids the apostrophe. This jq program lives inside a
  # single-quoted shell string; the file header says so, and the first version of
  # this very comment wrote "lead_re" with a possessive apostrophe, closed the
  # string, and turned 44 assertions red at once. The warning was three hundred
  # lines up and still did not survive contact.
  # An explicit whitelist of INLINE tags that render to nothing visible. The
  # first cut used `<[a-zA-Z/][^>]*>` -- any tag at all -- which also swallowed
  # `<blockquote>`, `<pre>`, `<img>` and CommonMark autolinks. Consequence,
  # reproduced: `<blockquote>## Closing Summary` reached `casing`, announcing a
  # pure QUOTATION as a real summary. That is round 5 restored, in the strict
  # predicate, which is the mirror direction the brief warned about.
  def html_pfx: "(?:(?:<!--(?:.|\n)*?-->|</?(?:a|span|sup|sub|small|font|kbd|b|i|em|strong)(?:[ \t][^>]*)?>)[ \t]*)*";
  def present_re: "^[ \t>]*" + html_pfx + "[#\\x{FF03}]{1,6}[^\\p{L}\\p{N}]*closing[\\s\\x{00A0}\\x{200B}\\x{3000}]+summary";
  # Raw HTML headings. GitHub renders <h2>…</h2> and the <summary> of a
  # <details> block as visible headings; nothing here looked for either.
  def html_re: "^[ \t>]*" + html_pfx + "<(?:h[1-6]|summary)[^>]*>[^\\p{L}\\p{N}]*closing[\\s\\x{00A0}\\x{200B}\\x{3000}]+summary";
  # Two forms. (a) a line that is ESSENTIALLY JUST the phrase — setext titles,
  # bare title lines. The trailing anchor is what keeps ordinary prose ("I forgot
  # the closing summary, sorry") out of THIS predicate. It no longer keeps such
  # prose out of the refusal, and the sentence that used to be written here --
  # that those issues "must stay flagged", measured at 5 of 9 in a real repo --
  # became false the moment the round-10 mention backstop landed, and then sat
  # 165 lines away from the code contradicting it for two rounds. Those issues
  # now classify `mentioned`: still refused, but named for what was actually
  # observed rather than reported as carrying a marker. The requirement behind
  # the old sentence -- that a prose mention must not be mistaken for a summary
  # -- is met by the class, not by this anchor. (b) an EMPHASISED heading, which
  # may carry a tail — the `$`
  # anchor alone sent `**Closing Summary** - fixed the parser` to `missing`.
  def bare_re:    "^[ \t>]*[^\\p{L}\\p{N}]*closing[\\s\\x{00A0}\\x{200B}\\x{3000}]+summary[^\\p{L}\\p{N}]*$";
  def emph_re:    "^[ \t>]*(\\*\\*|__|\\*|_)[^\\p{L}\\p{N}]*closing[\\s\\x{00A0}\\x{200B}\\x{3000}]+summary";
  # The strict predicate does NOT get html_pfx, and the reason is a fact about
  # CommonMark rather than a judgement call: an ATX heading must begin the line.
  # `<!-- x --> ## Closing Summary` and `<a name="cs"></a>## Closing Summary`
  # render as PARAGRAPHS, not headings -- verified with markdown-it, not assumed.
  # Adding html_pfx here made the strict predicate promote a non-heading to
  # `casing`, which asserts "the summary is there". Widening the strict half is
  # how round 5 broke, and it was done again here one round after writing that
  # sentence down. present_re / html_re keep the prefix: over-detecting THERE
  # only withholds the destructive action.
  def lead_re:    "^ {0,3}#{1,6}[^\\p{L}\\p{N}]*closing[\\s\\x{00A0}\\x{200B}\\x{3000}]+summary";
  # Control characters are structural here (record + field delimiters) and can
  # also repaint a terminal; U+2028/U+2029 and the bidi controls can forge or
  # reorder a row in any renderer that honours them. One substitution covers all.
  #
  # U+200C ZWNJ and U+200D ZWJ are deliberately NOT in the class: they are
  # letter-joining controls in Persian and the Indic scripts, and ZWJ is what
  # holds an emoji sequence together -- stripping it splits a woman-technologist
  # into two people. Neither can forge or reorder a row, which is what this
  # substitution is for. The first cut wrote the range 200B-200F and did exactly
  # that damage.
  #
  # POSIX class names, not a numeric escape range: Oniguruma does not read the
  # backslash-u form inside a jq string, so a range written that way silently
  # degrades into the literal range 0 to u and eats most of the alphabet. It was
  # caught only because every fixture title came back as fragments.
  # ── Why the destructive class stopped being shape-based (round 10) ──
  #
  # Ten consecutive rounds ended the same way: a real closing summary that the
  # recogniser could not follow landed in `missing`, the one class that
  # authorises an irreversible duplicate post. Each round added the shapes the
  # last round missed. Round 10 found seven more, every one of which GitHub
  # renders as a visible "Closing Summary" heading:
  #
  #   ## **Closing** Summary          emphasis INSIDE the phrase
  #   ## 結案摘要 / Closing Summary    any letter before the word
  #   ## Closing&nbsp;Summary         the entity, not the decoded character
  #   <b>Closing Summary</b>          HTML emphasis (the markdown twin IS caught)
  #   <strong>...</strong>            same
  #   <h2\n id="cs">...</h2>          attributes wrapped across lines
  #   <h2 title="a>b">...</h2>        an attribute containing a close bracket
  #
  # The pattern is not "we forgot some shapes". Asking "would a reader see a
  # heading?" is a question about RENDERED OUTPUT, and matching source bytes
  # cannot answer it: the rendering function is many-to-one and its preimage is
  # unbounded. Another enumeration buys another round.
  #
  # So the destructive class no longer turns on heading SHAPE. It turns on
  # whether the two words appear at all, in text normalised the way a renderer
  # would flatten it. To be wrongly authorised now, a real summary would have to
  # contain neither word adjacent anywhere in any comment -- which a
  # template-generated summary cannot.
  #
  # The price, stated: strictly more `present`, strictly fewer `missing`, i.e.
  # more missed remediations. That is the cheap direction, chosen deliberately.
  # The audit output keeps its shape-based richness for REPORTING;
  # only the gate-authorising class is decided this way.
  def entity_decode:
    gsub("&nbsp;"; " ") | gsub("&#160;"; " ") | gsub("&#[xX]0*[aA]0;"; " ")
    | gsub("&amp;"; "&") | gsub("&lt;"; "<") | gsub("&gt;"; ">") | gsub("&quot;"; " ");
  # Tag stripping does NOT need to be a correct parser: whatever survives, the
  # two-token test below still sees the words. `<h2 title="a>b">` strips
  # imperfectly and the phrase is still found.
  def normalise:
    (. // "") | entity_decode | gsub("<[^>]*>"; " ") | ascii_downcase
    | gsub("[^a-z0-9]+"; " ");
  # TWO passes, because `normalise` maps a tag to a SPACE while a renderer
  # CONCATENATES. `Clos<b>ing</b> Summary` renders `Closing Summary` and
  # normalises to `clos ing summary`, so the spaced test misses it; the de-spaced
  # one collapses every separator and finds `closingsummary`. Same for an
  # undecoded `&#32;`, a soft hyphen, or emphasis inside a word.
  #
  # This can only move an issue TOWARD the veto, never away from it, which is why
  # it is safe to be generous: over-matching costs a missed remediation, and this
  # script can no longer authorise anything.
  def mentions_marker:
    (normalise | test("closing +summary"))
    or (normalise | gsub("[^a-z0-9]+"; "") | test("closingsummary"));
  def sanitize:
    (. // "")
    | gsub("[[:cntrl:]\\p{Zl}\\p{Zp}\\x{061C}\\x{200B}\\x{200E}\\x{200F}\\x{202A}-\\x{202E}"
           + "\\x{2060}-\\x{2064}\\x{2066}-\\x{2069}\\x{FEFF}\\x{E0000}-\\x{E007F}]"; " ")
    | gsub(" +"; " ");
  # The first line a reader actually sees: blank lines and whole-line HTML
  # markers are skipped, because this plugin mandates a marker on line 1 for
  # machine-locatable comments (references/dashboard-comment.md), and a leading
  # marker must not demote a byte-perfect summary.
  # ONE notion of "a line a reader sees", used by BOTH the lead test and the
  # content test. They used to disagree: lead_line skipped whole-line HTML
  # markers, lead_has_content did not, so an HTML comment counted as the summary
  # under a heading. `## Closing Summary` + `<!-- TODO -->` read as compliant --
  # printed in NO section at all, and --retroactive refuses it too -- which is
  # the silencing channel the content test was added to close, reopened one
  # level down. A blank line and an invisible line are the same thing to a
  # reader, so they are the same thing here.
  #
  # Only SINGLE-LINE HTML comments are recognised, deliberately. Spanning ones
  # need the fence/comment state machine that rounds 1-4 removed, and the
  # residual error is on the cheap side: it hides an issue rather than
  # authorising a duplicate post.
  # A line is invisible when it renders to nothing: blank, or made up ENTIRELY of
  # HTML comments and whitespace. The second half has to state what the line may
  # CONTAIN, not merely that it starts with `<!--` and ends with `-->`.
  #
  # It used to say `^[ \t]*<!--.*-->[ \t]*$`, and `.*` is greedy: on
  # `<!-- a --> <blockquote><!-- b -->` it runs from the FIRST `<!--` to the LAST
  # `-->` and swallows the visible element between them. The quotation`s opening
  # tag became invisible, the heading below it became the lead line, and a pure
  # quotation classified as `compliant` -- the one class that prints in no
  # section at all, so the issue went silent AND `--retroactive` refused it.
  #
  # Non-greedy is NOT the fix, which is worth recording because it is the first
  # thing anyone will try: `<!--.*?-->[ \t]*$` matches the same line, because the
  # `$` forces the lazy quantifier to keep extending until the tail is blank.
  # The tempered dot `(?:(?!-->).)*` is what makes each comment stop at its OWN
  # terminator; the `+` then requires everything else on the line to be another
  # comment or whitespace. (Lookahead verified against this jq`s Oniguruma, not
  # assumed -- see the control fixture #192.)
  def invisible_line:
    test("^[ \t]*$") or test("^[ \t]*(?:<!--(?:(?!-->).)*-->[ \t]*)+$");
  def lead_line:
    ((. // "") | split("\n"))
    | map(select(invisible_line | not))
    | (first // "");
  # Oniguruma anchors ^ to the START OF THE STRING, not to each line -- verified,
  # not assumed. Lines are therefore split explicitly; relying on the anchor
  # would have sent every marker that is not on line 1 to missing, which is the
  # failure this rewrite exists to make unreachable.
  def has_heading_anywhere:
    ((. // "") | split("\n"))
    | any(test(present_re; "i") or test(bare_re; "i") or test(emph_re; "i") or test(html_re; "i"));
  # Does anything non-blank follow the lead line? A heading with nothing under it
  # is not a summary, and letting it read as compliant made such an issue
  # INVISIBLE -- printed in no section at all, while --retroactive also aborts on
  # it. Anyone who can comment could silence a closed issue permanently by
  # posting a bare heading. It now lands in `present`: visible, authorising
  # nothing.
  # Markup removal for the CONTENT test. Deliberately not a parser: every branch
  # REMOVES, none interprets, so an input this does not understand ends up with
  # LESS surviving text rather than more -- the safe direction for a predicate
  # whose positive answer silences an issue.
  #
  # NO APOSTROPHE anywhere in here, including comments: CLASSIFY lives inside a
  # single-quoted shell string and one apostrophe ends it. That has cost this
  # file a full red suite once already.
  #
  # KNOWN RESIDUE, stated: an attribute quoted with apostrophes rather than
  # double quotes is not handled, because writing that alternative would need
  # the character this program cannot contain. It fails toward MORE surviving
  # text, i.e. toward claiming content -- the expensive direction -- so it is
  # recorded here rather than left to be rediscovered.
  def strip_markup:
    gsub("<!--(?:(?!-->)(?:.|\n))*-->"; " ")
    | gsub("<[a-zA-Z/!](?:[^>\"]|\"[^\"]*\")*>"; " ")
    | gsub("<[^>]*$"; " ")
    | gsub("&[a-zA-Z][a-zA-Z0-9]*;|&#[0-9]+;|&#[xX][0-9a-fA-F]+;"; " ");
  def lead_has_content:
    ((. // "") | split("\n")) as $l
    | ([range(0; $l | length) | select($l[.] | invisible_line | not)] | first) as $k
    | if $k == null then false
      else
        # Content is either something non-blank on a LATER line, or something
        # substantive left on the heading line once the heading itself is
        # removed -- a one-line summary such as
        # `## Closing Summary: fixed the parser, suite green` is a summary.
        # The first cut asked whether the lead line contained a 20-character
        # unbroken run, which no ordinary sentence has; it failed that exact
        # fixture.
        # "Content" means letters or digits, not merely non-space. Asking for
        # non-space let three dots stand in for a summary, which re-opened the
        # silencing channel this check exists to close: anyone who can comment
        # could post `## Closing Summary` + `...` and remove a closed issue from
        # the audit permanently.
        # Later lines are filtered through the SAME visibility rule as the lead
        # line before being counted -- see `invisible_line`.
        # `strip_markup` runs first, and it removes GENEROUSLY on purpose.
        #
        # This predicate decides whether to make a POSITIVE claim (`compliant` /
        # `casing`), and a wrong positive makes the issue vanish from the audit
        # entirely -- `compliant` prints in no section. So it must require
        # evidence of content, not the absence of evidence of emptiness.
        # Anything that might be markup goes; what survives has to be real text.
        # Over-removing costs a demotion to `present`, which is advisory and
        # authorises nothing -- the cheap direction.
        #
        # Three shapes reached `compliant` before, each one layer below where
        # the previous fix stopped looking:
        #   <span></span>            letters in the TAG NAME (fixed round 12)
        #   &nbsp;                   letters in an ENTITY, no tag to strip
        #   <span title=">abc">      `<[^>]*>` stops at the quoted bracket
        #   <span abc                no closing bracket at all
        (($l[($k + 1):] | map(select(invisible_line | not))
            | any(strip_markup | test("[\\p{L}\\p{N}]")))
         or ($l[$k] | sub(present_re; ""; "i") | strip_markup
             | test("[\\p{L}\\p{N}].*[\\p{L}\\p{N}]")))
      end;
  # Five destinations, in order. NONE of them authorises anything any more —
  # round 12 removed the power of this file to permit, so the last one is merely
  # class in which the veto does not fire. The sentence that used to stand here
  # ("only the LAST one authorises anything") described the contract this file
  # was rewritten to abolish, and survived the rewrite that abolished it.
  #
  # The canonical test comes first so that `## Closing Summary (retroactive - ...)`
  # -- the heading this very skill writes when it remediates -- stays quiet
  # instead of being claimed by the casing branch. That is what makes
  # `--retroactive` idempotent.
  #
  # Known and accepted: a lead line of `## Closing Summary (draft, do not use)`
  # also reads as compliant and so is reported nowhere. Bounding the heading tail
  # is exactly the kind of parsing this rewrite removed, and the residual error
  # is a missed detection, not a duplicate post.
  #
  # `state` absent or null now reads as NOT closed. It used to default to CLOSED,
  # which was the one default in the file leaning toward the destructive action.
  .[]
  | select(((.state // "") | ascii_upcase) == "CLOSED")
  | . as $i
  # WHO wrote it. The classifier used to read every body and ask nothing about
  # its author, so anyone able to comment could move an issue between classes:
  # two words in a question made it `mentioned` (the gate then refuses forever),
  # and a posted heading with a line under it made it `compliant` (the issue
  # leaves the audit entirely). The audit is about whether THE PROJECT recorded
  # a closing summary; an outside comment is evidence about that commenter.
  #
  # Affordable only because of round 12: before it, discarding comments pushed
  # issues toward the class that AUTHORISED a destructive post. Now the same
  # movement lands on `unrecognised`, which authorises nothing.
  #
  # A MISSING association counts as trusted. Offline payloads and older fixtures
  # carry no such field, and refusing them would silently reclassify every issue
  # in a test corpus. Stated rather than hidden: the filter binds on the live
  # path, where the field is always present — spelled `authorAssociation` by
  # gh-rest (audit) and `author_association` by the REST fetch of the gate; both
  # are read (the audit read only the second, so the filter never bound there —
  # #416 final review). No apostrophes in this comment: it sits inside a
  # single-quoted jq program.
  | [$i.comments[]?
     | select((.author_association // .authorAssociation // "OWNER") as $a
              | $a == "OWNER" or $a == "MEMBER" or $a == "COLLABORATOR"
                or ($a | test("BOT"; "i")))
     | .body // ""] as $bodies
  | (if   ($bodies | any((lead_line | startswith("## Closing Summary")) and lead_has_content))
                                                                        then "compliant"
     elif ($bodies | any((lead_line | test(lead_re; "i")) and lead_has_content))
                                                                        then "casing"
     elif ($bodies | any(has_heading_anywhere))                         then "present"
     # A comment set we know is incomplete can never justify the destructive
     # class: absence of evidence is not evidence of absence when the evidence
     # was truncated at the fetch. Falls to `present`, which authorises nothing.
     elif ($i.idd_comments_truncated == true)                           then "present"
     # Shape-independent backstop. Everything above is about where a heading
     # sits; this is only about whether the words are there at all, after the
     # text has been flattened the way a renderer would flatten it.
     # A recognised heading and a bare mention are different observations, and
     # folding them together made two lines lie: the audit said a heading exists,
     # and the gate said the issue "already carries a closing-summary marker".
     # Neither is true of `I forgot the closing summary, sorry`. Its own class:
     # still refuses -- a missed remediation is the cheap direction -- but
     # refuses while naming what was actually observed.
     elif ($bodies | any(mentions_marker))                              then "mentioned"
     # The audit label stays `missing` on purpose: this is the REPORTING side,
     # where the cost of the name is a reader mistaking "not recognised" for
     # "proven absent" — annoying, not destructive. The GATE renames it to
     # `unrecognised`, because there the name was being read as authorisation.
     # Recorded here so the difference reads as a decision, not a leftover.
     else "missing" end) as $class
  | "\($class)\t#\($i.number | tostring | sanitize)  \($i.title | sanitize)"
'
# jq errors must NOT become a false all-clear: stderr is captured and a non-zero
# exit aborts with a note instead of printing "✓ nothing missing" over a filter
# that died halfway (the same fail-safe direction as the malformed-JSON guard).
JQ_ERR=$(mktemp "${TMPDIR:-/tmp}/csw_jq_err.XXXXXX") || JQ_ERR=""
if ! CLASSIFIED=$(printf '%s' "$ISSUES_JSON" | jq -r "$CLASSIFY" 2>"${JQ_ERR:-/dev/null}"); then
  echo "note: classification filter failed — audit skipped, no conclusion drawn." >&2
  # jq may quote the offending INPUT in its message, so treat this text as
  # untrusted and cap the volume.
  #
  # WHAT THIS ACTUALLY STRIPS, stated precisely because the comment used to
  # claim more than the code did: ASCII control characters, and nothing else.
  # `tr` under LC_ALL=C works on BYTES, so it cannot see U+202E, U+2028 or the
  # bidi isolates — they are multi-byte, and deleting their bytes individually
  # would corrupt the surrounding UTF-8. Only `sanitize` (inside CLASSIFY) has
  # the Unicode-aware version, and this path is precisely the one where CLASSIFY
  # did not run.
  #
  # Whether that gap is reachable was measured, not assumed: three payloads
  # (U+202E, U+2028, ESC) planted where a bare string reaches `.state` produce
  # `Cannot index string with string ("state")` on jq 1.7 — the value is NOT
  # echoed, so nothing attacker-controlled arrives here at all. Recorded as a
  # clean negative rather than fixed: a Unicode-aware scrub would mean a second
  # copy of the character class, and a divergent copy of a safety definition is
  # the failure mode this file has the longest history with. If a jq that does
  # echo the value ever shows up, this is the line to change.
  [ -n "$JQ_ERR" ] && LC_ALL=C tr -d "\000-\010\013\014\016-\037\177" < "$JQ_ERR" \
    | head -5 | sed "s/^/      jq: /" >&2
  [ -n "$JQ_ERR" ] && rm -f "$JQ_ERR"
  [ -n "$GATE_ISSUE" ] && gate_out "" "" false "classification filter failed" 2
  exit 0
fi
[ -n "$JQ_ERR" ] && rm -f "$JQ_ERR"

# ── Gate verdict ──
# CLASSIFY only emits a row for issues whose state is CLOSED, so an empty result
# here means "not closed" — which is not a retroactive case at all, and is
# exactly the state in which posting a second summary would be worst.
if [ -n "$GATE_ISSUE" ]; then
  GATE_STATE=$(printf '%s' "$ISSUES_JSON" | jq -r '.[0].state // ""' 2>/dev/null)
  GATE_TRUNC=$(printf '%s' "$ISSUES_JSON" | jq -r 'if .[0].idd_comments_truncated == true then "true" else "false" end' 2>/dev/null)
  GATE_CLASS=$(printf '%s\n' "$CLASSIFIED" | awk -F'\t' 'NF { print $1; exit }')
  [ -n "$GATE_CLASS" ] || gate_out "" "$GATE_STATE" false \
    "issue #$GATE_ISSUE is not CLOSED — not a retroactive case" 2
  if [ "$GATE_TRUNC" = "true" ]; then
    gate_out "$GATE_CLASS" "$GATE_STATE" false \
      "the comment set is known to be incomplete — absence proves nothing" 2
  fi
  case "$GATE_CLASS" in
    # No marker recognised. Reported as `unrecognised`, exit 10, and the error
    # field says what the caller still owes -- because this is the branch whose
    # old spelling (`missing`, exit 0) was read as permission for twelve rounds.
    missing) gate_out unrecognised "$GATE_STATE" true \
               "no closing-summary marker was recognised. This is NOT authorisation to post: read the comment set and obtain human confirmation first" 10 ;;
    # `mentioned` refuses like the rest, but the message must not claim a marker
    # exists -- for this class none was recognised, and a refusal that
    # misdescribes what it found sends the reader looking for something else.
    mentioned) gate_out mentioned "$GATE_STATE" true \
               "the phrase appears in the comments but no closing-summary heading was RECOGNISED — which is either a prose mention or a heading shape this tool cannot follow, and it does not tell them apart. Refusing: read the comments and, if the summary really is absent, write one by hand rather than letting a tool post over what may be there" 1 ;;
    *)       gate_out "$GATE_CLASS" "$GATE_STATE" true \
               "class is $GATE_CLASS — this issue already carries a closing-summary marker" 1 ;;
  esac
fi

pick() { printf '%s\n' "$CLASSIFIED" | awk -F'\t' -v c="$1" '$1 == c { print $2 }'; }

MISSING=$(pick missing)
CASING=$(pick casing)
PRESENT=$(pick present)
MENTIONED=$(pick mentioned)

if [ -z "$MISSING" ] && [ -z "$CASING" ] && [ -z "$PRESENT" ] && [ -z "$MENTIONED" ]; then
  echo "✓ No closed issue is missing a ## Closing Summary (within the scanned window)."
  exit 0
fi

if [ -n "$MISSING" ]; then
  echo "MISSING — no closing-summary heading appears anywhere in the comments (possible auto-close-trap bypass; remediate: idd-close --retroactive #N):"
  printf '%s\n' "$MISSING" | sed 's/^/  ⚠ /'
  echo ""
fi

# PRESENT keeps the ⚠ and says plainly that nothing was established. The heading
# exists somewhere but no comment leads with one, and this audit deliberately no
# longer tries to tell a real summary from a quoted one — four rounds of trying
# produced nine ways to misjudge it, every one of them routing a real summary to
# MISSING. A human decides here; the tool only points.
if [ -n "$PRESENT" ]; then
  echo "PRESENT (unverified) — nothing was established here. Either a closing-summary heading exists but no comment leads with one (real summary or quotation: not determined), or the comment set could not be read in full. Inspect by hand; do NOT run --retroactive on the strength of this line:"
  printf '%s\n' "$PRESENT" | sed 's/^/  ⚠ /'
  echo ""
fi

if [ -n "$MENTIONED" ]; then
  echo "MENTIONED — the phrase is in the comments, but no closing-summary heading was RECOGNISED. Two different situations land here and this class does not tell them apart: ordinary prose (\"I forgot the closing summary\"), and a real heading in a shape the recognisers cannot follow (a <details><summary>, a heading inside a visible element). Read the comments; if there really is no summary, write one by hand. --retroactive will refuse either way:"
  printf '%s\n' "$MENTIONED" | sed 's/^/  ⚠ /'
  echo ""
fi

# CASING says "non-canonical form", not "cased differently": the class also
# covers a heading indented one to three spaces, whose casing is perfectly
# correct. Naming the wider thing after its commonest member told the reader to
# fix something that was not wrong. No ⚠ — the summary is where it should be and
# only the heading needs normalising.
if [ -n "$CASING" ]; then
  echo "CASING — a comment leads with the heading and has content under it, but the heading is not canonical (casing, indentation, or a suffix like _v2). Normalize the heading — do NOT run --retroactive:"
  printf '%s\n' "$CASING" | sed 's/^/    /'
  echo ""
fi

echo "(advisory — legacy / pre-IDD / GitHub-UI-closed issues are expected under MISSING; narrow with --since / --limit)"
exit 0
