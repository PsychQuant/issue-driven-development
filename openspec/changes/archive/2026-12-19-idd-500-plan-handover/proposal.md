**GitHub-side tracker**: #500

## Why

#499 的核對留下十項：`idd-plan` 說 `idd-implement` 會偵測既有的 plan，`idd-implement` 沒有這個偵測（第 1 到 3 項，維護者決定「偵測既有的 plan」）；中止或停下之後沒有對應的文字（第 4 到 6 項）；規格有三句比 skill 寬（第 7 到 9 項）；「這張 issue 有沒有開著的 change」有兩份逐行相同的查詢（第 10 項）。

## What Changes

- `spec-change.py plan` 的答案多 `approved_plan`，並接受 `--spec-change <名稱>`（不同名回 `mismatch`、結束碼 1）。`idd-implement` Step 2 用它決定要不要自己貼 plan；`--spec-change` 進 argument-hint。
- `spec-change.py open-change`：查詢只有一個實作，契約第 3 步與 `idd-plan` Step 2 都呼叫它；形狀不對的清單是 `error`。
- `idd-implement` 在契約第 3 步停下時，先刪掉沒有 commit 的 branch、釋放 lock。
- `idd-all` 寫明兩種沒做完就回來的結果怎麼處理。
- 規格的三句改成與 skill 相同；`idd-implement` Step 2.5 Plan 列寫明什麼時候問過。

## Non-Goals

- 第 4 項（`idd-plan` 中止後把 phase 設成 `needs-fix`，而 `idd-update`、`idd-list` 把它當成 verify 沒過）不改：要改成哪個 phase 沒有決定。
- 同時有兩個以上 `idd-<N>-` change 時仍取第一個（#496）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 新增三條 requirement，修改「Spec changes go through Spectra behind IDD wrappers」。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/{idd-implement,idd-plan,idd-all}/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/{spec-change-open,spec-wrapper-contract}/test.sh`
