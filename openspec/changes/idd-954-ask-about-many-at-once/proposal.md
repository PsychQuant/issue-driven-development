**GitHub-side tracker**: #954

## Why

`/idd-all rest` 的 `next` 對每一張候選各跑一次 `check-existing-work.sh`，每次都重做 `git fetch`、兩份 PR 清單、預設 branch 與每條 branch 的 `git log`。候選多而大半已經有 PR 時，要很久才交出第一張。

## What Changes

- 排在最前面的候選單獨問。它不是 `clear` 時，其餘還沒試過的一次問完，一次最多 100 張。
- 說有既有工作的照那一次的答案記下；其他的輪到時再單獨問一次，以那一次為準。那一次有讀取失敗時，只有確定會擋的 PR 算數。
- 每判定一張就寫進 run 的狀態，與原來相同。
- `check-existing-work.sh`：單張 issue 的讀取失敗只算在那一張；沒讀完的清單逐張看；要查的 issue 八張一起讀。

## Non-Goals

- 不改證據種類、判定規則與四個問題的順序。
- 不改 open PR 的那一段（#940）：它一次判斷一個，讀不到就停。
- 不把整批的答案留到下一次 `next`：交出一張要幾十分鐘，答案會過時。

## Success Criteria

- 查詢的次數不隨有既有工作的候選數增加（100 張以內）。
- 第一張候選就是 `clear` 時，時間與原來相同。
- 一張讀不到的 issue 不影響同一次呼叫裡的其他張。

## Impact

- Affected specs: `idd-all-rest`, `idd-existing-work-lookup`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/check-existing-work.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/pr-issue-matching.md, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh, plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh, plugins/issue-driven-dev/CHANGELOG.md
