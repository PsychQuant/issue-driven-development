**GitHub-side tracker**: #503

## Why

`idd-plan` 在 issue 的 branch 建立之前跑：由它建規格目錄的話，commit 會落在預設 branch；它查開著的 change 時，Spectra 又會因為沒有初始化而失敗，run 就停下。主規格裡還有一句說 preflight 除了三種回答以外一律停下，已經不對。

## What Changes

- `idd-plan` 遇到 `init-openspec` 不建規格目錄、不查開著的 change，直接取新名。
- wrapper 那條 requirement 的停下條件改成現在的做法。
- `idd-implement` 把 `--spec-change` 與名稱分成兩個字傳，zsh 下不再是用法錯誤。

## Non-Goals

- `open-change` 的回答不變：清單讀不到就是 `error`。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 修改 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/references/working-tree-writers.md`, `plugins/issue-driven-dev/skills/idd-plan/SKILL.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
