**GitHub-side tracker**: #776

## Problem

第 4 輪 verify 在 change `idd-776-full-verify`、`idd-776-fix1`、`idd-776-fix2` 與 `idd-776-fix3` 上找到 1 列 Blocking 與 17 列 In-scope fix。Blocking 那一列是附件：先前的修正只列出附件的網址、沒有人讀內容，而 issue 的 Expected 第 4 點寫 reviewer 拿到的材料與原版相同。其餘的列裡最重的幾項：修正輪可以不經使用者核准就改 requirement；有一列 Rejected 時迴圈就停，同一輪其他要修的列沒有人知道；兩個帶標記的測試只比對文字。

這一輪修正進行到一半，`main` 進了 #416（plugin 自己的 `/idd-all` 可以在 Claude Code 雲端 session 跑）與 #753（follow-up 對照表）。#416 讓 `process-attachments.sh` 改用 REST 讀 issue，也定了雲端 session 的報告、PR 與回報怎麼寫。branch 合併了新的 `main`，這個 change 一併照它調整。

## Root Cause

附件當初只列不讀，是因為 plugin 的附件 script 在雲端跑不了；這個前提在 #416 之後不成立了。修正輪的 plan 可以直接貼，是把一次對話裡使用者的指示寫成了所有 run 的規則。其餘各列是前幾輪的修法各留了一個缺口（判定指令接受沒有 commit 的記錄、讀回只認有寫入權而不認帳號、`.git/` 底下與被忽略的編譯檔沒有檢查等）。

## Proposed Solution

- 附件照原版處理：Diagnose 時用 plugin 的 script 下載，verify 每一輪檢查（`check`，加上看檔在不在磁碟上的 `verify`），每一席的 prompt 列出每個檔的路徑。「只列網址、不下載」那一條 requirement 拿掉。
- 修正輪的 plan 先給使用者核准才貼；使用者在這個 session 說過直接貼時才不等。修正輪之後的 Implementation Complete 逐列寫修好、只修一部分或沒修；Scope Changes 每一輪補。
- 判定指令：記錄裡沒有 commit 的回答一律拒絕；回答多一個欄位說要不要補貼報告，gate 自己出問題時不補貼；Rejected 只用在那一列不成立時，因為它而停時 PR 與回報寫還有幾列沒修；接著先前 session 做的 run 怎麼數輪。
- 安全漏洞：判斷多一類（讓服務、CI 或別人的工作停擺）；停下時在 run 的目錄留記號，判定指令、ready 那一行與 push 都看它。
- 檢查：plugin 的 checkout 要先 fetch 再確認在 `origin/main`；`.git/` 底下會被執行的檔在每個 `spectra` 指令前後比對；plugin 的 Python script 不讀 checkout 裡的編譯檔；sparse checkout 不再讓彙整前的檢查誤報；讀回只收這個 session 自己帳號貼的報告；盲驗的 issue 檔不被 code fence 裡的標題截斷；reviewer 不讀其他暫存目錄。
- 照 #416：每一則報告的 Engine 行帶雲端 session 的字樣、`### Process Gaps` 帶 Codex 那一行，gate 因此把每一輪當成降級；ready 那一行不再要求沒有 process gaps（有沒有代審或沒交的席由 reviewers 那一行判）；PR 的 ready 那一句與回報用 plugin 雲端 session 的寫法；推不上去的 tag 不繞路；#753 的對照表在使用者說要開 follow-up issue 之後才建。

## Non-Goals

- 不釘 spxa 的版本（#742 在決定）。
- 不改 plugin 的 skill 與 script；`references/claude-code-remote-tools.md` 只改一句已經過時的話。
- 不採用 plugin 雲端流程「停下時先把 branch 推上去」的做法（`keep-commits.sh`）；停在還有 Blocking 時 branch 仍然留在 session 裡，由使用者決定。
- 不新增或修改修正輪的 plan 留言沒有列出的 requirement。

## Success Criteria

- suite idd-online-doc 通過；新的與改過的 Example 各有帶標記的測試，這些測試在修正前的文件上失敗。
- `spec-change.py links` 回 ok。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-online`: 附件改用 plugin 的 script 下載與檢查；修正輪的 plan 要核准；判定指令拒絕沒有 commit 的記錄、回答帶要不要補貼；Rejected 的用法與停下時要寫的；安全漏洞的判斷與記號；plugin checkout、`.git/`、編譯檔與 sparse checkout 的檢查；讀回認帳號；雲端 session 的 Process Gaps 行、ready 的條件、PR 與回報的寫法。

## Impact

- `docs/idd-online/SKILL.md`
- `docs/commands.md`
- `plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh`
- `plugins/issue-driven-dev/references/claude-code-remote-tools.md`
- `plugins/issue-driven-dev/CHANGELOG.md`
- `openspec/specs/idd-online/spec.md`
