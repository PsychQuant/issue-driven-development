#!/usr/bin/env bash
# test.sh — fixtures for process-attachments.sh zero-attachment contract
# (PsychQuant/issue-driven-development#186)
#
# The contract (idd-diagnose SKILL.md Step 1.5): an issue with NO attachment
# URLs → empty `_manifest.json` written + exit 0. The bug: `detect_urls()` is a
# pipeline ending in grep; zero matches → grep exit 1 → pipefail → `set -e`
# kills the script at the `URLS=$(detect_urls)` assignment, silently, before
# the empty-manifest branch. THREE call sites are affected (download's URLS=,
# check's no-manifest URLS=, check's with-manifest CURRENT=), so the fixtures cover all three — plus the
# loud-failure contract: a REAL gh failure must NOT be swallowed into a fake
# "no attachments" empty manifest.
#
# gh is stubbed via PATH prepend; mode controlled by $GH_STUB_MODE
# (empty / with_url / fail). First gh-stub test in this repo.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../../process-attachments.sh"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup

# --- gh stub -----------------------------------------------------------------
STUB="$(git_fixture_mktemp)" || exit 1
cat > "$STUB/gh" <<'GHSTUB'
#!/usr/bin/env bash
# Fixtures 18+ (#636) read which repository was asked: every call is appended
# to $GH_STUB_LOG when that is set.
[ -z "${GH_STUB_LOG:-}" ] || printf '%s\n' "$*" >> "$GH_STUB_LOG"
# The script reads the issue through lib/gh-rest.sh (#416): `gh api repos/R/issues/N` and `…/comments?…&page=K`.
# porcelain() keeps each mode's issue in the shape of `gh issue view --json body,comments`; the api branch serves
# it in the REST shape.
porcelain() {
    case "${GH_STUB_MODE:-empty}" in
      empty)    printf '{"body":"## Problem\\nno attachment urls here","comments":[{"body":"plain comment"}]}\n' ;;
      with_url) printf '{"body":"spec: https://github.com/user-attachments/files/123/spec.docx ok","comments":[]}\n' ;;
      # The three ways a real issue body wraps a URL. Each used to come back
      # with the wrapper glued on, producing a link that 404s — and an
      # attachment that cannot be downloaded is an attachment that gets
      # ignored, which this plugin treats as ignoring the source.
      wrapped)  printf '{"body":"autolink <https://github.com/user-attachments/files/1/a.pdf>\\nhtml <img src=\\"https://github.com/user-attachments/assets/2/b.png\\">\\nsentence see https://github.com/user-attachments/files/3/c.pdf.","comments":[]}\n' ;;
      # one unsafe URL followed by a legitimate one — the ordering matters,
      # because the bug lost everything AFTER the refusal.
      refusable) printf '{"body":"bad https://github.com/user-attachments/files/1/%%2e%%2e%%2fpwned.txt and good https://github.com/user-attachments/files/2/safe.pdf","comments":[]}\n' ;;
      # two legitimate attachments whose last URL segment is identical
      # THREE, not two. With only two, a de-collision suffix that is constant
      # rather than URL-derived still produces two distinct names and every
      # assertion passes — the "deterministic, derived from the URL" half of the
      # fix had no control. The third one collides with the second unless the
      # suffix actually distinguishes them.
      collide)  printf '{"body":"a https://github.com/user-attachments/files/1/report.pdf and b https://github.com/user-attachments/files/2/report.pdf and c https://github.com/user-attachments/files/3/report.pdf","comments":[]}\n' ;;
      # (#382) attachments on the repo's own `attachments` release, as idd-issue
      # writes them, next to one user-attachments URL that must keep its old path.
      release)  printf '{"body":"shot https://github.com/stub/priv/releases/download/attachments/shot.png doc https://github.com/user-attachments/files/9/notes.pdf","comments":[]}\n' ;;
      # the asset GitHub renamed on upload: the URL in the body is not any
      # asset's browser_download_url, but the decoded name matches one asset
      renamed)  printf '{"body":"a https://github.com/stub/priv/releases/download/attachments/na%%20me.png","comments":[]}\n' ;;
      # an asset that is not in the release (deleted, or a typo in the body)
      gone)     printf '{"body":"a https://github.com/stub/priv/releases/download/attachments/gone.png","comments":[]}\n' ;;
      # #449 — the three URL shapes whose last segment decodes to a name that
      # is reserved inside issue-N/, an upper-case and a percent-encoded
      # manifest name, and one ordinary attachment AFTER them.
      reserved) printf '{"body":"a https://github.com/o/r/releases/download/v1/.gitignore b https://github.com/o/r/releases/download/v1/notes.txt?/.gitignore c https://github.com/user-attachments/files/123/notes.txt?x=/%%2Egitignore d https://github.com/o/r/releases/download/v1/.gitattributes e https://github.com/user-attachments/files/5/%%5Fmanifest.json f https://github.com/user-attachments/files/6/_MANIFEST.json g https://github.com/user-attachments/files/7/safe.pdf","comments":[]}\n' ;;
      # (#831) the issue is on another host: its release, its user-attachments, a github.com link beside them
      ghe)      printf '{"body":"a https://ghe.corp.test/o/r/releases/download/attachments/shot.png b https://ghe.corp.test/user-attachments/files/4/n.pdf c https://github.com/user-attachments/files/9/notes.pdf","comments":[]}\n' ;;
      # ...a host that nobody named, and a dot that is any character in a pattern
      elsewhere) printf '{"body":"a https://ghe.corp.test/o/r/releases/download/attachments/shot.png b https://ghe-corp.test/x/y/releases/download/t/z.png","comments":[]}\n' ;;
      # (#831, review) whatever $GH_STUB_BODY holds: an issue body is written by anyone
      text)     jq -n --rawfile b "$GH_STUB_BODY" '{body:$b, comments:[]}' ;;
      storage)  printf '{"body":"a https://ghe.corp.test/storage/user/7/files/ab-cd b https://ghe.corp.test/o/r/assets/7/ab-cd","comments":[]}\n' ;;
      fail)     echo "gh: network error (stub)" >&2; exit 1 ;;
    esac
}
case "${1:-} ${2:-}" in
  "api repos/"*/issues/*/comments\?*)
    json="$(porcelain)" || exit 1
    case "$2" in *"&page=1") printf '%s' "$json" | jq '[.comments[] | {body}]' ;; *) echo '[]' ;; esac; exit 0 ;;
  "api repos/"*/issues/*)
    json="$(porcelain)" || exit 1
    printf '%s' "$json" | jq '{body}'; exit 0 ;;
esac
case "${1:-}" in
  auth)   case " $* " in
            *" --hostname ghe.corp.test "*) echo "ghe-token" ;;
            *) [ -z "${GH_NO_GITHUB:-}" ] || { echo "no oauth token found for github.com" >&2; exit 1; }; echo "stub-token" ;;
          esac ;;
  api)    # gh api repos/{owner}/{repo}/releases/tags/{tag}   (#382)
    [ -n "${GH_API_LOG:-}" ] && printf '%s\n' "$2" >> "$GH_API_LOG"
    case "${GH_API_MODE:-unhandled}:$2" in
      assets:repos/stub/priv/releases/tags/attachments)
        printf '%s\n' '{"tag_name":"attachments","assets":[
          {"id":501,"name":"shot.png","browser_download_url":"https://github.com/stub/priv/releases/download/attachments/shot.png"},
          {"id":502,"name":"na me.png","browser_download_url":"https://github.com/stub/priv/releases/download/attachments/na.me.png"},
          {"id":503,"name":"other.png","browser_download_url":"https://github.com/stub/priv/releases/download/attachments/other.png"}]}' ;;
      # two assets answer to one name and no URL matches: not a lookup to trust
      twins:repos/stub/priv/releases/tags/attachments)
        printf '%s\n' '{"assets":[{"id":601,"name":"na me.png","browser_download_url":"x"},{"id":602,"name":"na me.png","browser_download_url":"y"}]}' ;;
      # a value in the id field that is not an asset id must never reach the URL
      badid:repos/stub/priv/releases/tags/attachments)
        printf '%s\n' '{"assets":[{"id":"501/../../x","name":"shot.png","browser_download_url":"https://github.com/stub/priv/releases/download/attachments/shot.png"}]}' ;;
      ghe:repos/o/r/releases/tags/attachments)
        case " $* " in *" --hostname ghe.corp.test "*) ;; *) exit 1 ;; esac
        printf '%s\n' '{"assets":[{"id":701,"name":"shot.png","browser_download_url":"https://ghe.corp.test/o/r/releases/download/attachments/shot.png"}]}' ;;
      *) echo "gh: Not Found (HTTP 404) (stub)" >&2; exit 1 ;;
    esac ;;
  *)      echo "gh-stub: unhandled: $*" >&2; exit 1 ;;
esac
GHSTUB
chmod +x "$STUB/gh"

# --- curl stub ---------------------------------------------------------------
# Added with fixture 14. Without it every "download" in this file reached the
# real network, failed, and recorded `download_failed` — so `verify` reported a
# missing file in EVERY fixture, and no assertion here could tell a successful
# download from a failed one. f13c ("the safe attachment is still collected")
# was passing on an entry whose file had never existed.
cat > "$STUB/curl" <<'CURLSTUB'
#!/usr/bin/env bash
# Content DERIVED FROM THE URL. The first version wrote the same bytes for every
# download, so every file had the same sha256 — while fixture 16`s note claimed
# the manifest kept "two rows with different sha256", and an implementation that
# downloaded the FIRST attachment twice would have passed unnoticed. A stub that
# makes all inputs identical cannot test a defect about telling them apart.
STUB_ARGS="$*"; out=""; url=""; STUB_ACCEPT=no; STUB_AUTH=no; STUB_TOK=none
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="${2:-}"; shift ;;
    -H) case "${2:-}" in "Authorization: token "*) STUB_TOK="${2#Authorization: token }" ;; esac
        case "${2:-}" in
          "Accept: application/octet-stream") STUB_ACCEPT=yes ;;
          "Authorization: token stub-token")  STUB_AUTH=yes ;;
        esac; shift ;;
    http*) url="$1" ;;
  esac
  shift
done
[ -n "$out" ] || exit 1
# (#382) one line per call: the URL, then whether the octet-stream Accept header
# and the token were sent. The loop above has consumed "$@", so the stub reads
# what it saved before parsing.
[ -n "${CURL_LOG:-}" ] && printf '%s accept=%s auth=%s\n' "$url" "$STUB_ACCEPT" "$STUB_AUTH" >> "$CURL_LOG"
[ -n "${CURL_ARGS_LOG:-}" ] && printf '%s\n' "$STUB_ARGS" >> "$CURL_ARGS_LOG"
[ -n "${CURL_TOK_LOG:-}" ] && printf '%s %s\n' "$url" "$STUB_TOK" >> "$CURL_TOK_LOG"
case "${CURL_STUB_MODE:-success}:$url" in
  all_fail:*|mixed:*/files/2/*) exit 22 ;;
  # a PRIVATE repo: the browser download URL is 404 with or without a token;
  # the API asset endpoint serves the bytes only when asked for octet-stream
  # (asked for JSON it returns the asset's metadata, not the file)
  private:https://github.com/*/releases/download/*) exit 22 ;;
  private:https://api.github.com/repos/*/releases/assets/*) [ "$STUB_ACCEPT" = yes ] && [ "$STUB_AUTH" = yes ] || exit 22 ;;
  api_down:https://api.github.com/*) exit 22 ;;
esac
printf 'stub-bytes for %s' "$url" > "$out"
CURLSTUB
chmod +x "$STUB/curl"
export PATH="$STUB:$PATH"

run_pa() { # cmd issue-number  (cwd must be the fixture workdir)
  bash "$SCRIPT" "$1" "$2" --repo stub/repo
}

echo "process-attachments zero-attachment contract"

# spec-example: issue-attachments / download for an issue without attachments
# ── Fixture 1 (download call site): zero-attachment download → exit 0, and nothing is written (#404) ──
W="$(git_fixture_mktemp)" || exit 1; cd "$W"
export GH_STUB_MODE=empty
run_pa download 7 > "$W/out1.txt" 2>&1; RC=$?
assert_exit "f1a download exit 0 on zero attachments" 0 "$RC"
refute  "f1b no manifest and no folder is left"  test -e "$W/.claude"
run_pa verify 7 >/dev/null 2>&1
assert_exit "f1c verify needs no manifest then" 0 $?
require "f1d visible output (not silent)"  grep -q 'no attachments' "$W/out1.txt"

# f1e: a manifest that is there (an attachment was taken out of the issue) is brought up to date
mkdir -p "$W/.claude/.idd/attachments/issue-7"; printf '{"issue":7,"files":[{"filename":"a.txt","url":"u"}]}\n' > "$W/.claude/.idd/attachments/issue-7/_manifest.json"
run_pa download 7 >/dev/null 2>&1
require "f1e an existing manifest has files: []"  bash -c "jq -e '.files == []' '$W/.claude/.idd/attachments/issue-7/_manifest.json' >/dev/null"

# ── Fixture 2 (check with-manifest call site): zero-attachment check WITH manifest present → exit 0 ──
#    (the third call site — proof that fixing download alone is not enough)
run_pa check 7 >/dev/null 2>&1
assert_exit "f2 check exit 0 (manifest exists, zero attachments — CURRENT= call site)" 0 $?
cd /; rm -rf "$W"

# ── Fixture 3 (check no-manifest call site): zero-attachment check with NO manifest → exit 0 ──
W="$(git_fixture_mktemp)" || exit 1; cd "$W"
run_pa check 8 > "$W/out3.txt" 2>&1; RC=$?
assert_exit "f3a check exit 0 (no manifest, zero attachments — no-manifest call site)" 0 "$RC"
require "f3b says no manifest needed"  grep -q 'no attachments' "$W/out3.txt"
cd /; rm -rf "$W"

# ── Fixture 4 (regression guard): with-attachment behavior unchanged ──
W="$(git_fixture_mktemp)" || exit 1; cd "$W"
export GH_STUB_MODE=with_url
run_pa check 9 > "$W/out4.txt" 2>&1; RC=$?
assert_exit "f4a check exit 1 when attachments exist but manifest missing" 1 "$RC"
# NB file+require (no eval): the warning contains a literal $CLAUDE_PLUGIN_ROOT,
# which assert_true's eval would re-expand under set -u -> false FAIL (#154 class)
require "f4b warning mentions manifest missing"  grep -q 'manifest missing' "$W/out4.txt"
cd /; rm -rf "$W"

# ── Fixture 5 (loud-failure contract): gh failure must NOT become an empty manifest ──
W="$(git_fixture_mktemp)" || exit 1; cd "$W"
export GH_STUB_MODE=fail
run_pa download 10 >/dev/null 2>&1
RC=$?
refute  "f5a gh failure → download exits non-zero (loud)"  test "$RC" -eq 0
refute  "f5b gh failure → NO manifest written (not swallowed as 'no attachments')"  test -e "$W/.claude/.idd/attachments/issue-10/_manifest.json"
cd /; rm -rf "$W"

# ── Fixture 6 (#189): corrupt manifest → check loud-fails (NOT false "up-to-date") ──
#    jq parse error was swallowed (2>/dev/null + || true) → empty KNOWN → false PASS.
W="$(git_fixture_mktemp)" || exit 1; cd "$W"; mkdir -p .claude/.idd/attachments/issue-11
export GH_STUB_MODE=empty
printf '{ broken json <<<<<<< HEAD\n' > .claude/.idd/attachments/issue-11/_manifest.json
run_pa check 11 > "$W/out6.txt" 2>&1; RC6=$?
refute  "f6a corrupt manifest → check exits non-zero (not false up-to-date)"  test "$RC6" -eq 0
require "f6b check says manifest corrupt (loud)"  grep -qi 'corrupt' "$W/out6.txt"
cd /; rm -rf "$W"

# ── Fixture 7 (#189): corrupt manifest → verify loud-fails (verify IS idd-close Step 1.4 gate) ──
#    process-substitution `< <(jq ... 2>/dev/null)` never propagated jq exit → MISSING=0 → false PASS.
#    Realistic corruption: git merge-conflict markers (manifest is git-tracked).
W="$(git_fixture_mktemp)" || exit 1; cd "$W"; mkdir -p .claude/.idd/attachments/issue-12
printf '{\n  "issue": 12,\n<<<<<<< HEAD\n  "files": []\n=======\n  "files": [{"filename":"a.png"}]\n>>>>>>> branch\n}\n' \
  > .claude/.idd/attachments/issue-12/_manifest.json
run_pa verify 12 > "$W/out7.txt" 2>&1; RC7=$?
refute  "f7a corrupt manifest → verify exits non-zero (not false 'all present')"  test "$RC7" -eq 0
require "f7b verify says manifest corrupt (loud)"  grep -qi 'corrupt' "$W/out7.txt"
cd /; rm -rf "$W"

# ── Fixture 8 (regression guard): VALID manifest → check + verify behavior unchanged ──
W="$(git_fixture_mktemp)" || exit 1; cd "$W"; mkdir -p .claude/.idd/attachments/issue-13
printf 'content' > .claude/.idd/attachments/issue-13/a.png
cat > .claude/.idd/attachments/issue-13/_manifest.json <<'JSON'
{"issue":13,"fetched_at":"x","fetched_by":"test","files":[{"filename":"a.png","url":"https://github.com/user-attachments/files/1/a.png","sha256":"SHA_OF_CONTENT","size_bytes":7}]}
JSON
# verify compares the content since #420, so the manifest needs the real SHA-256
sed "s/SHA_OF_CONTENT/$(printf 'content' | shasum -a 256 | cut -d' ' -f1)/" .claude/.idd/attachments/issue-13/_manifest.json > m && mv m .claude/.idd/attachments/issue-13/_manifest.json
export GH_STUB_MODE=empty
run_pa verify 13 >/dev/null 2>&1; assert_exit "f8a valid manifest + file present → verify exit 0 (unchanged)" 0 $?
run_pa check  13 >/dev/null 2>&1; assert_exit "f8b valid manifest → check exit 0 (unchanged)"               0 $?
cd /; rm -rf "$W"

# ── Fixture 9 (#189 verify): 0-byte manifest (truncated/interrupted write) → loud-fail ──
#    Parses past `jq empty` but is NOT a manifest — verify (idd-close's gate) must not false-PASS.
W="$(git_fixture_mktemp)" || exit 1; cd "$W"; mkdir -p .claude/.idd/attachments/issue-14
: > .claude/.idd/attachments/issue-14/_manifest.json            # 0 bytes
run_pa verify 14 > "$W/out9.txt" 2>&1; RC9=$?
refute  "f9a 0-byte manifest → verify exits non-zero"  test "$RC9" -eq 0
require "f9b 0-byte manifest → verify says corrupt/malformed (loud)"  grep -qiE 'corrupt|malformed' "$W/out9.txt"
cd /; rm -rf "$W"

# ── Fixture 10 (#189 verify): valid JSON but not a manifest (no .files) → loud-fail ──
W="$(git_fixture_mktemp)" || exit 1; cd "$W"; mkdir -p .claude/.idd/attachments/issue-15
printf '{"foo":1}\n' > .claude/.idd/attachments/issue-15/_manifest.json
export GH_STUB_MODE=empty
run_pa check 15 > "$W/out10.txt" 2>&1; RC10=$?
refute  "f10a schemaless manifest ({\"foo\":1}) → check exits non-zero"  test "$RC10" -eq 0
require "f10b schemaless manifest → check says corrupt/malformed (loud)"  grep -qiE 'corrupt|malformed' "$W/out10.txt"
cd /; rm -rf "$W"

# ── Fixture 11 (post-merge audit): URLs wrapped the way real issue bodies wrap
# them. The extractor's character class excluded `)` and whitespace only, so an
# autolink kept its `>`, an HTML attribute kept its `">`, and a URL at the end
# of a sentence kept the full stop. Each of those downloads 404s, and a file
# that cannot be downloaded is a source that gets ignored — the one thing the
# attachment rule says must never happen quietly.
W="$(git_fixture_mktemp)" || exit 1; cd "$W"
export GH_STUB_MODE=wrapped
run_pa download 21 > "$W/out11.txt" 2>&1
MAN11=".claude/.idd/attachments/issue-21/_manifest.json"
require "f11a wrapped-URL run still writes a manifest" test -f "$MAN11"
URLS11=$(jq -r '.files[].url, (.errors[]?.url // empty)' "$MAN11" 2>/dev/null; jq -r '.[]?.url // empty' "$MAN11" 2>/dev/null)
# Whatever the manifest ends up recording, no recorded URL may carry a wrapper.
refute_grep_re "f11b no extracted URL keeps an autolink '>'"      '>' "$URLS11"
refute_grep_re "f11c no extracted URL keeps an HTML quote"        '"' "$URLS11"
refute_grep_re "f11d no extracted URL keeps a sentence full stop" '\.$' "$URLS11"
assert_eq "f11e all three URLs were extracted" "3" "$(printf '%s\n' "$URLS11" | grep -c 'github.com')"
cd /; rm -rf "$W"

# ── Fixture 12 (#320 verify, security HIGH): percent-encoded path traversal ──
#
# `decode_filename` took `basename` FIRST and URL-decoded AFTER. basename cannot
# see a separator that is still percent-encoded, so a URL ending in
# `%2e%2e%2f%2e%2e%2fpwned.txt` passed through basename intact and only became
# `../../pwned.txt` afterwards — after which it was joined onto the attachments
# directory and resolved to `.claude/.idd/pwned.txt`, two levels up. The URL
# comes out of an issue body, so it is attacker-supplied on any repo that takes
# outside reports.
#
# The function is sourced directly: the traversal is in the NAME DERIVATION, and
# routing it through a download would test the network stub instead.
eval "$(sed -n '/^decode_filename()/,/^}/p' "$SCRIPT")"

# CORRECTED (round 11): these asserted the FLATTENED output — `pwned.txt` — which
# pinned "must accept and flatten" while the comment beside the code said
# "refuse anything that is not a plain filename". The test fixed the opposite of
# the stated requirement in place. Flattening is also unsafe on its own terms:
# `%2e%2e%2ftrusted.pdf` and `trusted.pdf` flatten to the SAME name, so a
# traversal-shaped URL on one issue can collide with, and overwrite, a real
# attachment.
refute "f12a a percent-encoded traversal is REFUSED, not flattened" \
  decode_filename 'https://github.com/user-attachments/files/1/%2e%2e%2f%2e%2e%2fpwned.txt'
# A LITERAL traversal needs no refusal: taking the URL's last path segment
# already yields a plain name, and the `..` segments never reach the filesystem.
# Refusing it would have been the wrong requirement — asserted here as the safe
# OUTCOME rather than as a rejection, so the distinction is recorded rather than
# rediscovered.
assert_eq "f12b a literal traversal yields a plain name, no escape" \
  "pwned.txt" \
  "$(decode_filename 'https://github.com/user-attachments/files/1/../../pwned.txt')"
# The collision this prevents, asserted directly rather than implied.
if decode_filename 'https://x/%2e%2e%2ftrusted.pdf' >/dev/null 2>&1; then
  fail "f12c a traversal-shaped URL cannot collide with a real attachment name" \
       "it produced a name instead of being refused"
else
  pass "f12c a traversal-shaped URL cannot collide with a real attachment name"
fi
assert_eq "f12d ...while the real attachment keeps its name" \
  "trusted.pdf" "$(decode_filename 'https://x/trusted.pdf')"
# A leading dash could be read as an option by anything downstream. The previous
# guard was a no-op: it prepended `./` and stripped it again, so `%2d%2drf` still
# came out as `--rf`. Nothing asserted it, so nothing noticed.
refute "f12e a name that decodes to a leading dash is refused" \
  decode_filename 'https://x/%2d%2drf'
# The legitimate cases must survive — CJK and spaces are ordinary here, and
# mangling them would break the manifest-to-disk correspondence.
assert_eq "f12f percent-encoded spaces and CJK still decode" \
  "報告 final.pdf" \
  "$(decode_filename 'https://github.com/user-attachments/files/2/%E5%A0%B1%E5%91%8A%20final.pdf')"
assert_eq "f12g trailing markdown punctuation is still stripped" \
  "normal.png" \
  "$(decode_filename 'https://github.com/user-attachments/files/3/normal.png)')"
refute "f12h a name that decodes to '..' is refused outright" \
  decode_filename 'https://x/%2e%2e'

# ── Fixture 13: a refused filename must SKIP that URL, not kill the run ──
#
# `filename=$(decode_filename "$url")` propagates the refusal, and under
# `set -euo pipefail` that aborted the whole download — every attachment after
# the unsafe one lost, with a partial manifest written or none at all. The
# refusal was correct; leaving it to errexit was not.
W="$(git_fixture_mktemp)" || exit 1; cd "$W"
export GH_STUB_MODE=refusable
# stderr kept SEPARATE. This block used to fold `2>&1` and then assert the
# refusal was "visible on stderr" — which an implementation printing only to
# stdout also satisfies, and in a caller that machine-reads or discards stdout
# the refusal is then silent. The claim and the check disagreed.
run_pa download 22 > "$W/out13.txt" 2> "$W/err13.txt"; RC13=$?
MAN13=".claude/.idd/attachments/issue-22/_manifest.json"
require "f13a a refused name does not abort the run" test -f "$MAN13"
require "f13b the refusal is recorded, not silently dropped" \
  bash -c 'jq -e ".files[] | select(.error == \"unsafe_filename\")" "$0" >/dev/null' "$MAN13"
require "f13c the SAFE attachment beside it is still collected" \
  bash -c 'jq -e ".files[] | select(.filename == \"safe.pdf\" and .error == null)" "$0" >/dev/null' "$MAN13"
require "f13c2 ...and actually landed on disk" \
  test -f ".claude/.idd/attachments/issue-22/safe.pdf"
require "f13d and the refusal is visible on stderr" grep -q 'refusing an unsafe' "$W/err13.txt"
assert_exit "f13e incomplete download exits 1 after writing the full manifest" 1 "$RC13"
require "f13f failure count is visible on stderr" grep -q '1 attachment(s) failed or refused' "$W/err13.txt"

# ── Fixture 14: the refusal must not poison the two manifest CONSUMERS ──
#
# The refusal above records `{filename: null, ...}`. `verify` read filenames
# with `jq -r ".files[].filename"`, which prints the literal string `null` for
# that entry; `[ -z "$filename" ]` is false, so it tested `-f "$ATTACH_DIR/null"`,
# counted a missing file and exited 1. And `verify` is idd-close Step 1.4.
#
# What makes that different from the `download_failed` entry it resembles:
# download_failed keeps a real filename and is TRANSIENT — the remediation the
# script prints ("re-fetch") clears it. A refusal is DETERMINISTIC: re-fetching
# reproduces the same refusal and the same null. So the issue could never be
# closed again, with a diagnostic naming a file called `null`.
#
# The two consumers were failing in OPPOSITE directions, which is why both are
# pinned here: `verify` hard-failed forever, while `check` read `.files[].url`,
# found the refused URL among the known ones, and reported "up-to-date" — a
# silent pass over an attachment that is not on disk and never will be.
# Output captured to a FILE first, then asserted against. `run_pa` is a shell
# function, so `bash -c "run_pa ..."` runs it in a shell that never sourced it:
# the command fails, the pipeline prints nothing, and a negative grep passes for
# the wrong reason. The first cut of f14a did exactly that and was vacuous.
run_pa verify 22 > "$W/out14.txt" 2>&1; RC14=$?
run_pa check  22 > "$W/out14chk.txt" 2>&1; RC14CHK=$?
refute_grep "f14a verify does not report a file literally named 'null'" \
  "references null" "$(cat "$W/out14.txt")"
require "f14b verify still succeeds — a refusal is a recorded state, not drift" \
  bash -c '[ "$0" = 0 ]' "$RC14"
# Needles unique to the line each one is about. The first cut grepped for the
# bare word "refused", which BOTH the summary line and the per-URL disclosure
# line contain — so deleting either left the other to satisfy the assertion, and
# mutating the summary line away kept the suite green. An assertion whose needle
# is satisfied by a neighbouring mechanism tests nothing.
assert_grep "f14c verify says so out loud rather than passing in silence" \
  "were refused at download time" "$(cat "$W/out14.txt")"
assert_grep "f14c2 ...and names which URL, so it can be acted on" \
  "refused: https://github.com/user-attachments/files/1/" "$(cat "$W/out14.txt")"
assert_grep "f14c3 ...and says not to cite it in the closing comment" \
  "do NOT reference them in the closing comment" "$(cat "$W/out14.txt")"
assert_grep "f14d check reports the refusal too, instead of a bare up-to-date" \
  "permanently unavailable, not re-fetchable" "$(cat "$W/out14chk.txt")"
assert_grep "f14d2 ...and still reports the manifest itself as up-to-date" \
  "Manifest up-to-date" "$(cat "$W/out14chk.txt")"
require "f14d3 ...and check exits 0 — a refusal is a recorded state, not drift" \
  bash -c '[ "$0" = 0 ]' "$RC14CHK"
# CONTROL: a genuinely absent file must STILL block. Without this, the fix
# above could have been "skip everything", which passes f14a-f14c and removes
# the gate. Delete the safe attachment and verify must fail again.
rm -f .claude/.idd/attachments/issue-22/safe.pdf
run_pa verify 22 > "$W/out14e.txt" 2>&1; RC14E=$?
require "f14e a REAL missing file still fails verify (the gate survives)" \
  bash -c '[ "$0" = 1 ]' "$RC14E"
require "f14f ...and names the actual file, not 'null'" \
  grep -q 'references safe.pdf' "$W/out14e.txt"
cd /; rm -rf "$W"

# ── Fixture 15: the control-character guard must be able to fire ──
#
# `dec=$(... python3 ...)` is a command substitution, and command substitution
# STRIPS NUL bytes and trailing newlines before the value is ever assigned. So
# `case "$dec" in *[[:cntrl:]]*) return 1` could not see either of them: the
# guard was written for exactly the inputs it cannot observe. `trusted.pdf%00`
# and `trusted.pdf%0A` both decoded to `trusted.pdf` — the same target as a
# legitimate `trusted.pdf`, which is the collision the refuse-don't-flatten
# change exists to prevent, arriving through the guard meant to stop it.
#
# Separately, `urllib.parse.unquote` replaces invalid UTF-8 with U+FFFD by
# default, so `%FF.txt` and `%FE.txt` both become the same name.
#
# Extracted and run directly, because these inputs cannot survive a round trip
# through the test harness's own shell either.
DF=$(sed -n '/^decode_filename()/,/^}/p' "$SCRIPT")
require "decode_filename could be extracted" bash -c '[ -n "$0" ]' "$DF"
probe_df() {  # $1 = url ; prints RC:<rc> and the output
  bash -c "$DF"'
    if out=$(decode_filename "$1"); then printf "ACCEPT:%s" "$out"; else printf "REFUSE"; fi
  ' _ "$1"
}
# EXACT match, not a substring. `ACCEPT:REFUSE-me.pdf` contains "REFUSE", so the
# unanchored form could not tell a refusal from an accepted filename that
# happens to say the word.
assert_eq "f15a a NUL escape is refused, not silently dropped" \
  "REFUSE" "$(probe_df 'https://x/files/1/trusted.pdf%00')"
assert_eq "f15b a trailing-newline escape is refused" \
  "REFUSE" "$(probe_df 'https://x/files/1/trusted.pdf%0A')"
assert_eq "f15c an embedded newline is refused too" \
  "REFUSE" "$(probe_df 'https://x/files/1/tru%0Asted.pdf')"
assert_eq "f15d invalid UTF-8 is refused rather than folded to U+FFFD" \
  "REFUSE" "$(probe_df 'https://x/files/1/%FF.txt')"
# CONTROL: the ordinary name must still be accepted, or "refuse everything"
# would pass every line above.
# The two invalid-UTF-8 bytes the comment names as colliding are BOTH tested.
# Only %FF was, so "and %FE folds to the same name" was an unchecked claim.
assert_eq "f15d2 the OTHER invalid byte the note names is refused too" \
  "REFUSE" "$(probe_df 'https://x/files/1/%FE.txt')"
assert_eq "f15d3 a carriage return is refused" \
  "REFUSE" "$(probe_df 'https://x/files/1/tru%0Dsted.pdf')"
assert_eq "f15d4 a tab is refused" \
  "REFUSE" "$(probe_df 'https://x/files/1/tru%09sted.pdf')"
assert_eq "f15e a plain filename is still accepted" \
  "ACCEPT:trusted.pdf" "$(probe_df 'https://x/files/1/trusted.pdf')"
assert_eq "f15f ...and a percent-encoded space still decodes" \
  "ACCEPT:my report.pdf" "$(probe_df 'https://x/files/1/my%20report.pdf')"

# ── Fixture 16: two different URLs, same basename ──
#
# The name comes from the URL's last segment only, and `curl -o` writes straight
# to it, so two legitimate attachments called `report.pdf` from different repos
# overwrite each other. The manifest keeps BOTH rows — same filename, different
# url, different sha256 — and `verify` only checks that the path exists, so it
# reports success over an attachment that is irrecoverably gone.
W="$(git_fixture_mktemp)" || exit 1; cd "$W"
export GH_STUB_MODE=collide
run_pa download 33 > "$W/out16.txt" 2>&1
MAN16=".claude/.idd/attachments/issue-33/_manifest.json"
require "f16a all three attachments are recorded" \
  bash -c '[ "$(jq ".files | length" "$0")" = 3 ]' "$MAN16"
require "f16b ...under THREE DISTINCT filenames" \
  bash -c '[ "$(jq -r "[.files[].filename] | unique | length" "$0")" = 3 ]' "$MAN16"
require "f16c ...and both files exist on disk" \
  bash -c 'for f in $(jq -r ".files[].filename" "$0"); do [ -f ".claude/.idd/attachments/issue-33/$f" ] || exit 1; done' "$MAN16"
run_pa verify 33 > "$W/out16v.txt" 2>&1
require "f16d verify passes with both present" bash -c '[ "$0" = 0 ]' "$?"
# The point of the de-collision is that BOTH attachments survive — so the two
# files must differ, and each must match the URL it was recorded against.
require "f16e every file really holds different content" \
  bash -c '
    d=".claude/.idd/attachments/issue-33"
    n=$(jq -r ".files[].filename" "$0" | wc -l | tr -d " ")
    u=$(for f in $(jq -r ".files[].filename" "$0"); do shasum -a 256 "$d/$f" | cut -d" " -f1; done | sort -u | wc -l | tr -d " ")
    [ "$n" = "$u" ]' "$MAN16"
require "f16f ...and each file matches the URL its manifest row names" \
  bash -c '
    d=".claude/.idd/attachments/issue-33"
    jq -r ".files[] | \"\(.filename)\t\(.url)\"" "$0" | while IFS="$(printf "\t")" read -r fn u; do
      grep -qF -- "$u" "$d/$fn" || exit 1
    done' "$MAN16"
cd /; rm -rf "$W"

# ── Fixture 18 (#449): names that are reserved inside issue-N/ ──
#
# `.gitignore` and `.gitattributes` are read by git from the directory they sit
# in, and the documented ignore example makes git enter `issue-N/` (to re-include
# the manifest) — so a downloaded `.gitignore` holding `!*` un-ignores whatever
# else is there. `_manifest.json` is the script's own output path. All three are
# plain filenames, so nothing before #449 refused them.
#
# The name derivation first (sourced function, fixture 12's way) …
refute "f18a .gitignore as the last segment is refused" \
  decode_filename 'https://github.com/o/r/releases/download/v1/.gitignore'
refute "f18b .gitignore after a '?/' is refused" \
  decode_filename 'https://github.com/o/r/releases/download/v1/notes.txt?/.gitignore'
refute "f18c a percent-encoded .gitignore after '?x=/' is refused" \
  decode_filename 'https://github.com/user-attachments/files/123/notes.txt?x=/%2Egitignore'
refute "f18d .gitattributes is refused" \
  decode_filename 'https://github.com/o/r/releases/download/v1/.gitattributes'
refute "f18e _manifest.json is refused" \
  decode_filename 'https://github.com/user-attachments/files/5/_manifest.json'
refute "f18f a percent-encoded _manifest.json is refused" \
  decode_filename 'https://github.com/user-attachments/files/5/%5Fmanifest.json'
refute "f18g the refusal is case-insensitive (_MANIFEST.json)" \
  decode_filename 'https://github.com/user-attachments/files/6/_MANIFEST.json'
refute "f18h the refusal is case-insensitive (.GitIgnore)" \
  decode_filename 'https://github.com/o/r/releases/download/v1/.GitIgnore'
refute "f18i the refusal is case-insensitive (.GITATTRIBUTES)" \
  decode_filename 'https://github.com/o/r/releases/download/v1/.GITATTRIBUTES'
# The status is 3, not the generic 1 — that is how the caller knows the reason.
decode_filename 'https://github.com/o/r/releases/download/v1/.gitignore' >/dev/null 2>&1
assert_exit "f18j a reserved name returns status 3" 3 $?
decode_filename 'https://x/%2e%2e%2ftrusted.pdf' >/dev/null 2>&1
assert_exit "f18k any other refusal still returns status 1" 1 $?
# CONTROL: only the exact names are reserved. A name that merely contains one
# is an ordinary attachment and must keep its name.
assert_eq "f18l 'my.gitignore' is an ordinary name" \
  "my.gitignore" "$(decode_filename 'https://x/files/1/my.gitignore')"
assert_eq "f18m '.gitignore.txt' is an ordinary name" \
  ".gitignore.txt" "$(decode_filename 'https://x/files/1/.gitignore.txt')"
assert_eq "f18n 'x_manifest.json' is an ordinary name" \
  "x_manifest.json" "$(decode_filename 'https://x/files/1/x_manifest.json')"
assert_eq "f18o 'manifest.json' is an ordinary name" \
  "manifest.json" "$(decode_filename 'https://x/files/1/manifest.json')"

# … then a whole download: nothing reserved reaches the disk, every refusal is
# recorded with its reason, and the ordinary attachment after them is collected.
W="$(git_fixture_mktemp)" || exit 1; cd "$W"
export GH_STUB_MODE=reserved
run_pa download 44 > "$W/out18.txt" 2> "$W/err18.txt"; RC18=$?
D18=".claude/.idd/attachments/issue-44"
MAN18="$D18/_manifest.json"
assert_exit "f18p a download with refused names exits 1" 1 "$RC18"
assert_file_absent "f18q no .gitignore written into issue-N/" "$D18/.gitignore"
assert_file_absent "f18r no .gitattributes written into issue-N/" "$D18/.gitattributes"
assert_eq "f18s issue-N/ holds the manifest and the ordinary attachment only" \
  "_manifest.json safe.pdf" "$(ls -A "$D18" | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"
require "f18t _manifest.json is the generated manifest, not attachment bytes" \
  bash -c 'jq -e "type == \"object\" and .issue == 44 and (.files | type) == \"array\"" "$0" >/dev/null' "$MAN18"
refute_output_grep "f18u ...and holds none of the stub's download bytes" 'stub-bytes for' "$MAN18"
assert_eq "f18v all six reserved URLs are recorded as refused, with the reason" \
  "6" "$(jq '[.files[] | select(.filename == null and .error == "unsafe_filename" and .reason == "reserved_name")] | length' "$MAN18")"
assert_eq "f18w the ordinary attachment after them is collected" \
  "1" "$(jq '[.files[] | select(.filename == "safe.pdf" and .error == null)] | length' "$MAN18")"
assert_eq "f18x nothing else is in the manifest" "7" "$(jq '.files | length' "$MAN18")"
assert_output_grep "f18y the refusal names the rule on stderr" 'refusing a reserved attachment filename' "$W/err18.txt"
# A traversal-shaped refusal keeps its old shape: no reason key.
export GH_STUB_MODE=refusable
run_pa download 45 > /dev/null 2>&1
assert_eq "f18z a non-reserved refusal records no reason" \
  "1" "$(jq '[.files[] | select(.error == "unsafe_filename" and (has("reason") | not))] | length' ".claude/.idd/attachments/issue-45/_manifest.json")"
# The consumers treat a reserved refusal like any other refusal (fixture 14).
# verify reports it and does not block (a refusal is a recorded state, not drift).
run_pa verify 44 > "$W/out18v.txt" 2>&1; RC18V=$?
assert_exit "f18A verify does not block on a reserved-name refusal" 0 "$RC18V"
assert_output_grep "f18B ...and counts all six out loud" '6 attachment(s) were refused at download time' "$W/out18v.txt"
refute_output_grep "f18B2 ...without looking for a file called null" 'references null' "$W/out18v.txt"
export GH_STUB_MODE=reserved
run_pa check 44 > "$W/out18c.txt" 2>&1; RC18C=$?
assert_exit "f18B4 check exits 0 — the refused URLs are known, not drift" 0 "$RC18C"
assert_output_grep "f18B3 check reports them as permanently unavailable" 'permanently unavailable, not re-fetchable' "$W/out18c.txt"
# With the documented ignore example in place, a private file beside the
# attachments stays ignored after the download — the #420 situation the
# reserved names protect.
git_fixture_init . -b main
printf '%s\n' '.claude/.idd/attachments/*/*' '!.claude/.idd/attachments/*/_manifest.json' > .gitignore
printf 'private\n' > "$D18/private-notes.txt"
require "f18C a private file beside the attachments is still ignored" git check-ignore -q "$D18/private-notes.txt"
refute "f18D ...and the manifest is still trackable" git check-ignore -q "$MAN18"
cd /; rm -rf "$W"

# ── Fixture 17 (#394): transient failures are visible to the caller ──
for mode in all_fail mixed success; do
  W="$(git_fixture_mktemp)" || exit 1; cd "$W"
  export GH_STUB_MODE=collide CURL_STUB_MODE="$mode"
  run_pa download 34 > "$W/out.txt" 2> "$W/err.txt"; RC=$?
  MAN=".claude/.idd/attachments/issue-34/_manifest.json"
  assert_eq "$mode records every attempted URL" 3 "$(jq '.files | length' "$MAN")"
  case "$mode" in
    all_fail) expected_rc=1; failures=3 ;;
    mixed) expected_rc=1; failures=1 ;;
    success) expected_rc=0; failures=0 ;;
  esac
  assert_exit "$mode reports download outcome" "$expected_rc" "$RC"
  assert_eq "$mode records exact failure count" "$failures" "$(jq '[.files[] | select(.error == "download_failed")] | length' "$MAN")"
  if [ "$failures" -gt 0 ]; then
    require "$mode reports failure summary on stderr" grep -q "$failures attachment(s) failed or refused" "$W/err.txt"
  fi
  if [ "$mode" = mixed ]; then
    require "mixed failure preserves later successful download" bash -c '
      f=$(jq -r ".files[] | select(.url | endswith(\"/files/3/report.pdf\")) | .filename" "$1")
      test -f ".claude/.idd/attachments/issue-34/$f"
    ' _ "$MAN"
  fi
  cd /; rm -rf "$W"
done
unset CURL_STUB_MODE

# ── Fixture 18 (#382, #329): a release asset on a PRIVATE repo ──
#
# The browser download URL does not take a token: on a private repo it is 404
# either way, so every attachment idd-issue uploaded to the repo's own
# `attachments` release came back `download_failed`. Public repos never showed
# it, and the #287 fixtures used a curl stub that answered every URL. The stub
# now has a `private` mode: browser URL 404, API asset endpoint 200 — and only
# when the request carries the token and asks for octet-stream.
API18="https://api.github.com/repos/stub/priv/releases/assets"
BROWSER18="https://github.com/stub/priv/releases/download/attachments"
run18() {   # gh-issue-mode gh-api-mode curl-mode issue → $W/out $W/err $W/rc $W/curl.log $W/api.log
  W="$(git_fixture_mktemp)" || exit 1; cd "$W"
  export GH_STUB_MODE="$1" GH_API_MODE="$2" CURL_STUB_MODE="$3" CURL_LOG="$W/curl.log" GH_API_LOG="$W/api.log"
  : > "$CURL_LOG"; : > "$GH_API_LOG"
  run_pa download "$4" > "$W/out" 2> "$W/err"; echo $? > "$W/rc"
  MAN18=".claude/.idd/attachments/issue-$4/_manifest.json"
  DIR18=".claude/.idd/attachments/issue-$4"
}
end18() { cd /; rm -rf "$W"; unset GH_API_MODE CURL_STUB_MODE CURL_LOG GH_API_LOG; }

# 18a–h: private repo, asset found by its browser_download_url
run18 release assets private 40
assert_exit "f18a private repo: download exits 0" 0 "$(cat "$W/rc")"
assert_eq  "f18b ...no attachment is recorded as failed" 0 "$(jq '[.files[] | select(.error != null)] | length' "$MAN18")"
assert_eq  "f18c ...the file holds the bytes the API asset endpoint served" \
  "stub-bytes for $API18/501" "$(cat "$DIR18/shot.png" 2>/dev/null)"
assert_eq  "f18d ...the manifest still names the URL that is in the issue body" \
  "$BROWSER18/shot.png" "$(jq -r '.files[] | select(.filename == "shot.png") | .url' "$MAN18")"
assert_output_grep "f18e ...the asset fetch sent the token and asked for octet-stream" \
  "$API18/501 accept=yes auth=yes" "$W/curl.log"
assert_eq  "f18f ...one release lookup, for the tag in the URL" \
  "repos/stub/priv/releases/tags/attachments" "$(cat "$W/api.log")"
assert_eq  "f18g ...a user-attachments URL is fetched as before (no Accept header, no lookup)" \
  "https://github.com/user-attachments/files/9/notes.pdf accept=no auth=yes" "$(grep 'user-attachments' "$W/curl.log")"
refute_output_grep "f18h ...the browser URL was not needed" "$BROWSER18/shot.png" "$W/curl.log"
end18

# 18i–k: POSITIVE CONTROL — the same private repo with the lookup unavailable is
# what the script did before: browser URL only, 404, download_failed, exit 1.
# If this passed like 18a, the `private` stub mode would not be testing anything.
run18 release unhandled private 41
assert_exit "f18i control: private repo without the asset lookup fails loudly" 1 "$(cat "$W/rc")"
assert_eq  "f18j ...the release asset is recorded download_failed" \
  "$BROWSER18/shot.png" "$(jq -r '.files[] | select(.error == "download_failed") | .url' "$MAN18")"
assert_output_grep "f18k ...after trying the browser URL" "$BROWSER18/shot.png accept=no auth=yes" "$W/curl.log"
end18

# 18l–m: a repo the release lookup cannot answer for, browser URL works (public)
run18 release unhandled success 42
assert_exit "f18l lookup unavailable + browser URL works: exits 0" 0 "$(cat "$W/rc")"
assert_eq  "f18m ...the file came from the browser URL, as before" \
  "stub-bytes for $BROWSER18/shot.png" "$(cat "$DIR18/shot.png" 2>/dev/null)"
end18

# 18n–o: lookup answers but the API fetch fails → the browser URL is still tried
run18 release assets api_down 43
assert_exit "f18n API fetch fails + browser URL works: exits 0" 0 "$(cat "$W/rc")"
assert_eq  "f18o ...both were tried, API first" \
  "$API18/501 $BROWSER18/shot.png" "$(grep -v user-attachments "$W/curl.log" | cut -d' ' -f1 | tr '\n' ' ' | sed 's/ $//')"
end18

# 18p–q: GitHub renamed the asset, so no browser_download_url equals the URL in
# the body; the decoded file name picks out exactly one asset.
run18 renamed assets private 44
assert_exit "f18p renamed asset: matched by name, exits 0" 0 "$(cat "$W/rc")"
assert_output_grep "f18q ...and the asset fetched is the one with that name" "$API18/502 accept=yes auth=yes" "$W/curl.log"
end18

# 18r–t: lookups that must not be trusted fall back instead of guessing
run18 renamed twins private 45
assert_exit "f18r two assets with the name and no URL match: not guessed, fails loudly" 1 "$(cat "$W/rc")"
refute_output_grep "f18s ...no asset endpoint was fetched" "$API18/" "$W/curl.log"
end18
run18 gone assets private 46
assert_exit "f18t asset not in the release: fails loudly" 1 "$(cat "$W/rc")"
end18
run18 release badid private 47
refute_output_grep "f18u an id that is not a number never reaches a URL" "api.github.com" "$W/curl.log"
assert_exit "f18v ...and the download fails loudly" 1 "$(cat "$W/rc")"
end18
# ── Fixtures 18-23 (#636, #321): the target repo when --repo is not passed ──
# The walk-up stops at a repository boundary (a directory with .git and an IDD
# configuration file, references/config-protocol.md mechanism 4); when no
# configuration names github_repo, the origin remote answers (mechanism 5).
# HOME is a directory outside the fixture so that only the boundary rule, not
# the $HOME stop, can end the walk.
export GH_STUB_MODE=empty
asked() { sed -n 's#^api repos/\([^/]*/[^/]*\)/issues/.*#\1#p' "$1" | sort -u | tr '\n' ' '; }
new_repo() { # dir [origin-url]
  git_fixture_init "$1"
  [ -z "${2:-}" ] || git -C "$1" remote add origin "$2"
}

# f18: the case of #636. Inner clone under an outer repo; the inner configuration
# sets only `ci`. The outer github_repo must not be used.
W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
new_repo "$W/outer" "https://github.com/outer-owner/outer.git"
mkdir -p "$W/outer/.claude/.idd"; printf '{"github_repo":"outer-owner/outer"}\n' > "$W/outer/.claude/.idd/local.json"
new_repo "$W/outer/tools/inner" "git@github.com:inner-owner/inner.git"
mkdir -p "$W/outer/tools/inner/.claude/.idd"; printf '{"ci":{"command":"true"}}\n' > "$W/outer/tools/inner/.claude/.idd/local.json"
cd "$W/outer/tools/inner"
HOME="$W/home" bash "$SCRIPT" download 5 > "$W/out.txt" 2> "$W/err.txt"; RC=$?
assert_exit "f18a inner configuration without github_repo: download exits 0" 0 "$RC"
assert_eq   "f18b the issue is read from the inner repo's origin, not the outer github_repo" "inner-owner/inner " "$(asked "$GH_STUB_LOG")"
require     "f18c stderr says the repo came from the origin remote" grep -q 'origin remote: inner-owner/inner' "$W/err.txt"
# the same with the legacy configuration path
rm -rf .claude; mkdir -p .claude; printf '{"ci":{"command":"true"}}\n' > .claude/issue-driven-dev.local.json; : > "$GH_STUB_LOG"
HOME="$W/home" bash "$SCRIPT" check 5 >/dev/null 2>&1
assert_eq   "f18d legacy configuration path is a boundary too" "inner-owner/inner " "$(asked "$GH_STUB_LOG")"
cd /; rm -rf "$W"

# f19 (#321): no configuration anywhere, origin names the repo (https and scp forms, with and without .git).
for url in "https://github.com/solo-owner/solo.git" "git@github.com:solo-owner/solo.git" "https://github.com/solo-owner/solo" "ssh://git@github.com/solo-owner/solo.git/"; do
  W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
  new_repo "$W/solo" "$url"; mkdir -p "$W/solo/sub/dir"; cd "$W/solo/sub/dir"
  HOME="$W/home" bash "$SCRIPT" download 6 >/dev/null 2>&1; RC=$?
  assert_exit "f19a no configuration, origin $url: download exits 0" 0 "$RC"
  assert_eq   "f19b ...and reads the issue from solo-owner/solo" "solo-owner/solo " "$(asked "$GH_STUB_LOG")"
  cd /; rm -rf "$W"
done

# f20: a clone with no configuration of its own under a directory that has one
# still takes the configuration above it (cascading configuration is unchanged).
W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
new_repo "$W/outer" "https://github.com/outer-owner/outer.git"
mkdir -p "$W/outer/.claude/.idd"; printf '{"github_repo":"tracker-owner/tracker"}\n' > "$W/outer/.claude/.idd/local.json"
new_repo "$W/outer/.claude/worktrees/rest-7" "https://github.com/outer-owner/outer.git"
cd "$W/outer/.claude/worktrees/rest-7"
HOME="$W/home" bash "$SCRIPT" download 7 >/dev/null 2>&1
assert_eq   "f20 a clone without a configuration takes github_repo from the configuration above" "tracker-owner/tracker " "$(asked "$GH_STUB_LOG")"
cd /; rm -rf "$W"

# f21: a configuration at the boundary that names github_repo wins over origin.
W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
new_repo "$W/r" "https://github.com/code-owner/code.git"
mkdir -p "$W/r/.claude/.idd"; printf '{"github_repo":"tracker-owner/tracker"}\n' > "$W/r/.claude/.idd/local.json"
cd "$W/r"
HOME="$W/home" bash "$SCRIPT" download 8 >/dev/null 2>&1
assert_eq   "f21 github_repo in the configuration wins over the origin remote" "tracker-owner/tracker " "$(asked "$GH_STUB_LOG")"
cd /; rm -rf "$W"

# f22: boundary without github_repo and without a usable origin -> exit 2, nothing asked, no manifest.
for origin in "" "/srv/git/outer-owner/outer.git" "file:///srv/git/outer-owner/outer.git"; do
  W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"; : > "$GH_STUB_LOG"
  new_repo "$W/outer" "https://github.com/outer-owner/outer.git"
  mkdir -p "$W/outer/.claude/.idd"; printf '{"github_repo":"outer-owner/outer"}\n' > "$W/outer/.claude/.idd/local.json"
  new_repo "$W/outer/tools/inner" "$origin"
  mkdir -p "$W/outer/tools/inner/.claude/.idd"; printf '{"ci":{"command":"true"}}\n' > "$W/outer/tools/inner/.claude/.idd/local.json"
  cd "$W/outer/tools/inner"
  HOME="$W/home" bash "$SCRIPT" download 9 > "$W/out.txt" 2> "$W/err.txt"; RC=$?
  assert_exit "f22a no github_repo and origin [${origin:-none}]: exit 2" 2 "$RC"
  assert_eq   "f22b ...no repository is asked" "" "$(asked "$GH_STUB_LOG")"
  require     "f22c ...the message names --repo" grep -q -- '--repo owner/repo' "$W/err.txt"
  refute      "f22d ...and no manifest is written" test -e ".claude/.idd/attachments/issue-9/_manifest.json"
  cd /; rm -rf "$W"
done

# f23: --repo still wins over everything (unchanged).
W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
new_repo "$W/r" "https://github.com/code-owner/code.git"; cd "$W/r"
HOME="$W/home" bash "$SCRIPT" download 10 --repo flag-owner/flag >/dev/null 2>&1
assert_eq   "f23 --repo wins over the origin remote" "flag-owner/flag " "$(asked "$GH_STUB_LOG")"
cd /; rm -rf "$W"
# ── Fixtures 24-32 (#636, second part): the walk ends at the top of the git repository ──
# spec-example: issue-attachments / where the target comes from
# run_in <dir> <issue> [env assignments...] -> RC; stdout/stderr in $W/out.txt, $W/err.txt
run_in() {
  local d="$1" n="$2"; shift 2
  : > "$GH_STUB_LOG"
  ( cd "$d" && env -u GH_HOST HOME="$W/home" ${@+"$@"} bash "$SCRIPT" download "$n" > "$W/out.txt" 2> "$W/err.txt" ); RC=$?
}
outer_with_config() { # the repository above, whose configuration names a repository
  new_repo "$W/outer" "https://github.com/outer-owner/outer.git"
  mkdir -p "$W/outer/.claude/.idd"; printf '{"github_repo":"%s"}\n' "${1:-outer-owner/outer}" > "$W/outer/.claude/.idd/local.json"
}

# f24: the inner clone has no IDD configuration at all and is another repository.
W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
outer_with_config
new_repo "$W/outer/tools/inner" "git@github.com:inner-owner/inner.git"; mkdir -p "$W/outer/tools/inner/src"
run_in "$W/outer/tools/inner/src" 24
assert_exit "f24a inner clone without any configuration: download exits 0" 0 "$RC"
assert_eq   "f24b ...and the issue is read from the inner origin, not the outer github_repo" "inner-owner/inner " "$(asked "$GH_STUB_LOG")"
require     "f24c ...stderr says the repo came from the origin remote" grep -q 'origin remote: inner-owner/inner' "$W/err.txt"
cd /; rm -rf "$W"

# f25: a legacy .md configuration that names no github_repo is a configuration too: the walk ends there.
W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
outer_with_config
new_repo "$W/outer/tools/inner" "https://github.com/inner-owner/inner.git"
mkdir -p "$W/outer/tools/inner/.claude"; printf -- '---\nattachments_release: files\n---\nnotes\n' > "$W/outer/tools/inner/.claude/issue-driven-dev.local.md"
run_in "$W/outer/tools/inner" 25
assert_eq   "f25a a legacy .md configuration without github_repo ends the walk" "inner-owner/inner " "$(asked "$GH_STUB_LOG")"
printf -- '---\ngithub_repo: md-owner/md\n---\n' > "$W/outer/tools/inner/.claude/issue-driven-dev.local.md"
run_in "$W/outer/tools/inner" 25
assert_eq   "f25b a legacy .md configuration that names github_repo still answers" "md-owner/md " "$(asked "$GH_STUB_LOG")"
cd /; rm -rf "$W"

# f26: entered through a symbolic link that lives under another configured directory.
W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
new_repo "$W/inner" "https://github.com/inner-owner/inner.git"; mkdir -p "$W/inner/src"
mkdir -p "$W/other/.claude/.idd"; printf '{"github_repo":"other-owner/other"}\n' > "$W/other/.claude/.idd/local.json"
ln -s "$W/inner/src" "$W/other/link"
run_in "$W/other/link" 26
assert_exit "f26a entered through a symbolic link: download exits 0" 0 "$RC"
assert_eq   "f26b ...the walk follows the real path, not the configuration next to the link" "inner-owner/inner " "$(asked "$GH_STUB_LOG")"
cd /; rm -rf "$W"

# f27: an origin that does not name a repository on the host gh asks is not used.
for origin in "https://gitlab.com/group/sub/repo.git" "https://dev.azure.com/org/proj/_git/repo" "https://gitlab.com/inner-owner/inner.git" "git@bitbucket.org:inner-owner/inner.git"; do
  W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
  new_repo "$W/solo" "$origin"
  run_in "$W/solo" 27
  assert_exit "f27a origin $origin: exit 2" 2 "$RC"
  assert_eq   "f27b ...no repository is asked" "" "$(asked "$GH_STUB_LOG")"
  require     "f27c ...the message names --repo" grep -q -- '--repo owner/repo' "$W/err.txt"
  refute      "f27d ...and no manifest is written" test -e "$W/solo/.claude/.idd/attachments/issue-27/_manifest.json"
  cd /; rm -rf "$W"
done
W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
new_repo "$W/solo" "https://gitlab.com/inner-owner/inner.git"
run_in "$W/solo" 27
require     "f27e the message names the host of the origin, without its URL" grep -q 'gitlab.com' "$W/err.txt"
refute      "f27f ...the URL itself is not printed" grep -q 'https://' "$W/err.txt"
git -C "$W/solo" remote set-url origin "https://ghe.example.test/inner-owner/inner.git"
run_in "$W/solo" 27 GH_HOST=ghe.example.test
assert_exit "f27g with GH_HOST naming the host of the origin: exit 0" 0 "$RC"
assert_eq   "f27h ...and that repository is asked" "inner-owner/inner " "$(asked "$GH_STUB_LOG")"
cd /; rm -rf "$W"

# f28: inner clone without a configuration and without an origin: the outer github_repo is not a fallback.
W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
outer_with_config
new_repo "$W/outer/tools/inner"
run_in "$W/outer/tools/inner" 28
assert_exit "f28a inner clone, no configuration, no origin: exit 2" 2 "$RC"
assert_eq   "f28b ...no repository is asked" "" "$(asked "$GH_STUB_LOG")"
cd /; rm -rf "$W"

# f29: a configuration in a directory above that is not a git repository does not answer for a repository below it.
W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
mkdir -p "$W/ws/.claude/.idd"; printf '{"github_repo":"ws-owner/ws"}\n' > "$W/ws/.claude/.idd/local.json"
new_repo "$W/ws/proj" "https://github.com/proj-owner/proj.git"
run_in "$W/ws/proj" 29
assert_eq   "f29a a repository under a configured non-git directory uses its own origin" "proj-owner/proj " "$(asked "$GH_STUB_LOG")"
# ...while a directory that is in no git repository still takes the configuration above it
mkdir -p "$W/ws/plain/deep"
run_in "$W/ws/plain/deep" 29
assert_eq   "f29b outside any git repository the configuration above still answers" "ws-owner/ws " "$(asked "$GH_STUB_LOG")"
cd /; rm -rf "$W"

# f30: another clone of the same repository (other URL form, other letter case) takes the configuration above.
W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
outer_with_config tracker-owner/tracker
new_repo "$W/outer/.claude/worktrees/rest-8" "git@github.com:Outer-Owner/Outer.git"
run_in "$W/outer/.claude/worktrees/rest-8" 30
assert_eq   "f30a a second clone of the same repository takes github_repo from the configuration above" "tracker-owner/tracker " "$(asked "$GH_STUB_LOG")"
# a linked worktree of the outer repository, likewise
git -C "$W/outer" commit -q --allow-empty -m init
git -C "$W/outer" worktree add -q "$W/outer/.claude/worktrees/wt" -b wt >/dev/null 2>&1
run_in "$W/outer/.claude/worktrees/wt" 30
assert_eq   "f30b a linked worktree of the same repository takes it too" "tracker-owner/tracker " "$(asked "$GH_STUB_LOG")"
cd /; rm -rf "$W"

# f32: a git submodule. Its own origin answers (config-protocol: `submodules` defaults to `auto`), unless the
# configuration of the superproject says `"submodules": "off"`, which keeps the superproject's routing.
W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
new_repo "$W/lib"; git -C "$W/lib" commit -q --allow-empty -m init
outer_with_config
git -C "$W/outer" -c protocol.file.allow=always submodule add -q "$W/lib" vendor/lib >/dev/null 2>&1
git -C "$W/outer/vendor/lib" remote set-url origin "https://github.com/lib-owner/lib.git"
run_in "$W/outer/vendor/lib" 32
assert_eq   "f32a a submodule reads its own repository" "lib-owner/lib " "$(asked "$GH_STUB_LOG")"
printf '{"github_repo":"outer-owner/outer","submodules":"off"}\n' > "$W/outer/.claude/.idd/local.json"
run_in "$W/outer/vendor/lib" 32
assert_eq   "f32b ...and the superproject's repository when its configuration says submodules off" "outer-owner/outer " "$(asked "$GH_STUB_LOG")"
require     "f32c ...which stderr says" grep -q 'submodules' "$W/err.txt"
# the superproject's configuration says off and names no github_repo: the superproject's routing is its own origin
printf '{"submodules":"off"}\n' > "$W/outer/.claude/.idd/local.json"
git -C "$W/outer" remote set-url origin "https://github.com/super-owner/super.git" 2>/dev/null || git -C "$W/outer" remote add origin "https://github.com/super-owner/super.git"
run_in "$W/outer/vendor/lib" 32
assert_eq   "f32e off without github_repo: the origin of the superproject" "super-owner/super " "$(asked "$GH_STUB_LOG")"
require     "f32f ...which stderr says" grep -q 'submodules' "$W/err.txt"
git -C "$W/outer" remote remove origin
run_in "$W/outer/vendor/lib" 32
assert_exit "f32g off, and the superproject names no repository: exit 2" 2 "$RC"
assert_eq   "f32h ...the submodule's origin is not asked instead" "" "$(asked "$GH_STUB_LOG")"
git -C "$W/outer" remote add origin "https://github.com/outer-owner/outer.git"
printf '{"pr_policy":"pr"}\n' > "$W/outer/.claude/.idd/local.json"
run_in "$W/outer/vendor/lib" 32
assert_eq   "f32i a configuration that says nothing about submodules: the submodule's own origin" "lib-owner/lib " "$(asked "$GH_STUB_LOG")"
printf '{"github_repo":"outer-owner/outer","submodules":"off"}\n' > "$W/outer/.claude/.idd/local.json"
# off is about submodules only: an unrelated inner clone is not routed by it
new_repo "$W/outer/tools/inner" "https://github.com/inner-owner/inner.git"
run_in "$W/outer/tools/inner" 32
assert_eq   "f32d submodules off does not route an inner clone that is no submodule" "inner-owner/inner " "$(asked "$GH_STUB_LOG")"
cd /; rm -rf "$W"

# f31: --cwd is where the walk starts.
W="$(git_fixture_mktemp)" || exit 1; export GH_STUB_LOG="$W/gh.log"
outer_with_config
new_repo "$W/outer/tools/inner" "https://github.com/inner-owner/inner.git"
: > "$GH_STUB_LOG"
( cd "$W/outer" && env -u GH_HOST HOME="$W/home" bash "$SCRIPT" download 31 --cwd "$W/outer/tools/inner" >/dev/null 2>&1 )
assert_eq   "f31 --cwd into the inner clone reads the inner repository" "inner-owner/inner " "$(asked "$GH_STUB_LOG")"
cd /; rm -rf "$W"
unset GH_STUB_LOG

# ── Fixture 33 (#831): attachments on the host the issue is on ──
# spec-example: issue-attachments / attachment links by host
run33() { # gh-issue-mode gh-api-mode repo [env...] -> $W/out $W/err RC; tokens in $W/tok
  W="$(git_fixture_mktemp)" || exit 1; cd "$W" || exit 1; local m="$1" a="$2" r="$3"; shift 3
  env -u GH_HOST GH_STUB_MODE="$m" GH_API_MODE="$a" CURL_TOK_LOG="$W/tok" ${@+"$@"} \
    bash "$SCRIPT" download 33 --repo "$r" > "$W/out" 2> "$W/err"; RC=$?
  M33="$W/.claude/.idd/attachments/issue-33/_manifest.json"
}
files33() { jq -r '[.files[].filename] | sort | join(" ")' "$M33" 2>/dev/null; }
for how in "o/r GH_HOST=ghe.corp.test" "o/r GH_HOST=GHE.corp.test" "ghe.corp.test/o/r"; do
  # shellcheck disable=SC2086
  run33 ghe ghe $how
  assert_exit "f33a [$how] exit 0" 0 "$RC"
  assert_eq   "f33b [$how] the three attachments are found" "n.pdf notes.pdf shot.png" "$(files33)"
  assert_eq   "f33c [$how] the release asset comes from that host's API, and each host gets its own token" \
    "https://ghe.corp.test/api/v3/repos/o/r/releases/assets/701 ghe-token
https://ghe.corp.test/user-attachments/files/4/n.pdf ghe-token
https://github.com/user-attachments/files/9/notes.pdf stub-token" "$(sort "$W/tok")"
  cd /; rm -rf "$W"
done
run33 ghe ghe o/r GH_HOST=ghe.corp.test GH_NO_GITHUB=1
assert_exit "f33d not logged in to github.com: still exit 0" 0 "$RC"
assert_output_grep "f33e ...and github.com is sent no token of the other host" "https://github.com/user-attachments/files/9/notes.pdf none" "$W/tok"
cd /; rm -rf "$W"
# nobody named the host: said, not "no attachments"
run33 elsewhere none o/r
assert_exit "f33f links on hosts that are not asked: exit 0" 0 "$RC"
assert_eq   "f33g ...nothing is fetched" "|" "$(files33)|$(cat "$W/tok" 2>/dev/null)"
refute_output_grep "f33h ...and it does not say that there are no attachments" "has no attachments" "$W/out"
assert_output_grep "f33i ...it names the link" "https://ghe.corp.test/o/r/releases/download/attachments/shot.png" "$W/err"
assert_output_grep "f33j ...and what to set" "GH_HOST" "$W/err"
( cd "$W" && env -u GH_HOST GH_STUB_MODE=elsewhere bash "$SCRIPT" check 33 --repo o/r > "$W/out2" 2> "$W/err2" ); RC=$?
assert_exit "f33k check: exit 0" 0 "$RC"
assert_output_grep "f33l ...and names the link too" "https://ghe.corp.test/o/r/" "$W/err2"
rm -rf "$W/.claude"
( cd "$W" && env -u GH_HOST GH_STUB_MODE=elsewhere bash "$SCRIPT" check 33 --repo o/r > "$W/out2" 2> "$W/err2" ); RC=$?
refute_output_grep "f33m check without a manifest does not say that there are none" "has no attachments" "$W/out2"
cd /; rm -rf "$W"
run33 elsewhere ghe o/r GH_HOST=ghe.corp.test
assert_eq   "f33n the dot of the host is a dot: ghe-corp.test is another host" "shot.png" "$(files33)"
assert_output_grep "f33o ...whose link is named" "https://ghe-corp.test/x/y/" "$W/err"
cd /; rm -rf "$W"
run33 storage ghe o/r GH_HOST=ghe.corp.test
refute_output_grep "f33p links of that host that this script cannot fetch: not called absent" "has no attachments" "$W/out"
assert_output_grep "f33q ...named" "https://ghe.corp.test/storage/user/7/files/ab-cd" "$W/err"
assert_output_grep "f33r ...both forms" "https://ghe.corp.test/o/r/assets/7/ab-cd" "$W/err"
cd /; rm -rf "$W"
run33 ghe ghe o/r "GH_HOST=bad host|x"
assert_exit "f33s a GH_HOST that is no host name: exit 2" 2 "$RC"
refute      "f33t ...and no manifest" test -e "$M33"
cd /; rm -rf "$W"

# ── Fixture 34 (review): a URL whose path leads elsewhere is never requested ──
# An issue body is written by anyone, and the request carries the token. curl removes `.` and `..` from a path, also
# in their encoded forms, so such a URL asked for another path of the host than the one the pattern had matched.
# spec-example: issue-attachments / links that are refused or not fetched
run34() { # body text -> RC, $W/out, $W/err, $W/tok (one line a request), $W/args
  W="$(git_fixture_mktemp)" || exit 1; cd "$W" || exit 1; printf '%s\n' "$1" > "$W/body.txt"; : > "$W/tok"; : > "$W/args"
  env -u GH_HOST GH_STUB_MODE=text GH_STUB_BODY="$W/body.txt" GH_API_MODE=none CURL_TOK_LOG="$W/tok" CURL_ARGS_LOG="$W/args" \
    bash "$SCRIPT" download 34 --repo o/r > "$W/out" 2> "$W/err"; RC=$?
  M34="$W/.claude/.idd/attachments/issue-34/_manifest.json"
}
GHC="https://github.com"
# all in one issue: each is refused and recorded, none is requested, and the attachment beside them is fetched
cat > "$STUB/bad.txt" <<BAD
$GHC/user-attachments/files/../../settings/tokens
$GHC/user-attachments/files/1/./a.pdf
$GHC/user-attachments/files/%2e%2e/a.pdf
$GHC/user-attachments/files/%2E%2e/a.pdf
$GHC/user-attachments/files/.%2e/a.pdf
$GHC/user-attachments/files/%2E/a.pdf
$GHC/user-attachments/files/1%2f..%2fb/a.pdf
$GHC/user-attachments/files/1/a%2Fb.pdf
$GHC/user-attachments/files/1/a%5cb.pdf
$GHC/user-attachments/files/1\\2/a.pdf
$GHC/user-attachments/assets/..?x
$GHC/../r/releases/download/v1/a.zip
$GHC/o/r/releases/download/../a.zip
$GHC/o/r/releases/download/%2e%2e/%2e%2e/settings
$GHC/o/r/files/1/..?x
$GHC/o/r/assets/1/%2e%2e
https://user-images.githubusercontent.com/../a.png
BAD
run34 "$(cat "$STUB/bad.txt") $GHC/user-attachments/files/2/safe.pdf"
assert_exit "f34a refused links: exit 1 (incomplete)" 1 "$RC"
while IFS= read -r bad; do
  assert_eq "f34b recorded as unsafe: ${bad#https://}" "null unsafe_filename" \
    "$(jq -r --arg u "$bad" '.files[] | select(.url == $u) | "\(.filename) \(.error)"' "$M34")"
done < "$STUB/bad.txt"
assert_eq "f34c no refused link is requested; the attachment beside them is" "$GHC/user-attachments/files/2/safe.pdf stub-token" "$(cat "$W/tok")"
cd /; rm -rf "$W"
# a list longer than a pipe holds (64 KiB): a verdict looked up with `printf LIST | grep -q` under pipefail was lost
# when grep stopped at an early match and printf died of SIGPIPE, and the refused link was requested
PAD="$(printf '%4000s' '' | tr ' ' a)"
run34 "$(for i in $(seq 1 24); do printf '%s/user-attachments/files/%s/../%s.pdf ' "$GHC" "$i" "$PAD"; done) $GHC/user-attachments/files/2/safe.pdf"
assert_eq "f34k more than 64 KiB of refused links: none is requested" "1|$GHC/user-attachments/files/2/safe.pdf stub-token" "$RC|$(cut -c1-200 "$W/tok")"
assert_eq "f34l ...and each is recorded" 24 "$(jq '[.files[] | select(.error == "unsafe_filename")] | length' "$M34")"
cd /; rm -rf "$W"
# the exact number of segments of each form: anything else is not requested, and is said
cat > "$STUB/odd.txt" <<ODD
$GHC/user-attachments/files/1/a/b.pdf
$GHC/user-attachments/files/a.pdf
$GHC/user-attachments/files/x/a.pdf
$GHC/user-attachments/assets/1/a/b.png
$GHC/o/r/files/1/a/b.pdf
$GHC/o/r/assets/1/a/b
$GHC/o/r/releases/download/v1/a/b.zip
https://user-images.githubusercontent.com/1/2/a.png
ODD
run34 "$(cat "$STUB/odd.txt")"
assert_eq "f34d not the shape of an attachment: exit 0, nothing requested" "0|" "$RC|$(cat "$W/tok")"
while IFS= read -r odd; do assert_output_grep "f34e ...named on stderr: ${odd#https://}" "$odd" "$W/err"; done < "$STUB/odd.txt"
refute_output_grep "f34f ...not called absent" "has no attachments" "$W/out"
cd /; rm -rf "$W"
cat > "$STUB/good.txt" <<GOOD
$GHC/o/r/files/12/a%20b.pdf
$GHC/o/r/releases/download/v1.0/a.zip
$GHC/o/r/assets/1502855/04f7ee72-eb58
$GHC/user-attachments/assets/0b1c-22
$GHC/user-attachments/files/1/..a.pdf
https://private-user-images.githubusercontent.com/1/c.png?jwt=x.y
https://user-images.githubusercontent.com/1/d.png
GOOD
run34 "$(cat "$STUB/good.txt")"
assert_eq "f34g each real form is fetched as before" "$(sed 's/$/ stub-token/' "$STUB/good.txt" | LC_ALL=C sort)" "$(LC_ALL=C sort "$W/tok")"
assert_exit "f34h ...exit 0" 0 "$RC"
assert_eq "f34i every request keeps the path as it is and reads no glob in it" 7 "$(grep -- '--path-as-is' "$W/args" | grep -c -- '--globoff')"
cd /; rm -rf "$W"
# only refused links: check without a manifest still asks for the download that records them
W="$(git_fixture_mktemp)" || exit 1; printf 'x %s/user-attachments/files/../a.pdf\n' "$GHC" > "$W/body.txt"
( cd "$W" && env -u GH_HOST GH_STUB_MODE=text GH_STUB_BODY="$W/body.txt" bash "$SCRIPT" check 34 --repo o/r > "$W/out" 2>&1 ); RC=$?
assert_exit "f34j check, a refused link and no manifest: exit 1" 1 "$RC"
rm -rf "$W"

# the judge fails, or says a word that is not known: nothing is requested
for say in 'import sys; print("get https://github.com/user-attachments/files/1/a.pdf"); sys.exit(1)' \
           'print("maybe https://github.com/user-attachments/files/1/a.pdf")' \
           'print("https://github.com/user-attachments/files/1/a.pdf")'; do
  W="$(git_fixture_mktemp)" || exit 1; cd "$W" || exit 1; mkdir plug; cp -R "$HERE/../../lib" plug/lib; cp "$SCRIPT" plug/
  printf '%s\n' "$say" > plug/lib/attachment_links.py; printf 'x\n' > body.txt; : > tok
  env -u GH_HOST GH_STUB_MODE=text GH_STUB_BODY="$W/body.txt" CURL_TOK_LOG="$W/tok" bash plug/process-attachments.sh download 34 --repo o/r > out 2> err; RC=$?
  assert_true "f34m [${say%%(*}] exit not 0, nothing requested" '[ "$RC" -ne 0 ] && [ ! -s "$W/tok" ]'
  cd /; rm -rf "$W"
done

# check compares two sorted lists: one order for both. The `sort` here orders as a locale does (letter case aside)
# unless it is told LC_ALL=C, so the result does not depend on the locales of the machine.
W="$(git_fixture_mktemp)" || exit 1; cd "$W" || exit 1; mkdir bin
{ printf '#!/usr/bin/env bash\nREAL=%q\n' "$(command -v sort)"; cat <<'SHIM'
[ "${LC_ALL:-}" = C ] && exec "$REAL" "$@"
LC_ALL=C exec "$REAL" -f "$@"
SHIM
} > sort.shim; install -m 755 sort.shim bin/sort
printf 'x %s/user-attachments/files/1/Zeta.pdf %s/user-attachments/files/1/alpha.pdf %s/user-attachments/files/1/Beta.pdf\n' "$GHC" "$GHC" "$GHC" > body.txt
pa36() { env -u GH_HOST -u LC_ALL PATH="$W/bin:$PATH" GH_STUB_MODE=text GH_STUB_BODY="$W/body.txt" bash "$SCRIPT" "$1" 36 --repo o/r > out 2> err; RC=$?; }
pa36 download; assert_exit "f36a download" 0 "$RC"
pa36 check;    assert_exit "f36b what was just downloaded is not new" 0 "$RC"
refute_output_grep "f36c ...nothing is listed as new" "new attachments" err
cd /; rm -rf "$W"

# a host name has no letter case: found on both hosts, and each gets its own token
W="$(git_fixture_mktemp)" || exit 1; cd "$W" || exit 1; : > tok
printf 'x https://GitHub.com/user-attachments/files/1/a.pdf https://GHE.Corp.test/user-attachments/files/2/b.pdf\n' > body.txt
env GH_HOST=ghe.corp.test GH_STUB_MODE=text GH_STUB_BODY="$W/body.txt" CURL_TOK_LOG="$W/tok" bash "$SCRIPT" download 37 --repo o/r > out 2> err; RC=$?
assert_eq "f37 host names in other letter case" "0|https://ghe.corp.test/user-attachments/files/2/b.pdf ghe-token
https://github.com/user-attachments/files/1/a.pdf stub-token" "$RC|$(LC_ALL=C sort tok)"
cd /; rm -rf "$W"

# ── Fixture 35: a redirect to another host is followed without the token (the real curl, the script's own arguments) ──
REAL_CURL="$(PATH="${PATH#"$STUB":}" command -v curl)"
W="$(git_fixture_mktemp)" || exit 1; cd "$W" || exit 1; mkdir "$W/bin"
cat > "$W/server.py" <<'SERVER'
import http.server, os, sys, threading
d = sys.argv[1]
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        with open(os.path.join(d, "req.log"), "a") as f:
            f.write(f"{self.server.name_} {self.path} {self.headers.get('Authorization') or 'none'}\n")
        if self.server.name_ == "first":
            self.send_response(302)
            self.send_header("Location", f"http://localhost:{second.server_port}/elsewhere")
            self.end_headers()
        else:
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b"bytes")
    def log_message(self, *a):
        pass
first = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
first.name_ = "first"
second = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
second.name_ = "second"
threading.Thread(target=second.serve_forever, daemon=True).start()
with open(os.path.join(d, "port.tmp"), "w") as f:
    f.write(str(first.server_port))
os.rename(os.path.join(d, "port.tmp"), os.path.join(d, "port"))
first.serve_forever()
SERVER
python3 -I "$W/server.py" "$W" & SRV=$!
n=0; while [ ! -f "$W/port" ] && kill -0 "$SRV" 2>/dev/null && [ "$n" -lt 1200 ]; do sleep 0.1; n=$((n + 1)); done
{ printf '#!/usr/bin/env bash\nBASE=%q REAL=%q\n' "http://127.0.0.1:$(cat "$W/port" 2>/dev/null)" "$REAL_CURL"; cat <<'SHIM'
# https://github.com becomes the local server; every other argument is the script's
a=(); for x in "$@"; do
  case "$x" in https://github.com/*) x="$BASE/${x#https://github.com/}" ;; esac; a+=("$x"); done
exec "$REAL" --noproxy '*' "${a[@]}"
SHIM
} > "$W/curl.shim"
install -m 755 "$W/curl.shim" "$W/bin/curl"
printf 'x %s/user-attachments/files/1/a.pdf\n' "$GHC" > "$W/body.txt"
env -u GH_HOST PATH="$W/bin:$PATH" GH_STUB_MODE=text GH_STUB_BODY="$W/body.txt" bash "$SCRIPT" download 35 --repo o/r > "$W/out" 2> "$W/err"; RC=$?
kill "$SRV" 2>/dev/null; wait "$SRV" 2>/dev/null
assert_eq "f35a the file arrives over the redirect" "0|bytes" "$RC|$(cat "$W/.claude/.idd/attachments/issue-35/a.pdf" 2>/dev/null)"
assert_eq "f35b the first host gets the token, the host of the redirect does not" \
  "first /user-attachments/files/1/a.pdf token stub-token
second /elsewhere none" "$(cat "$W/req.log" 2>/dev/null)"
cd /; rm -rf "$W"

echo "── files kept on this machine (#420) ──"
D=.claude/.idd/attachments/issue-7; M="$D/_manifest.json"
sha_of() { shasum -a 256 "$1" | cut -d' ' -f1; }
lrow() { printf '| `%s` | `%s/%s` | `%s` |\n' "$1" "${3:-$D}" "$1" "$2"; }   # name sha [folder]
ltable() { printf '### Local attachments（僅存本機的附件）\n\n| File | Path | SHA-256 |\n|---|---|---|\n'; cat; }
lrepo() { # W: a repository of its own, the current directory; ../photo.src beside it
  W="$(git_fixture_mktemp)" || exit 1; git_fixture_init "$W/r" -b main; cd "$W/r" || exit 1
  printf 'photo bytes' > ../photo.src; : > "$W/log"; : > "$W/body"
}
reg() { GH_STUB_LOG="$W/log" bash "$SCRIPT" register-local 7 --file ../photo.src --name photo.jpg --source "chat message 12" "$@" > "$W/out" 2> "$W/err"; RC=$?; }
pa() { GH_STUB_MODE=text GH_STUB_BODY="$W/body" bash "$SCRIPT" "$1" 7 --repo stub/repo > "$W/out" 2> "$W/err"; RC=$?; }

# spec-example: issue-attachments / what register-local writes
lrepo; IDD_CALLER=idd-issue reg; S=$(sha_of ../photo.src)
assert_eq "g1 register-local: exit 0, one line on stdout, gh is not called" "0|local	photo.jpg	$D/photo.jpg	11	$S|" "$RC|$(cat "$W/out")|$(cat "$W/log")"
assert_eq "g2 the copy has the bytes of the file" "photo bytes" "$(cat "$D/photo.jpg")"
assert_eq "g3 the entry: local, name, SHA-256, size, source, and no url" "[7,\"idd-issue\",[{\"storage\":\"local\",\"filename\":\"photo.jpg\",\"sha256\":\"$S\",\"size_bytes\":11,\"source\":\"chat message 12\"}]]" "$(jq -c '[.issue, .fetched_by, .files]' "$M")"
git add -A || exit 1
assert_eq "g4 git would commit the manifest and .gitignore, not the file" "$M .gitignore " "$(git diff --cached --name-only | tr '\n' ' ')"
cp .gitignore ../ignore1; cp "$M" ../m1; reg
assert_eq "g5 the same call again changes nothing" "0|same|same" "$RC|$(cmp -s .gitignore ../ignore1 && echo same)|$(cmp -s "$M" ../m1 && echo same)"
rm "$D/photo.jpg"; reg
assert_eq "g6 the file was gone here: it is put back, the manifest stays" "0|photo bytes|same" "$RC|$(cat "$D/photo.jpg")|$(cmp -s "$M" ../m1 && echo same)"
printf 'other bytes' > ../photo.src; reg
assert_eq "g7 another file under the same name: another name, and the first is as it was" "0|photo_001.jpg|photo bytes|other bytes|2" "$RC|$(cut -f2 "$W/out")|$(cat "$D/photo.jpg")|$(cat "$D/photo_001.jpg")|$(jq '.files | length' "$M")"
printf 'by hand' > "$D/hand.pdf"; bash "$SCRIPT" register-local 7 --file "$D/hand.pdf" --name hand.pdf --source "put there by hand" > /dev/null 2>&1
assert_eq "g8 a file that is in the folder already is registered where it is" "0|1" "$?|$(jq '[.files[] | select(.filename == "hand.pdf")] | length' "$M")"

# spec-example: issue-attachments / when register-local copies nothing
for how in tracked reincluded link; do
  lrepo
  case "$how" in
    tracked) mkdir -p "$D"; ln -s ../nowhere "$D/photo.jpg"; git add -f "$D/photo.jpg" || exit 1; rm "$D/photo.jpg" ;;
    reincluded) printf '# >>> idd: attachments kept on this machine only (#420) >>>\n.claude/.idd/attachments/*/*\n!.claude/.idd/attachments/*/_manifest.json\n# <<< idd: attachments kept on this machine only (#420) <<<\n!*.jpg\n' > .gitignore ;;
    link) mkdir -p .claude/.idd ../elsewhere; ln -s ../../../elsewhere .claude/.idd/attachments ;;
  esac
  reg
  assert_eq "g9 [$how] git does not ignore the copy, or cannot tell: exit 1, no copy, no manifest, nothing on stdout" "1||" "$RC|$(find "$W" -name '*.jpg' -o -name _manifest.json)|$(cat "$W/out")"
done
lrepo; for bad in .gitignore _Manifest.json ../x.jpg a/b.jpg -x.jpg "a b.jpg" '相片.jpg' .hidden 'a|b'; do
  bash "$SCRIPT" register-local 7 --file ../photo.src --name "$bad" --source x > /dev/null 2>&1
  assert_eq "g10 --name [$bad] is refused: exit 2, nothing is written" "2|.git" "$?|$(ls -A)"
done
for n in 0 07 x ../7; do bash "$SCRIPT" register-local "$n" --file ../photo.src --name p.jpg --source x > /dev/null 2>&1; assert_eq "g11 issue [$n]: exit 2, nothing is written" "2|.git" "$?|$(ls -A)"; done
bash "$SCRIPT" register-local 7 --file ../photo.src --name p.jpg > /dev/null 2>&1; assert_exit "g12 without --source: exit 2" 2 $?
bash "$SCRIPT" check 7 --repo stub/repo --file x > /dev/null 2>&1; assert_exit "g13 --file belongs to register-local: exit 2 elsewhere" 2 $?
mkdir -p "$D"; printf '{"files": [' > "$M"; reg
assert_eq "g14 a manifest that cannot be read: exit 2, left as it is, no copy" '2|{"files": [|_manifest.json' "$RC|$(cat "$M")|$(ls "$D")"
# outside git there is nothing to ignore; a cloud session is told that the file will not stay
W="$(git_fixture_mktemp)" || exit 1; mkdir "$W/r"; cd "$W/r" || exit 1; printf x > ../photo.src; : > "$W/log"; CLAUDE_CODE_REMOTE=true reg
assert_eq "g15 no git repository: kept, no .gitignore" "0|x|.claude" "$RC|$(cat "$D/photo.jpg")|$(ls -A)"
assert_grep "g16 in a cloud session it says that the file goes with the session" "cloud session" "$(cat "$W/err")"
# in a subdirectory the attachments are below it, and so is the .gitignore
lrepo; mkdir pkg; bash "$SCRIPT" register-local 7 --cwd pkg --file ../photo.src --name photo.jpg --source x > /dev/null 2>&1; rc=$?
assert_eq "g17 --cwd: the file is found from where the call is made, and kept there" "0|photo bytes|pkg/.claude/ pkg/.gitignore " "$rc|$(cat "pkg/$D/photo.jpg")|$(git status --porcelain -unormal pkg | cut -c4- | sed 's|^pkg/$|pkg/.claude/ pkg/.gitignore|' | tr '\n' ' ')"

# spec-example: issue-attachments / download keeps local entries
lrepo; reg; S=$(sha_of ../photo.src)
lrow photo.jpg "$S" | ltable > "$W/body"; pa download
assert_eq "g18 download, no URL on the issue: the local entry stays" "0|photo.jpg|chat message 12" "$RC|$(jq -r '.files[] | "\(.filename)|\(.source)"' "$M")"
{ printf 'spec https://github.com/user-attachments/files/9/photo.jpg and https://github.com/user-attachments/files/8/spec.pdf\n\n'; lrow photo.jpg "$S" | ltable; } > "$W/body"; pa download
assert_eq "g19 download with URLs: it stays beside them, and a fetched file does not take its name" "0|3|photo bytes|local" "$RC|$(jq '.files | length' "$M")|$(cat "$D/photo.jpg")|$(jq -r '.files[] | select(.filename == "photo.jpg") | .storage' "$M")"
rm "$D/photo.jpg"; pa download
assert_eq "g20 ...nor where its file is not on this machine" "0|no|1" "$RC|$([ -e "$D/photo.jpg" ] && echo yes || echo no)|$(jq '[.files[] | select(.filename == "photo.jpg")] | length' "$M")"
printf '{"files": [{"storage": "local", "filename": "photo.jpg"' > "$M"; cp "$M" ../m1; pa download
assert_eq "g21 a broken manifest that names local entries is not overwritten: exit 2" "2|same" "$RC|$(cmp -s "$M" ../m1 && echo same)"
printf 'broken' > "$M"; pa download
assert_eq "g22 any other broken manifest is rebuilt as before" "0|2" "$RC|$(jq '.files | length' "$M")"
rm -r .claude; lrow photo.jpg "$S" | ltable > "$W/body"; pa download
assert_eq "g23 only local rows and no manifest: nothing is written" "0|no" "$RC|$([ -e .claude ] && echo yes || echo no)"
refute_grep "g24 ...and it does not say that there are no attachments" "has no attachments" "$(cat "$W/out")"
assert_grep "g25 ...stderr names the file" "$D/photo.jpg" "$(cat "$W/err")"

# spec-example: issue-attachments / check reads the table
lrepo; reg; S=$(sha_of ../photo.src); Z=$(printf '0%.0s' $(seq 64)); mv "$M" ../m1
chk() { # what, manifest there (yes|no), exit code ; the body on stdin
  cat > "$W/body"; if [ "$2" = yes ]; then cp ../m1 "$M"; else rm -f "$M"; fi; pa check; assert_exit "g26 check: $1 → $3" "$3" "$RC"; }
lrow photo.jpg "$S" | ltable | chk "a row, no manifest here" no 1
assert_grep "g27 ...it names the file and says that no download brings it" "never uploaded" "$(cat "$W/err")"
lrow photo.jpg "$S" | ltable | chk "a row with its entry" yes 0
lrow photo.jpg "$S" | ltable | sed "s/\$/$(printf '\r')/" | chk "the same with CRLF, as the web page writes it" yes 0
lrow photo.jpg "$Z" | ltable | chk "a row whose SHA-256 is not the entry's" yes 1
{ lrow photo.jpg "$S"; lrow more.jpg "$S"; } | ltable | chk "a second row without an entry" yes 1
lrow photo.jpg "$S" | chk "a row that is not below the heading" no 0
{ echo '```'; lrow photo.jpg "$S" | ltable; echo '```'; } | chk "the table inside a code block" no 0
{ lrow photo.jpg "$S" | ltable; echo '## Next'; lrow more.jpg "$S"; } | chk "a row below the next heading" yes 0
for bad in "$(lrow photo.jpg "$S" .claude/.idd/attachments/issue-8)" "$(lrow ../../x.jpg "$S")" "$(lrow a/b.jpg "$S")" "$(lrow .gitignore "$S")" "$(lrow '$(id).jpg' "$S")" "$(lrow photo.jpg abc)" '| x | y | z |'; do
  printf '%s\n' "$bad" | ltable | chk "a refused row [$bad]" no 0
  assert_grep "g28 ...stderr counts it" "1 row(s)" "$(cat "$W/err")"
  refute_grep "g29 ...and does not repeat it" "$bad" "$(cat "$W/err" "$W/out")"
done
# a row in a comment counts as one in the body
printf 'plain\n' > "$W/body"; J=$(jq -n --arg c "$(lrow photo.jpg "$S" | ltable)" '{body: "```\nnot closed", comments: [{body: $c}]}')
assert_eq "g30 a table in a comment is read, whatever the body leaves open" "row	photo.jpg	$S" "$(printf '%s' "$J" | python3 -I "$HERE/../../lib/local_attachments.py" rows 7)"
printf '[]' | python3 -I "$HERE/../../lib/local_attachments.py" rows 7 > /dev/null 2>&1; assert_exit "g31 an issue that cannot be read is no empty table → 2" 2 $?
rm "$D/photo.jpg"; lrow photo.jpg "$S" | ltable | chk "the file is not in this working tree" yes 0
assert_grep "g32 ...and the reader is told not to count on it" "這個工作目錄沒有" "$(cat "$W/err")"

# spec-example: issue-attachments / verify compares the content
ver() { # what, storage (local|url), state of the file (same|changed|gone), exit, word on stderr or stdout
  lrepo; mkdir -p "$D"; printf 'photo bytes' > "$D/photo.jpg"
  local e='{storage: "local", filename: "photo.jpg", sha256: $s, size_bytes: 11, source: "x"}'
  [ "$2" = local ] || e='{filename: "photo.jpg", url: "https://github.com/user-attachments/files/1/photo.jpg", sha256: $s, size_bytes: 11}'
  jq -n --arg s "$(sha_of "$D/photo.jpg")" "{issue: 7, files: [$e]}" > "$M"
  case "$3" in changed) printf 'edited' > "$D/photo.jpg" ;; gone) rm "$D/photo.jpg" ;; esac
  pa verify; assert_exit "g33 verify: $1 → $4" "$4" "$RC"; assert_grep "g34 ...it says so" "$5" "$(cat "$W/out" "$W/err")"
}
ver "a local file, unchanged" local same 0 "All attachments present"
ver "a local file, changed" local changed 1 "SHA-256 differs"
ver "a local file that is not here" local gone 0 "僅存本機、這個工作目錄沒有"
refute_grep "g35 ...and it does not say that all are present" "All attachments present" "$(cat "$W/out")"
ver "a downloaded file, unchanged" url same 0 "All attachments present"
ver "a downloaded file, changed" url changed 1 "SHA-256 differs"
ver "a downloaded file that is gone" url gone 1 "missing on disk"

# spec-example: issue-attachments / git goes on ignoring a kept file
ECFG='# >>> idd: attachments kept on this machine only (#420) >>>'
staged() { git add -A && git diff --cached --name-only | grep -vE '(gitignore|_manifest[.]json)$' | tr '\n' ' '; }
for sub in . pkg; do
  lrepo; mkdir -p "$sub"; printf x > seed; git add seed && git commit -qm seed && git checkout -qb feature || exit 1
  bash "$SCRIPT" register-local 7 --cwd "$sub" --file ../photo.src --name photo.jpg --source x > /dev/null 2>&1
  git add -A && git commit -qm "manifest and .gitignore" && git checkout -q main || exit 1
  assert_eq "g36 [$sub] a branch without the commit of .gitignore: the file is there, git add -A does not take it" "photo bytes|no|" "$(cat "$sub/$D/photo.jpg")|$([ -e "$sub/.gitignore" ] && echo yes || echo no)|$(staged)"
done
lrepo; printf x > seed; git add seed && git commit -qm seed || exit 1; reg; git add -A && git stash -q || exit 1
assert_eq "g37 git stash takes the .gitignore away: the same" "photo bytes|" "$(cat "$D/photo.jpg")|$(staged)"
reg; assert_eq "g38 the call made again there: the entry is back, and .gitignore is not written a second time" "0|1|no" "$RC|$(jq '.files | length' "$M")|$([ -e .gitignore ] && echo yes || echo no)"
lrepo; printf '.claude/\n' > .gitignore; reg; rm .gitignore
assert_eq "g39 a rule of the repository ignored it already: the rule in the git directory is written all the same" "0||1" "$RC|$(staged)|$(grep -cF "$ECFG" .git/info/exclude)"
lrepo; printf x > seed; git add seed && git commit -qm seed && git worktree add -q ../w -b w || exit 1; cd ../w || exit 1; reg; rm .gitignore
assert_eq "g40 a linked worktree: the rule is in the git directory they share" "0||1" "$RC|$(staged)|$(grep -cF "$ECFG" ../r/.git/info/exclude)"
for how in exclude info; do
  lrepo; mkdir ../dst; case "$how" in exclude) rm -f .git/info/exclude; ln -s "$W/dst/rules" .git/info/exclude ;; info) rm -rf .git/info; ln -s "$W/dst" .git/info ;; esac
  reg; assert_eq "g41 [$how] the git directory cannot take the rule: exit 1, no copy, no manifest" "1||" "$RC|$(find "$W" -name '*.jpg' -o -name _manifest.json)|$(cat "$W/out" 2>/dev/null)"
done
# a repository of its own below this one: the rules here do not reach the file, and that repository would commit it
for how in inside alone; do
  lrepo; [ "$how" = inside ] || { rm -rf .git; }
  git_fixture_init "$W/r/.claude" -b main; mkdir -p .claude/.idd; reg
  assert_eq "g42 [$how] .claude is a git repository of its own: exit 1, no copy" "1||" "$RC|$(find "$W" -name '*.jpg' -o -name _manifest.json)|$(cat "$W/out")"
  assert_grep "g43 [$how] ...it says so" "git repository of its own" "$(cat "$W/err")"
done

# spec-example: issue-attachments / a download writes over no file that is kept here
url() { printf 'https://github.com/user-attachments/files/%s/%s\n' "$1" "$2"; }
names() { jq -r '.files[] | "\(.storage // "url"):\(.filename)"' "$M" | tr '\n' ' '; }
lrepo; reg; S=$(sha_of ../photo.src); mv "$M" ../m1; url 9 photo.jpg > "$W/body"; pa download
SFX=$(printf '%s' "$(url 9 photo.jpg)" | shasum -a 256 | cut -c1-8)
assert_eq "g44 the manifest is on another branch: the file stays, the fetched one gets another name" "0|photo bytes|url:photo-$SFX.jpg |there" "$RC|$(cat "$D/photo.jpg")|$(names)|$([ -s "$D/photo-$SFX.jpg" ] && echo there)"
pa download; assert_eq "g45 ...and the same name the next time" "0|photo bytes|url:photo-$SFX.jpg |3" "$RC|$(cat "$D/photo.jpg")|$(names)|$(ls "$D" | wc -l | tr -d ' ')"
jq -n --arg u "$(url 9 photo.jpg)" --arg s "$Z" '{issue: 7, files: [{filename: "photo.jpg", url: $u, sha256: $s, size_bytes: 1}]}' > "$M"; pa download
assert_eq "g46 the manifest gives the name to a URL, with other content than the file has: it stays" "0|photo bytes|url:photo-$SFX.jpg " "$RC|$(cat "$D/photo.jpg")|$(names)"
rm -r "$D"; { url 9 Photo.JPG; echo; lrow photo.jpg "$S" | ltable; } > "$W/body"; pa download
assert_eq "g47 a name in the table of the issue is taken, in any letter case, without an entry and without the file" "0|0" "$RC|$(names | grep -ic ':photo\.jpg ')"
rm -r "$D"; url 9 spec.pdf > "$W/body"; pa download; rm "$M"; pa download
assert_eq "g48 the same bytes are there already: the name stays, no second copy" "0|url:spec.pdf |2" "$RC|$(names)|$(ls "$D" | wc -l | tr -d ' ')"
rm -r "$D"; mkdir -p "$D"; ln -s "$W/victim" "$D/spec.pdf"; pa download
assert_eq "g49 a link that leads nowhere is not written through" "0|no" "$RC|$([ -e "$W/victim" ] && echo yes || echo no)"
rm -r "$D"; mkdir -p "$D"; printf 'mine' > "$D/spec.pdf"; CURL_STUB_MODE=all_fail pa download
assert_eq "g50 a fetch that fails does not name the file that is there as its own" "1|mine|1" "$RC|$(cat "$D/spec.pdf")|$(pa verify; echo "$RC")"

lrepo; url 9 report.pdf > "$W/body"; pa download; cp "$D/report.pdf" ../first; { url 1 report.pdf; url 9 report.pdf; } > "$W/body"; pa download
assert_eq "g50b a second URL with that name does not write over the download of the first, whatever their order" "0|same|2" "$RC|$(cmp -s "$D/report.pdf" ../first && echo same)|$(jq '.files | length' "$M")"

# spec-example: issue-attachments / two writers of one manifest
lrepo; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do printf 'photo %s' "$i" > "../p$i"; done
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do bash "$SCRIPT" register-local 7 --file "../p$i" --name photo.jpg --source "$i" > /dev/null 2> "$W/err.$i" & done; wait
assert_eq "g51 twelve files at once under one name: twelve entries, each with its file" "12 12" "$(jq '.files | length' "$M") $(jq -r '.files[] | "\(.sha256)  \(.filename)"' "$M" | (cd "$D" && shasum -a 256 -c 2>/dev/null) | grep -c ': OK')"
lrepo; for i in 1 2 3 4 5 6 7 8; do { bash "$SCRIPT" register-local "$i" --file ../photo.src --name photo.jpg --source x > /dev/null 2>&1; echo "$?" > "../rc.$i"; } & done; wait
assert_eq "g51b eight issues at once: each has its file, and each rule is written once" "0 0 0 0 0 0 0 0 |1 1" "$(cat ../rc.* | tr '\n' ' ')|$(grep -cF "$ECFG" .gitignore) $(grep -cF "$ECFG" .git/info/exclude)"
# another session registers a file while the download is under way: the curl of this run does it, before it fetches
lrepo; mkdir ../hook; printf '#!/usr/bin/env bash\ncd "%s" && bash "%s" register-local 7 --file ../photo.src --name photo.jpg --source x >/dev/null 2>&1\nexec "%s" "$@"\n' "$W/r" "$SCRIPT" "$STUB/curl" > ../hook/curl; chmod +x ../hook/curl
{ url 8 other.pdf; url 9 photo.jpg; } > "$W/body"; PATH="$W/hook:$PATH" pa download
assert_eq "g52 a file registered during a download keeps its entry and its bytes" "0|photo bytes|local:photo.jpg url:other.pdf url:photo-$SFX.jpg " "$RC|$(cat "$D/photo.jpg")|$(names)"
cp "$M" ../m1
python3 -I -c 'import fcntl, os, sys, time; fd = os.open(sys.argv[1], os.O_RDONLY); fcntl.flock(fd, fcntl.LOCK_EX); open(sys.argv[2], "w").close(); time.sleep(60)' "$D" "$W/held" & HOLDER=$!
n=0; while [ ! -e "$W/held" ] && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
printf 'more' > ../photo.src; IDD_ATTACHMENTS_LOCK_WAIT=1 reg
assert_eq "g53 another session goes on writing: exit 1 after the wait, nothing written" "1||same" "$RC|$(cat "$W/out")|$(cmp -s "$M" ../m1 && echo same)"
IDD_ATTACHMENTS_LOCK_WAIT=1 pa download; assert_eq "g54 ...a download as well" "1|same" "$RC|$(cmp -s "$M" ../m1 && echo same)"
kill -9 "$HOLDER"; wait "$HOLDER" 2>/dev/null; IDD_ATTACHMENTS_LOCK_WAIT=1 reg
assert_eq "g55 ...a session that was killed holds nothing" "0|photo_001.jpg" "$RC|$(cut -f2 "$W/out")"

# spec-example: issue-attachments / where a kept file is not
lrepo; printf x > seed; git add seed && git commit -qm seed || exit 1; reg; git add -A && git commit -qm m && git worktree add -q ../w -b w || exit 1
cd ../w || exit 1; for c in verify check; do
  : > "$W/body"; pa "$c"; assert_exit "g56 $c in a worktree without the file: exit 0" 0 "$RC"
  assert_grep "g57 $c: it names the file in the main working tree" "$W/r/$D/photo.jpg" "$(cat "$W/err")"
  refute_grep_re "g58 $c: and does not speak of another machine" "這台沒有|another machine" "$(cat "$W/err" "$W/out")"
done
printf 'other' > "../r/$D/photo.jpg"; pa verify; refute_grep "g59 other bytes under that name there are not the file" "$W/r/" "$(cat "$W/err")"
assert_grep "g60 ...it says what it knows: not in this working tree" "這個工作目錄沒有" "$(cat "$W/err")"
cd /; rm -rf "$W"

rm -rf "$STUB"
print_summary "process-attachments"
