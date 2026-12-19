**GitHub-side tracker**: #678

## Why

找這張 issue 的 commit 時只看號碼、掃整個歷史。issue 與程式分在兩個 repo 時，會撈到程式 repo 自己同號的舊 commit。

## What Changes

- 只看不在遠端預設 branch 上的 commit。
- 有 commit 用 `<owner>/<repo>#<N>` 引用時，裸的 `#<N>` 不算。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 修改 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
