## 1. 讀取與寫入

- [x] 1.1 requirement「A repository can leave every merge to a person」：`lib/reposettings.py` 與 `repo-settings.py`；驗證：`repo-settings` suite（Example「what the file on the default branch means for a merge」）

## 2. 使用它的地方

- [x] 2.1 [after: 1.1] `close-stage.py` 的 `init` 與 `run`；驗證：`close-stage` suite 的 `setting-*`（Example「when the close stage meets the repository setting」），改動之前失敗
- [x] 2.2 [after: 1.1] requirement「A rest run follows the merge setting of the repository」與「Open pull requests are handled before the issues」：`rest-queue.py`、`lib/openpr.py`；驗證：`rest-queue` suite 的 block `the-repository-setting`
- [x] 2.3 [after: 1.1] PR 的正文（`idd-all` Phase 5）；驗證：`rest-queue` suite 的 block `the-skill-and-the-pull-requests`，改動之前失敗
- [x] 2.4 [after: 1.1] requirement「Clean verify leads to merge and close」與文件：`idd-all`、`idd-all-chain`、`idd-config`、`config-protocol.md`、`working-tree-writers.md`、`MANIFESTO.md`、`docs/commands.md`
