## 1. 測試

- [x] 1.1 Example「what the close stage answers for a group」：`close-stage` 的 `scenarios.sh` 逐列跑 `run` 與 `confirm-close`；驗證：在 main 的 `close-stage.py` 上 `init --group` 就是用法錯誤
- [x] 1.2 Example「what is asked of each issue of a group」：新的 suite `issue-group`；驗證：main 沒有這個程式
- [x] 1.3 Example「what Step 0.2 makes of a call」與「argument forms」的新列：`skill-arg-parsing` 與 `rest-queue`；驗證：main 把 `--one-pr` 當成不認得的旗標
- [x] 1.4 Example「what each step is given」：`merge-and-close-contract` 執行 SKILL.md 的區塊；驗證：main 的區塊只帶主 issue
- [x] 1.5 獨立審查之後：Example「what the close stage answers for a group」與「what each step is given」的新列、`idd-verify` 的 Example「what is read for each issue of a review」（`verify-external-writes`、`process-attachments-cwd`、`spec-wrapper-contract`）、Step 0.6（`cloud-session`）；驗證：修正前都失敗
- [x] 1.6 Example「what is asked of each issue of a group」的兩列 gate：`issue-group` 用一個假的 `actionability-gate.sh`；驗證：在 9e204a68 上失敗 22 項
- [x] 1.7 Example「the same two checks, one issue at a time」：`diagnosis-resume` 對第二張 issue 跑同樣兩個區塊，並查說明文字；驗證：說明文字的三項在 9e204a68 上失敗，區塊本身原來就收任何號碼
- [x] 1.8 Example「what each step is given」的新列與「what holds a pull request back」的新列：`idd-all-phase4-count` 與 `rest-queue`；驗證：在 9e204a68 上失敗
- [x] 1.9 Example「what the requirements reviewer is asked for」：`verify-round`；驗證：兩張 issue 的那一項在 9e204a68 上失敗
- [x] 1.10 Example「the list at the end of the batch」：`issue-overlap`；驗證：改文字之前失敗兩項

## 2. 實作

- [x] 2.1 [after: 1.1] `close-stage.py` 的 `init --group`、`gate`、`run`、`confirm-close`
- [x] 2.2 [after: 1.2] `issue-group.py start` 與 `diagnosed`
- [x] 2.3 [after: 1.3, 1.4] `rest-queue.py args`、`idd-all` 的各個區塊、`idd-verify` 的分區段格式
- [x] 2.4 [after: 1.5] `close-stage.py` 的覆蓋率行、`left_out` 與嚴格的 `group`；`issue-group.py others`；`idd-verify` 逐張讀；`idd-all` 的 Step 0.6、0.7、Phase 2、5、6
- [x] 2.5 [after: 1.6] `issue-group.py` 改問 `scripts/actionability-gate.sh`，刪掉自己那一份
- [x] 2.6 [after: 1.7] `idd-all` Phase 2：其他每一張走 `diagnosis-resume` 與 `diagnosis-posted` 兩個區塊
- [x] 2.7 [after: 1.8] `idd-all` Phase 5 的 `verify-line`；`close-stage.py` 的 `refused_before`；`rest-queue.py` 的原因文字
- [x] 2.8 [after: 1.9] `reviewrules.py` 與 `verify-round.py rules`；`idd-verify` 的說明
- [x] 2.9 [after: 1.10] `idd-all` 批次一節的說明

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2, 2.3] `references/issue-group.md` 與其他說明文字一致，`CHANGELOG.md` 列出 change
- [x] 3.2 [after: 2.5, 2.6, 2.7, 2.8, 2.9] `CHANGELOG.md` 與 `references/` 補上這幾項；change 改到 2027-01-02 封存，因為 2026-12-30 的封存改過同一個 requirement
