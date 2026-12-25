**GitHub-side tracker**: #971

## Why

`/idd-all` 開始時的額度探測沒有指名 model。`codex-call` 改成一定要給 model 之後，這一次探測每次都在送出前被拒絕，額度用完認不出來，也不會報錯。依 codex-pro 的契約解析 model 的那一步又只是 `idd-verify` 裡的一段文字，由執行的模型每次自己做，別的程式沒有東西可以呼叫。

## What Changes

- 契約的解析寫成一個函式（`scripts/lib/codexprofile.py`）。`close-stage.py init` 與 `verify-round.py probe` 的探測都用它。
- 新的 `verify-round.py codex-profile` 印出 `model`、`effort`、`max_time`。`idd-verify` 改用它，不再自己解析。
- 解析不到 model 時照樣問一次、不指名，印出的那一行先寫明原因。
- `/idd-all-chain` 的那一次探測寫明指令。

## Non-Goals

- 不改探測的三種答案、結束碼與時限。
- 不改額度用完時 run 怎麼走（#629、#882）。

## Success Criteria

- `codex-call` 要求 `--model` 時，`init` 仍認得出額度用完。
- 現在的 `codex-call` 在 codex-pro 沒有安裝時，仍認得出額度用完。

## Impact

- Affected specs: `idd-verify`, `idd-pr-hitl-modes`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/codexprofile.py
  - Modified: plugins/issue-driven-dev/scripts/lib/codexprobe.py, plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/model-generation-sync/test.sh, plugins/issue-driven-dev/scripts/tests/check-plugin-presence/test.sh, plugins/issue-driven-dev/CHANGELOG.md
