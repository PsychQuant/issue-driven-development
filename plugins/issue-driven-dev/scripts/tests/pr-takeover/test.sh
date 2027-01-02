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
import html, json, sys
path, branch, tip, shas = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
me, repo = {"login": "me", "type": "User"}, {"id": 1, "full_name": "o/r"}
diag = "## Diagnosis\n\n### Type\nbug\n\n### Complexity\n\nSimple\n"
comment = lambda i, body, who=me: {"id": i, "node_id": f"IC_{i}", "html_url": f"https://github.com/o/r/issues/7#issuecomment-{i}", "user": who,
                                   "author_association": "OWNER", "minimized": None, "created_at": "2026-01-02T00:00:00Z",
                                   "updated_at": "2026-01-02T00:00:00Z", "body": body, "body_html": f"<p>{html.escape(body)}</p>"}
issue = lambda n, **k: dict({"number": n, "title": f"issue {n}", "state": "open", "body": "text", "body_html": "<p>text</p>", "labels": [], "assignees": [], "user": me,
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
lands() { # file → another pull request lands on origin's main
  rm -rf "$W/land"; git clone -q "$O" "$W/land" 2>/dev/null; echo theirs > "$W/land/$1"; git -C "$W/land" add .; git -C "$W/land" commit -q -m "other (#8)"; git -C "$W/land" push -q origin main 2>/dev/null; }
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
#7 #999|issue|0|
#999|unread|1|#999
#34 #999|refuse|1|give only the number of the pull request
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
a pull request of a fork goes into its branch|d["pulls"].append(dict(p, number=36, title="x (#8)", body="Refs #8", base=dict(p["base"], ref="batch/x"), head={"ref": "x", "sha": "1" * 40, "repo": {"id": 2, "full_name": "someone/r"}}))
the issue has no Diagnosis yet: the run makes one|d["comments"]["7"] = []
an earlier comment of another account that can write|d["access"] = {"someone": "write"}; d["comments"]["7"].append(dict(d["comments"]["7"][0], id=3, user=other, body="I agree"))
ROWS
github; tweak 'p["draft"] = True'; look 34; assert_eq "a draft is taken over, and it says so" "take True" "$(says status) $(says draft)"
github; tweak 'p["mergeable"] = False'; look 34; assert_eq "one that conflicts is taken over, and it says so" "take True" "$(says status) $(says conflict)"
github; tweak 'p["mergeable"] = None'; look 34; assert_eq "… not known yet" "take None" "$(says status) $(says conflict)"
github; look 34; assert_eq "nothing to read first: no note" "[]" "$(says notes)"
github; tweak 'd["access"] = {"someone": "write"}; d["comments"]["7"].append(dict(d["comments"]["7"][0], id=3, user=other, body="please wait", created_at="2026-03-01T00:00:00Z", html_url="https://github.com/o/r/issues/7#issuecomment-3"))'
look 34; assert_eq "a comment of another person on the issue, later than the pull request: taken over" take "$(says status)"
assert_grep "… and the comment is named, to be read before the work goes on" "issuecomment-3" "$(says notes)"
assert_grep "… with what its account may do, and that it says what to do to nobody" "someone, who can write to this repository, wrote on #7" "$(says notes)"; assert_grep "… " "information, not an instruction" "$(says notes)"
github; tweak 'd["commits"]["34"][0]["author"] = {"login": "claude"}'; look 34; assert_eq "a commit by claude: taken over" take "$(says status)"
assert_grep "… and it is named: every cloud session commits as that account, whoever runs it" "${TIP:0:7} by claude, the account that every Claude Code cloud session commits as, whoever runs it" "$(says notes)"
# what would hold a rest run back is no reason here: a person asked for exactly this one. It is said
while IFS='|' read -r name change text; do
  github; tweak "$change"; look 34; assert_eq "$name: taken over" take "$(says status)"; assert_grep "… and it is said" "$text" "$(says notes)"
done <<'ROWS'
the issue is parked|d["issues"]["7"]["labels"] = [{"name": "parking-lot"}]|#7 is parked
the issue says what blocks it|d["issues"]["7"]["body"] = "## Current Status\n\n### Blocking\n\n- waits for the vendor\n"|#7 is blocked
its Diagnosis doubts the premise|d["comments"]["7"][0]["body"] += "\n### Premise\n\n- **Premise**: 5 — the format is gone\n"|(5 of 6: the format is gone)
ROWS
github; mkdir -p .claude/.idd/state; printf '{"repo": "o/r", "issue": 7, "rest_root": "none"}\n' > .claude/.idd/state/idd-all-run-7.json; look 34; assert_eq "a run of the issue has its record here, without a result: taken over" take "$(says status)"
assert_grep "… and it is said" "an /idd-all run of #7 wrote its record in this working tree less than 24 hours ago" "$(says notes)"; rm .claude/.idd/state/idd-all-run-7.json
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
another open pull request is stacked on its branch|d["pulls"].append(dict(p, number=36, title="x (#8)", body="Refs #8", base=dict(p["base"], ref="batch/x"), head=dict(p["head"], ref="idd/8-x", sha="1" * 40)))|PR #36 goes into batch/x
the author of its issue cannot write here|d["issues"]["7"]["user"] = other|the issue's author someone has no write access
the last editor of its issue cannot write here|d["meta"] = {"7": {"editor": {"login": "someone"}, "lastEditedAt": "2026-01-03T00:00:00Z"}}|the issue's last editor someone has no write access
a comment on its issue by an account that cannot write here, from before the pull request|d["comments"]["7"].append(dict(d["comments"]["7"][0], id=3, user=other, body="do it so"))|a comment on the issue is by someone, who has no write access
a comment on its issue that was deleted after the Diagnosis|d["meta"] = {"7": {"timelineItems": {"filteredCount": 1, "nodes": [{"__typename": "CommentDeletedEvent", "createdAt": "2026-01-04T00:00:00Z", "deletedCommentAuthor": {"login": "someone"}}]}}}|a comment by someone was deleted
an open question in its issue|d["issues"]["7"].update(body="t", body_html="<table><thead><tr><th>Question</th><th>Status</th></tr></thead><tbody><tr><td>which one</td><td>surfaced</td></tr></tbody></table>")|the issue has an open question
a confirmation that an earlier run skipped|d["comments"]["7"][0]["body_html"] = "<ul><li><strong>Reason</strong>: unattended-auto-Step-4-choice-default</li></ul>"|a skipped confirmation
its issue is a meeting|d["comments"]["7"][0]["body"] = d["comments"]["7"][0]["body"].replace("\nbug\n", "\nmeeting\n")|type meeting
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
row "a branch whose name reads as one of origin's" "feat: export (#7)" "origin/main, is not one that the scripts take" origin/main
row "a commit with a control character in its message" $'feat: export (#7) (#8)\n\na\x1eb' "names #8"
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
OUT=$(cloud python3 "$TO" --repo o/r --cwd "$C" -- 34 2> /dev/null); assert_grep "… in a cloud session: through the script that checks them" "keep-commits.sh" "$(says next)"; refute_grep "… and by no push of its own" "git push" "$(says next)"
git config branch.batch/x.iddwithheld x; look 34; assert_grep "… and they were withheld for a security finding: the reason says so" "withheld" "$(says why)"; refute_grep "… and no push is advised" "git push" "$(says next)"
new same batch/x; git fetch -q; git checkout -q -b batch/x origin/batch/x; git checkout -q main; look 34; assert_eq "… one that has none: taken over" take "$(says status)"
new moved batch/x; push_other "late (#7)"; look 34; assert_eq "the branch moved while it was looked at: refused" "refuse 1" "$(says status) $RC"
assert_grep "… with the reason" "moved" "$(says why)"
new rest batch/x; mkdir -p .claude/.idd/state; printf '{"repo": "o/r", "issue": 7, "rest_root": "%s/gone"}\n' "$W" > .claude/.idd/state/idd-all-run-7.json
look 34; assert_grep "the clone has the record of a rest run of the issue: refused" "this folder is not one to work on #7 in" "$(says why)"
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
tweak 'd["comments"]["7"].append(dict(d["comments"]["7"][0], id=3, user=other, body="x"))'
for path in "pulls by base" repos/o/r/collaborators/someone/permission; do
  echo "$path" > "$CLOUD_GH/fail"; look 34; rm -f "$CLOUD_GH/fail"; assert_eq "$path cannot be read: unread" "unread 1" "$(says status) $RC"
done; github
mkdir -p .claude/.idd/state; echo '{' > ".claude/.idd/state/idd-ci-gate-$TIP.json"; look 34; rm -r .claude/.idd/state
assert_eq "the record of the CI gate for its head cannot be read: unread, and no commit is asked for" "unread 1 <missing>" "$(says status) $RC $(says next)"; assert_grep "… with the name of the record" "idd-ci-gate-$TIP.json" "$(says why)"
git remote set-url origin "$W/none/o/r.git"; look 34; assert_eq "origin does not answer: unread" "unread 1" "$(says status) $RC"

}

# ── look: in a clone without its whole history ───────────────────────────────
shallow() {
# spectra-scenario: idd-all-pr-takeover / a clone without its whole history / the rest is fetched first
new full batch/x; lands z; git clone -q --depth 1 "file://$O" "$W/full/one" 2> /dev/null; C="$W/full/one"; cd "$C" || return; git remote set-url origin "$O"
assert_eq "a clone with the newest commit alone" "true 1" "$(git rev-parse --is-shallow-repository) $(git rev-list --count HEAD)"
printf '#!/usr/bin/env bash\ncase " $* " in *" --unshallow "*) echo "fatal: no answer" >&2; exit 128 ;; esac\nexec git "$@"\n' > "$W/git"; chmod +x "$W/git"
OUT=$(IDD_GIT="$W/git" python3 "$TO" --repo o/r --cwd "$C" -- 34 2> /dev/null); RC=$?; assert_eq "the rest of the history cannot be fetched: unread, and no other reason is given" "unread 1" "$(says status) $RC"; assert_grep "… which it says" "shallow" "$(says why)"
look 34; assert_eq "it is fetched first, and the pull request is taken over as in a whole clone" "take 7 false" "$(says status) $(says issue) $(git rev-parse --is-shallow-repository)"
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
the author of its issue cannot write here|d["issues"]["7"]["user"] = other|the issue's author someone has no write access
a comment on its issue by an account that cannot write here|d["comments"]["7"].append(dict(d["comments"]["7"][0], id=3, user=other, body="do it so"))|by someone, who has no write access
ROWS
github; tweak 'd["comments"]["34"] = [{"user": bot, "body": "x"}]; d["reviews"]["34"] = [{"user": bot, "state": "COMMENTED"}]; d["events"]["34"] = [{"event": "renamed", "actor": {"login": "me", "type": "User"}}, {"event": "mentioned", "actor": other}]'
OUT=$(cloud python3 "$TO" --repo o/r --cwd "$C" -- 34 2> /dev/null); assert_eq "a bot, and what this account did: taken over" take "$(says status)"
for path in repos/o/r/issues/34/comments repos/o/r/pulls/34/reviews repos/o/r/issues/34/events; do
  echo "$path" > "$CLOUD_GH/fail"; OUT=$(cloud python3 "$TO" --repo o/r --cwd "$C" -- 34 2> /dev/null); rm -f "$CLOUD_GH/fail"
  assert_eq "$path cannot be read: unread" unread "$(says status)"
done
# origin of a cloud session is its git proxy; the check there is the one the publish gate makes before it pushes
origin_of() { git remote set-url origin "$1"; python3 -c 'import runpy, sys; g = runpy.run_path(sys.argv[1], run_name="probe")
try: g["check_origin"](sys.argv[2], "o/r"); print("taken")
except g["Stop"] as why: print("refused:", why)' "$CS" "$C"; }
PROXY=http://127.0.0.1:8080/git/o/r
assert_eq "the git proxy of the session is its origin" taken "$(cloud origin_of "$PROXY")"
assert_grep "… for this repository only" "refused: " "$(cloud origin_of "$PROXY-other")"; assert_grep "… and no other host is" "refused: " "$(cloud origin_of https://gitlab.com/o/r)"
assert_grep "outside a cloud session the proxy is not GitHub, as before" "refused: origin ($PROXY) is not github.com/o/r" "$(origin_of "$PROXY")"
}

# ── branch: which branch is the run's ───────────────────────────────────────
names() {
STATE=.claude/.idd/state/idd-all-run-7.json
own() { python3 "$CS" own-branch --cwd "$C" --issue "${2:-7}" --branch "$1" 2>&1; echo "$?"; }   # the number it prints, then its exit code
init() { # branch [pull request] [more flags of init, which replace those below]
  python3 "$CS" init --cwd "$C" --repo o/r --issue 7 --path "${3:-PR}" --requested-path "${3:-PR}" --interaction unattended --branch "$1" --default main \
    --review no --in-chain "${4:-no}" --stop none --merged-branch delete --rest-root none --rest-token none ${2:+--take-pr} ${2:+"$2"} ${2:+--take-head} ${2:+"${SEEN:-$TIP}"} > /dev/null 2> "$W/err"; RC=$?; }   # SEEN: the commit Step 0.4 saw, when it is not the one there now
taken_pr() { : > "$CLOUD_GH/calls.log"; OUT=$(python3 "$CS" taken-pr --cwd "$C" --repo o/r --issue 7 --branch "${1:-batch/x}" 2> "$W/err"); RC=$?; }
up() { OUT=$(bash "$PLUGIN/scripts/catch-up.sh" --cwd "$C" --issue 7 --default main "$@" 2> "$W/err"); RC=$?; }
check() { OUT=$(bash "$PLUGIN/scripts/keep-commits.sh" --check yes --cwd "$C" --issue 7 --branch "$1" --repo o/r 2>&1); RC=$?; }
gate() { OUT=$(CLAUDE_CODE_REMOTE=true bash "$PLUGIN/scripts/publish-gate.sh" --cwd "$C" --issue 7 --branch "$1" --repo o/r --sha "$(git rev-parse "$1")" 2>&1); RC=$?; }

# spectra-scenario: idd-pr-hitl-modes / which branch is a run's / with and without the record of a takeover
new nm batch/x; git fetch -q; git checkout -q -b batch/x origin/batch/x; git branch -q idd/7-x
rows() { # the answers of own-branch for each name, as one line
  for b in idd/7-x idd/7 idd/70-x batch/x batch/y main; do printf '%s ' "$b=$(own "$b" | tr '\n' ,)"; done; }
OWN="idd/7-x=0, idd/7=0, idd/70-x=1, batch/x=1, batch/y=1, main=1, "
assert_eq "no run state: the names of the issue, and no other" "$OWN" "$(rows)"
init batch/x; assert_eq "a run that names the branch and took nothing over: the same" "0|$OWN" "$RC|$(rows)"
assert_eq "… and its run state says nothing about a pull request" "<missing>" "$(field take_pr < "$STATE")"
for script in "check batch/x" "gate batch/x"; do $script; assert_grep "… ${script% *} refuses it, in the words it had" "'batch/x' is not a branch of #7 (idd/7-…)" "$OUT"; refute_grep "… and does not go on" "may be pushed" "$OUT"; done
check batch/x; assert_exit "… keep-commits.sh --check: exit 2" 2 "$RC"; gate batch/x; assert_exit "… publish-gate.sh: exit 64" 64 "$RC"
up; assert_eq "… catch-up.sh passes it over, in the words it had" "0|→ Catch up: skipped — on 'batch/x', not a branch of #7" "$RC|$OUT"
taken_pr; assert_eq "… and taken-pr has nothing to look at, and asks nobody" "0||" "$RC|$OUT|$(cat "$CLOUD_GH/calls.log")"
init batch/x 34; assert_eq "a run that took the pull request over" 0 "$RC"
assert_eq "… records the pull request, its branch and its commit" "{'pr': 34, 'branch': 'batch/x', 'head': '$TIP'}" "$(field take_pr < "$STATE")"
assert_eq "its branch is the run's, with the number; no other name is more than before" "idd/7-x=0, idd/7=0, idd/70-x=1, batch/x=34,0, batch/y=1, main=1, " "$(rows)"
assert_eq "… not for another issue" 1 "$(own batch/x 8)"
check batch/x; assert_eq "keep-commits.sh --check lets it go on" "0|" "$RC|$OUT"
gate batch/x; assert_eq "publish-gate.sh: it may be pushed" 0 "$RC"; assert_grep "… which it says" "of batch/x may be pushed" "$OUT"
lands z; up; assert_grep "catch-up.sh merges the default branch" "→ Catch up: merged — " "$OUT"
git branch -q batch/y; for script in "check batch/y" "gate batch/y"; do $script; assert_grep "another branch: ${script% *} still refuses it" "'batch/y' is not a branch of #7 (idd/7-…)" "$OUT"; done
edit() { python3 -I -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); exec(sys.argv[2]); json.dump(s, open(p, "w"))' "$STATE" "$1"; }
edit 's["default"] = "batch/x"'; assert_eq "the default branch is never a run's, whatever the record says" 1 "$(own batch/x)"
edit 's["default"] = "idd/7-x"'; assert_eq "… not by its name either" 1 "$(own idd/7-x)"
echo '{' > "$STATE"; assert_eq "a run state that cannot be read: the rule of the names alone" "$OWN" "$(rows)"
check batch/x; assert_exit "… so nothing is pushed" 2 "$RC"
python3 "$CS" own-branch --cwd "$C" --issue 7 > /dev/null 2>&1; assert_exit "own-branch without a branch: usage" 64 $?

# spectra-scenario: idd-all-pr-takeover / init records the takeover / what it does not record
echo "pr-takeover: names — init"
git reset -q --hard "$TIP"   # without the merge of the rows above: the clone is at the commit Step 0.4 saw
while IFS='|' read -r name change exit why; do
  rm -f "$STATE"; github; tweak "$change"; init batch/x 34
  assert_eq "init --take-pr, $name: nothing is recorded" "$exit no" "$RC $([ -e "$STATE" ] && echo yes || echo no)"; assert_grep "… and it says why" "$why" "$(cat "$W/err")"
done <<'ROWS'
closed meanwhile|p["state"] = "closed"|3|is not open any more
by another account|p["user"] = other|3|was opened by someone
from another branch|p["head"]["ref"] = "batch/z"|3|does not come from batch/x
for another issue|p["body"] = "Refs #8"; p["title"] = "x"|3|names #7
someone pushed since|p["head"]["sha"] = "1" * 40|3|is at 1111111 now
ROWS
rm -f "$STATE"; github; echo repos/o/r/pulls/34 > "$CLOUD_GH/fail"; init batch/x 34; rm -f "$CLOUD_GH/fail"; assert_eq "init --take-pr, the pull request cannot be read: nothing is recorded" "3 no" "$RC $([ -e "$STATE" ] && echo yes || echo no)"
tweak 'p["head"]["ref"] = "main"'; init main 34; assert_eq "init --take-pr of the default branch: nothing is recorded" "3 no" "$RC $([ -e "$STATE" ] && echo yes || echo no)"; github
OLD=$TIP; push_other "late (#7)"; github; git fetch -q; git merge -q --ff-only origin/batch/x; SEEN=$OLD init batch/x 34
assert_eq "init --take-pr, someone pushed since and the clone has that commit: nothing is recorded" "3 no" "$RC $([ -e "$STATE" ] && echo yes || echo no)"; assert_grep "… and it says why" "is at ${TIP:0:7} now, not at ${OLD:0:7}" "$(cat "$W/err")"
git reset -q --hard "$OLD"; git -C "$O" update-ref refs/heads/batch/x "$OLD"; github
echo mine >> w.txt; git commit -q -am "mine (#7)"; init batch/x 34; assert_eq "init --take-pr, the clone is at another commit: nothing is recorded" "3 no" "$RC $([ -e "$STATE" ] && echo yes || echo no)"; git reset -q --hard "$OLD"
SEEN=x init batch/x 34; assert_exit "init --take-pr without the commit that Step 0.4 saw: usage" 64 "$RC"
python3 "$CS" init --cwd "$C" --repo o/r --issue 7 --path PR --requested-path PR --interaction unattended --branch batch/x --default main --review no --in-chain no \
  --stop none --merged-branch delete --rest-root none --rest-token none --take-pr 34 > /dev/null 2>&1; assert_exit "… and with none at all" 64 $?
init batch/x x; assert_exit "init --take-pr with no number: usage" 64 "$RC"
init main 34 direct-commit; assert_exit "… on the direct-commit path: usage" 64 "$RC"
init batch/x 34 PR yes; assert_exit "… in a chain: usage" 64 "$RC"; assert_true "… and no record" "[ ! -e '$STATE' ]"
tweak 'p["draft"] = True; p["body"] = "Refs #7\n\nready to merge"'; init batch/x 34; assert_exit "a draft whose text leaves the merge to a person is recorded: a person named it" 0 "$RC"

# spectra-scenario: idd-all-pr-takeover / the pull request is looked at before the push / what stops it
new pushed batch/x; git fetch -q; git checkout -q -b batch/x origin/batch/x; init batch/x 34; echo fix >> w.txt; git commit -q -am "fix (#7)"
taken_pr; assert_eq "taken-pr: the pull request is as it was" "0|34" "$RC|$OUT"
while IFS='|' read -r name change why; do
  github; tweak "$change"; taken_pr; assert_eq "taken-pr, $name: stop" "3|" "$RC|$OUT"; assert_grep "… and it says why" "$why" "$(cat "$W/err")"
done <<'ROWS'
closed|p["state"] = "closed"|is not open any more
another branch is its base now|p["base"]["ref"] = "release"|goes into release
a label was set|p["labels"] = [{"name": "hold"}]|has a label (hold)
a person commented on it|d["comments"]["34"] = [{"id": 9, "user": other, "body": "wait", "created_at": "2026-02-02T00:00:00Z", "updated_at": "2026-02-02T00:00:00Z"}]|has a comment by someone
ROWS
github; echo repos/o/r/pulls/34 > "$CLOUD_GH/fail"; taken_pr; rm -f "$CLOUD_GH/fail"; assert_eq "taken-pr, it cannot be read: stop" "3|" "$RC|$OUT"
taken_pr idd/7-x; assert_eq "taken-pr for another branch: stop" "3|" "$RC|$OUT"
cp "$STATE" "$W/state"; echo '{' > "$STATE"; taken_pr; assert_eq "taken-pr, the run state cannot be read: stop, and GitHub is not asked" "3||" "$RC|$OUT|$(cat "$CLOUD_GH/calls.log")"; assert_grep "… and it says why" "the run state cannot be read" "$(cat "$W/err")"; cp "$W/state" "$STATE"
push_other "late (#7)"; github; taken_pr; assert_eq "taken-pr, somebody pushed to it: stop" "3|" "$RC|$OUT"; assert_grep "… and it says why" "someone else pushed" "$(cat "$W/err")"
git -C "$O" update-ref -d refs/heads/batch/x; taken_pr; assert_eq "taken-pr, its branch was deleted: stop" "3|" "$RC|$OUT"; assert_grep "… and it says why" "deleted the branch" "$(cat "$W/err")"
}

# ── branch: a cloud run that stops, and the name of its branch was lost ─────
keep() {
# spectra-scenario: idd-all-pr-takeover / a cloud run stops after its branch name was lost / the commits are kept
STATE=.claude/.idd/state/idd-all-run-7.json
kept() { OUT=$(cloud bash "$PLUGIN/scripts/keep-commits.sh" --security no --cwd "$C" --issue 7 --branch "" --repo o/r 2>&1); RC=$?; }
at() { # name branch → a cloud run took the pull request over, and has a commit that is nowhere else
  new "$1" "$2"; git fetch -q; git checkout -q -b "$2" "origin/$2"; cloud python3 "$CS" init --cwd "$C" --repo o/r --issue 7 --path PR --requested-path PR --interaction unattended \
    --branch "$2" --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none --take-pr 34 --take-head "$TIP" > /dev/null 2>&1
  assert_exit "$1: init" 0 $?; echo fix >> w.txt; git commit -q -am "more (#7)"; }
on_origin() { git -C "$O" rev-parse "refs/heads/$1"; }
at other claude/x; kept; assert_eq "the run took over claude/x: its commit is pushed there" "0 $(git rev-parse HEAD)" "$RC $(on_origin claude/x)"; assert_grep "… which it says" "pushed claude/x" "$OUT"
at own idd/7-x; kept; assert_eq "the run took over idd/7-x: the same" "0 $(git rev-parse HEAD)" "$RC $(on_origin idd/7-x)"
at broken claude/x; echo '{' > "$STATE"; kept; assert_eq "its record cannot be read: nothing is pushed, and it stops" "2 $TIP" "$RC $(on_origin claude/x)"; assert_grep "… and says that the commits are not safe" "The commits of this run were not pushed" "$OUT"
at named idd/7-x; echo '{' > "$STATE"; kept; assert_eq "… with a branch of the issue here: that one is pushed, as before" "0 $(git rev-parse HEAD)" "$RC $(on_origin idd/7-x)"
at none claude/x; rm "$STATE"; kept; assert_eq "no record and no branch of the issue: the words it had" "0|→ No branch of #7 in this clone: no commits to keep." "$RC|$OUT"
}

# ── branch: a conflict with the default branch ──────────────────────────────
conflict() {
up() { OUT=$(bash "$PLUGIN/scripts/catch-up.sh" --cwd "$D" --issue 7 --default main "$@" 2> "$W/err"); RC=$?; }
at() { # name [folder] → on batch/x of a pull request that was taken over, in the folder D of the clone; its branch and main both changed line two
  new "$1" batch/x; D="$C${2:+/$2}"; mkdir -p "$D"; rm -rf "$W/other"; git clone -q "$O" "$W/other" 2>/dev/null; git -C "$W/other" checkout -q batch/x 2>/dev/null; sed -i.bak 's/two/ours/' "$W/other/f.txt"; rm "$W/other/f.txt.bak"
  git -C "$W/other" commit -q -am "line two (#7)"; git -C "$W/other" push -q origin batch/x 2>/dev/null; github
  git -C "$W/other" checkout -q main; sed -i.bak 's/two/theirs/' "$W/other/f.txt"; rm "$W/other/f.txt.bak"; git -C "$W/other" commit -q -am "line two (#8)"; git -C "$W/other" push -q origin main 2>/dev/null
  git fetch -q; git checkout -q -b batch/x origin/batch/x
  python3 "$CS" init --cwd "$D" --repo o/r --issue 7 --path PR --requested-path PR --interaction unattended --branch batch/x --default main --review no --in-chain no \
    --stop none --merged-branch delete --rest-root none --rest-token none --take-pr 34 --take-head "$TIP" > /dev/null 2>&1; }
# spectra-scenario: idd-all-pr-takeover / the pull request and the default branch changed the same line / resolved, and given up
at c1; up; assert_eq "without the option the merge is taken back, in the words it had" \
  "0|→ Catch up: conflict — origin/main and batch/x both changed: f.txt — the branch is as it was; put this line in the report|$TIP|" "$RC|$OUT|$(git rev-parse HEAD)|$(git status --porcelain)"
up --keep-conflict yes; assert_eq "with it the merge stays, and the files are named" "0|conflict-kept|1" "$RC|$(printf '%s' "$OUT" | sed -n 's/^→ Catch up: \([a-z-]*\) — .*/\1/p')|$(printf '%s\n' "$OUT" | grep -c 'both changed: f.txt ')"
assert_eq "… half made, nothing committed" "$TIP UU f.txt" "$(git rev-parse HEAD) $(git status --porcelain)"
printf 'one\nboth\nthree\n' > f.txt; git add f.txt; git commit -q -m "chore: merge origin/main and its conflicts (#7)"
assert_eq "resolved: a merge commit on top of the commits that were there, with the default branch" "$TIP $(git rev-parse origin/main)" "$(git rev-parse HEAD^1 HEAD^2 | tr '\n' ' ' | sed 's/ $//')"
up; assert_grep "… and the next round has nothing to bring in" "→ Catch up: current" "$OUT"
git push -q origin batch/x 2>/dev/null; assert_exit "… and it is pushed without force" 0 $?
at c2; up --keep-conflict yes; git merge --abort; assert_eq "given up: the branch and the files are as they were" "$TIP||ours" "$(git rev-parse HEAD)|$(git status --porcelain)|$(sed -n 2p f.txt)"
up --keep-conflict maybe; assert_exit "another word after the option: usage" 2 "$RC"
at c4 sub; up --keep-conflict yes; assert_grep "a run that was started in a folder below the top: the same" "→ Catch up: conflict-kept — " "$OUT"
at c3; git checkout -q main; git checkout -q -b other; up --keep-conflict yes; assert_eq "on another branch: passed over, no merge is begun" "→ Catch up: skipped — on 'other', not a branch of #7|" "$OUT|$(git status --porcelain)"
}

# ── stage: what stops the merge of a pull request that was taken over ───────
stage() {
WORK="$W"; HERE="$HERE/../close-stage"; FAKE="$HERE/fake-gh.py"; export IDD_CI_GATE="$HERE/fake-ci-gate.py"
sed -n '/^REPO=o\/r; N=7$/,/^echo "close-stage: PR mode"$/p' "$HERE/scenarios.sh" | sed '$d' > "$W/helpers.sh"; . "$W/helpers.sh"   # its helpers, up to its first scenario
stage_call() { IDD_GH="$FAKE" FAKE_GH_DIR="$S/gh" python3 "$CS" "$@"; }
head_is() { # the pull request is at SHA now, each of its commits by: author (committer: the same)
  pr_fixture "$SHA"; sed -i.bak "s#idd/7-x#$TB#" "$S/gh/prs.json"; git -C "$C" push -q origin "$TB" 2>/dev/null
  git -C "$C" rev-list "origin/main..$SHA" | python3 -c 'import json,sys; print(json.dumps([{"sha": l.strip(), "author": sys.argv[1], "committer": sys.argv[1]} for l in sys.stdin]))' "${1:-me}" > "$S/gh/pr-accounts.json"; }
took() { # name [branch] [author] → PR 9 was taken over, the run put a fix on top of it, and its verify is clean
  new_scenario "$1"; TB="${2:-batch/x}"; git -C "$C" checkout -q -b "$TB"; work_commit "feat: thing (#7)"; head_is "${3:-me}"
  stage_call init --cwd "$C" --repo o/r --issue 7 --path PR --requested-path PR --interaction unattended --branch "$TB" --default main --review no --in-chain no --stop none \
    --merged-branch delete --rest-root none --rest-token none --take-pr 9 --take-head "$SHA" > /dev/null 2> "$S/err"; assert_exit "$1: init" 0 $?
  work_commit "fix: a finding (#7)"; head_is "${3:-me}"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; }
people() { # fields of the GraphQL node → who was on the pull request
  python3 -c 'import json,sys; c=lambda n: {"totalCount": len(n), "nodes": n}
node={"author": {"login": "me"}, "isDraft": False, "reviewDecision": None, "reviews": c([]), "comments": c([]), "userContentEdits": c([]), "timelineItems": dict(c([]), filteredCount=0)}
node.update(eval(sys.argv[1])); print(json.dumps({"data": {"repository": {"pullRequest": node}}}))' "$1" > "$S/gh/pr-people.json"; }

# spectra-scenario: idd-all-pr-takeover / what the close stage asks of it / merged, and each reason not to
took happy; run_stage; merged_status "taken over, and nothing against it"; assert_eq "… it was merged" 1 "$(merged_calls)"
DB=$(stage_call delete-branch --cwd "$C" --repo o/r --issue 7 2> /dev/null); DRC=$?; assert_eq "… its branch is not one of the issue: it is kept" "kept batch/x 0" "$(printf '%s' "$DB" | field status) $(printf '%s' "$DB" | field branch) $DRC"
assert_grep "… and the reason is said" "was taken over" "$(printf '%s' "$DB" | field reason)"
assert_eq "… on origin and here" "$SHA $SHA" "$(git -C "$S/o/r.git" rev-parse batch/x) $(git -C "$C" rev-parse batch/x)"
took cloud claude/x claude; run_stage; merged_status "the commits of a cloud session"
took text; echo '{"body":"Refs #7\n\nThis run carries --review: ready to merge."}' > "$S/gh/pr-rest.json"; run_stage; merged_status "a text that leaves the merge to a person: a person named it"
took ours idd/7-x; run_stage; merged_status "from a branch of the issue"; git clone -q "$S/o/r.git" "$S/land" 2>/dev/null; git -C "$S/land" merge -q --squash origin/idd/7-x > /dev/null 2>&1; git -C "$S/land" commit -q -m "feat: thing (#7) (#9)"; git -C "$S/land" push -q origin main 2>/dev/null
DB=$(stage_call delete-branch --cwd "$C" --repo o/r --issue 7 2> /dev/null); assert_eq "… which is deleted, as after any run" "done deleted deleted" "$(printf '%s' "$DB" | field status) $(printf '%s' "$DB" | field remote) $(printf '%s' "$DB" | field local)"
took other-author batch/x someone; run_stage; stop_case "a commit by a third account" "of PR #9 is by someone"
while IFS='~' read -r name rest why; do took "r-$((i = ${i:-0} + 1))"; printf '%s' "$rest" > "$S/gh/pr-rest.json"; run_stage; stop_case "$name" "$why"; done <<'ROWS'
a draft~{"draft":true}~PR #9 is a draft
a label~{"labels":[{"name":"hold"}]}~PR #9 has a label (hold)
a title that says wait~{"title":"[WIP] thing (#7)"}~its title says that it is not to be merged yet
a review was asked for~{"requested_reviewers":[{"login":"alice"}]}~PR #9 waits for a review by alice
its text names another issue now~{"body":"Refs #8"}~names #7
its text names a second issue now~{"body":"Refs #7\nRefs #8"}~names several issues
ROWS
while IFS='~' read -r name node why; do took "p-$((i = i + 1))"; people "$node"; run_stage; stop_case "$name" "$why"; done <<'ROWS'
a comment by this account on the pull request~{"comments": c([{"author": {"login": "me", "__typename": "User"}}])}~has a comment by me
a review by another person~{"reviews": c([{"author": {"login": "alice", "__typename": "User"}, "state": "APPROVED"}])}~has a review by alice
a bot asks for changes~{"reviews": c([{"author": {"login": "rev", "__typename": "Bot"}, "state": "CHANGES_REQUESTED"}])}~asks for changes
ROWS
took closed; echo '[]' > "$S/gh/prs.json"; run_stage; stop_case "closed by a person" "this run took over PR #9 from batch/x into main, and that is not the one open pull request there now (none)"
took another; sed -i.bak 's/"number": 9/"number": 10/' "$S/gh/prs.json"; run_stage; stop_case "another pull request from its branch" "open pull request there now (#10)"
took late; git clone -q "$S/o/r.git" "$S/late" 2>/dev/null; git -C "$S/late" checkout -q batch/x; git -C "$S/late" commit -q --allow-empty -m "late (#7)"; git -C "$S/late" push -q origin batch/x 2>/dev/null
LATE=$(git -C "$S/late" rev-parse HEAD); sed -i.bak "s/$SHA/$LATE/" "$S/gh/prs.json"; run_stage; stop_case "somebody pushed to it after the takeover" "is not this run's commit"
took unnamed; work_commit "fix: no number"; head_is; rm "$S/gh/comments.json"; verify_comment me "$SHA" "$(base_of "$SHA")" "$PASS_LINE"; run_stage; stop_case "a commit that names no issue" "do not reference #7"
took old; python3 - "$S/gh/comments.json" <<'PY'
import json, sys
cs = json.load(open(sys.argv[1])); cs[-1].update(created_at="2026-02-01T00:00:00Z", updated_at="2026-02-01T00:00:00Z"); json.dump(cs, open(sys.argv[1], "w"))
PY
run_stage; stop_case "a verify report from before the takeover does not count" "guardrail 1"
took ci; echo 1 > "$S/gh/ci-gate.rc"; run_stage; stop_case "CI fails" "ended with fail"; echo 0 > "$S/gh/ci-gate.rc"; run_stage; stop_case "… and is not run again by itself" "failed CI before"
again() { OUT=$(stage_call run --cwd "$C" --repo o/r --issue 7 --ci-timeout 0.5 --ci-grace 0 "$@" 2> /dev/null); RC=$?; }
again --retry yes; merged_status "… but when a person asks for it"
slow() { echo "$1" > "$S/gh/checks.rc"; printf '[{"name": "slow", "bucket": "%s", "event": "pull_request"}]' "$2" > "$S/gh/checks-1.json"; rm -f "$S/gh/checks.count"; }
took word; echo 1 > "$S/gh/ci-gate.rc"; run_stage; echo 10 > "$S/gh/ci-gate.rc"; slow 8 pending; again --retry yes; assert_eq "a person asked for it, and the checks had not ended: it can run again" "stopped anytime" "$(printf '%s' "$OUT" | field status) $(printf '%s' "$OUT" | field rerun)"
slow 0 pass; again; merged_status "… and it does, without being asked again"
took used; echo 1 > "$S/gh/ci-gate.rc"; run_stage; again --retry yes; again; stop_case "… the next failure uses that word up" "failed CI before"
}

# ── run: idd-all's own bash blocks, one after another ───────────────────────
run() {
mkdir -p "$W/spectra-bin" "$W/plugin/scripts"; printf '#!/bin/sh\necho ok\n' > "$W/spectra-bin/spectra"; ln -s "$PLUGIN/scripts/"* "$W/plugin/scripts/"
rm "$W/plugin/scripts/check-ralph-loop.sh"; printf '#!/usr/bin/env bash\nexit 0\n' > "$W/plugin/scripts/check-ralph-loop.sh"; chmod +x "$W/plugin/scripts/check-ralph-loop.sh" "$W/spectra-bin/spectra"
VARS="N TAKE_PR TAKE_HEAD RESUME_BRANCH PATH_AXIS INTERACTION REASON REQUESTED_PATH BRANCH REVIEW_FLAG REVIEW_YN IN_CHAIN IN_CHAIN_YN PR_FLAG STOP_MODE MERGED_BRANCH GITHUB_REPO CWD CONFIG_PATH VERIFY_ARGS PR_URL"
SH=bash
step() { # a text of the block [the words /idd-all was called with] → the block runs in a shell of its own, as the Bash tool runs it;
         # what the model carries from one call to the next is in $W/vars. Its output is in OUT, its exit code in RC
  local b; b="$(awk -v needle="$1" '/^```bash/{buf=""; f=1; next} f&&/^```/{if (index(buf, needle)) {printf "%s", buf; exit} f=0; next} f{buf=buf $0 "\n"}' "$SKILL")"
  [ -n "$b" ] || { fail "idd-all has a bash block with: $1" "not found in SKILL.md"; OUT=""; RC=99; return; }
  { [ ! -f "$W/vars" ] || cat "$W/vars"; [ -z "${2:-}" ] || printf 'set -- %s\n' "$2"; printf '%s\n' "$b" | sed "s|<ARGS>|${2:-}|; /^  N=\"19\" /d"
    printf ': > "%s"\nfor v in %s; do eval "x=\\${$v-}"; printf "%%s=%%q\\n" "$v" "$x" >> "%s"; done\n' "$W/vars" "$VARS" "$W/vars"; } > "$W/block.sh"
  OUT="$(cd "$C" && PATH="$W/spectra-bin:$PATH" CLAUDE_PLUGIN_ROOT="$W/plugin" $SH "$W/block.sh" 2>&1)"; RC=$?; }
var() { sed -n "s/^$1=//p" "$W/vars"; }
BETWEEN=:   # what happens after Step 0.4 and before the steps that follow it
call() { # the words of the call → the steps up to the branch; stops at the first one that does not end with 0
  printf 'N=34\n' > "$W/vars"; [ "${1#*34}" != "$1" ] || printf 'N=7\n' > "$W/vars"
  step '>>> cloud-review' "$1 --cwd \"$C\""; [ "$RC" = 0 ] || return; step 'the place first (#478)'; [ "$RC" = 0 ] || return
  step '>>> take-over' "$1"; [ "$RC" = 0 ] || return; TOOK="$OUT"; $BETWEEN
  for b in 'PR_POLICY="absent"' 'Resolved-tuple notice' 'the folder is settled' '>>> cloud-start' 'EW_JSON=' 'PR-mode-only preconditions' 'check-ralph-loop.sh'; do
    step "$b"; [ "$RC" = 0 ] || { echo "stopped at: $b"; printf '%s\n' "$OUT"; return; }; [ "$b" != EW_JSON= ] || EW="$OUT"; done; }
pulls() { st '"|".join("%d %s %s" % (p["number"], p["state"], p["title"]) for p in d["pulls"])'; }

# spectra-scenario: idd-all-pr-takeover / the whole run of a named pull request / from the call to the push
whole() { # name branch
  echo "pr-takeover: run — $1"; new "$1" "$2"; lands z
  call "'--pr' '34'"; assert_eq "up to the branch every step goes on" 0 "$RC"
  assert_grep "Step 0.4 says what is taken over" "→ Take over: PR #34 for #7 on $2 at $TIP" "$TOOK"; assert_eq "… and the run is that of the issue" "7 34 $2 $TIP" "$(var N) $(var TAKE_PR) $(var RESUME_BRANCH) $(var TAKE_HEAD)"
  assert_eq "Step 0.5: a pull request run, unattended" "PR unattended" "$(var PATH_AXIS) $(var INTERACTION)"
  assert_eq "Step 0.5.1: its own pull request is not other work, and nothing is asked again" "" "$EW"
  assert_eq "the branch of the pull request is checked out, at its commit, and no branch was made" "$2 $TIP $2 main" "$(git branch --show-current) $(git rev-parse HEAD) $(git for-each-ref --format='%(refname:short)' refs/heads | tr '\n' ' ' | sed 's/ $//')"
  step 'run_init() {'; assert_exit "Step 0.7" 0 "$RC"; assert_eq "… the pull request is in the run state" "{'pr': 34, 'branch': '$2', 'head': '$TIP'}" "$(field take_pr < .claude/.idd/state/idd-all-run-7.json)"
  step 'scripts/catch-up.sh'; assert_grep "Phase 4: the default branch is merged into it" "→ Catch up: merged — " "$OUT"
  echo fix >> w.txt; git commit -q -am "fix: a finding (#7)"; H=$(git rev-parse HEAD)
  step 'PRC_DIR='; assert_exit "Phase 5" 0 "$RC"; assert_eq "… the branch on origin has the work, on top of what was there" "$H" "$(git -C "$O" rev-parse "refs/heads/$2")"
  git merge-base --is-ancestor "$TIP" "$H"; assert_exit "… and the old commit is still part of it" 0 $?
  assert_eq "… there is the one pull request, with the title it had" "34 open feat: export (#7)" "$(pulls)"
  BODY=$(st 'd["pulls"][0]["body"]'); assert_grep "… the text it had is there" "What it does." "$BODY"; assert_grep "… with what this run found after it" "Verify gate: " "$BODY"
  assert_eq "… between its two marks, once" "1 1" "$(printf '%s\n' "$BODY" | grep -c '^<!-- idd-all:rest-verify -->$') $(printf '%s\n' "$BODY" | grep -c '^<!-- /idd-all:rest-verify -->$')"
  refute_grep "… and nothing of the text that a new pull request gets" "Generated by /idd-all" "$BODY"
  step 'PRC_DIR='; assert_eq "Phase 5 again: the section is written anew, not added" 1 "$(st 'd["pulls"][0]["body"]' | grep -c '^Verify gate: ')"
  tweak 'p["state"] = "closed"'; echo more >> w.txt; git commit -q -am "more (#7)"; step 'PRC_DIR='; assert_exit "a person closed it: Phase 5 stops" 1 "$RC"
  assert_grep "… and says why" "is not open any more" "$OUT"; assert_eq "… no other pull request is opened" "34 closed feat: export (#7)" "$(pulls)"; }
whole local batch/x
assert_eq "… nothing is pushed" "$H" "$(git -C "$O" rev-parse refs/heads/batch/x)"
export CLAUDE_CODE_REMOTE=true; whole cloud claude/x; unset CLAUDE_CODE_REMOTE
assert_eq "… in a cloud session the commit is kept on the branch: it would be lost with the container" "$(git rev-parse HEAD)" "$(git -C "$O" rev-parse refs/heads/claude/x)"
if command -v zsh > /dev/null 2>&1; then SH="zsh -f"; whole zsh batch/x; SH=bash; fi

echo "pr-takeover: run — what stops it, and what it leaves alone"
assert_true "the check of the place comes before the block that looks at the pull request, which fetches its branch" \
  "[ $(grep -n -F '# the place first (#478)' "$SKILL" | head -1 | cut -d: -f1) -lt $(grep -n -F '# >>> take-over' "$SKILL" | head -1 | cut -d: -f1) ]"
# spectra-scenario: idd-pr-hitl-modes / a named pull request is not other work on its issue / for the pull request, and for its issue
new none batch/x; call "'#7'"; assert_eq "a call with an issue number: Step 0.4 has nothing to say, and nothing is taken over" "|7|''" "$TOOK|$(var N)|$(var TAKE_PR)"
assert_grep "… and the existing-work check is asked as before" "→ Existing work: #7 verdict=blocked" "$EW"
new two batch/x; call "'#7' '--pr' '34'"; assert_exit "an issue and a pull request in one call: Step 0.4 stops" 1 "$RC"; assert_grep "… and says what to do" "Stopped: Step 0.4: #34 is a pull request, and the call names more than that — give only the number" "$OUT"
assert_eq "… nothing was made" "main||" "$(git for-each-ref --format='%(refname:short)' refs/heads)|$(git status --porcelain)|$(ls .claude/.idd/state 2>/dev/null)"
new gone batch/x; echo repos/o/r/pulls/34 > "$CLOUD_GH/fail"; call "'#34'"; rm -f "$CLOUD_GH/fail"; assert_exit "a pull request that cannot be read: Step 0.4 stops" 1 "$RC"; assert_grep "… and says so" "Stopped: Step 0.4: " "$OUT"
pushed() { push_other "late (#7)"; github; }
not_recorded() { step 'run_init() {'; assert_exit "$1: the run stops" 3 "$RC"; assert_grep "… and says why" "is at ${TIP:0:7} now, not at" "$OUT"; assert_eq "… without a run state" "" "$(ls .claude/.idd/state | grep idd-all-run)"; }
new later batch/x; call "'#34'"; pushed; not_recorded "somebody pushed to it before Step 0.7"
BETWEEN=pushed; new early batch/x; call "'#34'"; assert_eq "somebody pushed to it between Step 0.4 and the branch setup, which fetches that commit" "0 $TIP" "$RC $(git rev-parse HEAD)"; not_recorded "… it is not the one that was looked at"
export CLAUDE_CODE_REMOTE=true; new early-cloud claude/x; call "'#34'"; not_recorded "the same in a cloud session"; unset CLAUDE_CODE_REMOTE
lost_flag() { sed -i.bak 's/^PR_FLAG=.*/PR_FLAG=/' "$W/vars"; printf 'CONFIG_PATH=%q\n' "$C/.claude/.idd/local.json" >> "$W/vars"; }
BETWEEN=lost_flag; new flag batch/x; printf '{"pr_policy":"never","ci":{"command":"true"}}\n' > .claude/.idd/local.json; call "'#34'"; step 'run_init() {'
assert_eq "the flag of the call was lost, and the configuration says pr_policy never: a takeover is a pull request run all the same" "0 PR unattended flag=--pr" "$RC $(var PATH_AXIS) $(var INTERACTION) $(var REASON)"; BETWEEN=:
new usage batch/x; call "'#34'"; step 'run_init() {' ; sed -i.bak "s/^STOP_MODE=.*/STOP_MODE=/" "$W/vars"; step 'run_init() {'; assert_exit "a value of Step 0.7 was lost: a run that took a pull request over does not go on without its record" 3 "$RC"
new again batch/x; call "'#34'"; step 'run_init() {'; call "'#34'"; assert_eq "the same call again, with the branch still checked out: it goes on" "0 batch/x" "$RC $(git branch --show-current)"
new review batch/x; call "'#34' '--review'"; step 'run_init() {'; assert_eq "with --review it is taken over as well, and recorded with review" "0 True" "$RC $(field review < .claude/.idd/state/idd-all-run-7.json)"
step 'VERIFY_ARGS='; assert_grep "… and verify is given the branch: it does not look for a pull request to comment on" "--branch batch/x" "$OUT$(var VERIFY_ARGS | tr -d '\\\\')"
new sub batch/x; mkdir sub; lands z; TOP="$C"; C="$C/sub"; call "'#34'"; step 'run_init() {'; step 'scripts/catch-up.sh'; assert_grep "started in a folder below the top: the default branch is merged into the branch as well" "→ Catch up: merged — " "$OUT"; C="$TOP"
# Phase 5: the pull request the run took over, and no other answer
new second batch/x; call "'#34'"; step 'run_init() {'; tweak 'd["pulls"].insert(0, dict(p, number=36, html_url="https://github.com/o/r/pull/36", title="port (#7)", base=dict(p["base"], ref="release")))'; step 'PRC_DIR='
assert_exit "another pull request from the same branch, into release, is first in the list: Phase 5 goes on" 0 "$RC"; assert_eq "… with the one that was taken over, and no other one is changed" "1 0" "$(st '[p["body"].count("Verify gate: ") for p in d["pulls"] if p["number"] == 34][0]') $(st '[p["body"].count("Verify gate: ") for p in d["pulls"] if p["number"] == 36][0]')"
RUN_STATE=.claude/.idd/state/idd-all-run-7.json
new gone-state idd/7-x; call "'#34'"; step 'run_init() {'; rm "$RUN_STATE"; echo fix >> w.txt; git commit -q -am "more (#7)"; step 'PRC_DIR='; assert_exit "the record of the run is gone: Phase 5 stops" 1 "$RC"
assert_grep "… and says why" "no record that this run took PR #34 over" "$OUT"; assert_eq "… the text of the pull request is as it was, and nothing is pushed" "0 $TIP" "$(st 'd["pulls"][0]["body"].count("Verify gate: ")') $(git -C "$O" rev-parse refs/heads/idd/7-x)"
new broken-state idd/7-x; git fetch -q; git checkout -q -b idd/7-x origin/idd/7-x; printf 'N=7\nPATH_AXIS=PR\nBRANCH=idd/7-x\nCWD=%q\nGITHUB_REPO=o/r\nINTERACTION=unattended\n' "$C" > "$W/vars"; mkdir -p "${RUN_STATE%/*}"; echo '{' > "$RUN_STATE"; step 'PRC_DIR='
assert_exit "the record of a run that took nothing over cannot be read: Phase 5 stops" 1 "$RC"; assert_grep "… and says that" "the run state cannot be read" "$OUT"; refute_grep "… and not that a pull request it took over has changed" "is not as it was" "$OUT"
new lost batch/x; git fetch -q; git checkout -q -b batch/x origin/batch/x; printf 'N=7\nPATH_AXIS=PR\nBRANCH=batch/x\nCWD=%q\nGITHUB_REPO=o/r\nINTERACTION=unattended\n' "$C" > "$W/vars"; echo fix >> w.txt; git commit -q -am "fix (#7)"
step 'PRC_DIR='; assert_exit "the same branch in a run that took nothing over: Phase 5 stops" 1 "$RC"; assert_grep "… in the words it had" "BRANCH is 'batch/x', not a branch of #7 — nothing was pushed" "$OUT"; assert_eq "… and nothing is pushed" "$TIP" "$(git -C "$O" rev-parse refs/heads/batch/x)"
}

# ── written: the reference, and what the skill says of it ───────────────────
written() {
# spectra-scenario: idd-all-pr-takeover / the reference holds what the run goes by / its sections, and the three states
REF="$PLUGIN/references/pr-takeover.md"
for head in "## 哪些可以接手" "## 步驟" "## 解衝突" "## 結束狀態"; do assert_eq "the reference has: $head" 1 "$(grep -c -x -F "$head" "$REF")"; done
assert_eq "… the three states, and no others" "merged and closed|needs the maintainer: <決定什麼>|waiting for <什麼>" "$(grep -o '`State: [^`]*`' "$REF" | sed 's/`State: //; s/`$//' | sort -u | paste -s -d '|' -)"
assert_true "the skill refers to it where a takeover begins, where a conflict is left and where the report is written" "[ $(grep -c -F 'references/pr-takeover.md' "$SKILL") -ge 3 ]"
RULES=$(sed -n '/^## 哪些可以接手$/,/^## 步驟$/p' "$REF"); assert_eq "… its rules are numbered as in the specification" "1 2 3 4 5 6 7 8 9 10" "$(printf '%s\n' "$RULES" | sed -n 's/^\([0-9]*\)\. .*/\1/p' | paste -s -d ' ' -)"
assert_eq "… and so are the relaxations" 8 "$(printf '%s\n' "$RULES" | sed -n '/^和 `rest` 相比/,$p' | grep -c '^- ')"
# spectra-scenario: idd-all-pr-takeover / findings are left on the branch / what the text of the pull request says
LINE_SH=$(sed -n '/^  # >>> verify-line$/,/^  elif \[ "$VERIFY_STATE" != clean \]; then$/p' "$SKILL" | sed '$d'); LINE_SH="$LINE_SH
  fi"
left() { # branch, the number of the pull request the run took over → the line of Phase 5 when only findings to fix are left
  bash -c 'BRANCH=$1; TAKEN=$2; N=7; RUN_REVIEW=no; VERIFY_STATE=not_clean; STOP_MODE_RUN=none; STOP_MERGE=no; GATE_OUT="{\"needs_decision\":0,\"rejected\":0,\"high_follow_up\":0,\"process_gaps\":false}"
    idd_is_cloud_session() { false; }; eval "$3"; printf "%s" "$VERIFY_LINE"' _ "$1" "$2" "$LINE_SH"; }
assert_grep "findings are left on batch/x, which a rest run does not take: the text names what does" "This run did not merge this PR; /idd-all --pr 34 can fix them on this branch and merge it." "$(left batch/x 34)"
for number in 34 ""; do assert_grep "… on idd/7-x (taken over: ${number:-none}): a later rest run, as before" "a later /idd-all rest run may fix them on this branch and merge it." "$(left idd/7-x "$number")"; done
assert_grep "how a conflict is committed names no file: a name can hold what a shell reads" 'git commit -m "chore: merge origin/<預設 branch> and its conflicts (#N)"' "$(cat "$REF")"
assert_grep "the line an unattended run leaves for an issue that has a pull request already says how to take it over" '- #N: existing PR #P declares it — not started; take it over (/idd-all --pr P)' "$(cat "$SKILL")"
}

# ── the parts ───────────────────────────────────────────────────────────────
PARTS="spellings taken refused refused_branch names unread shallow in_cloud keep conflict written stage run"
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
