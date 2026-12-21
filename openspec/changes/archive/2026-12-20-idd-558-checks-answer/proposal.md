**GitHub-side tracker**: #558

## Why

`archived` 遇到不是 UTF-8 的目錄名稱時以 traceback 結束，結束碼 1 在這個子命令是 refuse。git 指令沒有時間上限，路徑極多的 tree 會讓無人值守的執行停住而沒有訊息。

## What Changes

- `archived` 對這種名稱回 `error`（結束碼 2）與固定的原因。
- `spec-change.py` 的每個 git 指令有 600 秒上限：主 repo 逾時回 `error`，submodule 逾時當作無法搜尋。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/scripts/tests/spec-change-answers/test.sh`
