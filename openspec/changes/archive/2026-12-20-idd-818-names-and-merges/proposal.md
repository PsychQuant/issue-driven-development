**GitHub-side tracker**: #818, #819

## Why

`idd-close` Step 1.6 用 `git log --name-only` 收集檔名，git 預設把非 ASCII 的檔名印成跳脫過的字串，和清單裡的原文對不上：點名的檔被說成「不在本 issue 的 commit 裡」，最上層 `tests/` 底下的中文測試檔也認不出來。另外 `close-final-state.py` 看不到 merge commit 刪掉的檔，因為 `git log` 預設不印 merge commit 的 diff。

## What Changes

- Step 1.6 與 helper 都關掉 `core.quotepath`。git 仍會加引號的檔名（含 tab、換行、引號、反斜線）列成一條警告。
- helper 讀 merge commit 相對第一個 parent 的 diff。merge commit 裡的新增不算「本 issue 新增」，因為它也帶進別張 issue 的檔。

## Non-Goals

- `CHANGED_FILES` 不加入 merge commit 的檔：它會把主線上別張 issue 的檔都帶進來，「不在 commit 裡」的警告就沒有用了。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-final-state`: 檔名的寫法與 merge commit。

## Impact

- Affected specs: `idd-close-final-state`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-final-state.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
