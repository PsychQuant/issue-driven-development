**GitHub-side tracker**: #503

## Why

`spectra init` 建好目錄而 commit 失敗（例如 hook 拒絕）時，重跑 preflight 因為目錄存在回 `ready`，那個 commit 就漏掉了。

## What Changes

- preflight 看到規格目錄在、HEAD 卻沒有它、而且有沒 commit 的檔案時，照樣回 `init-openspec`；git 忽略那個目錄時回 `error`。
- `init` 遇到這種情況只補 commit，不重跑 Spectra。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 修改 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
