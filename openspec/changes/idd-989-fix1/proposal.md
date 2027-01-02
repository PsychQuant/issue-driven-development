**GitHub-side tracker**: #989

## Problem

#989 的 verify 第 1 輪找到四件事，都在這個 branch 新寫的部分：

- 完整長度的金鑰直接接在母音字母後面，而且廠商的字樣不在清單裡時，雲端檢查會放行。沒有這個 branch 的版本會擋。
- 在 UTF-8 語系裡，網址後面接全形空格時，檢查會把後面的文字也算進網址，一般中文可能被當成帶密碼的網址。規格沒有寫。
- 標出的那一行含有 NUL 時，bash 會多印一行警告。
- requirement 的標題說前綴只在英文單字之外開始，內文的兩種長形式卻在單字裡也算。

## Root Cause

- 第三種形式要求 24 個字母與數字緊接在前綴後面。廠商在中間放了自己的字樣時，後面再長也不算。
- 以位元組讀取之後，`[:space:]` 只剩 ASCII 的空白。
- 標題留著第一版的說法。

## Proposed Solution

- 第三種形式改成：連續 24 個英文字母與數字可以在金鑰的任何位置。
- 全形空格寫進已知的限制，程式不改。沒有設定語系的雲端 session 原本就是這樣，而要在位元組模式認得所有的 Unicode 空白，得多一段轉換。
- 丟掉 bash 那一行警告，`grep` 自己的錯誤訊息照樣印出。
- requirement 改名，讓標題符合三種形式。

## Non-Goals

- 不擴充廠商清單：有連續 24 個字母與數字的金鑰不需要它。
- 不改其他憑證與個資的樣式。

## Success Criteria

- 沒有列出的廠商字樣加 24 個字母與數字，接在母音後面時，兩種掃描都標出來，`publish-gate.sh` 不推送。
- 兩段範本與同類的複合詞照樣通過。

## Impact

- Affected specs: `cloud-session-runtime`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/cloud-session.sh, plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh, plugins/issue-driven-dev/CHANGELOG.md
