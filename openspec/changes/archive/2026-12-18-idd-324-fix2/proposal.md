**GitHub-side tracker**: #324

## Why

`spec-change.py links` 要求每個有變動的 requirement 帶 Example（或一行 `No executable check:` 與理由），並在測試裡有對應的 `spec-example:` 標記。前兩個 change 的兩個 requirement 都只有 Scenario，沒有 Example，`links` 回報 2 項缺漏。測試其實都有，只是沒有接上。

## What Changes

- `idd-close-final-state` 的 requirement 加四個 Example（區塊列出哪些檔、留下的測試檔、查不成的情形、Step 1.6 的文字）。
- `idd-pr-hitl-modes` 的「idd-close honors the orchestrated directive from idd-all」加一個 Example（Orchestrated close 表的 Step 1.6 那一列）。
- `close-semantic-final-state` suite 加上對應的五個 `spec-example:` 標記。行為與測試內容都沒有變。

## Non-Goals

- 替 `idd-pr-hitl-modes` 那個 requirement 的其他停點（Step 1.55、3.5、3.6、6.3、6.5）補 Example。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-final-state`: requirement 加 Example。
- `idd-pr-hitl-modes`: orchestrated close 的 requirement 加一個 Example。

## Impact

- Affected specs: `idd-close-final-state`、`idd-pr-hitl-modes`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh`
