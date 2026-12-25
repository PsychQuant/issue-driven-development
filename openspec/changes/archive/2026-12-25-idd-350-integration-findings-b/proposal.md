**GitHub-side tracker**: #350（另含 #888、#890）

## Problem

整合 branch 的 review 找到三件事：

- #350：`/idd-all #N` 可以沿用較早的 Diagnosis，但 close stage 只看 run 開始之後的事件。外人的留言在 Diagnosis 貼出之後、run 開始之前被刪掉時，沒有人會發現，照樣合併。
- #888：GitHub 有一次沒有回答（例如 502），沒有啟動的 check 就被記成這個 commit 的 CI 失敗；之後加 `--retry yes` 也比對得到那一筆，本機閘門永遠不能代替。
- #890：只少跨模型那一席而停下時，停下的原因與 `Next:` 沒有說人可以決定不含那一席合併，只會走到手動合併。

## Root Cause

- `check_others` 的時間窗從 run-state 的 `created_at` 起算；以前每次 run 都重新診斷，Diagnosis 一定在窗內。
- `never_started` 與 `sort_failed` 把讀取失敗與「GitHub 的回答不符」都算成失敗。
- `settled_stop` 與 `merge_gate` 的原因是固定文字，沒有看 `only_quota_gap`。

## Proposed Solution

- 只有「留言被刪」這一種事件，時間窗改從最新一則可信的 Diagnosis 起算（它比 run 早時）。不選「讓 `diagnosis-resume.py` 判定要重新診斷」：它在 `init` 之前讀，讀完到 `created_at` 之間被刪的留言兩邊都看不到；close stage 在開始時與合併前各讀一次，中間沒有空檔。
- 讀取失敗另成一類「不知道」：停下、不記成失敗、`rerun` 是 `anytime`、本機閘門不代替。
- 只差那一席、沒有別的要人處理時，原因寫出可以由人決定合併與做法在哪裡；Phase 6 的 `Next:` 照著問人。

## Non-Goals

- Diagnosis 讀 issue 到貼出之間被刪的留言：Diagnosis 沒有記下何時讀的。
- 其他事件（留言、標籤、標題、本文）的時間窗不變。

## Success Criteria

- 三個情況各有測試，在舊程式上失敗，改了之後通過。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/lib/intent.py, plugins/issue-driven-dev/scripts/lib/openpr.py, plugins/issue-driven-dev/scripts/lib/ghread.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/close-stage-rerun.md, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh, plugins/issue-driven-dev/CHANGELOG.md
