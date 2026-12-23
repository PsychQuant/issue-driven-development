**GitHub-side tracker**: #874

## Why

`idd-close` Step 1.6 的 Pattern 1 由執行的 session 看打勾項目裡有沒有 test 這類字，有就要求這張 issue 改過測試檔。「既有測試不必改」與只在 backtick 的指令裡出現的 tests 也被當成宣稱做了測試；`/idd-all` 呼叫時有警告就不結案，只改文字的 issue 停在「已合併、仍開著」。

## What Changes

- 新增 `scripts/test-claims.py`，由它判定哪些項目宣稱做了測試：不看 backtick 裡的字，封閉列舉三種不算宣稱的整句，其餘照算。
- 「跑過既有測試、沒有改」寫在 Implementation Complete 的 `**Tests**:` 那一行，不寫成 task 或打勾項目。

## Non-Goals

- Pattern 2、Pattern 3 的檢查不變：打勾項目點名一個不在 commit 裡的檔案，照樣警告。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-final-state`

## Impact

- Affected specs: `idd-close-final-state`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/test-claims.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/scripts/tests/close-test-file-pattern/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
