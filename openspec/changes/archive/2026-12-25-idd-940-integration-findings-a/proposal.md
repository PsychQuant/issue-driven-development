**GitHub-side tracker**: #940

## Problem

合併 #940、#880、#871、#935 之後，`/idd-all rest` 判斷能不能接手一個 open PR 時，漏看幾種「別人正在做」的跡象：

- `idd-clone.py create --dir` 把 clone 放在指定的位置，記在 `idd-clone-places`；rest 只看 `.claude/worktrees/clone-<N>`，會接手別的 session 正在修的 PR。
- 讀不到 issue 作者時，`check-existing-work.sh` 只把它寫在那一張的原因裡；那一張有自己的 PR 時結論是 `resume`、`errors` 是空的，rest 就當成沒有別的工作。
- issue 的 Current Status 點名的另一個 PR（E7），rest 不算是別的工作。
- branch `idd/<N>-`（標題沒有英文字母與數字時的舊名）push 收、rest 不收。

## Root Cause

四張 issue 各自改同一段流程，彼此的新規則沒有接上：rest 有自己的 branch 規則與自己的證據種類清單，`errors` 沒有收單一 issue 的讀取失敗，clone 的指定位置只有 `idd-clone.py` 與 `idd-workdirs.py` 會查。

## Proposed Solution

- `worked_on_here` 讀 `lib/workdirs.py` 的 `given_places`：有記錄就留給人，clone 現在不在原處也一樣；記錄讀不出來也留給人。
- `check-existing-work.sh` 把單一 issue 的讀取失敗也放進 `errors`，等每一張都判斷完才加，不影響同一次呼叫裡別的 issue。
- `other_work` 也算作者有寫入權的 E7。
- branch 名稱改問 `lib/branchname.py` 的 `is_own`，與 push 同一條規則。

## Non-Goals

- 不讀別台機器上的 clone。
- 不改 rest 對沒有 PR 的 issue 的判斷。

## Success Criteria

- 上面四種情況各有一個修改前會失敗的測試。

## Impact

- Affected specs: `idd-all-rest`, `idd-existing-work-lookup`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/check-existing-work.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/pr-issue-matching.md, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/lib.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/fake-gh.py, plugins/issue-driven-dev/scripts/tests/rest-queue/scenario.py, plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh
