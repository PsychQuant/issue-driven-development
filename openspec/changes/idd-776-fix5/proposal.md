**GitHub-side tracker**: #776

## Problem

第 5 輪 verify 在 change `idd-776-full-verify` 與 `idd-776-fix1` 到 `idd-776-fix4` 上找到 2 列 Blocking 與 18 列 In-scope fix，要修的列數從 18 升到 20，沒有降。其中一列 Blocking 是上一輪修正加的一句話（合併之後使用者說要結案時 `/idd-close` 怎麼跑）沒有 requirement 也沒有測試；另一列是和 issue 的 Expected 第 2、3、5 點不同的三處還沒有得到維護者的同意。其餘的列裡，可以由修正輪自己修的是：下載到的附件清單沒有人 commit、盲驗的 issue 檔用的 awk 在幾種寫法下切錯、plugin 的 checkout 在兩輪之間被移動時沒有人發現、彙整前的檢查與 `spectra` 前後的檢查各漏了 `.git/` 與使用者層級的設定、只修 Blocking 的 run 開的 PR 沒有說還有幾列 In-scope fix、被改過的先前報告被安靜地略過、沒有核准的修正輪 plan 沒有下一步。

## Root Cause

上一輪為了回答「這次 run 不合併也不結案」和「使用者說要才結案」的矛盾，加了一句沒有人驗證的話，等於在 skill 裡新增了一個行為。附件那幾列是 fix4 把下載接回來時只寫了下載與檢查、沒有寫下載到的東西由誰 commit。其餘的是每一行檢查各自只看了它當初要擋的那一種情形。

## Proposed Solution

- 「停下來的地方」最後一項改回 `main` 的原文；第 6 節說明「這次 run 不合併也不結案」說的是這一次 run。
- 附件：第 3 節的第一個 commit 帶上附件目錄；在第 3 節之前就停下的 run 用一行指令看有沒有東西要 commit，有的話在 issue 的 branch 上 commit、不 push；二進位的附件算 commit 隱私檢查的疑慮；抓到了附件時，任何沒有寫入權的留言作者都讓「先看清單」的第 3 項成立。
- 盲驗的 issue 檔改用一段 Python 切：只在 code fence 與 HTML 註解之外恰好有一行 `## Current Status`、而且後面沒有別的一、二級標題時才切，否則整份本文都給，並在報告的 Engine 說明。
- plugin 的 checkout：開始時的那一行分出五種回答，只有落後 `origin/main` 的會被往前移；第一輪之前記下它的 HEAD，每一輪凍結時比對，不一樣就不派 reviewer。
- 彙整前的檢查多比對兩個 checkout 的 `.git/` 底下的設定、hook 與 attributes；`spectra` 前後的檢查多比對 `git config --list` 與 `core.hooksPath` 指到的目錄。兩行各自查什麼、不查什麼寫清楚。
- 先前的報告被改過時，材料裡留一行說明、Scope Check 與回報各寫一次，run 不因此停下。
- 沒有核准的修正輪 plan 改到使用者核准為止；使用者說不要修時走「使用者說停」那一列。
- `FIX_SCOPE=blocking` 的 run 開的 PR 寫明還有幾列 In-scope fix 沒修。
- 第 0 節加上與 plugin 雲端流程不同的一列（停下時不 push）；`docs/commands.md` 與 CHANGELOG 的兩句話照實際的行為改寫。

## Non-Goals

- 不替維護者決定：和 Expected 第 2、3、5 點不同的三處、因為 Rejected 的列而停時仍然開 PR、盲驗只靠「不告訴」來隔離。這些寫進 issue 的 Scope Changes，等他回答。
- 不改規格的 Purpose（delta 改不了它）。
- 不釘 spxa 的版本（#742 在決定）。
- 不改 plugin 的 skill 與 script。
- 不新增或修改修正輪的 plan 留言沒有列出的 requirement。

## Success Criteria

- suite idd-online-doc 通過；新的與改過的 Example 各有帶標記的測試，這些測試在修正前的文件上失敗。
- `spec-change.py links` 回 ok。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-online`: 附件目錄由誰 commit 與抓到附件時的清單；盲驗的 issue 檔怎麼切；plugin checkout 的五種回答與每一輪的比對；兩行檢查多比對的設定、hook 與 attributes；被改過的先前報告；沒有核准的修正輪 plan；只修 Blocking 的 PR 要寫的那一句。

## Impact

- `docs/idd-online/SKILL.md`
- `docs/commands.md`
- `plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh`
- `plugins/issue-driven-dev/CHANGELOG.md`
- `openspec/specs/idd-online/spec.md`
