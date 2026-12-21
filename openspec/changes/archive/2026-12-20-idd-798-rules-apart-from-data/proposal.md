**GitHub-side tracker**: #798

## Why

審查規則和規格資料寫在同一個檔，而那個檔告訴 reviewer 內容是資料。每一席都把規則回報成夾帶的指令。

## What Changes

- 規則移到 `scripts/lib/reviewrules.py`，`verify-round.py rules` 為每一席寫一份 `rules_<席位>.md`。
- 規則進 prompt（lens focus、`daFocus`、manual prompt 本文、`codex-prompt.md` 的標記之外）；`spec-block.md` 只剩資料。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 見 spec delta。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/reviewrules.py`
  - Modified: `plugins/issue-driven-dev/scripts/verify-round.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/verify-round.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
