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
# spec-example: issue-attachments / when a file is kept on this machine
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../../attach-upload.py"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup

ROOT="$(git_fixture_mktemp)" || exit 1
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
# from a clone of o/r, unless --cwd says otherwise: that is where the setting attachments_mode comes from (#420)
CLONE="$(git_fixture_mktemp)" || exit 1
git_fixture_init "$CLONE" -b main; git -C "$CLONE" remote add origin https://github.com/o/r.git || exit 1
run() { (cd "$CLONE" && python3 -I "$SCRIPT" "$@") > "$OUT" 2> "$ERR"; RC=$?; }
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

echo "── (l) kept on this machine, not uploaded (#420) ──"
work() { # [configuration] -> R, a clone of o/r with that IDD configuration
  R="$(git_fixture_mktemp)" || exit 1
  git_fixture_init "$R" -b main
  git -C "$R" remote add origin https://github.com/o/r.git || exit 1
  if [ -n "${1:-}" ]; then mkdir -p "$R/.claude/.idd"; printf '%s\n' "$1" > "$R/.claude/.idd/local.json"; fi
}
LOCAL_CFG='{"github_repo": "o/r", "attachments_mode": "local"}'
D=.claude/.idd/attachments/issue-7
kept() { ls "$R/$D" 2>/dev/null | grep -v '^_manifest' | tr '\n' ' '; }
ROW1="| \`issue_7_shot.png\` | \`$D/issue_7_shot.png\` | \`$(shasum -a 256 "$SRC/shot one.png" | cut -d' ' -f1)\` |"

work "$LOCAL_CFG"; fresh; : > "$GH_STATE/release"; export GH_PRIVATE=true
run --repo o/r --issue 7 --scrub-level warn --public-policy upload --create-release yes --cwd "$R" --file "$SRC/shot one.png" --desc shot
assert_exit "l1 attachments_mode local: exit 0" 0 "$RC"
assert_eq   "l2 ...no release call, whatever the flags for an upload say" "0" "$(release_calls)"
assert_eq   "l3 ...the file is in the folder of the issue" "second" "$(cat "$R/$D/issue_7_shot.png" 2>/dev/null)"
assert_eq   "l4 ...stdout names it, its path, size and SHA-256" "local${TAB}issue_7_shot.png${TAB}$D/issue_7_shot.png${TAB}7${TAB}$(shasum -a 256 "$SRC/shot one.png" | cut -d' ' -f1)" "$(cat "$OUT")"
assert_grep "l5 ...the issue body gains the table under its fixed heading" "### Local attachments（僅存本機的附件）" "$(patched_body)"
assert_grep "l6 ...with name, repository path and SHA-256" "$ROW1" "$(patched_body)"
assert_grep "l7 ...and keeps what it had" "second paragraph" "$(patched_body)"
refute_grep "l8 ...no path of this machine" "$R" "$(patched_body)"
refute_grep "l8b ...nor the file's own name" "shot one" "$(patched_body)"
git -C "$R" add -A || exit 1
assert_eq   "l9 what git would commit: the manifest and .gitignore, not the file" ".claude/.idd/attachments/issue-7/_manifest.json .claude/.idd/local.json .gitignore " "$(git -C "$R" diff --cached --name-only | tr '\n' ' ')"
# the same call again, then a second file; a row that another machine wrote stays
OTHER="| \`issue_7_far.pdf\` | \`$D/issue_7_far.pdf\` | \`$(printf 'f%.0s' $(seq 64))\` |"
patched_body | awk -v o="$OTHER" '{ print } /^\|---\|---\|---\|$/ { print o }' > "$GH_STATE/b2"; cp "$GH_STATE/b2" "$GH_STATE/body"
run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png" --desc shot --file "$SRC/年會議程.pdf" --desc shot
assert_exit "l10 again, with a second file: exit 0" 0 "$RC"
assert_eq   "l11 ...the first one is not copied twice" "issue_7_shot.pdf issue_7_shot.png " "$(kept)"
assert_eq   "l12 ...one table with a row for each, the row of the other machine included" "1 3" "$(patched_body | grep -c '^### Local attachments') $(patched_body | grep -c '^| `issue_7_')"
printf 'other bytes\n' > "$SRC/other.png"
run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/other.png" --desc shot
assert_eq   "l13 another file under a name that is taken gets another name" "local${TAB}issue_7_shot_001.png" "$(cut -f1,2 "$OUT")"
assert_eq   "l13b ...and the first one is as it was" "second" "$(cat "$R/$D/issue_7_shot.png")"

# the table for a comment; one run that is not to upload, with a configuration that says nothing
work '{"github_repo": "o/r"}'; fresh; : > "$GH_STATE/release"
run --repo O/R --issue 7 --scrub-level light --no-upload yes --cwd "$R" --record-file "$GH_STATE/block.md" --file "$SRC/shot one.png" --desc shot
assert_eq   "l14 --no-upload yes with a record file: kept, gh is not called" "0|issue_7_shot.png |" "$RC|$(kept)|$(cat "$GH_LOG")"
assert_grep "l15 ...the table is in the record file" "$ROW1" "$(cat "$GH_STATE/block.md")"
fresh; : > "$GH_STATE/release"; run --repo o/r --issue 7 --scrub-level light --no-upload no --cwd "$R" --file "$SRC/shot one.png" --desc shot
assert_grep "l16 --no-upload no, and nothing configured: uploaded as before" "uploaded${TAB}issue_7_shot.png" "$(cat "$OUT")"

# --check
work "$LOCAL_CFG"; fresh; export GH_PRIVATE=false
run --check --repo o/r --issue 7 --scrub-level warn --public-policy skip --cwd "$R" --file "$SRC/shot one.png"
assert_eq   "l17 --check: local, and there is nothing to ask on a public repository" "0|plan${TAB}local${TAB}|" "$RC|$(cat "$OUT")|$(cat "$GH_LOG")"
assert_eq   "l18 ...and nothing is written" ".git .claude" "$(cd "$R" && ls -A | sort -r | tr '\n' ' ' | sed 's/ $//')"

# neither uploaded nor kept: the folder belongs to another repository, or there is no write access
for how in other none enforce; do
  repo=o/r; lvl=warn; why="another repository"
  case "$how" in other) work "$LOCAL_CFG"; repo=o/elsewhere ;; none) R="$(git_fixture_mktemp)" || exit 1 ;; enforce) work "$LOCAL_CFG"; lvl=enforce; why="no write access" ;; esac
  fresh; : > "$GH_STATE/release"; before="$(cd "$R" && find . -path ./.git -prune -o -print | sort)"
  run --repo "$repo" --issue 7 --scrub-level "$lvl" --no-upload yes --public-policy upload --cwd "$R" --file "$SRC/shot one.png" --desc shot
  assert_eq "l19 [$how] listed as not uploaded, no release call" "0|not-uploaded${TAB}issue_7_shot.png|0" "$RC|$(cut -f1,2 "$OUT")|$(release_calls)"
  assert_eq "l20 [$how] ...nothing is copied into the folder" "$before" "$(cd "$R" && find . -path ./.git -prune -o -print | sort)"
  assert_grep "l21 [$how] ...the body says why" "$why" "$(patched_body)"
  assert_grep "l22 [$how] ...and stderr where the file is" "$SRC/shot one.png" "$(cat "$ERR")"
done
work "$LOCAL_CFG"; fresh; run --check --repo o/elsewhere --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png"
assert_eq   "l23 --check says so before" "0|plan${TAB}not-uploaded${TAB}other-repo" "$RC|$(cat "$OUT")"

# it cannot be told whether the files may be uploaded: stop
for cfg in '{"github_repo": "o/r", "attachments_mode": "lokal"}' '{"github_repo": "o/r", "attachments_mode": null}' '{"github_repo": "o/r", "attachments_mode": ["local"]}' '{"github_repo": "o/r",'; do
  work "$cfg"; fresh; : > "$GH_STATE/release"; run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png" --desc shot
  assert_eq "l24 configuration [$cfg]: exit 2, gh is not called" "2|" "$RC|$(cat "$GH_LOG")"
done
work; mkdir -p "$R/.claude"; printf -- '---\ngithub_repo: "o/r"\nattachments_mode: "local"\n---\n' > "$R/.claude/issue-driven-dev.local.md"
fresh; : > "$GH_STATE/release"; run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png" --desc shot
assert_eq "l24b a mode in the legacy .md, which is not read: exit 2, gh is not called" "2|" "$RC|$(cat "$GH_LOG")"
work; for v in '' '<yes|no>' true; do
  fresh; : > "$GH_STATE/release"; run --repo o/r --issue 7 --scrub-level warn --no-upload "$v" --cwd "$R" --file "$SRC/shot one.png"
  assert_eq "l25 --no-upload [$v] is not read as no: exit 2, gh is not called" "2|" "$RC|$(cat "$GH_LOG")"
done
# the candidate that is the repository of the issue decides for it
work '{"github_repo": "o/r", "attachments_mode": "local", "candidates": [{"label": "a", "github_repo": "o/open", "attachments_mode": "release"}, {"label": "b", "github_repo": "o/quiet"}]}'
fresh; : > "$GH_STATE/release"; run --check --repo o/open --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png"
assert_eq   "l26 a candidate with a mode of its own" "plan${TAB}upload${TAB}" "$(cat "$OUT")"
fresh; : > "$GH_STATE/release"; run --check --repo o/quiet --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png"
assert_eq   "l27 ...one without inherits" "plan${TAB}not-uploaded${TAB}other-repo" "$(cat "$OUT")"

# the table could not be written: a failure, and the same call again adds no second copy
work "$LOCAL_CFG"; fresh; export GH_PATCH_RC=1; run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png" --desc shot
assert_exit "l28 the body edit is refused: exit 1" 1 "$RC"
assert_grep "l29 ...stderr says that nothing on the issue names the files" "could not be written" "$(cat "$ERR")"
unset GH_PATCH_RC; run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png" --desc shot
assert_eq   "l30 ...again: one copy, one entry" "0|issue_7_shot.png |1" "$RC|$(kept)|$(jq '.files | length' "$R/$D/_manifest.json")"
# git would not ignore the copy: nothing is copied and nothing is uploaded
work "$LOCAL_CFG"; printf '# >>> idd: attachments kept on this machine only (#420) >>>\n' > "$R/.gitignore"
fresh; : > "$GH_STATE/release"; run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png" --desc shot
assert_eq   "l31 .gitignore cannot be written: exit 1, nothing copied, gh is not called" "1||" "$RC|$(kept)|$(cat "$GH_LOG")"

echo "── (m) where the setting is, and whether it can be told (#420) ──"
# spec-example: issue-attachments / whose setting it is
SHOT="$SRC/shot one.png"
two() { run --check "$@" --file "$SHOT"; CHECKED="$RC|$(cat "$OUT")"; run "$@" --file "$SHOT" --desc shot; }
for how in "no clone" "another repository" "another repository, another mode"; do
  case "$how" in "no clone") R="$(git_fixture_mktemp)" || exit 1 ;; "another repository") work '{"github_repo": "o/r"}' ;; *) work '{"github_repo": "o/r", "attachments_mode": "release"}' ;; esac
  fresh; : > "$GH_STATE/release"; export GH_PRIVATE=true
  two --repo o/elsewhere --issue 7 --scrub-level warn --public-policy skip --cwd "$R"
  assert_eq "m1 [$how] nothing here names the repository: --check asks" "0|plan${TAB}ask${TAB}mode-unknown" "$CHECKED"
  assert_eq "m2 [$how] ...without an answer nothing is uploaded, the list says why" "0|not-uploaded${TAB}issue_7_shot.png|1|" "$RC|$(cut -f1,2 "$OUT")|$(patched_body | grep -c 'not known whether')|$(grep -c 'release upload' "$GH_LOG" | grep -v '^0$')"
  run --repo o/elsewhere --issue 7 --scrub-level warn --public-policy upload --cwd "$R" --file "$SHOT" --desc shot
  assert_eq "m3 [$how] ...the person said upload: uploaded" "0|uploaded${TAB}issue_7_shot.png" "$RC|$(cut -f1,2 "$OUT")"
done
fresh; export GH_PRIVATE=false; run --check --repo o/elsewhere --issue 7 --scrub-level warn --public-policy skip --cwd "$R" --file "$SHOT"
assert_eq "m4 on a public repository both reasons are in the one question" "plan${TAB}ask${TAB}mode-unknown,public-repo" "$(cat "$OUT")"
named() { # what, configuration
  work "$2"; fresh; : > "$GH_STATE/release"; export GH_PRIVATE=true
  run --check --repo o/elsewhere --issue 7 --scrub-level warn --public-policy skip --cwd "$R" --file "$SHOT"; assert_eq "m5 $1: its setting counts, no question" "0|plan${TAB}upload${TAB}" "$RC|$(cat "$OUT")"; }
named "a candidate" '{"github_repo": "o/r", "candidates": [{"label": "a", "github_repo": "O/Elsewhere"}]}'
named "a repository of a group" '{"github_repo": "o/r", "groups": [{"label": "g", "repos": [{"github_repo": "o/elsewhere", "role": "primary"}]}]}'
named "the upstream it tracks" '{"github_repo": "o/r", "tracking_upstream": "o/elsewhere"}'
work '{"github_repo": "o/tracker"}'; fresh; : > "$GH_STATE/release"; export GH_PRIVATE=true
run --check --repo o/r --issue 7 --scrub-level warn --public-policy skip --cwd "$R" --file "$SHOT"
assert_eq "m6 the clone of the repository, configured for another one: its setting counts" "0|plan${TAB}upload${TAB}" "$RC|$(cat "$OUT")"

# spec-example: issue-attachments / a mode that would not be read
stops() { # what, words on stderr
  run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SHOT" --desc shot
  assert_eq "m7 $1: exit 2, gh is not called" "2|" "$RC|$(cat "$GH_LOG")"; assert_grep "m8 ...it names $2" "$2" "$(cat "$ERR")"; }
OLDJ=.claude/issue-driven-dev.local.json; OLDM=.claude/issue-driven-dev.local.md
again() { work "${1:-}"; fresh; : > "$GH_STATE/release"; }
again '{"github_repo": "o/r"}'; printf '{"attachments_mode": "local"}\n' > "$R/$OLDJ"; stops "a mode in the older JSON, below local.json" "$OLDJ"
again '{"github_repo": "o/r"}'; printf -- '---\nattachments_mode: local\n---\n' > "$R/$OLDM"; stops "a mode in the legacy .md, below local.json" "$OLDM"
again; mkdir -p "$R/.claude"; printf '{"github_repo": "o/r"}\n' > "$R/$OLDJ"; printf -- '---\nattachments_mode: local\n---\n' > "$R/$OLDM"; stops "a mode in the legacy .md, below the older JSON" "$OLDM"
again '{"github_repo": "o/r"}'; mkdir -p "$R/pkg/.claude"; printf -- '---\nattachments_mode: local\n---\n' > "$R/pkg/$OLDM"; R="$R/pkg"; stops "a mode in a .md that is nearer than the JSON" "$OLDM"
again '{"github_repo": "o/r"}'; mkdir -p "$R/$OLDJ"; stops "an older file that cannot be read" "$OLDJ"
for key in attachment_mode attachments-mode attachmentsMode Attachments_Mode attachements_mode no_upload; do
  again "{\"github_repo\": \"o/r\", \"$key\": \"local\"}"; stops "the key $key" "$key"
done
again '{"github_repo": "o/r", "candidates": [{"github_repo": "o/r", "attachment_mode": "local"}]}'; stops "a misspelt key in a candidate" attachment_mode
again '{"github_repo": "o/r", "groups": [{"attachments_mode": "local", "repos": []}]}'; stops "the key in a group, where nothing reads it" attachments_mode
again '{"github_repo": "o/r", "attachments_mode": "release", "attachments_release": "files"}'; printf '{"attachments_mode": "local"}\n' > "$R/$OLDJ"
run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SHOT" --desc shot
assert_eq "m9 local.json names a mode itself: the first file that does decides" "0|uploaded" "$RC|$(cut -f1 "$OUT")"
# what the lookup says about a configuration it does not use reaches the caller
R="$(git_fixture_mktemp)" || exit 1; mkdir -p "$R/.claude/.idd"; printf '%s\n' "$LOCAL_CFG" > "$R/.claude/.idd/local.json"
git_fixture_init "$R/in" -b main; git -C "$R/in" remote add origin https://github.com/o/r.git || exit 1
fresh; : > "$GH_STATE/release"; run --repo o/r --issue 7 --scrub-level warn --cwd "$R/in" --file "$SHOT" --desc shot
assert_eq "m10 a configuration above the repository is not used" "0|uploaded" "$RC|$(cut -f1 "$OUT")"
assert_grep "m11 ...and stderr says so" "is not used" "$(cat "$ERR")"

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

echo "── (l) kept on this machine, not uploaded (#420) ──"
work() { # [configuration] -> R, a clone of o/r with that IDD configuration
  R="$(git_fixture_mktemp)" || exit 1
  git_fixture_init "$R" -b main
  git -C "$R" remote add origin https://github.com/o/r.git || exit 1
  if [ -n "${1:-}" ]; then mkdir -p "$R/.claude/.idd"; printf '%s\n' "$1" > "$R/.claude/.idd/local.json"; fi
}
LOCAL_CFG='{"github_repo": "o/r", "attachments_mode": "local"}'
D=.claude/.idd/attachments/issue-7
kept() { ls "$R/$D" 2>/dev/null | grep -v '^_manifest' | tr '\n' ' '; }
ROW1="| \`issue_7_shot.png\` | \`$D/issue_7_shot.png\` | \`$(shasum -a 256 "$SRC/shot one.png" | cut -d' ' -f1)\` |"

work "$LOCAL_CFG"; fresh; : > "$GH_STATE/release"; export GH_PRIVATE=true
run --repo o/r --issue 7 --scrub-level warn --public-policy upload --create-release yes --cwd "$R" --file "$SRC/shot one.png" --desc shot
assert_exit "l1 attachments_mode local: exit 0" 0 "$RC"
assert_eq   "l2 ...no release call, whatever the flags for an upload say" "0" "$(release_calls)"
assert_eq   "l3 ...the file is in the folder of the issue" "second" "$(cat "$R/$D/issue_7_shot.png" 2>/dev/null)"
assert_eq   "l4 ...stdout names it, its path, size and SHA-256" "local${TAB}issue_7_shot.png${TAB}$D/issue_7_shot.png${TAB}7${TAB}$(shasum -a 256 "$SRC/shot one.png" | cut -d' ' -f1)" "$(cat "$OUT")"
assert_grep "l5 ...the issue body gains the table under its fixed heading" "### Local attachments（僅存本機的附件）" "$(patched_body)"
assert_grep "l6 ...with name, repository path and SHA-256" "$ROW1" "$(patched_body)"
assert_grep "l7 ...and keeps what it had" "second paragraph" "$(patched_body)"
refute_grep "l8 ...no path of this machine" "$R" "$(patched_body)"
refute_grep "l8b ...nor the file's own name" "shot one" "$(patched_body)"
git -C "$R" add -A || exit 1
assert_eq   "l9 what git would commit: the manifest and .gitignore, not the file" ".claude/.idd/attachments/issue-7/_manifest.json .claude/.idd/local.json .gitignore " "$(git -C "$R" diff --cached --name-only | tr '\n' ' ')"
# the same call again, then a second file; a row that another machine wrote stays
OTHER="| \`issue_7_far.pdf\` | \`$D/issue_7_far.pdf\` | \`$(printf 'f%.0s' $(seq 64))\` |"
patched_body | awk -v o="$OTHER" '{ print } /^\|---\|---\|---\|$/ { print o }' > "$GH_STATE/b2"; cp "$GH_STATE/b2" "$GH_STATE/body"
run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png" --desc shot --file "$SRC/年會議程.pdf" --desc shot
assert_exit "l10 again, with a second file: exit 0" 0 "$RC"
assert_eq   "l11 ...the first one is not copied twice" "issue_7_shot.pdf issue_7_shot.png " "$(kept)"
assert_eq   "l12 ...one table with a row for each, the row of the other machine included" "1 3" "$(patched_body | grep -c '^### Local attachments') $(patched_body | grep -c '^| `issue_7_')"
printf 'other bytes\n' > "$SRC/other.png"
run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/other.png" --desc shot
assert_eq   "l13 another file under a name that is taken gets another name" "local${TAB}issue_7_shot_001.png" "$(cut -f1,2 "$OUT")"
assert_eq   "l13b ...and the first one is as it was" "second" "$(cat "$R/$D/issue_7_shot.png")"

# the table for a comment; one run that is not to upload, with a configuration that says nothing
work '{"github_repo": "o/r"}'; fresh; : > "$GH_STATE/release"
run --repo O/R --issue 7 --scrub-level light --no-upload yes --cwd "$R" --record-file "$GH_STATE/block.md" --file "$SRC/shot one.png" --desc shot
assert_eq   "l14 --no-upload yes with a record file: kept, gh is not called" "0|issue_7_shot.png |" "$RC|$(kept)|$(cat "$GH_LOG")"
assert_grep "l15 ...the table is in the record file" "$ROW1" "$(cat "$GH_STATE/block.md")"
fresh; : > "$GH_STATE/release"; run --repo o/r --issue 7 --scrub-level light --no-upload no --cwd "$R" --file "$SRC/shot one.png" --desc shot
assert_grep "l16 --no-upload no, and nothing configured: uploaded as before" "uploaded${TAB}issue_7_shot.png" "$(cat "$OUT")"

# --check
work "$LOCAL_CFG"; fresh; export GH_PRIVATE=false
run --check --repo o/r --issue 7 --scrub-level warn --public-policy skip --cwd "$R" --file "$SRC/shot one.png"
assert_eq   "l17 --check: local, and there is nothing to ask on a public repository" "0|plan${TAB}local${TAB}|" "$RC|$(cat "$OUT")|$(cat "$GH_LOG")"
assert_eq   "l18 ...and nothing is written" ".git .claude" "$(cd "$R" && ls -A | sort -r | tr '\n' ' ' | sed 's/ $//')"

# neither uploaded nor kept: the folder belongs to another repository, or there is no write access
for how in other none enforce; do
  repo=o/r; lvl=warn; why="another repository"
  case "$how" in other) work "$LOCAL_CFG"; repo=o/elsewhere ;; none) R="$(git_fixture_mktemp)" || exit 1 ;; enforce) work "$LOCAL_CFG"; lvl=enforce; why="no write access" ;; esac
  fresh; : > "$GH_STATE/release"; before="$(cd "$R" && find . -path ./.git -prune -o -print | sort)"
  run --repo "$repo" --issue 7 --scrub-level "$lvl" --no-upload yes --public-policy upload --cwd "$R" --file "$SRC/shot one.png" --desc shot
  assert_eq "l19 [$how] listed as not uploaded, no release call" "0|not-uploaded${TAB}issue_7_shot.png|0" "$RC|$(cut -f1,2 "$OUT")|$(release_calls)"
  assert_eq "l20 [$how] ...nothing is copied into the folder" "$before" "$(cd "$R" && find . -path ./.git -prune -o -print | sort)"
  assert_grep "l21 [$how] ...the body says why" "$why" "$(patched_body)"
  assert_grep "l22 [$how] ...and stderr where the file is" "$SRC/shot one.png" "$(cat "$ERR")"
done
work "$LOCAL_CFG"; fresh; run --check --repo o/elsewhere --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png"
assert_eq   "l23 --check says so before" "0|plan${TAB}not-uploaded${TAB}other-repo" "$RC|$(cat "$OUT")"

# it cannot be told whether the files may be uploaded: stop
for cfg in '{"github_repo": "o/r", "attachments_mode": "lokal"}' '{"github_repo": "o/r", "attachments_mode": null}' '{"github_repo": "o/r", "attachments_mode": ["local"]}' '{"github_repo": "o/r",'; do
  work "$cfg"; fresh; : > "$GH_STATE/release"; run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png" --desc shot
  assert_eq "l24 configuration [$cfg]: exit 2, gh is not called" "2|" "$RC|$(cat "$GH_LOG")"
done
work; mkdir -p "$R/.claude"; printf -- '---\ngithub_repo: "o/r"\nattachments_mode: "local"\n---\n' > "$R/.claude/issue-driven-dev.local.md"
fresh; : > "$GH_STATE/release"; run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png" --desc shot
assert_eq "l24b a mode in the legacy .md, which is not read: exit 2, gh is not called" "2|" "$RC|$(cat "$GH_LOG")"
work; for v in '' '<yes|no>' true; do
  fresh; : > "$GH_STATE/release"; run --repo o/r --issue 7 --scrub-level warn --no-upload "$v" --cwd "$R" --file "$SRC/shot one.png"
  assert_eq "l25 --no-upload [$v] is not read as no: exit 2, gh is not called" "2|" "$RC|$(cat "$GH_LOG")"
done
# the candidate that is the repository of the issue decides for it
work '{"github_repo": "o/r", "attachments_mode": "local", "candidates": [{"label": "a", "github_repo": "o/open", "attachments_mode": "release"}, {"label": "b", "github_repo": "o/quiet"}]}'
fresh; : > "$GH_STATE/release"; run --check --repo o/open --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png"
assert_eq   "l26 a candidate with a mode of its own" "plan${TAB}upload${TAB}" "$(cat "$OUT")"
fresh; : > "$GH_STATE/release"; run --check --repo o/quiet --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png"
assert_eq   "l27 ...one without inherits" "plan${TAB}not-uploaded${TAB}other-repo" "$(cat "$OUT")"

# the table could not be written: a failure, and the same call again adds no second copy
work "$LOCAL_CFG"; fresh; export GH_PATCH_RC=1; run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png" --desc shot
assert_exit "l28 the body edit is refused: exit 1" 1 "$RC"
assert_grep "l29 ...stderr says that nothing on the issue names the files" "could not be written" "$(cat "$ERR")"
unset GH_PATCH_RC; run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png" --desc shot
assert_eq   "l30 ...again: one copy, one entry" "0|issue_7_shot.png |1" "$RC|$(kept)|$(jq '.files | length' "$R/$D/_manifest.json")"
# git would not ignore the copy: nothing is copied and nothing is uploaded
work "$LOCAL_CFG"; printf '# >>> idd: attachments kept on this machine only (#420) >>>\n' > "$R/.gitignore"
fresh; : > "$GH_STATE/release"; run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/shot one.png" --desc shot
assert_eq   "l31 .gitignore cannot be written: exit 1, nothing copied, gh is not called" "1||" "$RC|$(kept)|$(cat "$GH_LOG")"

echo "── (m) where the setting is, and whether it can be told (#420) ──"
# spec-example: issue-attachments / whose setting it is
SHOT="$SRC/shot one.png"
two() { run --check "$@" --file "$SHOT"; CHECKED="$RC|$(cat "$OUT")"; run "$@" --file "$SHOT" --desc shot; }
for how in "no clone" "another repository" "another repository, another mode"; do
  case "$how" in "no clone") R="$(git_fixture_mktemp)" || exit 1 ;; "another repository") work '{"github_repo": "o/r"}' ;; *) work '{"github_repo": "o/r", "attachments_mode": "release"}' ;; esac
  fresh; : > "$GH_STATE/release"; export GH_PRIVATE=true
  two --repo o/elsewhere --issue 7 --scrub-level warn --public-policy skip --cwd "$R"
  assert_eq "m1 [$how] nothing here names the repository: --check asks" "0|plan${TAB}ask${TAB}mode-unknown" "$CHECKED"
  assert_eq "m2 [$how] ...without an answer nothing is uploaded, the list says why" "0|not-uploaded${TAB}issue_7_shot.png|1|" "$RC|$(cut -f1,2 "$OUT")|$(patched_body | grep -c 'not known whether')|$(grep -c 'release upload' "$GH_LOG" | grep -v '^0$')"
  run --repo o/elsewhere --issue 7 --scrub-level warn --public-policy upload --cwd "$R" --file "$SHOT" --desc shot
  assert_eq "m3 [$how] ...the person said upload: uploaded" "0|uploaded${TAB}issue_7_shot.png" "$RC|$(cut -f1,2 "$OUT")"
done
fresh; export GH_PRIVATE=false; run --check --repo o/elsewhere --issue 7 --scrub-level warn --public-policy skip --cwd "$R" --file "$SHOT"
assert_eq "m4 on a public repository both reasons are in the one question" "plan${TAB}ask${TAB}mode-unknown,public-repo" "$(cat "$OUT")"
named() { # what, configuration
  work "$2"; fresh; : > "$GH_STATE/release"; export GH_PRIVATE=true
  run --check --repo o/elsewhere --issue 7 --scrub-level warn --public-policy skip --cwd "$R" --file "$SHOT"; assert_eq "m5 $1: its setting counts, no question" "0|plan${TAB}upload${TAB}" "$RC|$(cat "$OUT")"; }
named "a candidate" '{"github_repo": "o/r", "candidates": [{"label": "a", "github_repo": "O/Elsewhere"}]}'
named "a repository of a group" '{"github_repo": "o/r", "groups": [{"label": "g", "repos": [{"github_repo": "o/elsewhere", "role": "primary"}]}]}'
named "the upstream it tracks" '{"github_repo": "o/r", "tracking_upstream": "o/elsewhere"}'
work '{"github_repo": "o/tracker"}'; fresh; : > "$GH_STATE/release"; export GH_PRIVATE=true
run --check --repo o/r --issue 7 --scrub-level warn --public-policy skip --cwd "$R" --file "$SHOT"
assert_eq "m6 the clone of the repository, configured for another one: its setting counts" "0|plan${TAB}upload${TAB}" "$RC|$(cat "$OUT")"

# spec-example: issue-attachments / a mode that would not be read
stops() { # what, words on stderr
  run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SHOT" --desc shot
  assert_eq "m7 $1: exit 2, gh is not called" "2|" "$RC|$(cat "$GH_LOG")"; assert_grep "m8 ...it names $2" "$2" "$(cat "$ERR")"; }
OLDJ=.claude/issue-driven-dev.local.json; OLDM=.claude/issue-driven-dev.local.md
again() { work "${1:-}"; fresh; : > "$GH_STATE/release"; }
again '{"github_repo": "o/r"}'; printf '{"attachments_mode": "local"}\n' > "$R/$OLDJ"; stops "a mode in the older JSON, below local.json" "$OLDJ"
again '{"github_repo": "o/r"}'; printf -- '---\nattachments_mode: local\n---\n' > "$R/$OLDM"; stops "a mode in the legacy .md, below local.json" "$OLDM"
again; mkdir -p "$R/.claude"; printf '{"github_repo": "o/r"}\n' > "$R/$OLDJ"; printf -- '---\nattachments_mode: local\n---\n' > "$R/$OLDM"; stops "a mode in the legacy .md, below the older JSON" "$OLDM"
again '{"github_repo": "o/r"}'; mkdir -p "$R/pkg/.claude"; printf -- '---\nattachments_mode: local\n---\n' > "$R/pkg/$OLDM"; R="$R/pkg"; stops "a mode in a .md that is nearer than the JSON" "$OLDM"
again '{"github_repo": "o/r"}'; mkdir -p "$R/$OLDJ"; stops "an older file that cannot be read" "$OLDJ"
for key in attachment_mode attachments-mode attachmentsMode Attachments_Mode attachements_mode no_upload; do
  again "{\"github_repo\": \"o/r\", \"$key\": \"local\"}"; stops "the key $key" "$key"
done
again '{"github_repo": "o/r", "candidates": [{"github_repo": "o/r", "attachment_mode": "local"}]}'; stops "a misspelt key in a candidate" attachment_mode
again '{"github_repo": "o/r", "groups": [{"attachments_mode": "local", "repos": []}]}'; stops "the key in a group, where nothing reads it" attachments_mode
again '{"github_repo": "o/r", "attachments_mode": "release", "attachments_release": "files"}'; printf '{"attachments_mode": "local"}\n' > "$R/$OLDJ"
run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SHOT" --desc shot
assert_eq "m9 local.json names a mode itself: the first file that does decides" "0|uploaded" "$RC|$(cut -f1 "$OUT")"
# what the lookup says about a configuration it does not use reaches the caller
R="$(git_fixture_mktemp)" || exit 1; mkdir -p "$R/.claude/.idd"; printf '%s\n' "$LOCAL_CFG" > "$R/.claude/.idd/local.json"
git_fixture_init "$R/in" -b main; git -C "$R/in" remote add origin https://github.com/o/r.git || exit 1
fresh; : > "$GH_STATE/release"; run --repo o/r --issue 7 --scrub-level warn --cwd "$R/in" --file "$SHOT" --desc shot
assert_eq "m10 a configuration above the repository is not used" "0|uploaded" "$RC|$(cut -f1 "$OUT")"
assert_grep "m11 ...and stderr says so" "is not used" "$(cat "$ERR")"

echo "── (o) the block goes above Current Status, where the next idd-update keeps it (#420, #350) ──"
# spec-example: issue-attachments / where the block goes in the body
update() { IDD_NEW_STATUS=$'---\n\n## Current Status\n\n**Phase**: '"$1" python3 "$HERE/../../lib/current_status_splice.py"; }
body_with_status() { printf '## Problem\n\ntext\n' | update diagnosed > "$GH_STATE/body"; }
count() { patched_body | grep -c -- "$1"; }
place() { patched_body | grep -n -e '^## Problem' -e '^<!-- idd:att' -e '^<!-- /idd:att' -e '^## Current Status' | cut -d: -f2- | cut -c1-24 | tr '\n' '|'; }
for lvl in warn enforce; do
  case "$lvl" in warn) M1="idd:attachments-local"; what="kept here" ;; *) M1="idd:attachments-not-uploaded"; what="not uploaded" ;; esac
  ORDER="## Problem|$(printf '<!-- %s -->' "$M1" | cut -c1-24)|$(printf '<!-- /%s -->' "$M1" | cut -c1-24)|## Current Status|"
  work "$LOCAL_CFG"; fresh; body_with_status; cp "$GH_STATE/body" "$GH_STATE/before"
  run --repo o/r --issue 7 --scrub-level "$lvl" --cwd "$R" --file "$SHOT" --desc shot
  assert_eq "o1 [$what] above Current Status" "0|$ORDER" "$RC|$(place)"
  assert_eq "o2 [$what] ...which is as it was, its seal included" "$(sed -n '/^---$/,$p' "$GH_STATE/before")" "$(patched_body | sed -n '/^---$/,$p')"
  patched_body | update implemented > "$GH_STATE/next"
  assert_eq "o3 [$what] ...and the next idd-update keeps the row" "1" "$(grep -c '^| `issue_7_shot.png`' "$GH_STATE/next")"
  # one an earlier version left below moves up; the row it has stays
  { cat "$GH_STATE/before"; echo; patched_body | sed -n "/^<!-- $M1/,/^<!-- .$M1/p"; } > "$GH_STATE/body"
  run --repo o/r --issue 7 --scrub-level "$lvl" --cwd "$R" --file "$SRC/年會議程.pdf" --desc agenda
  assert_eq "o4 [$what] a block below Current Status moves above it" "0|$ORDER" "$RC|$(place)"
  assert_eq "o5 [$what] ...Current Status is as it was" "$(sed -n '/^---$/,$p' "$GH_STATE/before")" "$(patched_body | sed -n '/^---$/,$p')"
done
work "$LOCAL_CFG"; fresh; body_with_status; run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SHOT" --desc shot
patched_body > "$GH_STATE/body"; run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SRC/年會議程.pdf" --desc agenda
assert_eq "o6 a second call: one block with both rows, above" "1 2 ## Problem|<!-- idd:attachments-loc|<!-- /idd:attachments-lo|## Current Status|" "$(count '^### Local') $(count '^| `issue_7_') $(place)"
fresh; body_with_status; sed 's/$/\r/' "$GH_STATE/body" > "$GH_STATE/b"; cp "$GH_STATE/b" "$GH_STATE/body"; run --repo o/r --issue 7 --scrub-level warn --cwd "$R" --file "$SHOT" --desc shot
assert_eq "o7 a body with CRLF" "## Problem|<!-- idd:attachments-loc|<!-- /idd:attachments-lo|## Current Status|" "$(place | tr -d '\r')"

echo "── (n) a folder made from the main one: the setting of the main folder (#420, #880) ──"
# spec-example: issue-attachments / the setting of the main folder counts in a folder made from it
O="$(git_fixture_mktemp)/o.git" && git_fixture_init "$O" --bare -b main || exit 1
main_with() { # [configuration] [its file] -> M, a main folder with a commit; the origin is a folder until `named`
  work; M="$R"; mkdir -p "$M/pkg/x"; echo x > "$M/pkg/x/a.txt"
  git -C "$M" config user.email dev@example.test; git -C "$M" config user.name Dev
  git -C "$M" add pkg; git -C "$M" commit -qm seed; git -C "$M" remote set-url origin "$O"; git -C "$M" push -qf origin main || exit 1
  if [ -n "${1:-}" ]; then mkdir -p "$M/$(dirname "${2:-.claude/.idd/local.json}")"; printf '%s\n' "$1" > "$M/${2:-.claude/.idd/local.json}"; fi
  fresh; : > "$GH_STATE/release"; export GH_PRIVATE=true
}
at_github() { for d in "$M" "$R"; do git -C "$d" remote set-url origin https://github.com/o/r.git || exit 1; done; }
a_worktree() { R="$(git_fixture_mktemp)/wt" && git -C "$M" worktree add -q -b "lane$N" "$R" main && at_github || exit 1; }
a_clone() { R="$(git_fixture_mktemp)/c" && python3 "$HERE/../../idd-clone.py" create 7 --repo-root "$M" --dir "$R" >/dev/null 2>"$ERR" && at_github || exit 1; CFG="$(grep '^config:' "$ERR" | cut -c1-19)"; }
give() { run --repo o/r --issue 7 --scrub-level warn --cwd "$R${1:-}" --file "$SHOT" --desc shot; }   # [folder below R]
is_kept() { assert_eq "$1: kept, not uploaded" "0|local${TAB}issue_7_shot.png|0" "$RC|$(cut -f1,2 "$OUT")|$(release_calls)"; }
is_sent() { assert_eq "$1: uploaded" "0|uploaded${TAB}issue_7_shot.png" "$RC|$(cut -f1,2 "$OUT")"; }
is_stop() { assert_eq "$1: exit 2, gh is not called" "2|" "$RC|$(cat "$GH_LOG")"; }
SUBCFG=pkg/x/.claude/.idd/local.json
main_with "$LOCAL_CFG"; a_worktree; give; is_kept "n1 a linked worktree outside the main folder"
assert_grep "n1b ...stderr says whose setting it is" "in the main folder, at $M" "$(cat "$ERR")"
assert_eq "n1c ...the file is in the worktree" "second" "$(cat "$R/$D/issue_7_shot.png" 2>/dev/null)"
main_with "$LOCAL_CFG" "$OLDJ"; a_clone; give
assert_eq "n2 the clone did not get the older file" "config: none" "$(printf %s "$CFG" | cut -c1-12)"; is_kept "n2b a clone outside the main folder"
main_with "$LOCAL_CFG"; python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o775)' "$M/.claude"; a_clone; give
assert_eq "n3 the clone did not get a file others can write" "config: not copied" "$(printf %s "$CFG" | cut -c1-18)"; is_kept "n3b such a clone"
main_with "$LOCAL_CFG" "$SUBCFG"; printf '{"github_repo": "o/r"}\n' > "$M/$OLDJ"; a_worktree; give /pkg/x; is_kept "n4 a configuration in a subfolder, a worktree"
fresh; : > "$GH_STATE/release"; give; is_sent "n4b ...it does not count at the top"
main_with "$LOCAL_CFG" "$SUBCFG"; mkdir -p "$M/.claude/.idd"; printf '{"github_repo": "o/r", "attachments_mode": "release"}\n' > "$M/.claude/.idd/local.json"; a_clone; give /pkg/x
assert_eq "n5 the clone got the one at the top" "config: copied" "$(printf %s "$CFG" | cut -c1-14)"; is_kept "n5b ...and the one in the subfolder counts"
git -C "$R" config user.email dev@example.test; W="$(git_fixture_mktemp)/w"; git -C "$R" worktree add -q -b w "$W" main || exit 1; R="$W"
fresh; : > "$GH_STATE/release"; give /pkg/x; is_kept "n6 a linked worktree of that clone"
main_with "$LOCAL_CFG"; R="$(git_fixture_mktemp)/rest"; git clone -q "$O" "$R"; printf '{"mark": "m", "root": "%s", "issue": 7}\n' "$M" > "$R/.git/idd-rest-mark"; at_github
give; is_kept "n7 the clone of a rest run"
main_with '{"github_repo": "o/r"'; a_worktree; give; is_stop "n8 the one of the main folder cannot be read"
main_with '{"github_repo": "o/r", "attachment_mode": "local"}'; a_worktree; give; is_stop "n9 the main folder has a misspelt key"
main_with; a_clone; mv "$M" "$M.moved"; give; is_stop "n10 the main folder is not there, nothing is configured here"
assert_grep "n10b ...stderr names it" "$M" "$(cat "$ERR")"
mkdir -p "$R/.claude/.idd"; printf '{"github_repo": "o/r"}\n' > "$R/.claude/.idd/local.json"; give; is_sent "n11 ...with a configuration here"
mkdir -p "$M"; rm "$R/.claude/.idd/local.json"; echo '{' > "$R/.git/idd-clone-mark"; fresh; : > "$GH_STATE/release"; give; is_stop "n12 the mark of the clone cannot be read"
main_with '{"github_repo": "o/r"}'; a_worktree; give; is_sent "n13 the main folder does not say local"
main_with; a_worktree; give; is_sent "n14 nothing is configured in either"
B="$(git_fixture_mktemp)"; git clone -q --bare "$O" "$B/b.git"; R="$B/lane"; git -C "$B/b.git" worktree add -q "$R" main; git -C "$R" remote set-url origin https://github.com/o/r.git || exit 1
fresh; : > "$GH_STATE/release"; give; is_sent "n15 a worktree of a bare repository, which has no main folder"
# a submodule of a worktree: the same submodule of the main folder
main_with; S="$M"; main_with; git -C "$M" -c protocol.file.allow=always submodule add -q "file://$S" sub >/dev/null 2>&1; git -C "$M" commit -qm sub || exit 1; a_worktree
git -C "$R" -c protocol.file.allow=always submodule --quiet update --init >/dev/null 2>&1; for d in "$M" "$R"; do git -C "$d/sub" remote set-url origin https://github.com/o/r.git || exit 1; done
mkdir -p "$M/sub/.claude/.idd"; printf '%s\n' "$LOCAL_CFG" > "$M/sub/.claude/.idd/local.json"; give /sub; is_kept "n16 a submodule of a linked worktree"

print_summary "attach-upload"
