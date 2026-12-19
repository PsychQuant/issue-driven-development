**GitHub-side tracker**: #648

## Why

契約用 Skill 工具呼叫 `spectra-propose`、`spectra-apply`、`spectra-verify`，但這些是 `spectra init --tools claude` 才寫進專案的檔案。沒有它們的 session 走到那一步只能臨場發揮（#613 是同一件事）。維護者 2026-12-17 的決定：改照 `spectra instructions --skill` 印出的內文做，preflight 先確認印得出來。

## What Changes

- 契約加一段「呼叫 Spectra 的 skill」：session 沒有那個 skill 時，讀 `spectra instructions --skill <名稱>` 的內文照做，並在 Implementation Complete 寫明。
- preflight 確認 `propose`、`apply`、`verify` 三個都印得出內文；印不出來回 `install-spectra`、`install` 為空，訊息說要更新 Spectra。

## Non-Goals

- 不檢查 session 有沒有那些 skill：script 看不到。
- 不加新的 status：讀 preflight 的地方都已經會停在 `install-spectra` 並轉告訊息。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 修改、新增 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`, `plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh`, `plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh`
