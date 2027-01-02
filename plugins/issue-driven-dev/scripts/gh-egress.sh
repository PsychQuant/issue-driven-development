#!/usr/bin/env bash
# gh-egress.sh — the single deterministic choke-point wrapper for GitHub issue
# and pull request egress (PsychQuant/issue-driven-development#202, openspec change
# add-privacy-scrubbing-gate, design D2).
#
# WHY THIS EXISTS
#   Every IDD skill dispatches AI-drafted issue bodies to GitHub via
#   `gh issue create|comment|edit`. Past the egress boundary the content is
#   public / notified / unrecoverable. Detection of private identifiers is an
#   LLM SEMANTIC self-review (design D1 — no regex denylist, no name-detector).
#   But "did the self-review actually run?" cannot be left to the AI remembering
#   across 12 sites / long context / unattended /loop. This wrapper makes the
#   EXISTENCE of the gate deterministic while leaving the CONTENT of detection to
#   the LLM. All egress routes through here instead of raw `gh issue ...`.
#
# WHAT IT DOES (and ONLY this — design D2)
#   (a) Enforce the self-review attestation. The calling skill, after running the
#       privacy self-review (rules/privacy-scrubbing.md) and resolving the
#       repo-visibility strictness level, passes `--scrub-attested <level>`.
#       Missing / invalid attestation → REFUSE dispatch (non-zero exit). This
#       guarantees the step EXISTS; it does not pretend to guarantee the
#       judgment was correct (that is the LLM's + the ENFORCE block-with-diff's
#       job — see rules/privacy-scrubbing.md).
#   (b) A tiny mechanical LAST-RESORT net catching ONLY 5 MECHANICAL items, as
#       belt-and-suspenders for an LLM miss:
#         1. an absolute macOS home path `/Users/<name>`
#         2. verbatim `~/.claude.json` content (a project-path string copied out
#            of the user's actual ~/.claude.json `projects` object). The bare
#            filename token is PUBLIC (Anthropic docs) and deliberately NOT
#            matched — content is the secret, not the name (#203 item 1).
#         3. an unattested raw @login mention token (#117)
#         4. reply layer-3 tier floor (#272): `type=reply` + `points-from=user-pasted`
#            token substrings at attested `light`
#         5. an email address or a Message-ID header (#355), local sessions: refused at
#            `enforce`, sent with a warning at `warn` and `light`; `--email-attested`
#            names what the person confirmed
#       Items 1-3 are LEVEL-INDEPENDENT zero-tolerance nets (fire even at LIGHT:
#       absolute leaks / irreversible notifications). Item 4 is LEVEL-DEPENDENT
#       (fires only at `light`) — a tier-floor attestation check, not a content
#       leak: the same body dispatches at warn/enforce. Item 5 is LEVEL-DEPENDENT too.
#
# WHAT IT MUST NOT DO
#   No semantic pattern matching. No maintained denylist. No name detection. The
#   semantic breadth of "is this private?" is 100% the LLM self-review's job
#   (design D1). Expanding this net beyond these literal items requires a
#   separate openspec change (spec: "net does not grow into semantic matching").
#
# ATTESTATION FORMAT — Open Question Q1 resolution (chosen at apply time)
#   Mechanism (a) from design.md Q1: a REQUIRED flag `--scrub-attested <level>`
#   whose value is the resolved gate strictness (`enforce` | `warn` | `light`).
#   Rationale: encoding the resolved LEVEL (not a bare boolean/magic token) means
#   the caller cannot attest without having run the repo-visibility
#   classification that produces the level — so the attestation proves the whole
#   Step-0.6 gate ran, not merely that some flag was appended. The flag is
#   per-call (not an env var) so it cannot be left globally set and silently
#   satisfy every future dispatch. The level is informational to the wrapper (the
#   mechanical net is level-independent); ENFORCE/WARN/LIGHT behavior differences
#   live in the LLM layer, upstream of dispatch.
#
# USAGE
#   gh-egress.sh <create|comment|edit> [gh issue <verb> args...] \
#   gh-egress.sh edit-comment <comment-id> --repo owner/repo --body-file <f> \   # #273: comment-PATCH surgery, all nets apply
#                --scrub-attested <enforce|warn|light>
#   gh-egress.sh pr-create --repo owner/repo --title <t> --body <b>|--body-file <f> --base <branch> --head <branch> [--draft] \
#                --scrub-attested <enforce|warn|light>                            # #832: a pull request's title and body
#   gh-egress.sh pr-edit <number|URL> --repo owner/repo [--title <t>] [--body <b>|--body-file <f>] \
#                --scrub-attested <enforce|warn|light>                            # #832: every net applies, as for an issue
#
#   The arguments are `gh issue <verb>` arguments, but dispatch goes through the
#   GitHub REST API (`gh api`, via lib/gh_egress_rest.py) in every environment:
#   porcelain `gh issue …` is GraphQL, which Claude Code cloud sessions block
#   (#416, capability cloud-session-runtime). On success stdout is exactly one URL
#   line — the issue URL for ordinary create / edit, the comment URL for comment — so
#   callers that capture `URL=$(... )` are unaffected. Supported flags:
#     create   --repo/-R --title/-t --body/-b --body-file/-F --label/-l --assignee/-a --milestone/-m [--intake-receipt ID:ID:REQUEST:DIGEST]
#     comment  <issue|URL> --repo/-R --body/-b --body-file/-F
#     edit     <issue|URL> --repo/-R --title/-t --body/-b --body-file/-F --add-label --remove-label
#              --add-assignee --remove-assignee --milestone/-m --remove-milestone --allow-heading-loss (#345)
#     edit-comment <comment-id> --repo/-R --body-file/-F --allow-heading-loss (#858), and nothing else
#     pr-create --repo/-R --title/-t --body/-b --body-file/-F --base/-B --head/-H [--draft], all of title, body, base and head
#     pr-edit  <number|URL> --repo/-R --title/-t --body/-b --body-file/-F, at least one of title and body
#   pr-create answers with the URL of the pull request it opened, pr-edit with that of the one it changed.
#   Internal --intake-receipt and --draft-receipt emit exact positive creation JSON, not URLs; use only through the authorized fixed writer.
#   --draft-receipt requires --draft and a repo/writer/base/head/text/location pin.
#   If --draft is set, a verified draft receipt is required; uncertain POST outcomes require readback, not a retry. In a cloud
#   session the commits leave through scripts/publish-gate.sh first; the digest --shown names is the same there and
#   here: the title, then the body (--base and --head are not part of it).
#   --repo is OWNER/REPO, HOST/OWNER/REPO or a repository URL; without it GH_REPO, then the git remote gh would take.
#   Any other flag is refused (exit 14), never dropped. The body reaches gh on
#   stdin, never in argv.
#
# EXIT CODES — wrapper-origin codes live in a dedicated refusal band >=10 (#227).
#   INVARIANT: this wrapper never exits with its own code below 10; any exit <10
#   observed by a caller is gh's OWN code flowing through the transport (so an
#   unattended caller can mechanically split "gate refusal -> fix content/args"
#   from "gh failure -> fix auth/network" on $? alone).
#   0   dispatched (the failing gh call's own exit code flows through, all <10; 1 when gh was killed, or answered
#       without a URL)
#   10  privacy net hit (absolute /Users/<name> path / verbatim ~/.claude.json content; at `enforce`, an email
#       address or a Message-ID header that --email-attested does not name, #355)
#   11  mention net hit (unattested @login token / entity-encoded @ form)
#   12  unscannable body (unreadable file or unavailable/failed Markdown parser; body file that is a device, a
#       FIFO or a directory, holds NUL bytes, or is not UTF-8). The parser is unavailable only when no python3 of an
#       absolute PATH entry loads it (#580): the message lists each interpreter tried and what it said
#   13  attestation missing/invalid (--scrub-attested absent or bad level)
#   14  usage error (bad/missing verb, malformed/split-token args, flag missing its value, more than
#       one --body / --body-file outside `check`; REST transport: unsupported flag, missing title / issue, stray
#       positional, unknown label / milestone, a list that is not CSV, no repository to be found)
#   16  cloud session (#778): the mechanical privacy line of scripts/lib/cloud-session.sh matched the exact text sent
#       (title, body and every other value): a home or temporary path, a credential, an email address. Attended, a match
#       that is not a credential passes when --shown names the digest of exactly that text; a credential never passes,
#       and a scan that could not run is exit 12
#   17  cloud session (#778): the session's hold forbids this post. `security` (a security finding): nothing public, no
#       override. `show-first` (a condition of /idd-all's show-first list): unattended refuses; attended needs
#       `--shown <digest>`, idd_cloud_shown_sum (scripts/lib/cloud-session.sh) of the title, the exact body bytes and
#       every other text value sent, in that order; the caller passes it only after the person saw all of it
#   18  an edit would drop a heading of the issue body (#345): the REST transport read the body it replaces, and a
#       heading above its first `## Current Status` line (scripts/lib/heading_keep.py) is not in the new body. A body
#       that cannot be read is not replaced either (gh's exit code). Explicit intent escape: --allow-heading-loss
#       (edit and edit-comment only), which skips the read. edit-comment is held to the same rule for the comment it
#       replaces, with every heading of that comment counted (#858)
#   15  empty/near-empty body on the body channel (#275 — the signature of upstream
#       composition failing silently; edit additionally floors at 10 stripped chars
#       because its overwrite semantics turn an empty dispatch into data loss.
#       Explicit intent escape: --allow-empty-body, consumed by the wrapper)
#
# TEST OVERRIDES (test-only; never set in production)
#   IDD_GH_BIN       gh binary to call       (default: gh; read by the REST transport too)
#   IDD_CLAUDE_JSON  claude.json to probe    (default: $HOME/.claude.json)

set -u

usage() {
  echo "✗ gh-egress: usage: gh-egress.sh <create|comment|edit|edit-comment|pr-create|pr-edit|check> [gh args...] --scrub-attested <enforce|warn|light>" >&2
}

# --- verb (first positional) -------------------------------------------------
VERB="${1:-}"
case "$VERB" in
  create|comment|edit|edit-comment|pr-create|pr-edit|check) shift ;;
  "") echo "✗ gh-egress: missing egress verb." >&2; usage; exit 14 ;;
  *)  echo "✗ gh-egress: unknown egress verb '$VERB' (only create|comment|edit|edit-comment|pr-create|pr-edit|check route through this gate)." >&2; usage; exit 14 ;;
esac

# --- parse: pull out --scrub-attested, forward everything else verbatim -------
# Every python of this script runs isolated (-I): `python3 -` puts the working directory on its import path, and a
# json.py there was executed, or switched a gate off.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SNAP_DIR=""; SNAP_N=0
trap '[ -z "$SNAP_DIR" ] || rm -rf "$SNAP_DIR"' EXIT
trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
read_bodyfile() { # path → SNAP (a private copy) and FCONTENT, its text
  # The file is read once. Every gate scans the copy and the copy is what is sent: a path read again later can hold
  # something else by then, and /dev/stdin holds nothing. Refused: '-' (stdin), FIFOs, process substitutions, devices
  # and anything that is not a readable REGULAR file (#203 item 3): the gate cannot scan a stream without consuming the
  # bytes gh needs. Also refused: NUL bytes, which a shell variable drops (that can change Markdown delimiters before the
  # mention scan), and text that is not UTF-8.
  if [ -z "$SNAP_DIR" ]; then
    SNAP_DIR="$(mktemp -d)" || { SNAP_DIR=""; echo "✗ gh-egress: REFUSED — no temporary directory for the body." >&2; exit 12; }
  fi
  SNAP_N=$((SNAP_N + 1)); SNAP="$SNAP_DIR/body-$SNAP_N"
  if [ "$1" = "-" ] || ! python3 -I "$SCRIPT_DIR/lib/egress_body.py" snapshot "$1" "$SNAP"; then
    echo "✗ gh-egress: REFUSED — --body-file '$1' is not a readable regular file of UTF-8 text." >&2
    echo "  stdin ('-'), devices, FIFOs and process substitutions cannot be scanned without consuming the stream." >&2
    echo "  Write the body to a regular file first, then re-dispatch." >&2
    exit 12
  fi
  FCONTENT="$(cat -- "$SNAP")" || { echo "✗ gh-egress: REFUSED — could not read --body-file '$1'." >&2; exit 12; }
  BODY_SNAP="$SNAP"   # #778: the bytes sent, which --shown names
}

ATTESTED=""
SHOWN=""            # #778: idd_cloud_shown_sum of what the person saw (cloud show-first hold)
TITLE_TEXT=""       # #778: the title sent (gh keeps the last)
META_PARTS=()       # #778: the other text values sent (labels, assignees, milestone), in order
BODY_SNAP=""
ALLOW_EMPTY_BODY=""   # #275 escape hatch: explicit intent to dispatch an empty/short body
BODY_SOURCES=0      # --body / --body-file values seen — at most one (#416 verify round 3)
MENTION_ATTESTED=""   # comma-separated logins vetted via rules/tagging-collaborators.md 5-step (#117)
EMAIL_ATTESTED=""     # comma-separated addresses or Message-IDs the person confirmed may be posted (#355)
GH_ARGS=()          # forwarded to gh, byte-identical minus the attestation flag
SCAN_PARTS=()       # all drafted prose (--body / --title / --body-file) — privacy nets
BODY_PARTS=()       # body-channel prose only — mention net (GitHub never notifies on
                    # title mentions, and a plaintext title cannot be backtick-escaped)
next_is=""          # "body" | "title" | "bodyfile" when the previous arg expects a value
while [ $# -gt 0 ]; do
  arg="$1"
  # A pending --body / --title / --body-file / --repo takes the NEXT token as its value, whatever it
  # looks like — that is how gh (pflag) and the REST transport read it. Re-reading a flag-shaped value
  # (`-b "--repo=…"`, `--body "-bX"`) as a flag here scanned something other than what was sent, so the
  # privacy, mention and empty-body nets could be skipped (#416 verify, security lens). The wrapper's
  # own flags still refuse as split tokens (#203 item 6) through their case arms below.
  if [ -n "$next_is" ]; then
    case "$arg" in
      --mention-attested|--mention-attested=*|--scrub-attested|--scrub-attested=*|--allow-empty-body|--allow-heading-loss|--shown|--shown=*|--email-attested|--email-attested=*) : ;;
      *)
        [ "$next_is" = bodyfile ] || GH_ARGS+=("$arg")
        case "$next_is" in
          body)       SCAN_PARTS+=("$arg"); BODY_PARTS+=("$arg"); BODY_SOURCES=$((BODY_SOURCES + 1)) ;;
          title)      SCAN_PARTS+=("$arg"); TITLE_TEXT="$arg" ;;
          repo)       : ;;   # where it goes, not what is sent
          meta)       META_PARTS+=("$arg") ;;   # label / assignee / milestone value: forwarded, not prose; part of --shown
          bodyfile)   read_bodyfile "$arg"; GH_ARGS+=("$SNAP")
                      SCAN_PARTS+=("$FCONTENT"); BODY_PARTS+=("$FCONTENT"); BODY_SOURCES=$((BODY_SOURCES + 1)) ;;
        esac
        next_is=""; shift; continue ;;
    esac
  fi
  case "$arg" in
    --mention-attested|--mention-attested=*)
      # Same malformed-shape guard as --scrub-attested (#203 item 6 / #117).
      if [ -n "$next_is" ]; then
        echo "✗ gh-egress: malformed args — '--mention-attested' found where a value for --body/--title/--body-file was expected." >&2
        exit 14
      fi
      case "$arg" in
        --mention-attested)
          [ $# -ge 2 ] || { echo "✗ gh-egress: --mention-attested needs a value." >&2; exit 14; }
          MENTION_ATTESTED="$2"; shift 2; continue ;;
        *)
          MENTION_ATTESTED="${arg#--mention-attested=}"; shift; continue ;;
      esac ;;
    --scrub-attested|--scrub-attested=*)
      # Malformed-shape guard (#203 item 6): the attestation flag appearing where
      # a value for --body/--title/--body-file is still pending means the caller
      # split its tokens (e.g. `--body --scrub-attested warn`) — the drafted
      # prose would silently escape the scan. Refuse as a usage error.
      if [ -n "$next_is" ]; then
        echo "✗ gh-egress: malformed args — '--scrub-attested' found where a value for --body/--title/--body-file was expected (split-token attestation)." >&2
        exit 14
      fi
      case "$arg" in
        --scrub-attested)
          [ $# -ge 2 ] || { echo "✗ gh-egress: --scrub-attested needs a value." >&2; exit 14; }
          ATTESTED="$2"; shift 2; continue ;;
        *)
          ATTESTED="${arg#--scrub-attested=}"; shift; continue ;;
      esac ;;
    --email-attested|--email-attested=*)   # #355: addresses the person confirmed may be posted; consumed here
      if [ -n "$next_is" ]; then
        echo "✗ gh-egress: malformed args — '--email-attested' found where a value for --body/--title/--body-file was expected." >&2
        exit 14
      fi
      case "$arg" in
        --email-attested) [ $# -ge 2 ] || { echo "✗ gh-egress: --email-attested needs a value." >&2; exit 14; }; EMAIL_ATTESTED="$2"; shift 2; continue ;;
        *) EMAIL_ATTESTED="${arg#--email-attested=}"; shift; continue ;;
      esac ;;
    --shown|--shown=*)
      if [ -n "$next_is" ]; then
        echo "✗ gh-egress: malformed args — '--shown' found where a value for --body/--title/--body-file was expected." >&2
        exit 14
      fi
      case "$arg" in
        --shown) [ $# -ge 2 ] || { echo "✗ gh-egress: --shown needs a value." >&2; exit 14; }; SHOWN="$2"; shift 2; continue ;;
        *) SHOWN="${arg#--shown=}"; shift; continue ;;
      esac ;;
    --allow-empty-body)
      # #275: same pending-value guard as the attestation flags — this flag
      # appearing where a body/title value is expected means split tokens.
      if [ -n "$next_is" ]; then
        echo "✗ gh-egress: malformed args — '--allow-empty-body' found where a value for --body/--title/--body-file was expected." >&2
        exit 14
      fi
      ALLOW_EMPTY_BODY=1; shift; continue ;;
    --allow-heading-loss)
      # #345, #858: the transport's escape from the heading check (edit and edit-comment only; it refuses the flag for other verbs).
      # Forwarded to the transport, which never passes it to gh; refused as a split token like the flags above.
      if [ -n "$next_is" ]; then
        echo "✗ gh-egress: malformed args — '--allow-heading-loss' found where a value for --body/--title/--body-file was expected." >&2
        exit 14
      fi
      GH_ARGS+=("$arg"); shift; continue ;;
    --repo|-R|-l|--label|-a|--assignee|-m|--milestone|--add-label|--remove-label|--add-assignee|--remove-assignee|--base|-B|--head|-H|--intake-receipt|--draft-receipt) # value flags ⊇ the REST transport's (drift-guarded in the gh-egress suite)
      # Each of these takes the next token as its value in gh and in the transport, so it does here too:
      # otherwise `--remove-label -b --body-file=x` had this parser scan one thing while the transport
      # sent another (#416 verify round 2). Metadata values are forwarded, not scanned.
      # --base and --head of a pull request (#832) are where it goes, like --repo: forwarded, not prose, and not part
      # of the digest --shown names, which is the title and the body as publish-gate.sh computes it.
      GH_ARGS+=("$arg"); case "$arg" in --repo|-R|--base|-B|--head|-H|--intake-receipt|--draft-receipt) next_is="repo" ;; *) next_is="meta" ;; esac; shift; continue ;;
    -b|--body|-t|--title)
      GH_ARGS+=("$arg")
      case "$arg" in -t|--title) next_is="title" ;; *) next_is="body" ;; esac
      shift; continue ;;
    --body=*)   GH_ARGS+=("$arg"); SCAN_PARTS+=("${arg#--body=}"); BODY_PARTS+=("${arg#--body=}"); BODY_SOURCES=$((BODY_SOURCES + 1)); shift; continue ;;
    --title=*)  GH_ARGS+=("$arg"); SCAN_PARTS+=("${arg#--title=}"); TITLE_TEXT="${arg#--title=}"; shift; continue ;;
    -F|--body-file)
      GH_ARGS+=("$arg"); next_is="bodyfile"; shift; continue ;;
    # Attached short forms: `-bX` is X and `-b=X` is X too (pflag strips one `=`; so does the transport).
    -b?*)
      v="${arg#-b}"; v="${v#=}"
      GH_ARGS+=("$arg"); SCAN_PARTS+=("$v"); BODY_PARTS+=("$v"); BODY_SOURCES=$((BODY_SOURCES + 1)); next_is=""; shift; continue ;;
    -t?*)
      v="${arg#-t}"; v="${v#=}"
      GH_ARGS+=("$arg"); SCAN_PARTS+=("$v"); TITLE_TEXT="$v"; next_is=""; shift; continue ;;
    -F?*)
      f="${arg#-F}"; read_bodyfile "${f#=}"; GH_ARGS+=(--body-file "$SNAP"); SCAN_PARTS+=("$FCONTENT"); BODY_PARTS+=("$FCONTENT"); BODY_SOURCES=$((BODY_SOURCES + 1)); next_is=""; shift; continue ;;
    --body-file=*)
      read_bodyfile "${arg#--body-file=}"; GH_ARGS+=(--body-file "$SNAP"); SCAN_PARTS+=("$FCONTENT"); BODY_PARTS+=("$FCONTENT"); BODY_SOURCES=$((BODY_SOURCES + 1)); shift; continue ;;
    *)
      # a positional (pending values were taken above)
      GH_ARGS+=("$arg"); shift; continue ;;
  esac
done

# One body source per call (#416 verify round 3). gh and the REST transport keep only the LAST
# --body / --body-file, while the nets and the #275 guard
# read every one — so `--body "<long decoy>" --body ""` passed the guard and sent an empty body.
# `check` sends nothing, so several inputs there are fine (each is scanned on its own markdown boundary).
if [ "$VERB" != "check" ] && [ "$BODY_SOURCES" -gt 1 ]; then
  echo "✗ gh-egress: REFUSED — give the body once (one --body or --body-file, not $BODY_SOURCES): gh sends only the last, the gates would check them all." >&2
  exit 14
fi

# --- (a) attestation enforcement (deterministic) -----------------------------
case "$ATTESTED" in
  enforce|warn|light) : ;;
  "") echo "✗ gh-egress: REFUSED — privacy self-review attestation missing." >&2
      echo "  Run the privacy-scrubbing self-review (rules/privacy-scrubbing.md), then pass" >&2
      echo "  --scrub-attested <enforce|warn|light> (the resolved repo-visibility strictness)." >&2
      exit 13 ;;
  *)  echo "✗ gh-egress: REFUSED — invalid attestation level '$ATTESTED' (expected enforce|warn|light)." >&2
      exit 13 ;;
esac

# check is validation only; require actual prose, never dispatch a gh command.
if [ "$VERB" = "check" ] && [ "${#BODY_PARTS[@]}" -eq 0 ]; then
  echo "✗ gh-egress: check needs a body or readable body file." >&2
  exit 15
fi

# --- (b) mechanical last-resort net (4 zero-tolerance mechanical items) -------
# (grown 2→3 by #117 mention net, 3→4 by #272 reply tier-floor backstop —
#  mechanical token matching, NOT semantic;
#  the "no semantic matching" boundary from #202 D1/D2 is unchanged)
# Joined once; the net only ever inspects the drafted prose, never --repo /
# --label / --milestone etc. (so metadata-only edits are never false-flagged).
SCAN=""
# ── #275 empty-body guard — presence check, not content check ────────────────
# Every other net inspects what the body CONTAINS; this one inspects whether it
# EXISTS. An empty/whitespace-only body on the body channel is the signature of
# upstream shell composition failing silently (`"$(cat file)"` on a file that
# was never written) — on `edit` (overwrite semantics) dispatching it WIPES the
# target body irreversibly (live incident 2026-07-22). Refuse in the wrapper
# band (15) unless the caller states intent with --allow-empty-body.
if [ "${#BODY_PARTS[@]}" -gt 0 ] && [ "$ALLOW_EMPTY_BODY" != "1" ]; then
  _BODY_JOINED=""
  for p in "${BODY_PARTS[@]}"; do _BODY_JOINED+="$p"; done
  # without white space and without the characters nobody sees (zero-width spaces, a byte-order mark, fillers)
  _BODY_STRIPPED="$(printf '%s' "$_BODY_JOINED" | python3 -I "$SCRIPT_DIR/lib/egress_body.py" visible)" \
    || { echo "✗ gh-egress: REFUSED — the body could not be checked for text (python3 is needed)." >&2; exit 12; }
  if [ -z "$_BODY_STRIPPED" ]; then
    echo "✗ gh-egress: REFUSED — the body channel is empty (whitespace-only)." >&2
    echo "  This is the signature of upstream composition failing silently (e.g. \"\$(cat file)\" on an empty file)." >&2
    { [ "$VERB" = "edit" ] || [ "$VERB" = "edit-comment" ] || [ "$VERB" = "pr-edit" ]; } && echo "  edit has OVERWRITE semantics — dispatching this would wipe the target body." >&2
    echo "  If an empty body is genuinely intended, re-dispatch with --allow-empty-body." >&2
    exit 15
  fi
  # edit-only near-empty floor: overwrite semantics justify a stricter bar than
  # comment/create ("done" is a legitimate short comment; a 3-char issue body
  # overwrite almost never is). Byte-length check — multibyte text inflates the
  # count, which only ever RELAXES the floor (safe direction).
  if { [ "$VERB" = "edit" ] || [ "$VERB" = "edit-comment" ] || [ "$VERB" = "pr-edit" ]; } && [ "${#_BODY_STRIPPED}" -lt 10 ]; then
    echo "✗ gh-egress: REFUSED — edit body is near-empty (<10 chars after stripping whitespace)." >&2
    echo "  edit OVERWRITES the target; a near-empty body is far more often a composition bug than intent." >&2
    echo "  If this tiny body is genuinely intended, re-dispatch with --allow-empty-body." >&2
    exit 15
  fi
fi

for p in "${SCAN_PARTS[@]:-}"; do SCAN+="$p"$'\n'; done

net_refuse() { echo "✗ gh-egress: REFUSED — mechanical net caught $1." >&2
  echo "  Zero-tolerance literal leak (belt-and-suspenders backstop; the LLM self-review normally catches this)." >&2
  echo "  Redact it (e.g. /Users/<name> → ~, drop the ~/.claude.json excerpt), then re-dispatch." >&2
  exit 10; }

# 1. absolute macOS home path /Users/<name> — require a real name char right
#    after the slash so the /Users/<name> placeholder (angle bracket) and a bare
#    /Users/ do NOT match (design: "literal absolute home path", not a pattern set).
if printf '%s' "$SCAN" | LC_ALL=C grep -aqE '/Users/[A-Za-z0-9._-]'; then
  net_refuse "an absolute /Users/<name> home path"
fi

# 2. verbatim ~/.claude.json CONTENT. The bare filename/path token used to be
#    matched here too, but the name is public documentation — only the content
#    leaks anything. Dropped per #203 item 1 (it also blocked issues discussing
#    this gate itself, e.g. #202/#203).
#    A project-path string copied verbatim out of the user's actual
#    ~/.claude.json `projects` object (the "project basename leaks local folder
#    structure" threat), or a path-shaped value under a sensitive key name
#    (mcpServers[].env secret files etc. — #225 taxonomy). Extraction is ONE
#    python3 parser (#225) so every machine scans the same set; PUBLIC tool
#    paths (mcpServers[].command etc.) are not false-flagged (#203 item 2).
#    ${HOME:-} guard: both IDD_CLAUDE_JSON and HOME unset must not crash under
#    set -u — the probe just skips (#203 item 4).
#    #225 unified scan: ONE python3 parser replaces the old jq/no-jq dual path
#    whose results diverged per machine (jq: projects-only; no-jq: whole-file
#    wide — a secret path under mcpServers[].env dispatched on one machine and
#    refused on the other). Taxonomy: projects keys ∪ path-shaped string values
#    whose key (or any ancestor key) matches the tight sensitive-name set
#    (key|token|secret|credential|password|auth|env). Public tool paths
#    (mcpServers[].command / args) stay un-flagged (#203 item 2 preserved).
#    python3 absent OR parse failure → fail CLOSED to the bash-only whole-file
#    wide net (over-refusing beats leaking, #203 verify sec-2) — the degraded
#    path only ever over-matches, never under-matches the unified set.
CJSON="${IDD_CLAUDE_JSON:-${HOME:-}/.claude.json}"
if [ -n "$SCAN" ] && [ -r "$CJSON" ]; then
  PY_OK=0
  if command -v python3 >/dev/null 2>&1; then
    if KEYS_RAW="$(python3 -I - "$CJSON" <<'PYEOF' 2>/dev/null
import json, re, sys
try:
    cfg = json.load(open(sys.argv[1]))
    if not isinstance(cfg, dict):
        raise ValueError("top-level not an object")
except Exception:
    sys.exit(3)   # parse failure -> bash falls CLOSED to the wide net
SENS = re.compile(r"(?i)(key|token|secret|credential|password|auth|env)")
out = set()
proj = cfg.get("projects")
if isinstance(proj, dict):
    out.update(k for k in proj if isinstance(k, str))
def walk(node, sens):
    if isinstance(node, dict):
        for k, v in node.items():
            walk(v, sens or bool(SENS.search(str(k))))
    elif isinstance(node, list):
        for v in node:
            walk(v, sens)
    elif isinstance(node, str) and sens:
        out.add(node)
walk({k: v for k, v in cfg.items() if k != "projects"}, False)
for s_ in sorted(out):
    print(s_)
PYEOF
)"; then
      PY_OK=1
      KEYS="$(printf '%s\n' "$KEYS_RAW" \
                | grep -E '^/.{11,}$' \
                | grep -E '/[^/]+/' \
                | sort -u)"
    fi
  fi
  if [ "$PY_OK" -eq 0 ]; then
    # python3 absent OR parse failure (malformed config) — fail CLOSED to the
    # whole-file wide net; a silently disabled net would leak (#203 verify sec-2).
    KEYS="$(grep -oE '"(/[^"]{11,})"' "$CJSON" 2>/dev/null \
              | sed -E 's/^"//; s/"$//' \
              | grep -E '/[^/]+/' \
              | sort -u)"
  fi
  if [ -n "$KEYS" ] && printf '%s' "$SCAN" | LC_ALL=C grep -aqFf <(printf '%s\n' "$KEYS"); then
    net_refuse "verbatim content copied from ~/.claude.json"
  fi
fi

# 3. unattested @-mention net (#117). GitHub notifies real users on any raw
#    @login token in posted prose — irreversibly, and context-blind. AI-generated
#    bodies routinely carry incidental tokens (internal codenames like @codex,
#    quoted conversation text, dynamic values), which the intent-gated
#    tagging-collaborators.md protocol never sees. This net is UNCONDITIONAL:
#    every raw token must either be escaped (backticks / fenced code — inert on
#    GitHub, stripped before this scan) or covered by --mention-attested
#    (set only after the 5-step protocol resolved the logins).
#    Prefix guard [^A-Za-z0-9_] keeps email-like user@host out (GitHub does not
#    notify on those either). ASCII ranges in the C locale: in a UTF-8 locale
#    [:alnum:] holds the CJK letters too, and a login directly after one passed.
# CommonMark parsing, including nested fences and exact inline delimiters,
# belongs to a maintained parser. Never treat uncertain syntax as inert code.
# Each body input is its own Markdown document: an opening fence or backtick
# in one argument must not exempt a mention in a later body argument/file.
# Which python3 scans (#580). The scan starts with the `python3` the shell finds, like every other step of this script.
# Only when that scan fails AND that interpreter cannot load the pinned parser (`--probe`, asked with the same -I) does
# the wrapper look further: the `python3` of each later absolute PATH entry, in PATH order, the first that loads the
# parser. A project's .venv/bin left at the front of PATH is the usual reason for the first one to lack it. An
# interpreter that loads the parser and whose scan fails is never replaced: that failure is the answer. When none loads
# it the refusal lists every interpreter tried and what it said, and names no `python3` to install into: the bare
# command would install into the first one on PATH. PATH entries that are not absolute are not searched.
MPY="python3"; MPY_SEARCHED=0
mention_scan() { printf '%s' "$1" | "$MPY" -I "$SCRIPT_DIR/lib/mention_scan_text.py"; }
mention_scan_refused() { echo "✗ gh-egress: REFUSED — body could not be scanned for Markdown mentions." >&2; }
find_parser_python() { # body → after its failed scan: 0 = $MPY is now another interpreter that loads the parser; else it refused
  local IFS=: d c why first tried="" seen=":"
  MPY_SEARCHED=1
  first="$(command -v python3 2>/dev/null)"
  for d in $PATH; do
    case "$d" in /*) ;; *) continue ;; esac
    c="$d/python3"
    [ -f "$c" ] && [ -x "$c" ] || continue
    case "$seen" in *":$c:"*) continue ;; esac
    seen="$seen$c:"
    if why="$("$c" -I "$SCRIPT_DIR/lib/mention_scan_text.py" --probe </dev/null 2>&1)"; then
      [ "$c" != "$first" ] || break   # the one that just failed loads the parser: the scan itself failed
      MPY="$c"; return 0
    fi
    why="$(printf '%s' "$why" | tail -n 1 | cut -c1-200)"
    tried="$tried    $c — ${why:-it did not run}"$'\n'
  done
  if [ -z "$tried" ]; then
    mention_scan "$1" >/dev/null   # again, for what it says: the first attempt ran silent
    mention_scan_refused
    echo "  The scan ran with ${first:-python3}, which loads the pinned parser: the failure is in the scan itself (above)." >&2
  else
    mention_scan_refused
    echo "  No python3 on PATH loads the pinned Markdown parser. Tried, in PATH order:" >&2
    printf '%s' "$tried" >&2
    echo "  Install the parser into the interpreter the wrapper should use, then retry:" >&2
    echo "    <one of the interpreters above> -m pip install -r \"$SCRIPT_DIR/requirements-egress.txt\"" >&2
    echo "  An interpreter of a project's virtual environment is rarely the right one: the install changes that project." >&2
  fi
  return 1
}
MSCAN=""
for p in "${BODY_PARTS[@]:-}"; do
  # the first attempt is silent: when another interpreter then scans the body, there was nothing to report
  if ! PART_SCAN="$(mention_scan "$p" 2>/dev/null)"; then
    # one search per call; a scan that fails with the interpreter the search chose is refused as it is
    if [ "$MPY_SEARCHED" = 1 ]; then mention_scan "$p" >/dev/null; mention_scan_refused; echo "  The scan ran with $MPY." >&2; exit 12; fi
    find_parser_python "$p" || exit 12
    if ! PART_SCAN="$(mention_scan "$p")"; then mention_scan_refused; echo "  The scan ran with $MPY." >&2; exit 12; fi
  fi
  MSCAN+="$PART_SCAN"$'\n'
done
# The helper already excluded qualified source URL ranges, before removing
# code. Never delete URLs globally from the resulting fragments: that loses
# original prefix, hostname, HTML context, and code-boundary information.
# Charrefs anywhere in a decoded mention (not just the @) require outright
# refusal. This mode consumes already-filtered MSCAN; it does not parse Markdown
# or join fragments again. Normalize failures to the wrapper's refusal band.
if printf '%s' "$MSCAN" | "$MPY" -I "$SCRIPT_DIR/lib/mention_scan_text.py" --check-entity-mentions; then
  :
else
  case "$?" in
    11) exit 11 ;;
    *) echo "✗ gh-egress: REFUSED — entity mention scan could not complete." >&2; exit 12 ;;
  esac
fi
# Entity-encoded @ (&#64; / &#x40; / &commat;) followed by a login shape: GitHub
# may decode these before its mention scan — fail closed and refuse outright.
# Known friction (DA-117-A, accepted): prose that merely DISCUSSES the encoded
# form also refuses. Unlike the removed .claude.json filename net (public name,
# zero leak value), a raw entity-encoded @login has essentially one legitimate
# prose use — discussing bypasses — which is rare and naturally backtick-escapable
# (this guard runs AFTER fence/inline-code stripping, so `&#64;login` in code
# spans already passes). Irreversible-notification risk outweighs the friction.
if printf '%s' "$MSCAN" | LC_ALL=C grep -aqiE '&#0*64;([a-z0-9-]|&#)|&#x0*40;([a-z0-9-]|&#)|&commat;([a-z0-9-]|&#)'; then
  echo "✗ gh-egress: REFUSED — entity-encoded @-mention (e.g. &#64;login) in body." >&2
  echo "  Encoded forms can decode into live mentions on GitHub. Spell it as literal text in backticks instead." >&2
  exit 11
fi
UNATTESTED_MENTIONS=""
while IFS= read -r login; do
  [ -z "$login" ] && continue
  case ",$MENTION_ATTESTED," in
    *",$login,"*) : ;;
    *) UNATTESTED_MENTIONS="$UNATTESTED_MENTIONS @$login" ;;
  esac
done < <(printf '%s\n' "$MSCAN" \
           | LC_ALL=C grep -aoE '(^|[^A-Za-z0-9_])@[A-Za-z0-9][A-Za-z0-9-]*' \
           | LC_ALL=C grep -aoE '@[A-Za-z0-9-]+' \
           | LC_ALL=C sed 's/^@//' \
           | sort -u)
if [ -n "$UNATTESTED_MENTIONS" ]; then
  echo "✗ gh-egress: REFUSED — unattested @-mention token(s):$UNATTESTED_MENTIONS" >&2
  echo "  GitHub notifies real users on raw @login tokens (irreversible). Either:" >&2
  echo "    - escape non-mention tokens in a standalone fenced code block (table/ambiguous contexts remain conservatively scanned), or" >&2
  echo "    - run the rules/tagging-collaborators.md 5-step protocol, then re-dispatch with" >&2
  echo "      --mention-attested <login1,login2> covering every intended mention." >&2
  exit 11
fi

# 4. reply layer-3 tier floor (#272). A reply whose points source is user-pasted
#    external text is the ONLY channel where NEW third-party verbatim content
#    first reaches the remote (layers 1/2 re-quote content already on this
#    repo's remote). rules/privacy-scrubbing.md § "Reply layer-3 payload tier
#    floor": LIGHT does not apply to that payload — minimum WARN plus an
#    explicit user confirmation, regardless of repo visibility.
#    Mechanism: token match on IDD's OWN structured metadata marker
#    (`type=reply` + `points-from=user-pasted`, both emitted by the reply
#    template) — deterministic, ZERO semantic content matching (the net
#    boundary from #202 D1/D2 is unchanged; growing the net 3→4 is exactly the
#    "separate change" the rules file requires, this one).
#    Exit 13 (attestation band), NOT 10: the ATTESTED LEVEL is invalid for this
#    payload — re-dispatch at max(repo tier, warn) after the confirmation
#    (whether the body itself needs redaction is the higher tier's self-review
#    judgment, not this check's). Marker-less bodies bypass this backstop by construction —
#    the SKILL-side confirm step is the primary gate; this is belt-and-suspenders.
if [ "$ATTESTED" = "light" ] \
   && printf '%s' "$SCAN" | LC_ALL=C grep -Fq -- 'type=reply' \
   && printf '%s' "$SCAN" | LC_ALL=C grep -Fq -- 'points-from=user-pasted'; then
  echo "✗ gh-egress: REFUSED — reply with user-pasted third-party payload attested at 'light' (#272 tier floor)." >&2
  echo "  Layer-3 (user-pasted) reply content is new third-party verbatim material entering the remote;" >&2
  echo "  LIGHT does not apply regardless of repo visibility (rules/privacy-scrubbing.md § Reply layer-3 payload tier floor)." >&2
  echo "  Obtain the user's explicit confirmation that the quoted content may be posted, then re-dispatch" >&2
  echo "  with --scrub-attested warn (or enforce)." >&2
  exit 13
fi

# --- (c) cloud session (#778): the decisions of /idd-all's show-first list, made where the text leaves -----------------
. "$SCRIPT_DIR/lib/cloud-session.sh" || { echo "✗ gh-egress: REFUSED — scripts/lib/cloud-session.sh is missing." >&2; exit 12; }
if idd_is_cloud_session; then
  _CL_DIR="$(mktemp -d)" || { echo "✗ gh-egress: REFUSED — no temporary directory for the cloud check." >&2; exit 12; }
  _cl_fail() { rm -rf "$_CL_DIR"; echo "✗ gh-egress: REFUSED — cloud session: $1 (#778)." >&2; exit 12; }
  # the digest --shown names: everything this call sends as text, in one fixed order: the title, the body (the exact
  # bytes of a body file), then every other value (labels, assignees, milestone)
  printf '%s' "$TITLE_TEXT" > "$_CL_DIR/0" || _cl_fail "the text to check could not be written"
  if [ -n "$BODY_SNAP" ]; then cp -- "$BODY_SNAP" "$_CL_DIR/1" || _cl_fail "the body could not be copied for the check"
  else for p in "${BODY_PARTS[@]:-}"; do printf '%s' "$p"; done > "$_CL_DIR/1" || _cl_fail "the body could not be written for the check"; fi
  _CL_FILES=("$_CL_DIR/0" "$_CL_DIR/1"); _CL_K=2
  for p in "${META_PARTS[@]:-}"; do
    [ -n "$p" ] || continue
    printf '%s' "$p" > "$_CL_DIR/$_CL_K" || _cl_fail "a value could not be written for the check"
    _CL_FILES+=("$_CL_DIR/$_CL_K"); _CL_K=$((_CL_K + 1))
  done
  # what is scanned: every part the nets scan (each --body, --title and body file; `check` may carry several) and every
  # other value — not the files of the digest, which hold only the last title and the body that is sent
  { for p in "${SCAN_PARTS[@]:-}" "${META_PARTS[@]:-}"; do printf '%s\n' "$p"; done; } > "$_CL_DIR/text" || _cl_fail "the text to scan could not be assembled"
  _CL_SUM="$(idd_cloud_shown_sum "${_CL_FILES[@]}")" && [ -n "$_CL_SUM" ] || _cl_fail "the digest of the text could not be computed"
  _CL_SHOWN=no; [ "$(idd_cloud_interaction)" = attended ] && [ -n "$SHOWN" ] && [ "$SHOWN" = "$_CL_SUM" ] && _CL_SHOWN=yes
  _CL_SEC="$(idd_cloud_secret_scan "$_CL_DIR/text")"; _CL_SRC=$?
  _CL_HITS="$(idd_cloud_privacy_scan "$_CL_DIR/text")"; _CL_PRC=$?
  # a scan that failed is no answer: refused, whatever was shown (exit 12)
  [ "$_CL_SRC" -le 1 ] && [ "$_CL_PRC" -le 1 ] || _cl_fail "the privacy scan could not run: $_CL_SEC $_CL_HITS"
  if [ "$_CL_SRC" = 1 ] || { [ "$_CL_PRC" = 1 ] && [ "$_CL_SHOWN" != yes ]; }; then
    rm -rf "$_CL_DIR"
    echo "✗ gh-egress: REFUSED — cloud session: the privacy line matched what would be sent (#778):" >&2
    printf '%s\n' "$_CL_HITS" | sed 's/^/    /' >&2
    if [ "$_CL_SRC" = 1 ]; then echo "  A credential is never posted, whoever agrees." >&2
    else echo "  Remove it. Attended, when it is not private: show the person the whole text, and after they agree send exactly this text again with --shown $_CL_SUM" >&2; fi
    exit 16
  fi
  if [ "$VERB" != check ]; then
    _CL_KIND="$(idd_cloud_hold_kind)"
    if [ "$_CL_KIND" != none ] && { [ "$_CL_KIND" = security ] || [ "$_CL_SHOWN" != yes ]; }; then
      rm -rf "$_CL_DIR"
      echo "✗ gh-egress: REFUSED — cloud session hold '$_CL_KIND': $(idd_cloud_hold_reason) (#778)." >&2
      case "$_CL_KIND" in
        security) echo "  A security finding: nothing is posted until the person checked it and cleared the hold." >&2 ;;
        *) echo "  Unattended: report it under Stopped:. Attended: show the person the whole text (title, body and every other value); after they agree, send exactly this text again with --shown $_CL_SUM" >&2 ;;
      esac
      exit 17
    fi
  fi
  rm -rf "$_CL_DIR"
fi

# 5. email addresses and Message-ID headers (#355), local sessions only. A cloud session already scans addresses with
#    its own line above (exit 16, released by --shown): this net does not run there, so that path is unchanged.
#    Shape matching in lib/egress_body.py (`identifiers`), with a closed list of addresses that name nobody. LEVEL-
#    DEPENDENT: at `enforce` (a repository the user cannot write to) a finding refuses with exit 10; at `warn` and
#    `light` the text is sent and one warning names the findings. --email-attested <a,b> names what the person
#    confirmed. Not a detector of every identifier: the self-review still comes first.
if ! idd_is_cloud_session && [ -n "$SCAN" ]; then
  _ID_HITS="$(printf '%s' "$SCAN" | python3 -I "$SCRIPT_DIR/lib/egress_body.py" identifiers "$EMAIL_ATTESTED")"; _ID_RC=$?
  case "$_ID_RC" in
    0) : ;;
    1) _ID_LIST="$(printf '%s' "$_ID_HITS" | tr '\n' ';' | sed 's/;$//; s/;/; /g')"
       if [ "$ATTESTED" = enforce ]; then
         echo "✗ gh-egress: REFUSED — the text holds an email address or a Message-ID header: $_ID_LIST" >&2
         echo "  This repository is not yours to write to (level enforce), and what is posted there cannot be taken back." >&2
         echo "  Remove it. When the person confirmed that it may be posted, re-dispatch with --email-attested <value1,value2>." >&2
         exit 10
       fi
       echo "⚠ gh-egress: the text holds an email address or a Message-ID header ($_ID_LIST); sent at level $ATTESTED. Check that it is meant to be there." >&2 ;;
    *) echo "✗ gh-egress: REFUSED — the text could not be checked for email addresses (python3 is needed)." >&2; exit 12 ;;
  esac
fi

# A passing check certifies that these bytes passed the mechanical gate only.
# It does not grant publication authority or certify semantic/privacy correctness.
if [ "$VERB" = "check" ]; then
  echo "gh-egress: check passed (no dispatch)"
  exit 0
fi

# --- dispatch: GitHub REST via gh api (#416) ------------------------------------
GH_BIN="${IDD_GH_BIN:-gh}"
# ${arr[@]+...} idiom: empty array expands to NOTHING (":-" would yield one
# phantom '' positional, #203 item 5); bash-3.2 safe.
# edit-comment (#273) is comment-PATCH surgery: same nets, same transport.
# The transport runs only past this line — every gate above has already passed. Its own refusals are 12, 14 and 18 (#345);
# any other code of 10 or more is a killed process, and 1 keeps it out of the wrapper's band (#227).
IDD_GH_BIN="$GH_BIN" python3 -I "$SCRIPT_DIR/lib/gh_egress_rest.py" "$VERB" ${GH_ARGS[@]+"${GH_ARGS[@]}"}
RC=$?
case "$RC" in [0-9]|12|14|18) exit "$RC" ;; *) exit 1 ;; esac
