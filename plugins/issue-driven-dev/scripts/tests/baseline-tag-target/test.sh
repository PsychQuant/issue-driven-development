#!/usr/bin/env bash
# test.sh — #645: the baseline tag is made in the repository of the issue, not in
# whatever clone `idd-issue` happens to run in.
#
# Step 3.6 ran `git tag` and `git push` in the current directory. With
# `--target <owner/repo>` the issue can be in another repository: the current
# clone then got `idd-<N>-baseline` for an issue number that is not its own (and
# skipped its own baseline when it later reached that number), and the repository
# of the issue got no tag.
#
# The fenced block of Step 3.6 is cut out of SKILL.md and run as written, in
# bash, /bin/bash 3.2 and zsh, with the real scripts/baseline-tag.py. Clones have
# a real bare remote; the clone's origin is written as a github.com URL and a
# `url.<path>.insteadOf` sends git to the bare repository, so `git fetch` and
# `git push` work while the URL names a GitHub repository. `gh` is a stub that
# records every call and answers the REST paths of o/r.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-issue/SKILL.md"
HELPER="$PLUGIN/scripts/baseline-tag.py"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup
TMP="$(git_fixture_mktemp)" || exit 1

BLOCK="$TMP/block.sh"
awk '
    /^```bash[[:space:]]*$/ { infence = 1; buf = ""; hit = 0; next }
    infence && /^```[[:space:]]*$/ { if (hit) { printf "%s", buf; found = 1; exit } infence = 0; next }
    infence { if ($0 ~ /^BASELINE_FMT=/) hit = 1; buf = buf $0 "\n" }
    END { exit found ? 0 : 1 }
' "$SKILL" > "$BLOCK"
assert_eq "the Step 3.6 block is found in idd-issue SKILL.md" 0 "$?"

SHA=0123456789abcdef0123456789abcdef01234567
mkdir -p "$TMP/bin"
cat > "$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
case "$*" in *defaultBranchRef*) printf '%s\n' "${STUB_DEFAULT_BRANCH-main}"; exit 0 ;; esac
[ "${1:-}" = api ] || { echo "unexpected gh call: $*" >&2; exit 1; }
if [ "${2:-}" = -X ]; then   # api -X POST repos/o/r/git/refs -f ref=… -f sha=…
  [ "${3:-} ${4:-}" = "POST repos/o/r/git/refs" ] || { echo "unexpected write: $*" >&2; exit 1; }
  case "${STUB_POST:-ok}" in
    ok)        echo '{"ref":"made"}'; exit 0 ;;
    exists)    echo '{"message":"Reference already exists"}'; echo "gh: Reference already exists (HTTP 422)" >&2; exit 1 ;;
    forbidden) echo "gh: Resource not accessible by personal access token (HTTP 403)" >&2; exit 1 ;;
  esac
fi
case "${2:-}" in
  repos/o/r)
    [ "${STUB_REPO:-ok}" = ok ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
    printf '{"full_name":"o/r","default_branch":"%s"}\n' "${STUB_DEFAULT_BRANCH-main}" ;;
  repos/o/r/git/ref/tags/*)
    case "${STUB_TAG:-absent}" in
      present) echo '{"ref":"refs/tags/there"}' ;;
      broken)  echo "gh: HTTP 502: Bad Gateway" >&2; exit 1 ;;
      *)       echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
    esac ;;
  repos/o/r/git/ref/heads/*)
    [ "${STUB_REF:-ok}" = ok ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
    printf '{"object":{"sha":"%s"}}\n' "${STUB_SHA}" ;;
  *) echo "unexpected api call: $*" >&2; exit 1 ;;
esac
STUB
chmod +x "$TMP/bin/gh"
export GH_LOG="$TMP/gh.log" STUB_SHA="$SHA"

# new_clone <name> <owner/repo>: a bare remote with one commit on main and a clone whose origin is written as
# https://github.com/<owner/repo>.git. Sets F, REMOTE, CLONE, BASE, CONFIG.
new_clone() {
    F="$TMP/${1}"; mkdir -p "$F"
    git_fixture_init "$F/remote.git" --bare -b main
    git clone -q "$F/remote.git" "$F/clone" 2>/dev/null
    ( cd "$F/clone" && git checkout -q -b main 2>/dev/null; echo base > f && git add f && git commit -q -m base && git push -q origin main )
    git -C "$F/clone" config "url.$F/remote.git.insteadOf" "https://github.com/${2}.git"
    git -C "$F/clone" remote set-url origin "https://github.com/${2}.git"
    REMOTE="$F/remote.git"; CLONE="$F/clone"
    BASE=$(git -C "$CLONE" rev-parse HEAD)
    printf '{}\n' > "$F/config.json"; CONFIG="$F/config.json"
}
# run_block <shell> <dir> <number>: the block, run in <dir> for an issue of o/r; output in $OUT
run_block() {
    OUT="$TMP/out.$$.$RANDOM"; : > "$GH_LOG"
    local f=""; [ "${1}" = zsh ] && f=-f
    ( cd "${2}" && PATH="$TMP/bin:$PATH" CLAUDE_PLUGIN_ROOT="${ROOT:-$PLUGIN}" CONFIG_PATH="$CONFIG" NUMBER="${3}" GITHUB_REPO=o/r "${1}" $f "$BLOCK" ) > "$OUT" 2>&1
    RC=$?
}
tags_of() { git -C "${1}" tag --list | tr '\n' ' '; }
posted() { grep -c '^api -X POST repos/o/r/git/refs' "$GH_LOG" || true; }

SHELLS="bash"
[ -x /bin/bash ] && [ "$(/bin/bash -c 'printf %s "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"')" = 3.2 ] && SHELLS="$SHELLS /bin/bash"
[ "$SHELLS" = bash ] && echo "SKIP: /bin/bash is not bash 3.2 here — the 3.2 runs are the bash on PATH only" >&2
command -v zsh >/dev/null 2>&1 && SHELLS="$SHELLS zsh"

for SH in $SHELLS; do
    T="$(basename "$SH")-$RANDOM"
    # spec-example: idd-issue-baseline-tag / the issue is in another repository than the clone
    new_clone "other-$T" x/y
    run_block "$SH" "$CLONE" 42
    assert_eq "[$SH] other repo: the block ends without an error status" 0 "$RC"
    assert_eq "[$SH] other repo: the clone has no new tag" "" "$(tags_of "$CLONE")"
    assert_eq "[$SH] other repo: nothing was pushed to the clone's remote" "" "$(tags_of "$REMOTE")"
    assert_output_grep "[$SH] other repo: the tag is created in o/r through the API, on the commit of its default branch" \
        "api -X POST repos/o/r/git/refs -f ref=refs/tags/idd-42-baseline -f sha=$SHA" "$GH_LOG"
    assert_output_grep "[$SH] other repo: …read from the remote default branch" "api repos/o/r/git/ref/heads/main" "$GH_LOG"
    refute_output_grep "[$SH] other repo: no GraphQL repo view on this path" "repo view" "$GH_LOG"
    assert_output_grep "[$SH] other repo: the output says where the tag is" "tagged idd-42-baseline at o/r@main ($SHA) through the API" "$OUT"
    refute_output_grep "[$SH] other repo: no warning" "⚠" "$OUT"

    # the clone already has a tag of that name (its own issue 42): it is not what decides, and it is not moved
    git -C "$CLONE" tag idd-42-baseline "$BASE"
    run_block "$SH" "$CLONE" 42
    assert_eq "[$SH] other repo, same-named local tag: the tag is still created in o/r" 1 "$(posted)"
    assert_eq "[$SH] other repo, same-named local tag: the local tag is left alone" "$BASE" "$(git -C "$CLONE" rev-parse 'refs/tags/idd-42-baseline^{commit}')"
    refute_output_grep "[$SH] other repo, same-named local tag: not skipped as existing" "already exists" "$OUT"

    # spec-example: idd-issue-baseline-tag / a directory that is no clone of the issue's repository
    mkdir -p "$TMP/plain-$T"; CONFIG="$TMP/plain-$T/config.json"; printf '{}\n' > "$CONFIG"
    run_block "$SH" "$TMP/plain-$T" 43
    assert_eq "[$SH] not a git repository: tag created through the API" "0|1" "$RC|$(posted)"
    refute "[$SH] not a git repository: no repository was made there" test -e "$TMP/plain-$T/.git"
    new_clone "noorigin-$T" o/r
    git -C "$CLONE" remote remove origin
    run_block "$SH" "$CLONE" 44
    assert_eq "[$SH] no origin remote: tag created through the API, none in the clone" "0|1|" "$RC|$(posted)|$(tags_of "$CLONE")"
    new_clone "otherhost-$T" o/r
    git -C "$CLONE" remote set-url origin "https://ghe.example.invalid/o/r.git"
    run_block "$SH" "$CLONE" 45
    assert_eq "[$SH] origin on another host: tag created through the API, none in the clone" "0|1|" "$RC|$(posted)|$(tags_of "$CLONE")"

    # spec-example: idd-issue-baseline-tag / the tag is already in the issue's repository
    new_clone "exists-$T" x/y
    STUB_TAG=present run_block "$SH" "$CLONE" 46
    assert_eq "[$SH] tag already in o/r: nothing is created" "0|0" "$RC|$(posted)"
    assert_output_grep "[$SH] tag already in o/r: said as a skip" "idd-46-baseline already exists in o/r — skip (idempotent)" "$OUT"
    STUB_POST=exists run_block "$SH" "$CLONE" 46
    assert_eq "[$SH] the create answers 'already exists': not an error" 0 "$RC"
    assert_output_grep "[$SH] the create answers 'already exists': said as a skip" "already exists in o/r — skip (idempotent)" "$OUT"
    refute_output_grep "[$SH] the create answers 'already exists': no warning" "⚠" "$OUT"

    # spec-example: idd-issue-baseline-tag / the API fails
    api_fails() { # label — after a run_block made under one failing STUB_*
        assert_eq "[$SH] ${1}: the block still ends without an error status" 0 "$RC"
        assert_output_grep "[$SH] ${1}: a warning says no baseline tag was made" "⚠ auto_tag baseline: could not tag idd-47-baseline in o/r through the API — no baseline tag (graceful-skip, continuing)" "$OUT"
        assert_eq "[$SH] ${1}: no tag in the clone, nothing pushed" "|" "$(tags_of "$CLONE")|$(tags_of "$REMOTE")"
    }
    STUB_REPO=gone run_block "$SH" "$CLONE" 47;      api_fails "the repository cannot be read"
    STUB_REF=gone run_block "$SH" "$CLONE" 47;       api_fails "the default branch cannot be read"
    STUB_POST=forbidden run_block "$SH" "$CLONE" 47; api_fails "the create is refused"
    assert_output_grep "[$SH] the create is refused: gh's reason is shown" "HTTP 403" "$OUT"
    STUB_TAG=broken run_block "$SH" "$CLONE" 47;     api_fails "the lookup of the tag fails"
    refute_output_grep "[$SH] the lookup of the tag fails: nothing is created blind" "api -X POST" "$GH_LOG"

    # a default branch with a slash keeps it; any other character that is not safe in a path is encoded
    STUB_DEFAULT_BRANCH="release/1.x" run_block "$SH" "$CLONE" 48
    assert_output_grep "[$SH] a default branch with a slash" "api repos/o/r/git/ref/heads/release/1.x" "$GH_LOG"
    STUB_DEFAULT_BRANCH="odd#name" run_block "$SH" "$CLONE" 48
    assert_output_grep "[$SH] a default branch with '#': encoded in the path" "api repos/o/r/git/ref/heads/odd%23name" "$GH_LOG"

    # the configured format is honoured; a format that makes a name with a space is refused before any request
    printf '{"auto_tag": {"baseline_format": "start-{N}"}}\n' > "$CONFIG"
    run_block "$SH" "$CLONE" 13
    assert_output_grep "[$SH] configured format: the tag sent is start-13" "ref=refs/tags/start-13 " "$GH_LOG"
    printf '{"auto_tag": {"baseline_format": "bad name {N}"}}\n' > "$CONFIG"
    run_block "$SH" "$CLONE" 13
    assert_eq "[$SH] a tag name with a space: no request, a warning, exit 0" "0|0|1" "$RC|$(wc -l < "$GH_LOG" | tr -d ' ')|$(grep -c '⚠ auto_tag baseline' "$OUT")"

    # spec-example: idd-issue-baseline-tag / the clone is of the issue's repository
    new_clone "same-$T" o/r
    ( cd "$CLONE" && echo a > a && git add a && git commit -q -m "local only" )
    run_block "$SH" "$CLONE" 50
    assert_eq "[$SH] same repo: tagged in the clone and pushed, on the remote's commit" "$BASE|$BASE" \
        "$(git -C "$CLONE" rev-parse -q --verify 'refs/tags/idd-50-baseline^{commit}')|$(git -C "$REMOTE" rev-parse -q --verify 'refs/tags/idd-50-baseline^{commit}')"
    assert_eq "[$SH] same repo: no REST call at all (the tag is made by git)" 0 "$(grep -c '^api ' "$GH_LOG" || true)"
    assert_output_grep "[$SH] same repo: the usual line" "tagged idd-50-baseline at origin/main ($BASE) + pushed to origin" "$OUT"

    # the script cannot be run: no tag anywhere — not in the clone either, since nothing says it is the right one
    ROOT="$TMP/empty-root" run_block "$SH" "$CLONE" 51
    assert_eq "[$SH] baseline-tag.py missing: exit 0, no tag in the clone, none pushed, no request" "0|||0" \
        "$RC|$(tags_of "$CLONE" | tr ' ' '\n' | grep -c 51 | sed 's/^0$//')|$(tags_of "$REMOTE" | tr ' ' '\n' | grep -c 51 | sed 's/^0$//')|$(posted)"
    assert_output_grep "[$SH] baseline-tag.py missing: a warning says no baseline tag was made" "⚠ auto_tag baseline: could not tell whether this directory is a clone of o/r — no baseline tag (graceful-skip, continuing)" "$OUT"

    # an invalid issue number never reaches the API either
    new_clone "badnum-$T" x/y
    run_block "$SH" "$CLONE" ""
    assert_eq "[$SH] other repo, no issue number: no request at all" "0|0" "$RC|$(wc -l < "$GH_LOG" | tr -d ' ')"
done

# ── baseline-tag.py place: which URLs name the issue's repository ──
# spec-example: idd-issue-baseline-tag / which origin counts as the issue's repository
new_clone place o/r
place() { # <origin url or ""> <target> → the word printed
    if [ -n "${1}" ]; then git -C "$CLONE" remote set-url origin "${1}"; fi
    ( cd "$CLONE" && env -u GH_HOST python3 -I "$HELPER" place --repo "${2}" )
}
for url in "https://github.com/o/r.git" "https://github.com/o/r" "https://github.com/O/R.git" "git@github.com:o/r.git" \
           "ssh://git@github.com/o/r.git" "https://user@github.com/o/r.git" "https://www.github.com/o/r"; do
    assert_eq "place: $url is o/r → cwd" "cwd" "$(place "$url" o/r)"
done
for url in "https://github.com/o/other.git" "https://github.com/x/r.git" "https://ghe.example.invalid/o/r.git" \
           "https://github.com/o/r/extra.git" "/some/local/path/o/r.git" "not a url"; do
    assert_eq "place: $url is not o/r → api" "api" "$(place "$url" o/r)"
done
assert_eq "place: a target written with its host" "cwd" "$(place "https://github.com/o/r.git" github.com/o/r)"
assert_eq "place: a target on another host than origin" "api" "$(place "https://github.com/o/r.git" ghe.example.invalid/o/r)"
assert_eq "place: GH_HOST is the host of a bare OWNER/REPO" "cwd" \
    "$(git -C "$CLONE" remote set-url origin https://ghe.example.invalid/o/r.git; cd "$CLONE" && GH_HOST=ghe.example.invalid python3 -I "$HELPER" place --repo o/r)"
( cd "$CLONE" && python3 -I "$HELPER" place --repo "" ) > "$TMP/place.out" 2>/dev/null; RC=$?
assert_eq "place: an empty --repo is a usage error with nothing on stdout" "2|" "$RC|$(cat "$TMP/place.out")"
( cd "$CLONE" && python3 -I "$HELPER" place ) > "$TMP/place.out" 2>/dev/null; RC=$?
assert_eq "place: no --repo is a usage error with nothing on stdout" "2|" "$RC|$(cat "$TMP/place.out")"

# ── the remote that is fetched and pushed is the one compared (review of PR #799) ──
# Step 3.6 fetches from and pushes to auto_tag.push_remote, not always origin, and a remote can push somewhere
# else than it fetches from (pushurl). `cwd` only when every one of those destinations is the issue's repository.
# spec-example: idd-issue-baseline-tag / the fetch and push destinations decide
new_clone dest o/r
git -C "$CLONE" remote add up https://github.com/o/other.git
dest() { ( cd "$CLONE" && env -u GH_HOST python3 -I "$HELPER" place --repo o/r "$@" ); }
assert_eq "place: origin is o/r, no --remote → cwd" "cwd" "$(dest)"
assert_eq "place: --remote origin → cwd" "cwd" "$(dest --remote origin)"
assert_eq "place: the push remote names another repository, origin names o/r → api" "api" "$(dest --remote up)"
assert_eq "place: a push remote that does not exist → api" "api" "$(dest --remote nosuch)"
assert_eq "place: a push remote name that begins with a dash → api" "api" "$(dest --remote=-x)"
git -C "$CLONE" remote set-url up https://github.com/o/r.git
assert_eq "place: the push remote names o/r → cwd" "cwd" "$(dest --remote up)"
git -C "$CLONE" config remote.origin.pushurl https://github.com/o/other.git
assert_eq "place: origin fetches from o/r but pushes to another repository (pushurl) → api" "api" "$(dest)"
git -C "$CLONE" config remote.origin.pushurl https://github.com/o/r.git
assert_eq "place: a pushurl that names o/r too → cwd" "cwd" "$(dest)"
git -C "$CLONE" config --add remote.origin.pushurl https://github.com/o/mirror.git
assert_eq "place: two pushurls, one of them another repository → api" "api" "$(dest)"
assert_output_grep "Step 3.6 asks about the remote it fetches from and pushes to" 'place --repo "$GITHUB_REPO" --remote "$PUSH_REMOTE"' "$SKILL"

# ── group mode: the later steps address the primary issue's repository ──
G="$(awk '
  /^#### 3\.G /            { in_g = 1; next }
  in_g && /^### Step 3\.5/ { exit }
  in_g && /^```bash[[:space:]]*$/ { inb = 1; buf = ""; next }
  in_g && inb && /^```[[:space:]]*$/ { if (buf ~ /PRIMARY_URL=/) { printf "%s", buf; exit } inb = 0; next }
  inb { buf = buf $0 "\n" }
' "$SKILL")"
assert_grep "3.G: after the primary is created, GITHUB_REPO is the primary's repository" 'NUMBER="$PRIMARY_NUM"; GITHUB_REPO="$PRIMARY_REPO"' "$G"

# ── the prose ──
S="$(cat "$SKILL")"
refute_grep "idd-issue: no line says the tag goes in the current directory's repository" "tag 打在當前 cwd 的 repo（Step 0.5 解析結果）" "$S"
assert_grep "idd-issue: the rule is written as two cases" "只有這兩種，不得依性質相似類推第三種" "$S"
assert_grep "idd-issue: Step 0 task says the tag is made in the issue's repository" "in the repository of the issue (#645)" "$S"
assert_grep "idd-issue: Step 5 reports a tag that was not made" "沒有打 baseline tag" "$S"
assert_output_grep "config-protocol: says where the tag is made when the issue is in another repository" "through the API in the repository of the issue" "$PLUGIN/references/config-protocol.md"

print_summary "baseline-tag-target (#645)"
