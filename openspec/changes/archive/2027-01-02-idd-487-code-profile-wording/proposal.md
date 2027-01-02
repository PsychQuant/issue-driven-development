**GitHub-side tracker**: #487

## Problem

`idd-verify` 的 requirement「Composable verification profiles selectable at the skill layer」說 `code` profile 的行為和有 profile 之前「byte-identical」，第一個 Scenario 也這樣說。同一份規格的 requirement「Reviewers check behaviour against the specs」卻規定 `code` profile 的 reviewer 多拿到一段規格對照。兩處互相矛盾。

## Root Cause

#480 加上規格對照時，只新增了自己的 requirement，沒有修改前面那一條。

## Proposed Solution

- 那一條改成：四個 lens 與它們的文字、輸入偵測、git 的 diff-freshness gate 和沒有 profile 時相同，另外加上規格對照。
- 第一個 Scenario 一起改，標題不變，因為 `references/verify-profiles.md` 引用了它。
- 補一個 Example，對應的檢查 `verify-round` suite 已經有了，只加標記。

## Non-Goals

- 不改 `idd-verify` 的任何行為。
- 不改 `references/verify-profiles.md` 與 `skills/idd-verify/SKILL.md` 的「逐 byte 不變」：它們在同一段就寫明另外附一段規格對照。
- #487 其他舊的 requirement 不在這個 change 裡。

## Success Criteria

- 兩條 requirement 對 `code` profile 的說法一致。
- 新的 Example 有帶標記的測試。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - New: (none)
  - Modified: plugins/issue-driven-dev/scripts/tests/verify-round/prompts.sh, plugins/issue-driven-dev/CHANGELOG.md
