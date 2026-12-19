**GitHub-side tracker**: #626

## Why

擁有者決定不留規格的 repo，每一張 issue 都停在 `init-openspec`，同一個問題要回答一次又一次；會改變行為的 issue 也沒有一種照實的宣告可以寫，verify 因此寫成 HIGH、close 因此拒絕。

## What Changes

- IDD 設定加一個欄位 `spec`，唯一的值是 `"none"`。
- preflight 讀到它時回新的 status `declined`（結束碼 0），wrapper 照 `third-party` 的方式往下走。
- `**Spec**:` 行與 `**Spec plan**:` 行各加一種寫法 `declined by the repository owner`；`declared`、`plan`、`archived`、`links`、`idd-verify`、`idd-close` 都認得。

## Non-Goals

- 沒有這個欄位時行為不變。
- IDD 不自己寫這個欄位。
- `archived` 與 `links` 不回頭核對設定：它們常在另一個 clone 裡跑，那裡不一定讀得到設定檔。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 修改、新增 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/references/config-protocol.md`, `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/skills/idd-plan/SKILL.md`, `plugins/issue-driven-dev/skills/idd-close/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
