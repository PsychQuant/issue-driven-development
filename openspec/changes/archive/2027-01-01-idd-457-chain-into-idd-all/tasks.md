## 1. 測試

- [x] 1.1 `chain` suite：佇列、上限、開關、epic、sub-run、outcome、合併；驗證：改動之前沒有 `chain-queue.py`，全部失敗
- [x] 1.2 `skill-arg-parsing`、`run-route`、`close-stage`、`rest-queue` 的列改成新的行為；驗證：改動之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「A run of idd-all solves the issues it derives, in one pull request」、「The chain has two hard limits」、「A run chains unless something turns the chain off」、「An epic is solved through its children」：`chain-queue.py`、`lib/chainstate.py`；驗證：`chain` suite
- [x] 2.2 [after: 1.1] requirement「The pull request of a chain is merged when every issue in it passes」與「An issue that does not pass stops the merge, and a failed one the queue」：`close-stage.py`、`chain-outcome.sh`、`keep-commits.sh`；驗證：`chain` 與 `close-stage` suite
- [x] 2.3 [after: 2.1] `idd-all` 的 Step 0.1、0.4、0.5、0.7、Phase 4、4.2、5、5c、6；驗證：`chain`、`skill-arg-parsing`、`cross-block-vars` suite
- [x] 2.4 [after: 2.3] 移除 skill `idd-all-chain` 與只有它用的 helper；references、README、`usecase-routing.md`、`docs/commands.md`、`docs/workflows.md` 改成一致；驗證：`chain` suite 的 `text` 一組、`doc-sync-sweep`、`spec-path-refs`

## 3. 獨立審查之後的修正

- [x] 3.1 `chain` suite 新增 `people`、`held`、`unfinished`、`owner`、`rerun` 五組；驗證：修正之前每一組都有失敗
- [x] 3.2 [after: 3.1] requirement「Only text of people who can write decides what a chain solves」：`lib/intent.py` 的 `outsider`、`chain-queue.py`、`close-stage.py`、`tracker-check.py`；驗證：`chain` suite 的 `people`
- [x] 3.3 [after: 3.1] requirement「An open security vulnerability keeps the branch in the clone」：`chain-queue.py record` 先寫紀錄，`keep-commits.sh --check` 在結果沒有記下時拒絕；驗證：`chain` suite 的 `held`
- [x] 3.4 [after: 3.1] requirement「A chain belongs to one run」與「The next run of the root takes up a chain that was not merged」：`chain-queue.py start`、`lib/chainstate.py`、`close-stage.py`；驗證：`chain` suite 的 `owner`、`rerun`、`unfinished`

## 4. 第二次獨立審查之後的修正

- [x] 4.1 `chain` suite 新增 `rerun-doubt` 與 `rerun-branch` 兩組：epic 上別人的話、改過的正文、不在清單上的 child、`open` 之後再跑、超過一天的 verify、等待中的 issue、失效的扣住紀錄（內容還在時不拿掉）、換 clone、不在清單上的巢狀 epic；驗證：`chain` suite
- [x] 4.2 [after: 4.1] requirement「The next run of the root takes up a chain that was not merged」：`chain-queue.py start`、`lib/chainstate.py`、`close-stage.py` 的 `chain_parts` 與 reset、`keep-commits.sh` 的訊息；驗證：`chain` suite 的 `rerun-doubt`、`rerun-branch`
