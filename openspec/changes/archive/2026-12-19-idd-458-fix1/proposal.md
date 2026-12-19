**GitHub-side tracker**: #458

## Why

共用的標題規則沒有要求括號附註要有結尾：`## Diagnosis (draft` 與 `## Diagnosis (Step 4) Decisions` 都會被當成 Diagnosis，後者正是 #458 的形狀換一種寫法。`check-diagnosis-readiness.sh` 另外帶了一份同樣的 pattern。

## What Changes

- 括號附註要有結尾括號，其後只能是空白；附註裡可以有一層成對的括號。
- `check-diagnosis-readiness.sh` 改用 `scripts/lib/diagnosis.py` 的 `is_diagnosis`；它不看作者，這一點不變。

## Non-Goals

- 改動其他讀者或其他 requirement 的行為。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `actionability-gate`: 見上方 What Changes。

## Impact

- Affected specs: `actionability-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/diagnosis.py`
  - Modified: `plugins/issue-driven-dev/scripts/check-diagnosis-readiness.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/check-diagnosis-readiness/test.sh`
