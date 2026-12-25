## 1. 測試

- [x] 1.1 Example「an entry of the changelog after the merge」：`catch-up` 用真的 git 對每一列做一次合併；驗證：改之前要印那一行的各列失敗，其餘各列前後都相同

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/catch-up.sh`：合併之後比對並印一行；驗證：1.1 通過
- [x] 2.2 [after: 2.1] `skills/idd-all/SKILL.md` Phase 4：看到那一行時先移條目再跑閘門；驗證：`catch-up` 檢查 Phase 4 提到它

## 3. 收尾

- [x] 3.1 [after: 2.2] `CHANGELOG.md` 列出 change；驗證：讀到這兩個檔的 suite 與改之前的結果相同
