**GitHub-side tracker**: #953

## Problem

#953 的 verify 第 1 輪找到：

- Windows 的家目錄緊接在跳脫的換行（`\n`、`\r`、`\t`）或編譯器選項 `-I`、`-L` 後面時，在 `enforce` 直接送出，也沒有警告。requirement 沒有寫這個例外。
- 用斜線或正反斜線混用的 Windows 家目錄找不到，requirement 也沒有寫。
- requirement 沒有寫明帳號名稱在哪裡結束、哪些寫法找不到、哪些會被誤擋；Example 說網址裡的 `/home` 都不算，實際上只有直接接在主機名稱後面的不算。
- 其他四份主規格仍說「a home path」一定會擋下，而 Linux 與 Windows 的家目錄在 `warn` 是送出並警告。
- 帳號清單裡的 `travis` 與 `jenkins` 也是人名。

## Root Cause

- 兩個樣式各自寫「前面可以接什麼」，只有 Linux 那一個列了以字母結尾的例外；測試也只拿 Linux 的路徑試這些字元。
- 第一個 change 讓「home path」從一種形式變成三種，沒有回頭改其他規格裡的這個詞。

## Proposed Solution

- 以字母結尾的例外只寫一次，兩個樣式共用；Windows 的分隔處收下斜線與反斜線的任何組合。
- requirement 寫明一條性質：除了列出的字元，路徑前後的文字不改變它找不找得到。另外加一個用隨機文字檢查這條性質的測試。
- 找不到的寫法與誤擋的寫法各寫成一段，樣式不為它們加例外。
- 帳號清單拿掉 `travis` 與 `jenkins`：誤擋可以用 `--email-attested` 放行，送出去的名字收不回來。
- 四份主規格的「a home path」改成「a macOS home path」。

## Non-Goals

- 不讓檢查認得每一種寫法。沒有列進樣式的寫法仍然靠貼文前的自我審查。
- 不改 `/idd-edit` 與 `/idd-discuss --publish` 不收 `--email-attested` 這一點。

## Success Criteria

- 報告列出的 Windows 寫法在 `enforce` 都是結束碼 10。
- 隨機文字的測試在修正前失敗、修正後通過。

## Impact

- Affected specs: `gh-egress-identifier-net`, `gh-egress-call-sites`, `cloud-session-runtime`, `mention-markdown-safety`, `idd-discuss`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/gh-egress/home-paths-random.py
  - Modified: plugins/issue-driven-dev/scripts/lib/egress_body.py, plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh, plugins/issue-driven-dev/scripts/tests/discussion-publisher/test_publisher.py, plugins/issue-driven-dev/rules/privacy-scrubbing.md, plugins/issue-driven-dev/CHANGELOG.md
