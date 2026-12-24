**GitHub-side tracker**: #895

## Problem

建立 follow-up issue 之後，把號碼寫進 `new` 的那一筆而不是 `filed`，`followup-ledger.py apply` 回答 `ok`，那一列仍是 pending，沒有任何說明。

## Root Cause

- `apply` 靠 `key` 認回這一輪已經寫下的列，只更新最近一輪。`new` 的 `issue` 與 `outcome` 不採用，這是重跑同一份報告所需要的，但不採用時沒有說。

## Proposed Solution

- `new` 給了那一列沒有的結果時，`reason` 以 `not taken from new` 開頭，指出是哪一列、該寫進 `filed` 或 `not_filed` 的內容。
- `status`、結束碼與寫出的對照表都不變。
- `idd-verify` Step 5b 與 `references/followup-ledger.md` 寫明看到這一行時要改好再跑一次。

## Non-Goals

- 不改成拒絕：重跑同一份報告時 `new` 照上一次的寫法再寫一次，是規定的做法。
- 不從 `new` 採用號碼：結果只從 `filed` 與 `not_filed` 進來。
- 標題、嚴重度不同時不說明，`retitle` 才改標題。

## Success Criteria

- 號碼寫在 `new` 時，`reason` 指出那一列與該寫進 `filed` 的內容。
- 重跑同一份報告的正常寫法，`reason` 仍是空的。

## Impact

- Affected specs: `verify-followup-ledger`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/followup-ledger.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/followup-ledger.md, plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh, plugins/issue-driven-dev/CHANGELOG.md
