**GitHub-side tracker**: #802, #800, #819

## Why

審查找到三處讀文字的缺口：釐清區塊裡的示範表格會被當成真的表格；屬性值裡的 `<!--` 會吃掉整個標籤；清單項目裡開的程式碼區塊沒認出來。

## What Changes

- `issue-body.py` 找表格時略過程式碼區塊。
- `idd-edit-helper.py` 把註解與標籤放在同一次掃描裡讀。
- `lib/diagnosis.py` 認得清單項目裡開的程式碼區塊。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `gh-egress-call-sites`
- `in-place-correction`
- `actionability-gate`

## Impact

- Affected specs: `gh-egress-call-sites`, `in-place-correction`, `actionability-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/issue-body.py`
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/scripts/lib/diagnosis.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/issue-body/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh`
