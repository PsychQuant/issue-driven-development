**GitHub-side tracker**: #856

## Why

rest mode 的每一張 issue 在自己的 clone 裡跑，而 `ci` 只從 repo 自己未追蹤的 `.claude/.idd/local.json` 讀。clone 裡沒有那個檔，所以每一張都停在 CI 閘門。

## What Changes

- `rest-queue.py start` 在印清單之前問 `idd-ci-gate.sh status`；沒有設定或不能用時以 3 結束，不開始 run。
- `next` 把主工作樹的 `.claude/.idd/local.json` 整份帶進每一張的 clone，條件與第二個 session 的 clone 相同（`lib/configcopy.py`、`lib/configsource.py`），並寫進 clone 自己的 exclude。
- 交出每一張之前再問一次閘門；帶不進去時不交出。
- `dirs` 不把這份副本算進「git 忽略的檔案」，只要它還跟主工作樹的一樣。

## Non-Goals

- 不放寬 #841 的條件：被追蹤的檔仍然不能提供指令。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-rest`

## Impact

- Affected specs: `idd-all-rest`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/lib/configcopy.py`
  - Modified: `plugins/issue-driven-dev/scripts/rest-queue.py`, `plugins/issue-driven-dev/scripts/idd-clone.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/references/working-tree-writers.md`, `plugins/issue-driven-dev/references/config-protocol.md`, `plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh`, `plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
