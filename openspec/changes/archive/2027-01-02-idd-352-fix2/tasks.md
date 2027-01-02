## 1. 測試

- [x] 1.1 Example「where the quotation goes」：`plain-summary` suite 的 A 節與 `baseline-tag-guard` suite；驗證：改動之前失敗
- [x] 1.2 Example「where the block goes」「what the summary asks then」：`plain-summary` suite 的 C18 到 C20、D14 到 D16；驗證：改動之前失敗（D15 與 D16 釘住現在的行為）
- [x] 1.3 Example「what the summary asks for」：`clarity-rows` suite 的 C26 到 C33；驗證：改動之前失敗（C26 與 C27 釘住現在的行為）
- [x] 1.4 Example「what Step 3.6 reads as the Residue」：`residue-prepend-note` suite 的 G16 到 G20；驗證：改動之前失敗（G20 釘住現在的行為）

## 2. 程式

- [x] 2.1 [after: 1.1, 1.2] requirement「The fold has one form, and what is added later keeps it」：`idd-issue` 的 `--from-discussion` 區塊、`summary_fold.py` 拿掉 `html` 並找另一個 `python3`、`current_status_splice.py` 的式子；驗證：`plain-summary`、`baseline-tag-guard`、`idd-update-splice` suite，另在 bash 3.2、5.2、5.3 與 zsh 各跑一次那個區塊
- [x] 2.2 [after: 1.2] requirement「Issue bodies, Diagnoses and verify reports open with a short plain summary」：`summary_fold.py todo`；驗證：`plain-summary` suite
- [x] 2.3 [after: 1.3, 2.1] requirement「The summary of an issue body follows its Clarity rows」：`clarity-rows.py` 的訊息、`idd-issue` 的 multi-finding；驗證：`clarity-rows` suite
- [x] 2.4 [after: 1.4, 2.1] requirement「The Residue ends with the fold it stands in」：`idd-close` Step 3.6；驗證：`residue-prepend-note`、`close-cloud` suite

## 3. 說明

- [x] 3.1 requirement「The summary of a verify report does not change what the gate reads」：`references/plain-summary.md` 與 `idd-verify`；`idd-diagnose` Step 4、`discussions-intake.md`、`append-vs-modify.md`；驗證：`plain-summary` suite，其餘讀過
- [x] 3.2 CHANGELOG 的 #352 那一條；驗證：讀過
