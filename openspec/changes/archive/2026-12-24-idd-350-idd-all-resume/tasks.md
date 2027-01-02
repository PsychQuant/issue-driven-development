## 1. 測試

- [x] 1.1 Example「what happened after the diagnosis」：`diagnosis-resume` 對每一列跑 idd-diagnose、idd-update、idd-all 的區塊；驗證：改之前沒有這些區塊，全部失敗
- [x] 1.2 Example「the Phase field against the newest comment」：`diagnosis-resume`；驗證：改之前失敗
- [x] 1.3 Example「the seal and the block」：`diagnosis-resume`；驗證：改之前沒有封記，失敗

## 2. 實作

- [x] 2.1 [after: 1.3] `scripts/lib/current_status_splice.py` 寫封記、讀封記；驗證：1.3 與 `idd-update-splice` 通過
- [x] 2.2 [after: 2.1] `scripts/diagnosis-resume.py`；驗證：1.1、1.2 通過
- [x] 2.3 [after: 2.2] `idd-all` Phase 2、`idd-diagnose` Step 1 與 Step 5、`idd-update` Step 5；驗證：1.1 跑的是 SKILL.md 裡切出來的區塊

- [x] 2.4 [after: 2.3] 獨立審查的九點（結案與重開、type、封記被換掉、Verify 的全文、附件、輸出順序、封記的界限、過時的句子、前提的時間）；驗證：`diagnosis-resume` 新增的項目對改之前的程式失敗

## 3. 收尾

- [x] 3.1 [after: 2.3] `references/pr-flow.md`、`references/third-party-target.md` 與 `CHANGELOG.md`；驗證：讀到這些檔的 suite 與改之前的結果相同
