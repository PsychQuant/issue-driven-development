## 1. 證據

- [x] 1.1 requirement「A repository can ask for a pass on several platforms」的欄位：`lib/platformname.py`、`lib/reposettings.py`；驗證：`repo-settings` suite（Example「what the field platforms may hold」）
- [x] 1.2 requirement「Each run produces a record」與「The gate stores its result beside the run state」：`idd-ci-gate.sh`；驗證：`idd-ci-gate` suite
- [x] 1.3 [after: 1.1, 1.2] `lib/platforms.py` 與 `platform-evidence.py`；驗證：`close-stage` suite 的 `platform-text`、`platform-none`（Example「the line about the local CI gate」）、`platform-stranger`

## 2. 使用它的地方

- [x] 2.1 [after: 1.3] `close-stage.py`；驗證：`close-stage` suite 的 `platform-*`（Example「when a commit has passed on a platform」）與 `took-ci-platform`
- [x] 2.2 [after: 1.3] requirement「Open pull requests are handled before the issues」與「A rest run follows the merge setting of the repository」：`rest-queue.py`；驗證：`rest-queue` suite 的 block `a-platform-of-another-machine`
- [x] 2.3 [after: 2.1] `idd-all`（Phase 5、5c）與文件
