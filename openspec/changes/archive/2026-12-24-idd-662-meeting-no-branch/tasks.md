## 1. 測試

- [x] 1.1 Example「the branch setup by the type that is known at the start」：`cloud-session` 對每一列建一個 repo，跑建 branch 的區塊；驗證：改之前 type 是 meeting 而讀得到的那三列失敗，其餘各列前後相同
- [x] 1.2 Example「what a run without a branch does after the diagnosis」：`cloud-session` 跑建 branch、Step 0.6 與 Phase 2 的區塊；驗證：改之前沒有 branch 也照常往下，或切走、刪掉使用者的 branch
- [x] 1.3 報告與 Action items 的那一句：`actionability-gate`；驗證：改之前沒有這一句
- [x] 1.4 Example「every early stop of a cloud run keeps its commits」新的一列：`cloud-session` 在沒有 branch 的 run 之後跑 `keep-commits.sh`；驗證：改之前把使用者的 `idd/7-x` push 出去

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3] `skills/idd-all/SKILL.md` 的 Phase 0.5、Phase 2、Phase 6 與 Next Step；驗證：1.1 到 1.3 通過
- [x] 2.2 [after: 1.4] `scripts/keep-commits.sh` 讀 `scripts/lib/no-branch-run.sh`；驗證：1.4 通過

## 3. 收尾

- [x] 3.1 [after: 2.1] `CHANGELOG.md` 列出 change；驗證：讀到 `idd-all/SKILL.md` 的 suite 與改之前的結果相同
