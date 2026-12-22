## 1. 測試與實作

- [x] 1.1 測試：close-stage 的 rest direct-commit 情境（檢查中被接手、push 期間拿著鎖、stop、origin 有新 commit、別張的 commit、已經推過）
- [x] 1.2 [after: 1.1] `close-stage.py`：`init` 核對 run 的 path，`run_direct` push 之前重查 token，找出已經做過的 push
- [x] 1.3 測試：rest-queue 的 direct-commit run（兩張之間不帶 commit、接手、`ahead` 與 `resume`、報告、`dirs`）
- [x] 1.4 [after: 1.3] `rest-queue.py` 與 `lib/reststate.py`：`start`、`next`、`report`
- [x] 1.5 [after: 1.4] `skills/idd-all/SKILL.md`、`docs/`、`references/`、README 改到一致
