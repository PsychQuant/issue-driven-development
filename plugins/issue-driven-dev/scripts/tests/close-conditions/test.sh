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

ask() { # [more arguments] → OUT, RC; DIR, SUM and WHO replace the clone, the summary and who attends
  OUT="$(CLAUDE_CODE_REMOTE="${REMOTE-true}" CLAUDE_CODE_SESSION_ATTENDED="${WHO-}" python3 -I "$PLUGIN/scripts/close-conditions.py" \
         --repo o/r --issue 7 --cwd "${DIR:-$W/clone}" --summary "${SUM:-$W/summary.md}" "$@" 2>&1)"; RC=$?; }
failing() { printf '%s\n' "$OUT" | sed -n 's/^\([0-9]*\) does not hold — .*/\1/p' | tr '\n' ' ' | sed 's/ $//'; }
# The cases of a table run a few at a time, each with its own state and clone: `start ID CHANGE [PATH that does not answer]`
# for each, `wait`, then `got ID` → OUT, RC.
start() {
  ( CLOUD_GH="$W/par/$1"; DIR="$CLOUD_GH/clone"; mkdir -p "$CLOUD_GH"; cp -R "$W/clone" "$DIR"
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
2|Step 1.55|merged by a bot|pr["merged_by"] = {"login": "helper[bot]", "type": "Bot"}
2|Step 1.55|GitHub does not say who merged it|pr["merged_by"] = None
2|Step 1.55|the pull request names the issue and does not declare it|pr["body"] = "see #7"
2|Step 1.55|merged into another branch|pr["base"]["ref"] = "release"
3|Step 0|an open checklist item|ic["body"] = ic["body"].replace("- [~] the old logs — deferred to a later issue", "- [ ] the old logs")
3|Step 0|a deferred item without a reason|ic["body"] = ic["body"].replace(" — deferred to a later issue", "")
6|Step 1.5|an open pull request names the issue|d["pulls"].insert(0, pull(10, "open", "Refs #7", "2" * 40, None))
8|Step 1.57|the change that was declared is not archived|ic["body"] = ic["body"].replace("no behaviour change", "change stop-crash")
9|Step 1.6|an item names a file that no commit changed|ic["body"] = ic["body"].replace("`crash.txt`", "`src/other.py`")
10|Step 3.8|no verify report|comments.remove(verify)
10|Step 3.8|the report is by a stranger|verify.update(author_association="NONE", user={"login": "stranger"})
10|Step 3.8|a newer report has a Blocking finding|comments.append(report("blocking", when="2026-02-01T20:00:00Z"))
10|Step 3.8|another reviewer than the cross-model seat is missing|comments[3] = report("process-gaps")
11|Step 3.8|somebody else commented on the issue after the merge|comments.append(note("still crashes", "user1", "NONE", "2026-02-03T00:00:00Z"))
11|Step 3.8|somebody else reviewed the pull request after the merge|d["reviews"]["9"] = [{"user": {"login": "user1"}, "submitted_at": "2026-02-03T00:00:00Z"}]
11|Step 3.8|the issue was opened again after the merge|d["events"]["7"] = [{"event": "reopened", "created_at": "2026-02-03T00:00:00Z"}]
ROWS
i=0; while IFS='|' read -r n step what change; do i=$((i + 1)); start "$i" "$change"; done < "$W/items"; wait
i=0; while IFS='|' read -r n step what change; do
  i=$((i + 1)); got "$i"
  assert_eq "item $n: $what" "1 [$n]" "$RC [$(failing)]"
  assert_eq "… the last line names the step" 1 "$(last | grep -c "^Close stopped: $step (item $n) — ")"
done < "$W/items"

# 4: the history is not whole. The semantic gate and the landing check read the same commits, so they do not hold either.
git clone -q --depth 1 "file://$W/o/r.git" "$W/shallow"; git -C "$W/shallow" remote set-url origin "$W/o/r.git"
cond_state; DIR="$W/shallow" ask; assert_eq "item 4: a shallow clone; 7 and 9 read the same history" "1 [4 7 9]" "$RC [$(failing)]"
assert_eq "… the last line names the step" 1 "$(last | grep -c '^Close stopped: Step 1 (item 4) — ')"
# 5: an attachment that no manifest of this container knows
cond_state 'issue["body"] += "\n![shot](https://github.com/user-attachments/assets/0aaaaaaa-1111-2222-3333-444444444444)\n"'
ask; assert_eq "item 5: an attachment, and no manifest in this container" "1 [5]" "$RC [$(failing)]"
REMOTE="" ask; refute_grep "… on the person's own machine that is today's 'nothing was handled'" "^5 does not hold" "$OUT"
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
got 101; assert_grep "… and the line says what belongs in the summary" "^10 holds — .*the cross-model seat did not review" "$OUT"

echo "close-conditions: what cannot be read does not hold"
cat > "$W/unread" <<'ROWS'
2|repos/o/r/pulls/9
11|repos/o/r/issues/7/events
11|repos/o/r/pulls/9/reviews
ROWS
i=200; while IFS='|' read -r want path; do i=$((i + 1)); start "$i" "" "$path"; done < "$W/unread"; wait
i=200; while IFS='|' read -r want path; do i=$((i + 1)); got "$i"; assert_eq "$path does not answer" "1 [$want]" "$RC [$(failing)]"; done < "$W/unread"
cond_state; echo repos/o/r/issues/7/comments > "$CLOUD_GH/fail"; ask
assert_eq "the comments of the issue do not answer: not one of the items that read them holds" "1 1" "$RC $(failing | grep -cE '^1 3 5 .*8 9 10 11$')"
rm -f "$CLOUD_GH/fail"

echo "close-conditions: what a person went past"
cond_state 'pr["merged_by"] = None'
WHO=1 ask --accepted 2; assert_eq "a person accepted item 2" "0 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^2 accepted — ')"
WHO=1 ask --accepted 11; assert_eq "one that nobody accepted still stops" "1 [2]" "$RC [$(failing)]"
ask --accepted 2; assert_eq "nobody attends the session: --accepted does not count" "1 [2]" "$RC [$(failing)]"
cond_state 'ic["body"] = ic["body"].replace("- [x] add", "- [ ] add"); d["pulls"].insert(0, pull(10, "open", "Refs #7", "2" * 40, None))'
WHO=1 ask --accepted 3,6,8; assert_eq "what always stopped the close cannot be accepted" "1 [3 6]" "$RC [$(failing)]"
cond_state; printf 'kind=security\nreason=r1\n' > "$IDD_CLOUD_HOLD"; WHO=1 ask --accepted 12; assert_eq "nor can a security hold" "1 [12]" "$RC [$(failing)]"; rm -f "$IDD_CLOUD_HOLD"

echo "close-conditions: the rest"
for bad in "--issue 7x" "--accepted 13" "--scrub-level none" "--nope 1"; do
  # shellcheck disable=SC2086
  OUT="$(python3 -I "$PLUGIN/scripts/close-conditions.py" --repo o/r --cwd "$W/clone" --summary none $bad 2>&1)"; assert_eq "usage: $bad" 2 "$?"; done
assert_eq "the pattern of a test file is the one of Step 1.6" \
  "$(sed -n "s/^TEST_FILE_RE='\(.*\)'.*/\1/p" "$PLUGIN/skills/idd-close/SKILL.md" | head -n 1)" \
  "$(sed -n 's/^TEST_FILE_RE = r"\(.*\)"$/\1/p' "$PLUGIN/scripts/close-conditions.py")"
print_summary "close-conditions (#918)"
