**GitHub-side tracker**: #891（以及 #350、#422）

## Problem

整合分支的第二輪 verify 找出三件事：

- chain 判斷一張 issue 有沒有通過 verify 時，只看 issue 正文裡的 phase，不問 gate；要不要把 cluster branch 留在本機的紀錄，也只在 phase 是 `needs-fix` 時才寫，而且沒有問 `Needs decision` 的列。
- Phase 2 的區塊遺失引數時，`idd-all` 照樣花一次診斷，之後又因為讀不到先前那一則 Diagnosis 的網址而停下，回報成沒有貼出新的 Diagnosis。
- branch 已經封存了它的 change 時，之後重新做的 Diagnosis 或維護者的新決定不會被實作。

## Root Cause

- issue 正文是作者也能寫的文字，chain 卻把它當成唯一的依據。
- Phase 2 的表把「引數遺失」與「這張要重新診斷」放在同一列。
- Phase 3b 的 `archived` 那一列只列出 Verify 的列。

## Proposed Solution

- 新的 `scripts/chain-outcome.sh` 判斷一次 sub-run 怎麼結束：phase 只取自唯一的 `## Current Status`，`verified` 另外要 gate 對 HEAD 說乾淨；不乾淨而且沒有人排除安全漏洞時一律寫紀錄。確定沒有加任何東西的 run 不寫。
- Phase 2 遺失引數或讀不到最新的 Diagnosis 時先重跑區塊，不先診斷；診斷之後讀不到時回報「無法確認」。
- `spectra-resume.sh` 多印封存的時間；Phase 3b 拿 change 與 Diagnosis、之後的決定對一遍，沒有涵蓋的部分做成下一個 `idd-<N>-fix<k>`。

## Non-Goals

- 不改 `--in-chain` 的 sub-run 自己怎麼停。
- 不改 `idd-all` 單獨跑時 push 之前的檢查。

## Success Criteria

- 每一件事各有一個修正前會失敗的測試。

## Impact

- Affected specs: `idd-all-chain`, `idd-pr-hitl-modes`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/chain-outcome.sh
  - Modified: plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/chain-flow.md, plugins/issue-driven-dev/scripts/lib/current_status_splice.py, plugins/issue-driven-dev/scripts/diagnosis-resume.py, plugins/issue-driven-dev/scripts/spectra-resume.sh, plugins/issue-driven-dev/scripts/tests/run-route/test.sh, plugins/issue-driven-dev/scripts/tests/diagnosis-resume/test.sh, plugins/issue-driven-dev/scripts/tests/spectra-resume/test.sh
