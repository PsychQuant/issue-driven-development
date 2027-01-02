**GitHub-side tracker**: #982

## Problem

預設 branch 有 `CODEOWNERS` 時，`pr-check` 一律回 `ask`，不看這次改了哪些檔。`/idd-all rest` 沒有人在場，所以每一張都只推 branch、不開 PR，也就不會合併。人同意過也沒有地方記。

## Root Cause

檢查只用 `git ls-tree` 看三個路徑有沒有這個檔，不讀內容。rest 接手 open PR 之前與合併之前用的是同一個判斷。

## Proposed Solution

- 新的 `scripts/lib/codeowners.py` 判斷改到的路徑有沒有別的 owner，三個呼叫端都用它。讀不到、讀不懂都問人。
- PR 已經開著時，push 之前也問同一件事。
- `rest-queue.py start` 說出這個 repo 有 `CODEOWNERS`；`--codeowners-agreed` 記下人對這一個 run 的同意，只回答這一個理由。
- close stage 合併之前多讀有沒有還沒完成的 review 請求，也再問一次改到的路徑有沒有別的 owner；有就停在 verified 留給 owner，看不看得到請求都一樣（維護者 2027-01-01 的決定）。owner 沒有寫入權時也停，這是實作的選擇。
- 指名 issue 的 run 要 push 到自己的 open PR 而會請到人時，人在對話裡同意後帶 `--person-agreed yes`。
- `keep-commits.sh` 不看 owner：commit 只在那個容器裡，弄丟更糟。

## Non-Goals

- 不找出是哪一個 owner，也不算「最後符合的規則」：後面的規則取消 owner 時仍然會問。
- 不改 `@` 到帳號與 close 關鍵字的檢查。
- 不改開 draft PR 的流程（#903）。

## Success Criteria

- 改到的檔沒有別的 owner 時，`pr-check` 回 `open`。
- 有人被請 review 的 PR，與改到有別的 owner 的檔的 PR，都不會自動合併。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `idd-all-rest`, `cloud-session-runtime`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/codeowners.py, plugins/issue-driven-dev/scripts/tests/codeowners/test.sh
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/lib/intent.py, plugins/issue-driven-dev/scripts/lib/reststate.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md
