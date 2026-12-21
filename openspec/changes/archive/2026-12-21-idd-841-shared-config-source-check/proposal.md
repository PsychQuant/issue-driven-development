**GitHub-side tracker**: #841

## Why

`.claude/.idd/local.json` 裡有兩段文字會交給 shell：`ci.command`（`idd-ci-gate.sh` 讀）與 `project_tests.test_command`（`project-test.py` 讀）。兩者都只接受 repo 自己未追蹤、屬於使用者、group 與 others 不可寫、不經過 symlink 的那個檔。這項檢查各寫了一份，`idd-clone.py` 複製 `ci` 欄位時還有第三份。條件加在其中一份，到不了另外兩份。

## What Changes

- 新增 `scripts/lib/configsource.py`：這項檢查唯一的實作。三個讀取端都呼叫它，各自保留自己執行 git 的方式與拒絕時的結束碼。
- 閘門的 Python 從 stdin 以 `-I` 執行，所以依檔案路徑載入這個模組；載不到就 exit 4，不會退成不檢查。
- 新 suite `config-source`：模組的每一個條件一列，並以「換成一律拒絕的模組」確認三個讀取端都問它。
- 閘門另外的三個條件逐條定案，都留在閘門、不套用到 `project-test.py`，原因寫進 `project-test-policy`。

## Non-Goals

- 不改任何一個讀取端接受或拒絕的結果，只有兩處訊息的措辭統一（`.claude` 不是資料夾時；`idd-clone.py` 的拒絕原因）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 新增一條 requirement，見 delta。
- `project-test-policy`: 新增一條 requirement，見 delta。

## Impact

- Affected specs: `local-ci-gate`, `project-test-policy`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/lib/configsource.py`, `plugins/issue-driven-dev/scripts/tests/config-source/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`, `plugins/issue-driven-dev/scripts/project-test.py`, `plugins/issue-driven-dev/scripts/idd-clone.py`, `plugins/issue-driven-dev/references/config-protocol.md`, `plugins/issue-driven-dev/CHANGELOG.md`
