**GitHub-side tracker**: #776

## Problem

第 7 輪 verify 在 change `idd-776-full-verify` 與 `idd-776-fix1` 到 `idd-776-fix6` 上找到 18 列 In-scope fix，沒有 Blocking。五列是同一類：彙整前檢查兩個 checkout 的那一行、`spectra` 前後看 `.git/` 的那一行，有幾種改動看不出來。hook 是一個符號連結時只看到連結本身；`.git/info/exclude` 與使用者層級的忽略檔被加了一行，新檔就從 `git status` 消失；使用者的設定叫 git 不列出沒被追蹤的檔時也一樣；被忽略的 `.pyc` 放在 plugin 的原始碼旁邊會被載入；使用者 site 目錄裡的 `.pth` 會在 plugin 的 Python script 啟動時執行。其餘的列是：停下的那張表有兩列寫「照上一列」，指的卻不是上一列；判定之前就停下的一輪，phase 有兩種說法；每一則報告都帶 `### Process Gaps`，規格卻說那兩個詞只在有代審或沒交的席時出現，Example 的 Degraded 欄也跟著不對；盲驗的 issue 檔遇到前面有一行以 HTML 標籤開頭（貼圖就是這樣）就整份不截，Setext 寫法的標題也沒有算成標題；CHANGELOG 與 `docs/commands.md` 少了前幾輪加的行為；凍結時設定記不下來（git 太舊）沒有停；封存之後 `scrub-authors` 跑在比對 `.git/` 之前；沒有 `push` 權限的那條路沒有先查 issue 與工作樹；Follow-up 的第二種例外查不出那一句話是不是使用者說的；使用者說重來時舊的 branch 怎麼辦沒有寫；「原版沒有這一條」說得不準；讀回報告的那一行靠的兩個前提沒有寫。

## Root Cause

兩行檢查在 fix5、fix6 各加了一批要比的檔，每一次只補報告指出的那幾個，沒有從「git 讀工作樹時會聽誰的」與「Python 啟動時會載入什麼」兩頭列一次。盲驗的截法在 fix6 為了不截錯而寫得太寬：只要前面有一行以標籤開頭就不截。其餘的是文件裡一句話只寫了它當初要回答的那一種情形，或是後來的修正改了行為而沒有回頭改那一句。

## Proposed Solution

- 比對設定的函式多看 `.git/info/exclude`、使用者的忽略檔與 attributes 檔（設定指到的，沒有設定就是 git 預設的位置），連結照它指到的檔算。
- 每一個 `git status` 都明寫列出沒被追蹤的檔。plugin 的 checkout 除了 `__pycache__/` 之外不能有沒被追蹤或被忽略的檔：開始時、每個 `spectra` 指令之後、彙整之前各查一次。
- 文件自己啟動的 plugin Python script 用隔離模式啟動；每個指令的環境變數多一個不讀使用者 site 目錄的。文件寫明這些檢查不是隔離，以及不查的是什麼。
- 開始時多兩行：git 認不認得函式用的選項、讀不讀得到這個 session 的帳號。凍結時設定或標記記不下來就不派 reviewer。
- 盲驗的 issue 檔：截的條件和 run 自己換 Current Status 的條件一樣。算在 HTML 裡的是「落在以標籤開頭、還沒遇到空行的區塊裡」或「前面有開了還沒收尾的元素」；Setext 寫法的標題算標題。
- 停下的那張表不再寫「照上一列」；判定之前就停下的一輪，issue 上已經有 Verify 報告時 phase 是 needs-fix，一則都沒有時是 implemented，並更新 Current Status 與 dashboard。
- Follow-up 的第二種例外：那一句話要在這個 session 的對話裡看得到；接著做的 run 重新問；回報逐列列出。
- 使用者說重來時停下，舊的 branch 由他自己改名或刪掉。沒有 `push` 權限時，寫 Diagnosis 與抓附件之前先查 issue、工作樹與所在的 branch。
- 規格與 Example 照 gate 量到的結果改：每一則報告都是降級的。「不讀編譯過的檔」的幾句改成只說 `__pycache__/` 裡的。
- CHANGELOG 與 `docs/commands.md` 補上少的行為。

## Non-Goals

- 不查目標 repo 裡被忽略的檔、`.git/` 底下的物件、ref 與 index、環境變數、家目錄底下別的檔；文件寫明不查。
- 不改記下被標記的檔的那個函式。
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

- `idd-online`: 兩行檢查比哪些檔、怎麼列沒被追蹤的檔；plugin 的 checkout 什麼時候算被動過；plugin 的 Python script 怎麼啟動；開始時與凍結時新增的三種停下；盲驗的 issue 檔什麼時候截；判定之前就停下的一輪的 phase；Follow-up 的第二種例外；重來時舊的 branch；沒有 `push` 權限時先查什麼；gate 怎麼讀每一則報告的降級。

## Impact

- `docs/idd-online/SKILL.md`
- `docs/commands.md`
- `plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh`
- `plugins/issue-driven-dev/CHANGELOG.md`
- `openspec/specs/idd-online/spec.md`
