測試在 `plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh`（`spec-example: actionability-gate / which headings make a comment a Diagnosis`）。

## 1. 測試

- [x] 1.1 新 suite `latest-diagnosis`：標題表的每一列、輸入形狀、結束碼，以及每一份 SKILL.md 不再有自己的前綴比對；驗證：修改前失敗
- [x] 1.2 `actionability-gate` suite 的替身 `gh` 改回留言物件（原本回已過濾的字串陣列）；驗證：兩個 bash 全過

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/diagnosis.py` 與 `scripts/latest-diagnosis.py`
- [x] 2.2 [after: 2.1] 六份 SKILL.md、`ghread.py`、`check-diagnosis-readiness.sh` 改用同一條規則；驗證：`close-stage`、`type-source`、`phase6-action-items`、`check-diagnosis-readiness` 全過
