**GitHub-side tracker**: #998

## Problem

PR 999 的第二次審查找到：`marketplace-pins.py` 只看第一個 parent，所以「把 `main` 合併進 PR 的那個 merge commit」也會被當成設定版本號的 commit，而它帶著還沒發布的檔案。`sha` 寫成 `null` 時答 `ok`，Claude Code 卻拒絕安裝。發版的步驟少了執行檔的檢查，而它現在不通過。

## Root Cause

- 「之前沒有這個版本」只問了第一個 parent。在 merge commit 上，版本號可以來自另一個 parent。
- `null` 被當成沒寫。
- README 的步驟沒有對照 `CLAUDE.md` 裡發版前要跑的檢查。

## Proposed Solution

- 任何一個 parent 已經有這個版本，就不是設定它的 commit。
- `ref` 與 `sha` 依有沒有寫來判斷，不看值。
- 路徑的其他寫法（`./`、結尾的 `/`）照 Claude Code 接受；git 的設定不影響答案。
- README 補上執行檔的檢查、不要用按鈕合併發版的 PR、讀不到 GitHub 時重跑、同時發兩個 plugin 的做法。

## Non-Goals

- 版本號被還原後又設一次、或只搬動 plugin 資料夾的 commit，仍會被接受：沒有 tag 的版本沒有別的紀錄可以比對。下次發版起都有 tag。

## Success Criteria

- 修正前的程式在新增的列失敗。
- 現在的 `marketplace.json` 兩項都是 `ok`。

## Impact

- Affected specs: `plugin-release-source`
- Affected code:
  - Modified: scripts/marketplace-pins.py, plugins/issue-driven-dev/scripts/tests/marketplace-pins/test.sh, README.md, plugins/issue-driven-dev/CLAUDE.md, plugins/issue-driven-dev/CHANGELOG.md
