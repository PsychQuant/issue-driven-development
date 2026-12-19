**GitHub-side tracker**: #444

## Why

`scripts/lib/ghread.py`（close stage 與 rest mode）只共用了標題規則，作者仍只認 `OWNER`、`MEMBER`、`COLLABORATOR`。執行流程的人自己寫的 Diagnosis 在路由時算數、在 close stage 不算，同一張 issue 兩處讀到不同的 Diagnosis。

## What Changes

- `ghread.latest_diagnosis` 改成呼叫 `diagnosis.latest`，執行帳號從 `gh api user` 取得，同一個 process 只問一次，讀不到就照舊不信任那一則。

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
  - Modified: `plugins/issue-driven-dev/scripts/lib/ghread.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh`
