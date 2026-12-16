所有測試在 `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`，每個 Example 的檢查上方有 `spec-example: verify-followup-ledger / <Example 標題>`。對應 PR #770 verify 第 1 輪報告的列號寫在括號裡。

## 1. 測試（先寫、先看到失敗）

- [x] 1.1 為 requirement "Rows record severity, why no issue was filed, and a refutation" 的 Example "a row with severity, a reason and a refutation"、"a row without an issue is filed in a later round"、"the title of an existing row is corrected" 寫測試（第 2、3、10 列）；驗證：script 還沒改時這些檢查失敗
- [x] 1.2 為 requirement "Damaged data is reported with a reason" 的 Example "data that is refused instead of raised"，與 requirement "Row identifiers are issued once and rows are never removed" 的 Example "an earlier report applied again does not move a row back" 寫測試（第 5、6、7、8 列）；驗證：同上
- [x] 1.3 為 requirement "Issues filed in comments without the marker are imported" 的 Example "only the lines of the section are imported"，與 requirement "A ledger that cannot be read does not block the verify round" 的 Example "a damaged ledger still lists the issues of unmarked comments" 寫測試（第 4、9 列）；驗證：同上
- [x] 1.4 照 requirement "The ledger comment carries its data on the first line" 修改後的內容，把既有測試改成新的表格欄位、不帶版本的標題、`new` 帶 `severity`；空的一輪比對每一列的全部欄位；換帳號另貼的那一則餵回 `read`（第 11 列）；驗證：1.1 到 1.4 合計在 script 還沒改時有 48 項失敗

## 2. script

- [x] 2.1 [after: 1.4] `followup-ledger.py`：列加 `severity`、`reason`、`refuted`、`filed`，表格加 `Severity` 與 `Note` 兩欄，稽核行加 `Judged not valid:`；decisions 加 `refuted`、`filed`、`retitle`，鍵逐一檢查；缺鍵的列、不能編碼的文字、重複的報告回 `error`；`read` 失敗時仍印 `legacy`；匯入只讀標題那一節、跳過程式碼區塊與帶標記的留言；標題改成 `### Follow-up Findings Filed`；驗證：第 1 節的檢查全部通過

## 3. Step 5b 與參考文件

- [x] 3.1 [after: 2.1] 改 `skills/idd-verify/SKILL.md` Step 5b：`read` 失敗與 `apply` 失敗分開寫、拿掉「下一輪會匯入」、拿掉合併、空的第一輪不建表寫成例外、對到沒有 issue 的列進 checkpoint、`refuted`、`retitle`、placeholder 用單引號並寫明來源（第 1、3、4、12、13 列）；`references/ic-r011-checkpoint.md` 4.2 加 `Judged not valid: F<n>`
- [x] 3.2 [after: 3.1] 為 requirement "idd-verify consults the ledgers before it files a follow-up issue" 的 Example "Step 5b sends a matched row without an issue through the checkpoint"、"Step 5b files one issue for each finding" 寫檢查，並把 "Step 5b says how to record a match with an issue in legacy"、"the lowest-numbered issue takes a finding that belongs to no section"、"Step 5b states the fallback" 的檢查補到驗出規則本身（第 11 列）；驗證：把 Step 5b 的三句規則各改掉一次，各有一項檢查失敗。這一項的檢查寫在 3.1 之後，沒有先看到它們對舊文字失敗；以改掉規則的方式確認它們抓得到
- [x] 3.3 [after: 3.2] `CHANGELOG.md` 的 Unreleased 補上這一輪的改動；驗證：內容檢查

## 4. 收尾

- [x] 4.1 [after: 3.3] 跑 `followup-ledger`、`verify-external-writes`、`verify-scratch-paths`、`skill-description-contract` 四組；驗證：四組結束碼都是 0。全套 `run-all-tests.sh` 交給 PR 的 CI

## 5. 封存前核對找到的（spectra-verify，2026-12-16）

- [x] 5.1 為下列情況加檢查並看到失敗（32 項）：`filed` 撞號的四種與 `id` 不是字串、同一列同時 `refuted` 與 `filed`、嚴重度以換行結尾、`read` 在帳號查不到時仍印 `legacy`、留言讀不到時 `legacy` 是 `null`、留言檔型別不對、判定不成立不倒退、requirement "A round is identified by its verify report" 的 Example "two findings of one round with one title"、不帶清單符號的 `Skipped:`
- [x] 5.2 [after: 5.1] `followup-ledger.py` 照 5.1 修；Step 5b 的 placeholder 全部改成單引號、`filed` 寫明可以帶 `outcome`、寫明 `legacy` 是 `null` 時不開 issue；驗證：`followup-ledger` 全部通過
