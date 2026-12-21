**GitHub-side tracker**: #665

## Why

change 在開 PR 之前封存，進度記在 `tasks.md`。合併、合併後的安裝、要等別人確認的關閉寫成 task 就勾不完，刪掉又被 `spectra-verify` 判成 CRITICAL。契約沒有說它們記在哪裡。

## What Changes

- 契約第 3 步：這種工作不寫進 `tasks.md`，proposal 也不承諾。
- 第 6 步：Implementation Complete 的 `### After the merge`，不帶 checkbox；`idd-close` 的 gate 只看 checkbox，所以不需要改它。
- `idd-plan` 的模板有同名的小節。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-plan/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh`
