#!/usr/bin/env bash
# test.sh — scripts/attach-upload.py: what happens to the files a source brings along (#430, #415).
#
# idd-issue Step 4 used to run `gh release view || gh release create` and `gh release upload` against the
# issue's repository whatever that repository was, and with no attachment at all. The script decides first:
#   - no file                          -> no gh call at all
#   - no write access (level enforce, empty or unknown) -> no release call; the files are listed in the issue
#     body (name, size, SHA-256) through gh-egress.sh, and the step ends with exit 0
#   - write access (warn | light)      -> the release is ensured and every file uploaded under an ASCII name
#     (#286), a colliding name is changed, never overwritten
#   - --public-policy skip (idd-comment, #415) -> on a repository that is not known to be private, not uploaded
#
# gh is a stub on PATH that logs every call and never reaches the network. gh-egress.sh and gh-rest.sh are the
# real ones.
#
# spec-example: idd-issue-multi-finding-source / attachments by target and attachment count
# spec-example: issue-attachments / what attach-upload.py does with the files
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../../attach-upload.py"
. "$HERE/../../lib/assert-helpers.sh"

ROOT="$(mktemp -d "${TMPDIR:-/tmp}/attach-upload-XXXXXX")" || exit 1
ROOT="$(cd "$ROOT" && pwd -P)"
trap 'rm -rf "$ROOT"' EXIT
mkdir -p "$ROOT/path"
cat > "$ROOT/gh.stub" <<'GHSTUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
case "${1:-} ${2:-}" in
  "release view")
    case " $* " in
      *" --json "*) [ "${GH_LIST_RC:-0}" = 0 ] || { echo "HTTP 502 (stub)" >&2; exit 1; }; [ -f "$GH_STATE/release" ] || exit 1; cat "$GH_STATE/assets" 2>/dev/null; exit 0 ;;
      *) # GH_GONE: there at the first look, gone at the second
         if [ -n "${GH_GONE:-}" ] && [ ! -f "$GH_STATE/looked" ]; then : > "$GH_STATE/looked"; exit 0; fi
         [ -f "$GH_STATE/release" ] && exit 0; exit 1 ;;
    esac ;;
  "release create") [ "${GH_CREATE_RC:-0}" = 0 ] || { echo "HTTP 403 (stub)" >&2; exit 1; }; : > "$GH_STATE/release"; exit 0 ;;
  "release upload")
    [ "${GH_UPLOAD_RC:-0}" = 0 ] || { echo "HTTP 404 (stub)" >&2; exit 1; }
    for a in "$@"; do case "$a" in /*)
      name=$(basename "$a")
      # another run takes the name between the list and the upload, once
      if [ -n "${GH_RACE:-}" ] && [ ! -f "$GH_STATE/raced" ]; then : > "$GH_STATE/raced"; printf '%s\n' "$name" >> "$GH_STATE/assets"; fi
      if grep -qxF -- "$name" "$GH_STATE/assets" 2>/dev/null; then   # as gh: refused, unless --clobber replaces it
        case " $* " in *" --clobber "*) printf '%s\n' "$name" >> "$GH_STATE/clobbered" ;;
          *) echo "asset under the same name already exists: [$name]" >&2; exit 1 ;; esac
      else printf '%s\n' "$name" >> "$GH_STATE/assets"; fi ;;
    esac; done; exit 0 ;;
esac
case "${1:-}" in
  api)
    case " $* " in
      *" PATCH "*)
        [ "${GH_PATCH_RC:-0}" = 0 ] || { cat >/dev/null; echo "HTTP 403 (stub)" >&2; exit 1; }
        cat > "$GH_STATE/patch.json"; r="${2#repos/}"; printf 'https://github.com/%s/issues/%s\n' "${r%%/issues/*}" "${r##*/}"; exit 0 ;;
    esac
    case "$2" in
      user) [ "${GH_LOGIN:-o}" != fail ] || { echo "HTTP 401 (stub)" >&2; exit 1; }; printf '%s\n' "${GH_LOGIN:-o}"; exit 0 ;;
      repos/*/issues/*)
        # gh-egress.sh asks where the issue is before it writes (`--jq .html_url + …`); gh-rest.sh reads the object
        case " $* " in
          *" --jq "*) r="${2#repos/}"; printf 'https://github.com/%s/issues/%s\n' "${r%%/issues/*}" "${r##*/}"; exit 0 ;;
        esac
        jq -n --rawfile b "$GH_STATE/body" '{body:$b, number:7, state:"open"}'; exit 0 ;;
      repos/*)
        case "${GH_PRIVATE:-false}" in
          fail) echo "HTTP 404 (stub)" >&2; exit 1 ;;
          *) printf '{"private": %s, "name": "r", "full_name": "o/r"}\n' "${GH_PRIVATE:-false}"; exit 0 ;;
        esac ;;
    esac ;;
esac
echo "stub gh: unexpected call: $*" >&2; exit 97
GHSTUB
install -m 755 "$ROOT/gh.stub" "$ROOT/path/gh" || exit 1
export PATH="$ROOT/path:$PATH"
unset GH_HOST

N=0
fresh() { # a new state directory and log
  N=$((N + 1)); export GH_STATE="$ROOT/state-$N" GH_LOG="$ROOT/state-$N/gh.log"
  mkdir -p "$GH_STATE"; : > "$GH_LOG"; printf 'original body\n\nsecond paragraph\n' > "$GH_STATE/body"
  unset GH_CREATE_RC GH_UPLOAD_RC GH_PATCH_RC GH_PRIVATE GH_LIST_RC GH_RACE GH_LOGIN GH_GONE
  OUT="$GH_STATE/out"; ERR="$GH_STATE/err"
}
run() { python3 -I "$SCRIPT" "$@" > "$OUT" 2> "$ERR"; RC=$?; }
release_calls() { grep -cE '^release |/releases' "$GH_LOG" || true; }
patched_body() { jq -r '.body' "$GH_STATE/patch.json" 2>/dev/null; }
TAB="$(printf '\t')"

SRC="$ROOT/src dir"; mkdir -p "$SRC"
printf 'hello attachment\n' > "$SRC/年會議程.pdf"
printf 'second\n' > "$SRC/shot one.png"
SHA1=$(shasum -a 256 "$SRC/年會議程.pdf" | cut -d' ' -f1)
SIZE1=$(wc -c < "$SRC/年會議程.pdf" | tr -d ' ')

echo "── (b) no attachment: no gh call ──"
for lvl in enforce warn light ""; do
  fresh; run --repo o/r --issue 7 --scrub-level "$lvl"
  assert_exit "b: level [${lvl:-empty}], no file: exit 0" 0 "$RC"
  assert_eq   "b: level [${lvl:-empty}], no file: gh is not called" "" "$(cat "$GH_LOG")"
done

echo "── (a) no write access: nothing is published on the target ──"
fresh; run --repo up/stream --issue 7 --scrub-level enforce --file "$SRC/年會議程.pdf" --desc tpa2026_agenda
assert_exit "a1 enforce: exit 0" 0 "$RC"
assert_eq   "a2 enforce: no release call of either shape" "0" "$(release_calls)"
assert_grep "a3 the issue body is edited through the REST write" "PATCH" "$(cat "$GH_LOG")"
assert_grep "a4 the body keeps what it had" "second paragraph" "$(patched_body)"
assert_grep "a5 the body names the file by its asset name" "issue_7_tpa2026_agenda.pdf" "$(patched_body)"
assert_grep "a6 ...its size" "| $SIZE1 |" "$(patched_body)"
assert_grep "a7 ...its SHA-256" "$SHA1" "$(patched_body)"
refute_grep "a8 ...and no local path" "$SRC" "$(patched_body)"
refute_grep "a8b ...nor the original file name" "年會議程" "$(patched_body)"
assert_grep "a9 the body says why" "no write access" "$(patched_body)"
assert_eq   "a10 stdout has one not-uploaded line" "not-uploaded${TAB}issue_7_tpa2026_agenda.pdf${TAB}$SIZE1${TAB}$SHA1" "$(cat "$OUT")"
assert_eq   "a11 stderr says why in one line" "1" "$(grep -c 'not uploaded' "$ERR")"
assert_grep "a12 ...and where the file is, for the person at this machine" "$SRC/年會議程.pdf" "$(cat "$ERR")"
# a second run does not add a second list
patched_body > "$GH_STATE/body"
run --repo up/stream --issue 7 --scrub-level enforce --file "$SRC/年會議程.pdf" --desc tpa2026_agenda
assert_eq   "a13 a second run leaves one list" "1" "$(patched_body | grep -c '^<!-- idd:attachments-not-uploaded -->')"
assert_eq   "a14 ...with the file listed once" "1" "$(patched_body | grep -c 'issue_7_tpa2026_agenda.pdf')"
assert_grep "a15 ...and the rest of the body kept" "original body" "$(patched_body)"

echo "── (c) level empty or unknown is treated as no write access ──"
for lvl in "" bogus ENFORCE; do
  fresh; run --repo up/stream --issue 7 --scrub-level "$lvl" --file "$SRC/shot one.png"
  assert_exit "c: level [${lvl:-empty}]: exit 0" 0 "$RC"
  assert_eq   "c: level [${lvl:-empty}]: no release call" "0" "$(release_calls)"
  assert_grep "c: level [${lvl:-empty}]: the file is listed in the body" "issue_7_attachment_001.png" "$(patched_body)"
  refute_grep "c: level [${lvl:-empty}]: ...without --desc its own name is not published" "shot_one" "$(patched_body)"
done
fresh; run --repo up/stream --issue 7 --file "$SRC/shot one.png"
assert_exit "c: no --scrub-level at all: usage error" 2 "$RC"
assert_eq   "c: ...and gh is not called" "" "$(cat "$GH_LOG")"

# a body with a mention: the attested logins are passed on to gh-egress.sh, in either flag form
for form in "--mention-attested=someone" "--mention-attested someone"; do
  fresh; printf 'thanks @someone\n' > "$GH_STATE/body"
  # shellcheck disable=SC2086
  run --repo up/stream --issue 7 --scrub-level enforce $form --file "$SRC/shot one.png"
  assert_exit "c: [$form] a body with an attested mention is edited: exit 0" 0 "$RC"
  assert_grep "c: [$form] ...and keeps the mention" "@someone" "$(patched_body)"
done
fresh; printf 'thanks @someone\n' > "$GH_STATE/body"
run --repo up/stream --issue 7 --scrub-level enforce --file "$SRC/shot one.png"
assert_exit "c: without the attestation gh-egress refuses the edit, and the step fails" 1 "$RC"

# an address in the body that the person confirmed: passed on to gh-egress.sh, in either flag form
A=@
for form in "--email-attested=security${A}corp-mail.io" "--email-attested security${A}corp-mail.io"; do
  fresh; printf 'report to security%scorp-mail.io\n' "$A" > "$GH_STATE/body"
  # shellcheck disable=SC2086
  run --repo up/stream --issue 7 --scrub-level enforce $form --file "$SRC/shot one.png"
  assert_exit "c: [${form%%[= ]*}] a body with a confirmed address is edited: exit 0" 0 "$RC"
  assert_grep "c: [${form%%[= ]*}] ...and gains the list" "issue_7_attachment_001.png" "$(patched_body)"
done
fresh; printf 'report to security%scorp-mail.io\n' "$A" > "$GH_STATE/body"
run --repo up/stream --issue 7 --scrub-level enforce --file "$SRC/shot one.png"
assert_exit "c: an address nobody confirmed: gh-egress refuses the edit, and the step fails" 1 "$RC"
assert_grep "c: ...and its message names the address" "security${A}corp-mail.io" "$(cat "$ERR")"

echo "── (h) the list could not be written: the step fails, loudly ──"
fresh; export GH_PATCH_RC=1; run --repo up/stream --issue 7 --scrub-level enforce --file "$SRC/shot one.png"
assert_exit "h1 body edit refused: exit 1" 1 "$RC"
assert_eq   "h2 ...still no release call" "0" "$(release_calls)"
assert_grep "h3 ...stderr says the list was not written" "could not" "$(cat "$ERR")"

echo "── (e) a repository with write access: uploaded as before (#286) ──"
fresh; run --repo o/r --issue 10 --scrub-level warn --file "$SRC/年會議程.pdf" --desc "tpa2026_年會議程" --file "$SRC/shot one.png" --desc "成果發表"
assert_exit "e1 warn, release missing: exit 0" 0 "$RC"
assert_grep "e2 the release is created" "release create attachments --repo o/r" "$(cat "$GH_LOG")"
assert_eq   "e3 asset names are ASCII; a description that folds to nothing gets a number" "issue_10_tpa2026.pdf issue_10_attachment_002.png " "$(tr '\n' ' ' < "$GH_STATE/assets")"
assert_eq   "e4 stdout gives name and URL of each upload" "uploaded${TAB}issue_10_tpa2026.pdf${TAB}https://github.com/o/r/releases/download/attachments/issue_10_tpa2026.pdf
uploaded${TAB}issue_10_attachment_002.png${TAB}https://github.com/o/r/releases/download/attachments/issue_10_attachment_002.png" "$(cat "$OUT")"
refute_grep "e5 the issue body is not edited by the script" "PATCH" "$(cat "$GH_LOG")"
assert_grep "e6 the upload names the release" "release upload attachments" "$(cat "$GH_LOG")"

fresh; : > "$GH_STATE/release"; run --repo o/r --issue 10 --scrub-level light --release files --file "$SRC/shot one.png" --desc shot
assert_exit "e7 light, release present: exit 0" 0 "$RC"
refute_grep "e8 ...no release is created" "release create" "$(cat "$GH_LOG")"
assert_grep "e9 ...the configured release name is used" "release upload files" "$(cat "$GH_LOG")"

# collision: an asset of that name is already there -> renamed, and two files with one description do not collide
fresh; : > "$GH_STATE/release"; printf 'issue_10_report.pdf\n' > "$GH_STATE/assets"
run --repo o/r --issue 10 --scrub-level warn --file "$SRC/年會議程.pdf" --desc report --file "$SRC/年會議程.pdf" --desc report
assert_exit "e10 colliding names: exit 0" 0 "$RC"
assert_eq   "e11 an existing asset is not overwritten, and the two uploads differ" "issue_10_report.pdf issue_10_report_001.pdf issue_10_report_002.pdf " "$(tr '\n' ' ' < "$GH_STATE/assets")"
assert_grep "e12 stderr notes the changed name" "issue_10_report_001.pdf" "$(cat "$ERR")"

# the list of assets cannot be read: not the same as "no asset". Nothing is uploaded.
fresh; : > "$GH_STATE/release"; printf 'issue_10_report.pdf\n' > "$GH_STATE/assets"; export GH_LIST_RC=1
run --repo o/r --issue 10 --scrub-level warn --file "$SRC/年會議程.pdf" --desc report
assert_exit "e16 the assets could not be listed: exit 1" 1 "$RC"
refute_grep "e17 ...nothing is uploaded" "release upload" "$(cat "$GH_LOG")"
assert_grep "e18 ...stderr gives the reason gh gave" "HTTP 502" "$(cat "$ERR")"
# the name is taken after the list was read: another name, and the other run's asset stays
fresh; : > "$GH_STATE/release"; export GH_RACE=1
run --repo o/r --issue 10 --scrub-level warn --file "$SRC/年會議程.pdf" --desc report
assert_exit "e19 a name taken meanwhile: exit 0" 0 "$RC"
assert_eq   "e20 ...uploaded under another name" "uploaded${TAB}issue_10_report_001.pdf" "$(cut -f1,2 "$OUT")"
refute      "e21 ...and no asset is replaced" test -e "$GH_STATE/clobbered"
refute_grep "e22 no upload asks gh to replace an asset" "--clobber" "$(cat "$GH_LOG")"

# without --desc the name of the file on disk is not published, uploaded or not
fresh; run --repo o/r --issue 10 --scrub-level warn --file "$SRC/shot one.png" --file "$SRC/年會議程.pdf"
assert_eq   "e23 no --desc: a number instead of the file's own name" "issue_10_attachment_001.png issue_10_attachment_002.pdf " "$(tr '\n' ' ' < "$GH_STATE/assets")"

# a file without an extension, and an extension that is not ASCII
printf 'x\n' > "$SRC/noext"; printf 'x\n' > "$SRC/a.檔"
fresh; : > "$GH_STATE/release"; run --repo o/r --issue 3 --scrub-level warn --file "$SRC/noext" --desc plain --file "$SRC/a.檔" --desc odd
assert_eq   "e13 no extension -> bin; an extension with no ASCII letter or digit -> bin" "issue_3_plain.bin issue_3_odd.bin " "$(tr '\n' ' ' < "$GH_STATE/assets")"

fresh; export GH_UPLOAD_RC=1; run --repo o/r --issue 10 --scrub-level warn --file "$SRC/shot one.png" --desc shot
assert_exit "e14 upload fails: exit 1" 1 "$RC"
assert_grep "e15 ...stderr names the asset" "upload failed: issue_10_shot.png" "$(cat "$ERR")"

echo "── (f) --public-policy skip (idd-comment, #415) ──"
fresh; export GH_PRIVATE=true; run --repo o/r --issue 7 --scrub-level light --public-policy skip --record-file "$GH_STATE/block.md" --file "$SRC/shot one.png" --desc shot
assert_exit "f1 private repository: exit 0" 0 "$RC"
assert_grep "f2 ...uploaded" "uploaded${TAB}issue_7_shot.png" "$(cat "$OUT")"
refute      "f3 ...no record file" test -e "$GH_STATE/block.md"
for priv in false fail; do
  fresh; export GH_PRIVATE=$priv; run --repo o/r --issue 7 --scrub-level warn --public-policy skip --record-file "$GH_STATE/block.md" --file "$SRC/shot one.png" --desc shot
  assert_exit "f4 private=$priv: exit 0" 0 "$RC"
  assert_eq   "f5 private=$priv: no release call" "0" "$(release_calls)"
  refute_grep "f6 private=$priv: the issue body is not edited" "PATCH" "$(cat "$GH_LOG")"
  assert_grep "f7 private=$priv: the record file says public repo, not uploaded" "公開 repo，未上傳" "$(cat "$GH_STATE/block.md" 2>/dev/null)"
  assert_grep "f8 private=$priv: ...and lists the file" "issue_7_shot.png" "$(cat "$GH_STATE/block.md" 2>/dev/null)"
done
fresh; export GH_PRIVATE=false; run --repo o/r --issue 7 --scrub-level warn --public-policy upload --file "$SRC/shot one.png" --desc shot
assert_grep "f9 --public-policy upload on a public repository: uploaded" "uploaded${TAB}issue_7_shot.png" "$(cat "$OUT")"
fresh; run --repo up/stream --issue 7 --scrub-level enforce --public-policy skip --record-file "$GH_STATE/block.md" --file "$SRC/shot one.png" --desc shot
assert_grep "f10 no write access with a record file: the reason is the access" "no write access" "$(cat "$GH_STATE/block.md" 2>/dev/null)"
assert_eq   "f11 ...and gh is not called at all" "" "$(cat "$GH_LOG")"

echo "── (k) --check: what a call would do, with nothing written (#415) ──"
# spec-example: issue-attachments / what --check answers
check() { run --check "$@"; }
wrote() { grep -cE '^release (create|upload)|PATCH|POST' "$GH_LOG" || true; }
fresh; check --repo o/r --issue 7 --scrub-level warn --public-policy skip
assert_eq "k1 no file" "0|plan${TAB}nothing${TAB}" "$RC|$(cat "$OUT")"
assert_eq "k2 ...gh is not called" "" "$(cat "$GH_LOG")"
fresh; check --repo up/stream --issue 7 --scrub-level enforce --public-policy skip --file "$SRC/shot one.png"
assert_eq "k3 no write access: there is nothing to ask" "0|plan${TAB}not-uploaded${TAB}no-write-access" "$RC|$(cat "$OUT")"
for priv in false fail; do
  fresh; export GH_PRIVATE=$priv; check --repo o/r --issue 7 --scrub-level warn --public-policy skip --file "$SRC/shot one.png" --desc shot
  assert_eq "k4 private=$priv: ask about the public repository" "0|plan${TAB}ask${TAB}public-repo" "$RC|$(cat "$OUT")"
  assert_eq "k5 private=$priv: nothing is written" "0" "$(wrote)"
done
fresh; export GH_PRIVATE=true; : > "$GH_STATE/release"; check --repo o/r --issue 7 --scrub-level light --public-policy skip --file "$SRC/shot one.png"
assert_eq "k6 private, release present: would upload" "0|plan${TAB}upload${TAB}" "$RC|$(cat "$OUT")"
assert_eq "k7 ...and nothing is written" "0" "$(wrote)"
fresh; export GH_PRIVATE=false; : > "$GH_STATE/release"; check --repo o/r --issue 7 --scrub-level warn --public-policy upload --file "$SRC/shot one.png"
assert_eq "k8 the person already said upload: nothing left to ask" "0|plan${TAB}upload${TAB}" "$RC|$(cat "$OUT")"
fresh; check --repo o/r --issue 7 --scrub-level warn --file "$SRC/missing.png"
assert_exit "k9 a wrong call is still exit 2" 2 "$RC"
# idd-issue on a public repository: no --record-file, so the list goes into the issue body
fresh; export GH_PRIVATE=false; run --repo o/r --issue 7 --scrub-level warn --public-policy skip --file "$SRC/shot one.png" --desc shot
assert_exit "k10 public, skip, no record file: exit 0" 0 "$RC"
assert_eq   "k11 ...no release call" "0" "$(release_calls)"
assert_grep "k12 ...the issue body gains the list with its reason" "公開 repo，未上傳" "$(patched_body)"
assert_grep "k13 ...and keeps what it had" "second paragraph" "$(patched_body)"

echo "── (m) a repository of another owner: no release is created there unasked (#430) ──"
for who in someone-else fail; do
  fresh; export GH_LOGIN=$who; run --repo o/r --issue 7 --scrub-level warn --file "$SRC/shot one.png" --desc shot
  assert_exit "m1 login=$who, no release there: exit 0" 0 "$RC"
  assert_eq   "m2 login=$who: no release is created and nothing is uploaded" "0" "$(grep -cE '^release (create|upload)' "$GH_LOG" || true)"
  assert_eq   "m3 login=$who: stdout says not uploaded" "not-uploaded${TAB}issue_7_shot.png" "$(cut -f1,2 "$OUT")"
  assert_grep "m4 login=$who: the issue body lists the file with the reason" "none was created" "$(patched_body)"
  fresh; export GH_LOGIN=$who; check --repo o/r --issue 7 --scrub-level warn --file "$SRC/shot one.png"
  assert_eq   "m5 login=$who: --check asks about the release" "0|plan${TAB}ask${TAB}new-release" "$RC|$(cat "$OUT")"
  assert_eq   "m6 login=$who: ...and writes nothing" "0" "$(wrote)"
done
fresh; export GH_LOGIN=someone-else; : > "$GH_STATE/release"; run --repo o/r --issue 7 --scrub-level warn --file "$SRC/shot one.png" --desc shot
assert_grep "m7 the release is already there: uploaded as before" "uploaded${TAB}issue_7_shot.png" "$(cat "$OUT")"
fresh; export GH_LOGIN=O; run --repo o/r --issue 7 --scrub-level warn --file "$SRC/shot one.png" --desc shot
assert_grep "m8 one's own repository, letter case aside: the release is created" "release create attachments" "$(cat "$GH_LOG")"
fresh; export GH_LOGIN=someone-else; run --repo o/r --issue 7 --scrub-level warn --create-release yes --file "$SRC/shot one.png" --desc shot
assert_grep "m9 the person said yes: the release is created" "release create attachments" "$(cat "$GH_LOG")"
assert_grep "m10 ...and the file uploaded" "uploaded${TAB}issue_7_shot.png" "$(cat "$OUT")"
fresh; export GH_LOGIN=someone-else GH_PRIVATE=false; check --repo o/r --issue 7 --scrub-level warn --public-policy skip --file "$SRC/shot one.png"
assert_eq   "m11 public and of another owner: both are asked in one answer" "0|plan${TAB}ask${TAB}public-repo,new-release" "$RC|$(cat "$OUT")"
run --repo o/r --issue 7 --scrub-level warn --public-policy skip --file "$SRC/shot one.png"
assert_grep "m12 ...nobody said yes: the public repository is the reason given" "公開 repo，未上傳" "$(patched_body)"
fresh; export GH_LOGIN=someone-else; run --repo o/r --issue 7 --scrub-level warn --record-file "$GH_STATE/block.md" --file "$SRC/shot one.png"
assert_grep "m13 with a record file the reason is in that file" "none was created" "$(cat "$GH_STATE/block.md" 2>/dev/null)"
fresh; run --repo o/r --issue 7 --scrub-level warn --create-release maybe --file "$SRC/shot one.png"
assert_exit "m14 an unknown --create-release: exit 2" 2 "$RC"
fresh; export GH_LOGIN=someone-else; run --repo gh.corp.test/o/r --issue 7 --scrub-level warn --file "$SRC/shot one.png"
assert_grep "m15 the account is the one of the repository's host" "api user --jq .login --hostname gh.corp.test" "$(cat "$GH_LOG")"

# the release was there when the script decided and is gone when it uploads: the permission counts at the creation
fresh; export GH_LOGIN=someone-else GH_GONE=1; run --repo o/r --issue 7 --scrub-level warn --file "$SRC/shot one.png" --desc shot
assert_exit "m16 the release went away meanwhile: exit 0" 0 "$RC"
assert_eq   "m17 ...none is created and nothing is uploaded" "0" "$(grep -cE '^release (create|upload)' "$GH_LOG" || true)"
assert_eq   "m18 ...the file is said not to be uploaded" "not-uploaded${TAB}issue_7_shot.png" "$(cut -f1,2 "$OUT")"
assert_grep "m19 ...and is listed" "none was created" "$(patched_body)"
fresh; export GH_GONE=1; run --repo o/r --issue 7 --scrub-level warn --file "$SRC/shot one.png" --desc shot
assert_grep "m20 the same on one's own repository: created" "release create attachments" "$(cat "$GH_LOG")"

echo "── (n) the links name the host the files are on (#831) ──"
url_of() { cut -f3 "$OUT"; }
for h in gh.corp.test GH.corp.test; do
  fresh; : > "$GH_STATE/release"; GH_HOST=$h run --repo o/r --issue 7 --scrub-level warn --file "$SRC/shot one.png" --desc shot
  assert_eq "n1 GH_HOST=$h" "https://gh.corp.test/o/r/releases/download/attachments/issue_7_shot.png" "$(url_of)"
done
fresh; : > "$GH_STATE/release"; GH_HOST=gh.corp.test run --repo other.test/o/r --issue 7 --scrub-level warn --file "$SRC/shot one.png" --desc shot
assert_eq "n2 a host in --repo wins" "https://other.test/o/r/releases/download/attachments/issue_7_shot.png" "$(url_of)"
fresh; : > "$GH_STATE/release"; GH_HOST= run --repo o/r --issue 7 --scrub-level warn --file "$SRC/shot one.png" --desc shot
assert_eq "n3 an empty GH_HOST is none" "https://github.com/o/r/releases/download/attachments/issue_7_shot.png" "$(url_of)"
fresh; GH_HOST="bad host" run --repo o/r --issue 7 --scrub-level warn --file "$SRC/shot one.png" --desc shot
assert_exit "n4 a GH_HOST that is no host name: exit 2" 2 "$RC"
assert_eq   "n5 ...gh is not called" "" "$(cat "$GH_LOG")"

echo "── (g) wrong calls: exit 2 before anything is done ──"
fresh; run --repo o/r --issue 7 --scrub-level warn --file "$SRC/missing.png"
assert_exit "g1 a file that is not there: exit 2" 2 "$RC"
assert_eq   "g2 ...gh is not called" "" "$(cat "$GH_LOG")"
fresh; run --repo o/r --issue abc --scrub-level warn --file "$SRC/shot one.png"
assert_exit "g3 an issue that is not a number: exit 2" 2 "$RC"
fresh; run --repo "not a repo" --issue 7 --scrub-level warn --file "$SRC/shot one.png"
assert_exit "g4 a repository that is not OWNER/REPO: exit 2" 2 "$RC"
fresh; run --repo o/r --issue 7 --scrub-level warn --desc orphan
assert_exit "g5 --desc before any --file: exit 2" 2 "$RC"
fresh; run --repo o/r --issue 7 --scrub-level warn --public-policy maybe --file "$SRC/shot one.png"
assert_exit "g6 an unknown --public-policy: exit 2" 2 "$RC"
fresh; run --repo o/r --issue 7 --scrub-level warn --release "bad name" --file "$SRC/shot one.png"
assert_exit "g7 a release name with a space: exit 2" 2 "$RC"
assert_eq   "g8 ...gh is not called" "" "$(cat "$GH_LOG")"

print_summary "attach-upload"
