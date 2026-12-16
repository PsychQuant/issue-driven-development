對應 PR #770 verify 第 2 輪報告，列號寫在括號裡。測試在 `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`。

## 1. 測試（先寫、先看到失敗）

- [x] 1.1 為 requirement "Rows record severity, why no issue was filed, and a refutation" 的 Example "a finding whose filing failed keeps a row" 寫測試，並加上：`new` 對到同一輪的列時清掉判定不成立、`filed` 早於第一次出現被拒、`retitle` 改原因（第 1、7、8、9、14 列）
- [x] 1.2 為 requirement "Issues filed in comments without the marker are imported" 的 Example "a code block, an indented heading and a number in the text" 寫測試（第 6、15 列）
- [x] 1.3 照 requirement "Damaged data is reported with a reason" 與 "The current ledger is the newest marked comment by an account with write access" 修改後的內容寫測試：假值型別、巢狀過深、超長數字、兩列同一個 issue、titles 檔、查不到帳號時 `read` 仍回列而 `apply` 失敗；「找不到 gh」改用空的 PATH 目錄（第 4、10、12 列）
- [x] 1.4 照 requirement "The ledger comment carries its data on the first line" 與 "Row identifiers are issued once and rows are never removed"：空的一輪比對十個欄位，fixture 填入新欄位，再套一次比對輸出相同（第 5、12、18 列）
- [x] 1.5 為 requirement "idd-verify consults the ledgers before it files a follow-up issue" 與 "A ledger that cannot be read does not block the verify round" 的文字寫檢查：步驟順序、每個指令裡每個 placeholder 都在單引號內、`not-filed`、整批略過、同一列只進一次、`legacy` 是 `null` 的段落、三種情況的警告、Step 0 的清單（第 2、3、12、13、16、17 列）；驗證：1.1 到 1.5 在 script 與文字還沒改時共 44 項失敗，其中文字的 11 項在 script 改完之後仍失敗

## 2. 實作

- [x] 2.1 [after: 1.5] `followup-ledger.py`：總閘、留言檔型別、兩列同 issue、`read` 不需帳號、`filed` 一律寫出且不早於第一次出現、匯入規則、`not-filed`、備註欄不截斷、`retitle` 的物件寫法；驗證：1.1 到 1.4 的檢查通過
- [x] 2.2 [after: 2.1] `skills/idd-verify/SKILL.md` Step 5b 重排成「讀、決定歸屬、對應、開、重寫」，改寫失敗的三種情況，Step 0 的清單同步；驗證：1.5 的檢查通過
- [x] 2.3 [after: 2.2] `CHANGELOG.md` 補上這一輪；跑 `followup-ledger`、`verify-external-writes`、`verify-scratch-paths`、`skill-description-contract` 四組，結束碼都是 0
