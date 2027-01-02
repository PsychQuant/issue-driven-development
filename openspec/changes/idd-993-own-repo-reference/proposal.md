**GitHub-side tracker**: #993

## Problem

commit 用 `owner/repo#N` 指自己 repo 的 issue 時，`scripts/issue-ref.py` 的樣式找不到它。commit 分散在好幾個 repo 的工作常常一律這樣寫。結果是：

- `idd-close` Step 1 警告找不到 commit，Step 1.6 的語意檢查整段略過。
- `idd-update` 的 Current Status、`idd-report`、`idd-reorganize` 與 chain 的報告少列 commit。
- 一條 branch 混用兩種寫法時，`idd-verify` 沒有指定輸入就只審後面幾個 commit，而且不說。

## Root Cause

`scripts/lib/issuerefs.py` 的 `git_ere` 只認 `#` 前面沒有 repo 名稱的寫法，為的是不把別的 repo 的 `other/repo#N` 算進來（#348）。它和 `issue-ref.py` 都不知道目前是哪個 repo，所以分不出前面那個名稱就是自己。`idd-close` Step 4.5 與 `no-repo-change.py` 因此各自多拼了一段樣式。

## Proposed Solution

- `git_ere` 多一個 `repo` 參數，同時認 `#N` 與 `<repo>#N`，不分大小寫；不給時輸出與現在逐字相同。
- `issue-ref.py` 加 `--repo OWNER/REPO`。值不是 repo 名稱（包括空的）就以 2 結束、不印樣式，不退回只認 `#N`。
- 呼叫端都帶 issue 所在的 repo；`idd-close` Step 1、Step 1.6、`idd-update` Step 3 與 `idd-issue` Step 4.8 的區塊自己帶這個值。
- `ic-stale.py`、`marketplace-members.py`、`no-repo-change.py` 與 `idd-close` Step 4.5 改用同一個樣式。
- `issueprs.py` 的 `lookup` 在 `origin` 就是 issue 的 repo 時，PR 的文字也認兩種寫法。沒有這一步，`ic-stale.py` 會把這種 PR 合併成的 commit 報成清單可能過時。

## Non-Goals

- 不改會擋人的檢查怎麼認 PR 與 commit：`check-existing-work.sh`、`idd-close` Step 1.5 與 1.55、`rest-queue.py`、`close-stage.py`。
- 程式在另一個 repo 時，那裡的 `#N` 照舊算數。
- repo 改過名時只認傳進來的名稱。

## Success Criteria

- 每一個新的 Example 都有一個改動之前會失敗的測試。
- 不帶 `--repo` 時的輸出逐字不變。

## Impact

- Affected specs: `idd-existing-work-lookup`, `idd-close-final-state`, `distribution-detection`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/issuerefs.py, plugins/issue-driven-dev/scripts/lib/issueprs.py, plugins/issue-driven-dev/scripts/issue-ref.py, plugins/issue-driven-dev/scripts/ic-stale.py, plugins/issue-driven-dev/scripts/marketplace-members.py, plugins/issue-driven-dev/scripts/no-repo-change.py, plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/skills/idd-update/SKILL.md, plugins/issue-driven-dev/skills/idd-issue/SKILL.md, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md, plugins/issue-driven-dev/skills/idd-report/SKILL.md, plugins/issue-driven-dev/skills/idd-reorganize/SKILL.md, plugins/issue-driven-dev/skills/idd-comment/SKILL.md, plugins/issue-driven-dev/references/pr-issue-matching.md, plugins/issue-driven-dev/references/distribution-detection.md, plugins/issue-driven-dev/references/batch-and-cluster.md, plugins/issue-driven-dev/references/usecase-routing.md
