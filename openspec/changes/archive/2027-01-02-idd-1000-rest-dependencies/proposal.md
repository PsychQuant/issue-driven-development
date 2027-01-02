**GitHub-side tracker**: #1000

## Problem

`rest` 挑 issue 時不看依賴。A 停在 verified 還沒合併時，依賴 A 的 B 仍會從沒有 A 的預設 branch 開始做。`/idd-issue --blocked-by` 把依賴寫在 GitHub 原生的依賴與正文的 `> Blocked by #M`，`scripts/rest-queue.py` 兩處都不讀。

## Root Cause

`blocked` 這一類只看正文的 `### Blocking` 段。查詢裡沒有依賴的欄位，也沒有讀正文的那一行。

## Proposed Solution

- 新增 `scripts/lib/dependencies.py`：兩處都讀，回傳還開著的前置、沒做完就結案的前置，與讀不到的原因。
- 有開著的前置時歸 `blocked`；讀不到時歸新的一類 `dependencies-unread`。清單與報告寫出在等哪一張、哪幾張互相等待。
- `recheck` 在實作前再讀一次；接手 open PR 之前也讀一次。
- 前置以「not planned」結案時不再擋，報告寫明。以 duplicate 結案時仍擋住：工作可能還開在另一張，報告請人把依賴改指向那一張。
- 正文那一行可以帶原因：`> Blocked by #M — 原因` 或 `(原因)`，原因裡沒有別的 issue 號。

## Non-Goals

- 不依依賴排順序：`next` 每次重讀清單，前置結案後自然輪到。
- 不解析寫了 repo 名的那一行（#909），只停住並寫明。

## Success Criteria

- 只有原生依賴、只有正文那一行、兩者都有，結果相同。
- 依賴讀不到時不跑，也不寫成被擋住。
- 沒有依賴的 repo，`list` 的輸出逐字不變。

## Impact

- Affected specs: `idd-all-rest`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/dependencies.py, plugins/issue-driven-dev/scripts/tests/rest-dependencies/test.sh
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/scripts/tests/rest-queue/fake-gh.py, plugins/issue-driven-dev/scripts/tests/rest-queue/scenario.py, plugins/issue-driven-dev/scripts/tests/rest-queue/tables_check.py
