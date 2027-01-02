**GitHub-side tracker**: #338

## Problem

`idd-route-backfill` 從歷史 Diagnosis 回填統計時自己讀 `### Complexity`，並把「找不到就當 `Simple`」寫成解析規則。gate 對分流的 skill 禁止這種預設；這裡它讓統計裡多出猜來的 `Simple`，讀的人分不出來。

## Root Cause

- 解析在另一個 repo 的 Swift 程式裡，不經過共用的 `idd_parse_complexity`。
- skill 沒有說這一欄和 gate 的判定不同。

## Proposed Solution

- skill 把這一欄寫成只供統計的對照值：`Simple` 也可能是沒有可用 tier 的診斷，不得用來分流，跑完後告訴使用者。
- skill 寫下 binary 應有的行為：讀不出 tier 時寫 `unknown`。

## Non-Goals

- 不改 `PsychQuant/idd-route-swift`，也不改 `plugin.json` 釘住的版本。
- 不改已經回填的紀錄。

## Success Criteria

- skill 裡沒有把讀不出的 tier 當成 `Simple` 的解析規則，並寫明這一欄不是 gate 的判定。

## Impact

- Affected specs: `actionability-gate`
- Affected code:
  - Modified: plugins/idd-route/skills/idd-route-backfill/SKILL.md, plugins/idd-route/CHANGELOG.md, plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh
