#!/usr/bin/env bash
# close-routing-outcome — idd-close Step 4.5 decides the routing outcome from the
# pull request's `state` (#601). The block used to read `gh pr view --json merged`,
# a field gh does not have: gh failed, the error went to /dev/null, and every
# merged pull request was recorded as `abandoned`.
#
# The skill marks the block with `# >>> routing-outcome` and `# <<< routing-outcome`;
# this suite runs that text as written, under bash and zsh, the
# shell of Claude Code's Bash tool, against a stand-in `gh` that refuses unknown
# --json fields the way gh does, and a stand-in `idd-route` that records its call.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-close/SKILL.md"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
WORK=$(git_fixture_mktemp) || exit 1
BLOCK="$WORK/block.sh"

echo "close-routing-outcome: idd-close Step 4.5"

assert_eq "one '# >>> routing-outcome' line in the skill" 1 "$(grep -c '^# >>> routing-outcome$' "$SKILL")"
assert_eq "one '# <<< routing-outcome' line in the skill" 1 "$(grep -c '^# <<< routing-outcome$' "$SKILL")"
awk '/^# <<< routing-outcome$/{f=0} f{print} /^# >>> routing-outcome$/{f=1}' "$SKILL" > "$BLOCK"
require "the block is not empty" test -s "$BLOCK"
refute  "the block does not ask gh for a 'merged' field" grep -qE -- '--json[ =]+merged( |$)' "$BLOCK"

# --- stand-ins ----------------------------------------------------------------
STUB="$WORK/bin"; mkdir -p "$STUB"
cat > "$STUB/gh" <<'GH'
#!/usr/bin/env bash
# gh pr view N --repo R --json FIELDS -q EXPR. The field list is the part of
# `gh pr view --json` this block may use; anything else fails as gh does. The
# block prints what -q selects, so an expression that does not select the one
# field asked for fails too (review of PR #685).
printf '%s\n' "$*" >> "$GH_LOG"
if [ "$1" = api ]; then
  # issue-prs.py (#813): the issue's creation time, and the merged pull requests of origin's repository
  case "$2" in
    repos/owner/repo/issues/*/comments*) [ -n "${GH_IC:-}" ] && { cat "$GH_IC"; exit 0; } ;;
    repos/owner/repo/issues/*) printf '{"created_at":"2026-01-01T00:00:00Z"}\n'; exit 0 ;;
    repos/*/pulls\?*) [ -n "${GH_ORIGIN_LIST:-}" ] && { printf '%s' "$GH_ORIGIN_LIST"; exit 0; } ;;
  esac
  echo "gh: HTTP 404" >&2; exit 1
fi
if [ "$1 $2" = "pr list" ]; then
  # the block's own lookup of the merged pull requests (review of PR #809): $EW_JSON of Step 1.5 does not survive
  # into a later Bash call. As gh does: --repo is required here, and the list is cut at --limit (30 without it).
  case " $* " in *" --repo owner/repo "*) ;; *) echo "pr list without --repo owner/repo" >&2; exit 1 ;; esac
  case " $* " in *" --state merged "*) ;; *) echo "pr list without --state merged" >&2; exit 1 ;; esac
  [ "${GH_LIST_FAIL:-0}" = 1 ] && { echo "gh: HTTP 502" >&2; exit 1; }
  lim=30; prev=""; for a in "$@"; do [ "$prev" = "--limit" ] && lim="$a"; prev="$a"; done
  printf '%s' "${GH_PR_LIST:-[]}" | jq -c --argjson n "$lim" '.[:$n]'
  exit 0
fi
[ "$1 $2" = "pr view" ] || { echo "unknown gh call: $*" >&2; exit 1; }
fields=""; expr=""; repo=""; prev=""
for a in "$@"; do
  [ "$prev" = "--json" ] && fields="$a"
  [ "$prev" = "-q" ] && expr="$a"
  [ "$prev" = "--repo" ] && repo="$a"
  prev="$a"
done
case "$fields" in
  state|mergedAt|mergeCommit|number|url) ;;
  *) echo "Unknown JSON field: \"$fields\"" >&2; exit 1 ;;
esac
[ "$expr" = ".$fields" ] || { echo "the expression '$expr' does not select '$fields'" >&2; exit 1; }
[ -n "$repo" ] || { echo "no --repo: gh would read the repository of the current directory" >&2; exit 1; }
case "${GH_PR_STATE:-}" in
  fail) echo "gh: could not resolve to a PullRequest" >&2; exit 1 ;;
  *) printf '%s\n' "$GH_PR_STATE" ;;
esac
GH
cat > "$STUB/idd-route" <<'ROUTE'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$ROUTE_LOG"
ROUTE
chmod +x "$STUB/gh" "$STUB/idd-route"

# A clone whose origin has, on its default branch, one commit that names #42, one that names #420 only,
# one that names owner/repo#43 (the form a separate code repository uses), one that names Owner/Repo#47 and one that
# names other/repo#44.
O="$WORK/origin.git"; C="$WORK/clone"
git_fixture_init "$O" --bare -b main
git_fixture_init "$C" -b main
git -C "$C" remote add origin "$O"
echo base > "$C/base.txt"; git -C "$C" add -A; git -C "$C" commit -q -m base
for m in "feat: one (#42)" "feat: other (#420)" "fix: three, see owner/repo#43" "fix: four, see other/repo#44" "fix: seven (Owner/Repo#47)"; do
  echo "$m" >> "$C/base.txt"; git -C "$C" commit -q -a -m "$m"
done
git -C "$C" push -q origin main
# a commit that names #45 and was never pushed
echo local >> "$C/base.txt"; git -C "$C" commit -q -a -m "feat: local only (#45)"
NOGIT="$WORK/not-a-repo"; mkdir -p "$NOGIT"
# A shallow clone of origin (depth 1) after one more commit that names #46; and a git whose `log` fails.
C3="$WORK/clone3"; git clone -q "$O" "$C3" 2>/dev/null
echo more >> "$C3/base.txt"; git -C "$C3" commit -q -a -m "feat: six (#46)"; git -C "$C3" push -q origin main
SHALLOW="$WORK/shallow"; git clone -q --depth 1 "file://$O" "$SHALLOW" 2>/dev/null
REAL_GIT=$(command -v git)
mkdir -p "$WORK/badgit"
cat > "$WORK/badgit/git" <<BADGIT
#!/usr/bin/env bash
for a in "\$@"; do [ "\$a" = log ] && { echo "fatal: bad object" >&2; exit 128; }; done
exec "$REAL_GIT" "\$@"
BADGIT
chmod +x "$WORK/badgit/git"

# A git that names another host when asked for origin's URL, and is the real git for everything else (#813).
mkdir -p "$WORK/otherhost"
cat > "$WORK/otherhost/git" <<OTHERHOST
#!/usr/bin/env bash
for a in "\$@"; do [ "\$a" = get-url ] && { echo "https://gitlab.example.test/code/r.git"; exit 0; }; done
exec "$REAL_GIT" "\$@"
OTHERHOST
chmod +x "$WORK/otherhost/git"

# run <shell> <pr-number> <gh state> [issue] [dir] — runs the block; ROUTE_LOG holds what idd-route was given.
# EW holds the JSON Step 1.5 left in $EW_JSON (empty: that step found nothing, or did not run).
run() {
  local f=""; [ "$1" = zsh ] && f=-f   # zsh -f: without it zsh reads ~/.zshenv, which can put the real gh before the stub
  : > "$WORK/gh.log"; : > "$WORK/route.log"
  ( cd "${5:-$C}" && PATH="$STUB:$PATH" GH_LOG="$WORK/gh.log" ROUTE_LOG="$WORK/route.log" GH_PR_STATE="$3" \
      GH_PR_LIST="${PR_LIST:-[]}" GH_LIST_FAIL="${LIST_FAIL:-0}" GH_ORIGIN_LIST="${ORIGIN_LIST:-}" GH_IC="${IC:-}" IDD_CLOSE_STAGE_TEST="${STAGE:-0}" \
      PR_NUMBER="$2" NUMBER="${4:-42}" GITHUB_REPO=owner/repo EW_JSON="${EW:-}" CLAUDE_PLUGIN_ROOT="$PLUGIN" \
      "$1" $f "$BLOCK" ) > "$WORK/out.txt" 2> "$WORK/err.txt"
}
outcome() { sed -n 's/.*--outcome \([a-z_]*\).*/\1/p' "$WORK/route.log"; }

python3 -I - "$WORK/ic.json" <<'PY'
import json, sys
body = ("<!-- idd:comment type=implementation-complete -->\n## Implementation Complete\n\n**Spec**: no behaviour change\n\n"
        "**Repository change**: none\n\n### Checklist\n- [x] the folders are gone\n")
json.dump([{"id": 1, "body": body, "author_association": "OWNER", "created_at": "2026-01-02T00:00:00Z"}], open(sys.argv[1], "w"))
PY
# zsh is required, as in the other suites that run skill blocks (tests.yml installs it).
SHELLS="bash zsh"
require "zsh is installed (the block is checked under bash and zsh)" command -v zsh
command -v zsh >/dev/null 2>&1 || SHELLS="bash"

for sh in $SHELLS; do
  # spec-example: idd-close-routing-outcome / where the outcome comes from
  run "$sh" 7 MERGED
  assert_eq   "$sh: a merged pull request is recorded as merged" merged "$(outcome)"
  assert_grep "$sh: ...for the issue and its repository" "--issue 42 --issue-repo owner/repo" "$(cat "$WORK/route.log")"
  assert_grep "$sh: ...and gh was asked for the state of that pull request" "pr view 7 --repo owner/repo --json state" "$(cat "$WORK/gh.log")"

  # spec-example: concurrent-session-tree-lock / whether the close step records
  # In the standalone clone idd-implement Step 0.4 made (#488) nothing is recorded: the mark is what tells it.
  printf '{"issue": 42, "root": "/somewhere/main"}' > "$C/.git/idd-clone-mark"
  run "$sh" 7 MERGED
  assert_eq   "$sh: in a standalone clone idd-route is not called" "" "$(cat "$WORK/route.log")"
  assert_grep "$sh: ...and one line says so" "routing outcome not recorded: this run is in a standalone clone" "$(cat "$WORK/err.txt")"
  assert_eq   "$sh: ...and gh is not asked anything" "" "$(cat "$WORK/gh.log")"
  rm -f "$C/.git/idd-clone-mark"
  run "$sh" 7 MERGED
  assert_eq   "$sh: without the mark the same clone records merged again" merged "$(outcome)"

  run "$sh" 7 CLOSED
  assert_eq   "$sh: a pull request closed without a merge is recorded as abandoned" abandoned "$(outcome)"
  run "$sh" 7 OPEN
  assert_eq   "$sh: an open pull request is recorded as abandoned" abandoned "$(outcome)"

  run "$sh" 7 fail
  assert_eq   "$sh: gh fails → no outcome is written" "" "$(cat "$WORK/route.log")"
  assert_grep "$sh: ...and one line says why" "routing outcome not recorded: the state of PR #7 could not be read" "$(cat "$WORK/err.txt")"
  run "$sh" 7 ""
  assert_eq   "$sh: gh prints nothing → no outcome is written" "" "$(cat "$WORK/route.log")"
  run "$sh" 7 "true"
  assert_eq   "$sh: gh prints a word that is not a state → no outcome is written" "" "$(cat "$WORK/route.log")"

  # No pull request number from the caller: the merged pull request that declares the issue, as Step 1.5 found it
  EW='{"issues":{"42":{"evidence":[{"kind":"E2","pr":5},{"kind":"E3","pr":9}]}}}' run "$sh" "" MERGED
  assert_eq   "$sh: no number from the caller, Step 1.5 found a merged PR that declares the issue → merged" merged "$(outcome)"
  assert_grep "$sh: ...and gh was asked for the state of that pull request" "pr view 9 --repo owner/repo --json state" "$(cat "$WORK/gh.log")"
  EW='{"issues":{"42":{"evidence":[{"kind":"E3","pr":12},{"kind":"E3","pr":9}]}}}' run "$sh" "" MERGED
  assert_grep "$sh: two merged PRs declare the issue → the one with the highest number is asked about" "pr view 12 --repo" "$(cat "$WORK/gh.log")"
  EW='{"issues":{"42":{"evidence":[{"kind":"E3","pr":9},{"kind":"E3","pr":12}]}}}' run "$sh" "" MERGED
  assert_grep "$sh: ...in either order" "pr view 12 --repo" "$(cat "$WORK/gh.log")"
  EW='{"issues":{"42":{"evidence":[{"kind":"E3","pr":"9; rm -rf x"}]}}}' run "$sh" "" MERGED
  refute_grep "$sh: a pull request number that is not a number is not handed to gh" "pr view" "$(cat "$WORK/gh.log")"

  # No pull request at all: the direct-commit path (#601). The commits on origin's default branch decide.
  run "$sh" "" MERGED
  assert_eq   "$sh: no pull request, a commit on origin's default branch names #42 → merged" merged "$(outcome)"
  refute_grep "$sh: ...and gh is not asked about the state of any pull request" "pr view" "$(cat "$WORK/gh.log")"
  run "$sh" "" MERGED 43
  assert_eq   "$sh: ...a commit names the issue as owner/repo#43 → merged" merged "$(outcome)"
  run "$sh" "" MERGED 47
  assert_eq   "$sh: ...in any letter case → merged" merged "$(outcome)"
  # no pattern for the commits (#993): an empty one would match every commit, so the history counts as not searched
  ( mkdir -p "$WORK/noref-$sh/scripts"; ln -s "$PLUGIN/scripts/"* "$WORK/noref-$sh/scripts/"; rm "$WORK/noref-$sh/scripts/issue-ref.py"
    PLUGIN="$WORK/noref-$sh"; run "$sh" "" MERGED 42 )
  assert_eq   "$sh: the pattern for the commits cannot be built → no outcome is written" "" "$(cat "$WORK/route.log")"
  assert_grep "$sh: ...and one line says why" "could not be searched whole" "$(cat "$WORK/err.txt")"
  run "$sh" "" MERGED 4
  assert_eq   "$sh: no pull request, no commit names #4 (#42 and #420 do not) → abandoned" abandoned "$(outcome)"
  # spec-example: idd-close-routing-outcome / work that is done and left no change
  # (origin of the fixture reads as OWNER/REPO under STAGE=1, so its pull requests can be asked for)
  IC="$WORK/ic.json" STAGE=1 ORIGIN_LIST='[]' run "$sh" "" MERGED 4
  assert_eq   "$sh: ...and the Implementation Complete says there was no change → nothing is written" "" "$(outcome)"
  assert_grep "$sh: ...and one line says why" "done without a change in the repository" "$(cat "$WORK/err.txt")"
  IC="$WORK/ic.json" STAGE=1 ORIGIN_LIST='[]' run "$sh" "" MERGED 42
  assert_eq   "$sh: the same line, but a commit names the issue → merged" merged "$(outcome)"
  run "$sh" "" MERGED 44
  assert_eq   "$sh: ...other/repo#44 is another repository's issue → abandoned" abandoned "$(outcome)"
  run "$sh" "" MERGED 45
  assert_eq   "$sh: ...a commit that was never pushed is not on origin's default branch → abandoned" abandoned "$(outcome)"
  run "$sh" "" MERGED 42 "$NOGIT"
  assert_eq   "$sh: no pull request, origin's default branch cannot be read → no outcome is written" "" "$(cat "$WORK/route.log")"
  assert_grep "$sh: ...and one line says why" "routing outcome not recorded: #42 has no pull request and the default branch of origin could not be read" "$(cat "$WORK/err.txt")"
  # (review of PR #809) Run on its own, the block has neither the caller's number nor Step 1.5's $EW_JSON: a shell
  # variable does not last into the next Bash call. It looks the merged pull request up itself.
  # spec-example: idd-close-routing-outcome / the block finds the pull request and the history itself
  PR_LIST='[{"number":9,"body":"Fix the thing.\n\nRefs #99"},{"number":5,"body":"the rest is recorded in #99"}]' run "$sh" "" MERGED 99
  assert_eq   "$sh: nothing handed over, a merged PR declares #99 → merged, not abandoned" merged "$(outcome)"
  assert_grep "$sh: ...gh was asked about that pull request" "pr view 9 --repo owner/repo --json state" "$(cat "$WORK/gh.log")"
  PR_LIST='[{"number":5,"body":"the rest is recorded in #99"},{"number":6,"body":"Refs other/repo#99"},{"number":7,"body":"Refs #990"}]' run "$sh" "" MERGED 99
  assert_eq   "$sh: merged PRs that only mention #99, or declare another issue → not this issue's PR; no commit names it → abandoned" abandoned "$(outcome)"
  refute_grep "$sh: ...and none of them is asked about" "pr view" "$(cat "$WORK/gh.log")"
  PR_LIST='[{"number":8,"body":"Example:\n```\nRefs #99\n```\n"}]' run "$sh" "" MERGED 99
  assert_eq   "$sh: a declaration inside a code fence is an example → not this issue's PR" abandoned "$(outcome)"
  PR_LIST="$(jq -cn '[range(0;34) | {number:(100+.), body:"see #99"}] + [{number:9, body:"closes #99"}]')" run "$sh" "" MERGED 99
  assert_grep "$sh: the declaring PR is the 35th result → still found" "pr view 9 --repo" "$(cat "$WORK/gh.log")"
  LIST_FAIL=1 run "$sh" "" MERGED 99
  assert_eq   "$sh: the lookup of merged PRs fails and no commit names #99 → no outcome is written (not abandoned)" "" "$(cat "$WORK/route.log")"
  assert_grep "$sh: ...and one line says why" "routing outcome not recorded: the merged pull requests of #99 could not be looked up" "$(cat "$WORK/err.txt")"
  LIST_FAIL=1 run "$sh" "" MERGED 42
  assert_eq   "$sh: the lookup fails but a commit on the default branch names #42 → merged" merged "$(outcome)"
  # A clone that does not hold the whole history cannot say that no commit names the issue.
  run "$sh" "" MERGED 42 "$SHALLOW"
  assert_eq   "$sh: a shallow clone, the commit that names #42 is below the cut → no outcome is written" "" "$(cat "$WORK/route.log")"
  assert_grep "$sh: ...and one line says why" "routing outcome not recorded: #42 has no pull request and the history of the default branch could not be searched whole" "$(cat "$WORK/err.txt")"
  run "$sh" "" MERGED 46 "$SHALLOW"
  assert_eq   "$sh: a shallow clone whose tip commit names #46 → merged (a commit that is seen is evidence)" merged "$(outcome)"
  # git log itself fails: printing no hash is not "no commit"
  ( PATH="$WORK/badgit:$PATH"; export PATH; run "$sh" "" MERGED 4 )
  assert_eq   "$sh: git log fails → no outcome is written" "" "$(cat "$WORK/route.log")"
  assert_grep "$sh: ...and one line says why" "could not be searched whole" "$(cat "$WORK/err.txt")"

  run "$sh" "" MERGED 4x
  assert_eq   "$sh: an issue reference that is not a number → no outcome is written" "" "$(cat "$WORK/route.log")"
done

# (#813) The issue lives in owner/repo and origin is another repository on github.com (in test mode a local path
# stands for one): a merged pull request there that declares owner/repo#N is the issue's pull request.
# spec-example: idd-close-routing-outcome / a merged pull request of origin's repository
origin_list() { # body → the list of merged pull requests of origin's repository, one entry
  printf '[{"number":8,"created_at":"2026-02-01T00:00:00Z","merged_at":"2026-02-02T00:00:00Z","body":"%s","html_url":"u","merge_commit_sha":null,"head":{"ref":"b","sha":"%040d"}}]' "$1" 8
}
for sh in $SHELLS; do
  # #99 is named by no commit of origin's default branch
  STAGE=1 ORIGIN_LIST="$(origin_list 'Refs owner/repo#99')" run "$sh" "" MERGED 99
  assert_eq   "$sh: origin's merged PR declares owner/repo#99 → merged" merged "$(outcome)"
  assert_grep "$sh: ...and one line says where it looked" "routing outcome: origin of this clone is " "$(cat "$WORK/err.txt")"
  STAGE=1 ORIGIN_LIST="$(origin_list 'see owner/repo#99')" run "$sh" "" MERGED 99
  assert_eq   "$sh: origin's merged PR only mentions it, no commit names it → abandoned" abandoned "$(outcome)"
  STAGE=1 ORIGIN_LIST="$(origin_list 'Refs #99')" run "$sh" "" MERGED 99
  assert_eq   "$sh: a bare #99 in origin's repository is its own number → abandoned" abandoned "$(outcome)"
  STAGE=1 run "$sh" "" MERGED 99
  assert_eq   "$sh: origin's pull requests cannot be read, no commit names it → no outcome is written" "" "$(cat "$WORK/route.log")"
  assert_grep "$sh: ...one line says they were not looked at" "routing outcome: the pull requests of origin (" "$(cat "$WORK/err.txt")"
  assert_grep "$sh: ...and one says why nothing is recorded" "routing outcome not recorded: the merged pull requests of #99 could not be looked up" "$(cat "$WORK/err.txt")"
  STAGE=1 run "$sh" "" MERGED 42
  assert_eq   "$sh: origin's pull requests cannot be read, a commit names the issue → merged, as a commit that is seen always is" merged "$(outcome)"
  run "$sh" "" MERGED 99
  assert_eq   "$sh: origin does not read as a repository → as before: abandoned" abandoned "$(outcome)"
  # origin on another host: its pull requests are not looked at, so "no pull request" is not known
  ( PATH="$WORK/otherhost:$PATH"; export PATH; run "$sh" "" MERGED 99 )
  assert_eq   "$sh: origin is on another host, no commit names the issue → no outcome is written" "" "$(cat "$WORK/route.log")"
  assert_grep "$sh: ...one line says its pull requests were not looked at" "routing outcome: the pull requests of origin (gitlab.example.test/code/r) were not looked at: it is not a repository on github.com" "$(cat "$WORK/err.txt")"
  ( PATH="$WORK/otherhost:$PATH"; export PATH; run "$sh" "" MERGED 42 )
  assert_eq   "$sh: origin is on another host, a commit names the issue → merged" merged "$(outcome)"
done

# idd-route not installed → the step does nothing and does not fail
if PATH="/usr/bin:/bin" command -v idd-route >/dev/null 2>&1; then
  echo "  (idd-route is installed in /usr/bin or /bin: the not-installed case is not run here)"
else
  : > "$WORK/gh.log"
  mkdir -p "$WORK/only-gh"; cp "$STUB/gh" "$WORK/only-gh/gh"
  ( cd "$C" && PATH="$WORK/only-gh:/usr/bin:/bin" GH_LOG="$WORK/gh.log" GH_PR_STATE=MERGED PR_NUMBER=7 NUMBER=42 GITHUB_REPO=owner/repo CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$BLOCK" ) >/dev/null 2>&1
  assert_exit "without idd-route the block exits 0" 0 $?
  assert_eq   "...and gh is not asked" "" "$(cat "$WORK/gh.log")"
fi

# the reference that shows the same step must not show the field gh does not have
REF="$HERE/../../../references/agent-routing.md"
refute "references/agent-routing.md does not ask gh for a 'merged' field" grep -qE -- '--json[ =]+merged( |$)' "$REF"
# ...and its example names the repository: without --repo gh reads the repository of the current directory (review of PR #685)
assert_eq "references/agent-routing.md: every 'gh pr view' call of the example has --repo" 0 "$(grep -F '$(gh pr view ' "$REF" | grep -cv -- '--repo ' || true)"
require "references/agent-routing.md has a 'gh pr view' call to check" grep -qF '$(gh pr view ' "$REF"
# ...and it no longer starts from "abandoned", which made a close without a pull request abandoned
refute "references/agent-routing.md does not start the outcome at abandoned" grep -qE '^  OUTCOME="abandoned"$' "$REF"

print_summary close-routing-outcome
