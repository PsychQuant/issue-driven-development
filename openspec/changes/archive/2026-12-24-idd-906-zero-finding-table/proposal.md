**GitHub-side tracker**: #906

## Why

一輪 verify 沒有任何 finding 時，報告寫一句「沒有 finding」就會被 `verify-gate.py` 拒絕，而訊息只說找不到表格，Step 4 的樣板也沒有提到要留表頭。零 finding 是每一次順利的 run 都會走到的結果。

## What Changes

- `verify-gate.py` 找不到 Findings 表時，訊息補一句：沒有 finding 時保留只有表頭的表格。
- `idd-verify` Step 4 的兩份樣板與下面的規則寫明同一件事。

## Non-Goals

- 不改閘門的判定：沒有表格仍是 `unparseable`，它才分得出「沒有 finding」與「忘了貼」。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/verify-gate.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/scripts/tests/verify-gate/test.sh, plugins/issue-driven-dev/CHANGELOG.md
