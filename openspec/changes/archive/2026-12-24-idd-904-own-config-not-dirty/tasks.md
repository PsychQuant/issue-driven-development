## 1. 測試

- [x] 1.1 Example「what the clean check of the branch setup counts」：`cloud-session` 對每一列建一個 repo，跑建 branch 的區塊；驗證：改之前前兩列失敗，其餘各列前後都停下
- [x] 1.2 同一個 suite 跑 meeting 收尾的區塊：只有未追蹤的 `local.json` 時沒有警告，有別的檔時警告並點名；驗證：改之前第一項失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] `skills/idd-all/SKILL.md` 的兩處判斷；驗證：1.1 與 1.2 通過
- [x] 2.2 `references/pr-flow.md` 的前置條件寫明略過哪兩樣

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2] `CHANGELOG.md` 列出 change；驗證：讀到 `idd-all/SKILL.md` 的 suite 與改之前的結果相同
