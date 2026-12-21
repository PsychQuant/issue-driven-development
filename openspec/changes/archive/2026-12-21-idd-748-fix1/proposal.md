**GitHub-side tracker**: #748

## Why

PR #853 的審查（三個 Codex 席位）在這個 change 的程式上找到的缺陷，這一輪修正。原 PATH 一個絕對項目都沒有時，過濾後是空字串，而空的 PATH 在 shell 裡就是目前目錄，repo 裡的同名檔案照樣會被執行。

## What Changes

- 沒有絕對項目時，契約區塊與 `idd-all` 的複本印 `✗ spec preflight:` 並把 PATH 設成一個不存在的目錄；`spec-preflight-early.sh` 以 3 結束。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/scripts/spec-preflight-early.sh`, `plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh`, `plugins/issue-driven-dev/scripts/tests/spec-preflight-early/test.sh`
