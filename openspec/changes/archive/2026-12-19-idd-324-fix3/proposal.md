**GitHub-side tracker**: #324

## Why

PR #809 的審查指出：Step 1.6 的「新增又刪除」檢查寫在 Pattern 3 的分支裡，而三類 pattern 互斥、Pattern 1（test 關鍵字）在前。同一項若提到測試、又點名一個本 issue 新增又刪除的檔，只走 Pattern 1，被刪的檔沒有被查到。

## What Changes

- 點名的路徑獨立檢查：不論這一項命中哪一類 pattern，它點名的每一個 backtick path 都先查是不是「新增又刪除」，是就警告；之後才進互斥的三類。
- `close-semantic-final-state` 加上對 pseudo-code 順序與表前說明的檢查。

## Non-Goals

- 三類 pattern 仍然互斥；純 doc 豁免仍只免除「不在 commit 裡」的警告。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-final-state`: 第 1 條規則從「Pattern 3」改成「每一個點名的路徑」。

## Impact

- Affected specs: `idd-close-final-state`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh`
