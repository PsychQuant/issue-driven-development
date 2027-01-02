#!/usr/bin/env bash
# pr-takeover — /idd-all goes on with an open pull request that a person named (#996).
#
#   look      scripts/pr-takeover.py: what the numbers of the call mean, which pull requests may be taken over, and why not
#   branch    close-stage.py own-branch, and the scripts that push or merge on the branch of a run
#   stage     the close stage: what init records, and what still stops the merge of a pull request that was taken over
#   run       idd-all's own bash blocks, one after another in a real repository with a bare origin
#
# gh is fake-gh.py here (and ../close-stage/fake-gh.py for the close stage); git is real. No network. Each part below is a
# function, and runs in a shell of its own with its own folder and its own GitHub, four at a time.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"; git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL="t@""example.test" GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL="t@""example.test"
export PYTHONDONTWRITEBYTECODE=1 IDD_CLOSE_STAGE_TEST=1 IDD_SLEEP=0
export IDD_CLAUDE_JSON=/nonexistent
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED IDD_GH IDD_GH_BIN IDD_GIT GH_TOKEN IDD_ALL_UNATTENDED
mkdir -p "$W/bin"; printf '#!/usr/bin/env bash\nexec python3 "%s/fake-gh.py" "$@"\n' "$HERE" > "$W/bin/gh"; chmod +x "$W/bin/gh"
export PATH="$W/bin:$PATH"
TO="$PLUGIN/scripts/pr-takeover.py"; CS="$PLUGIN/scripts/close-stage.py"; RQ="$PLUGIN/scripts/rest-queue.py"; SKILL="$PLUGIN/skills/idd-all/SKILL.md"
field() { python3 -I -c 'import json,sys
try: d = json.loads(sys.stdin.read() or "{}")
except ValueError: d = {}
print(d.get(sys.argv[1], "<missing>"))' "$1"; }
cloud() { CLAUDE_CODE_REMOTE=true "$@"; }

# ── a repository, its issue 7 and its pull request 34 ───────────────────────
new() { # name branch [subject of its commit] → C (a clone on main), O (its bare origin); the branch is on origin only
  C="$W/$1/clone"; O="$W/$1/o/r.git"; B="$2"; mkdir -p "$W/$1/o" "$CLOUD_GH"; : > "$CLOUD_GH/calls.log"; rm -f "$CLOUD_GH/fail" "$IDD_CLOUD_HOLD"
  git_fixture_init "$O" --bare -b main; git_fixture_init "$C" -b main; cd "$C" || exit 1
  git remote add origin "$O"; printf 'one\ntwo\nthree\n' > f.txt; git add f.txt; git commit -q -m base; git push -q origin main 2>/dev/null
  printf '.claude/\n' >> .git/info/exclude; mkdir -p .claude/.idd; printf '{"ci":{"command":"true"}}\n' > .claude/.idd/local.json
  git checkout -q -b "$B"; echo work > w.txt; git add w.txt; git commit -q -m "${3:-feat: export (#7)}"
  git push -q origin "$B" 2>/dev/null; git checkout -q main; git branch -q -D "$B"; github
}
github() { # GitHub as it is for the branches on origin now: everything by this account, nobody else there
  TIP=$(git -C "$O" rev-parse "refs/heads/$B")
  python3 -I - "$CLOUD_GH/state.json" "$B" "$TIP" $(git -C "$O" rev-list "main..$B") <<'PY'
import json, sys
path, branch, tip, shas = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
me, repo = {"login": "me", "type": "User"}, {"id": 1, "full_name": "o/r"}
diag = "## Diagnosis\n\n### Type\nbug\n\n### Complexity\n\nSimple\n"
comment = lambda i, body, who=me: {"id": i, "node_id": f"IC_{i}", "html_url": f"https://github.com/o/r/issues/7#issuecomment-{i}", "user": who,
                                   "author_association": "OWNER", "minimized": None, "created_at": "2026-01-02T00:00:00Z",
                                   "updated_at": "2026-01-02T00:00:00Z", "body": body, "body_html": ""}
issue = lambda n, **k: dict({"number": n, "title": f"issue {n}", "state": "open", "body": "text", "labels": [], "assignees": [], "user": me,
                             "html_url": f"https://github.com/o/r/issues/{n}", "repository_url": "https://api.github.com/repos/o/r",
                             "author_association": "OWNER", "created_at": "2026-01-01T00:00:00Z", "milestone": None}, **k)
pr = {"number": 34, "title": "feat: export (#7)", "body": "Refs #7\n\nWhat it does.", "state": "open", "draft": False, "mergeable": True,
      "html_url": "https://github.com/o/r/pull/34", "user": me, "created_at": "2026-02-01T00:00:00Z", "updated_at": "2026-02-01T00:00:00Z",
      "merged_at": None, "head": {"ref": branch, "sha": tip, "repo": repo}, "base": {"ref": "main", "sha": "", "repo": repo},
      "requested_reviewers": [], "requested_teams": [], "labels": [], "assignees": []}
json.dump({"repo": {"id": 1, "full_name": "o/r", "name": "r", "owner": {"login": "o"}, "default_branch": "main", "fork": False, "private": True,
                    "html_url": "https://github.com/o/r", "permissions": {"admin": True, "push": True, "pull": True}},
           "issues": {"7": issue(7), "8": issue(8), "34": issue(34, pull_request={"url": "x"}), "35": issue(35, pull_request={"url": "x"})},
           "comments": {"7": [comment(1, diag), comment(2, "## Implementation Complete\n\n### Checklist\n- [x] done\n")], "34": []},
           "pulls": [pr], "commits": {"34": [{"sha": s, "author": me, "committer": me} for s in shas]}, "reviews": {}, "events": {}, "people": {}},
          open(path, "w"))
PY
}
tweak() { # python statements over d (state.json) and p (pull request 34)
  python3 -I - "$CLOUD_GH/state.json" "$1" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); p = d["pulls"][0]
other = {"login": "someone", "type": "User"}; bot = {"login": "helper[bot]", "type": "Bot"}
exec(sys.argv[2])
json.dump(d, open(sys.argv[1], "w"))
PY
}
st() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$CLOUD_GH/state.json" "$1"; }
push_other() { # subject [file] → a commit of someone's clone on the branch of the pull request; GitHub knows it
  rm -rf "$W/other"; git clone -q "$O" "$W/other" 2>/dev/null; git -C "$W/other" checkout -q "$B" 2>/dev/null
  echo more >> "$W/other/${2:-w2.txt}"; git -C "$W/other" add .; git -C "$W/other" commit -q -m "$1"; git -C "$W/other" push -q origin "$B" 2>/dev/null
}
look() { OUT=$(python3 "$TO" --repo o/r --cwd "$C" -- "$@" 2> "$W/err"); RC=$?; }
says() { printf '%s' "$OUT" | field "$1"; }

# ── look: what the numbers of the call mean ─────────────────────────────────
spellings() {
# spectra-scenario: idd-all-pr-takeover / the spellings of the call / 34 is a pull request and 7 is an issue
new spell batch/x
while IFS='|' read -r words want exit text; do
  # shellcheck disable=SC2086
  look $words; assert_eq "/idd-all $words → $want" "$want $exit" "$(says status) $RC"
  [ -z "$text" ] || assert_grep "… which says why, or what to do" "$text" "$(says why) $(says next)"
  # shellcheck disable=SC2086
  case "$words" in *in-chain*|rest*) ;; *) assert_eq "… and the reading of the arguments before it is as it was" other "$(python3 "$RQ" args -- $words | field mode)" ;; esac
done <<'ROWS'
--pr 34|take|0|
--pr #34|take|0|
#34|take|0|
#34 --pr|take|0|
34 --review --keep-branch --stop early --cwd 35|take|0|
https://github.com/o/r/pull/34|take|0|
https://github.com/O/R/pull/34/files|take|0|
#7|issue|0|
7|issue|0|
#7 --pr|issue|0|
--pr #7|issue|0|
--pr 7|issue|0|
#7 --no-pr|issue|0|
#7 #8|issue|0|
#7 --pr 34|refuse|1|give only the number of the pull request
#34 #7|refuse|1|give only the number of the pull request
#34 #35|refuse|1|give only the number of the pull request
#34 --no-pr|refuse|1|--no-pr
#34 --in-chain|refuse|1|--in-chain
rest #34|refuse|1|give only the number of the pull request
https://github.com/o/other/pull/34|refuse|1|o/other
ROWS
look "--pr" 34; assert_eq "what is printed for a pull request that can be taken over" "34 7 batch/x $TIP False False" \
  "$(says pr) $(says issue) $(says branch) $(says head) $(says draft) $(says conflict)"
assert_eq "… on one line" 1 "$(printf '%s\n' "$OUT" | grep -c .)"
assert_eq "… and nothing of the clone moved but what it knows of origin" "main||$TIP" \
  "$(git branch --show-current)|$(git status --porcelain)|$(git rev-parse refs/remotes/origin/batch/x)"
python3 "$TO" --repo o/r --cwd "$C" > /dev/null 2>&1; assert_exit "without the arguments of the call: usage" 2 $?
}

# ── look: what may be taken over ────────────────────────────────────────────
taken() {
# spectra-scenario: idd-all-pr-takeover / what a named pull request may be / branches, accounts and text
i=0
for name in idd/7-export idd/7 batch/x claude/session-abc release_1.2; do i=$((i + 1)); new "name$i" "$name"; look 34; assert_eq "from the branch $name" "take $name" "$(says status) $(says branch)"; done
new ok batch/x
while IFS='|' read -r name change; do
  github; tweak "$change"; look 34; assert_eq "$name" "take 7" "$(says status) $(says issue)"
done <<'ROWS'
commits of a cloud session|[c.update(author={"login": "claude"}, committer={"login": "claude"}) for c in d["commits"]["34"]]
a commit made on the web site|d["commits"]["34"][0]["committer"] = {"login": "web-flow"}
a text that leaves the merge to a person|p["body"] = "Refs #7\n\nVerify gate clean. This run carries --review: ready to merge."
a comment and a review of a bot|d["comments"]["34"] = [{"user": bot, "body": "x"}]; d["reviews"]["34"] = [{"user": bot, "state": "COMMENTED"}]
assigned to this account|p["assignees"] = [{"login": "me"}]
the issue is mentioned next to another one that is no declaration|p["body"] = "Refs #7\n\nAs in #8."
ROWS
github; tweak 'p["draft"] = True'; look 34; assert_eq "a draft is taken over, and it says so" "take True" "$(says status) $(says draft)"
github; tweak 'p["mergeable"] = False'; look 34; assert_eq "one that conflicts is taken over, and it says so" "take True" "$(says status) $(says conflict)"
github; tweak 'p["mergeable"] = None'; look 34; assert_eq "… not known yet" "take None" "$(says status) $(says conflict)"
github; tweak 'd["comments"]["7"].append(dict(d["comments"]["7"][0], id=3, user=other, body="please wait", created_at="2026-03-01T00:00:00Z", html_url="https://github.com/o/r/issues/7#issuecomment-3"))'
look 34; assert_eq "a comment of another person on the issue, later than the pull request: taken over" take "$(says status)"
assert_grep "… and the comment is named, to be read before the work goes on" "issuecomment-3" "$(says notes)"
github; tweak 'd["comments"]["7"] = d["comments"]["7"][:1]'; look 34; assert_eq "an issue without an Implementation Complete: taken over" take "$(says status)"
assert_grep "… and it says that /idd-close will ask for it" "Implementation Complete" "$(says notes)"

}

# ── look: what is refused ───────────────────────────────────────────────────
refused() {
# spectra-scenario: idd-all-pr-takeover / what is refused / one reason each
new no batch/x
while IFS='|' read -r name change why; do
  github; tweak "$change"; look 34; assert_eq "$name: refused" "refuse 1" "$(says status) $RC"
  assert_grep "… with the reason" "$why" "$(says why)"; refute_grep_re "… and what a person can do" '^(<missing>)?$' "$(says next)"
done <<'ROWS'
closed|p["state"] = "closed"|is not open any more
from a fork|p["head"]["repo"] = {"id": 2, "full_name": "someone/r"}|of this repository
its repository is gone|p["head"]["repo"] = None|of this repository
it goes into another branch|p["base"]["ref"] = "batch/y"|goes into batch/y, not into main
opened by another account|p["user"] = other|was opened by someone
a review was asked for|p["requested_reviewers"] = [other]|waits for a review by someone
a review of a team was asked for|p["requested_teams"] = [{"slug": "core"}]|waits for a review by team core
assigned to another account|p["assignees"] = [other]|is assigned to someone
a label|p["labels"] = [{"name": "hold"}]|has a label (hold)
a title that says wait|p["title"] = "WIP: export (#7)"|its title says
it names no issue|p["body"] = "What it does. See #7."|names no issue
it names two issues|p["body"] = "Refs #7\nRefs #8"|names several issues (#7, #8)
its title names another issue|p["title"] = "feat: export (#8)"|#8
its issue is closed|d["issues"]["7"]["state"] = "closed"|#7 is closed
a commit by a third account|d["commits"]["34"][0]["author"] = {"login": "someone"}|by someone
a commit that a third account put there|d["commits"]["34"][0]["committer"] = {"login": "someone"}|by someone
a commit GitHub knows no account for|d["commits"]["34"][0]["author"] = None|does not say which account
a commit GitHub does not list|d["commits"]["34"] = []|does not say which account
a comment by another person|d["comments"]["34"] = [{"user": other, "body": "hm"}]|has a comment by someone
a comment by this account, such as a report of /idd-verify --pr|d["comments"]["34"] = [{"user": {"login": "me"}, "body": "## Verify"}]|has a comment by me
a review by another person|d["reviews"]["34"] = [{"user": other, "state": "APPROVED"}]|has a review by someone
a bot asks for changes|d["reviews"]["34"] = [{"user": bot, "state": "CHANGES_REQUESTED"}]|asks for changes
a close keyword in its text|p["body"] = "Refs #7\n\n" + "Clos" + "es #7"|a close keyword
its text mentions an account|p["body"] = "Refs #7\n\n@someone look"|mentions an account
a merge queue|d["queue"] = True|uses a merge queue
its head failed the CI gate before|d["comments"]["7"].append(dict(d["comments"]["7"][0], id=9, body="## Local CI: fail\n\n" + p["head"]["sha"]))|failed CI before
another open pull request of the issue|d["pulls"].append(dict(p, number=36, head=dict(p["head"], ref="idd/7-other", sha="1" * 40)))|there is other work on #7: PR #36
a merged pull request of the issue|d["pulls"].append(dict(p, number=30, state="closed", merged_at="2026-02-02T00:00:00Z", head=dict(p["head"], ref="old", sha="2" * 40)))|there is other work on #7: PR #30
ROWS
}

# ── look: what the branch itself says ───────────────────────────────────────
refused_branch() {
i=0
row() { # name subject of the commit, reason
  i=$((i + 1)); new "commit$i" "${4:-batch/x}" "$2"; look 34; assert_eq "$1: refused" "refuse 1" "$(says status) $RC"; assert_grep "… with the reason" "$3" "$(says why)"; }
row "a commit that names no issue" "feat: export" "do not name #7"
row "a commit that names another issue" "feat: export (#8)" "names #8"
row "a commit that names another issue as well" "feat: export (#7) (#8)" "names #8"
row "a commit with Refs for another issue" $'feat: export (#7)\n\nRefs #8' "names #8"
row "a commit with a close keyword" $'feat: export (#7)\n\n'"Fix"$'es #7' "a close keyword"
row "the branch of another issue" "feat: export (#7)" "idd/8-x is the branch of #8" idd/8-x
new pr batch/x "feat: export (#35)"; tweak 'p["body"] = "Refs #35"; p["title"] = "feat: export"'; look 34; assert_grep "what it declares is a pull request: refused" "#35 is a pull request" "$(says why)"
new ci batch/x; rm -rf "$W/other"; git clone -q "$O" "$W/other" 2>/dev/null; git -C "$W/other" checkout -q batch/x 2>/dev/null; mkdir -p "$W/other/.github/workflows"
echo 'on: push' > "$W/other/.github/workflows/w.yml"; git -C "$W/other" add .; git -C "$W/other" commit -q -m "ci (#7)"; git -C "$W/other" push -q origin batch/x 2>/dev/null; github
look 34; assert_eq "a change of a workflow: refused" "refuse 1" "$(says status) $RC"; assert_grep "… with the reason" "it edits CI" "$(says why)"
new other batch/x; git push -q origin main:refs/heads/idd/7-more 2>/dev/null; rm -rf "$W/o2"; git clone -q "$O" "$W/o2" 2>/dev/null; git -C "$W/o2" checkout -q idd/7-more 2>/dev/null
echo x > "$W/o2/x"; git -C "$W/o2" add x; git -C "$W/o2" commit -q -m "more (#7)"; git -C "$W/o2" push -q origin idd/7-more 2>/dev/null
look 34; assert_grep "a branch of the issue with other commits: refused" "there is other work on #7: branch idd/7-more" "$(says why)"
new ahead batch/x; git fetch -q; git checkout -q -b batch/x origin/batch/x; echo mine >> w.txt; git commit -q -am "mine (#7)"; git checkout -q main
look 34; assert_grep "the local branch of that name has a commit the pull request lacks: refused" "1 commit(s) that the pull request does not have" "$(says why)"
assert_grep "… and says how to put it there" "git push origin batch/x" "$(says next)"
new same batch/x; git fetch -q; git checkout -q -b batch/x origin/batch/x; git checkout -q main; look 34; assert_eq "… one that has none: taken over" take "$(says status)"
new moved batch/x; push_other "late (#7)"; look 34; assert_eq "the branch moved while it was looked at: refused" "refuse 1" "$(says status) $RC"
assert_grep "… with the reason" "moved" "$(says why)"
new gone batch/x; git -C "$O" update-ref -d refs/heads/batch/x; look 34; assert_eq "the branch is not on origin: not taken over" 1 "$RC"; refute_grep "… " '"take"' "$OUT"
new wrong batch/x; git remote set-url origin "$W/wrong/o/else.git"; look 34; assert_eq "origin is another repository: not taken over" 1 "$RC"; refute_grep "… " '"take"' "$OUT"

}

# ── look: what cannot be read ───────────────────────────────────────────────
unread() {
# spectra-scenario: idd-all-pr-takeover / a read that fails / each of them
new unread batch/x
for path in repos/o/r/issues/34 repos/o/r repos/o/r/pulls/34 repos/o/r/issues/7 graphql repos/o/r/pulls/34/commits repos/o/r/issues/7/comments repos/o/r/pulls; do
  echo "$path" > "$CLOUD_GH/fail"; look 34; rm -f "$CLOUD_GH/fail"
  assert_eq "$path cannot be read: unread, not taken over and not refused" "unread 1" "$(says status) $RC"; refute_grep_re "… with what failed" '^(<missing>)?$' "$(says why)"
done
git remote set-url origin "$W/none/o/r.git"; look 34; assert_eq "origin does not answer: unread" "unread 1" "$(says status) $RC"

}

# ── look: in a cloud session, over REST ─────────────────────────────────────
in_cloud() {
# spectra-scenario: idd-all-pr-takeover / a cloud session looks over REST / what it reads, and what it cannot
new cl claude/x; OUT=$(cloud python3 "$TO" --repo o/r --cwd "$C" -- 34 2> "$W/err"); RC=$?
assert_eq "taken over" "take 0" "$(says status) $RC"; assert_eq "… and nothing that GitHub refuses there was asked" "" "$(grep '^REJECT' "$CLOUD_GH/calls.log")"
assert_grep "… and it says what it could not look at" "who edited the text" "$(says notes)"
while IFS='|' read -r name change why; do
  github; tweak "$change"; OUT=$(cloud python3 "$TO" --repo o/r --cwd "$C" -- 34 2> /dev/null); RC=$?
  assert_eq "$name: refused" "refuse 1" "$(says status) $RC"; assert_grep "… with the reason" "$why" "$(says why)"
done <<'ROWS'
a comment by another person|d["comments"]["34"] = [{"user": other, "body": "hm"}]|has a comment by someone
a review by this account|d["reviews"]["34"] = [{"user": {"login": "me", "type": "User"}, "state": "COMMENTED"}]|has a review by me
a bot asks for changes|d["reviews"]["34"] = [{"user": bot, "state": "CHANGES_REQUESTED"}]|asks for changes
another person gave it a new title|d["events"]["34"] = [{"event": "renamed", "actor": other}]|someone
ROWS
github; tweak 'd["comments"]["34"] = [{"user": bot, "body": "x"}]; d["reviews"]["34"] = [{"user": bot, "state": "COMMENTED"}]; d["events"]["34"] = [{"event": "renamed", "actor": {"login": "me", "type": "User"}}, {"event": "mentioned", "actor": other}]'
OUT=$(cloud python3 "$TO" --repo o/r --cwd "$C" -- 34 2> /dev/null); assert_eq "a bot, and what this account did: taken over" take "$(says status)"
for path in repos/o/r/issues/34/comments repos/o/r/pulls/34/reviews repos/o/r/issues/34/events; do
  echo "$path" > "$CLOUD_GH/fail"; OUT=$(cloud python3 "$TO" --repo o/r --cwd "$C" -- 34 2> /dev/null); rm -f "$CLOUD_GH/fail"
  assert_eq "$path cannot be read: unread" unread "$(says status)"
done
}

# ── the parts ───────────────────────────────────────────────────────────────
PARTS="spellings taken refused refused_branch unread in_cloud"
run_part() { # name → its output, and as the last line how many assertions passed and failed
  W="$W/$1"; mkdir -p "$W"; export CLOUD_GH="$W/gh" IDD_STOP_LOG="$W/stop.log" IDD_CLOUD_HOLD="$W/cloud-hold" IDD_TEST_ORIGIN_ROOT="$W"
  echo "pr-takeover: $1"; "$1"; echo "PART $PASS $FAIL"; }
k=0; for part in ${ONLY:-$PARTS}; do ( run_part "$part" ) > "$W/$part.out" 2>&1 < /dev/null & k=$((k + 1)); [ $((k % 4)) != 0 ] || wait; done; wait
for part in ${ONLY:-$PARTS}; do
  end=$(tail -1 "$W/$part.out"); sed '$d' "$W/$part.out"
  case "$end" in "PART "[0-9]*" "[0-9]*) end=${end#PART }; PASS=$((PASS + ${end% *})); FAIL=$((FAIL + ${end#* })); [ "${end#* }" = 0 ] || FAILURES+=("$part") ;;
    *) fail "the part $part ran to its end" "$end" ;; esac
done
print_summary "pr-takeover"
