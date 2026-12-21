**GitHub-side tracker**: #782

## Why

修正輪常常在打轉：每一輪擋住的項目出自上一輪的修法，而流程只會再開一輪。

## What Changes

- `check` 從 git 與歷輪報告判斷是不是在打轉，寫成 `Convergence:` 一行；報告列出每一輪擋住的項目在哪裡。
- `next` 這時要求下一次修正先把那一類缺陷寫成規格的性質並加檢查；這樣修過仍打轉就停下。
- 沒有停止模式的 run 到輪數上限仍有 Blocking 時照樣開 PR、列出剩餘項目，不合併；安全漏洞才 abort。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 見 spec delta。
- `idd-pr-hitl-modes`: 見 spec delta。

## Impact

- Affected specs: `idd-verify`, `idd-pr-hitl-modes`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/verifyhistory.py`
  - Modified: `plugins/issue-driven-dev/scripts/verify-round.py`
  - Modified: `plugins/issue-driven-dev/scripts/verify-gate.py`
  - Modified: `plugins/issue-driven-dev/scripts/lib/stopmode.py`
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`
  - Modified: `plugins/issue-driven-dev/references/fix-rounds.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
