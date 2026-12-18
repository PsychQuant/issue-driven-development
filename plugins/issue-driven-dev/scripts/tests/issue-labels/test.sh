#!/usr/bin/env bash
# Test: idd-issue checks every label against the repository before it creates the issue (#439).
#
# Step 3.A (and 3.G, for the primary and for every tracking repository) passed `--label "$TYPE"`.
# Type is bug / feature / refactor / docs / meeting; GitHub's default label set has `bug`,
# `enhancement` and `documentation`, not `feature`, `refactor`, `docs` or `meeting`. `gh issue create`
# and gh-egress's REST transport refuse the whole create for a label that does not exist, so on a
# default repository four of the five types created nothing.
#
# Part 1 runs scripts/issue-labels.py against a stub `gh` that knows each repository's labels.
# Part 2 cuts the create blocks out of SKILL.md and runs them as written, with the real helper, a
# stub `gh` and a stub gh-egress.sh that records its arguments. The control runs the old create
# line against the same stub and must be refused, so the stub really reproduces the failure.
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-issue/SKILL.md"
HELPER="$PLUGIN/scripts/issue-labels.py"
. "$PLUGIN/scripts/lib/assert-helpers.sh"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/issue-labels-XXXXXX") || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

# --- stub gh: `gh api repos/<o>/<r>/labels/<name> …` answers from $LABELS_DIR/<o>__<r> ---------
mkdir -p "$TMP/bin" "$TMP/labels"
cat > "$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
[ "${1:-}" = api ] || { echo "unexpected gh $*" >&2; exit 1; }
case "${2:-}" in
  repos/*/*/labels/*) ;;
  *) echo "unexpected api ${2:-}" >&2; exit 1 ;;
esac
rest="${2#repos/}"; owner="${rest%%/*}"; rest="${rest#*/}"; repo="${rest%%/*}"
name=$(python3 -c 'import sys, urllib.parse; print(urllib.parse.unquote(sys.argv[1]))' "${rest#*/labels/}")
case "$name" in netfail) echo "gh: HTTP 502: Bad Gateway" >&2; exit 1 ;; esac
file="$LABELS_DIR/${owner}__${repo}"
[ -f "$file" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
while IFS= read -r l; do
  if [ "$(printf '%s' "$l" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')" ]; then
    printf '%s\n' "$l"; exit 0   # what `--jq .name` prints: the repository's own spelling
  fi
done < "$file"
echo "gh: Not Found (HTTP 404)" >&2; exit 1
STUB
chmod +x "$TMP/bin/gh"
export GH_LOG="$TMP/gh.log" LABELS_DIR="$TMP/labels"
# GitHub's default label set
printf '%s\n' bug documentation duplicate enhancement "good first issue" "help wanted" invalid question wontfix > "$TMP/labels/o__default"
printf '%s\n' Bug feature enhancement docs documentation refactor meeting P0 > "$TMP/labels/o__full"
printf '%s\n' feature > "$TMP/labels/t__one"

helper() { # args… → stdout in $OUT, stderr in $ERR, code in $RC
  : > "$GH_LOG"
  OUT=$(PATH="$TMP/bin:$PATH" python3 -I "$HELPER" "$@" 2> "$TMP/err"); RC=$?
  ERR=$(cat "$TMP/err")
}

echo "issue-labels.py resolve"
# spec-example: idd-issue-labels / a type becomes a label the repository has
helper resolve --repo o/default --type bug
assert_eq "default repo, bug: the label is bug" "0|bug" "$RC|$OUT"
helper resolve --repo o/default --type feature
assert_eq "default repo, feature: the label is enhancement" "0|enhancement" "$RC|$OUT"
assert_eq "…and nothing is said: no label was left out" "" "$ERR"
helper resolve --repo o/default --type docs
assert_eq "default repo, docs: the label is documentation" "0|documentation" "$RC|$OUT"
helper resolve --repo o/full --type feature
assert_eq "a repo that has a feature label keeps it (the type's own name is tried first)" "0|feature" "$RC|$OUT"
refute_grep "…and enhancement is not looked up after it" "labels/enhancement" "$(cat "$GH_LOG")"
helper resolve --repo o/full --type docs
assert_eq "a repo that has a docs label keeps it" "0|docs" "$RC|$OUT"
helper resolve --repo o/full --type bug
assert_eq "the label is printed in the repository's spelling" "0|Bug" "$RC|$OUT"
# spec-example: idd-issue-labels / a type with no label in the repository is left out
for t in refactor meeting; do
  helper resolve --repo o/default --type "$t"
  assert_eq "default repo, $t: exit 0 and no label" "0|" "$RC|$OUT"
  assert_grep "…and stderr names the label that is missing" "has no label '$t'" "$ERR"
  assert_grep "…and says the issue is created without it" "created without a label for type '$t'" "$ERR"
done
helper resolve --repo o/default --type chore
assert_eq "a value that is not one of the five types: exit 0 and no label" "0|" "$RC|$OUT"
assert_grep "…with the reason" "is not one of the issue types" "$ERR"
assert_eq "…and no request (no label name is derived from it)" "" "$(cat "$GH_LOG")"
# spec-example: idd-issue-labels / a label passed as it is goes through the same check
helper resolve --repo o/full --type bug --label P0 --label P1 --label bug
assert_eq "extra labels: the one that exists is kept, a repeat is not printed twice" "0|Bug P0" "$RC|$(printf '%s' "$OUT" | tr '\n' ' ')"
assert_grep "…and the missing one is named" "has no label 'P1'" "$ERR"
helper resolve --repo o/default --label "good first issue"
assert_eq "a label with spaces is one line" "0|good first issue" "$RC|$OUT"
assert_grep "…and URL-encoded in the request" "labels/good%20first%20issue" "$(cat "$GH_LOG")"
# spec-example: idd-issue-labels / a lookup that fails is not a missing label
helper resolve --repo o/default --label netfail --type bug
assert_eq "a failed lookup: exit 0, the label is left out, the others are still checked" "0|bug" "$RC|$OUT"
assert_grep "…and stderr says the lookup failed, with gh's message" "lookup of 'netfail' in o/default failed (gh: HTTP 502" "$ERR"
refute_grep "…not that the label is missing" "has no label 'netfail'" "$ERR"
for bad in . .. ./bug "a/../bug" /bug bug/ a//b; do
  helper resolve --repo o/default --label "$bad"
  assert_eq "'$bad' is never attached and never looked up" "0||" "$RC|$OUT|$(cat "$GH_LOG")"
done
helper resolve --type bug
assert_eq "no --repo: usage error (exit 2), nothing printed" "2|" "$RC|$OUT"
helper resolve --repo "" --type bug
assert_eq "an empty --repo: usage error, not the repository of the current directory" "2||" "$RC|$OUT|$(cat "$GH_LOG")"
helper resolve --repo o/default --typ bug
assert_eq "an abbreviated flag is a usage error" "2" "$RC"

echo "issue-labels.py exists"
helper exists --repo o/default -- bug;      assert_eq "exists: 0 for a label the repository has" "0|" "$RC|$OUT"
helper exists --repo o/default -- feature;  assert_eq "exists: 1 for one it does not have" "1" "$RC"
helper exists --repo o/default -- netfail;  assert_eq "exists: 2 when the lookup failed" "2" "$RC"
assert_grep "…with gh's message" "HTTP 502" "$ERR"
helper exists --repo o/default -- -wip;     assert_eq "exists: a name that starts with a dash is a name" "1" "$RC"
assert_grep "…and was looked up" "labels/-wip" "$(cat "$GH_LOG")"
helper exists --repo o/default;             assert_eq "exists without a name: 2 (not 'missing')" "2" "$RC"

# --- Part 2: the create blocks of SKILL.md, as written ------------------------------------------
echo "idd-issue Step 3.A"
fenced_block_with() { # needle → the first fenced bash block (in $SKILL) that contains it
  awk -v needle="${1}" '/^```bash/{buf=""; f=1; next} f&&/^```/{if (index(buf, needle)) {printf "%s", buf; exit} f=0; next} f{buf=buf $0 "\n"}' "$SKILL"
}
S3A="$(fenced_block_with 'gh-egress.sh" create')"
assert_true "the Step 3.A create block is extractable" '[ -n "$S3A" ]'

# a plugin root with the real helper and a stub gh-egress.sh that records its arguments, one per line
FR="$TMP/root"; mkdir -p "$FR/scripts"
ln -s "$HELPER" "$FR/scripts/issue-labels.py"
cat > "$FR/scripts/gh-egress.sh" <<'STUB'
#!/usr/bin/env bash
repo=""; prev=""
for a in "$@"; do [ "$prev" = "--repo" ] && repo="$a"; prev="$a"; done
{ printf 'CALL\n'; printf '%s\n' "$@"; } >> "$EGRESS_ARGS"
# refuse a label the repository does not have, as the real transport does (exit 14)
prev=""
for a in "$@"; do
  if [ "$prev" = "--label" ]; then
    grep -qixF -- "$a" "$LABELS_DIR/$(printf '%s' "$repo" | sed 's#/#__#')" 2>/dev/null \
      || { echo "✗ gh-egress: label '$a' not found in $repo" >&2; exit 14; }
  fi
  prev="$a"
done
echo "https://github.com/$repo/issues/77"
STUB
chmod +x "$FR/scripts/gh-egress.sh"
export EGRESS_ARGS="$TMP/egress.args"
labels_sent() { # the values that followed --label, space-separated
  awk 'prev == "--label" { printf "%s%s", sep, $0; sep = " " } { prev = $0 }' "$EGRESS_ARGS"
}
run3a() { # shell-and-flags… -- repo type  → stdout in $OUT, stderr in $ERR
  local sh=()
  while [ "${1}" != "--" ]; do sh+=("${1}"); shift; done; shift
  : > "$EGRESS_ARGS"; : > "$GH_LOG"
  OUT=$(PATH="$TMP/bin:$PATH" CLAUDE_PLUGIN_ROOT="$FR" GITHUB_REPO="${1}" TITLE=T TYPE="${2}" SCRUB_LEVEL=warn BODY=b \
    "${sh[@]}" -c "$S3A" 2> "$TMP/err"); RC=$?
  ERR=$(cat "$TMP/err")
}
SHELLS="bash"
[ -x /bin/bash ] && [ "$(/bin/bash -c 'printf %s "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"')" = 3.2 ] && SHELLS="bash /bin/bash"
[ "$SHELLS" = bash ] && echo "SKIP: /bin/bash is not bash 3.2 here — the 3.2 runs are the bash on PATH only" >&2
for SH in $SHELLS; do
  # spec-example: idd-issue-labels / the create block attaches only labels that exist
  run3a "$SH" -eu -- o/default feature
  assert_eq "[$SH -eu] default repo, feature: created, stdout is the number alone" "0|77" "$RC|$OUT"
  assert_eq "[$SH -eu] …with the label enhancement" "enhancement" "$(labels_sent)"
  run3a "$SH" -eu -- o/default refactor
  assert_eq "[$SH -eu] default repo, refactor: still created, stdout is the number alone" "0|77" "$RC|$OUT"
  assert_eq "[$SH -eu] …with no --label at all" "" "$(labels_sent)"
  refute_output_grep "[$SH -eu] …and no empty argument in its place" "^$" "$EGRESS_ARGS"
  assert_grep "[$SH -eu] …and stderr says which label was left out" "has no label 'refactor'" "$ERR"
  refute_grep "[$SH -eu] …without an unbound-variable error (empty array, bash 3.2)" "unbound variable" "$ERR"
  run3a "$SH" -eu -- o/full bug
  assert_eq "[$SH -eu] the repository's spelling is what is sent" "Bug" "$(labels_sent)"
  run3a "$SH" -eu -- o/default meeting
  assert_eq "[$SH -eu] default repo, meeting: created without a label" "0|77|" "$RC|$OUT|$(labels_sent)"
done
if command -v zsh >/dev/null 2>&1; then
  run3a zsh -f -- o/default feature
  assert_eq "[zsh] default repo, feature: created with enhancement" "0|77|enhancement" "$RC|$OUT|$(labels_sent)"
  run3a zsh -f -- o/default refactor
  assert_eq "[zsh] default repo, refactor: created without a label" "0|77|" "$RC|$OUT|$(labels_sent)"
fi
# the helper cannot be run at all: the issue is still created, without labels, and it is said
FR2="$TMP/root-nohelper"; mkdir -p "$FR2/scripts"; cp "$FR/scripts/gh-egress.sh" "$FR2/scripts/"
: > "$EGRESS_ARGS"
OUT=$(PATH="$TMP/bin:$PATH" CLAUDE_PLUGIN_ROOT="$FR2" GITHUB_REPO=o/default TITLE=T TYPE=bug SCRUB_LEVEL=warn BODY=b bash -eu -c "$S3A" 2> "$TMP/err"); RC=$?
assert_eq "the helper is missing: the issue is created, without labels" "0|77|" "$RC|$OUT|$(labels_sent)"
assert_output_grep "…and stderr says the labels could not be checked" "labels could not be checked" "$TMP/err"

# control: the old create line against the same stub is refused, and nothing is created
OLD_BLOCK=$(printf '%s' "$S3A" | awk '
  /^LABEL_ARGS=\(\)/ { skip = 1 }
  skip && /^LABELS_EOF$/ { skip = 0; next }
  skip { next }
  { gsub(/\$\{LABEL_ARGS\[@\]\+"\$\{LABEL_ARGS\[@\]\}"\}/, "--label \"$TYPE\""); print }')
: > "$EGRESS_ARGS"
OUT=$(PATH="$TMP/bin:$PATH" CLAUDE_PLUGIN_ROOT="$FR" GITHUB_REPO=o/default TITLE=T TYPE=feature SCRUB_LEVEL=warn BODY=b bash -c "$OLD_BLOCK" 2>/dev/null); RC=$?
assert_eq "control: with --label \"\$TYPE\" the same stub is sent feature on a default repo" "feature" "$(labels_sent)"
assert_true "control: …and the block stops without an issue number" '[ "$RC" -ne 0 ] && [ -z "$OUT" ]'

echo "idd-issue Step 3.G"
G="$TMP/group.sh"
awk '
  /^#### 3\.G /            { in_g = 1; next }
  in_g && /^### Step 3\.5/ { exit }
  in_g && /^```bash[[:space:]]*$/ { inb = 1; buf = ""; next }
  in_g && inb && /^```[[:space:]]*$/ { if (buf ~ /PRIMARY_URL=/) { printf "%s", buf; exit } inb = 0; next }
  inb { buf = buf $0 "\n" }
' "$SKILL" > "$G"
require "the Step 3.G creation block is extractable" test -s "$G"
for SH in $SHELLS; do
  # spec-example: idd-issue-labels / every repository of a group is checked on its own
  : > "$EGRESS_ARGS"
  PATH="$TMP/bin:$PATH" CLAUDE_PLUGIN_ROOT="$FR" G="$G" "$SH" -c '
    PRIMARY_REPO="o/default"; TRACKING_REPOS=("t/one" "o/full"); TRACKING_BODY_MODE=minimal
    TITLE=t; FULL_BODY=full; ONE_LINE_SUMMARY=one; TYPE=feature; SCRUB_LEVEL=warn
    . "$G"' > "$TMP/gout" 2> "$TMP/gerr"; RC=$?
  assert_eq "[$SH] group: the block ends without an error" "0" "$RC"
  # one line per create: "<repo> <labels…>"
  SENT=$(awk '
    /^CALL$/ { if (verb == "create") print repo, labels; verb = ""; repo = ""; labels = ""; n = 0; prev = ""; next }
    { n++; if (n == 1) verb = $0; if (prev == "--repo") repo = $0; if (prev == "--label") labels = labels (labels == "" ? "" : ",") $0; prev = $0 }
    END { if (verb == "create") print repo, labels }' "$EGRESS_ARGS" | tr '\n' ';')
  assert_eq "[$SH] group: primary gets enhancement, each tracking repo its own label" "o/default enhancement;t/one feature;o/full feature;" "$SENT"
done

echo "idd-issue SKILL.md"
S="$(cat "$SKILL")"
refute_grep "no create passes the type as a label unchecked" '--label "$TYPE"' "$S"
assert_eq "3.A and 3.G's repo_labels() are the two places that resolve labels" "2" "$(grep -c 'scripts/issue-labels.py" resolve' "$SKILL")"
assert_eq "3.G resolves for the primary and for each tracking repository" "1|1" "$(grep -c '^repo_labels "$PRIMARY_REPO"' "$G")|$(grep -c '^  repo_labels "$TRACKING_REPO"' "$G")"
refute_grep "Step 3.5 no longer says the type labels are repository defaults" "bug/feature/refactor/docs 是 repo 預設" "$S"
assert_grep "the skill has the type → label table" "| feature | \`feature\`、\`enhancement\` |" "$S"
assert_grep "…and says the list is closed" "只有這五列" "$S"
# one definition of the existence check: label_exists() calls the helper
FN="$(awk '/^label_exists\(\) \{/{f=1} f{print} f&&/^\}/{exit}' "$SKILL")"
assert_eq "label_exists() is defined once in the skill" "1" "$(grep -c '^label_exists() {' "$SKILL")"
assert_grep "label_exists() asks issue-labels.py" 'scripts/issue-labels.py" exists --repo "$GITHUB_REPO"' "$FN"
refute_grep "…and holds no second copy of the lookup" 'gh api "repos/' "$FN"

print_summary "issue-labels (#439)"
