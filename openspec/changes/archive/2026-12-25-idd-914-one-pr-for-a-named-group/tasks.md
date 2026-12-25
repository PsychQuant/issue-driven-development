## 1. 測試

- [x] 1.1 Example「what the close stage answers for a group」：`close-stage` 的 `scenarios.sh` 逐列跑 `run` 與 `confirm-close`；驗證：在 main 的 `close-stage.py` 上 `init --group` 就是用法錯誤
- [x] 1.2 Example「what is asked of each issue of a group」：新的 suite `issue-group`；驗證：main 沒有這個程式
- [x] 1.3 Example「what Step 0.2 makes of a call」與「argument forms」的新列：`skill-arg-parsing` 與 `rest-queue`；驗證：main 把 `--one-pr` 當成不認得的旗標
- [x] 1.4 Example「what each step is given」：`merge-and-close-contract` 執行 SKILL.md 的區塊；驗證：main 的區塊只帶主 issue
- [x] 1.5 獨立審查之後：Example「what the close stage answers for a group」與「what each step is given」的新列、`idd-verify` 的 Example「what is read for each issue of a review」（`verify-external-writes`、`process-attachments-cwd`、`spec-wrapper-contract`）、Step 0.6（`cloud-session`）；驗證：修正前都失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `close-stage.py` 的 `init --group`、`gate`、`run`、`confirm-close`
- [x] 2.2 [after: 1.2] `issue-group.py start` 與 `diagnosed`
- [x] 2.3 [after: 1.3, 1.4] `rest-queue.py args`、`idd-all` 的各個區塊、`idd-verify` 的分區段格式
- [x] 2.4 [after: 1.5] `close-stage.py` 的覆蓋率行、`left_out` 與嚴格的 `group`；`issue-group.py others`；`idd-verify` 逐張讀；`idd-all` 的 Step 0.6、0.7、Phase 2、5、6

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2, 2.3] `references/issue-group.md` 與其他說明文字一致，`CHANGELOG.md` 列出 change
