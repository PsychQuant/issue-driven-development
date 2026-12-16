對應 PR #770 verify 第 3 輪報告，列號寫在括號裡。測試在 `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`。

## 1. 測試（先寫、先看到失敗）

- [x] 1.1 為 requirement "A round is identified by its verify report" 的 Example "a renamed row is found again by its key" 寫測試，既有的 decisions 都加上 `key`（第 3 列）
- [x] 1.2 為 requirement "Issues filed in comments without the marker are imported" 改寫 Example "a finding that matches an imported issue" 的測試（改用 `legacy` 清單，同一個號碼寫兩次），並為 requirement "Rows record severity, why no issue was filed, and a refutation" 的 Example "a row is filed with an issue an unmarked comment lists" 寫測試（第 1、5 列）
- [x] 1.3 為 requirement "The current ledger is the newest marked comment by an account with write access" 的 Example "an indented example is neither a ledger nor an unmarked comment" 寫測試（第 4 列）
- [x] 1.4 照 requirement "Damaged data is reported with a reason" 加上不一致的列與 `body: null`；照 requirement "The ledger comment carries its data on the first line" 確認同一份報告套兩次的第一行相同（第 9、15、16 列）
- [x] 1.5 為 requirement "idd-verify consults the ledgers before it files a follow-up issue" 與 "A ledger that cannot be read does not block the verify round" 的文字寫檢查：`legacy` 清單、先看 `legacy`、以又出現為準、整批略過只為沒有列的、新列的原因被拒、退回只處理剩下的、Step 0 的摘要、指令區塊整段的引號、兩種失敗共用的那一段寫不帶標記（第 2、6、7、8、11、12、13、14 列）；驗證：1.1 到 1.5 在還沒改時共 37 項失敗

## 2. 實作

- [x] 2.1 [after: 1.5] `followup-ledger.py`：`key`、`legacy` 清單、第一行不去縮排、`filed` 用 `legacy` 的 issue、一致性檢查、明寫的 `null`、列的鍵固定順序
- [x] 2.2 [after: 2.1] `skills/idd-verify/SKILL.md` Step 5b 與 Step 0 的摘要、`references/ic-r011-checkpoint.md` 4.2
- [x] 2.3 [after: 2.2] `CHANGELOG.md`；跑 `followup-ledger`、`verify-external-writes`、`verify-scratch-paths`、`skill-description-contract` 四組，結束碼都是 0
