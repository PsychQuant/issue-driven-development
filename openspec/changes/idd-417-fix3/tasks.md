## 1. 測試

- [x] 1.1 Example「when a kept round is gone on with」改過與新增的列：`beside.py` 的表，每一種 checkout 的狀態各放在三個位置，附件那一列用真的 `process-attachments.sh download`；其餘的列在 `checkpoint.sh`；驗證：改程式之前失敗
- [x] 1.2 Example「what starts a round from the beginning」改過與新增的列：附件的內容、`verify_forbidden`，在 `checkpoint.sh`；驗證：附件那一列改程式之前失敗，`verify_forbidden` 那一列寫下已有的行為

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] requirement「An engine run that did not finish leaves partial results, not a report」：`verify-round.py` 的 `OWN_FILES` 與 `all_committed`，附件清單前面的 SHA-256，`lib/enginerecords.py` 的 `difference` 對兩輪給同一個原因；驗證：`verify-round` suite 0 失敗
- [x] 2.2 [after: 2.1] 同一條 requirement：不知道什麼時候有變動時照實說，回答說由引擎決定哪幾席接著做，只認 `new` 會取的名稱；驗證：`verify-round` suite 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.2] `verify-round` suite 的 `timeout` 檔；`references/verify-round.md`、`SKILL.md` 的說明與 `CHANGELOG.md` 照改；驗證：文字與程式一致
