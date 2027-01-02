**GitHub-side tracker**: #352

## Problem

- issue 正文、Diagnosis 與 verify 報告越寫越長，維護者打開 issue 時讀不到重點，也看不出要自己做什麼。
- 維護者 2026-12-17 決定：最上面固定一段白話摘要，細節收進 `<details>`。2027-01-02 看過三份真實內容改成的樣本後，選了「照樣本改三個樣板」。

## Root Cause

- 三個樣板都是寫給下一個 skill 讀的：第一段就是分類、路徑與證據，沒有一段是寫給人的。
- 直接把細節收進 `<details>`，有兩個程式會讀錯：`idd-update` 看到 `## Current Status` 上方有 `<details>` 就不寫；`idd-close` Step 3.6 會把 `</details>` 與雲端 session 加在後面的兩行當成殘留。

## Proposed Solution

- `current_status_splice.py` 認得一種完整的收合區塊，原樣保留；其他 HTML 照舊不寫。
- `idd-close` Step 3.6 讀到收合的結尾就停；殘留自己的 `<details>` 仍算殘留。
- 三個樣板最上面加 3 到 5 行摘要，原本的各節不刪不改，放進一個 `<details>`。verify 報告的判定、Reviewed 與覆蓋率留在外面，因為 gate 只讀得到外面的。
- 共用的寫法放在 `references/plain-summary.md`，三個 skill 只引用。
- `idd-diagnose` Step 3.4 事後加的 Vagueness Pre-check 用 `scripts/lib/diagnosis_fold.py` 放進收合裡。

## Non-Goals

- 已經貼出的 issue、Diagnosis 與報告不改寫。
- 討論 issue、Epic、follow-up issue、Implementation Complete 與 Closing Summary 不改。
- 不檢查摘要好不好讀，也不檢查摘要與下面的內容是不是同一件事；這兩件由人看。
- 不改 `verify-gate.py`。

## Success Criteria

- 新樣式的正文，`idd-update` 第一次與之後每一次都寫得進去，摘要與收合一字不動。
- 收合的 Diagnosis 裡殘留是 `(none)` 時，`/idd-close` 不問。
- 有摘要與收合的 verify 報告，gate 的答案和沒有時相同。

## Impact

- Affected specs: `plain-summary`（新增）, `append-vs-modify-discipline`, `idd-close-residue-acknowledgement`
- Affected code:
  - New: plugins/issue-driven-dev/references/plain-summary.md, plugins/issue-driven-dev/scripts/lib/diagnosis_fold.py, plugins/issue-driven-dev/scripts/tests/plain-summary/test.sh
  - Modified: plugins/issue-driven-dev/scripts/lib/current_status_splice.py, plugins/issue-driven-dev/skills/idd-issue/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/skills/idd-edit/SKILL.md, plugins/issue-driven-dev/skills/idd-update/SKILL.md, plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/scripts/tests/idd-update-splice/test.sh, plugins/issue-driven-dev/scripts/tests/residue-prepend-note/test.sh, plugins/issue-driven-dev/scripts/tests/verify-gate/test.sh, plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh, plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh, plugins/issue-driven-dev/scripts/tests/diagnosis-resume/test.sh, plugins/issue-driven-dev/CHANGELOG.md
