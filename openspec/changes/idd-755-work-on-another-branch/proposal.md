**GitHub-side tracker**: #755

## Problem

一張 issue 的解法是收尾另一張 issue 既有的分支時，`/idd-all` 沒有可以照做的走法。`### Blocking` 不空時它會停下，但沒有說下一步要跑哪一張。

## Root Cause

- 沒有固定的寫法說「這張的工作在 #M 的分支上」：`idd-diagnose` 只查這張自己的 PR 與 branch，`idd-update` 把依賴寫成自由文字。
- `/idd-all` 停下時只照抄阻擋的原文。

## Proposed Solution

照 2026-12-17 的決定：

- `idd-diagnose` 在 Diagnosis 的 `### Existing work` 寫固定的一行「工作在 #M 的分支上」，`idd-update` 把它寫進正文的 `### Blocking`，#M 關閉後拿掉。
- `/idd-all` 因 `### Blocking` 停下，而且裡面有這一行時，多印一行：先跑 `/idd-all #M`，再回頭看這一張。
- 讀那一行的函式放在 `actionability.sh`，只取出號碼。

## Non-Goals

- 不放寬合併前「每個 commit 都引用這張 issue」的檢查。多張 issue 共用一條分支時，仍停在 verified 由人處理。
- `/idd-all` 不自己轉去跑 #M。
- 不改 gate 的判定，也不改 `idd-plan` 與 `idd-implement` 停下時的訊息。

## Success Criteria

- 有那一行時，停下的訊息寫出 `/idd-all #M`；其他阻擋、指到自己、沒有號碼、別的 repo 的 issue，都不多印。
- gate 對這一行的判定與其他阻擋相同。

## Impact

- Affected specs: `actionability-gate`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/actionability.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/skills/idd-update/SKILL.md, plugins/issue-driven-dev/references/actionability-gate.md, plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh, plugins/issue-driven-dev/CHANGELOG.md
