**GitHub-side tracker**: #776

## Problem

第 3 輪 verify 在 change `idd-776-full-verify`、`idd-776-fix1` 與 `idd-776-fix2` 上找到 2 列 Blocking 與 23 列 In-scope fix。這個 change 處理其中不必等使用者決定的 24 列；附件那一列（第 2 列）等他決定之後另外處理。最重的幾項：文件裡有四項行為沒有 requirement；reviewer 只回頭看上一輪，前一輪修好的東西被後一輪拿掉時沒有人發現；其他五席繼承主 session 的模型，和原版記下的教訓相反；安全漏洞那一條 requirement 沒有 Example；spxa 寫的 `.spectra/` 讓沒有忽略它的 repo 凍結不了。

## Root Cause

前兩輪的修正各自只對上一則報告，沒有回頭對更早的報告與原版的規則。判定指令把「讀回失敗」和「報告的寫法讀不出來」當成同一種情形。幾條規則只有文字、沒有指令，也沒有測試釘住。

## Proposed Solution

- 判定指令：空的報告檔直接拒絕（讀回失敗不算判過）；同一則報告換了 commit 再問就拒絕；原版的判定回答的形狀不認得時以自己的結束碼結束；不讀 checkout 裡現成的編譯檔；回答多帶上一輪要修的列數與 commit。
- reviewer：四個 lens 與 Devil's Advocate 照原版解析模型的規則每次明確帶上模型；盲驗和主 session 不同，可以的話也和其他五席不同；第 2 輪起拿到先前每一輪的 Findings 表；固定規則寫明測試只能在自己複製的那一份裡跑；文件給一行指令做盲驗的 issue 檔（不含 Current Status）。
- 彙整前的檢查寫成一行指令，也查被標成讓 git 不看的檔，並寫明它不查什麼。
- 安全漏洞：判斷看後果；沒有任何一列算的時候在報告的 Scope Check 寫出判斷與理由；補上 Example。
- spxa：寫明確認過的版本、`env -i` 擋的只有環境變數、MODIFIED 要帶整段與先前的 trace；第一個 `spectra` 指令之前把 `.spectra/` 寫進這份 checkout 的 exclude。
- 修正輪的 plan 另外列出它拿掉或改掉的先前修正、以及 issue 沒有要求而加進來的行為；PR 本文與 Current Status 寫出修正輪改了哪些 requirement。
- issue 上有先前的報告而遠端沒有 branch：獨立成一條 requirement，拿掉「本機有 branch 就接著問」的例外，不替使用者猜 branch 為什麼不在。
- gate 讀不過去的寫法補上清單項目、大小寫與複數、PASS 與 FAIL 的報告多一行計數各會怎樣。

## Non-Goals

- 不釘 spxa 的版本（#742 在決定）。
- 不改 plugin 的 skill 與 script。
- 附件要不要下載給 reviewer 讀，等使用者決定，不在這個 change。
- 不新增或修改修正輪的 plan 留言沒有列出的 requirement。

## Success Criteria

- suite idd-online-doc 通過；新的與改過的 Example 各有帶標記的測試，這些測試在修正前的文件上失敗。
- `spec-change.py links` 回 ok。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-online`: 判定指令拒絕空的報告檔與換了 commit 的同一則報告、回答帶上一輪的列數；reviewer 的模型、先前每一輪的 Findings 表、盲驗的 issue 檔、彙整前的檢查；安全漏洞的判斷與 Example；spxa 的 `.spectra/`；修正輪的 plan 與 PR 要列的；issue 上有先前報告而遠端沒有 branch；gate 讀不過去的寫法。

## Impact

- `docs/idd-online/SKILL.md`
- `plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh`
- `plugins/issue-driven-dev/CHANGELOG.md`
- `openspec/specs/idd-online/spec.md`
