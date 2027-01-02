## 1. 測試

- [x] 1.1 Example「what Step 3.6 reads as the Residue」：`residue-prepend-note` suite 的 G13 到 G18；驗證：改動之前失敗
- [x] 1.2 Example「where the block goes」「what the summary asks then」「where the quotation goes」：`plain-summary` suite 的 A、C、D 節與 `gh-egress-rollout` suite；驗證：改動之前失敗
- [x] 1.3 Example「what the summary asks for」：`clarity-rows` suite 的 C16 到 C27 與 E0，`gh-egress-rollout` suite 的 Step 4.6；驗證：改動之前失敗
- [x] 1.4 隨機測試 `plain-summary/random_folds.py`，經過 `summary_fold.py put`、Step 3.6 的那兩句、`--from-discussion` 的區塊；驗證：三種在改動之前都失敗
- [x] 1.5 Example「which folds stand above Current Status」「which replacement is written」「what the gate reads」「what the summary may say about a missing review」：`idd-update-splice`、`in-place-correction`、`verify-gate` suite；驗證：這幾個釘住現在的行為，改動之前就通過

## 2. 程式

- [x] 2.1 [after: 1.2, 1.4] requirement「The fold has one form, and what is added later keeps it」：`folds` 成為唯一的讀法，`summary_fold.py put` 與 `html`，`idd-issue` 的引用；驗證：`plain-summary`、`idd-update-splice` suite
- [x] 2.2 [after: 1.1, 2.1] requirement「The Residue ends with the fold it stands in」：`idd-close` Step 3.6；驗證：`residue-prepend-note`、`close-cloud` suite
- [x] 2.3 [after: 1.3, 2.1] requirement「The summary of an issue body follows its Clarity rows」「One helper lists the unanswered rows and writes several back at once」「Source preservation guard SHALL apply across all modes」：`clarity-rows.py`、`idd-clarify` Step 6、`idd-issue` Step 4.6；驗證：`clarity-rows`、`gh-egress-rollout`、`third-party-target` suite
- [x] 2.4 [after: 2.1] requirement「Issue bodies, Diagnoses and verify reports open with a short plain summary」：Layer V Deferred Record 與 Step 3.8；驗證：`plain-summary`、`gh-egress-rollout` suite

## 3. 說明

- [x] 3.1 [after: 1.5] requirement「The summary of a verify report does not change what the gate reads」「An update of Current Status keeps the audit blocks below it」：`references/plain-summary.md`、`idd-verify`、`idd-edit`、`idd-update` 的說明，以及另外兩份 reference；驗證：`verify-gate`、`idd-update-splice` suite
- [x] 3.2 CHANGELOG 的 #352 那一條；驗證：讀過
