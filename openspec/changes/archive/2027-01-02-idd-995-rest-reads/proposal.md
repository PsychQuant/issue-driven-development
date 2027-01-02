**GitHub-side tracker**: #995

## Problem

雲端要能跑 `/idd-all rest`，但它列 issue 用 GraphQL，雲端擋掉。另外有兩處會停下或清錯：雲端的 clone 沒有 CI 設定，`start` 與 `next` 就停；`cloud-start` 在每一張開始時清掉所有的 show-first hold，連使用者說「先給我看」的也清掉。

## Root Cause

- `rest-queue.py` 的清單、預設 branch 與 issue 狀態都走 GraphQL。REST 沒有「誰最後改過內文」。
- `gate_configured` 沒有單張 run 已有的規則：雲端沒有設定就由遠端 CI 決定。
- hold 沒有寫它管多久。

## Proposed Solution

- 新增 `scripts/lib/openissues.py`：用 REST 讀出同樣的欄位，依 `updated_at`、留言數與 label 快取。
- 內文的最後編輯者照順序判斷：從沒動過就通過；最新的受信任 Diagnosis 帶著現在這份內文的 digest 就通過；其他都歸新的一類 `editor-unknown`，不跑，原因另外寫，不說成外人。
- 雲端沒有 CI 設定時當成由遠端 CI 決定。
- hold 多一欄 `scope`：`run` 管到 session 結束，`issue` 只管那一張，並記下號碼。`cloud-start` 只清別張的；重跑同一張，或沒寫號碼的，都留著。
- 開 issue 的是 app 時不查權限，兩邊讀出的都是 `outsider`。

## Non-Goals

- 雲端仍然拒絕 `rest`。換 container 之後接續、open PR 的讀取、push 走 publish gate、合併與結案，在第二個 PR 做。
- 本機的讀取不變。

## 第二個 PR 開放雲端之前要先做的

- **`## Current Status` 的封記沒有金鑰**：能改正文而沒有寫入權的人（GitHub 的 Moderate 角色）可以清掉 `### Blocking`，再重新算出封記；受信任的 Diagnosis 只替那一段以上的文字擔保。要先有受信任的留言也替這一段擔保，或另有辦法看出是誰改的。
- **正文的 digest 再比一次**：在 `recheck` 與合併之前，各比對一次正文是不是診斷讀的那一份。
- **bot 的留言**：`cloud-start` 把 bot 的留言當成外人，rest 不算。要決定用哪一個，兩邊一致。
- **兩個 clone 的雲端實測**：第一個 container 做到一半就結束，第二個從新的 clone 接續，實際跑過一次。

## Success Criteria

- 同一組 fixture 從兩邊讀，分類與清單相同。
- 150 張 issue 第一次讀約 303 次請求，沒有改變時第二次 3 次。
- 管整個 run 的 hold 不會被下一張清掉。

## Impact

- Affected specs: `idd-all-rest`, `cloud-session-runtime`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/openissues.py, plugins/issue-driven-dev/scripts/tests/rest-reads/test.sh, plugins/issue-driven-dev/scripts/tests/rest-reads/cloud.py
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/lib/cloud-session.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/claude-code-remote-tools.md, plugins/issue-driven-dev/references/working-tree-writers.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/fake-gh.py, plugins/issue-driven-dev/scripts/tests/rest-queue/scenario.py, plugins/issue-driven-dev/scripts/tests/rest-queue/tables_check.py
