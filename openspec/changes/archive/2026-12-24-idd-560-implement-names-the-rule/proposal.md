**GitHub-side tracker**: #560

## Problem

session 沒有載入 `spectra-*` skill 時，照字面執行 `idd-implement` 的兩個 `Skill(skill="spectra-…")` 呼叫會停在 `Unknown skill`。契約已經有處理的規則，但這兩處沒有指到它。

## Root Cause

- 規則由 #613、#648、#513 寫進 `references/spec-wrapper.md` 第 1 步，只點名契約第 3 到 5 步與 `idd-all` Phase 3b。

## Proposed Solution

- `idd-implement` 的兩個呼叫點與契約那一段互相點名。
- 加一個檢查：SKILL.md 裡的每個呼叫都要指到這條規則。

## Non-Goals

- 不新增 wrapper skill，不做 superpowers 那一半（2026-12-17 的決定）。
- 不改內文的來源：照 `spectra instructions --skill`，不改讀 `.claude/skills/`，因為 skill 檔沒有被追蹤的新 clone 只有前者。

## Success Criteria

- 沒有指到規則的呼叫點會讓測試失敗。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh, plugins/issue-driven-dev/CHANGELOG.md
