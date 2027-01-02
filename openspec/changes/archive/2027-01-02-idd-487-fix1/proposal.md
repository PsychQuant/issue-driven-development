**GitHub-side tracker**: #487

## Problem

#487 的 verify 第 1 輪指出：上一個 change 把 requirement「Composable verification profiles selectable at the skill layer」改成，沒有 `--profile` 或 profile 是 `code` 時，lens、輸入偵測與 freshness gate 要「as they are without profiles」。沒有 `--profile` 就是 `code`，所以那是拿它和自己比，擋不住任何改動。另外，新的 Example 說每一席拿到自己的任務、沒有別席的任務，它底下的測試卻只看有沒有出現其中一行。

## Root Cause

- 原本的文字比的是加入 profile 之前的版本。freshness gate 之後改過，那個版本不再是對的基準，改寫時沒有換成別的基準。
- `assert_grep` 把整段任務交給 `grep -F`。`grep` 把換行當成好幾個樣式，只要有一行找到就算找到。

## Proposed Solution

- 那一條寫明以什麼為準：沒有 `--profile` 就是 `code`；四個 lens 的任務以 `scripts/lib/reviewrules.py` 的 `TASKS`（Workflow 引擎則是 skill 的 `customLenses`）為準；沒有指定輸入時從 git 偵測；freshness gate 以它自己的 requirement 為準；另外加上規格對照。
- Example 說清楚是整段任務，而且沒有別席任務的任何一行。測試照這樣比。
- `assert-helpers.sh` 的六個 grep helper 拒絕帶換行的 needle，所以同一個錯誤在任何 suite 都會讓測試失敗。

## Non-Goals

- 不說 freshness gate 和加入 profile 之前相同：它之後改過。
- 不固定四段任務的文字。報告的第 6 列是 Follow-up，要先決定存摘要還是存全文。
- 不改 `idd-verify` 的任何行為。

## Success Criteria

- 把兩席的任務對調時，帶標記的測試會失敗。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/assert-helpers.sh, plugins/issue-driven-dev/scripts/tests/assert-helpers/test.sh, plugins/issue-driven-dev/scripts/tests/verify-round/prompts.sh, plugins/issue-driven-dev/CHANGELOG.md
