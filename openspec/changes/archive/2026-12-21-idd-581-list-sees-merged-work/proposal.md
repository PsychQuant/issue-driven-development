**GitHub-side tracker**: #581

## Why

`/idd-list` 與 `/idd-all` 對同一張 open issue 給出相反的下一步：issue 的工作已經由合併的 PR 完成時，`/idd-list` 建議 `/idd-diagnose #N`，`/idd-all #N` 的既有工作檢查卻說 `already merged in PR #P -> /idd-close #N`。`/idd-list` 只抓 open PR，也不呼叫 `scripts/check-existing-work.sh`，看不到已合併的宣告 PR。

## What Changes

- `/idd-list` Step 3.5 對這次列表的 open issue 呼叫一次 `scripts/check-existing-work.sh`（`--skip-branches`），不另寫 PR 比對。
- helper 新增 `--issues-file F`：呼叫端已經列出 issue 時，把它們的 state 與建立時間交給 helper，helper 就不逐張重讀；帶這個旗標時可以不給 issue 號，查檔案裡每一張 OPEN 的。比對、證據與 verdict 不變。
- `scripts/pr-ref-index.py` 新增 `--existing-work-file F`，把 helper 的答案整理成 `merged` 與 `merged_lookup`。
- Step 5：有已合併的宣告 PR 時，建議 `/idd-close #N` 並標出 `already merged in PR #P`；查詢不完整時維持原建議並印出原因。

## Non-Goals

- 不顯示 E4（自家 branch 還在）與 E6；open 的宣告 PR 已經由 PR 子行顯示。
- 不改 helper 在 merged PR 超過 100 個時回 `unknown` 的行為（#471 已處理其中一種情形）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-existing-work-lookup`: helper 可以從列表取得 issue 的 state 與建立時間；`idd-list` 成為 helper 的呼叫端。

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/tests/idd-list-merged-work/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/check-existing-work.sh`, `plugins/issue-driven-dev/scripts/pr-ref-index.py`, `plugins/issue-driven-dev/skills/idd-list/SKILL.md`, `plugins/issue-driven-dev/references/pr-issue-matching.md`, `plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh`
