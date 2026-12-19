**GitHub-side tracker**: #544

## Why

只放文件的 repo，每一張 issue 都屬於豁免 (a)，卻在決定要不要寫規格之前就被 preflight 的 `init-openspec` 擋下。維護者 2026-12-17 的決定：先判斷這張的改動會不會改變行為，不會就宣告並繼續。

## What Changes

- preflight 回 `init-openspec` 或 `install-spectra` 時，wrapper 先做契約第 2 步的判斷；屬於四種豁免之一就宣告 `no behaviour change` 往下走，不建規格目錄、不裝東西。
- 只有要寫規格時才處理那個 status。

## Non-Goals

- `linked-worktree` 照舊停下。
- preflight 的 status 與結束碼不變；豁免仍由 verify 審，判錯是 HIGH。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 修改、新增 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
