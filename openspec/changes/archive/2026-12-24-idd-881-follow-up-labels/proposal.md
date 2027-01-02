**GitHub-side tracker**: #881

## Problem

後續 issue 的建立指令（`references/ic-r011-checkpoint.md` §1.2，與 `idd-close` Step 3.6 的 residue）固定帶 `confidence:confirmed` 與 `priority:P3`。repo 沒有這兩個 label 時（GitHub 預設就沒有），整個建立被拒絕，那個發現沒有被記下來。

## Root Cause

- `gh issue create` 與 `gh-egress.sh create` 遇到一個不存在的 label 就拒絕整個建立。
- `idd-issue` 從 #439 起先問 `scripts/issue-labels.py resolve`，這兩處沒有跟上。

## Proposed Solution

- 兩處都先跑 `issue-labels.py resolve`，只帶它印出來的 label；沒帶上的由它在 stderr 寫明，列進報告。
- script 跑不起來時不帶 label，照常建立。

## Non-Goals

- 不替 repo 建立 label。
- 不改 §1.4 (b)、(c) 的 `parking-lot` label 與它的稽核字串。

## Success Criteria

- 兩段指令在只有預設 label 的 repo 建得出 issue，並指出少了哪兩個 label。

## Impact

- Affected specs: `idd-ic-r011-checkpoint`
- Affected code:
  - Modified: plugins/issue-driven-dev/references/ic-r011-checkpoint.md, plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh, plugins/issue-driven-dev/CHANGELOG.md
