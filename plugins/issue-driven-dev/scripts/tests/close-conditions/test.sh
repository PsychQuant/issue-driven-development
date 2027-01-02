#!/usr/bin/env bash
# close-conditions — when /idd-close closes an issue without asking anybody (#918, capability idd-close-conditions).
#
# One fixture on which all twelve items hold, and for each item one that differs from it only in what that item reads. They
# run as in a cloud session that nobody attends, against the stand-in for gh of the cloud-session suite. No network.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"; git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
export IDD_CLAUDE_JSON=/nonexistent PYTHONDONTWRITEBYTECODE=1 IDD_CLOUD_HOLD="$W/cloud-hold" IDD_CLOSE_STAGE_TEST=1 CLOUD_GH="$W/gh"
unset CLAUDE_PLUGIN_ROOT IDD_GH_BIN GH_TOKEN GH_REPO GH_HOST CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED
. "$HERE/fixture.sh"; cond_repo >/dev/null 2>&1; export PATH="$W/bin:$PATH"
printf '## Closing Summary\n\nThe crash is gone.\n' > "$W/summary.md"

ask() { # [more arguments] → OUT, RC; DIR and SUM replace the clone and the summary
  OUT="$(CLAUDE_CODE_REMOTE="${REMOTE-true}" python3 -I "$PLUGIN/scripts/close-conditions.py" \
         --repo o/r --issue 7 --cwd "${DIR:-$W/clone}" --summary "${SUM:-$W/summary.md}" "$@" 2>&1)"; RC=$?; }
failing() { printf '%s\n' "$OUT" | sed -n 's/^\([0-9]*\) does not hold — .*/\1/p' | tr '\n' ' ' | sed 's/ $//'; }
# The cases of a table run a few at a time, each with its own state and clone: `start ID CHANGE [PATH that does not answer]`
# for each, `wait`, then `got ID` → OUT, RC.
start() {
  ( CLOUD_GH="$W/par/$1"; mkdir -p "$CLOUD_GH"; cp -R "${DIR:-$W/clone}" "$CLOUD_GH/clone"; DIR="$CLOUD_GH/clone"
    cond_state "$2"; [ -z "${3:-}" ] || echo "$3" > "$CLOUD_GH/fail"
    ask; printf '%s\n' "$OUT" > "$CLOUD_GH/out"; echo "$RC" > "$CLOUD_GH/rc" ) &
  [ $(( $1 % 6 )) != 0 ] || wait
}
got() { OUT="$(cat "$W/par/$1/out")"; RC="$(cat "$W/par/$1/rc")"; }
last() { printf '%s\n' "$OUT" | tail -n 1; }

echo "close-conditions: all twelve hold"
# spec-example: idd-close-conditions / one fixture for each condition
before="$(git -C "$W/clone" for-each-ref; git -C "$W/clone" status --porcelain)"
cond_state; ask
assert_eq "all hold: exit 0, twelve lines" "0 12" "$RC $(printf '%s\n' "$OUT" | grep -cE '^[0-9]+ holds — ')"
assert_eq "… and the last line says so" "result: nothing is left to ask a person" "$(last)"
assert_eq "… no write reached GitHub, no form that a cloud session blocks was used" "" "$(grep -E '^REJECT|-X (POST|PATCH|PUT|DELETE)' "$CLOUD_GH/calls.log")"
assert_eq "… and the clone has the same branches and files" "$before" "$(git -C "$W/clone" for-each-ref; git -C "$W/clone" status --porcelain)"
SUM=none ask; assert_eq "before the summary is written: what was not checked is said" "0 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^12 holds — .*not written yet')"

echo "close-conditions: one item at a time"
cat > "$W/items" <<'ROWS'
1|Step 0|the newest trusted Diagnosis says meeting|comments[0]["body"] = comments[0]["body"].replace("bug", "meeting")
1|Step 0|a type that is not one of the list|comments[0]["body"] = comments[0]["body"].replace("bug", "sparkles")
1|Step 0|the issue is closed already|issue["state"] = "closed"
2 10 11|Step 0.7|merged by a bot|pr["merged_by"] = {"login": "helper[bot]", "type": "Bot"}
2 10 11|Step 0.7|GitHub does not say who merged it|pr["merged_by"] = None
2 10 11|Step 0.7|the pull request names the issue and does not declare it|pr["body"] = "see #7"
2 10 11|Step 0.7|merged into another branch|pr["base"]["ref"] = "release"
1|Step 0|a label says meeting against the Diagnosis|issue["labels"] = [{"name": "meeting"}]
1|Step 0|the body says meeting against the Diagnosis|issue["body"] = "## Type\nmeeting\n"
3|Step 0|a stranger's Implementation Complete says that all is done|comments.remove(ic); comments.append(note(ic["body"], "stranger", "NONE"))
3|Step 0|a stranger's ticked list after an open one|comments += [note("## Tasks\n\n- [ ] the second half"), note("## Tasks\n\n- [x] the second half", "stranger", "NONE")]
3|Step 0|an outside author's body says that all is done|comments.remove(ic); issue.update(body=ic["body"], author_association="NONE", user={"login": "stranger"})
3|Step 0|the body, also by a writer, is no Implementation Complete|comments.remove(ic); issue["body"] = ic["body"]
3|Step 0|a stranger adds an open item|comments.append(note("## Todo\n\n- [ ] it still crashes on the second run", "stranger", "NONE"))
3|Step 0|a numbered open item|comments.append(note("## Todo\n\n1. [ ] the second half"))
3|Step 0|an open item under a heading that goes on|ic["body"] = ic["body"].replace("**Spec**", "### Checklist status\n\n- [ ] the second half\n\n**Spec**")
3|Step 0|an open item under a heading below the checklist|ic["body"] = ic["body"].replace("**Spec**", "#### Phase 2\n\n- [ ] the second half\n\n**Spec**")
3|Step 0|a colon and brackets are no reason|ic["body"] = ic["body"].replace("the old logs — deferred to a later issue", "fix(login): the crash")
3|Step 0|the Strategy names a second pull request|comments[0]["body"] += "\n### Strategy\n\n- [ ] PR 1: stop the crash\n- [ ] PR 2: remove the old reader\n"
3|Step 0|a line of the plan names it, without a box|comments[1]["body"] += "\nThe old reader goes in a follow-up PR.\n"
3|Step 0|the Strategy names it in Chinese|comments[0]["body"] += "\n### Strategy\n\n第二個 PR：移除舊的讀取程式\n"
3|Step 0|a second phase that the Implementation Complete does not name|comments[1]["body"] += "- [ ] Phase 2: the old reader\n"
3|Step 0|an open checklist item|ic["body"] = ic["body"].replace("- [~] the old logs — deferred to a later issue", "- [ ] the old logs")
3|Step 0|a deferred item without a reason|ic["body"] = ic["body"].replace(" — deferred to a later issue", "")
6|Step 1.5|an open pull request names the issue|d["pulls"].insert(0, pull(10, "open", "Refs #7", "2" * 40, None))
6|Step 1.5|the list of open pull requests is longer than what is read|d["pulls"][:0] = [pull(100 + i, "open", "other work", "2" * 40, None) for i in range(1000)]
7|Step 1.55|GitHub names no merge commit, so a revert cannot be looked for|pr["merge_commit_sha"] = None
8|Step 1.57|the change that was declared is not archived|ic["body"] = ic["body"].replace("no behaviour change", "change stop-crash")
9|Step 1.6|an item names a file that no commit changed|ic["body"] = ic["body"].replace("`crash.txt`", "`src/other.py`")
10|Step 0.7|no verify report|comments.remove(verify)
10|Step 0.7|the report is by a stranger|verify.update(author_association="NONE", user={"login": "stranger"})
10|Step 0.7|a newer report has a Blocking finding|comments.append(report("blocking", when="2026-02-01T20:00:00Z"))
10|Step 0.7|another reviewer than the cross-model seat is missing|comments[3] = report("process-gaps")
10|Step 0.7|a newer report on the merged pull request names another issue, and no pointer leads to it|d["comments"]["9"] = [report("clean-empty", when="2026-02-01T20:00:00Z")]; d["comments"]["9"][0]["body"] = "## Verify: #8"
10|Step 0.7|a newer FAIL for the cluster, behind a pointer|d["comments"]["9"] = [report("fail-verdict", when="2026-02-01T20:00:00Z")]; d["comments"]["9"][0]["body"] = "## Verify: #8"; comments.append(note("## Verify (via PR #9)", when="2026-02-01T20:01:00Z"))
10|Step 0.7|a newer FAIL on the merged pull request, without a pointer|d["comments"]["9"] = [report("fail-verdict", when="2026-02-01T20:00:00Z")]
10|Step 0.7|a pointer to a report that is not there|comments.append(note("## Verify (via PR #9)\n**Full report**: https://github.com/o/r/pull/9#issuecomment-999", when="2026-02-01T20:01:00Z"))
10|Step 0.7|the report reviewed another commit than the one that was merged|verify["body_html"] = verify["body_html"].replace("@HEAD@", "4" * 40)
10|Step 0.7|the report does not say what it reviewed|verify["body_html"] = verify["body_html"].replace("Reviewed", "Read")
11|Step 0.7|somebody else changed an old comment after the merge|comments[4]["updated_at"] = "2026-02-03T00:00:00Z"
11|Step 0.7|somebody else wrote in the conversation of the pull request after the merge|d["comments"]["9"] = [note("still crashes", "user1", "NONE", "2026-02-03T00:00:00Z")]
11|Step 0.7|somebody else wrote at a line of the pull request after the merge|d["review_comments"]["9"] = [note("here", "user1", "NONE", "2026-02-03T00:00:00Z")]
11|Step 0.7|a later merge that does not count moves nothing|d["pulls"].insert(0, dict(pull(11, "closed", "Refs #7", head, "2026-02-05T00:00:00Z"), base={"ref": "release", "repo": {"id": 1}})); comments.append(note("still crashes", "user1", "NONE", "2026-02-03T00:00:00Z"))
11|Step 0.7|somebody else commented on the issue after the merge|comments.append(note("still crashes", "user1", "NONE", "2026-02-03T00:00:00Z"))
11|Step 0.7|somebody else reviewed the pull request after the merge|d["reviews"]["9"] = [{"user": {"login": "user1"}, "submitted_at": "2026-02-03T00:00:00Z"}]
11|Step 0.7|the issue was opened again after the merge|d["events"]["7"] = [{"event": "reopened", "created_at": "2026-02-03T00:00:00Z"}]
ROWS
i=0; while IFS='|' read -r n step what change; do i=$((i + 1)); start "$i" "$change"; done < "$W/items"; wait
i=0; while IFS='|' read -r n step what change; do
  i=$((i + 1)); got "$i"
  assert_eq "item $n: $what" "1 [$n]" "$RC [$(failing)]"
  assert_eq "… the last line names the step" 1 "$(last | grep -c "^Close stopped: $step (item ${n%% *}) — ")"
done < "$W/items"

# what looks alike and holds
cat > "$W/fine" <<'ROWS'
both pull requests the Strategy names are merged|comments[0]["body"] += "\n### Strategy\n\n- [ ] PR 1: stop the crash\n- [ ] PR 2: the old reader\n"; d["pulls"].insert(0, pull(8, "closed", "Refs #7", head, "2026-02-01T23:00:00Z"))
the phases of the plan are ticked in the Implementation Complete|comments[1]["body"] += "- [ ] Phase 2: the old reader\n"; ic["body"] = ic["body"].replace("- [x] add tests for it", "- [x] add tests for it\n- [x] phase 2, the old reader")
a stranger's open item, settled by a writer's newer list|comments += [note("## Todo\n\n- [ ] more", "stranger", "NONE"), note("## Todo\n\n- [x] more")]
the reason stands in an indented line below|ic["body"] = ic["body"].replace(" — deferred to a later issue", "\n  - deferred to a later issue")
the report of a cluster, reached through a pointer|comments.remove(verify); verify["body"] = "## Verify: #8"; d["comments"]["9"] = [verify]; comments.append(note(f"## Verify (via PR #9)\n**Full report**: https://github.com/o/r/pull/9#issuecomment-{verify['id']}", when="2026-02-01T20:01:00Z"))
ROWS
i=300; while IFS='|' read -r what change; do i=$((i + 1)); start "$i" "$change"; done < "$W/fine"; wait
i=300; while IFS='|' read -r what change; do i=$((i + 1)); got "$i"; assert_eq "holds: $what" "0 []" "$RC [$(failing)]"; done < "$W/fine"

echo "close-conditions: what is not on the default branch does not count"
work() { git clone -q "$W/o/r.git" "$W/$1"; (cd "$W/$1" && eval "$2") >/dev/null 2>&1; }   # a clone NAME, changed by the commands
work ahead 'echo x > other.py; git add -A; git commit -q -m "more (#7)"'
cond_state 'ic["body"] = ic["body"].replace("`crash.txt`", "`other.py`")'; DIR="$W/ahead" ask
assert_eq "item 9: a file that only this clone has" "1 [9]" "$RC [$(failing)]"
mkdir -p "$W/alt/o"; cp -R "$W/o/r.git" "$W/alt/o/r.git"
git -C "$W/alt/o/r.git" update-ref refs/heads/main "$(git -C "$W/alt/o/r.git" commit-tree "main^{tree}" -p main~1 -m "no number")"
git clone -q "$W/alt/o/r.git" "$W/unnamed"; git -C "$W/unnamed" commit -q --allow-empty -m "only here (#7)"
cond_state; DIR="$W/unnamed" ask; assert_eq "item 4: only a commit of this clone references the issue; 9 reads the same commits" "1 [4 9]" "$RC [$(failing)]"
work left 'git checkout -q -b idd/7-later; echo x > later.txt; git add -A; git commit -q -m "later (#7)"; git checkout -q main'
DIR="$W/left" ask; assert_eq "item 7: a branch of the issue with a commit that did not land" "1 [7]" "$RC [$(failing)]"
work landed 'git fetch -q origin refs/pull/9/head; git branch idd/7-x FETCH_HEAD; git checkout -q -b idd/70-y; git commit -q --allow-empty -m other; git checkout -q main'
DIR="$W/landed" ask; assert_eq "… the branch that was squash-merged landed, and idd/70-y is another issue's" "0 []" "$RC [$(failing)]"
git -C "$W/left" push -q origin idd/7-later:refs/heads/idd/7
ask; assert_eq "item 7: such a branch on origin only" "1 [7]" "$RC [$(failing)]"; git -C "$W/left" push -q origin :refs/heads/idd/7
MAIN="$(git -C "$W/o/r.git" rev-parse main)"
work undo 'git revert --no-edit HEAD; git push -q origin main'
ask; assert_eq "item 7: merged and then reverted" "1 [7]" "$RC [$(failing | sed 's/ 9//')]"
assert_grep_re "… and the line says so" "^7 does not hold — #9 was reverted" "$OUT"
work redo 'git revert --no-edit HEAD; git push -q origin main'
ask; assert_eq "… the revert was reverted: landed again" "0 []" "$RC [$(failing)]"
git -C "$W/o/r.git" update-ref refs/heads/main "$MAIN"

# 4: the history is not whole. The semantic gate and the landing check read the same commits, so they do not hold either.
git clone -q --depth 1 "file://$W/o/r.git" "$W/shallow"; git -C "$W/shallow" remote set-url origin "$W/o/r.git"
cond_state; DIR="$W/shallow" ask; assert_eq "item 4: a shallow clone; 7 and 9 read the same history" "1 [4 7 9]" "$RC [$(failing)]"
assert_eq "… the last line names the step" 1 "$(last | grep -c '^Close stopped: Step 1 (item 4) — ')"
# 5: an attachment that no manifest of this container knows
cond_state 'issue["body"] += "\n![shot](https://github.com/user-attachments/assets/0aaaaaaa-1111-2222-3333-444444444444)\n"'
ask; assert_eq "item 5: an attachment, and no manifest in this container" "1 [5]" "$RC [$(failing)]"
REMOTE="" ask; assert_eq "… on the person's own machine that is today's 'nothing was handled'" "0 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^5 holds — no manifest here')"
# 7: a commit of the pull request that is not on the default branch
git clone -q "$W/o/r.git" "$W/late"; git -C "$W/late" fetch -q origin refs/pull/9/head; git -C "$W/late" checkout -q -b late FETCH_HEAD
echo more > "$W/late/more.txt"; git -C "$W/late" add -A; git -C "$W/late" commit -q -m "one more"; LATE="$(git -C "$W/late" rev-parse HEAD)"
git -C "$W/late" push -q origin +HEAD:refs/pull/9/head
cond_state "pr['head']['sha'] = '$LATE'"; ask; assert_eq "item 7: a commit of the pull request did not land" "1 [7]" "$RC [$(failing)]"
assert_eq "… the last line names the step" 1 "$(last | grep -c '^Close stopped: Step 1.55 (item 7) — ')"
cond_state "pr['head']['sha'] = '3' * 40"; ask; assert_eq "item 7: a head that cannot be fetched is not taken for landed" "1 [7]" "$RC [$(failing)]"
# 12: a hold, and a text that may not be posted
cond_state
for kind in show-first security; do printf 'kind=%s\nreason=r1\n' "$kind" > "$IDD_CLOUD_HOLD"; ask; assert_eq "item 12: a $kind hold" "1 [12]" "$RC [$(failing)]"; done; rm -f "$IDD_CLOUD_HOLD"
printf '## Closing Summary\n\nSee /home/somebody/notes.\n' > "$W/private.md"
SUM="$W/private.md" ask; assert_eq "item 12: a private path in the summary" "1 [12]" "$RC [$(failing)]"
printf '## Closing Summary\n\nReported by jane.roe@university.edu.\n' > "$W/mail.md"
for level in warn light; do REMOTE="" SUM="$W/mail.md" ask --scrub-level "$level"
  assert_eq "item 12: gh-egress.sh only warns, in a local session at level $level" "1 [12]" "$RC [$(failing)]"; done

echo "close-conditions: a seat of the verify round that may be missing"
GAP='comments[3] = dict(report("process-gaps")); comments[3]["body_html"] = comments[3]["body_html"].replace("the logic reviewer timed out; the coordinator reviewed that lens itself", "%s").replace("6 / 6", "%s")'
cat > "$W/gaps" <<'ROWS'
|5 / 6|Codex cross-model seat: quota exhausted, not run
10|4 / 6|Codex cross-model seat: quota exhausted, not run
10|5 / 6|Codex ran; the security reviewer timed out
ROWS
# shellcheck disable=SC2059
i=100; while IFS='|' read -r want count text; do i=$((i + 1)); start "$i" "$(printf "$GAP" "$text" "$count")"; done < "$W/gaps"; wait
i=100; while IFS='|' read -r want count text; do
  i=$((i + 1)); got "$i"; assert_eq "'$text' ($count): items that do not hold: [$want]" "$want" "$(failing)"
done < "$W/gaps"
got 101; assert_grep_re "… and the line says what belongs in the summary" "^10 holds — .*the cross-model seat did not review" "$OUT"

echo "close-conditions: what cannot be read does not hold"
cat > "$W/unread" <<'ROWS'
2 7 10 11|repos/o/r/pulls/9
11|repos/o/r/issues/7/events
11|repos/o/r/pulls/9/reviews
ROWS
i=200; while IFS='|' read -r want path; do i=$((i + 1)); start "$i" "" "$path"; done < "$W/unread"; wait
i=200; while IFS='|' read -r want path; do i=$((i + 1)); got "$i"; assert_eq "$path does not answer" "1 [$want]" "$RC [$(failing)]"; done < "$W/unread"
cond_state; echo repos/o/r/issues/7/comments > "$CLOUD_GH/fail"; ask
assert_eq "the comments of the issue do not answer: not one of the items that read them holds" "1 1" "$RC $(failing | grep -cE '^1 3 5 .*8 9 10 11$')"
echo repos/o/r/issues/9/comments > "$CLOUD_GH/fail"; ask; assert_eq "the comments of the merged pull request do not answer" "1 [10 11]" "$RC [$(failing)]"
rm -f "$CLOUD_GH/fail"

echo "close-conditions: the gates alone, for a close a person said to go on with"
cond_state 'comments.append(note("still crashes", "user1", "NONE", "2026-02-03T00:00:00Z")); comments[1]["body"] += "- [ ] PR 2: the old reader\n"'
ask --only gates; assert_eq "what a person may settle is not looked at, and the answer does not say that all holds" \
  "0 3 result: the gates of items 3, 6 and 8 hold; nothing was looked at beyond them" "$RC $(printf '%s\n' "$OUT" | grep -c ' holds — ') $(last)"
i=400; for change in 'ic["body"] = ic["body"].replace("[x] stop", "[ ] stop")' 'd["pulls"].insert(0, pull(10, "open", "Refs #7", "2" * 40, None))' \
  'ic["body"] = ic["body"].replace("no behaviour change", "change stop-crash")'; do
  i=$((i + 1)); cond_state "$change"; ask --only gates; assert_eq "a gate that refuses whoever asks ($i)" 1 "$RC"; done
cond_state 'comments[0]["body"] = comments[0]["body"].replace("bug", "meeting"); ic["body"] = ic["body"].replace("[x] stop", "[ ] stop")'
ask --only gates; assert_eq "a meeting has its own checklist gate" 0 "$RC"

git clone -q "$W/o/r.git" "$W/elsewhere"; git -C "$W/elsewhere" remote set-url origin https://git.example.test/o/r.git
cond_state; DIR="$W/elsewhere" ask --only gates; assert_eq "origin on another host: the gates look where Steps 0, 1.5 and 1.57 look" 0 "$RC"

echo "close-conditions: the rest"
OUT="$(python3 -I "$PLUGIN/scripts/close-conditions.py" --repo o/r --cwd "$W/clone" --summary none --issue 7x 2>&1)"; assert_eq "usage: --issue 7x" 2 "$?"
for bad in "--accepted 2" "--scrub-level none" "--nope 1" "--only 3" "--only gates --only gates"; do
  # shellcheck disable=SC2086
  OUT="$(python3 -I "$PLUGIN/scripts/close-conditions.py" --repo o/r --cwd "$W/clone" --summary none --issue 7 $bad 2>&1)"; assert_eq "usage: $bad" 2 "$?"; done
assert_eq "the pattern of a test file is the one of Step 1.6" \
  "$(sed -n "s/^TEST_FILE_RE='\(.*\)'.*/\1/p" "$PLUGIN/skills/idd-close/SKILL.md" | head -n 1)" \
  "$(sed -n 's/^TEST_FILE_RE = r"\(.*\)"$/\1/p' "$PLUGIN/scripts/close-conditions.py")"
print_summary "close-conditions (#918)"
