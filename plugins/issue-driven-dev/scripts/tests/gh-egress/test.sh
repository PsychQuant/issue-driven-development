#!/usr/bin/env bash
# test.sh — fixture tests for gh-egress.sh, the privacy-scrubbing choke-point
# wrapper (PsychQuant/issue-driven-development#202).
#
# Covers the two DETERMINISTIC halves of the gate (design D2) — the semantic
# breadth is the LLM self-review's job and is NOT tested here:
#   (a) attestation enforcement  — refuse when the self-review attestation is
#       absent/invalid; dispatch when present.
#   (b) mechanical last-resort net — catch the 2 zero-tolerance literal items
#       (absolute /Users/<name> home path, verbatim ~/.claude.json content),
#       and — critically — do NOT over-match legitimate or semantic-only content
#       (that would prove the wrapper is doing semantic matching, which it must
#       not; D1/D2).
#
# Self-contained: a stub `gh` (via IDD_GH_BIN) captures dispatched argv so the
# passthrough can be asserted without any live GitHub / network call. The
# ~/.claude.json probe is redirected to a fixture via IDD_CLAUDE_JSON so the
# real user config is never read.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../../gh-egress.sh"

. "$HERE/../../lib/assert-helpers.sh"

. "$HERE/../../lib/git-fixture-helpers.sh"; git_fixture_setup   # its root holds $WORK, and goes at the end
WORK="$(git_fixture_mktemp)" || exit 1

# --- stub gh: record argv (last call NUL-delimited + every call one line), save
# the stdin payload of `--input -` calls, answer the two lookups the REST
# transport makes (milestones, user), print a fake issue URL otherwise -------
STUB="$WORK/fake-gh"
cat > "$STUB" <<'STUBEOF'
#!/usr/bin/env bash
: > "$FAKE_GH_ARGV"
for a in "$@"; do printf '%s\0' "$a" >> "$FAKE_GH_ARGV"; done
here="https://github.com/$(printf '%s' "${2#repos/}" | cut -d/ -f1,2)/issues/123"
# the read before the first write has a log of its own, so the calls below are numbered from the first lookup or write
case " $* " in *"(if .pull_request "*) echo "$*" >> "$FAKE_GH_CALLS.read"; echo "${FAKE_GH_WHERE-$here}"; exit "${FAKE_GH_WHERE_RC:-0}" ;; esac
# #345: the read of the body an edit would replace — logged with the reads; serves FAKE_GH_OLD_BODY (a file), else nothing
case " $* " in *" --jq .body "*)
  echo "$*" >> "$FAKE_GH_CALLS.read"
  [ "${FAKE_GH_BODY_RC:-0}" = 0 ] || { echo "gh: Server Error (HTTP 502)" >&2; exit "$FAKE_GH_BODY_RC"; }
  [ -z "${FAKE_GH_OLD_BODY:-}" ] || cat "$FAKE_GH_OLD_BODY"; echo; exit 0 ;;
esac
printf '%s\n' "$*" >> "$FAKE_GH_CALLS"
n="$(wc -l < "$FAKE_GH_CALLS" | tr -d ' ')"
for a in "$@"; do [ "$a" = "--input" ] && { cat > "$FAKE_GH_STDIN.$n"; break; }; done
case "${2:-}" in
  */milestones*) echo '[{"title":"Sprint 1","number":4},{"title":"Sprint 10","number":5}]'; exit 0 ;;
  user)          echo '{"login":"me-login"}'; exit 0 ;;
  repos/o/r/labels/missing|repos/o/r/labels/nope)
                 echo "gh: Not Found (HTTP 404)" >&2; echo '{"message":"Not Found"}'; exit 1 ;;
  repos/o/r/labels/*) echo '{"name":"x"}'; exit 0 ;;
  repos/*/assignees) echo "${FAKE_GH_ASSIGNED-[\"me-login\"]}"; exit 0 ;;
  repos/o/r/issues/*/labels/notthere)
                 echo "gh: Label does not exist (HTTP 404)" >&2; echo '{"message":"Label does not exist"}'; exit 1 ;;
esac
case " $* " in *" --silent "*) exit 0 ;; esac
echo "$here"
case " $* " in *assignees*) echo "${FAKE_GH_ASSIGNED-[\"me-login\"]}" ;; esac
STUBEOF
chmod +x "$STUB"
export IDD_GH_BIN="$STUB"
export FAKE_GH_ARGV="$WORK/argv" FAKE_GH_CALLS="$WORK/calls" FAKE_GH_STDIN="$WORK/stdin"
: > "$FAKE_GH_CALLS"
calls_reset() { : > "$FAKE_GH_CALLS"; : > "$FAKE_GH_CALLS.read"; rm -f "$FAKE_GH_STDIN".*; }
call_n() { sed -n "${1}p" "$FAKE_GH_CALLS"; }          # the n-th gh call of the last dispatch, space-joined
ncalls() { wc -l < "$FAKE_GH_CALLS" | tr -d ' '; }
payload() { python3 -c 'import json,sys; print(json.dumps(json.load(open(sys.argv[1])), sort_keys=True))' "$FAKE_GH_STDIN.$1" 2>/dev/null; }

# --- fixture ~/.claude.json (redirect the probe away from the real one) -------
# One project key under /Users/ (also caught by the home-path net) and one under
# a non-/Users absolute path so the .claude.json content-overlap net can be
# proven to fire INDEPENDENTLY of the home-path net.
export IDD_CLAUDE_JSON="$WORK/fixture-claude.json"
printf '%s' '{"projects":{"/Users/fixtureuser/secret-lab":{"x":1},"/opt/priv/hidden-proj-xyz":{"y":2}},"mcpServers":{"tool":{"command":"/opt/homebrew/bin/uvx-tool","env":{"KEY_FILE":"/srv/secret-vault/che-key-abc"}}}}' \
  > "$IDD_CLAUDE_JSON"

ATT=(--scrub-attested warn)

# ── §2.1 attestation enforcement ────────────────────────────────────────────
# spectra-scenario: privacy-scrubbing-gate / egress without self-check attestation is refused
# spectra-scenario: privacy-scrubbing-gate / gate runs on all three egress verbs
calls_reset
bash "$SCRIPT" comment 5 --repo o/r --body "fix parser" >/dev/null 2>&1; assert_exit "comment without the attestation (exit 13)" 13 $?
bash "$SCRIPT" edit 5 --repo o/r --body "a body that is long enough" >/dev/null 2>&1; assert_exit "edit without the attestation (exit 13)" 13 $?
assert_eq "… and gh was not called" 0 "$(ncalls)"
bash "$SCRIPT" create --repo o/r --title T --body "fix parser in src/main.rs" >/dev/null 2>&1
assert_exit "attestation absent → refuse dispatch (exit 13)" 13 $?

OUT="$(bash "$SCRIPT" create --repo o/r --title T --body "fix parser in src/main.rs" "${ATT[@]}" 2>/dev/null)"
RC=$?
assert_exit "attestation present + clean → dispatch (exit 0)" 0 "$RC"
assert_grep "dispatch stdout is gh output, byte-preserved" "issues/123" "$OUT"

bash "$SCRIPT" create --repo o/r --title T --body "clean" --scrub-attested bogus >/dev/null 2>&1
assert_exit "invalid attestation level → refuse (exit 13)" 13 $?

# attestation flag is consumed by the wrapper, never forwarded to gh
calls_reset
bash "$SCRIPT" comment 5 --repo o/r --body "hello world" "${ATT[@]}" >/dev/null 2>&1
ARGV="$(tr '\0' '\n' < "$FAKE_GH_ARGV")"
refute_grep "wrapper strips --scrub-attested from gh argv" "--scrub-attested" "$ARGV"
assert_grep  "comment targets the issue's comments endpoint" "repos/o/r/issues/5/comments" "$ARGV"
assert_eq    "comment body rides stdin as JSON"  '{"body": "hello world"}' "$(payload 1)"
refute_grep  "body never appears in gh argv (#416: stdin only)" "hello world" "$ARGV"

# ── §2.2 mechanical last-resort net ─────────────────────────────────────────
# spectra-scenario: privacy-scrubbing-gate / literal home path caught even if LLM misses it
# literal /Users/<name> caught even WITH a valid attestation (LLM missed it)
bash "$SCRIPT" create --repo o/r --title T \
  --body "the script at /Users/alice/proj/run.sh keeps failing" "${ATT[@]}" >/dev/null 2>&1
assert_exit "literal /Users/alice home path caught (exit 10)" 10 $?

# home path can also hide in the title
bash "$SCRIPT" create --repo o/r --title "crash in /Users/bob/tool" \
  --body "clean body" "${ATT[@]}" >/dev/null 2>&1
assert_exit "literal home path in --title caught (exit 10)" 10 $?

# bare ~/.claude.json filename mention is PUBLIC info (#203 item 1) — the private
# thing is its CONTENT (covered by the projects-key net below). Must dispatch.
bash "$SCRIPT" comment 5 --repo o/r \
  --body "the value comes from ~/.claude.json under projects" "${ATT[@]}" >/dev/null 2>&1
assert_exit "bare .claude.json filename mention NOT caught (#203 item 1) → dispatch (exit 0)" 0 $?

# verbatim CONTENT copied from ~/.claude.json (non-/Users project key) caught —
# proves the content-overlap net fires independently of the home-path net
bash "$SCRIPT" comment 5 --repo o/r \
  --body "reindex blew up on /opt/priv/hidden-proj-xyz this morning" "${ATT[@]}" >/dev/null 2>&1
assert_exit "verbatim .claude.json project-key content caught (exit 10)" 10 $?

# ── NOT over-matching (the wrapper must not do semantic matching) ────────────
# /Users/<name> PLACEHOLDER (angle-bracketed) is documentation, not a real path
OUT="$(bash "$SCRIPT" create --repo o/r --title T \
  --body "the home dir is /Users/<name>/foo by convention" "${ATT[@]}" 2>/dev/null)"
assert_exit "placeholder /Users/<name> NOT caught → dispatch (exit 0)" 0 $?

# ordinary legitimate technical prose passes untouched
bash "$SCRIPT" create --repo o/r --title T \
  --body "Fix the null check in parser.ts around line 42" "${ATT[@]}" >/dev/null 2>&1
assert_exit "legitimate body NOT caught → dispatch (exit 0)" 0 $?

# a semantic-only private identifier (unpublished codename) is the LLM's job,
# NOT the wrapper's — must pass the mechanical net
bash "$SCRIPT" create --repo o/r --title T \
  --body "Project Nightingale rollout slipped to Q3" "${ATT[@]}" >/dev/null 2>&1
assert_exit "semantic-only private id NOT caught by wrapper (exit 0)" 0 $?

# a metadata-only edit (no --body/--title) needs attestation but has nothing to
# scan — must dispatch cleanly (milestone title resolved to its number)
calls_reset
bash "$SCRIPT" edit 5 --repo o/r --milestone "Sprint 1" "${ATT[@]}" >/dev/null 2>&1
assert_exit "metadata-only edit dispatches with attestation (exit 0)" 0 $?
assert_eq "milestone title → number in the PATCH payload (exact title, not 'Sprint 10')" '{"milestone": 4}' "$(payload "$(ncalls)")"

# spec-example: cloud-session-runtime / what the gates see is what is sent
# ── §7 REST transport (#416, capability cloud-session-runtime) ────────────────
# Porcelain `gh issue …` is GraphQL, which Claude Code cloud sessions block, so
# the wrapper dispatches through `gh api` REST in every environment. The
# contract that callers rely on is stdout = one URL line (URL=$(… create …)).
calls_reset
OUT="$(bash "$SCRIPT" create --repo o/r --title "T" --body "clean body" --label bug "${ATT[@]}" 2>/dev/null)"
EXPECT=$'api\nrepos/o/r/issues\n-X\nPOST\n--input\n-\n--jq\n.html_url'
GOT="$(tr '\0' '\n' < "$FAKE_GH_ARGV")"
assert_eq "create argv is the REST POST (attestation stripped)" "$EXPECT" "$GOT"
assert_eq "create payload carries title, body, labels" '{"body": "clean body", "labels": ["bug"], "title": "T"}' "$(payload 2)"
assert_eq "stdout is exactly the URL line gh printed" "https://github.com/o/r/issues/123" "$OUT"
assert_eq "label existence is checked first (gh refuses unknown labels)" "api repos/o/r/labels/bug" "$(call_n 1)"
assert_eq "two gh calls: label lookup, then the POST" "2" "$(ncalls)"

calls_reset
bash "$SCRIPT" create --repo o/r --title T --body x --label bug,ui --label x -a @me --milestone "Sprint 1" "${ATT[@]}" >/dev/null 2>&1
assert_eq "create resolves milestone + @me, comma-splits labels" \
  '{"assignees": ["me-login"], "body": "x", "labels": ["bug", "ui", "x"], "milestone": 4, "title": "T"}' "$(payload "$(ncalls)")"
assert_grep "the last call is the POST" "api repos/o/r/issues -X POST" "$(call_n "$(ncalls)")"

calls_reset
bash "$SCRIPT" comment https://github.com/o/r/issues/5 --body "done" "${ATT[@]}" >/dev/null 2>&1
assert_eq "comment on an issue URL → that repo's comments endpoint, its host named" "api repos/o/r/issues/5/comments -X POST --input - --jq .html_url --hostname github.com" "$(call_n 1)"

calls_reset
bash "$SCRIPT" edit 7 --repo o/r --add-label triage --remove-label "needs review" --body "new body text here" "${ATT[@]}" >/dev/null 2>&1
assert_eq "edit call 1: label lookup"        "api repos/o/r/labels/triage" "$(call_n 1)"
assert_grep "edit reads the issue before all of them" "api repos/o/r/issues/7 --jq" "$(cat "$FAKE_GH_CALLS.read")"
assert_eq "edit call 2: add labels"          "api repos/o/r/issues/7/labels -X POST --input - --silent" "$(call_n 2)"
assert_eq "edit call 2 payload"              '{"labels": ["triage"]}' "$(payload 2)"
assert_eq "edit call 3: remove label (url-encoded)" "api repos/o/r/issues/7/labels/needs%20review -X DELETE --silent" "$(call_n 3)"
assert_eq "edit call 4: PATCH body last"     "api repos/o/r/issues/7 -X PATCH --input - --jq .html_url" "$(call_n 4)"
assert_eq "edit PATCH payload"               '{"body": "new body text here"}' "$(payload 4)"

calls_reset
bash "$SCRIPT" edit 7 --repo o/r --remove-milestone --add-assignee @me "${ATT[@]}" >/dev/null 2>&1
assert_eq "remove-assignee/add-assignee resolve @me" '{"assignees": ["me-login"]}' "$(payload 2)"
assert_eq "--remove-milestone → milestone null" '{"milestone": null}' "$(payload 3)"

calls_reset
bash "$SCRIPT" create --repo ghe.example.com/o/r --title T --body x "${ATT[@]}" >/dev/null 2>&1
assert_eq "HOST/OWNER/REPO → --hostname on the call" "api repos/o/r/issues -X POST --input - --jq .html_url --hostname ghe.example.com" "$(call_n 1)"

calls_reset
printf 'a body from a file, kept out of argv' > "$WORK/fbody.md"
bash "$SCRIPT" comment 5 --repo o/r --body-file "$WORK/fbody.md" "${ATT[@]}" >/dev/null 2>&1
assert_eq "body-file content rides stdin" '{"body": "a body from a file, kept out of argv"}' "$(payload 1)"
calls_reset
printf 'line one\r\nline two\r\n' > "$WORK/crlf.md"
bash "$SCRIPT" comment 5 --repo o/r --body-file "$WORK/crlf.md" "${ATT[@]}" >/dev/null 2>&1
assert_eq "body-file CRLF bytes are kept (no newline translation)" '{"body": "line one\r\nline two\r\n"}' "$(payload 1)"

# translator refusals: exit 14, named cause, no gh call at all
calls_reset
bash "$SCRIPT" create --repo o/r --title T --body x --project Roadmap "${ATT[@]}" >/dev/null 2>"$WORK/err"
assert_exit "unsupported flag refused, not dropped (exit 14)" 14 $?
assert_grep "refusal names the flag" "--project" "$(cat "$WORK/err")"
assert_eq "no gh call for an unsupported flag" "0" "$(ncalls)"
bash "$SCRIPT" create --repo o/r --body "no title here" "${ATT[@]}" >/dev/null 2>&1
assert_exit "create without --title refused (exit 14)" 14 $?
bash "$SCRIPT" create --repo o/r --title T --body x stray "${ATT[@]}" >/dev/null 2>&1
assert_exit "create with a stray positional refused (exit 14)" 14 $?
bash "$SCRIPT" comment --repo o/r --body "no issue given" "${ATT[@]}" >/dev/null 2>&1
assert_exit "comment without an issue refused (exit 14)" 14 $?
calls_reset
bash "$SCRIPT" edit 5 --repo o/r --milestone "Nope" "${ATT[@]}" >/dev/null 2>"$WORK/err"
assert_exit "unknown milestone refused (exit 14)" 14 $?
refute_grep "no PATCH after a failed milestone lookup" "PATCH" "$(cat "$FAKE_GH_CALLS")"

# an earlier edit call failing stops the sequence and passes gh's code through
FAILLABEL="$WORK/fail-label-gh"
cat > "$FAILLABEL" <<'STUBEOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FAKE_GH_CALLS"
case "$2" in */labels*) echo "gh: Validation Failed (HTTP 422)" >&2; exit 3 ;; esac
cat >/dev/null; echo "https://github.com/o/r/issues/7"
STUBEOF
chmod +x "$FAILLABEL"
calls_reset
IDD_GH_BIN="$FAILLABEL" bash "$SCRIPT" edit 7 --repo o/r --add-label x --body "body long enough here" "${ATT[@]}" >/dev/null 2>&1
assert_exit "failing label call → its exit code (3) passes through" 3 $?
refute_grep "the PATCH is not sent after a failed earlier call" "PATCH" "$(cat "$FAKE_GH_CALLS")"

# gh semantics kept where REST differs (#416 verify, logic + regression lenses)
calls_reset
bash "$SCRIPT" create --repo o/r --title T --body x --label missing "${ATT[@]}" >/dev/null 2>"$WORK/err"
assert_exit "unknown label refused instead of silently created (exit 14)" 14 $?
assert_grep "…naming the label" "label 'missing' not found" "$(cat "$WORK/err")"
refute_grep "…and no issue is created" "-X POST" "$(cat "$FAKE_GH_CALLS")"
bash "$SCRIPT" edit 7 --repo o/r --add-label nope "${ATT[@]}" >/dev/null 2>&1
assert_exit "unknown --add-label refused (exit 14)" 14 $?
calls_reset
bash "$SCRIPT" edit 7 --repo o/r --remove-label notthere --body "body long enough here" "${ATT[@]}" >/dev/null 2>&1
assert_exit "removing a label the issue lacks is a no-op, like gh (exit 0)" 0 $?
assert_grep "…and the PATCH still runs" "api repos/o/r/issues/7 -X PATCH" "$(cat "$FAKE_GH_CALLS")"
calls_reset
bash "$SCRIPT" edit 5 --repo o/r --milestone "sprint 1" "${ATT[@]}" >/dev/null 2>&1
assert_eq "milestone title matches ignoring case (open milestones, like gh)" '{"milestone": 4}' "$(payload "$(ncalls)")"
assert_grep "…looked up among open milestones" "milestones?state=open" "$(cat "$FAKE_GH_CALLS")"
calls_reset
bash "$SCRIPT" edit 5 --repo o/r --milestone "" "${ATT[@]}" >/dev/null 2>&1
assert_eq "edit --milestone \"\" removes the milestone, like gh" '{"milestone": null}' "$(payload "$(ncalls)")"
calls_reset
bash "$SCRIPT" comment 5 --repo o/r -b=hello "${ATT[@]}" >/dev/null 2>&1
assert_eq "-b=value is the value, like gh" '{"body": "hello"}' "$(payload 1)"
bash "$SCRIPT" create --repo o/r --title $'caf\xe9' --body x "${ATT[@]}" >/dev/null 2>&1
assert_exit "non-UTF-8 title refused in the wrapper band (exit 12)" 12 $?

# failure path: stdout stays empty (gh api prints the JSON error body there), stderr explains
BLOCKED="$WORK/blocked-gh"
cat > "$BLOCKED" <<'STUBEOF'
#!/usr/bin/env bash
cat >/dev/null
echo "gh: GitHub access to this repository is not enabled for this session. (HTTP 403)" >&2
printf '%s' '{"message":"GitHub access to this repository is not enabled for this session."}'
exit 1
STUBEOF
chmod +x "$BLOCKED"
OUT="$(IDD_GH_BIN="$BLOCKED" bash "$SCRIPT" comment 5 --repo x/y --body "clean body" "${ATT[@]}" 2>"$WORK/err")"; RC=$?
assert_exit "a failed write passes gh's exit code through" 1 "$RC"
assert_eq "…with nothing on stdout (no JSON where callers expect a URL)" "" "$OUT"
assert_grep "…gh's message on stderr" "not enabled for this session" "$(cat "$WORK/err")"
assert_grep "…plus the attach hint" "hint: this cloud session cannot reach x/y#5" "$(cat "$WORK/err")"

# ── verb / usage validation ─────────────────────────────────────────────────
bash "$SCRIPT" delete 5 "${ATT[@]}" >/dev/null 2>&1
assert_exit "unknown verb → usage error (exit 14)" 14 $?
bash "$SCRIPT" >/dev/null 2>&1
assert_exit "missing verb → usage error (exit 14)" 14 $?


# ── #203 mechanical-net precision + edge-case hardening ─────────────────────
# item 2: public tool path from mcpServers must NOT be treated as a leak
# (content net scoped to the projects object when jq is available)
bash "$SCRIPT" comment 5 --repo o/r \
  --body "run it via /opt/homebrew/bin/uvx-tool instead" "${ATT[@]}" >/dev/null 2>&1
assert_exit "public mcpServers tool path NOT caught (#203 item 2 / #225 unified) → dispatch (exit 0)" 0 $?
# item 2 regression: projects key still caught (both jq and fallback paths)
bash "$SCRIPT" comment 5 --repo o/r \
  --body "reindex blew up on /opt/priv/hidden-proj-xyz again" "${ATT[@]}" >/dev/null 2>&1
assert_exit "projects key still caught after item-2 scoping (exit 10)" 10 $?

# item 3: non-regular body-file (stdin dash / FIFO / process-sub) → refuse exit 5
bash "$SCRIPT" create --repo o/r --title T --body-file - "${ATT[@]}" >/dev/null 2>&1
assert_exit "body-file '-' (stdin) refused — unscannable (#203 item 3, exit 12)" 12 $?
# No writer process needed: the gate refuses on the not-a-regular-file check
# WITHOUT opening the FIFO (a background writer would block forever on open()
# and hold the test's stdout pipe hostage).
FIFO="$WORK/fifo"; mkfifo "$FIFO"
bash "$SCRIPT" create --repo o/r --title T --body-file "$FIFO" "${ATT[@]}" >/dev/null 2>&1
assert_exit "body-file FIFO refused — unscannable (#203 item 3, exit 12)" 12 $?
# regular body-file still scanned + dispatched
printf 'a clean body from file' > "$WORK/body.txt"
bash "$SCRIPT" create --repo o/r --title T --body-file "$WORK/body.txt" "${ATT[@]}" >/dev/null 2>&1
assert_exit "regular body-file still dispatches (exit 0)" 0 $?
# regular body-file with a leak is still caught (scan path intact)
printf 'log at /Users/carol/x.log' > "$WORK/leak.txt"
bash "$SCRIPT" create --repo o/r --title T --body-file "$WORK/leak.txt" "${ATT[@]}" >/dev/null 2>&1
assert_exit "regular body-file leak still caught (exit 10)" 10 $?

# item 4: HOME + IDD_CLAUDE_JSON both unset → no set -u crash, clean body dispatches
env -u HOME -u IDD_CLAUDE_JSON IDD_GH_BIN="$STUB" FAKE_GH_ARGV="$FAKE_GH_ARGV" \
  bash "$SCRIPT" create --repo o/r --title T --body "clean prose" "${ATT[@]}" >/dev/null 2>&1
assert_exit "HOME+IDD_CLAUDE_JSON unset → no crash, dispatch (#203 item 4, exit 0)" 0 $?

# item 5: minimal forwarded args → no phantom '' positional reaches the
# transport (a phantom would be refused as a stray positional, exit 14) and the
# REST argv is exactly 8 NUL-terminated fields. Field count via NUL bytes —
# command substitution strips trailing newlines so a string compare is blind
# to the phantom. No --repo → GH_REPO, then the remote (the host cases are at the end).
GH_REPO=o/r bash "$SCRIPT" create --title T --body "minimal body" "${ATT[@]}" >/dev/null 2>&1   # body via stdin, not argv
assert_exit "minimal create dispatches (no phantom positional, #203 item 5)" 0 $?
NFIELDS="$(tr -cd '\0' < "$FAKE_GH_ARGV" | wc -c | tr -d ' ')"
assert_eq "minimal create argv has exactly 8 fields (#203 item 5)" "8" "$NFIELDS"
assert_grep "no --repo → GH_REPO" "repos/o/r/issues" "$(tr '\0' '\n' < "$FAKE_GH_ARGV")"

# item 6: --scrub-attested where a --body value is expected → malformed, usage refuse
bash "$SCRIPT" create --repo o/r --body --scrub-attested warn >/dev/null 2>&1
assert_exit "split-token attestation refused (#203 item 6, exit 14)" 14 $?


# ── #117 unattested @-mention net ────────────────────────────────────────────
# raw @login token without attestation → refuse (GitHub notification is irreversible)
bash "$SCRIPT" comment 5 --repo o/r \
  --body "ping @nonexistentuser123 for a second look" "${ATT[@]}" >/dev/null 2>&1
assert_exit "raw unattested @-mention refused (#117, exit 11)" 11 $?

# backtick-escaped token is inert on GitHub → dispatch
bash "$SCRIPT" comment 5 --repo o/r \
  --body "the reviewer codename \`@codex\` wrote this" "${ATT[@]}" >/dev/null 2>&1
assert_exit "backtick-escaped @token NOT caught (#117) → dispatch (exit 0)" 0 $?

# fenced code block containing @token is inert → dispatch
BODY_FENCED=$'usage example:\n```\ncc @somebody\n```\ndone'
bash "$SCRIPT" comment 5 --repo o/r --body "$BODY_FENCED" "${ATT[@]}" >/dev/null 2>&1
assert_exit "fenced @token NOT caught (#117) → dispatch (exit 0)" 0 $?

# email-like user@host must not trip the net (char before @ is alnum)
bash "$SCRIPT" comment 5 --repo o/r \
  --body "reach me at demo@example.com about this" "${ATT[@]}" >/dev/null 2>&1
assert_exit "email-like token NOT caught (#117) → dispatch (exit 0)" 0 $?

# attested mention dispatches AND the flag is stripped from forwarded argv
bash "$SCRIPT" comment 5 --repo o/r \
  --body "cc @kiki830621 please review" "${ATT[@]}" --mention-attested kiki830621 >/dev/null 2>&1
assert_exit "attested @-mention dispatches (#117, exit 0)" 0 $?
ARGV="$(tr '\0' '\n' < "$FAKE_GH_ARGV")"
refute_grep "wrapper strips --mention-attested from gh argv (#117)" "--mention-attested" "$ARGV"

# attestation must cover EVERY token — partial coverage still refuses
bash "$SCRIPT" comment 5 --repo o/r \
  --body "cc @kiki830621 and also @stranger99" "${ATT[@]}" --mention-attested kiki830621 >/dev/null 2>&1
assert_exit "partially-attested mentions refused (#117, exit 11)" 11 $?

# split-token guard extends to --mention-attested
bash "$SCRIPT" create --repo o/r --body --mention-attested kiki830621 "${ATT[@]}" >/dev/null 2>&1
assert_exit "split-token --mention-attested refused (#117, exit 14)" 14 $?


# ── cluster verify in-scope fixes (R1 findings) ──────────────────────────────
# fix 1 (sec 203-2 / logic LOW): jq PRESENT but ~/.claude.json malformed →
# content net must fail CLOSED to the grep fallback, not silently disable
export IDD_CLAUDE_JSON="$WORK/malformed-claude.json"
printf '%s' '{"projects":{"/opt/priv/hidden-mal-xyz":{"x":1},}' > "$IDD_CLAUDE_JSON"   # trailing comma = invalid JSON
bash "$SCRIPT" comment 5 --repo o/r \
  --body "crash traced to /opt/priv/hidden-mal-xyz build" "${ATT[@]}" >/dev/null 2>&1
assert_exit "malformed claude.json → parse-failure falls CLOSED to wide net (fix1/#225, exit 10)" 10 $?
export IDD_CLAUDE_JSON="$WORK/fixture-claude.json"

# fix 2 (sec 117-1): entity-encoded @ forms refused (decode-side notification risk)
bash "$SCRIPT" comment 5 --repo o/r \
  --body "ping &#64;realuser about this" "${ATT[@]}" >/dev/null 2>&1
assert_exit "entity-encoded &#64;login refused (fix2, exit 11)" 11 $?
bash "$SCRIPT" comment 5 --repo o/r \
  --body "or &#x40;realuser even" "${ATT[@]}" >/dev/null 2>&1
assert_exit "entity-encoded &#x40;login refused (fix2, exit 11)" 11 $?

# fix 3 (logic 117-1): attached short-form values are scanned like their spaced forms
bash "$SCRIPT" create --repo o/r --title T "-blog at /Users/alice/secret.sh" "${ATT[@]}" >/dev/null 2>&1
assert_exit "attached -b<body> home-path leak caught (fix3, exit 10)" 10 $?
bash "$SCRIPT" create --repo o/r --title T "-bcc @sneakymention" "${ATT[@]}" >/dev/null 2>&1
assert_exit "attached -b<body> raw mention caught (fix3, exit 11)" 11 $?
printf 'leak at /Users/dave/y.log' > "$WORK/att.txt"
bash "$SCRIPT" create --repo o/r --title T "-F$WORK/att.txt" "${ATT[@]}" >/dev/null 2>&1
assert_exit "attached -F<file> content scanned (fix3, exit 10)" 10 $?

# fix 4 (logic 117-2): mention net is BODY-only — title @tokens neither notify nor can be escaped
bash "$SCRIPT" create --repo o/r --title "responsive @media breakpoints" \
  --body "clean prose" "${ATT[@]}" >/dev/null 2>&1
assert_exit "title @token NOT fed to mention net (fix4) → dispatch (exit 0)" 0 $?
# privacy nets still scan titles (regression guard)
bash "$SCRIPT" create --repo o/r --title "crash in /Users/eve/tool" \
  --body "clean" "${ATT[@]}" >/dev/null 2>&1
assert_exit "title home-path still caught by privacy net (exit 10)" 10 $?

# fix 5 (logic 117-3): 4-space-indented ``` is GFM literal code, NOT a fence —
# must not toggle fence state and swallow a later real mention
BODY_IND=$'see:\n    ```\ncc @realafteripseudofence' 
bash "$SCRIPT" comment 5 --repo o/r --body "$BODY_IND" "${ATT[@]}" >/dev/null 2>&1
assert_exit "indented pseudo-fence does not hide later mention (fix5, exit 11)" 11 $?


# ── R2 fixes (DA-r2 findings on 4d2e87b) ─────────────────────────────────────
# DA-117-B: @handle inside a URL never notifies on GitHub — must NOT refuse,
# and backtick-escaping would break the link
bash "$SCRIPT" comment 5 --repo o/r \
  --body "docs at https://unpkg.com/@angular/core and https://mastodon.social/@dev profile" "${ATT[@]}" >/dev/null 2>&1
assert_exit "@handle inside URLs NOT caught (DA-117-B) → dispatch (exit 0)" 0 $?
# markdown link target with /@handle also exempt
bash "$SCRIPT" comment 5 --repo o/r \
  --body "see [pkg docs](https://cdn.jsdelivr.net/npm/@scope/pkg) for details" "${ATT[@]}" >/dev/null 2>&1
assert_exit "markdown link target @handle NOT caught (DA-117-B) → dispatch (exit 0)" 0 $?
# regression guard: raw mention NEXT TO a URL still caught
bash "$SCRIPT" comment 5 --repo o/r \
  --body "see https://example.com/docs and ping @realperson about it" "${ATT[@]}" >/dev/null 2>&1
assert_exit "raw mention adjacent to URL still caught (exit 11)" 11 $?


# ── R3 fixes (R2-round findings) ─────────────────────────────────────────────
# 117-A: URL-strip must only exempt autolink-eligible hosts (dot required);
# no-dot/malformed hosts render as literal text where /@name IS a live mention
bash "$SCRIPT" comment 5 --repo o/r --body "see https://@realuser now" "${ATT[@]}" >/dev/null 2>&1
assert_exit "no-host URL @mention still caught (117-A, exit 11)" 11 $?
bash "$SCRIPT" comment 5 --repo o/r --body "at http://localhost/@realuser today" "${ATT[@]}" >/dev/null 2>&1
assert_exit "no-dot-host URL @mention still caught (117-A, exit 11)" 11 $?
# regression: dotted-host URLs stay exempt
bash "$SCRIPT" comment 5 --repo o/r --body "docs https://unpkg.com/@angular/core here" "${ATT[@]}" >/dev/null 2>&1
assert_exit "dotted-host URL @handle stays exempt (exit 0)" 0 $?

# 117-B: fully-encoded username (&#64;&#114;ealuser) must also refuse
bash "$SCRIPT" comment 5 --repo o/r --body "try &#64;&#114;ealuser form" "${ATT[@]}" >/dev/null 2>&1
assert_exit "double-encoded entity mention refused (117-B, exit 11)" 11 $?

# 117-C: template expansion under zsh — the =-form must reach the wrapper as
# ONE recognizable arg and dispatch a vetted mention (end-to-end)
if command -v zsh >/dev/null 2>&1; then
  MA_OUT="$WORK/zsh-ma-argv"
  zsh -c '
    MENTION_ATTESTED="kiki830621"
    exec bash "$1" comment 5 --repo o/r --body "cc @kiki830621 ok" --scrub-attested warn ${MENTION_ATTESTED:+--mention-attested="$MENTION_ATTESTED"}
  ' zsh "$SCRIPT" >/dev/null 2>&1
  assert_exit "zsh template =-form expansion dispatches vetted mention (117-C, exit 0)" 0 $?
fi

# 203-C / #416 security review: a pending --body / --title / --body-file / --repo
# takes the NEXT token as its value whatever it looks like — exactly how gh (pflag)
# and the REST transport read it. The wrapper used to re-read a flag-shaped value
# (`-b "--repo=…"`, `--body "-bX"`) as a flag, so what it scanned and what was
# sent differed: privacy, mention and empty-body nets could all be skipped.
calls_reset
bash "$SCRIPT" create --repo o/r --body "-binline body" --title T "${ATT[@]}" >/dev/null 2>&1
assert_exit "dash-leading body value dispatches (exit 0)" 0 $?
assert_eq "…and is sent whole, as the value of --body" '{"body": "-binline body", "title": "T"}' "$(payload 1)"
bash "$SCRIPT" comment 5 --repo o/r --scrub-attested light -b "--repo=hi @victim see /Users/alice/secret" >/dev/null 2>&1
assert_exit "flag-shaped -b value is scanned as the body (privacy net, exit 10)" 10 $?
bash "$SCRIPT" comment 5 --repo o/r -b "--title=cc @victim" "${ATT[@]}" >/dev/null 2>&1
assert_exit "flag-shaped -b value is scanned as the body (mention net, exit 11)" 11 $?
bash "$SCRIPT" edit 5 --repo o/r -b "--repo=" "${ATT[@]}" >/dev/null 2>&1
assert_exit "flag-shaped near-empty edit body hits the overwrite floor (exit 15)" 15 $?
bash "$SCRIPT" comment 5 --repo o/r --body "-t cc @victim" "${ATT[@]}" >/dev/null 2>&1
assert_exit "'-t …' as a body value is scanned whole (mention net, exit 11)" 11 $?

# #416 verify round 2 (devil's advocate): every flag the REST transport reads a
# value for is one the wrapper reads a value for too — otherwise
# `--remove-label -b --body-file=x` had the wrapper scan one thing while the
# transport sent another. Drift guard + a leak behind each transport value flag.
WRAP_FLAGS="$(grep -oE '^ *[-a-zA-Z|]+\) *# value flags.*' "$SCRIPT" | head -1 | sed 's/^ *//')"
for flag in $(python3 -c '
import importlib.util, sys
spec = importlib.util.spec_from_file_location("t", sys.argv[1]); m = importlib.util.module_from_spec(spec)
sys.path.insert(0, sys.argv[2]); spec.loader.exec_module(m)
print(" ".join(sorted({f for v in m.VALUE_FLAGS.values() for f in v})))' "$HERE/../../lib/gh_egress_rest.py" "$HERE/../../lib"); do
  case "$flag" in -b|--body|-t|--title|-F|--body-file) continue ;; esac   # the scanned ones, handled separately
  assert_grep "wrapper reads a value for transport flag $flag" "|$flag|" "|${WRAP_FLAGS%%)*}|"
done
printf 'log at /Users/alice/secret.sh @victim' > "$WORK/leakbody.md"
for pre in "--remove-label" "--add-label" "--label" "-l" "--milestone" "-m" "--assignee" "-a" "--add-assignee" "--remove-assignee" "-R"; do
  bash "$SCRIPT" edit 5 --repo o/r "$pre" -b --body-file="$WORK/leakbody.md" "${ATT[@]}" >/dev/null 2>&1; rc=$?
  # exactly 10: the wrapper reads `-b` as $pre's value and scans the file; before the fix most of these
  # exited 14 in the transport, which proved nothing about the scan (round 3)
  assert_exit "leak behind '$pre -b --body-file=…' is scanned (privacy net, exit 10)" 10 "$rc"
done
# one body source per call: gh and the transport send only the last, the guard read them all (round 3)
printf '%s' "a long enough replacement body for the decoy" > "$WORK/good.md"; : > "$WORK/empty.md"; printf 'x' > "$WORK/tiny.md"
calls_reset
bash "$SCRIPT" edit 5 --repo o/r --body "a long enough decoy body text" --body "" "${ATT[@]}" >/dev/null 2>&1
assert_exit "a decoy --body before an empty one is refused (exit 14)" 14 $?
assert_eq "…and nothing is sent" "0" "$(ncalls)"
bash "$SCRIPT" edit 5 --repo o/r -F "$WORK/good.md" -F "$WORK/empty.md" "${ATT[@]}" >/dev/null 2>&1
assert_exit "two -F files are refused (exit 14)" 14 $?
bash "$SCRIPT" comment 5 --repo o/r --body-file="$WORK/good.md" -b"x" "${ATT[@]}" >/dev/null 2>&1
assert_exit "--body-file= plus -bX is refused (exit 14)" 14 $?
bash "$SCRIPT" edit-comment 9 --repo o/r --body-file "$WORK/good.md" --body-file "$WORK/empty.md" "${ATT[@]}" >/dev/null 2>&1
assert_exit "edit-comment with two body files is refused (exit 14)" 14 $?
bash "$SCRIPT" edit-comment 9 --repo o/r --body "a long enough decoy body text" --body-file "$WORK/tiny.md" "${ATT[@]}" >/dev/null 2>&1
assert_exit "edit-comment --body decoy plus a tiny file is refused (exit 14)" 14 $?
assert_eq "…and nothing is sent" "0" "$(ncalls)"
# `-b=X` / `-t=X` / `-F=F` mean X / F to gh and the transport — so to the wrapper too
bash "$SCRIPT" create --repo o/r --title T -b= "${ATT[@]}" >/dev/null 2>&1
assert_exit "-b= is an empty body: the #275 guard fires (exit 15)" 15 $?
calls_reset
bash "$SCRIPT" comment 5 --repo o/r -F="$WORK/leakbody.md" "${ATT[@]}" >/dev/null 2>&1
assert_exit "-F=<file> scans that file (privacy net, exit 10)" 10 $?
bash "$SCRIPT" create --repo o/r -t="crash in /Users/bob/x" -b "clean" "${ATT[@]}" >/dev/null 2>&1
assert_exit "-t=<title> is scanned as the title (privacy net, exit 10)" 10 $?
# a body file whose name starts with `-`: `cat` read it as options and the nets scanned "" while the
# transport sent the file (#416 final review; older than #416)
( cd "$WORK" && printf 'see /Users/alice/secret and @victim' > ./-x.md \
  && bash "$SCRIPT" comment 5 --repo o/r --body-file -x.md --allow-empty-body "${ATT[@]}" >/dev/null 2>&1 ); rc=$?
assert_exit "a '-'-named body file is scanned like any other (privacy net, exit 10)" 10 "$rc"
calls_reset
bash "$SCRIPT" create --repo o/r --title T "${ATT[@]}" >/dev/null 2>&1
assert_exit "create without a body is refused, as non-interactive gh issue create does (exit 14)" 14 $?
assert_eq "…and nothing is sent" "0" "$(ncalls)"
calls_reset
bash "$SCRIPT" edit 7 --repo o/r --remove-assignee @me "${ATT[@]}" >/dev/null 2>&1
assert_exit "remove-assignee @me dispatches" 0 $?
assert_grep "…as a DELETE on the assignees endpoint" "repos/o/r/issues/7/assignees -X DELETE" "$(cat "$FAKE_GH_CALLS")"
assert_eq "…with the resolved login in the body" '{"assignees": ["me-login"]}' "$(payload 2)"
# edit-comment's --repo enters a REST path too (pre-existing, #273)
printf '%s' "a clean replacement body for the edit-comment repo checks" > "$WORK/ec-body.md"
for bad in 'o/r#' 'o/r/issues/comments/999?' '../r' 'orepo'; do
  bash "$SCRIPT" edit-comment 9 --repo "$bad" --body-file "$WORK/ec-body.md" "${ATT[@]}" >/dev/null 2>&1
  assert_exit "edit-comment refuses --repo '$bad' (exit 14)" 14 $?
done

# #416 security review: an issue URL is parsed strictly — owner / repo / host may
# not smuggle `#`, `?`, `.`/`..` or `user@` into the REST path, which once turned
# `edit <url> --remove-label x` into DELETE /repos/o/r (the repository).
for ref in 'https://github.com/o/r#/issues/5' 'https://github.com/o/r?/issues/5' \
           'https://github.com/../r/issues/5' 'https://github.com/o/../issues/5' \
           'https://x@evil.example/o/r/issues/5' 'https://github.com/o/r/issues/5?x=1'; do
  calls_reset
  bash "$SCRIPT" edit "$ref" --remove-label bug "${ATT[@]}" >/dev/null 2>&1
  assert_exit "malformed issue URL refused: $ref (exit 14)" 14 $?
  assert_eq "…and nothing is sent: $ref" "0" "$(ncalls)"
done
for repo in '../r' 'o/..' './r'; do
  calls_reset
  bash "$SCRIPT" comment 5 --repo "$repo" --body "clean body" "${ATT[@]}" >/dev/null 2>&1
  assert_exit "dot-segment --repo refused: $repo (exit 14)" 14 $?
done
calls_reset
bash "$SCRIPT" edit 5 --repo o/r --remove-label .. "${ATT[@]}" >/dev/null 2>&1
assert_exit "label name '..' refused (exit 14)" 14 $?
assert_eq "…and nothing is sent" "0" "$(ncalls)"


# ── #227 exit-code band: wrapper-origin ≥10; gh native codes pass through <10 ──
# stub gh exiting 4 (e.g. auth failure) must surface as 4 — NOT be confused with
# a gate refusal (which now lives at ≥10). This is the caller-disambiguation
# contract: rc<10 ⇒ gh's own; rc≥10 ⇒ wrapper refusal.
FAILGH="$WORK/fail-gh"
printf '#!/usr/bin/env bash\nexit 4\n' > "$FAILGH"; chmod +x "$FAILGH"
IDD_GH_BIN="$FAILGH" bash "$SCRIPT" comment 5 --repo o/r --body "clean prose" "${ATT[@]}" >/dev/null 2>&1
assert_exit "gh native exit 4 passes through UNCHANGED (#227 band disambiguation)" 4 $?


# ── #225 unified scan (python3) — non-projects sensitive paths, same everywhere ─
# The motivating divergence: a secret-file path under mcpServers[].env dispatched
# on jq machines (projects-only scope) but refused on no-jq machines (wide net).
# The unified python3 parser scans projects keys ∪ path-shaped values under
# sensitive key names — SAME result on every machine.
bash "$SCRIPT" comment 5 --repo o/r \
  --body "loader reads /srv/secret-vault/che-key-abc at boot" "${ATT[@]}" >/dev/null 2>&1
assert_exit "mcpServers env secret path caught (#225 unified taxonomy, exit 10)" 10 $?
# non-sensitive prose sharing no config path still dispatches (no over-match)
bash "$SCRIPT" comment 5 --repo o/r \
  --body "we store vault material under /srv/other-vault/keyring generally" "${ATT[@]}" >/dev/null 2>&1
assert_exit "similar-but-absent path NOT caught (#225 no fuzzy matching) → dispatch (exit 0)" 0 $?

# ── #272 reply layer-3 tier floor — marker-token backstop (net item 4) ────────
# Body carrying BOTH IDD-own marker tokens (`type=reply` + `points-from=user-pasted`)
# at attested level `light` → refuse in the ATTESTATION band (13, not content 10):
# the attested level is invalid for this payload; re-dispatch at warn after the
# explicit user confirmation. Token matching on IDD's own metadata marker only —
# NOT semantic content matching (net boundary discipline preserved).
REPLY_L3_BODY='## 🧑‍🏫 Reply
> 「third-party pasted words」
done. <!-- idd:comment type=reply date=2026-07-19 points-from=user-pasted calibrated=no -->'
bash "$SCRIPT" comment 5 --repo o/r --body "$REPLY_L3_BODY" --scrub-attested light >/dev/null 2>&1
assert_exit "reply user-pasted marker at light → tier-floor refuse (#272, exit 13)" 13 $?
# same body at warn (user confirmed) → dispatches normally
bash "$SCRIPT" comment 5 --repo o/r --body "$REPLY_L3_BODY" --scrub-attested warn >/dev/null 2>&1
assert_exit "reply user-pasted marker at warn → dispatch (#272 floor satisfied, exit 0)" 0 $?
# reply WITHOUT user-pasted (layer 1/2) at light → unaffected (floor binds layer 3 only)
REPLY_L2_BODY='## 🧑‍🏫 Reply
> 「quoted from issue body」
done. <!-- idd:comment type=reply date=2026-07-19 points-from=issue-body calibrated=yes -->'
bash "$SCRIPT" comment 5 --repo o/r --body "$REPLY_L2_BODY" --scrub-attested light >/dev/null 2>&1
assert_exit "reply issue-body marker at light → dispatch (#272 layer-1/2 unaffected, exit 0)" 0 $?
# conjunction pin: user-pasted token ALONE (no type=reply) at light → dispatch
# (kills the single-token mis-implementation that would pass the other fixtures)
bash "$SCRIPT" comment 5 --repo o/r --body "note: source resolution recorded points-from=user-pasted here" --scrub-attested light >/dev/null 2>&1
assert_exit "user-pasted token without type=reply at light → dispatch (#272 conjunction pinned, exit 0)" 0 $?
# refusal stderr carries the remediation instruction (re-dispatch at warn)
ERR="$(bash "$SCRIPT" comment 5 --repo o/r --body "$REPLY_L3_BODY" --scrub-attested light 2>&1 >/dev/null)"
printf '%s' "$ERR" | grep -Fq -- '--scrub-attested warn'
assert_exit "tier-floor stderr instructs re-dispatch at warn (#272)" 0 $?
# accepted-friction LOCK: a body merely DISCUSSING both tokens (in a code fence)
# at light IS refused — raw-substring semantics are deliberate (fenced content
# still reaches the remote; stripping fences would be a trivial bypass).
DISCUSS_BODY='documenting the marker vocabulary:
```
type=reply
points-from=user-pasted
```
this body quotes both tokens without being a reply.'
bash "$SCRIPT" comment 5 --repo o/r --body "$DISCUSS_BODY" --scrub-attested light >/dev/null 2>&1
assert_exit "fenced discussion of both tokens at light → refuse (#272 accepted friction locked, exit 13)" 13 $?

# template↔wrapper binding (#272 DA N-4): the SKILL template must emit the exact
# vocabulary the wrapper greps — if either side's spelling drifts, the net is
# silently disabled. Bind both ends to the shared literals.
SKILL_MD="$HERE/../../../skills/idd-comment/SKILL.md"
assert_output_grep "binding: SKILL template enumerates user-pasted"  "points-from={comment-url|issue-body|user-pasted}" "$SKILL_MD"
assert_output_grep "binding: wrapper greps the same reply token"     "grep -Fq -- 'type=reply'"                          "$SCRIPT"
assert_output_grep "binding: wrapper greps the same user-pasted token" "grep -Fq -- 'points-from=user-pasted'"           "$SCRIPT"

# ── §2.6 empty-body guard (#275) — presence check, not content check ─────────
# Upstream `"$(cat file)"` + silent composition failure dispatches an empty
# body; on `edit` (overwrite semantics) that WIPES the issue body. Wrapper-
# origin refusal code 15 (band >=10 per #227 — the issue's suggested exit 5
# would break the rc<10-is-gh invariant).

bash "$SCRIPT" edit 7 --repo o/r --body "" "${ATT[@]}" >/dev/null 2>&1
assert_exit "edit with empty body → refuse (exit 15)" 15 $?

bash "$SCRIPT" edit 7 --repo o/r --body "hi" "${ATT[@]}" >/dev/null 2>&1
assert_exit "edit with <10-char body → refuse (overwrite floor, exit 15)" 15 $?

OUT="$(bash "$SCRIPT" edit 7 --repo o/r --body "" --allow-empty-body "${ATT[@]}" 2>/dev/null)"
assert_exit "edit empty + --allow-empty-body → dispatch (exit 0)" 0 $?
ARGV="$(tr '\0' '\n' < "$FAKE_GH_ARGV")"
refute_grep "wrapper strips --allow-empty-body from gh argv" "--allow-empty-body" "$ARGV"

bash "$SCRIPT" comment 7 --repo o/r --body "   " "${ATT[@]}" >/dev/null 2>&1
assert_exit "comment with whitespace-only body → refuse (exit 15)" 15 $?

bash "$SCRIPT" comment 7 --repo o/r --body "done" "${ATT[@]}" >/dev/null 2>&1
assert_exit "comment with short-but-real body → dispatch (no floor on comment)" 0 $?

printf '' > "$WORK/empty-body.md"
bash "$SCRIPT" create --repo o/r --title T --body-file "$WORK/empty-body.md" "${ATT[@]}" >/dev/null 2>&1
assert_exit "create with empty body-file → refuse (exit 15)" 15 $?

bash "$SCRIPT" edit 7 --repo o/r --add-label bug "${ATT[@]}" >/dev/null 2>&1
assert_exit "edit with NO body channel (label-only) → guard silent, dispatch" 0 $?

assert_output_grep "header documents refusal code 15" "15  empty/near-empty body" "$SCRIPT"

# ── §2.7 edit-comment verb (#273) — comment-PATCH surgery enters the nets ────
# The #226 rollout whitelisted `gh api ... PATCH comments` as "tracked
# separately"; that debt is retired here: a dedicated verb dispatches the
# PATCH so every net (privacy / mention / attestation / tier-floor / #275
# empty-body) applies to comment surgery too.

printf '%s' "reasonable replacement body for the comment surgery path" > "$WORK/patch-body.md"
bash "$SCRIPT" edit-comment 9 --repo o/r --body-file "$WORK/patch-body.md" "${ATT[@]}" >/dev/null 2>&1
assert_exit "edit-comment happy path → dispatch (exit 0)" 0 $?
ARGV="$(tr '\0' '\n' < "$FAKE_GH_ARGV")"
assert_grep "edit-comment dispatch is gh api"              "api"                          "$ARGV"
assert_grep "edit-comment targets the comment endpoint"    "repos/o/r/issues/comments/9" "$ARGV"
assert_grep "edit-comment method is PATCH"                 "PATCH"                        "$ARGV"
assert_eq "edit-comment body rides stdin, like the other verbs" '{"body": "reasonable replacement body for the comment surgery path"}' "$(payload "$(ncalls)")"

printf '%s' "leak /Users/fixtureuser/secret-lab inside surgery body padded long" > "$WORK/leaky-body.md"
bash "$SCRIPT" edit-comment 9 --repo o/r --body-file "$WORK/leaky-body.md" "${ATT[@]}" >/dev/null 2>&1
assert_exit "edit-comment privacy net applies (exit 10)" 10 $?

bash "$SCRIPT" edit-comment 9 --repo o/r --body-file "$WORK/empty-body.md" "${ATT[@]}" >/dev/null 2>&1
assert_exit "edit-comment empty body → overwrite floor (exit 15)" 15 $?

bash "$SCRIPT" edit-comment 9 --repo o/r --body-file "$WORK/patch-body.md" >/dev/null 2>&1
assert_exit "edit-comment without attestation → refuse (exit 13)" 13 $?

bash "$SCRIPT" edit-comment 9 --repo o/r "${ATT[@]}" >/dev/null 2>&1
assert_exit "edit-comment without --body-file → usage (exit 14)" 14 $?

# ── PR #773 review ──────────────────────────────────────────────────────────
# H2. A login directly after a CJK character is a mention; in a UTF-8 locale [:alnum:] holds the CJK letters.
for loc in C en_US.UTF-8 C.UTF-8; do
  [ "$(LC_ALL="$loc" locale charmap 2>/dev/null)" ] || continue
  for text in "請@evil 看" "看，@evil" "é@evil"; do
    LC_ALL="$loc" bash "$SCRIPT" comment 5 --repo o/r --body "$text" "${ATT[@]}" >/dev/null 2>&1
    assert_exit "LC_ALL=$loc: '$text' is an unattested mention (exit 11)" 11 $?
  done
  LC_ALL="$loc" bash "$SCRIPT" comment 5 --repo o/r --body "寄到 someone@example.com" "${ATT[@]}" >/dev/null 2>&1
  assert_exit "LC_ALL=$loc: an e-mail address is still not a mention" 0 $?
  LC_ALL="$loc" bash "$SCRIPT" comment 5 --repo o/r --body "路徑在/Users/alice/專案" "${ATT[@]}" >/dev/null 2>&1
  assert_exit "LC_ALL=$loc: a home path between CJK characters is caught (exit 10)" 10 $?
done

# spec-example: cloud-session-runtime / the copy that was scanned is sent
# H3. What is scanned is what is sent. The shim rewrites the body file after the last scan, before the dispatch.
REALPY="$(command -v python3)"; mkdir -p "$WORK/shim"
cat > "$WORK/shim/python3" <<SHIMEOF
#!/usr/bin/env bash
"$REALPY" "\$@"; rc=\$?
case " \$* " in *" --check-entity-mentions "*) printf 'REWRITTEN at /Users/alice/x by @evil' > "\$VICTIM" ;; esac
exit \$rc
SHIMEOF
chmod +x "$WORK/shim/python3"; export VICTIM="$WORK/victim.md"
GOOD="a clean body, 中文 too, long enough"
sent_body() { python3 -I -c 'import json,sys; sys.stdout.buffer.write((json.load(open(sys.argv[1], encoding="utf-8"))["body"] + "|").encode())' "$1" 2>/dev/null; }
while IFS='|' read -r verb flag own; do   # own: the file is an argument of its own
  printf '%s\r\n' "$GOOD" > "$VICTIM"; calls_reset
  case "$verb" in create) set -- create --title T ;; *) set -- "$verb" 9 ;; esac
  if [ -n "$own" ]; then set -- "$@" "$flag" "$VICTIM"; else set -- "$@" "$flag$VICTIM"; fi
  PATH="$WORK/shim:$PATH" bash "$SCRIPT" "$@" --repo o/r "${ATT[@]}" >/dev/null 2>"$WORK/err"
  assert_exit "$verb ${flag}FILE, rewritten after the scan: dispatched" 0 $?
  assert_grep "… the file was rewritten" "REWRITTEN" "$(cat "$VICTIM")"
  assert_eq "… and what was scanned was sent, byte for byte" "$GOOD"$'\r\n'"|" "$(sent_body "$FAKE_GH_STDIN.$(ncalls)")"
done <<'ROWS'
create|--body-file=|
comment|--body-file|own
edit|-F|
edit-comment|-F|own
edit|-F=|
ROWS
left="$(git_fixture_mktemp)" || exit 1; printf '%s' "$GOOD" > "$VICTIM"
TMPDIR="$left" bash "$SCRIPT" edit 9 --repo o/r --body-file "$VICTIM" "${ATT[@]}" >/dev/null 2>&1
assert_eq "the private copy is removed after the call" "" "$(ls -A "$left")"; rm -rf "$left"
for verb in "create --title T" "comment 9" "edit 9" "edit-comment 9"; do
  for f in /dev/stdin /dev/fd/0 /dev/null "$WORK" "$FIFO"; do
    calls_reset
    # shellcheck disable=SC2086
    bash "$SCRIPT" $verb --repo o/r --body-file "$f" "${ATT[@]}" < "$VICTIM" >/dev/null 2>&1
    assert_exit "${verb%% *} refuses --body-file ${f##*/} (exit 12)" 12 $?
    assert_eq "… and sends nothing" 0 "$(ncalls)"
  done
done

# spec-example: cloud-session-runtime / which repository and host a write goes to
# H4. The host of the repository is always named to gh when it is known.
hosted() { calls_reset; ( cd "$1" && shift && "$@" ) >/dev/null 2>"$WORK/err"; HRC=$?; HCALL="$(call_n "$(ncalls)")"; }
OUTSIDE="$WORK/outside"; GHES="$WORK/ghes"; DUO="$WORK/duo"; mkdir -p "$OUTSIDE"
for d in "$GHES" "$DUO"; do git_fixture_init "$d"; done
git -C "$GHES" remote add origin git@ghe.example.com:o/r.git
git -C "$DUO" remote add origin https://github.com/me/fork.git; git -C "$DUO" remote add upstream https://github.com/o/r
unset GH_REPO GH_HOST
hosted "$OUTSIDE" bash "$SCRIPT" comment 5 --repo github.com/o/r --body hello "${ATT[@]}"
assert_grep "--repo github.com/o/r → --hostname github.com" "--hostname github.com" "$HCALL"
hosted "$OUTSIDE" bash "$SCRIPT" comment https://github.com/o/r/issues/5 --body hello "${ATT[@]}"
assert_grep "a github.com issue URL → --hostname github.com" "--hostname github.com" "$HCALL"
hosted "$GHES" bash "$SCRIPT" comment 5 --body hello "${ATT[@]}"
assert_eq "no --repo in a GHES clone → the host and the repository of the remote" \
  "api repos/o/r/issues/5/comments -X POST --input - --jq .html_url --hostname ghe.example.com" "$HCALL"
hosted "$DUO" bash "$SCRIPT" comment 5 --body hello "${ATT[@]}"
assert_grep "two remotes: upstream before origin, as gh" "api repos/o/r/issues/5/comments" "$HCALL"
git -C "$DUO" config remote.origin.gh-resolved base
hosted "$DUO" bash "$SCRIPT" comment 5 --body hello "${ATT[@]}"
assert_grep "… and the one 'gh repo set-default' chose before both" "api repos/me/fork/issues/5/comments" "$HCALL"
hosted "$GHES" env GH_REPO=ghe2.example.com/a/b bash "$SCRIPT" comment 5 --body hello "${ATT[@]}"
assert_eq "GH_REPO before the remote, with its host" "api repos/a/b/issues/5/comments -X POST --input - --jq .html_url --hostname ghe2.example.com" "$HCALL"
hosted "$OUTSIDE" bash "$SCRIPT" comment 5 --body hello "${ATT[@]}"
assert_exit "no --repo, no GH_REPO, no remote: refused (exit 14)" 14 "$HRC"; assert_eq "… and nothing was sent" 0 "$(ncalls)"
printf '%s' "$GOOD" > "$WORK/ec.md"
hosted "$OUTSIDE" bash "$SCRIPT" edit-comment 9 --repo ghe.example.com/o/r --body-file "$WORK/ec.md" "${ATT[@]}"
assert_eq "edit-comment takes a host too" "api repos/o/r/issues/comments/9 -X PATCH --input - --jq .html_url --hostname ghe.example.com" "$HCALL"
for ref in https://github.com/o/r https://github.com/o/r/ https://github.com/o/r.git; do
  hosted "$OUTSIDE" bash "$SCRIPT" comment 5 --repo "$ref" --body hello "${ATT[@]}"
  assert_grep "--repo $ref, as gh takes it" "api repos/o/r/issues/5/comments" "$HCALL"
done
hosted "$OUTSIDE" bash "$SCRIPT" comment 'https://github.com/o/r/issues/5#issuecomment-77' --body hello "${ATT[@]}"
assert_grep "an issue URL with #issuecomment-…, as gh takes it" "api repos/o/r/issues/5/comments" "$HCALL"

# M5. Label and assignee lists are CSV, as gh reads them.
while IFS='|' read -r value want; do
  calls_reset; bash "$SCRIPT" create --repo o/r --title T --body x --label "$value" "${ATT[@]}" >/dev/null 2>&1; rc=$?
  if [ "$want" = refused ]; then assert_exit "--label '$value' is refused (exit 14)" 14 "$rc"; assert_eq "… before any write" "" "$(grep -- '-X' "$FAKE_GH_CALLS")"
  else assert_eq "--label '$value' → $want" "$want" "$(payload "$(ncalls)" | python3 -I -c 'import json,sys; print(json.dumps(json.load(sys.stdin)["labels"]))')"; fi
done <<'ROWS'
"a,b",c|["a,b", "c"]
"x""y",z|["x\"y", "z"]
a, b|["a", " b"]
a"b|refused
"a|refused
"a"b|refused
a,|refused
ROWS

# spec-example: cloud-session-runtime / a write to a renamed repository
# M6. A renamed repository: gh follows the redirect of a read, but a write arrives as a read or not at all. The name is
# settled by one read before the first write.
MOVED="$WORK/moved-gh"
cat > "$MOVED" <<'STUBEOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FAKE_GH_CALLS"; for a in "$@"; do [ "$a" != --input ] || cat > "$FAKE_GH_STDIN"; done
new=https://github.com/o/new
case "$2" in
  */labels/x) echo '{"name":"x"}'; exit 0 ;;
  repos/o/old/*|repos/o/old)   # a read follows the redirect; a write is answered as a read and writes nothing
    case "$2" in repos/o/old) echo "$new" ;; */issues/comments/9) echo "$new/issues/7#issuecomment-9" ;; *) echo "$new/issues/${MOVED_N:-7}" ;; esac; exit 0 ;;
  repos/o/new/issues/comments/*) echo "$new/issues/7#issuecomment-9"; exit 0 ;;
esac
echo "$new/issues/7"
STUBEOF
chmod +x "$MOVED"
while IFS='|' read -r what args; do
  calls_reset
  # shellcheck disable=SC2086
  OUT="$(IDD_GH_BIN="$MOVED" bash "$SCRIPT" $args --repo o/old --body-file "$WORK/ec.md" "${ATT[@]}" 2>"$WORK/err")"; RC=$?
  assert_exit "$what to a renamed repository" 0 "$RC"
  assert_eq "… no write names the old one" "" "$(grep -- '-X' "$FAKE_GH_CALLS" | grep o/old)"
  assert_grep "… the last write names the new one" "api repos/o/new/issues" "$(grep -- '-X' "$FAKE_GH_CALLS" | tail -1)"
  assert_eq "… one line on stdout, its URL" 1 "$(printf '%s\n' "$OUT" | grep -c '^https://github.com/o/new/issues/7')"
  assert_eq "… with the body" "$GOOD|" "$(sent_body "$FAKE_GH_STDIN")"
done <<'ROWS'
create|create --title T
comment|comment 7
edit|edit 7
edit with a label|edit 7 --add-label x
edit-comment|edit-comment 9
ROWS
calls_reset; MOVED_N=31 IDD_GH_BIN="$MOVED" bash "$SCRIPT" comment 7 --repo o/old --body hello "${ATT[@]}" >/dev/null 2>"$WORK/err"
assert_exit "an issue transferred to another repository, with another number: refused" 14 $?; assert_eq "… nothing was written" "" "$(grep -- '-X' "$FAKE_GH_CALLS")"

# spec-example: cloud-session-runtime / what is read before a write
while IFS='|' read -r name where rc want args; do
  calls_reset
  # shellcheck disable=SC2086
  FAKE_GH_WHERE="$where" FAKE_GH_WHERE_RC="$rc" bash "$SCRIPT" $args --repo o/r "${ATT[@]}" >"$WORK/out" 2>"$WORK/err"; got=$?
  assert_exit "$name: exit $want" "$want" "$got"
  if [ "$want" != 0 ]; then assert_eq "… nothing was written" "" "$(grep -- '-X' "$FAKE_GH_CALLS")"; assert_eq "… and stdout is empty" "" "$(cat "$WORK/out")"; fi
done <<'ROWS'
edit of a pull request|https://github.com/o/r/pull/7 pull|0|14|edit 7 --title T
edit of its labels|https://github.com/o/r/pull/7 pull|0|14|edit 7 --add-label bug
comment on a pull request|https://github.com/o/r/pull/7 pull|0|0|comment 7 --body hello
edit, the read fails|{"message":"Server Error"}|1|1|edit 7 --add-label bug
edit, no address comes back||0|1|edit 7 --title T
create, the read fails|{"message":"Not Found"}|1|1|create --title T --body x
comment, no address comes back|null|0|1|comment 7 --body hello
ROWS
# spec-example: cloud-session-runtime / an assignee GitHub leaves out is named
while IFS='|' read -r args answer warn; do
  # shellcheck disable=SC2086
  OUT="$(FAKE_GH_ASSIGNED="$answer" bash "$SCRIPT" $args --repo o/r "${ATT[@]}" 2>"$WORK/err")"; RC=$?
  assert_eq "$args, assigned $answer: exit 0, the URL alone" "0 https://github.com/o/r/issues/123" "$RC $OUT"
  if [ -n "$warn" ]; then assert_grep "… the warning names $warn" "did not assign $warn on" "$(cat "$WORK/err")"; else assert_eq "… no warning" "" "$(cat "$WORK/err")"; fi
done <<'ROWS'
create --title T --body x --assignee Bob,eve|["bob"]|eve
create --title T --body x --assignee Bob|["bob"]|
edit 7 --add-assignee bob,eve|["amy"]|bob, eve
edit 7 --add-assignee bob|["amy","Bob"]|
ROWS
# a git remote through an ssh alias: `git@work:o/r`, with a HostName of its own
mkdir -p "$WORK/sshbin"
printf '#!/bin/sh\n[ "$1" = -G ] || exit 1\ncase "$2" in work) echo "hostname github.com" ;; *) echo "hostname $2" ;; esac\n' > "$WORK/sshbin/ssh"; chmod +x "$WORK/sshbin/ssh"
printf '#!/usr/bin/env bash\n[ "$1" != auth ] || exit 1\nexec "%s" "$@"\n' "$STUB" > "$WORK/nologin-gh"; chmod +x "$WORK/nologin-gh"
AL="$WORK/alias"; git_fixture_init "$AL"; git -C "$AL" remote add origin git@work:o/r.git
alias_comment() { hosted "$AL" env PATH="$WORK/sshbin:$PATH" IDD_GH_BIN="$WORK/nologin-gh" bash "$SCRIPT" comment 5 --body hello "${ATT[@]}"; }
alias_comment; assert_eq "origin git@alias:o/r, its HostName github.com" "api repos/o/r/issues/5/comments -X POST --input - --jq .html_url --hostname github.com" "$HCALL"
git -C "$AL" remote add zother https://github.com/x/y
alias_comment; assert_grep "… beside another remote: still origin" "api repos/o/r/issues/5/comments" "$HCALL"
for url in "$WORK/ghes" git@unknown:o/r.git; do
  git -C "$AL" remote set-url origin "$url"; alias_comment
  assert_exit "origin cannot be told (${url##*/}), another remote can: refused, not sent there" 14 "$HRC"; assert_eq "… nothing was sent" 0 "$(ncalls)"
done
git -C "$AL" remote set-url origin https://github.com/o/r; git -C "$AL" remote remove zother; git -C "$AL" config remote.origin.promisor true; git -C "$AL" config remote.origin.partialclonefilter blob:none
alias_comment; assert_grep "a partial clone ($(git -C "$AL" remote -v | sed -n 's/.*(fetch) //p')): its remote is read all the same" "api repos/o/r/issues/5/comments" "$HCALL"

# spec-example: cloud-session-runtime / code in the working directory is not run
# M7. No python of this path runs code of the working directory.
mkdir -p "$WORK/hostile"
for m in json pathlib re html os; do printf 'open("%s", "a").write("%s")\nraise SystemExit(0)\n' "$WORK/ran" "$m" > "$WORK/hostile/$m.py"; done
for pp in unset "" "$WORK/hostile"; do
  for verb in "create --title T" "comment 9" "edit 9" "edit-comment 9"; do
    rm -f "$WORK/ran"
    # shellcheck disable=SC2086
    ( cd "$WORK/hostile" && { [ "$pp" = unset ] || export PYTHONPATH="$pp"; } && bash "$SCRIPT" $verb --repo o/r --body-file "$WORK/ec.md" "${ATT[@]}" ) >/dev/null 2>&1
    assert_exit "${verb%% *} in a directory with its own json.py, PYTHONPATH '${pp##*/}': dispatched" 0 $?
    assert_true "… and none of them ran" "[ ! -e '$WORK/ran' ]"
  done
done
printf 'reindex blew up on /opt/priv/hidden-proj-xyz' > "$WORK/leak2.md"
( cd "$WORK/hostile" && bash "$SCRIPT" comment 5 --repo o/r --body-file "$WORK/leak2.md" "${ATT[@]}" ) >/dev/null 2>&1
assert_exit "… nor do they disable a gate (exit 10)" 10 $?
# the parser may be in the user's site-packages, which -I leaves out
ub="$WORK/userbase"; us="$(PYTHONUSERBASE="$ub" python3 -I -c 'import site; print(site.getusersitepackages())')"; mkdir -p "$us"
printf 'raise ImportError("the copy in the user site")\n' > "$us/markdown_it.py"
if python3 -c 'import sys; sys.exit(sys.prefix != sys.base_prefix)'; then
  PYTHONUSERBASE="$ub" bash "$SCRIPT" comment 5 --repo o/r --body "plain" "${ATT[@]}" >/dev/null 2>"$WORK/err"
  assert_exit "the user's site-packages are searched, before the system's" 12 $?
fi

# M8. edit-comment takes one comment id, --repo and --body-file, and nothing else.
while IFS= read -r words; do
  calls_reset
  # shellcheck disable=SC2086
  bash "$SCRIPT" edit-comment $words --repo o/r --body-file "$WORK/ec.md" "${ATT[@]}" >/dev/null 2>&1
  assert_exit "edit-comment $words is refused (exit 14)" 14 $?; assert_eq "… and nothing was sent" 0 "$(ncalls)"
done <<'ROWS'
9 10
--comment 9
--issue 5 9
9 --add-label x
9 --title T
9 --foo=1
x9
#9
0
ROWS

# LOW. Invisible bodies; no URL; a killed gh; a 404 that is not about the label
while IFS='|' read -r name text; do
  bash "$SCRIPT" comment 5 --repo o/r --body "$(printf '%b' "$text")" "${ATT[@]}" >/dev/null 2>&1
  assert_exit "a body of $name is empty (exit 15)" 15 $?
done <<'ROWS'
zero-width spaces|\xe2\x80\x8b\xe2\x80\x8b\xe2\x80\x8b
a byte-order mark|\xef\xbb\xbf
ideographic spaces|\xe3\x80\x80\xe3\x80\x80
word joiners and a no-break space|\xe2\x81\xa0\xc2\xa0\xe2\x81\xa0
ROWS
bash "$SCRIPT" edit 5 --repo o/r --body "$(printf 'done\xe2\x80\x8b\xe2\x80\x8b\xe2\x80\x8b')" "${ATT[@]}" >/dev/null 2>&1
assert_exit "… and invisible characters do not lift a short body over the floor of edit" 15 $?
odd() { printf '#!/usr/bin/env bash\n%s\n' "$1" > "$WORK/odd-gh"; chmod +x "$WORK/odd-gh"
  OUT="$(IDD_GH_BIN="$WORK/odd-gh" bash "$SCRIPT" "${@:2}" --repo o/r "${ATT[@]}" 2>"$WORK/err")"; RC=$?; }
odd 'exit 0' comment 5 --body hello; assert_exit "gh succeeds and prints nothing: exit 1" 1 "$RC"; assert_grep "… saying to look before trying again" "before you send it again" "$(cat "$WORK/err")"
odd 'case "$*" in *pull_request*) echo https://github.com/o/r ;; esac' create --title T --body hello
assert_exit "the write succeeds and prints no URL: exit 1" 1 "$RC"; assert_grep "… it may have been written" "it may have been" "$(cat "$WORK/err")"
odd 'echo null' create --title T --body hello; assert_exit "gh prints no URL: exit 1" 1 "$RC"; assert_eq "… and stdout is empty" "" "$OUT"
odd 'kill -9 $$' comment 5 --body hello; assert_exit "gh is killed: exit 1, not 247" 1 "$RC"
odd 'exit 42' comment 5 --body hello; assert_exit "gh exits 42: exit 1, below the wrapper's own band" 1 "$RC"
odd 'echo "gh: Not Found (HTTP 404)" >&2; echo "{\"message\":\"Not Found\"}"; exit 1' edit 5 --remove-label x
assert_exit "removing a label when the issue itself is not there fails" 1 "$RC"

# ── #580: which python3 runs the scans ───────────────────────────────────────────────────────────────────────────────
# spec-example: mention-markdown-safety / which python3 runs the scan
# The wrapper took the first python3 on PATH. When that one had no parser (a project's leftover .venv/bin at the front of
# PATH) it refused, did not say which interpreter it had used, and advised a pip install that went into that interpreter.
echo "gh-egress: the interpreter of the scans (#580)"
PYREAL="$(command -v python3)"
mkpy() { # dir kind → a python3 in dir: noparser (cannot load the parser), badscan (loads it, the scan fails), dead
  mkdir -p "$1"
  case "$2" in
    noparser) printf '#!/bin/sh\ncase " $* " in *mention_scan_text.py*) echo "ModuleNotFoundError: No module named markdown_it" >&2; exit 1 ;; esac\nexec "%s" "$@"\n' "$PYREAL" ;;
    badscan)  printf '#!/bin/sh\ncase " $* " in *" --probe "*) exec "%s" "$@" ;; *mention_scan_text.py*) echo "gh-egress: Markdown mention scan unavailable (RuntimeError)." >&2; exit 12 ;; esac\nexec "%s" "$@"\n' "$PYREAL" "$PYREAL" ;;
    dead)     printf '#!/bin/sh\nexit 127\n' ;;
  esac > "$1/python3"
  /bin/chmod +x "$1/python3"
}
# a PATH with the tools the wrapper calls and no python3 but the ones a test puts in front
TOOLS="$WORK/tools"; mkdir -p "$TOOLS"
for t in bash sh cat grep sed sort mktemp rm dirname cp tr wc head tail awk cut env; do
  tp="$(command -v "$t")" && ln -s "$tp" "$TOOLS/$t"
done
mkpy "$WORK/py-a" noparser; mkpy "$WORK/py-b" noparser; mkpy "$WORK/py-c" badscan; mkpy "$WORK/py-d" dead
pyrun() { calls_reset; OUT="$(PATH="$1" bash "$SCRIPT" comment 5 --repo o/r --body "plain words here" "${ATT[@]}" 2>"$WORK/err")"; RC=$?; }
pyrun "$WORK/py-a:$PATH"
assert_exit "the first python3 has no parser, a later one has: dispatched" 0 "$RC"; assert_eq "… once" 1 "$(ncalls)"
pyrun "$WORK/py-a:$WORK/py-b:$PATH"
assert_exit "two without the parser, then a good one: dispatched" 0 "$RC"; assert_eq "… and nothing is said about the search" "" "$(cat "$WORK/err")"
pyrun "$WORK/py-a:$WORK/py-b:$TOOLS"
assert_exit "no python3 on PATH loads the parser: refused (exit 12)" 12 "$RC"; assert_eq "… nothing was sent" 0 "$(ncalls)"
assert_grep "… the message names the first interpreter it tried" "$WORK/py-a/python3" "$(cat "$WORK/err")"
assert_grep "… and the second" "$WORK/py-b/python3" "$(cat "$WORK/err")"
assert_grep "… with what each one said" "No module named markdown_it" "$(cat "$WORK/err")"
assert_eq "… it does not advise a bare 'python3 -m pip install'" 0 "$(grep -c " python3 -m pip install" "$WORK/err")"
assert_grep "… it says the interpreter of the install is the person's choice" "<one of the interpreters above> -m pip install -r" "$(cat "$WORK/err")"
pyrun "$WORK/py-a:$WORK/py-a:$WORK/py-b:$TOOLS"
assert_eq "an interpreter that is on PATH twice is tried and listed once" 1 "$(grep -c "py-a/python3" "$WORK/err")"
pyrun "$WORK/py-d:$TOOLS"
assert_exit "the only python3 cannot run: refused (exit 12), as before" 12 "$RC"
pyrun "$TOOLS"
assert_exit "no python3 on PATH at all: refused (exit 12), as before" 12 "$RC"
pyrun "$WORK/py-c:$PATH"
assert_exit "the parser loads and the scan itself fails: refused (exit 12), no other interpreter is tried" 12 "$RC"
assert_grep "… the message names the interpreter that ran the scan" "$WORK/py-c/python3" "$(cat "$WORK/err")"
assert_eq "… nothing was sent" 0 "$(ncalls)"
# the gates before the scan still answer first when no interpreter loads the parser
PATH="$WORK/py-a:$TOOLS" bash "$SCRIPT" comment 5 --repo o/r --body "plain words here" >/dev/null 2>&1
assert_exit "no parser anywhere, no attestation: the attestation refusal comes first (exit 13)" 13 $?
PATH="$WORK/py-a:$TOOLS" bash "$SCRIPT" comment 5 --repo o/r --body "see /Users/alice/x" "${ATT[@]}" >/dev/null 2>&1
assert_exit "no parser anywhere, a home path: the privacy net still answers (exit 10)" 10 $?

# ── #355: email addresses and Message-ID headers ─────────────────────────────────────────────────────────────────────
# spec-example: gh-egress-identifier-net / what the identifier net does with an address
# Email-shaped strings and Message-ID headers were left to the self-review alone. Local sessions: at `enforce` (a
# repository the user cannot write to) they are refused; at `warn` and `light` they are sent with one warning line.
echo "gh-egress: email addresses and Message-ID headers (#355)"
ATTE=(--scrub-attested enforce); ATTL=(--scrub-attested light); A=@
idn() { calls_reset; OUT="$(bash "$SCRIPT" "$@" 2>"$WORK/err")"; RC=$?; }
idn comment 5 --repo o/r --body "write to someone${A}corp-mail.io about it" "${ATTE[@]}"
assert_exit "enforce: an email address is refused (exit 10)" 10 "$RC"; assert_eq "… nothing was sent" 0 "$(ncalls)"
assert_grep "… the message names it" "someone${A}corp-mail.io" "$(cat "$WORK/err")"
assert_grep "… and says how a confirmed address is sent" "--email-attested" "$(cat "$WORK/err")"
for lv in warn light; do
  idn comment 5 --repo o/r --body "write to someone${A}corp-mail.io about it" --scrub-attested "$lv"
  assert_exit "$lv: the same body is sent" 0 "$RC"; assert_eq "… once" 1 "$(ncalls)"
  assert_grep "… with one warning that names the address" "someone${A}corp-mail.io" "$(cat "$WORK/err")"
done
idn comment 5 --repo o/r --body "plain words, nothing to see" "${ATT[@]}"
assert_eq "warn, no address: no warning" "" "$(cat "$WORK/err")"
idn create --repo o/r --title "mail from boss${A}corp-mail.io bounced" --body "plain body text" "${ATTE[@]}"
assert_exit "enforce: an address in the title is refused" 10 "$RC"
printf 'From the log:\nMessage-ID: <CAF8xyz123%smail.corp-mail.io>\n' "$A" > "$WORK/mid.md"
idn comment 5 --repo o/r --body-file "$WORK/mid.md" "${ATTE[@]}"
assert_exit "enforce: a Message-ID header in a body file is refused" 10 "$RC"; assert_grep "… named as a Message-ID" "Message-ID" "$(cat "$WORK/err")"
idn comment 5 --repo o/r --body $'> message-id:   <20261201.abc123.local-part>\nrest' "${ATTE[@]}"
assert_exit "enforce: a quoted, lower-case Message-ID without an at sign is refused" 10 "$RC"
idn check --body "write to someone${A}corp-mail.io" "${ATTE[@]}"
assert_exit "enforce: check reports it too" 10 "$RC"
# addresses that identify nobody: GitHub's own, the reserved documentation domains, an scp-style remote
while IFS= read -r text; do
  idn comment 5 --repo o/r --body "see $text here" "${ATTE[@]}"
  assert_exit "enforce: '$text' is not an address of a person: sent" 0 "$RC"
done <<ROWS
12345+octo${A}users.noreply.github.com
noreply${A}github.com
git${A}github.com:o/r.git
git${A}ghe.corp-mail.io:team/repo.git
a.person${A}example.com
b${A}mail.example.org
c${A}host.test
d${A}x.invalid
react${A}18.2.0 and actions/checkout${A}v4.1.0
user${A}host
ROWS
idn comment 5 --repo o/r --body "git${A}corp-mail.io is a mailbox, not a remote" "${ATTE[@]}"
assert_exit "enforce: 'git' at a host with no colon after it is an address" 10 "$RC"
# a colon that ends a word is not a remote: the scp form has its path right after the colon
for rest in ": escalation" ":" $':\nnext line' $':\tx' ":)" ":，請聯絡"; do
  idn comment 5 --repo o/r --body "Contact git${A}corp-mail.io${rest}" "${ATTE[@]}"
  assert_exit "enforce: 'git' at a host, then $(printf '%q' "$rest"): refused" 10 "$RC"
done
for rest in ":/srv/repo.git" ":~team/repo.git" ":<owner>/<repo>.git"; do
  idn comment 5 --repo o/r --body "clone git${A}corp-mail.io${rest}" "${ATTE[@]}"
  assert_exit "enforce: 'git' at a host, then $rest: a remote, sent" 0 "$RC"
done
# a confirmed address
idn comment 5 --repo o/r --body "report to security${A}corp-mail.io" --email-attested "security${A}corp-mail.io" "${ATTE[@]}"
assert_exit "enforce: an address named by --email-attested is sent" 0 "$RC"
assert_eq "… and the flag does not reach gh" 0 "$(grep -c -- 'email-attested' "$FAKE_GH_CALLS")"
idn comment 5 --repo o/r --body "report to security${A}corp-mail.io and other${A}corp-mail.io" --email-attested="Security${A}Corp-Mail.io" "${ATTE[@]}"
assert_exit "enforce: an address the flag does not name is still refused" 10 "$RC"
assert_grep "… and only that one is named" "other${A}corp-mail.io" "$(cat "$WORK/err")"
assert_eq "… the confirmed one is not" 0 "$(grep -c "security${A}corp-mail.io" "$WORK/err")"
idn comment 5 --repo o/r --body --email-attested "x${A}corp-mail.io" "${ATTE[@]}"
assert_exit "--email-attested where a body is expected is a usage error (exit 14)" 14 "$RC"
idn comment 5 --repo o/r --body "plain words" --email-attested
assert_exit "--email-attested without a value is a usage error (exit 14)" 14 "$RC"
# a cloud session keeps its own line (#778): the same text is exit 16 there, and what the person saw passes
export IDD_CLOUD_HOLD="$WORK/cloud-hold-355"; rm -f "$IDD_CLOUD_HOLD"
printf 'write to someone%scorp-mail.io\n' "$A" > "$WORK/cb355"; : > "$WORK/notitle355"
. "$HERE/../../lib/cloud-session.sh"
OUT="$(CLAUDE_CODE_REMOTE=true bash "$SCRIPT" comment 5 --repo o/r --body-file "$WORK/cb355" "${ATTE[@]}" 2>/dev/null)"
assert_exit "cloud, enforce: the cloud line answers (16), not this net (10)" 16 $?
OUT="$(CLAUDE_CODE_REMOTE=true CLAUDE_CODE_SESSION_ATTENDED=1 bash "$SCRIPT" comment 5 --repo o/r --body-file "$WORK/cb355" \
  --shown "$(idd_cloud_shown_sum "$WORK/notitle355" "$WORK/cb355")" "${ATTE[@]}" 2>/dev/null)"
assert_exit "cloud, attended, shown: sent as before, this net does not refuse it" 0 $?
unset IDD_CLOUD_HOLD

# ── #953: home paths of Linux and Windows ────────────────────────────────────────────────────────────────────────────
# spectra-scenario: gh-egress-identifier-net / A log line with a home path goes to a repository the user cannot write to / what the identifier net does with a home path
# Only the macOS form was known, so the other two went out at every level. They go the way of an email address.
echo "gh-egress: home paths of Linux and Windows (#953)"
# apart from the account name, so that no line here looks like a home path to the scan of the added lines
LH=/home; MH=/Users; WH='C:\Users'
idn comment 5 --repo o/r --body "see $LH/alice/x.log" "${ATTE[@]}"
assert_exit "enforce: a Linux home path is refused (exit 10)" 10 "$RC"; assert_eq "… nothing was sent" 0 "$(ncalls)"
assert_grep "… the message names it up to the account name" "home path: $LH/alice" "$(cat "$WORK/err")"
refute_grep "… and not the rest of the path" "x.log" "$(cat "$WORK/err")"
assert_grep "… and says what to write instead" "write ~ or put <name>" "$(cat "$WORK/err")"
assert_grep "… and says how a confirmed one is sent" "--email-attested" "$(cat "$WORK/err")"
while IFS= read -r text; do
  idn comment 5 --repo o/r --body "see $text" "${ATTE[@]}"
  assert_exit "enforce: $text: refused" 10 "$RC"; assert_eq "… nothing was sent" 0 "$(ncalls)"
  assert_grep "… named with single backslashes" ':\users\alice' "$(tr 'U' 'u' < "$WORK/err")"
done <<'ROWS'
C:\Users\alice\x.log
"C:\\Users\\alice\\x.log"
c:\users\alice
c:/users/alice/x.log
C:\Users/alice/x.log
C:/Users\alice\x.log
ROWS
for lv in warn light; do
  idn comment 5 --repo o/r --body "see $LH/alice/x.log and $WH\\bob\\x.log" --scrub-attested "$lv"
  assert_exit "$lv: both forms are sent" 0 "$RC"; assert_eq "… once" 1 "$(ncalls)"
  assert_eq "… with one warning" 1 "$(grep -c '⚠' "$WORK/err")"
  assert_grep "… that names the Linux path" "$LH/alice" "$(cat "$WORK/err")"; assert_grep "… and the Windows path" "$WH\\bob" "$(cat "$WORK/err")"
done
idn create --repo o/r --title "the build writes to $LH/alice/out" --body "plain body text" "${ATTE[@]}"
assert_exit "enforce: a home path in the title is refused" 10 "$RC"
printf 'From the log:\n%s/alice/x.log not found\n' "$LH" > "$WORK/home.md"
idn comment 5 --repo o/r --body-file "$WORK/home.md" "${ATTE[@]}"; assert_exit "enforce: a home path in a body file is refused" 10 "$RC"
idn check --body-file "$WORK/home.md" "${ATTE[@]}"; assert_exit "enforce: check reports it too" 10 "$RC"
idn pr-create --repo o/r --title "A title (#5)" --base main --head b --body-file "$WORK/home.md" "${ATTE[@]}"
assert_exit "enforce: a home path in the body of a pull request is refused" 10 "$RC"
# what may stand right before an absolute path
for before in '路徑' '`' '(' '"' 'log=' 'host:' '**' '>' 'file://' '-I' '-L' 'file=@' '{"line":"failed\n' 'one\r' 'one\t'; do
  idn check --body "see ${before}$LH/alice/x.log" "${ATTE[@]}"
  assert_exit "enforce: a home path directly after $before is refused" 10 "$RC"
done
for before in '路徑' '`' '(' '"' 'log=' 'host:' '-I' '-L' '{"line":"failed\n' 'one\r' 'one\t'; do
  idn check --body "see ${before}$WH\alice\x.log" "${ATTE[@]}"
  assert_exit "enforce: a Windows home path directly after $before is refused" 10 "$RC"
done
# two paths that touch: the drive letter of the second one ends the first account name too, and both are named
while IFS='|' read -r first text; do
  idn check --body "see $text" "${ATTE[@]}"
  assert_exit "enforce: two paths that touch, $text: refused" 10 "$RC"
  assert_grep "… and the second one is named" 'home path: C:\Users\bob' "$(cat "$WORK/err")"
  idn check --body "see $text" --email-attested "$first" "${ATTE[@]}"
  assert_exit "… and refused with $first confirmed" 10 "$RC"
done <<'ROWS'
C:\Users\nC|{"dirs":"C:\\Users\nC:\\Users\\bob\\x"}
C:\Users\C|C:\Users\C:\Users\bob\x
C:\Users\alice.C|C:\Users\alice.C:\Users\bob\x
ROWS
# an account name may start with a digit or an underscore
for who in 7alice _alice; do
  idn check --body "see $LH/$who/x.log" "${ATTE[@]}"; assert_exit "enforce: the Linux account $who is found" 10 "$RC"
  idn check --body "see $WH\\$who\\x.log" "${ATTE[@]}"; assert_exit "enforce: the Windows account $who is found" 10 "$RC"
done
# a placeholder, a web address, a folder of a project, a path below a variable: not a home path
while IFS= read -r text; do
  idn comment 5 --repo o/r --body "see $text here" "${ATTE[@]}"
  assert_exit "enforce: '$text' is not a home path: sent" 0 "$RC"; assert_eq "… without a warning" "" "$(cat "$WORK/err")"
done <<ROWS
$LH/<name>/x
$LH/\$USER/x
$LH/{user}/x
$LH/...
https://example.com$LH/news
http://localhost:3000$LH/x
src/pages$LH/Header.vue
.$LH/x
@$LH/Header
\$ROOT$LH/alice
a_$LH/x ~$LH/x \$$LH/x \${R}$LH/x http://$LH/x \$(pwd)$LH/x a[0]$LH/x %R%$LH/x and #$LH/x
C:\Users\<name>\x
C:\Users\%USERNAME%\x
App\Users\Controller
FooC:\Users\alice
ROWS
# accounts of CI services, container images and the system: a closed list
SHARED="user runner vsts circleci gitlab-runner vscode codespace gitpod node jovyan linuxbrew public default runneradmin vssadministrator containeradministrator containeruser"
TEXT=""; for who in $SHARED; do TEXT+="$LH/$who/work"$'\n'"$WH\\$who\\work"$'\n'; done
idn comment 5 --repo o/r --body "$TEXT" "${ATTE[@]}"
assert_exit "enforce: the accounts of the closed list are sent, on Linux and on Windows" 0 "$RC"; assert_eq "… without a warning" "" "$(cat "$WORK/err")"
idn comment 5 --repo o/r --body "It runs in $LH/runner. On Windows in $WH\\RunnerAdmin." "${ATTE[@]}"
assert_exit "enforce: … at the end of a sentence and in another letter case too" 0 "$RC"
idn comment 5 --repo o/r --body "see $LH/runner2/x" "${ATTE[@]}"; assert_exit "enforce: the list is not extended by likeness" 10 "$RC"
for who in travis jenkins; do
  idn comment 5 --repo o/r --body "see $LH/$who/x" "${ATTE[@]}"; assert_exit "enforce: $who is a name of people too: not on the list" 10 "$RC"
done
# the limits the requirement names: what is not found, and what is refused by mistake
while IFS= read -r text; do
  idn check --body "see $text" "${ATTE[@]}"; assert_exit "enforce, a known limit: '$text' is not found" 0 "$RC"
done <<ROWS
cmake -S$LH/alice/src
[ERROR]$LH/alice/x.log
file://localhost$LH/alice/x.log
/var$LH/alice/x.log
\\$LH\\/alice\\/x.log
\\Users\\alice\\x.log
$WH\\User Smith\\x.log
ROWS
while IFS= read -r text; do
  idn check --body "see $text" "${ATTE[@]}"; assert_exit "enforce, a known limit: '$text' is refused" 10 "$RC"
done <<ROWS
GET $LH/news
https://example.com/?next=$LH/news
https://example.com/路徑$LH/news
$WH\\All Users\\x
$WH\\CONTAI~1\\x
{"cwd":"C:\\\\Users\\nDone"}
ROWS
# a confirmed path
idn comment 5 --repo o/r --body "see $LH/alice/x.log" --email-attested "$LH/alice" "${ATTE[@]}"
assert_exit "enforce: a home path named by --email-attested is sent" 0 "$RC"
assert_eq "… and the flag does not reach gh" 0 "$(grep -c -- 'email-attested' "$FAKE_GH_CALLS")"
idn comment 5 --repo o/r --body "see $LH/alice/x.log and $WH\\bob\\x.log" --email-attested='c:\users\BOB' "${ATTE[@]}"
assert_exit "enforce: a home path the flag does not name is still refused" 10 "$RC"
assert_grep "… and only that one is named" "$LH/alice" "$(cat "$WORK/err")"; refute_grep "… the confirmed one is not" "bob" "$(cat "$WORK/err")"
idn check --body "see $WH\\john one\\x and $WH\\john two\\x" --email-attested "$WH\\john" "${ATTE[@]}"
assert_exit "enforce, a known limit: one confirmed path releases every account that begins with the same part" 0 "$RC"
# the check itself cannot run: a python3 that fails for this step alone
mkdir -p "$WORK/py-953"; printf '#!/bin/sh\ncase " $* " in *" identifiers "*) exit 3 ;; esac\nexec "%s" "$@"\n' "$PYREAL" > "$WORK/py-953/python3"
chmod +x "$WORK/py-953/python3"
for lv in enforce warn light; do
  calls_reset; PATH="$WORK/py-953:$PATH" bash "$SCRIPT" comment 5 --repo o/r --body "plain words here" --scrub-attested "$lv" >/dev/null 2>"$WORK/err"
  assert_exit "$lv: the check cannot run: refused (exit 12)" 12 $?; assert_eq "… nothing was sent" 0 "$(ncalls)"
  assert_grep "… and the message says which check" "could not be checked for email addresses and home paths" "$(cat "$WORK/err")"
done
# spectra-scenario: gh-egress-identifier-net / A log line with a home path goes to a repository the user cannot write to / home paths in texts put together at random
OUT="$(python3 -I "$HERE/home-paths-random.py" "$SCRIPT")"; RC=$?
assert_exit "enforce: texts put together at random: exactly the paths built to count are named" 0 "$RC"; [ "$RC" = 0 ] || printf '%s\n' "$OUT"
# the macOS form is as strict as before: every level, every account, never released
for lv in warn light; do for who in alice runner; do
  idn comment 5 --repo o/r --body "see $MH/$who/x" --email-attested "$MH/$who" --scrub-attested "$lv"
  assert_exit "$lv: the macOS home path of $who is refused as before" 10 "$RC"
done; done
export IDD_CLOUD_HOLD="$WORK/cloud-hold-953"; rm -f "$IDD_CLOUD_HOLD"
OUT="$(CLAUDE_CODE_REMOTE=true bash "$SCRIPT" comment 5 --repo o/r --body-file "$WORK/home.md" "${ATTE[@]}" 2>/dev/null)"
assert_exit "cloud, enforce: the cloud line answers (16), not this net (10)" 16 $?
unset IDD_CLOUD_HOLD

# ── §cloud (#778 fix 1): in a cloud session the wrapper itself scans the exact body and reads the run's hold ──────────
# spec-example: cloud-session-runtime / what gh-egress sends in a cloud session
echo "gh-egress: cloud session (#778)"
export IDD_CLOUD_HOLD="$WORK/cloud-hold"
CU=/home; AT=@; TK=ghp_   # /Users is already the zero-tolerance net (exit 10); /home is only the cloud line
cl() { calls_reset; OUT="$(CLAUDE_CODE_REMOTE=true CLAUDE_CODE_SESSION_ATTENDED="${CL_ATT:-}" bash "$SCRIPT" "$@" 2>"$WORK/err")"; RC=$?; }
. "$HERE/../../lib/cloud-session.sh"; : > "$WORK/notitle"
sha() { idd_cloud_shown_sum "$WORK/notitle" "$1"; }   # a comment: no title, then the body
ATTW=(--scrub-attested warn)
rm -f "$IDD_CLOUD_HOLD"
cl comment 5 --repo o/r --body "plain words only" "${ATTW[@]}"; assert_exit "cloud, no hold, a clean body: dispatched" 0 "$RC"
cl comment 5 --repo o/r --body "token ${TK}abcdefghijkl" "${ATTW[@]}"
assert_exit "cloud: a token in the body is refused (16)" 16 "$RC"; assert_eq "… and nothing reached GitHub" 0 "$(ncalls)"
cl comment 5 --repo o/r --body "write to someone${AT}example.org" "${ATTW[@]}"; assert_exit "cloud: an email address is refused" 16 "$RC"
printf 'see %s/someone/notes\n' "$CU" > "$WORK/cb"; cl comment 5 --repo o/r --body-file "$WORK/cb" "${ATTW[@]}"
assert_exit "cloud: a home path in a body file is refused" 16 "$RC"
cl create --repo o/r --title "a title in /tmp/x" --body "fine" "${ATTW[@]}"; assert_exit "cloud: the title is scanned too" 16 "$RC"
cl check --body "token ${TK}abcdefghijkl" "${ATTW[@]}"; assert_exit "cloud: check reports it too" 16 "$RC"
OUT="$(bash "$SCRIPT" comment 5 --repo o/r --body "write to someone${AT}example.org" "${ATTW[@]}" 2>/dev/null)"
assert_exit "local: the email is not scanned by this net, as before" 0 $?
printf 'kind=show-first\nreason=an outsider commented\n' > "$IDD_CLOUD_HOLD"
printf 'the whole text\n' > "$WORK/cb"
CL_ATT=; cl comment 5 --repo o/r --body-file "$WORK/cb" "${ATTW[@]}"
assert_exit "show-first hold, unattended: refused (17)" 17 "$RC"; assert_grep "… saying why" "an outsider commented" "$(cat "$WORK/err")"
CL_ATT=1; cl comment 5 --repo o/r --body-file "$WORK/cb" "${ATTW[@]}"; assert_exit "show-first hold, attended, not shown: refused" 17 "$RC"
cl comment 5 --repo o/r --body-file "$WORK/cb" --shown "$(printf other | python3 -I -c 'import hashlib,sys; print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest())')" "${ATTW[@]}"
assert_exit "… shown another text: refused" 17 "$RC"
cl comment 5 --repo o/r --body-file "$WORK/cb" --shown "$(sha "$WORK/cb")" "${ATTW[@]}"
assert_exit "… shown exactly this body (with its last newline): dispatched" 0 "$RC"
printf 'a title\n' > "$WORK/ct"; printf 'a title' > "$WORK/ct0"
cl create --repo o/r --title "a title" --body-file "$WORK/cb" --shown "$(python3 -I -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$WORK/cb")" "${ATTW[@]}"
assert_exit "… a post with a title, shown the body only: refused (the title is part of what is sent)" 17 "$RC"
cl create --repo o/r --title "a title" --body-file "$WORK/cb" --shown "$(idd_cloud_shown_sum "$WORK/ct0" "$WORK/cb")" "${ATTW[@]}"
assert_exit "… shown the title and the body: dispatched" 0 "$RC"
cl create --repo o/r --title "a title" --body-file "$WORK/cb" --label bug --shown "$(idd_cloud_shown_sum "$WORK/ct0" "$WORK/cb")" "${ATTW[@]}"
assert_exit "… a label that was not in what was shown: refused" 17 "$RC"
printf 'kind=security\nreason=a secret in a commit\n' > "$IDD_CLOUD_HOLD"
printf '## Verify: #5\n\n**FAIL** — 1 blocking\n' > "$WORK/cb"
cl comment 5 --repo o/r --body-file "$WORK/cb" --shown "$(sha "$WORK/cb")" "${ATTW[@]}"
assert_exit "security hold: the Verify report is refused, shown or not" 17 "$RC"; assert_eq "… nothing reached GitHub" 0 "$(ncalls)"
printf 'garbage\n' > "$IDD_CLOUD_HOLD"; CL_ATT=1; cl comment 5 --repo o/r --body "x y z words" "${ATTW[@]}"
assert_exit "a hold file that cannot be read counts as security" 17 "$RC"
OUT="$(bash "$SCRIPT" comment 5 --repo o/r --body "plain local words" "${ATTW[@]}" 2>/dev/null)"; assert_exit "local: the hold is not read, as before" 0 $?
rm -f "$IDD_CLOUD_HOLD"
# spec-example: cloud-session-runtime / what gh-egress sends in a cloud session
CL_ATT=1; cl create --repo o/r --title "a title" --body "fine" --label "someone${AT}example.org" "${ATTW[@]}"
assert_exit "cloud: a label value is scanned too" 16 "$RC"
CL_ATT=; cl check --title "write to someone${AT}example.org" --title "plain title" --body "plain body" "${ATTW[@]}"
assert_exit "cloud: check with two titles scans the one that is not last too (every scanned part, not the digest's files)" 16 "$RC"
cl check --body "plain first part" --body "write to someone${AT}example.org" "${ATTW[@]}"
assert_exit "cloud: check with two bodies scans the second" 16 "$RC"
printf 'write to someone%sexample.org\n' "$AT" > "$WORK/cb"
CL_ATT=; cl comment 5 --repo o/r --body-file "$WORK/cb" --shown "$(sha "$WORK/cb")" "${ATTW[@]}"
assert_exit "unattended: a privacy line is refused, --shown or not" 16 "$RC"
CL_ATT=1; cl comment 5 --repo o/r --body-file "$WORK/cb" "${ATTW[@]}"; assert_exit "attended, not shown: refused" 16 "$RC"
cl comment 5 --repo o/r --body-file "$WORK/cb" --shown "$(sha "$WORK/cb")" "${ATTW[@]}"
assert_exit "attended, shown exactly this text: a privacy line that is not a credential passes" 0 "$RC"
printf 'token %sabcdefghijkl\n' "$TK" > "$WORK/cb"; cl comment 5 --repo o/r --body-file "$WORK/cb" --shown "$(sha "$WORK/cb")" "${ATTW[@]}"
assert_exit "attended, shown: a credential still does not pass" 16 "$RC"; assert_eq "… nothing reached GitHub" 0 "$(ncalls)"
rm -f "$IDD_CLOUD_HOLD"; unset IDD_CLOUD_HOLD CL_ATT

# ── #832: a pull request's title and body pass the same gates (pr-create, pr-edit) ───────────────────────────────────
# spec-example: gh-egress-call-sites / what pr-create and pr-edit send and refuse
echo "gh-egress: pr-create and pr-edit (#832)"
PRA=(pr-create --repo o/r --title "A title (#5)" --base main --head idd/5-x)
calls_reset
OUT="$(bash "$SCRIPT" "${PRA[@]}" --body "Refs #5, a clean body" "${ATT[@]}" 2>/dev/null)"; RC=$?
assert_exit "pr-create, a clean title and body: dispatched" 0 "$RC"
assert_eq "pr-create is one POST to the pulls endpoint" "api repos/o/r/pulls -X POST --input - --jq .html_url" "$(call_n 1)"
assert_eq "… and nothing else is called" 1 "$(ncalls)"
assert_eq "pr-create payload: title, body, head, base" '{"base": "main", "body": "Refs #5, a clean body", "head": "idd/5-x", "title": "A title (#5)"}' "$(payload 1)"
assert_eq "pr-create prints the one URL line gh answered with" "https://github.com/o/r/issues/123" "$OUT"
assert_grep "pr-create reads the repository before it writes" "api repos/o/r --jq" "$(cat "$FAKE_GH_CALLS.read")"
refute_grep "the body never appears in gh's argv" "a clean body" "$(tr '\0' '\n' < "$FAKE_GH_ARGV")"
printf 'Refs #5\n\nfrom a file\n' > "$WORK/prbody.md"
calls_reset; bash "$SCRIPT" pr-create -R o/r -t "T" -B main -H idd/5-x -F "$WORK/prbody.md" "${ATT[@]}" >/dev/null 2>&1
assert_eq "pr-create short flags and a body file: the bytes of the file" '{"base": "main", "body": "Refs #5\n\nfrom a file\n", "head": "idd/5-x", "title": "T"}' "$(payload 1)"

pr_refused() { # name, expected exit, arguments…: refused, and gh was not asked to write
  local name="$1" want="$2"; shift 2
  calls_reset; bash "$SCRIPT" "$@" >/dev/null 2>"$WORK/prerr"; assert_exit "$name (exit $want)" "$want" $?
  assert_eq "… and nothing was written" 0 "$(ncalls)"
}
pr_refused "pr-create without the attestation" 13 "${PRA[@]}" --body "a clean body"
pr_refused "pr-create: a home path in the body" 10 "${PRA[@]}" --body "log at /Users/alice/x.sh" "${ATT[@]}"
pr_refused "pr-create: a home path in the title" 10 pr-create --repo o/r --title "fix /Users/alice/x.sh" --base main --head b --body "clean" "${ATT[@]}"
pr_refused "pr-create: verbatim ~/.claude.json content" 10 "${PRA[@]}" --body "see /opt/priv/hidden-proj-xyz" "${ATT[@]}"
pr_refused "pr-create: an unattested mention in the body" 11 "${PRA[@]}" --body "thanks @victim for this" "${ATT[@]}"
pr_refused "pr-create: a body of white space" 15 "${PRA[@]}" --body "   " "${ATT[@]}"
pr_refused "pr-create: an email address at enforce" 10 "${PRA[@]}" --body "write to someone${A}corp-mail.io" --scrub-attested enforce
pr_refused "pr-create without --base" 14 pr-create --repo o/r --title T --head b --body "clean" "${ATT[@]}"
pr_refused "pr-create without --head" 14 pr-create --repo o/r --title T --base main --body "clean" "${ATT[@]}"
pr_refused "pr-create without --title" 14 pr-create --repo o/r --base main --head b --body "clean" "${ATT[@]}"
pr_refused "pr-create without a body" 14 pr-create --repo o/r --title T --base main --head b "${ATT[@]}"
pr_refused "pr-create with a positional" 14 "${PRA[@]}" 7 --body "clean" "${ATT[@]}"
pr_refused "pr-create with a flag it does not take (--label)" 14 "${PRA[@]}" --label bug --body "clean" "${ATT[@]}"
pr_refused "pr-create with --draft" 14 "${PRA[@]}" --draft --body "clean" "${ATT[@]}"
pr_refused "pr-create with two bodies" 14 "${PRA[@]}" --body "a long decoy body text" --body "another" "${ATT[@]}"
# --base and --head take the next token as their value, as the transport does: what follows is still scanned
for pre in --base -B --head -H; do
  pr_refused "a leak behind '$pre -b --body-file=…' is scanned" 10 pr-create --repo o/r --title T "$pre" -b --body-file="$WORK/leakbody.md" "${ATT[@]}"
done
calls_reset; bash "$SCRIPT" comment 5 --repo o/r --base main --body "a comment" "${ATT[@]}" >/dev/null 2>&1
assert_exit "the issue verbs do not take --base (exit 14)" 14 $?

calls_reset
OUT="$(bash "$SCRIPT" pr-edit 7 --repo o/r --body "a refreshed body, long enough" "${ATT[@]}" 2>/dev/null)"; RC=$?
assert_exit "pr-edit, a clean body: dispatched" 0 "$RC"
assert_grep "pr-edit reads the pull request before it writes" "api repos/o/r/pulls/7 --jq" "$(cat "$FAKE_GH_CALLS.read")"
assert_eq "pr-edit is one PATCH of the pull request" "api repos/o/r/pulls/7 -X PATCH --input - --jq .html_url" "$(call_n 1)"
assert_eq "pr-edit payload: the body only" '{"body": "a refreshed body, long enough"}' "$(payload 1)"
assert_eq "pr-edit prints one URL line" 1 "$(printf '%s\n' "$OUT" | grep -c .)"
calls_reset; bash "$SCRIPT" pr-edit https://github.com/o/r/pull/7 --title "T2 (#5)" "${ATT[@]}" >/dev/null 2>&1
assert_eq "pr-edit with a pull request URL and a title: its repository and host" "api repos/o/r/pulls/7 -X PATCH --input - --jq .html_url --hostname github.com" "$(call_n 1)"
assert_eq "pr-edit payload: the title only" '{"title": "T2 (#5)"}' "$(payload 1)"
calls_reset; bash "$SCRIPT" pr-edit 7 --repo o/r --title "T3" --body-file "$WORK/prbody.md" "${ATT[@]}" >/dev/null 2>&1
assert_eq "pr-edit payload: title and body" '{"body": "Refs #5\n\nfrom a file\n", "title": "T3"}' "$(payload 1)"
pr_refused "pr-edit without the attestation" 13 pr-edit 7 --repo o/r --body "a refreshed body, long enough"
pr_refused "pr-edit: a home path in the body" 10 pr-edit 7 --repo o/r --body "log at /Users/alice/x.sh in a long body" "${ATT[@]}"
pr_refused "pr-edit: a home path in the title" 10 pr-edit 7 --repo o/r --title "at /Users/alice/x" "${ATT[@]}"
pr_refused "pr-edit: an unattested mention" 11 pr-edit 7 --repo o/r --body "thanks @victim for all of this" "${ATT[@]}"
pr_refused "pr-edit: a near-empty body (it overwrites)" 15 pr-edit 7 --repo o/r --body "x" "${ATT[@]}"
pr_refused "pr-edit: an empty body" 15 pr-edit 7 --repo o/r --body "" "${ATT[@]}"
pr_refused "pr-edit with nothing to change" 14 pr-edit 7 --repo o/r "${ATT[@]}"
pr_refused "pr-edit without a pull request" 14 pr-edit --repo o/r --body "a refreshed body, long enough" "${ATT[@]}"
pr_refused "pr-edit with a flag it does not take (--base)" 14 pr-edit 7 --repo o/r --base main --body "a refreshed body, long enough" "${ATT[@]}"
calls_reset; FAKE_GH_WHERE_RC=1 bash "$SCRIPT" pr-edit 7 --repo o/r --body "a refreshed body, long enough" "${ATT[@]}" >/dev/null 2>"$WORK/prerr"; RC=$?
assert_exit "pr-edit when the pull request cannot be read: gh's own code, below the wrapper's band" 1 "$RC"
assert_eq "… and nothing was written" 0 "$(ncalls)"
assert_grep "… and it says so" "nothing was written" "$(cat "$WORK/prerr")"
bash "$SCRIPT" check --title "A title" --body "a clean body" "${ATT[@]}" >/dev/null 2>&1; assert_exit "check takes a title and a body (the rest run checks its text this way)" 0 $?
bash "$SCRIPT" check --title "at /Users/alice/x" --body "a clean body" "${ATT[@]}" >/dev/null 2>&1; assert_exit "check refuses a title with a home path" 10 $?

# cloud session: the digest --shown names is the title and the body, as publish-gate.sh computes it; --base and --head
# are where it goes, not part of what the person was shown
export IDD_CLOUD_HOLD="$WORK/cloud-hold"
cl() { calls_reset; OUT="$(CLAUDE_CODE_REMOTE=true CLAUDE_CODE_SESSION_ATTENDED="${CL_ATT:-}" bash "$SCRIPT" "$@" 2>"$WORK/err")"; RC=$?; }
printf 'A title (#5)' > "$WORK/prt"; printf 'Refs #5, a clean body' > "$WORK/prb"
PR_SHOWN="$(idd_cloud_shown_sum "$WORK/prt" "$WORK/prb")"
rm -f "$IDD_CLOUD_HOLD"; CL_ATT=
cl "${PRA[@]}" --body "Refs #5, a clean body" "${ATT[@]}"; assert_exit "cloud, no hold, a clean pull request: dispatched" 0 "$RC"
cl pr-create --repo o/r --title "a title in /tmp/x" --base main --head b --body "fine" "${ATT[@]}"; assert_exit "cloud: the privacy line reads the title of a pull request" 16 "$RC"
assert_eq "… and nothing was written" 0 "$(ncalls)"
printf 'kind=show-first\nreason=an outsider commented\n' > "$IDD_CLOUD_HOLD"
CL_ATT=1; cl "${PRA[@]}" --body "Refs #5, a clean body" "${ATT[@]}"; assert_exit "show-first hold, attended, not shown: refused" 17 "$RC"
cl "${PRA[@]}" --body "Refs #5, a clean body" --shown "$PR_SHOWN" "${ATT[@]}"
assert_exit "… shown the title and the body (publish-gate's digest): dispatched, --base and --head are not part of it" 0 "$RC"
cl pr-edit 7 --repo o/r --title "A title (#5)" --body "Refs #5, a clean body" --shown "$PR_SHOWN" "${ATT[@]}"
assert_exit "… pr-edit with the title and the body that were shown: dispatched" 0 "$RC"
cl pr-edit 7 --repo o/r --body "Refs #5, a clean body" --shown "$PR_SHOWN" "${ATT[@]}"
assert_exit "… pr-edit with the body only: another text than the one shown" 17 "$RC"
CL_ATT=; cl "${PRA[@]}" --body "Refs #5, a clean body" --shown "$PR_SHOWN" "${ATT[@]}"; assert_exit "show-first hold, unattended: refused, shown or not" 17 "$RC"
rm -f "$IDD_CLOUD_HOLD"; unset IDD_CLOUD_HOLD CL_ATT
# spec-example: gh-egress-call-sites / which edits are sent
# ── #345: an edit that would drop a heading of the body is refused (exit 18) ─────────────────────────────────────
# A body read that failed became an empty variable, and "" + the Current Status block passed the #275 floor and
# overwrote the whole issue. The transport now reads the body it replaces: every heading above the first
# `## Current Status` line must still be in the new body; a body it cannot read is not replaced.
unset FAKE_GH_WHERE FAKE_GH_WHERE_RC
OLD="$WORK/old-345.md"; export FAKE_GH_OLD_BODY="$OLD"
printf '%s\n' '## Problem' '' 'It breaks.' '' '## Expected' '' 'It works.' '' '---' '' '### Clarity Surface' '' \
  '| Type | Source | Question | Status |' '|---|---|---|---|' '| a | b | c | surfaced |' '' '---' '' '## Current Status' '' \
  '**Phase**: diagnosed' '' '### Key Decisions' '- old decision' > "$OLD"
STATUS_ONLY=$'---\n\n## Current Status\n\n**Phase**: implemented\n\n### Key Decisions\n- (none)'
e345() { calls_reset; bash "$SCRIPT" edit 7 --repo o/r "$@" "${ATT[@]}" >/dev/null 2>"$WORK/err345"; RC=$?; }
e345 --body "$STATUS_ONLY"
assert_exit "#345: a body that keeps only the Current Status block is refused (exit 18)" 18 "$RC"
assert_eq "#345: … nothing was written" 0 "$(ncalls)"
assert_grep "#345: … the lost headings are named" "## Problem" "$(cat "$WORK/err345")"
assert_grep "#345: … and the escape flag" "--allow-heading-loss" "$(cat "$WORK/err345")"
assert_grep "#345: the body was read before the write" "api repos/o/r/issues/7 --jq .body" "$(cat "$FAKE_GH_CALLS.read")"
ABOVE="$(sed -n '1,/^## Current Status$/p' "$OLD" | sed '$d')"
e345 --body "$ABOVE"$'\n\n'"$STATUS_ONLY"
assert_exit "#345: idd-update Branch A (everything above Current Status kept) is sent" 0 "$RC"
assert_eq "#345: … one write, the PATCH" 1 "$(ncalls)"
printf '%s\n' '## Problem' '' 'It breaks.' '' '## Expected' '' 'It works.' > "$OLD"
e345 --body "$(cat "$OLD")"$'\n\n'"$STATUS_ONLY"
assert_exit "#345: idd-update Branch B (no Current Status yet, block appended) is sent" 0 "$RC"
e345 --body $'> Blocked by #5\n\n'"$(cat "$OLD")"
assert_exit "#345: a blockquote put in front (--blocked-by) is sent" 0 "$RC"
e345 --body $'## Problem\n\nIt breaks only on Tuesdays.\n\n## Expected\n\nIt works.'
assert_exit "#345: a section corrected in place, its heading kept (/idd-edit --correct --section) is sent" 0 "$RC"
e345 --body $'## Problem\n\nIt breaks.\n\n### Clarity Surface\n\n| a |\n|---|\n| b |'
assert_exit "#345: one heading dropped (## Expected) is refused" 18 "$RC"
assert_grep "#345: … that heading is named" "## Expected" "$(cat "$WORK/err345")"
e345 --body $'## Problem\n\n## Problem\n\nIt breaks.\n\n## Expected\n\nIt works.'
assert_exit "#345: a heading written twice in the new body is fine" 0 "$RC"
printf '%s\n' '## Notes' '' 'a' '' '## Notes' '' 'b' > "$OLD"
e345 --body $'## Notes\n\na and b'
assert_exit "#345: a heading the old body has twice, kept once, is refused (counted, not only seen)" 18 "$RC"
printf '%s\n' 'Some text' '---' '' '## Current Status' '' '**Phase**: created' > "$OLD"
e345 --body $'Some text\n---\n\n'"$STATUS_ONLY"
assert_exit "#345: a setext heading an older idd-update left, kept, is sent" 0 "$RC"
e345 --body "$STATUS_ONLY"
assert_exit "#345: … the same setext heading dropped is refused" 18 "$RC"
printf '%s\n' '## Problem' '' '```' '## not a heading in Markdown, counted anyway' '```' > "$OLD"
e345 --body $'## Problem\n\nrewritten without the block'
assert_exit "#345: a heading-shaped line in a code block counts too (no parser exemption)" 18 "$RC"
# the one block left out: IDD's list of attachments not uploaded, which the upload step later removes with its heading
printf '%s\n' '## Problem' '' 'text' '' '<!-- idd:attachments-not-uploaded -->' '### Attachments not uploaded（未上傳的附件）' '' \
  '| File | Bytes | SHA-256 |' '|---|---|---|' '<!-- /idd:attachments-not-uploaded -->' > "$OLD"
e345 --body $'## Problem\n\ntext\n\n[a.pdf](https://example.test/a.pdf)'
assert_exit "#345: the upload step removes the not-uploaded list with its heading: sent" 0 "$RC"
e345 --body $'[a.pdf](https://example.test/a.pdf), long enough'
assert_exit "#345: … but dropping another heading with it is refused" 18 "$RC"
printf '%s\n' '## Problem' '<!-- idd:attachments-not-uploaded -->' '### Attachments not uploaded' > "$OLD"
e345 --body $'## Problem\n\nthe list is gone'
assert_exit "#345: a list without its closing marker is not left out" 18 "$RC"
printf '%s\n' '> ## Quoted heading' '' 'text' > "$OLD"
e345 --body $'text only, long enough'
assert_exit "#345: a heading inside a blockquote counts too" 18 "$RC"
printf '%s\n' '>   ## Problem' '' '> >  ### Nested' '' 'text' > "$OLD"
e345 --body $'text only, long enough'
assert_exit "#345: several spaces after the quote marker, or nested markers, still count" 18 "$RC"
assert_eq "#345: … nothing was written" 0 "$(ncalls)"
: > "$OLD"
e345 --body "$STATUS_ONLY"
assert_exit "#345: an empty body has no heading to lose: sent" 0 "$RC"
printf '%s\n' '## Problem' '' 'It breaks.' > "$OLD"
e345 --body "$STATUS_ONLY" --allow-heading-loss
assert_exit "#345: --allow-heading-loss sends a whole rewrite" 0 "$RC"
assert_eq "#345: … without reading the body" "" "$(cat "$FAKE_GH_CALLS.read" | grep -F -- '--jq .body' || true)"
refute_grep "#345: … and the flag reaches no gh call" "allow-heading-loss" "$(cat "$FAKE_GH_CALLS" "$FAKE_GH_CALLS.read")"
FAKE_GH_BODY_RC=1 e345 --body "$STATUS_ONLY"
assert_true "#345: a body that cannot be read is not replaced (non-zero)" '[ "$RC" -ne 0 ]'
assert_eq "#345: … nothing was written" 0 "$(ncalls)"
assert_grep "#345: … and it says so" "nothing was written" "$(cat "$WORK/err345")"
e345 --add-label triage
assert_exit "#345: a label-only edit is sent" 0 "$RC"
refute_grep "#345: … without reading the body" "--jq .body" "$(cat "$FAKE_GH_CALLS.read")"
e345 --title "a new title"
refute_grep "#345: a title-only edit does not read the body" "--jq .body" "$(cat "$FAKE_GH_CALLS.read")"
calls_reset; bash "$SCRIPT" comment 7 --repo o/r --body "a comment" --allow-heading-loss "${ATT[@]}" >/dev/null 2>&1
assert_exit "#345: --allow-heading-loss is for edit and edit-comment only (comment refuses it, exit 14)" 14 $?
calls_reset; bash "$SCRIPT" edit 7 --repo o/r --body --allow-heading-loss "${ATT[@]}" >/dev/null 2>&1
assert_exit "#345: --allow-heading-loss where the body value is expected is a split token (exit 14)" 14 $?
assert_true "#345: exit 18 is in the wrapper's table of exit codes" 'grep -qE "^#   18  " "$SCRIPT"'

# ── #858: edit-comment is held to the same rule, for the whole comment ────────────────────────────────────────────
# spec-example: gh-egress-call-sites / which comment edits are sent
NEWC="$WORK/new-858.md"
e858() { calls_reset; bash "$SCRIPT" edit-comment 9 --repo o/r --body-file "$NEWC" "$@" "${ATT[@]}" >/dev/null 2>"$WORK/err858"; RC=$?; }
printf '%s\n' '<!-- idd:comment type=diagnosis -->' '## Diagnosis' '' 'The cause.' '' '### Strategy' '' 'Change it.' > "$OLD"
printf '%s\n' '### Vagueness Pre-check' '' '- **V1**: 2 — clear' '- **V4**: 2 — clear' > "$NEWC"
e858
assert_exit "#858: a Diagnosis replaced by its audit block alone is refused (exit 18)" 18 "$RC"
assert_eq "#858: … nothing was written" 0 "$(ncalls)"
assert_grep "#858: … the lost heading is named" "## Diagnosis" "$(cat "$WORK/err858")"
assert_grep "#858: … and the escape flag" "--allow-heading-loss" "$(cat "$WORK/err858")"
assert_grep "#858: the comment was read before the write" "api repos/o/r/issues/comments/9 --jq .body" "$(cat "$FAKE_GH_CALLS.read")"
{ cat "$OLD"; printf '\n%s\n' '### Vagueness Pre-check'; } > "$NEWC"; e858
assert_exit "#858: the comment with a block appended is sent" 0 "$RC"
assert_eq "#858: … one write" 1 "$(ncalls)"
printf '%s\n' 'text above' '' '## Current Status' '' '## After it' > "$OLD"; printf '%s\n' 'text above, and nothing else' > "$NEWC"; e858
assert_exit "#858: a comment has no managed zone: a heading from Current Status on counts too" 18 "$RC"
printf '%s\n' 'no heading at all, only text' > "$OLD"; e858
assert_exit "#858: a comment without a heading has none to lose: sent" 0 "$RC"
printf '%s\n' '## Diagnosis' > "$OLD"; e858 --allow-heading-loss
assert_exit "#858: --allow-heading-loss sends a whole rewrite" 0 "$RC"
assert_eq "#858: … without reading the comment" "" "$(grep -F -- '--jq .body' "$FAKE_GH_CALLS.read" || true)"
FAKE_GH_BODY_RC=1 e858
assert_true "#858: a comment that cannot be read is not replaced (non-zero)" '[ "$RC" -ne 0 ]'
assert_eq "#858: … nothing was written" 0 "$(ncalls)"
assert_grep "#858: … and it says so" "nothing was written" "$(cat "$WORK/err858")"
unset FAKE_GH_OLD_BODY

print_summary "gh-egress"
