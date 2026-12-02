**GitHub-side tracker**: #598（verify 第 1 輪的 In-scope fix）

## Why

#598 第 1 輪 verify（2026-11-22）找到三項 In-scope fix，當時開成 #608，覆蓋率行是 1 / 2，所以 close stage 沒有合併。#607 合併後，`next` 把不完整的覆蓋率行算成一項 Blocking，這幾項不補，下一輪還會停在同一行。它們都是 #598 自己的 requirement 的測試，所以在這張的分支上補。

## What Changes

- 測試：idd-all 尾端的 `--in-chain` 與 `--no-pr`；`--stop` 以兩種寫法各給一次時中止；idd-clarify 的 `--cwd <值>`，包括一個不被取走就會被讀成 issue 號的值（`#scratch`）。bash 與 zsh 各跑一次。
- 規格 `idd-pr-hitl-modes` 與 `idd-clarify`：Example 表格加上這些列。
- 第 3 項（封存的 task 沒寫明舊版基線怎麼重現）：封存檔不改；在這裡記下：原本的 idd-all-chain 區塊讀 `ARGS` 卻沒有初始化它，所以照當時的 task 只換迴圈、不補 `ARGS`，bash 也會因為沒有 root 而中止；bash 通過的紀錄只指 idd-all。

## Non-Goals

- 參數解析的行為不變。

## Capabilities

### New Capabilities

（無）

### Modified Capabilities

- `idd-pr-hitl-modes`：idd-all reads every argument in bash and zsh。
- `idd-clarify`：idd-clarify reads every argument in bash and zsh。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `idd-clarify`
- Affected code: plugins/issue-driven-dev/scripts/tests/skill-arg-parsing/test.sh
