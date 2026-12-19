**GitHub-side tracker**: #617

## Why

名稱包在反引號裡的 RENAMED，`spectra validate` 通過，封存卻一條都沒有改名，也沒有錯誤。寫法已經寫進契約（PR #733），但封存後沒有東西檢查。另外，Spectra 3.1.0 實測：同一個 delta 又改名又 MODIFIED 時要寫新名，與 3.0.0 相反。

## What Changes

- `delta-check` 列出封存不會套用的改名寫法，以及 `spectra validate` 說宣告了卻沒套用的操作。
- `archive-settle` 核對每一個改名：新名在、舊名不在，否則 `mismatch`。
- 契約與 `idd-all` 的 propose 引數寫明 3.0.0 與 3.1.0 的差別。

## Non-Goals

- 不比對封存印出的 `renamed` 數：直接看主規格的標題，漏掉一條也知道是哪一條。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 新增 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
