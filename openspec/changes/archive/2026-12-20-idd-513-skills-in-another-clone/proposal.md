**GitHub-side tracker**: #513

## Why

帶 `--cwd` 的 run 在另一個 clone 裡工作，Skill 工具卻在 session 的目錄執行；`spectra-verify` 還會分出去跑，回報「找不到 change」，收尾的檢查就安靜地落空。

## What Changes

- run 的目錄與 session 的目錄不是同一個 repo 時，Spectra 的 skill 一律照 `spectra instructions --skill` 的內文在 `$CWD` 裡做；契約附一段 bash 判斷走哪一邊。
- `spectra-verify` 回報找不到這個 change 不算跑過。

## Non-Goals

- 不改 Spectra 產生的 skill 檔。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 新增 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
