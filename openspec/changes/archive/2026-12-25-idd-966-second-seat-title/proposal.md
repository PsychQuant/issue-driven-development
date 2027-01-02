**GitHub-side tracker**: #966

## Why

引擎用一筆 INFO finding 說跨模型那一席沒有結果，title 有兩種：`cross-model pass incomplete` 是 `codex-call` 回報了失敗，`cross-model agent did not complete` 是驅動它的 agent 自己沒跑完。`verify-gate.py` 只認得第一種。reviewers 行是滿的、`Round check:` 寫 `completed`、只在表格裡有第二種 title 的報告，不算降級，close stage 會自己合併。

## What Changes

- `verify-gate.py` 讀到任一種 title 都回 `process_gaps: true`。
- 兩種 title 放在 `scripts/lib/quotaseat.py` 一個地方，額度用完的固定寫法也用它。
- `idd-verify`、`idd-all` 與 `references/verify-round.md` 寫出兩種 title 各代表什麼。

## Non-Goals

- 不改 #890 的例外：只有額度用完的固定寫法算數，第二種 title 照舊不算。測試守住這一點。
- 不改 `verify-round.py`：`Round check:` 行看的是 `codex-seat` 的紀錄，不看 title。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/quotaseat.py, plugins/issue-driven-dev/scripts/verify-gate.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/scripts/tests/verify-gate/test.sh, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/CHANGELOG.md
