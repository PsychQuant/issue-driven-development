**GitHub-side tracker**: #874

## Why

PR #878 的審查找到三個 MEDIUM 與六個 LOW：`restore` 會被別的 worktree 裡同名而不合格的檔案擋住；「沒有改測試」的幾種常見寫法仍算宣稱；只是跑過的測試檔在 Pattern 3 仍警告；第 2 種形式放得進不認得的字；引用的契約可以缺定義。

## What Changes

- `restore <id>` 與它的查詢用同一套判斷：linked worktree 裡不合格的項目略過並寫出，主工作樹那一份不合格才拒絕。
- `scripts/test-claims.py` 的形式全部由封閉的字詞清單組成，補上審查列出的寫法；backtick 裡的測試路徑加上改動的字，算宣稱。
- Step 1.6 不再對只是跑過的既有測試檔警告；宣稱做了測試的項目，點名的實作檔照查。
- 審查規則要求引文含定義，並寫明其他會執行的程式碼同樣算行為。
- 寫明已知限制：superproject 的 linked worktree 裡的 submodule。

## Non-Goals

- 不偵測上面那個已知限制，也不搬動歸檔。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-final-state`
- `correction-archive`
- `idd-verify`

## Impact

- Affected specs: `idd-close-final-state`, `correction-archive`, `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/test-claims.py`, `plugins/issue-driven-dev/scripts/idd-edit-helper.py`, `plugins/issue-driven-dev/scripts/lib/reviewrules.py`, `plugins/issue-driven-dev/skills/idd-close/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/close-test-file-pattern/test.sh`, `plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh`, `plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh`, `plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
