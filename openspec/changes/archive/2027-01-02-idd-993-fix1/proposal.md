**GitHub-side tracker**: #993

## Problem

#993 的 verify 第 1 輪找到下面這些，都是 `idd-993-own-repo-reference` 帶來的，或在它改到的同一段裡：

- `distribution-detection` 的一個 Example 寫的 note 和程式印的不同，標著它的測試也沒有檢查那一句。
- `marketplace-members.py` 拿到空的 `--issue` 和空的 `--github-repo` 時，不說它不知道是哪個 repo。
- 查 commit 的 requirement 列得不完整：`idd-close` 的兩處摘要不在清單上，`HOST/OWNER/REPO` 在部分步驟會被擋下也沒有寫。
- `idd-comment-reply` 仍寫 `#348` 禁止的子字串比對。
- repo 改過名、設定裡還是舊名稱時，`idd-verify` 仍會少審 commit，`idd-report` 仍會少列。
- `issue-ref.py` 把不合格的 `--repo` 值原樣印出來，那個值可能是帶憑證的網址。
- `idd-issue` Step 4.8 讀 umbrella 的日期時沒有指定 repo，日期不對就安靜地漏掉 commit。

## Root Cause

- Example 的 note 是憑 `untouched` 的寫法寫的，沒有照這一列實際印的。
- `touched()` 先檢查號碼，號碼不對就返回，還沒有看 repo。
- 這兩份 skill 為了搜尋 PR 本來就會取現行的 repo 名稱，但排在查 commit 之後。

## Proposed Solution

- Example 照程式印的寫。
- `marketplace-members.py` 先看 repo，再看號碼。
- `idd-verify` Step 0.5 與 `idd-report` 先取現行名稱，再查 commit。
- `issue-ref.py` 的訊息不帶被拒絕的值。
- `idd-issue` Step 4.8 從 issue 所在的 repo 讀日期，讀不到就停下。
- 規格補上漏列的兩個步驟與兩支不在清單上的 script，並寫明哪幾個區塊只收 `OWNER/REPO`。

## Non-Goals

- 不改其他步驟取名稱的方式：設定裡是舊名稱時，它們仍找不到以新名稱寫的 commit。
- 不改 `run-route.sh` 與 `take-branch.sh` 怎麼認 commit，也不改 `idd-close` Step 4.5 與 `no-repo-change.py` 怎麼認 PR 正文。

## Success Criteria

- 每一個改到的行為都有一項在改動之前會失敗的檢查。

## Impact

- Affected specs: `distribution-detection`, `idd-existing-work-lookup`, `idd-comment-reply`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/marketplace-members.py, plugins/issue-driven-dev/scripts/issue-ref.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/skills/idd-report/SKILL.md, plugins/issue-driven-dev/skills/idd-issue/SKILL.md, plugins/issue-driven-dev/references/pr-issue-matching.md, plugins/issue-driven-dev/CHANGELOG.md, docs/commands.md
