**GitHub-side tracker**: #538

## Problem

`/idd-comment --type errata` 對 run 自己貼的 verify 報告就地更正，verify gate 之後就不讀這份報告（`unparseable`），為了改一句話要重跑整輪 verify。

## Root Cause

- errata 只依作者分流：自己的 comment 就地更正。verify gate 則只讀貼出後沒有被編輯過的報告。兩邊沒有提到對方，也沒有檢查擋下。

## Proposed Solution

- `validate-target --correct` 拒絕第一行是 `## Verify: #N` 的 comment，以 4 結束，訊息指向另貼 errata。
- `/idd-comment --type errata` 用同一個檢查分流，所以改走另貼 errata，也不在報告上加指標。

## Non-Goals

- verify gate 的判定不變：編輯過的報告照舊不讀。
- `--append`、`--replace`、`--prepend-note` 不拒絕（它們會先給人看並問過）。

## Success Criteria

- 對自己貼的 verify 報告執行 `--correct` 時報告不變，更正以另一則 errata comment 留下。

## Impact

- Affected specs: `in-place-correction`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/idd-edit-helper.py, plugins/issue-driven-dev/skills/idd-comment/SKILL.md, plugins/issue-driven-dev/skills/idd-edit/SKILL.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/rules/append-vs-modify.md, plugins/issue-driven-dev/rules/issue-write-back.md, plugins/issue-driven-dev/references/usecase-routing.md, plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh, plugins/issue-driven-dev/scripts/tests/correct-flow/test.sh, plugins/issue-driven-dev/scripts/tests/correct-flow/fake-gh.py, plugins/issue-driven-dev/CHANGELOG.md
