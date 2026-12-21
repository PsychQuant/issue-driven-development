**GitHub-side tracker**: #819

## Why

選「最新一則受信任的 Diagnosis」時，只要留言裡有一行 `## Diagnosis` 就算。維護者貼一則在程式碼區塊裡示範這個標題的留言，就會取代真正的 Diagnosis；示範沒有 `### Type`，原本記 `meeting` 的 issue 會改走一般的 gate。

## What Changes

- 程式碼區塊裡的標題不算（`scripts/lib/diagnosis.py`，每個讀 Diagnosis 的地方共用）。
- `check-diagnosis-readiness` 原本記為已知限制的同一件事（#65）一起消失，它的測試跟著改。

## Non-Goals

- 不要求標題在留言的第一行：既有的測試保障「標題不必是第一行」。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `actionability-gate`: 新增一條 requirement。

## Impact

- Affected specs: `actionability-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/diagnosis.py`
  - Modified: `plugins/issue-driven-dev/scripts/check-diagnosis-readiness.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/check-diagnosis-readiness/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
