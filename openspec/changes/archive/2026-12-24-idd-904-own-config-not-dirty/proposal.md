**GitHub-side tracker**: #904

## Problem

在沒有忽略 `.claude/.idd/` 的 repo 裡，照 CI 閘門的提示寫好 `.claude/.idd/local.json` 之後，`/idd-all` 的 PR mode 停在「工作樹不乾淨」。擋住它的是 IDD 自己要求寫的檔。

## Root Cause

- 建 branch 之前的檢查列出每一個未追蹤的檔，只略過 `.claude/.idd/state/`。
- CI 閘門只收沒有被 git 追蹤的 `local.json`，所以照指示做一定留下一個未追蹤的檔。

## Proposed Solution

- 這道檢查略過**未追蹤**的 `.claude/.idd/local.json`（repo 頂層或子資料夾裡的都算）。已追蹤而有改動的、已加入索引的，照樣停下。
- 同一道檢查也略過 `.claude/.idd/attachments/issue-<N>/` 底下**未追蹤**的檔：沒有 branch 的 meeting run（#662）不 commit 它們，否則會擋住下一次 run。
- meeting 收尾之後那一行「下一次 PR mode 會停下」的警告，用同一個判斷。

## Non-Goals

- 不替使用者寫忽略規則：寫這個檔的地方有三處，也有人手動寫。
- 不改 `/idd-all-chain` 建 cluster branch 之前的檢查。
- 不略過舊路徑 `.claude/issue-driven-dev.local.json`：CI 閘門不要求寫那個檔。

## Success Criteria

- 只有未追蹤的 `local.json` 時，建出 `idd/N-*` branch，那個檔原樣留著。
- 同時有別的未追蹤檔、`local.json` 已追蹤而有改動、或已加入索引時，照樣停下，不建 branch。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/pr-flow.md, plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh, plugins/issue-driven-dev/CHANGELOG.md
