**GitHub-side tracker**: #884

## Problem

檢查逾時、系統又不准送訊號時，`idd-ci-gate.sh` 會一直等到檢查自己結束，`ci.timeout_seconds` 沒有作用，也沒有任何說明。

## Root Cause

- `run_group` 最後的 `proc.wait()` 沒有上限。`kill_group` 被拒時回 `False`，寬限期與 SIGKILL 都略過，接著就是這一行。
- 訊號送得出去但沒有作用時，寬限期之後同樣停在這一行。

## Proposed Solution

- 最後的等待以 `GRACE_SECONDS`（五秒）為上限，連同原有的寬限期最多十秒。
- 超過時在 stderr 印出沒有停掉的 process group，結束碼仍是 2。
- `idd-all` Phase 4.5 的例外清單與 `config-protocol.md` 寫明這種情況。

## Non-Goals

- 不改結束碼與紀錄檔的格式，不新增設定欄位。
- 不去找同一組裡其他停不掉的行程：閘門只看自己啟動的那一個。

## Success Criteria

- 訊號被拒、或送出而沒有作用時，閘門在時限加十秒之內結束，stderr 指出 process group。
- 停得掉的檢查與自己結束的檢查沒有這句話。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/idd-ci-gate/no-signal.py
  - Modified: plugins/issue-driven-dev/scripts/idd-ci-gate.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh, plugins/issue-driven-dev/scripts/tests/ci-gate-stopped/test.sh, plugins/issue-driven-dev/CHANGELOG.md
