**GitHub-side tracker**: #953

## Problem

#953 的 verify 第 2 輪找到：

- 兩條 Windows 家目錄相接時，後一條找不到。訊息只列出前一條，而且它的帳號多了後一條的磁碟機代號，例如 `C:\Users\nC`；確認了這個不存在的帳號，後一條的真正帳號就送出去，從頭到尾沒有提過。這和 requirement 的性質「前後的文字不改變路徑找不找得到」不符。
- `C:\Users` 後面沒有帳號、緊接著跳脫的換行時，`\n` 的字母會被讀成帳號的開頭，例如 `C:\Users\nDone` 的 `nDone`。requirement 的誤擋清單沒有寫這一種。

## Root Cause

- 帳號名稱在樣式裡會被用掉，下一次比對從它後面開始；前一個帳號收走磁碟機代號之後，後一條路徑就少了開頭。
- 隨機文字的測試把每條路徑各放一行，相接的情況不會出現。

## Proposed Solution

- 帳號名稱改成只往前看、不用掉，兩種路徑共用的樣式改一處。
- requirement 的性質不變，只在誤擋清單加上 `C:\Users\nDone` 這一種；Example 表加上相接的路徑。
- 隨機文字的測試也產生相接的兩條 Windows 路徑。

## Non-Goals

- 前一條路徑的帳號仍然讀到磁碟機代號為止，不猜哪一個字母屬於後一條。
- 不為 `C:\Users\nDone` 加例外：它和接在單一反斜線後面的真帳號分不開。

## Success Criteria

- 報告列出的三種相接寫法都列出後一條的帳號，確認前一條之後仍是結束碼 10。
- 隨機文字的測試在修正前失敗、修正後通過。

## Impact

- Affected specs: `gh-egress-identifier-net`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/egress_body.py, plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh, plugins/issue-driven-dev/scripts/tests/gh-egress/home-paths-random.py, plugins/issue-driven-dev/rules/privacy-scrubbing.md, plugins/issue-driven-dev/CHANGELOG.md
