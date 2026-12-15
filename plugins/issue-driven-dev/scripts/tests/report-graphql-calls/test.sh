#!/usr/bin/env bash
# Test: idd-report's three Discussions GraphQL calls send what they declare (#360).
#
# WHY THIS EXISTS
#
# All three calls failed when run as written, and nothing showed it because the
# snippets had never been executed:
#
#   - search: the GraphQL document went in as `-f query='…'` and the search
#     string as a second `-f query="repo:… title"`. Same field name, so the
#     search string replaced the document and GitHub was asked to parse
#     `repo:owner/name Q3 report` as GraphQL.
#   - create / update: the mutations declared $repoId/$catId/$title/$body and
#     $id/$body, and the call passed none of them.
#
# So, as in blocked-by-mutation (#353), the checks RUN the snippets out of
# SKILL.md against a stub `gh` that records exactly what it was given, and each
# check has a positive control: the old snippet must fail it.
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-report/SKILL.md"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/report-graphql-XXXXXX") || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT
trap 'exit 130' HUP INT TERM

# ── Harness ──────────────────────────────────────────────────────────────────

snippet() {   # $1 = marker name, $2 = SKILL.md → the lines between its markers
  awk -v a="# >>> $1" -v b="# <<< $1" '$0 == b { f = 0 } f; $0 == a { f = 1 }' "$2"
}

# A snippet is run only if it is what this suite expects to run: one
# `gh api graphql` call, short, nothing else. A missing end marker would
# otherwise hand the rest of the skill's prose to bash.
safe() {      # $1 = snippet file
  [ -s "$1" ] || return 1
  [ "$(wc -l < "$1")" -le 30 ] || return 1
  [ "$(grep -c '^gh api graphql -f query=' "$1")" = 1 ] || return 1
  [ "$(sed -n 1p "$1" | cut -c1-25)" = "gh api graphql -f query='" ] || return 1
  ! grep -qE '(^|[;&|(`] *)(rm|git|curl|wget|eval|sudo|sh|bash|zsh|python3?|source|\.)[[:space:]]' "$1"
}

mkdir -p "$TMP/bin" "$TMP/run"
cat > "$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
# Record every argument byte-for-byte, one file per argument.
mkdir -p "$GH_CALLS"
n=$(find "$GH_CALLS" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')
d="$GH_CALLS/call-$((n + 1))"; mkdir -p "$d"
i=0
for a in "$@"; do i=$((i + 1)); printf '%s' "$a" > "$d/arg-$(printf '%03d' "$i")"; done
echo '{"data":{}}'
STUB
chmod +x "$TMP/bin/gh"

TITLE='Q3 進度報告'
BODY=$(printf '%s\n' '@lead 請查閱' '' '## 總覽' 'cost $HOME `id` "quoted" 100%' 'true')
printf '%s' "$BODY" > "$TMP/body.expected"
printf 'read from a file' > "$TMP/run/lead 請查閱"    # what `-F body=@lead 請查閱` would send instead

run() {       # $1 = snippet file → $TMP/calls/call-N/arg-NNN, $TMP/rc
  rm -rf "$TMP/calls"
  (
    cd "$TMP/run" || exit 99
    export PATH="$TMP/bin:$PATH" GH_CALLS="$TMP/calls"
    GITHUB_REPO=owner/repo GITHUB_OWNER=owner REPO_NAME=repo
    REPORT_TITLE="$TITLE" REPORT_BODY="$BODY"
    REPO_ID=R_repo1 CATEGORY_ID=DIC_cat1 DISCUSSION_ID=D_disc1
    . "$1"
  ) > "$TMP/out" 2> "$TMP/err"
  echo $? > "$TMP/rc"
}

# The value gh was given for field $2 of the only call, into $TMP/field.
# Exit 1 unless that field was passed exactly once. $3 = required flag (-f).
field() {     # $1 = call dir, $2 = key, [$3 = flag]
  local d="$1" key="$2" want="${3:-}" prev="" f hits=0 a
  : > "$TMP/field"
  for f in "$d"/arg-*; do
    a=$(cat "$f"; printf x); a=${a%x}
    case "$prev" in
      -f|-F|--raw-field|--field)
        case "$a" in
          "$key="*)
            hits=$((hits + 1))
            if [ -n "$want" ] && [ "$prev" != "$want" ]; then return 1; fi
            printf '%s' "${a#"$key="}" > "$TMP/field" ;;
        esac ;;
    esac
    prev="$a"
  done
  [ "$hits" = 1 ]
}

# One call, to `api graphql`; the `query` field is passed once and is a GraphQL
# document of kind $2; every variable that document declares is bound by a -f
# of the same name; and the fields listed after $2 carry the expected values.
check_call() {   # $1 = snippet file, $2 = query|mutation, then key=expected-file …
  local snip="$1" kind="$2" d v pair key exp; shift 2
  safe "$snip" || return 1
  run "$snip"
  [ "$(cat "$TMP/rc")" = 0 ] || return 1
  [ "$(find "$TMP/calls" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')" = 1 ] || return 1
  d="$TMP/calls/call-1"
  [ "$(cat "$d/arg-001")" = api ] && [ "$(cat "$d/arg-002")" = graphql ] || return 1
  field "$d" query -f || return 1
  cp "$TMP/field" "$TMP/doc"
  grep -qE "^[[:space:]]*$kind[[:space:]]*\(" "$TMP/doc" || return 1
  # declarations are `$name: Type`; a use is `field: $name` — no colon after it
  for v in $(grep -oE '\$[A-Za-z_][A-Za-z0-9_]*:' "$TMP/doc" | tr -d '$:' | sort -u); do
    field "$d" "$v" -f || return 1
    [ -s "$TMP/field" ] || return 1
  done
  for pair in "$@"; do
    key=${pair%%=*}; exp=${pair#*=}
    field "$d" "$key" -f || return 1
    cmp -s "$TMP/field" "$exp" || return 1
  done
}

printf '%s' "repo:owner/repo $TITLE" > "$TMP/q.expected"
printf '%s' "$TITLE"   > "$TMP/title.expected"
printf '%s' R_repo1    > "$TMP/repo.expected"
printf '%s' DIC_cat1   > "$TMP/cat.expected"
printf '%s' D_disc1    > "$TMP/disc.expected"

# ── A. The snippets in SKILL.md ──────────────────────────────────────────────
echo "A. the calls in idd-report/SKILL.md"
for name in report-search report-create report-update; do
  snippet "$name" "$SKILL" > "$TMP/$name.sh"
  require "$name: the marked snippet is one gh api graphql call" safe "$TMP/$name.sh"
done
require "search: one query document, \$q bound to the search string" \
  check_call "$TMP/report-search.sh" query "q=$TMP/q.expected"
require "create: every declared variable is bound; title and body arrive unchanged" \
  check_call "$TMP/report-create.sh" mutation "repoId=$TMP/repo.expected" "catId=$TMP/cat.expected" "title=$TMP/title.expected" "body=$TMP/body.expected"
require "update: every declared variable is bound; body arrives unchanged" \
  check_call "$TMP/report-update.sh" mutation "id=$TMP/disc.expected" "body=$TMP/body.expected"
refute "no call passes a second -f query=\"…\"" grep -nE -- '-[fF] query="' "$SKILL"
STEP7=$(awk '/^### Step 7/{f=1} /^### Step 8/{f=0} f' "$SKILL" | tr -s ' \n' ' ')
assert_grep "the category query also asks for the repository id (create needs it)" \
  'repository(owner: $owner, name: $name) { id discussionCategories' "$STEP7"

# ── B. Positive controls: the old snippets fail the same checks ──────────────
echo "B. the old snippets do not pass"
cat > "$TMP/old-search.sh" <<'OLD'
gh api graphql -f query='
query($query: String!) {
  search(query: $query, type: DISCUSSION, first: 5) {
    nodes { ... on Discussion { id number title url updatedAt } }
  }
}' -f query="repo:$GITHUB_REPO $REPORT_TITLE"
OLD
cat > "$TMP/old-create.sh" <<'OLD'
gh api graphql -f query='
mutation($repoId: ID!, $catId: ID!, $title: String!, $body: String!) {
  createDiscussion(input: { repositoryId: $repoId, categoryId: $catId, title: $title, body: $body }) {
    discussion { url }
  }
}'
OLD
cat > "$TMP/old-update.sh" <<'OLD'
gh api graphql -f query='
mutation($id: ID!, $body: String!) {
  updateDiscussion(input: { discussionId: $id, body: $body }) { discussion { url } }
}'
OLD
sed 's/-f body=/-F body=/' "$TMP/report-create.sh" > "$TMP/typed-create.sh"
sed 's/ -f id="\$DISCUSSION_ID"//' "$TMP/report-update.sh" > "$TMP/unbound-update.sh"
for f in old-search old-create old-update typed-create unbound-update; do
  require "control $f is a snippet the guard would run" safe "$TMP/$f.sh"
done
refute "old search (query passed twice) fails"            check_call "$TMP/old-search.sh" query "q=$TMP/q.expected"
refute "old create (no variables passed) fails"           check_call "$TMP/old-create.sh" mutation
refute "old update (no variables passed) fails"           check_call "$TMP/old-update.sh" mutation
refute "create with -F body= (typed field) fails"         check_call "$TMP/typed-create.sh" mutation "body=$TMP/body.expected"
refute "update with one declared variable unbound fails"  check_call "$TMP/unbound-update.sh" mutation
assert_eq "the -F control differs from the skill's snippet in one line" "2" \
  "$(diff "$TMP/report-create.sh" "$TMP/typed-create.sh" | grep -c '^[<>]')"
assert_output_grep "the unbound control still declares \$id" 'mutation($id: ID!' "$TMP/unbound-update.sh"
refute_output_grep "… and no longer passes it" '-f id=' "$TMP/unbound-update.sh"

# ── C. The guard refuses what it should not run ──────────────────────────────
echo "C. the shape guard"
printf '%s\n' "gh api graphql -f query='x'" 'rm -rf "$HOME/x"' > "$TMP/bad1.sh"
{ printf '%s\n' "gh api graphql -f query='x'"; seq 1 40; } > "$TMP/bad2.sh"
printf '%s\n' "- **找到** → 問使用者" > "$TMP/bad3.sh"
: > "$TMP/bad4.sh"
refute "a snippet with another command is not run" safe "$TMP/bad1.sh"
refute "a snippet that runs on past its marker is not run" safe "$TMP/bad2.sh"
refute "prose is not run" safe "$TMP/bad3.sh"
refute "an empty extraction is not run" safe "$TMP/bad4.sh"

print_summary
