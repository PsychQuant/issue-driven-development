## 1. 測試

- [x] 1.1 Example「which folds stand above Current Status」：`idd-update-splice` suite 的 `fold:` 案例；驗證：改動之前失敗
- [x] 1.2 Example「what Step 3.6 reads as the Residue」：`residue-prepend-note` suite 的 G 節；驗證：改動之前失敗
- [x] 1.3 Example「what each template holds」與「where the block goes」：新的 `plain-summary` suite 從 SKILL.md 取出樣板，並執行 `diagnosis_fold.py`；驗證：改動之前失敗
- [x] 1.4 Example「what the gate reads」「where Process Gaps stands」與「which replacement is written」：`verify-gate` 與 `in-place-correction` suite；驗證：程式不必改，兩者釘住現在的行為

## 2. 讀的程式

- [x] 2.1 [after: 1.1] requirement「An update of Current Status keeps the audit blocks below it」：`current_status_splice.py` 保留完整的收合區塊，`idd-update` 的說明跟著改；驗證：`idd-update-splice`、`diagnosis-resume` suite
- [x] 2.2 [after: 1.2] requirement「The Residue ends with the fold it stands in」：`idd-close` Step 3.6 的 awk；驗證：`residue-prepend-note` suite

## 3. 樣板

- [x] 3.1 [after: 1.3, 2.1, 2.2] requirement「Issue bodies, Diagnoses and verify reports open with a short plain summary」：`idd-issue`、`idd-diagnose`、`idd-verify` 的樣板與 `references/plain-summary.md`；驗證：`plain-summary` suite
- [x] 3.2 [after: 1.3] requirement「The fold has one form, and what is added later keeps it」：`diagnosis_fold.py`、`idd-diagnose` Step 3.4 與 `idd-edit` 的說明；驗證：`plain-summary`、`gh-egress-rollout`、`in-place-correction` suite
- [x] 3.3 [after: 1.4] requirement「The summary of a verify report does not change what the gate reads」：`idd-verify` 樣板的規則；驗證：`verify-gate`、`plain-summary` suite
- [x] 3.4 CHANGELOG 的 `### Changed` 加一條；驗證：讀過
