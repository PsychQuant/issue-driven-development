#!/usr/bin/env bash
# merge-and-close-contract suite (#392) — the three layers that state where
# /idd-all ends must agree: the idd-all skill, the idd-close skill, and the
# MANIFESTO doctrine (plus the batch reference). Before #392 all three said
# "stop at verified, never merge, never close"; the change moves the end to
# "clean verify → merge (or push) → /idd-close". A layer that still carries the
# old sentence contradicts the others, and the executor follows whichever one
# it reads last.
#
# The forbidden old sentences are matched as fixed strings assembled from parts,
# so this file never contains them whole (a scanner reading this file would
# otherwise find them here).

# No pipefail: assert_grep pipes the haystack into `grep -q`, and idd-all's
# SKILL.md is larger than a pipe buffer — grep exits at the first match, printf
# takes SIGPIPE, and under pipefail the pipeline reports 141, i.e. "not found".
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
ALL="$PLUGIN/skills/idd-all/SKILL.md"
CLOSE="$PLUGIN/skills/idd-close/SKILL.md"
MANI="$PLUGIN/MANIFESTO.md"
PORCH="$PLUGIN/references/parallel-orchestration.md"

read_file() { [ -f "$1" ] && cat "$1" || printf ''; }
section() { # file heading-prefix — the lines from the heading to the next heading of the same or higher level
  python3 - "$1" "$2" <<'EOF'
import sys, re
path, head = sys.argv[1], sys.argv[2]
try:
    lines = open(path, encoding="utf-8").read().splitlines()
except OSError:
    sys.exit(0)
level = len(head) - len(head.lstrip("#"))
out, on, fence = [], False, False
for line in lines:
    if re.match(r"^\s*(```|~~~)", line):
        fence = not fence
    m = None if fence else re.match(r"^(#+) ", line)
    if on and m and len(m.group(1)) <= level:
        break
    if line.startswith(head):
        on = True
    if on:
        out.append(line)
print("\n".join(out))
EOF
}
frontmatter_description() {
  python3 - "$1" <<'EOF'
import sys
try:
    text = open(sys.argv[1], encoding="utf-8").read()
except OSError:
    sys.exit(0)
parts = text.split("\n---\n", 1)
head = parts[0]
out, on = [], False
for line in head.splitlines():
    if line.startswith("description:"):
        on = True
        out.append(line)
        continue
    if on:
        if line and not line.startswith(" "):
            break
        out.append(line)
print("\n".join(out))
EOF
}

ALL_TXT=$(read_file "$ALL")
CLOSE_TXT=$(read_file "$CLOSE")
MANI_TXT=$(read_file "$MANI")
PORCH_TXT=$(read_file "$PORCH")

NEVER="永""不"; ALWAYS_NOT="永遠""不"; AC="auto-""close"; AM="auto-""merge"

echo "idd-all: close stage"
STAGE=$(section "$ALL" "### Phase 5c")
assert_grep "close stage heading exists" "Close stage" "$STAGE"
assert_grep "Step 0 task list has the close stage" 'TaskCreate(name="close_stage"' "$ALL_TXT"
assert_grep "close stage calls the verify gate" "verify-gate.py" "$STAGE"
assert_grep "guardrail: CI checks" "gh pr checks" "$STAGE"
assert_grep "guardrail: 15-minute wait for pending checks" "15" "$STAGE"
assert_grep "guardrail: auto-close trap scan" "Step 0.8" "$STAGE"
assert_grep "guardrail: squash with an explicit subject" "--subject" "$STAGE"
assert_grep "guardrail: squash with an explicit body" "--body" "$STAGE"
assert_grep "merge is a squash merge" "gh pr merge" "$STAGE"
assert_grep "direct-commit pushes the verified commit, not HEAD" "git push origin <sha>:refs/heads/<default>" "$STAGE"
assert_grep "close is invoked with the orchestrated directive" "ORCHESTRATED BY /idd-all" "$STAGE"
assert_grep "--review keeps the run at verified" "--review" "$STAGE"
assert_grep "--in-chain never merges" "--in-chain" "$STAGE"
assert_grep "meeting never merges" "meeting" "$STAGE"
assert_grep "a stopped close after a merge says so" "/idd-close #" "$STAGE"

echo "idd-all: the close stage runs in one helper process"
# The selector, the guardrails and the merge used to be inline bash split over
# several fences; a Stopped in one fence did not stop the next (#392 verify r1 #9).
# They now live in scripts/close-stage.py (its own suite: tests/close-stage/).
assert_grep "Phase 4 judges each round through close-stage.py gate" "close-stage.py\" gate" "$(section "$ALL" "### Phase 4")"
assert_grep "Phase 4 binds the gate to the current HEAD" "--sha \"\$HEAD_SHA\"" "$(section "$ALL" "### Phase 4")"
assert_grep "Phase 5c runs close-stage.py run" "close-stage.py\" run" "$STAGE"
assert_grep "Phase 5c runs it in the background, not split over calls" "run_in_background" "$STAGE"
assert_grep "Step 0.7 records the run state" "close-stage.py\" init" "$ALL_TXT"
refute_grep "no hard-coded issue number in the PR body template" "guardrails pass (#392)" "$ALL_TXT"
refute_grep "no hard-coded issue number in the idd-close directive" "close stage of #392" "$ALL_TXT"
assert_grep "idd-close is called with --repo" "#\$N\$GROUP_REFS --repo \$GITHUB_REPO" "$STAGE"

echo "idd-all: round-2 fixes stay in the text"
assert_grep "Step 0.7 passes --review as an explicit yes/no" '--review "$REVIEW_YN"' "$ALL_TXT"
assert_grep "Step 0.7 records the requested path" '--requested-path "$REQUESTED_PATH"' "$ALL_TXT"
assert_grep "Phase 4 pins verify to the whole branch" "--branch \$(git -C" "$ALL_TXT"
assert_grep "Phase 4 binds the gate to the merge-base range" '--base "$BASE_SHA"' "$(section "$ALL" "### Phase 4")"
assert_grep "Phase 5 reuses an already open PR" "reusing" "$ALL_TXT"
assert_grep "5c.3 confirms the close positively" "close-stage.py\" confirm-close" "$STAGE"
assert_grep "5c.2 calls /idd-close only after a merge or push" "merged|pushed" "$STAGE"
refute_grep "the ask prompt no longer promises no push" "stay on current branch + no push + no PR" "$ALL_TXT"
assert_grep "batch: direct-commit does not switch branches" "direct-commit** 的 batch 不切換 branch" "$ALL_TXT"
# #480: the change is archived on the branch in Step 3b.6, before verify, so the report no longer asks for an
# archive on the default branch after the merge (that reminder came in with #392).
refute_grep "Spectra-tier runs are not asked to archive after the merge (#480)" "/spectra-archive" "$(section "$ALL" "### Phase 6")"
assert_grep "… because Step 3b.6 already archived the change on the branch" "Step 3b.6 已經封存" "$(section "$ALL" "### Phase 6")"

echo "idd-all: round-3 fixes stay in the text"
assert_grep "Step 0.4 resets the previous run's state" 'close-stage.py" reset --cwd' "$ALL_TXT"
assert_grep "Step 0.7 refuses a missing issue number" "FATAL: Step 0.7: issue number is missing" "$ALL_TXT"
assert_grep "chain and --review runs keep the auto-detected verify range" 'VERIFY_ARGS="#$N$GROUP_REFS --cwd $CWD"' "$(section "$ALL" "### Phase 4")"
assert_grep "the close stage requires confirmed intent" "意圖沒有確認過" "$STAGE"
assert_grep "abort removes the run state" "close-stage.py reset --cwd" "$(section "$ALL" "## Failure Modes")"

echo "idd-all: fix loop and report"
P4=$(section "$ALL" "### Phase 4")
assert_grep "Phase 4 consults the verify gate each round" "verify-gate.py --expect-sha" "$P4"
assert_grep "Phase 4 fixes In-scope fix findings when unattended" "In-scope fix" "$P4"
P6=$(section "$ALL" "### Phase 6")
assert_grep "report starts with Done:" "Done:" "$P6"
assert_grep "report has an Undo: section" "Undo:" "$P6"
assert_grep "report names where it stopped" "Stopped:" "$P6"
assert_grep "undo reopens the issue" "gh issue reopen" "$P6"
assert_grep "undo reverts on the default branch" 'checkout --no-overwrite-ignore ${DEFAULT} && git -C ${CWD} fetch origin && git -C ${CWD} merge --ff-only --no-overwrite-ignore origin/${DEFAULT}' "$P6"
assert_grep "undo reverts the commit" 'revert ${MERGE_SHA}' "$P6"

echo "idd-all: description and old sentences"
DESC=$(frontmatter_description "$ALL")
assert_grep "description says a clean verify merges and closes" "verify 乾淨" "$DESC"
assert_grep "description states the meeting exception" "meeting" "$DESC"
refute_grep "no 'never auto-close' in idd-all" "${NEVER} ${AC}" "$ALL_TXT"
refute_grep "no 'never auto-close' (no space) in idd-all" "${NEVER}${AC}" "$ALL_TXT"
refute_grep "no 'never auto-merge PR' rule in idd-all" "${ALWAYS_NOT} ${AM}" "$ALL_TXT"
refute_grep "no 'always stop at verified' rule in idd-all" "永遠""停在 verified" "$ALL_TXT"
refute_grep "no terminal-phase requirement in idd-all" "Verify is the terminal phase ""regardless of mode" "$ALL_TXT"
refute_grep "Phase 0.5.1 no longer calls close irreversible" "擋的是不可逆的 ""close" "$ALL_TXT"
refute_grep "no 'never auto-invoke idd-close' in idd-all" "**${NEVER}**自動跑 \`/idd-close\`" "$ALL_TXT"

echo "idd-close: orchestrated directive"
ORCH=$(section "$CLOSE" "## Orchestrated close")
assert_grep "idd-close has an orchestrated section" "ORCHESTRATED BY /idd-all" "$ORCH"
for step in "Step 1.55" "Step 1.6" "Step 3.5" "Step 3.6" "Step 6.5"; do
  assert_grep "orchestrated defaults cover $step" "$step" "$ORCH"
done
assert_grep "without the directive nothing changes" "沒有收到指示" "$ORCH"
for step in "### Step 1.55" "### Step 1.6" "### Step 3.5" "### Step 3.6" "### Step 6.5"; do
  assert_grep "$step points to the orchestrated default" "ORCHESTRATED" "$(section "$CLOSE" "$step")"
done

echo "MANIFESTO: auto-merge doctrine"
AMS=$(section "$MANI" "### auto-merge 的合法性與限制")
assert_grep "auto-merge section keeps 'verify is the gate'" "verify is the gate" "$AMS"
assert_grep "auto-merge section adds the reversible/traceable reason" "traceable" "$AMS"
assert_grep "auto-merge section points to #392" "#392" "$AMS"
refute_grep "auto-merge section no longer hands auto-merge to #37" "由 #37 處理" "$AMS"
refute_grep "auto-merge section no longer keeps the never-merge rule" "${ALWAYS_NOT} ${AM}" "$AMS"
refute_grep "auto-merge section no longer says idd-all does not auto-merge" "預設**不**做 ${AM}" "$AMS"
VGS=$(section "$MANI" "### \`verify-gated\`")
assert_grep "verify-gated section names merge and close" "close" "$VGS"

echo "parallel-orchestration: batch end state"
refute_grep "batch reference no longer stops at verified" "5. Stop at verified." "$PORCH_TXT"
assert_grep "batch reference merges and closes each issue" "merge" "$(section "$PORCH" "## How \`idd-all\` multi-issue mode")"
assert_grep "batch reference updates the default branch between issues" "--ff-only" "$PORCH_TXT"

echo "2026-11-10 decisions (#392 comments 6761657951, 6761899504)"
VERIFY="$PLUGIN/skills/idd-verify/SKILL.md"
VERIFY_TXT=$(read_file "$VERIFY")
P4N=$(section "$ALL" "### Phase 4: Verify Loop")
assert_grep "the CI guardrail runs the local CI gate on the verified commit" "idd-ci-gate.sh run --commit <verified sha>" "$STAGE"
assert_grep "remote checks are waited for only in remote mode" "\`ci.mode\` 是 \`remote\`" "$STAGE"
assert_grep "with a local pass, failed remote checks are reported" "remote_ci_failed" "$STAGE"
# spectra-scenario: idd-pr-hitl-modes / A merge past a check that never started
assert_grep "the run report says that a check did not start, with the reason, and not that it failed (#888)" 'did not start (${reason GitHub gives})' "$(section "$ALL" "### Phase 6")"
assert_grep "… and that the local CI gate decided in its place" "the local CI gate decided instead and passed" "$(section "$ALL" "### Phase 6")"
assert_grep "the CI guardrail says when the local CI gate stands in for remote checks" "idd-ci-gate.sh run --mode local" "$STAGE"
assert_grep "… and that every check run of the commit is read, not only the newest of each check" "filter=all" "$STAGE"
assert_grep "the run report names the jobs skipped beside one that did not start" "skipped, perhaps because of that" "$(section "$ALL" "### Phase 6")"
assert_grep "the tier does not decide the merge" "tier 是哪一個" "$STAGE"
refute_grep "no stop for an unattended Plan or Spectra run" "plan 或設計沒有人核准" "$ALL_TXT"
assert_grep "Proposed Corrections do not stop the merge" "proposed_corrections" "$STAGE"
refute_grep "no stop for unanswered Proposed Corrections" "列了 Proposed Corrections，而之後沒有 Decision comment 回應它 |" "$ALL_TXT"
assert_grep "an open clarity question is read wherever GitHub shows it" "不論它在哪個標題下" "$STAGE"
assert_grep "Phase 4 states what clean means" "In-scope fix 只剩 LOW／INFO／P3" "$P4N"
assert_grep "Phase 4 does not change the branch for LOW findings" "不為它們改 branch" "$P4N"
assert_grep "Phase 4 files the LOW findings as one issue" "合成一張" "$P4N"
assert_grep "the run report lists what the merge left open" "low_in_scope" "$(section "$ALL" "### Phase 6")"
assert_grep "Phase 4.5 says the close stage runs the gate again" "再跑一次這個閘門" "$(section "$ALL" "### Phase 4.5")"
assert_grep "publishing detection is a named limit" "發佈偵測是清單" "$STAGE"
assert_grep "idd-verify: the report states its reviewers" "R / T reviewers completed" "$VERIFY_TXT"
assert_grep "idd-verify: no other line starts with a verdict word or a class" "其他行、標題、粗體標籤都不要以這些字開頭" "$VERIFY_TXT"
assert_grep "idd-verify: a Severity table needs an Action column" "有 \`Severity\` 欄的表一定要有 \`Action\` 欄" "$VERIFY_TXT"
assert_grep "idd-verify: the follow-up record is its own comment" "不編輯 verify report" "$VERIFY_TXT"
assert_grep "MANIFESTO: the tier is not on the intent list" "tier 不在此列" "$MANI_TXT"
assert_grep "MANIFESTO: the CI guardrail is the local CI gate" "idd-ci-gate.sh" "$MANI_TXT"

# 權限 (2026-11-10): the skill itself states which outward actions it runs without asking
PERM="$(section "$ALL" "## 權限")"
assert_grep "idd-all has a permissions section based on Foresay's reversible" "Foresay 的 \`reversible\`" "$PERM"
assert_grep "permissions: an action on neither table is asked about first" "不在表上的對外動作一律先問" "$PERM"
assert_grep "permissions: opening the PR is on the runs-and-reports table, behind pr-check" "\`close-stage.py pr-check\` 回 \`open\`" "$PERM"
assert_grep "permissions: opening the PR names its undo" "gh pr close" "$PERM"
assert_grep "permissions: publishing is asked about first" "gh release" "$PERM"
assert_grep "permissions: the person's own stricter rules win" "以他的規則為準" "$PERM"
P5="$(section "$ALL" "### Phase 5: ")"
assert_grep "Phase 5 asks pr-check before opening the PR" "close-stage.py\" pr-check" "$P5"
assert_grep "Phase 5 prints the undo of the PR it opened" "Undo: gh pr close" "$P5"
assert_grep "Phase 5 does not open the PR when pr-check says ask" "PR not opened" "$P5"

# verify round 8
FRONT="$(sed -n '1,12p' "$ALL")"
refute_grep "the description does not say an unattended Plan or Spectra run stops" "unattended 跑了 Plan" "$FRONT"
refute_grep "the description does not limit closing to the Simple tier" "unattended 的 Simple tier 跑到 closed" "$FRONT"
assert_grep "the description says the tier does not matter" "tier 是哪一個不影響" "$FRONT"
assert_true "Phase 5 asks pr-check before it edits an existing PR" '[ "$(printf "%s\n" "$P5" | grep -n "pr-check --cwd" | head -1 | cut -d: -f1)" -lt "$(printf "%s\n" "$P5" | grep -n "gh-egress.sh. pr-edit " | head -1 | cut -d: -f1)" ]'
assert_grep "Phase 5 neither opens nor changes a PR when pr-check says ask" "PR not opened or changed" "$P5"
assert_grep "Phase 5 stops when the push fails" "git push failed — no PR opened" "$P5"
assert_grep "Phase 5 sets the title in the same block" 'PR_TITLE="' "$P5"
assert_grep "Phase 5 opens the PR against the branch it checked" 'base="$DEFAULT_BRANCH"' "$P5"
assert_grep "permissions: refreshing the PR body is on the table" "續跑時更新它的正文" "$PERM"
assert_grep "permissions: a PR in someone else's repository is asked about first" "開到別人的 repo 的 PR" "$PERM"
assert_grep "permissions: the local PR path is unattended" "本機的 PR path 一律是 unattended" "$PERM"
assert_grep "permissions: an attended cloud run neither opens nor changes a PR that pr-check asks about (#416)" '雲端的 `(PR, attended)` 也照這樣做' "$PERM"
assert_grep "the local CI gate has its own time limit" "ci.timeout_seconds" "$(section "$ALL" "### Phase 5c")"

# ── #644: the close stage deletes the run's merged branch ──
echo "idd-all: the merged branch"
# spec-example: idd-pr-hitl-modes / Phase 5c runs delete-branch after the close attempt
DB_AT=$(printf '%s\n' "$STAGE" | grep -n -F 'close-stage.py" delete-branch' | head -1 | cut -d: -f1)
CC_AT=$(printf '%s\n' "$STAGE" | grep -n -F 'close-stage.py" confirm-close' | head -1 | cut -d: -f1)
assert_true "Phase 5c runs delete-branch after confirm-close" '[ -n "$DB_AT" ] && [ -n "$CC_AT" ] && [ "$DB_AT" -gt "$CC_AT" ]'
assert_grep "Phase 5c has a step for the branch" "#### 5c.4" "$STAGE"
assert_grep "… which runs when the result is merged, whether or not the close finished" "不論結案有沒有完成" "$STAGE"
refute_grep "the merge row no longer says the branch is not deleted" "，不刪 branch；merge 後重讀" "$STAGE"
assert_grep "Step 0.7 passes --merged-branch to init" '--merged-branch "$MERGED_BRANCH"' "$(section "$ALL" "#### Step 0.7")"
assert_grep "5c.4 runs only when the helper's result is merged" '結果是 `"merged"` 時才做' "$STAGE"
assert_grep "5c.4: the checkout and the fast-forward overwrite no untracked file" "--no-overwrite-ignore" "$STAGE"
refute_grep "5c.4: the limit about ignored files is gone" "被忽略、而預設 branch 有追蹤的檔會被覆寫" "$STAGE"
assert_grep "5c.4: another open pull request keeps the remote branch" "別的 open PR" "$STAGE"
assert_grep "5c.4: an origin that is not the repository keeps both" '不是 `github.com/<repo>` → 兩條都保留' "$STAGE"
assert_grep "5c.4: a symbolic ref is kept" "symbolic ref" "$STAGE"
assert_grep "Phase 6: without the outcome in the result record, the printed line is used" "result_file" "$P6"
assert_grep "Phase 6: a usage error of delete-branch is reported" "以 64 結束" "$P6"
assert_grep "Phase 6: a result record that cannot be read is reported" "讀不到結果檔" "$P6"
assert_grep "Phase 6: after a stopped close, Next follows now_on and default_updated" '`Next:` 照 `branch_cleanup` 的 `now_on` 與 `default_updated` 寫' "$P6"
assert_grep "Phase 6: … on the default branch and up to date: /idd-close reads the squash commit there" '`default_updated` 是 `true` 時，寫明 clone 已經在預設 branch，之後的 `/idd-close #N` 讀到的是那裡的 squash commit' "$P6"
assert_grep "Phase 6: … otherwise: first the commands that bring the default branch up" '先給 `git -C ${CWD} checkout --no-overwrite-ignore ${DEFAULT} && git -C ${CWD} fetch origin && git -C ${CWD} merge --ff-only --no-overwrite-ignore origin/${DEFAULT}`，再給 `/idd-close #N`' "$P6"
assert_grep "Phase 6: … and says what a diverged default branch needs" '本機的預設 branch 與 `origin` 分岔時這一步會失敗' "$P6"
assert_grep "Phase 6: a remote branch recorded as unknown is reported as not confirmed" 'deletion not confirmed — <reason>' "$P6"
# #890: the words Phase 6 looks for are the ones close-stage.py writes
assert_grep "Phase 6: Next asks whether to merge without the cross-model seat, and names how" '`Stopped:` 的 reason 有 `a person may decide to merge without that seat` 時（只差跨模型那一席，#890），`Next:` 不寫成手動 merge' "$P6"
assert_grep "close-stage.py writes those words" 'a person may decide to merge without that "' "$(cat "$PLUGIN/scripts/close-stage.py")"
assert_grep "Phase 6: a side left as deleting is reported as interrupted" '那一邊寫 `deletion interrupted`，還原指令照 `restore` 列，`Next:` 寫明再跑一次 5c.4 的區塊' "$P6"
assert_grep "Phase 6: … in both cases: the run's commits are at the pull request's head" '兩種情況都寫明這次 run 的 commit 在 PR 的 head' "$P6"
refute_grep "Phase 6: the sentence that said the clone is always on the default branch is gone" '`Next:` 另外寫明：clone 已經在預設 branch' "$P6"
refute_grep "5c.4: no longer says the clone is always on the default branch after a deletion" '所以刪除之後 clone 在預設 branch 上' "$STAGE"
refute_grep "no example restores a branch by pushing the local ref" 'push origin refs/heads/' "$ALL_TXT"
assert_grep "5c.4: the restore commands are for the run's clone" '還原指令要在這次 run 的 clone 裡執行' "$STAGE"
refute_grep "the abort list no longer says the branch is never deleted" "- branch 不刪除(保留進度,user 可繼續)" "$ALL_TXT"
assert_grep "the abort list: after a merge, 5c.4 runs before the cleanup" "已經合併的 run 先跑完 5c.4" "$ALL_TXT"
assert_grep "Step 0.2 prints what the run does with its branch" "→ Merged branch: " "$ALL_TXT"
assert_grep "Phase 6 Done: has a line for the branch" 'branch ${BRANCH}: remote ' "$P6"
assert_grep "Phase 6 Undo: lists the restore commands of the result record" "branch_cleanup.restore" "$P6"
assert_grep "the Failure Modes table has the kept-branch row" "delete-branch" "$(section "$ALL" "## Failure Modes")"

# spec-example: idd-pr-hitl-modes / which actions idd-all runs and reports, and which it asks about
# Every row of the Example: which table the action is on, and its undo or the reason it cannot be undone.
ASK_AT=$(printf '%s\n' "$PERM" | grep -n -F '**先問人**' | head -1 | cut -d: -f1)
assert_true "permissions: the section has the asks-first table" '[ -n "$ASK_AT" ]'
perm_row() { printf '%s\n' "$PERM" | grep -F -- "$1" | head -1; }
perm_check() { # name, the start of the row, run|ask, a text the row must hold
  local at; at=$(printf '%s\n' "$PERM" | grep -n -F -- "$2" | head -1 | cut -d: -f1)
  if [ -z "$at" ] || [ -z "$ASK_AT" ]; then fail "permissions: $1 has a row" "no row starts with: $2"; return; fi
  if [ "$3" = run ]; then
    if [ "$at" -lt "$ASK_AT" ]; then pass "permissions: $1 is on the runs-and-reports table"; else fail "permissions: $1 is on the runs-and-reports table" "row $at is below the asks-first heading ($ASK_AT)"; fi
  else
    if [ "$at" -gt "$ASK_AT" ]; then pass "permissions: $1 is on the asks-first table"; else fail "permissions: $1 is on the asks-first table" "row $at is above the asks-first heading ($ASK_AT)"; fi
  fi
  assert_grep "permissions: $1: the row holds: $4" "$4" "$(perm_row "$2")"
}
perm_check "records on the issue" '| 建 issue、留言、改自己的 issue 正文、設 label、baseline tag' run '編輯或刪除那一筆'
perm_check "pushing the run's branch" '| 推這次 run 的 branch' run '刪掉遠端 branch'
assert_grep "permissions: pushing the run's branch: not the default branch, no --force" '不是預設 branch、不帶 `--force`' "$(perm_row '| 推這次 run 的 branch')"
perm_check "opening the pull request or refreshing its body" '| 開這次 run 的 PR，或續跑時更新它的正文' run 'gh pr close <N>'
assert_grep "permissions: opening the pull request: the earlier body stays in the edit history" '編輯紀錄' "$(perm_row '| 開這次 run 的 PR，或續跑時更新它的正文')"
perm_check "squash-merge, push on the default branch and /idd-close" '| squash-merge、在預設 branch 推送、`/idd-close`' run '`git revert`、`gh issue reopen`'
perm_check "deleting the run's merged branch" '| 刪除這次 run 已合併的 branch' run 'git push origin <head commit>:refs/heads/<branch>'
assert_grep "permissions: deleting the run's merged branch: the fetch that brings the local branch back" 'git fetch origin refs/pull/<P>/head:refs/heads/<branch>' "$(perm_row '| 刪除這次 run 已合併的 branch')"
assert_grep "permissions: deleting the run's merged branch: the pull request is MERGED" 'PR 是 `MERGED`' "$(perm_row '| 刪除這次 run 已合併的 branch')"
assert_grep "permissions: deleting the run's merged branch: the tip of the branch it deletes is the pull request's head" '要刪的那一條 tip 等於 PR 的 head' "$(perm_row '| 刪除這次 run 已合併的 branch')"
assert_grep "permissions: deleting the run's merged branch: no other open PR, for the remote branch" '遠端那一條另外要沒有別的 open PR 用到它' "$(perm_row '| 刪除這次 run 已合併的 branch')"
assert_grep "permissions: deleting the run's merged branch: only when no other open pull request uses it" '沒有別的 open PR 用到' "$(perm_row '| 刪除這次 run 已合併的 branch')"
refute_grep "permissions: deleting the run's merged branch: the undo no longer pushes the local branch" 'refs/heads/<branch>:refs/heads/<branch>' "$PERM"
perm_check "a pull request pr-check asks about" '| `pr-check` 回 `ask` 的 PR' ask '通知送出去就收不回'
perm_check "a pull request in another repository" '| 開到別人的 repo 的 PR' ask '對方已經看到'
assert_grep "permissions: a pull request in another repository: the skill has no step that does it" '這個 skill 不會做這件事' "$(perm_row '| 開到別人的 repo 的 PR')"
perm_check "text that did not pass the privacy self-review" '| 內文沒過隱私自審的任何對外動作' ask '公開出去的內容收不回'
perm_check "deleting any other branch, or --force" '| 刪除其他的 branch' ask '`--force`'
assert_grep "permissions: deleting any other branch: a branch another open pull request uses is one of them" '還有別的 open PR 用到它' "$(perm_row '| 刪除其他的 branch')"
assert_grep "permissions: deleting any other branch: a closed or moved pull request stays that way" '復原不了' "$(perm_row '| 刪除其他的 branch')"
perm_check "publishing" '| 發布：`gh release`、marketplace 同步、baseline 以外的 tag' ask '已經到使用者手上'
perm_check "merge and close in a run that carries --review" '| 帶 `--review` 的 run 的合併與結案' ask '由人做'
refute_grep "permissions: the old row that asked about every branch deletion is gone" '| 刪除 branch、`--force` |' "$PERM"

# spec-example: idd-pr-hitl-modes / Phase 5c.4 calls delete-branch only for a merged result
# The block is run, not read: with a close-stage.py that only records how it was called.
command -v zsh >/dev/null 2>&1 || fail "5c.4: zsh is installed (the block is checked under bash and zsh)" "zsh not found"
DBW=$(mktemp -d "${TMPDIR:-/tmp}/idd-5c4-XXXXXX")
awk '$0 == "# <<< delete-branch" {f=0} f {print} $0 == "# >>> delete-branch" {f=1}' "$ALL" > "$DBW/block.sh"
assert_true "5c.4: SKILL.md marks the block (# >>> delete-branch … # <<< delete-branch)" '[ -s "$DBW/block.sh" ]'
assert_eq "5c.4: exactly one start line and one end line" "1 1" "$(grep -c '^# >>> delete-branch$' "$ALL") $(grep -c '^# <<< delete-branch$' "$ALL")"
mkdir -p "$DBW/plugin/scripts" "$DBW/clone/.claude/.idd/state"
cat > "$DBW/plugin/scripts/close-stage.py" <<'STUB'
import sys
open(sys.argv[0] + ".calls", "a").write(" ".join(sys.argv[1:]) + "\n")
print('{"status": "done"}')
STUB
RES_5C4="$DBW/clone/.claude/.idd/state/idd-all-result-7.json"
run_5c4() { # shell, issue number → OUT_5C4 (what the block printed), CALLS_5C4 (how close-stage.py was called)
  rm -f "$DBW/plugin/scripts/close-stage.py.calls"
  OUT_5C4=$("$1" -c 'N=$1; CWD=$2; GITHUB_REPO=o/r; CLAUDE_PLUGIN_ROOT=$3; . "$4"' _ "$2" "$DBW/clone" "$DBW/plugin" "$DBW/block.sh" 2>&1)
  CALLS_5C4=$(cat "$DBW/plugin/scripts/close-stage.py.calls" 2>/dev/null || true)
}
if [ -s "$DBW/block.sh" ]; then
  for sh in bash zsh; do
    command -v "$sh" >/dev/null 2>&1 || continue
    printf '{"status": "merged"}' > "$RES_5C4"; run_5c4 "$sh" 7
    assert_eq "5c.4 under $sh: a merged result calls delete-branch once, with the clone, the repository and the issue" "delete-branch --cwd $DBW/clone --repo o/r --issue 7" "$CALLS_5C4"
    assert_grep "5c.4 under $sh: a merged result: the block prints the exit code" "delete-branch exit: 0" "$OUT_5C4"
    for st in pushed stopped; do
      printf '{"status": "%s"}' "$st" > "$RES_5C4"; run_5c4 "$sh" 7
      assert_eq "5c.4 under $sh: a $st result does not call delete-branch" "" "$CALLS_5C4"
      assert_grep "5c.4 under $sh: a $st result: the line names the status" "result status: $st" "$OUT_5C4"
      assert_grep "5c.4 under $sh: a $st result: the run merged no pull request" "merged no pull request" "$OUT_5C4"
    done
    printf '{}' > "$RES_5C4"; run_5c4 "$sh" 7
    assert_eq "5c.4 under $sh: a result without a status does not call delete-branch" "" "$CALLS_5C4"
    assert_grep "5c.4 under $sh: a result without a status: the run merged no pull request" "merged no pull request" "$OUT_5C4"
    rm -f "$RES_5C4"; run_5c4 "$sh" 7
    assert_eq "5c.4 under $sh: no result file does not call delete-branch" "" "$CALLS_5C4"
    assert_grep "5c.4 under $sh: no result file: no result record could be read" "no readable close-stage result" "$OUT_5C4"
    printf 'not json' > "$RES_5C4"; run_5c4 "$sh" 7
    assert_eq "5c.4 under $sh: a result that is not JSON does not call delete-branch" "" "$CALLS_5C4"
    assert_grep "5c.4 under $sh: a result that is not JSON: no result record could be read" "no readable close-stage result" "$OUT_5C4"
    : > "$RES_5C4"; run_5c4 "$sh" 7
    assert_eq "5c.4 under $sh: an empty result file does not call delete-branch" "" "$CALLS_5C4"
    assert_grep "5c.4 under $sh: an empty result file: no result record could be read" "no readable close-stage result" "$OUT_5C4"
    printf '{"status": "merged"} and text that is not JSON' > "$RES_5C4"; run_5c4 "$sh" 7
    assert_eq "5c.4 under $sh: a merged record followed by text that is not JSON does not call delete-branch" "" "$CALLS_5C4"
    assert_grep "5c.4 under $sh: a merged record followed by text that is not JSON: no result record could be read" "no readable close-stage result" "$OUT_5C4"
    printf '{"status": "merged"}' > "$RES_5C4"; run_5c4 "$sh" 7x
    assert_eq "5c.4 under $sh: an issue number that is not numeric does not call delete-branch" "" "$CALLS_5C4"
    assert_grep "5c.4 under $sh: an issue number that is not numeric: the block says so" "not numeric" "$OUT_5C4"
  done
fi
# #890: the block of 5c.2 is run as well: what /idd-close is told about a merge by decision
awk '/^#### 5c\.2 /{at=1} at && /^```$/{exit} f{print} at && /^```bash$/{f=1}' "$ALL" > "$DBW/args.sh"
assert_true "5c.2: the block is found" '[ -s "$DBW/args.sh" ]'
for sh in bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || continue
  args_5c2() { printf '%s' "$1" > "$RES_5C4"; ARGS_5C2=$(CLAUDE_PLUGIN_ROOT="$PLUGIN" "$sh" -c 'N=7; CWD=$1; GITHUB_REPO=o/r; . "$2"' _ "$DBW/clone" "$DBW/args.sh" 2>&1); }
  args_5c2 '{"status": "merged", "merged_by_decision": {"set_aside": ["the missing cross-model seat"], "without_cross_model": "cross-model probe: the quota is used up"}}'
  assert_grep "5c.2 under $sh: a merge by decision is said, with what was set aside" '"set_aside":["the missing cross-model seat"]' "$ARGS_5C2"
  assert_grep "5c.2 under $sh: … and that no cross-model reviewer took part" "No cross-model reviewer took part in that verify" "$ARGS_5C2"
  args_5c2 '{"status": "merged", "merged_by_decision": {"set_aside": ["the coverage line"]}}'
  refute_grep "5c.2 under $sh: another decision says nothing about that seat" "No cross-model reviewer" "$ARGS_5C2"
  args_5c2 '{"status": "merged"}'
  refute_grep "5c.2 under $sh: a merge without a decision names none" "maintainer decided" "$ARGS_5C2"
done
rm -rf "$DBW"

# #481 r7 #19: the PR body promises a merge only for a report the close stage accepts (the gate's own `settled`)
assert_grep "Phase 5 asks the gate whether anything is left for a person before it promises a merge" '.settled' "$(sed -n '/^### Phase 5:/,/^### Phase 5c/p' "$PLUGIN/skills/idd-all/SKILL.md")"

# ── #914: several issues in one pull request ──
echo "idd-all: --one-pr"
# spectra-scenario: idd-all-issue-group / The later steps know every issue / what each step is given
GROUP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/merge-contract-XXXXXX") || exit 1; trap 'rm -rf "$GROUP_DIR"' EXIT
mkdir -p "$GROUP_DIR/.claude/.idd/state"
echo '{"issue": 80, "group": [82, 8]}' > "$GROUP_DIR/.claude/.idd/state/idd-all-run-80.json"
echo '{"issue": 5}' > "$GROUP_DIR/.claude/.idd/state/idd-all-run-5.json"
echo '{"status": "merged", "group": [82, 8]}' > "$GROUP_DIR/.claude/.idd/state/idd-all-result-80.json"
echo '{"status": "merged"}' > "$GROUP_DIR/.claude/.idd/state/idd-all-result-5.json"
given() { # section  the lines of its blocks to run, as a pattern  variable  issue → the first line of that variable, as the lines of the skill make it
  { echo 'abort() { echo "ABORT: $*" >&2; exit 1; }'; section "$ALL" "$1" | grep -E "$2" | sed 's/ --branch .*$/"/; s/$(cat <<EOF$//'; } > "$GROUP_DIR/lines.sh"
  N="$4" CWD="$GROUP_DIR" GITHUB_REPO=o/r CLAUDE_PLUGIN_ROOT="$PLUGIN" bash -c '. "$1"; eval "printf %s \"\$$2\"" | head -n 1' _ "$GROUP_DIR/lines.sh" "$3" 2>"$GROUP_DIR/err" || echo "stopped $?"
}
P3='^(GROUP_REFS=|IMPL_ARGS="#)'; P4='^ *(RUN_STATE=|GROUP_REFS=|VERIFY_ARGS="#)'; P5='^  (GROUP_REFS=|P5_GROUP=|P5_WHAT=)'
assert_eq "implement is given every issue, the main one first" "#80 #82 #8 --cwd $GROUP_DIR" "$(given "### Phase 3a" "$P3" IMPL_ARGS 80)"
assert_eq "… and a run without a group its own issue alone" "#5 --cwd $GROUP_DIR" "$(given "### Phase 3a" "$P3" IMPL_ARGS 5)"
impl_args() { # issue → everything Phase 3a hands to idd-implement before the open findings and the mode
  section "$ALL" "### Phase 3a" | sed -n '/^GROUP_REFS=/,/^OPEN_VERIFY=/p' | grep -v '^OPEN_VERIFY=' > "$GROUP_DIR/lines.sh"
  N="$1" CWD="$GROUP_DIR" PATH_AXIS=PR CLAUDE_PLUGIN_ROOT="$PLUGIN" bash -c '. "$1"; printf "%s\n" "$IMPL_ARGS"' _ "$GROUP_DIR/lines.sh"
}
# the close stage knows by the end of the subject alone whose work a commit is, so each place that says how to write one says it
assert_grep "implement is told how the subject of a commit for another issue ends" 'like (#80, #M), with nothing after it' "$(impl_args 80)"
refute_grep "… and a run without a group is not" '#M' "$(impl_args 5)"
assert_grep "… and so is the step that repairs what the verify found" '(#$N, #M)' "$(section "$ALL" "### Phase 4: Verify Loop")"
assert_grep "… batch-and-cluster.md says it beside the Refs line" 'ends with `(#80, #82)`' "$(section "$PLUGIN/references/batch-and-cluster.md" "### Commits")"
assert_grep "… and issue-group.md in its table" '以 `(#80, #82)` 結尾' "$(grep '^| commit |' "$PLUGIN/references/issue-group.md")"
assert_eq "verify is given every issue, the main one first" "#80 #82 #8 --cwd $GROUP_DIR" "$(given "### Phase 4: Verify Loop" "$P4" VERIFY_ARGS 80)"
assert_eq "… and a run without a group its own issue alone" "#5 --cwd $GROUP_DIR" "$(given "### Phase 4: Verify Loop" "$P4" VERIFY_ARGS 5)"
assert_eq "the pull request declares the others" ", #82, #8" "$(given "### Phase 5: Push" "$P5" P5_GROUP 80)"
assert_eq "… and none without a group" "" "$(given "### Phase 5: Push" "$P5" P5_GROUP 5)"
assert_eq "a person who merges it is told to close every issue of it" "every issue of the first line" "$(given "### Phase 5: Push" "$P5" P5_WHAT 80)"
assert_eq "… and in a run without a group this issue, as before" "this issue" "$(given "### Phase 5: Push" "$P5" P5_WHAT 5)"
assert_grep "… in the sentence of the pull request" 'after merge, run /idd-close to finalize ${P5_WHAT} (this run carries --review' "$(section "$ALL" "### Phase 5: Push")"
# a record that cannot be read, or a lost value, is not "no other issue"
echo '{"issue": 81, "group": null}' > "$GROUP_DIR/.claude/.idd/state/idd-all-run-81.json"
for n in 81 ""; do
  assert_eq "a group that cannot be read (issue '$n'): implement stops" "stopped 1" "$(given "### Phase 3a" "$P3" IMPL_ARGS "$n")"
  assert_eq "… verify stops" "stopped 1" "$(given "### Phase 4: Verify Loop" "$P4" VERIFY_ARGS "$n")"
  assert_eq "… no pull request is made" "stopped 1" "$(given "### Phase 5: Push" "$P5" P5_GROUP "$n")"
done
refute_grep "no step reads the group in a way that turns a broken record into no group" '.group // []' "$ALL_TXT"
refute_grep "… or a lost variable" 'GROUP_ISSUES:-none' "$ALL_TXT"
assert_eq "every Next: that hands a pull request to a person names every issue of it" "0 3" \
  "$(section "$ALL" "### Phase 6" | grep 'Next: ' | grep 'PR' | grep -v 'one line for the human' | grep '/idd-close #${N}' | grep -vc '#${N}${GROUP_REFS}') $(section "$ALL" "### Phase 6" | grep -o '/idd-close #${N}${GROUP_REFS}' | wc -l | tr -d ' ')"
assert_grep "… on the line of the main issue" 'Refs #${N}${P5_GROUP}' "$(section "$ALL" "### Phase 5: Push")"
closing() { # issue → the first line of what /idd-close is called with
  section "$ALL" "#### 5c.2" | awk '/^```bash/ {f = 1; next} /^```/ {f = 0} f' > "$GROUP_DIR/lines.sh"
  N="$1" CWD="$GROUP_DIR" GITHUB_REPO=o/r CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$GROUP_DIR/lines.sh" 2>/dev/null | head -n 1
}
assert_eq "/idd-close is given every issue" "#80 #82 #8 --repo o/r" "$(closing 80)"
assert_eq "… and a run without a group its own issue alone" "#5 --repo o/r" "$(closing 5)"
echo '{"status": "merged", "group": ""}' > "$GROUP_DIR/.claude/.idd/state/idd-all-result-81.json"
assert_eq "… and nothing is closed on a result whose group cannot be read" "" "$(closing 81)"
step07() { # the value of GROUP_ISSUES  init's exit code → the exit code of Step 0.7 and what it printed
  section "$ALL" "#### Step 0.7" | awk '/^```bash/ {f = 1; next} /^```/ {f = 0} f' > "$GROUP_DIR/lines.sh"
  mkdir -p "$GROUP_DIR/p/scripts/lib" "$GROUP_DIR/bin"; cp "$PLUGIN/scripts/lib/unattended-state.sh" "$GROUP_DIR/p/scripts/lib/"; mkdir -p "$GROUP_DIR/x/.claude/.idd/state"; echo '{}' > "$GROUP_DIR/x/.claude/.idd/state/unattended.json"
  echo 'idd_is_cloud_session() { return 0; }' > "$GROUP_DIR/p/scripts/lib/cloud-session.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'case " $* " in *" init "*) printf "%s\n" "$*" >> "$GROUP_DIR/log"; exit "$INIT_RC" ;; esac' > "$GROUP_DIR/bin/python3"
  printf '#!/usr/bin/env bash\necho main\n' > "$GROUP_DIR/bin/gh"; chmod +x "$GROUP_DIR/bin/python3" "$GROUP_DIR/bin/gh"; : > "$GROUP_DIR/log"
  OUT=$(export GROUP_DIR INIT_RC="$2"; N=80 CWD="$GROUP_DIR/x" GITHUB_REPO=o/r PATH_AXIS=PR REQUESTED_PATH=PR INTERACTION=unattended BRANCH=idd/80-x REVIEW_YN=no IN_CHAIN_YN=no \
    STOP_MODE=none MERGED_BRANCH=delete GROUP_ISSUES="$1" CLAUDE_PLUGIN_ROOT="$GROUP_DIR/p" PATH="$GROUP_DIR/bin:$PATH" bash "$GROUP_DIR/lines.sh" 2>&1); RC=$?
  MARK=$([ -e "$GROUP_DIR/x/.claude/.idd/state/unattended.json" ] && echo marked || echo clear)
}
step07 "82 8" 0; assert_eq "Step 0.7 records the other issues" "0|1" "$RC|$(grep -c -- '--group 82 8' "$GROUP_DIR/log")"
step07 "82 8" 64; assert_eq "… and stops when they could not be recorded, and leaves no unattended marker" "3|1|clear" "$RC|$(printf '%s\n' "$OUT" | grep -c '^Stopped: Step 0.7: init exited 64')|$MARK"
step07 none 64; assert_eq "… while a run without a group goes on without a run state, as before" "0|0|marked" "$RC|$(printf '%s\n' "$OUT" | grep -c '^Stopped')|$MARK"
step07 "" 0; assert_eq "a lost list of the other issues is no run of one issue: the block asks for the value, and init is not called" "1|1|0|marked" "$RC|$(printf '%s\n' "$OUT" | grep -c '^FATAL: Step 0.7: GROUP_ISSUES is missing')|$(grep -c . "$GROUP_DIR/log")|$MARK"
for others in none 82; do
  step07 "$others" 5; assert_eq "the branch has work for an issue this run does not name (others: $others): stops before any work" "3|1|clear" "$RC|$(printf '%s\n' "$OUT" | grep -c '^Stopped: Step 0.7: the branch has commits')|$MARK"
done
step07 "82 8" 4; assert_eq "a directory of a rest run is left as it is" "4|marked" "$RC|$MARK"
step07 "82 8" 3; assert_eq "what an earlier run left and cannot be settled: the group stops, without a marker" "3|1|clear" "$RC|$(printf '%s\n' "$OUT" | grep -c '^Stopped: Step 0.7')|$MARK"
step07 none 3; assert_eq "… and a run without a group as before" "3|1|marked" "$RC|$(printf '%s\n' "$OUT" | grep -c '^Stopped: Step 0.7')|$MARK"
# what a stopped group leaves: the branch duties of an abort and the text of the group say the same
assert_grep "only a branch this run made, without commits, may go" "這次 run 在 Step 0.5 新建、沒有任何 commit" "$(section "$ALL" "### Phase 2")"
refute_grep "… the group does not take in a branch it went on with" "收掉 Step 0.5 建的 branch 與這次的 run-state" "$ALL_TXT"
# both checks of every issue stand before what they guard, and the reference and the skill name each other
at_all() { grep -n -m1 -F -- "$1" "$ALL" | cut -d: -f1; }
assert_true "the group is asked before the branch is made" '[ "$(at_all "issue-group.py\" start")" -lt "$(at_all "**PR mode branch setup**")" ]'
assert_true "… and again before the implementation" '[ "$(at_all "issue-group.py\" diagnosed")" -lt "$(at_all "### Phase 3a")" ]'
assert_grep "the skill points to the reference" "references/issue-group.md" "$ALL_TXT"
assert_grep "idd-verify writes a section for every issue, the hub included" '標題以 `### #N` 開頭，hub 也要' "$(read_file "$PLUGIN/skills/idd-verify/SKILL.md")"

print_summary
