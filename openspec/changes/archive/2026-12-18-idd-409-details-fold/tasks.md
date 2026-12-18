測試在 `plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh` 的 I 段，檢查上方有 `spec-example: in-place-correction / <details> in a correction`。先寫測試、看到失敗，再改。

## 1. 測試

- [x] 1.1 為 Example 表的每一列寫檢查（compose 與 check 的結束碼），外加拒絕訊息寫出 `<details>`、SKILL 閘門表寫出 `<details>`；驗證：改 helper 前這些檢查失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `_Blocks` 從 `html_block` 與 `html_inline` token 讀出 `<details>` 的開與關，`_fold_depths` 算每一行開頭的深度；驗證：1.1 的「不是標籤」那一列通過
- [x] 2.2 [after: 2.1] `_compose` 比對區段之後每一行與正文結尾的深度，不同就 exit 6；`_verbatim_runs` 把深度大於 0 視同藏起來；驗證：`bash plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh` 全過
- [x] 2.3 [after: 2.2] `skills/idd-edit/SKILL.md` 閘門表補上 `<details>`；驗證：1.1 的 SKILL 檢查通過

## 3. 收尾

- [x] 3.1 [after: 2.3] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 in-place-correction、correct-flow、edit-run、idd-edit、idd-edit-contract；驗證：0 失敗
