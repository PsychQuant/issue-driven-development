## Problem

#753 的 verify 第 1 輪（PR #770）沒有通過。擋住的四項：

- `apply` 在這一輪的 issue 開完之後才失敗時，退回做法會把同一筆發現再開一次。
- 對照表的列沒有嚴重度、沒有「沒開的原因」，也記不了「這一輪判定不成立」；這三項 #753 的 Expected 都寫了。
- 對到一列沒有 issue 的列之後，沒有路徑再開它。
- Step 5b 說下一輪會把退回時貼的留言收進對照表；對照表讀不到或過長的期間，這件事不會發生。

同一份報告另有九項：兩種壞資料以 traceback 結束、decisions 拼錯的鍵被當成空的一輪、同一份報告可以出現在兩輪、舊留言的匯入讀到小節以外的行、被拒的既有列標題改不掉、五個帶標記的測試驗得比 Example 少、Step 5b 仍允許合併發現、指令把路徑 placeholder 放在雙引號裡。合併 `main` 之後，標題也要拿掉版本與 issue 號（#511）。

## Root Cause

第一個 change 的 proposal 取欄位時依據的是 discuss 的結論，不是 issue 的 Expected；退回做法把發生在不同時間的兩種失敗寫成一條：`read` 在開 issue 之前失敗，`apply` 在之後。

## Proposed Solution

- 列加 `severity`、`reason`、`refuted`，表格加 `Severity` 與 `Note` 兩欄。decisions 加 `refuted`、`filed`（沒有 issue 的列補上 issue）、`retitle`。
- 退回做法分成兩條：`read` 失敗時，協調者先和 `legacy` 比對再開其餘的（`read` 在 `error` 時也印 `legacy`）；`apply` 失敗時不再開任何 issue。拿掉「下一輪會匯入」的承諾。
- 壞資料與不合格的 decisions 回 `error` 並附原因。列的最近輪次不倒退。匯入只讀標題那一節、程式碼區塊以外的行，任何一行帶標記的留言不算舊留言。
- Step 5b：不合併、空的第一輪不建表寫成唯一的例外、placeholder 用單引號並寫明來源。
- 標題是 `### Follow-up Findings Filed`。

## Non-Goals

- 開完 issue、寫回對照表之前中斷，以及兩輪同時改寫同一張對照表：#768。
- 把 `author_association` 當成有寫入權：#771。
- 標題在給人看的表格裡的 Markdown 與 HTML：#766。

## Success Criteria

`scripts/tests/followup-ledger/test.sh` 通過，變更裡每個 Example 都有帶標記的檢查；`scripts/tests/verify-external-writes/test.sh` 與 `scripts/tests/verify-scratch-paths/test.sh` 通過；`spec-change.py links` 對這個分支的範圍印 `ok`。

## Impact

- Affected specs: `verify-followup-ledger`
- Affected code: `plugins/issue-driven-dev/scripts/followup-ledger.py`、`plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`、`plugins/issue-driven-dev/skills/idd-verify/SKILL.md`、`plugins/issue-driven-dev/references/ic-r011-checkpoint.md`、`plugins/issue-driven-dev/CHANGELOG.md`
