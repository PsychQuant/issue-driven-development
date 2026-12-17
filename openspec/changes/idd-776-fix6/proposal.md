**GitHub-side tracker**: #776

## Problem

第 6 輪 verify 在 change `idd-776-full-verify` 與 `idd-776-fix1` 到 `idd-776-fix5` 上找到 15 列 In-scope fix，沒有 Blocking。其中一列是 MEDIUM：彙整前檢查兩個 checkout 的那一行先跑會讀工作樹的 git 指令、最後才比設定，而且只比 `.git/` 底下的檔，使用者層級的設定與 `core.hooksPath` 指到的目錄被改了它看不出來。其餘的列是：盲驗的 issue 檔把 code span 裡的註解開頭當成註解、沒有說明 HTML 區塊裡的標題不算標題；被標記的檔名不是 ASCII 時讀不到內容；`spectra` 前後的那一行只看目標 repo、把 `core.hooksPath` 當成一般字串讀；封存之後 `.openspec.yaml` 多了一行帶 email 的 `archived_by:`；附件目錄在每個 `spectra` 指令之後的那一眼裡會被當成該還原的改動；目標 repo 忽略附件目錄時 `git add` 會失敗；沒有 `push` 權限時附件抓了卻沒有說怎麼處理；本機已經有同名的 branch 時開 branch 會失敗；新增的三個停下的地方沒有對到停下的那張表；歸成 Follow-up 的規則沒有這張 issue 自己記下的決定那一種。

## Root Cause

彙整前的那一行是在 fix5 才加上 `.git/` 底下的比對，接在原本的檢查後面，沒有想到設定被改過之後前面那幾個 git 指令自己就會執行別的程式；`spectra` 前後的那一行與它各寫各的，查的東西不一樣。盲驗的那段 Python 只照 code fence 與 HTML 註解兩種情形寫。附件那幾列是 fix5 把附件目錄交給第一個 commit 時，只寫了目錄被追蹤的那一種 repo。其餘的是每一句話各自只寫了它當初要回答的那一種情形。

## Proposed Solution

- 兩行檢查共用一個函式：兩個 checkout 的 `.git/` 底下的設定、hook 與 attributes，git 列出的每一項設定與來源，以及 `core.hooksPath` 指到的目錄（照 git 展開路徑的方式讀）。彙整前的那一行先比這個，對不上就不跑後面會讀工作樹的指令。
- 被標記的檔從 checkout 的根目錄列出，檔名照原樣讀。
- 盲驗的 issue 檔：code span 裡的註解開頭不算註解；標題之前有一行開了 HTML 區塊時不截；本文裡有一行 `## Current Status` 而沒有截時，一律印出那一行說明。
- `spectra` 指令之後的那一眼不還原附件目錄；封存之後再跑一次 `scrub-authors`；文件寫明家目錄底下別的檔（shell 的啟動檔）`spectra` 寫得到、而那一行不查。
- 第一個 commit 之前用一行指令加附件目錄：目標 repo 忽略它時不加、也不硬加，四種情形各印一行。沒有 `push` 權限時附件照樣抓下來讀，不開 branch、不 commit。
- 開 branch 時本機已經有同名的 branch：不覆蓋、不刪，問使用者。
- 這一輪在判定之前就停下的三種情形，在停下的那張表裡有自己的一列。
- 歸成 Follow-up 的例外多一種：使用者在對話裡說過、而且記在這張 issue 的 Current Status 裡的決定。run 自己做的決定不算。

## Non-Goals

- 不查環境變數與家目錄底下別的檔；文件寫明不查。
- 不替目標 repo 決定要不要追蹤附件目錄。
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

- `idd-online`: 兩行檢查先比哪些設定、比哪兩個 checkout；被標記的檔怎麼讀；盲驗的 issue 檔什麼時候不截；附件目錄由哪一行加進第一個 commit、哪些情形不加；本機已有同名 branch 時怎麼辦；判定之前就停下的一輪；Follow-up 的第二種例外。

## Impact

- `docs/idd-online/SKILL.md`
- `plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh`
- `plugins/issue-driven-dev/CHANGELOG.md`
- `openspec/specs/idd-online/spec.md`
