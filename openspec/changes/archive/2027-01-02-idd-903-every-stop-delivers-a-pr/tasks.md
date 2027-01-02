## 1. 開 draft 的工具

- [x] 1.1 requirement「The title and the body of a pull request go through the wrapper」：`gh-egress.sh pr-create --draft`（來自 draft PR 990）；驗證：`gh-egress` suite
- [x] 1.2 requirement「idd-all runs rest mode as a loop over the single-issue pipeline」：`close-stage.py push --draft yes`、`--ready yes`；驗證：`rest-queue` suite

## 2. 交出 PR

- [x] 2.1 [after: 1.1, 1.2] requirement「A run that stops leaves a pull request」「What may not be public is withheld」「The receipt is information and holds no evidence」：`deliver.py` 與 `lib/receipt.py`；驗證：`deliver` suite
- [x] 2.2 [after: 2.1] requirement「The receipt follows the close stage」：`deliver.py section`、`update`、`ready`；驗證：`deliver` suite

## 3. 重跑

- [x] 3.1 [after: 2.1] requirement「A branch that only carries a receipt holds no work」「The branch of a stopped run without work」：`check-existing-work.sh`、`rest-queue.py`；驗證：`check-existing-work`、`rest-queue` suite

## 4. Skill 與文件

- [x] 4.1 [after: 2.2, 3.1] `idd-all`：停下時、Phase 4.5、Phase 5、Phase 6 與 rest 的第 5 步；驗證：`cloud-session`、`merge-and-close-contract` suite
- [x] 4.2 [after: 4.1] `references/run-receipt.md` 與其他規格
