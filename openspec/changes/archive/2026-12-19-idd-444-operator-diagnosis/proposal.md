**GitHub-side tracker**: #444

## Why

受信任的 Diagnosis 只認 `author_association` 是 `OWNER`、`MEMBER`、`COLLABORATOR` 的留言。在執行者沒有寫入權的 repo 上跑 IDD（`github_repo` 指向只有讀取權的上游），執行者自己貼的 Diagnosis 是 `NONE`，被過濾掉，閘門回 `complexity-missing`。

## What Changes

- `scripts/lib/diagnosis.py` 的作者規則多一種：留言作者的 login 等於執行這次流程的帳號。
- `scripts/latest-diagnosis.py` 用 `--operator`，沒給就問 `gh api user`；只在有一則 Diagnosis 的作者沒有寫入權時才問，問一次。查不到時那些留言照舊不採用。

## Non-Goals

- 不改其他讀取端的作者過濾（`spec-change.py` 的 plan 與 Implementation Complete、meeting deliverable、cloud session 的 show-first）。它們在同樣的 repo 上有同樣的現象，另開 issue。
- close stage 不變：它本來就要求這個帳號有寫入權。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `actionability-gate`: 新增一條 requirement，定義誰寫的 Diagnosis 算數。

## Impact

- Affected specs: `actionability-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/diagnosis.py`, `plugins/issue-driven-dev/scripts/latest-diagnosis.py`, `plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh`, `plugins/issue-driven-dev/references/actionability-gate.md`
