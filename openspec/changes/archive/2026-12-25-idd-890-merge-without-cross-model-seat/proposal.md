**GitHub-side tracker**: #890

## Problem

額度用完時跑的 verify 少了跨模型那一席。維護者看過報告、決定照樣合併時，`close-stage.py run --accept-report` 會拒絕：降級、跨模型沒有完成、reviewers 行不完整各停一次。只剩手動 `gh pr merge`，跳過 close stage 的其他檢查。兩份規格對這種 run 能不能合併的說法也互相矛盾。

## Root Cause

- `accepted_gate` 可以擱置的規則是封閉的三條，不含這一種。
- verify gate 只回一個 `process_gaps`，分不出是哪一個缺口。
- 那一席為什麼沒跑，程式的紀錄隨這一輪的目錄刪掉，close stage 只讀得到報告裡的文字。

## Proposed Solution

- `verify-round.py probe --dir` 留下探測的答案；`check` 在只差這一席時，於 checkout 的 state 資料夾寫一份紀錄，綁報告全文的雜湊與審過的 commit。每一份報告一個檔。
- `verify-gate.py` 多回 `only_quota_gap`。
- 核准的那一行可以寫明沒有跨模型那一席，由 `approval-line --without-cross-model yes` 印出；無人值守時不印。
- `--accept-report` 只認人的帳號寫的 Decision：寫得進這個 repo 的，或 run 用的那個帳號；GitHub App 寫的不算。
- `--accept-report` 三者都成立才擱置這一個缺口，結果、squash 訊息與結案的指示都寫明。

## Non-Goals

- 手動合併之後的 `delete-branch`。
- 有條件或有期限的同意。
- 派出之後才遇到額度用完、被拒絕或雲端沒跑的那一席：照舊停。
- workflow 引擎跑的一輪：它回傳的陣列不說哪些席位完成了，沒有證明就不留紀錄。

## Success Criteria

- 少了這一席、其他都乾淨的一輪，記下明講這一點的決定之後，close stage 合併它。
- 沒有紀錄、還有別的缺口、決定沒有明講、或無人值守時，都不合併。
- 兩份規格與兩份 reference 說法一致。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `idd-verify`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/quotaseat.py
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/verify-gate.py, plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/scripts/lib/commentauthor.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-comment/SKILL.md, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/close-stage-rerun.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/scripts/tests/close-stage/run_parallel.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh, plugins/issue-driven-dev/scripts/tests/verify-gate/test.sh, plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh, plugins/issue-driven-dev/CHANGELOG.md
