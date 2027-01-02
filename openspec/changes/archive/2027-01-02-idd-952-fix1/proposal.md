**GitHub-side tracker**: #952

## Problem

#952 的 verify 第 1 輪找到兩類問題。這次補進主規格的句子，有幾句和程式實際的行為不符；帶規格標記的測試，有幾個沒有檢查到 Example 說的事。

## Root Cause

- 測試用的假 `gh` 有兩處和真的不同：`gh api` 遇到 HTTP 錯誤時，真的會把錯誤內容印在 stdout；`gh repo view --json parent` 沒有 `nameWithOwner`。規格照假的寫，所以寫錯。
- 「fork 先於別人的 repo」的順序寫在測試自己的一行裡，不是從 skill 讀出來的。
- 幾句話寫得比程式做得到的多：只在 clone 的最上層才成立，只對某些 ignore 規則成立，或把「讀不到權限」說成「推不上去」。
- `idd-pr-hitl-modes` 多了一步之後，`idd-all-rest` 與三份文件沒有跟著改。

## Proposed Solution

- 假 `gh` 改成印真的 `gh` 2.89.0 印的內容。
- 兩個 skill 的三種情況與順序，從 SKILL.md 讀出來執行。
- 主規格寫程式現在做的事。做不到的地方寫成已知限制，並儘量用 Example 的一列檢查。
- `idd-all-rest` 補上「沒有 `pr_policy`、GitHub 也沒有說使用者能寫入」這個例外，文件跟著改。
- 可以比對的固定文字都比對，不再用 `No executable check:` 帶過。

## Non-Goals

- 不改任何 skill 或 script 的行為。程式那一邊的缺陷在 verify 報告裡是 Follow-up，另外處理。

## Success Criteria

- 把舊的期望值接到新的假 `gh` 上，6 項失敗；照新的規格寫的期望值全部通過。
- 在複本裡逐一改壞 skill 與 helper，15 種改法都讓對應的檢查失敗。

## Impact

- Affected specs: `third-party-target`, `git-ignore-block-writer-helper`, `idd-pr-hitl-modes`, `idd-all-rest`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/tests/third-party-clone/test.sh, plugins/issue-driven-dev/scripts/tests/clarify-existing-issue/test.sh, plugins/issue-driven-dev/scripts/tests/git-ignore-block/test.sh, plugins/issue-driven-dev/scripts/tests/stage45-carveout-migration/test.sh, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/CLAUDE.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/references/pr-flow.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/references/usecase-routing.md, docs/commands.md
