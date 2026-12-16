**GitHub-side tracker**: #776

## Problem

第 2 輪 verify 在 change `idd-776-full-verify` 與 `idd-776-fix1` 上找到 3 列 Blocking 與 24 列 In-scope fix。最重的三列：文件裡有九項行為沒有 requirement；安全漏洞的規則被上一輪寫窄了，超出核准的 plan；找附件的指令比原版少一種網址，有附件的 issue 會被說成沒有。其餘多半是上一輪為了修某一列而新加的行為：照 checkout 的那一份做、彙整前還原並重跑、連續三輪的通知、重讀同一則報告、中斷後照 issue 上的留言重做。

## Root Cause

上一輪用「再加一條規則」來修，新加的規則沒有回頭對核准的 plan，也沒有寫成 requirement。gate 那一行與判定指令是兩個指令，中間靠一個沒有綁定輪次的檔相連。迴圈只看最新的一則報告，沒有人核對上一輪的列有沒有修到。

## Proposed Solution

- 能拿掉的行為先拿掉：以問題所在的位置下的安全漏洞定義、照 checkout 的那一份做、還原並重跑、連續三輪的通知、獨立的 gate 那一行、重讀與補判同一則報告、中斷後自己重做。
- 判定指令自己跑 gate，讀以報告 id 命名的檔，結果連同 commit 與報告 id 存下；同一則報告再問一次得到存下的回答；同一個 commit 上補貼的一則取代沒讀出來的那一輪；使用者說只修 Blocking 時用原版的 `exhaustive-blocking`。
- 讀回確認留言屬於這張 issue、作者有寫入權；印 ready 的那一行確認結果屬於凍結的 commit 與最後一則報告。
- 找附件的指令補上 release asset 的網址；`spectra` 連結只帶 `PATH` 與 `HOME`。
- 盲驗有自己的目錄；第 2 輪起其他五席拿到上一輪的 Findings 表；彙整前也檢查 plugin 的 checkout，不對就停下來問。
- 新的 requirement 兩條：比對載入的這一份與 repo 的那一份；列出 gate 讀不過去的寫法。

## Non-Goals

- 不釘 spxa 的版本（#742 在決定）。
- 不改 plugin 的 skill 與 script。
- push 仍然只在迴圈停了之後做。
- 不新增或修改修正輪的 plan 留言沒有列出的 requirement。

## Success Criteria

- suite idd-online-doc 通過；新的與改過的 Example 各有帶標記的測試，這些測試在修正前的 commit 上失敗。
- `spec-change.py links` 回 ok。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-online`: 判定指令自己跑 gate、同一則報告只判一次、補貼的報告取代沒讀出來的那一輪、只修 Blocking 的範圍；讀回與 ready 的條件；附件的第四種網址；盲驗的目錄與上一輪的 Findings 表；`spectra` 連結的環境；安全漏洞的規則回到核准的 plan；比對兩份 skill；gate 讀不過去的寫法。

## Impact

- `docs/idd-online/SKILL.md`
- `plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh`
- `plugins/issue-driven-dev/CHANGELOG.md`、`docs/commands.md`
- `openspec/specs/idd-online/spec.md`
