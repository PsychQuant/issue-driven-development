**GitHub-side tracker**: #989

## Problem

`idd-plan` 和 `idd-diagnose` 的範本會寫到 risk 接連字號的複合詞。這種文字出現在提交訊息、加入的行、PR 文字或留言時，雲端發布檢查會誤判有金鑰，擋下整個工作階段。

## Root Cause

共用的憑證正規表示式讓 `sk-` 從英文單字中間開始比對。risk 的最後兩個字母加上連字號及後面的單字剛好符合條件，task、disk、kiosk 也一樣。

## Proposed Solution

- 前綴前面不是英文母音字母時，規則與原來相同。前面是母音時，只有兩種文章裡很少出現的長形式才算金鑰：已知廠商的字樣加 32 個字元，或連續 24 個英文字母與數字。
- 兩種掃描與收集新增行的那一步都以位元組讀取，不受語系影響。不是合法 UTF-8 的位元組、檔案後段的 NUL 都不會再讓一行逃過檢查。
- 用兩句原始範本、同一行混入合成金鑰的文字，以及獨立的本機 Git 儲存庫測試每一個發布入口。

## Non-Goals

- 不替範本、路徑或整行文字設定例外。
- 不改變偵測到憑證、讀取失敗或需要人工確認時的處理。
- 不改其他憑證與個資的樣式。

## Impact

- Affected specs: `cloud-session-runtime`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/cloud-session.sh, plugins/issue-driven-dev/scripts/publish-gate.sh, plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh, plugins/issue-driven-dev/CHANGELOG.md
