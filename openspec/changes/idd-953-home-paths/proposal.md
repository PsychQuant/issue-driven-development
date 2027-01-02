**GitHub-side tracker**: #953

## Problem

本機 session 貼文之前的機械檢查只認得 macOS 的家目錄。Linux 的 `/home/<name>` 與 Windows 的 `C:\Users\<name>` 在每個等級都放行，使用者名稱與資料夾結構會跟著貼到公開的 issue。

## Root Cause

`gh-egress.sh` 的家目錄檢查是一行 grep，只有 `/Users/<name>` 一種寫法。同一支程式裡辨認 email 的 `identifiers`（#355）也沒有路徑。

## Proposed Solution

- `lib/egress_body.py` 的 `identifiers` 加上 Linux 與 Windows 的家目錄，結果和 email 相同：`enforce` 擋下（結束碼 10），`warn` 與 `light` 送出並警告一行，使用者確認過的路徑用 `--email-attested` 放行。
- `/home` 也是常見的網址路徑與原始碼資料夾名稱，所以看前一個字元，只認絕對路徑的開頭。
- CI、容器與系統自己建的帳號不算，是一份封閉的清單。

## Non-Goals

- macOS 的規則不變：每個等級都擋，沒有例外的帳號，也不能放行。
- 雲端 session 的檢查（`IDD_CLOUD_PRIVACY_RE`）不變。它認不得 Windows 的寫法，但那一行同時決定雲端能不能 push。
- 不加新的參數與結束碼。

## Success Criteria

- issue 的表格在 `enforce` 重跑，三種路徑都是結束碼 10。
- 網址、專案裡的 `home` 資料夾、佔位符與清單裡的帳號照常送出，也沒有警告。

## Impact

- Affected specs: `gh-egress-identifier-net`, `privacy-scrubbing-gate`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/egress_body.py, plugins/issue-driven-dev/scripts/gh-egress.sh, plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh, plugins/issue-driven-dev/rules/privacy-scrubbing.md, plugins/issue-driven-dev/skills/idd-issue/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md
