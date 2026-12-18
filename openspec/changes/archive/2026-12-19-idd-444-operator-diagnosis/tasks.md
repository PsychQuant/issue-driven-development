測試在 `plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh`（`spec-example: actionability-gate / whose Diagnosis counts`）。

## 1. 測試

- [x] 1.1 `latest-diagnosis` suite 加作者表的每一列，用只回答 `gh api user` 的替身；驗證：只認 association 的寫法下「執行者自己的 Diagnosis」兩列失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `diagnosis.latest` 接受 operator（字串或只呼叫一次的函式）；`latest-diagnosis.py` 的 `--operator` 與 `gh api user`
- [x] 2.2 [after: 2.1] `references/actionability-gate.md` 的作者段落寫明兩種情況
