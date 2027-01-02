## 1. 測試

- [ ] 1.1 Example「what the steps write then」：`plain-summary` suite 的 C18、C19，`clarity-rows` suite 的 D36、D37、E15、E16，`diagnosis-resume` suite 的四項，`in-place-correction` suite 的 G11 後面那一項；驗證：改動之前失敗
- [ ] 1.2 Example「where the block goes」：`plain-summary` suite 的 C18、C21 與 C22；驗證：改動之前失敗
- [ ] 1.3 Example「what the summary asks for」：`clarity-rows` suite 的 C34 到 C36；驗證：改動之前失敗
- [ ] 1.4 Example「what an answer changes」「bodies with backslashes」「what the section says」，還有「what the summary asks then」的 `None`：`clarity-rows` suite 的 C37、C38，`issue-body` suite，`gh-egress-rollout` suite，`plain-summary` suite 的 D6；驗證：釘住現在的行為，改動之前就通過

## 2. 程式

- [ ] 2.1 [after: 1.1] requirement「The logins a text already names are listed by a python3 that loads the parser」：`scripts/lib/parser_python.py`、`idd-edit-helper.py`、`diagnosis-resume.py`、`attach-upload.py`；驗證：`plain-summary`、`clarity-rows`、`diagnosis-resume`、`in-place-correction`、`attach-upload` suite
- [ ] 2.2 [after: 1.2, 2.1] requirement「The fold has one form, and what is added later keeps it」：`summary_fold.py` 用同一支函式，也看 parser 的版本；驗證：`plain-summary`、`residue-prepend-note` suite
- [ ] 2.3 [after: 1.3, 2.1] requirement「The summary of an issue body follows its Clarity rows」：`summary_fold.py todo` 與 `clarity-rows.py` 的訊息；驗證：`clarity-rows` suite

## 3. 說明

- [ ] 3.1 requirement「/idd-clarify SHALL operate in two dispatch modes (scan / update)」「Update mode SHALL preserve IC_R007 verbatim discipline」「An issue body is not changed on its way through a skill」「A body that could not be read is not written back」「The plan, clarify, residue and chain-audit writes go through the wrapper」「Audit trail SHALL be appended to Diagnosis comment」：較早的句子補上摘要與收合；`idd-clarify` 的 SKILL.md、`references/plain-summary.md`、`rules/append-vs-modify.md`；驗證：`clarity-rows`、`issue-body`、`gh-egress-rollout`、`cross-block-vars` suite，其餘讀過
- [ ] 3.2 CHANGELOG 的 #352 那一條；驗證：讀過
