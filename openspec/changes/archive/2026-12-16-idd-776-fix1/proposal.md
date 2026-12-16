**GitHub-side tracker**: #776

## Problem

第 1 輪 verify 在 change `idd-776-full-verify` 上找到 4 列 Blocking 與 28 列 In-scope fix。其中幾項是 requirement 沒寫到或寫得不對的行為：修了卻沒有新的 commit 時迴圈不會停；附件檢查在雲端跑不了而文件沒有給做法；六席的報告沒寫明盲驗是同一家的另一個模型；附件與 Proposed Corrections 沒有 requirement；安全漏洞的規則被寫窄了；讀回報告失敗一次就永遠讀不出來；gate 沒檢查審查範圍的起點；「reviewer 沒交出結果」那一條寫了 `No executable check:`，其實寫得出檢查。

## Root Cause

`idd-776-full-verify` 把迴圈的出口全交給原版的 `stopmode.decide`，而原版的 `exhaustive-all` 沒有「修正沒有產生 commit」這個出口；讀回與 gate 的指令照搬了最短的寫法；幾段行為只寫在文件裡，沒有寫成 requirement。

## Proposed Solution

- 判定指令：同一個 commit 已經回過 fix 就回 stop；可帶輪數上限；變數沒設好時拒絕執行、不記錄；用 `python3 -I`；同一則報告重讀時把那一輪補上；回答帶輪數與要修的列數。
- 讀回：報告貼出後被改過或讀不到時給 gate 空檔並印 `read-back failed`；gate 加 `--expect-base`。
- 新的 requirement：讀回、附件、安全漏洞、Proposed Corrections、ready to merge 由文件裡的一行指令決定。
- 改既有的 requirement：貼出的清單加上 Spec tasks 與修正輪的 plan；六席那一條加上盲驗的限制、報告裡的那一句、prompt 的固定規則；「reviewer 沒交出結果」那一條改用 Example；spxa 那一條加上安裝的方式與規格欠著時的寫法。

## Non-Goals

- 不釘 spxa 的版本（#742 在決定）。
- 不改 plugin 的 skill 與 script。
- push 仍然只在迴圈停了之後做。

## Success Criteria

- suite idd-online-doc 通過，新的 Example 各有一個帶標記的測試，這些測試在修正前的 commit 上失敗。
- `spec-change.py links` 回 ok。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-online`: 修正迴圈多一個出口與輪數上限；讀回報告的條件；附件、安全漏洞、Proposed Corrections、ready to merge 的規則；盲驗與代審的限制；安裝 spxa 的方式。

## Impact

- `docs/idd-online/SKILL.md`
- `plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh`
- `plugins/issue-driven-dev/CHANGELOG.md`、`docs/commands.md`
- `openspec/specs/idd-online/spec.md`
