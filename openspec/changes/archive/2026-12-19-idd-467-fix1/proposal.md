**GitHub-side tracker**: #467

## Why

`project-test.py plan` 從工作目錄一路往上層找設定檔，找到的 `project_tests.test_command` 會原樣交給 shell 執行。上層目錄的設定檔可能不是這個 repo 的人放的，被追蹤的設定檔可能來自別人的 commit。`idd-ci-gate.sh` 對同樣性質的 `ci.command` 已經有來源條件，`test_command` 應該相同。

## What Changes

- `test_command` 只從 git 工作樹最上層自己的 `.claude/.idd/local.json` 讀，不往上層或子目錄找，舊檔名不算。
- 那個檔必須沒被追蹤、屬於目前的使用者、group 與 others 不可寫、不經 symbolic link（`.claude` 與 `.claude/.idd` 也一樣，且不能有 `.git`、不能是 submodule）。
- 任何一項不成立，`plan` 回 exit 6、stdout 不印東西、stderr 一句說明；不退回 IDD 自己組的指令。
- `parallel` 與 `workers` 不會被執行，沿用原本往上找的讀法。

## Non-Goals

- 改動 `idd-ci-gate.sh`，或把兩邊的檢查合成一份（另開 follow-up）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `project-test-policy`: requirement「The project_tests config turns parallel runs off and names the project's own command」加上 `test_command` 的來源條件與 exit 6。

## Impact

- Affected specs: `project-test-policy`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/project-test.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/project-test/test.sh`
  - Modified: `plugins/issue-driven-dev/references/project-tests.md`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
