**GitHub-side tracker**: #341, #500

## Why

無人值守的 `/idd-all` 沒有人回答權限詢問，而 skill 的 `allowed-tools` 核准不了多行的 Bash 區塊，所以在 `auto` 以外的權限模式會停在開 PR 之前（#341）。`idd-plan` 的計畫被拒絕後把 phase 寫成 `needs-fix`，`idd-list` 與 `idd-update` 把它讀成 verify 沒過，清單因此建議去查一個沒有發生的 verify 失敗（#500）。

## What Changes

- 決定：無人值守的 run 在 `auto` 權限模式下跑；`allowed-tools` 不縮也不放寬。
- 新增 `hooks/permission-mode-note.py`：`/idd-all` 開始時 session 不在 `auto` 或 `bypassPermissions` 模式，就加一行說明；不擋任何呼叫。`idd-all` 在 run 是 unattended 時把那一行告訴使用者。
- `idd-plan` 的計畫被拒絕或中止時，phase 留在 `diagnosed`；中止說明的標題是 `## Plan Aborted`，`idd-update` 與 `idd-list` 把它讀成 `diagnosed`。

## Non-Goals

- 把 skill 裡的多行區塊搬進腳本，讓規則能核准它們：在 #781。
- 新增一個「計畫被拒絕」的 phase。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `actionability-gate`: 見 delta。

## Impact

- Affected specs: `actionability-gate`
- Affected code:
  - New: `plugins/issue-driven-dev/hooks/permission-mode-note.py`, `plugins/issue-driven-dev/scripts/tests/permission-mode-note/test.sh`, `plugins/issue-driven-dev/scripts/tests/plan-abort-phase/test.sh`
  - Modified: `plugins/issue-driven-dev/hooks/hooks.json`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/skills/idd-plan/SKILL.md`, `plugins/issue-driven-dev/skills/idd-update/SKILL.md`, `plugins/issue-driven-dev/skills/idd-list/SKILL.md`, `plugins/issue-driven-dev/references/actionability-gate.md`, `plugins/issue-driven-dev/README.md`
