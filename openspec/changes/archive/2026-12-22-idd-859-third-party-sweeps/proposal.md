**GitHub-side tracker**: #859

## Why

`idd-diagnose`、`idd-plan`、`idd-implement`、`idd-verify` 在使用者沒有寫入權的 repo 仍預設開 sister／follow-up issue，並把自己的稽核區塊寫進別人的 issue。開出的 issue 與留言收不回來。

## What Changes

- 新增 `target-place.py sweep`：問寫入權，沒有就把稽核區塊存進本機紀錄，印 `sweep: write`、`sweep: third-party` 或 `sweep: unattended`。
- 四個 skill 的掃描步驟，以及 `idd-diagnose` 寫 `## Clarification` 之前，先跑它；沒有寫入權時不開 issue、不寫區塊，候選列在輸出。
- `idd-verify` Step 5b 在那種 repo 不貼 follow-up 對照表。

## Non-Goals

- Diagnosis、Implementation Complete、verify 報告、PR 照常。
- Diagnosis 裡的 `### Vagueness Pre-check` 是診斷內容的一部分，照常。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `third-party-target`
- `idd-ic-r011-checkpoint`

## Impact

- Affected specs: `third-party-target`, `idd-ic-r011-checkpoint`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/target-place.py`, `plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md`, `plugins/issue-driven-dev/skills/idd-plan/SKILL.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`, `plugins/issue-driven-dev/references/third-party-target.md`, `plugins/issue-driven-dev/references/ic-r011-checkpoint.md`, `plugins/issue-driven-dev/references/working-tree-writers.md`, `plugins/issue-driven-dev/scripts/tests/third-party-target/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
