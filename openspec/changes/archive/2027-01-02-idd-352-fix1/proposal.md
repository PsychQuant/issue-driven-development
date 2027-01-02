**GitHub-side tracker**: #352

## Problem

#352 的 verify 第 1 輪（PR #1012）找到：

- `/idd-close` Step 3.6 會把清單裡、縮排的、大寫的或程式碼裡的 `</details>` 當成收合的結尾，後面的殘留項目沒有提示就不見了；沒有收合的舊 Diagnosis 也一樣。
- `diagnosis_fold.py` 認不出清單與引用裡的程式碼區塊，會把 Vagueness Pre-check 插進別人的範例，或放到收合外面。
- 摘要寫「要你做的事：沒有」之後，後面的步驟加了要人做的事，摘要沒有跟著改。
- `--from-discussion` 把別人寫的文字放進收合，文字裡的 `</details>` 會提早結束收合。
- 規格與說明有幾句話和程式不同：`idd-update` 認得的收合寫法、`/idd-edit --correct` 拒絕哪些新文字、verify 報告的摘要不能用的字，還有幾個沒寫出來的例外。

## Root Cause

- 找收合的程式有三份：`current_status_splice.py` 用釘版的 Markdown parser，另外兩份是手寫的，只看行首。
- 摘要是建立時寫一次的文字，沒有人負責在後面的步驟更新它。
- 逐字引用與「收合裡不放 HTML」兩條規則互相衝突，沒有寫誰優先。

## Proposed Solution

- 只留一支讀收合的程式：`current_status_splice.py` 的 `folds`，照瀏覽器的方式配對 `<details>`。`diagnosis_fold.py` 改名 `summary_fold.py`，四個子命令都用它；`/idd-close` 的 awk 改回原來的寫法，只多一個「收合結束在第幾行」。
- 留下要人做的事的步驟，在同一次寫入裡改摘要的「要你做的事」：`clarity-rows.py summary` 與 `apply`、`summary_fold.py put` 與 `todo`。Clarity 的列都有答案之後，那一句會拿掉。
- 引用優先：有 HTML 的引用一字不改，放到收合下面；檢查不了就不建立 issue。
- `idd-update`、`/idd-edit` 與 verify 摘要的規則改寫成程式實際的行為，不加新的檢查。

## Non-Goals

- `/idd-edit --correct` 不核對 `<summary>` 那一行，`--replace` 不核對收合的標籤。
- 不檢查 verify 報告的摘要有沒有用到不能用的字；`verify-gate.py` 不改。
- `/idd-all-chain` 的 `### Chain pre-flight` 放的位置不改，只寫明。

## Success Criteria

- 隨機產生的 Diagnosis 裡，加上的一節都在收合的最後，殘留的每一項都讀得到，有沒有收合都一樣。
- 隨機產生的貼文，不管裡面有什麼標籤，issue 的其餘各節都留在收合裡。
- 有 `surfaced` 的列、Layer V Deferred Record 或 Step 4.6 的 placeholder 時，摘要不說「沒有」。

## Impact

- Affected specs: `plain-summary`, `append-vs-modify-discipline`, `idd-close-residue-acknowledgement`, `idd-clarify`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/summary_fold.py, plugins/issue-driven-dev/scripts/tests/plain-summary/random_folds.py
  - Modified: plugins/issue-driven-dev/scripts/lib/current_status_splice.py, plugins/issue-driven-dev/scripts/clarity-rows.py, plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/skills/idd-issue/SKILL.md, plugins/issue-driven-dev/skills/idd-clarify/SKILL.md, plugins/issue-driven-dev/skills/idd-edit/SKILL.md, plugins/issue-driven-dev/skills/idd-update/SKILL.md, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/plain-summary.md, plugins/issue-driven-dev/references/discussions-intake.md, plugins/issue-driven-dev/references/external-agent-delegation.md, plugins/issue-driven-dev/rules/append-vs-modify.md, plugins/issue-driven-dev/CHANGELOG.md
  - Removed: plugins/issue-driven-dev/scripts/lib/diagnosis_fold.py
