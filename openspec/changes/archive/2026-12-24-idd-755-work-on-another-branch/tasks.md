## 1. 測試

- [x] 1.1 Example「what the stop of /idd-all says」：`actionability-gate` 把 `/idd-all` 的區塊切出來，對每一列的正文執行；驗證：改之前沒有這個區塊，要印的各列都失敗
- [x] 1.2 `idd-diagnose` 與 `idd-update` 都寫出區塊讀的那個寫法；驗證：改之前兩個檔都沒有

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/actionability.sh` 的 `idd_blocking_branch_issue` 與 `skills/idd-all/SKILL.md` 的區塊；驗證：1.1 通過
- [x] 2.2 [after: 1.2] `skills/idd-diagnose/SKILL.md`、`skills/idd-update/SKILL.md`、`references/actionability-gate.md`；驗證：1.2 通過

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2] `CHANGELOG.md` 列出 change；驗證：讀到這些檔的 suite 與改之前的結果相同
