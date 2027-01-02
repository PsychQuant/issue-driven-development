**GitHub-side tracker**: #952

## Problem

#952 的 verify 第 3 輪沒有找到程式的新缺陷。它找到幾句規格的範圍仍然太寬，幾個 Scenario 和自己的 Example 說的不同，還有三處測試放過改壞的程式。

## Root Cause

- Scenario 只說「只能讀的 repo」，沒有說 GitHub 要先說它不是 fork，也沒有說要讀得到登入帳號。表裡有這兩種情況的列，結果不同。
- 讀不到正文時的要求只有 `/idd-clarify` 的 Step 3 做得到，句子卻涵蓋三次讀取。
- ignore 區塊的前提少了一種會刪掉使用者內容的檔。
- 第二次改變決定時寫出的時間是錯的，規格只說不在範圍內。
- 三處測試只比對一格的開頭、自己設好變數，或少了兩種權限。

## Proposed Solution

- 七條 requirement 的句子與 Scenario 縮小到程式做到的範圍，和 Example 一致，做不到的寫成已知限制。
- 測試比對整格，讓假的 `gh` 也照 `gh-rest.sh` 的格式回答，並補上 `MAINTAIN` 與 `ADMIN`。
- `docs/commands.md` 的 rest mode 縮小成「讀不到寫入權」，文件檢查涵蓋寫到這件事的每一處。
- `config-protocol.md` 與 `idd-clarify` 的 Failure modes 各有兩句照程式改正。

## Non-Goals

- 不改任何 skill 或 script 的行為。改變決定時的時間怎麼寫、ignore 區塊怎麼檢查，都在 verify 報告的 Follow-up。

## Success Criteria

- 報告試過的三種改壞程式的方式，現在都讓對應的檢查失敗。
- 這個 branch 寫的每一個 Scenario，和它底下 Example 的每一列不互相矛盾。

## Impact

- Affected specs: `git-ignore-block-writer-helper`, `third-party-target`, `idd-clarify`, `idd-pr-hitl-modes`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/tests/third-party-clone/test.sh, plugins/issue-driven-dev/scripts/tests/issue-body/test.sh, docs/commands.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/skills/idd-clarify/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md
