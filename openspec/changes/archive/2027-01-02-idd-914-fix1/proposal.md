**GitHub-side tracker**: #914

## Problem

#914 的 verify 第 1 輪找到 18 件事。最重要的兩件都在開工前：另一張 issue 的 `## Current Status` 已經寫著別的 PR，或有一個從 fork 來、branch 名稱剛好相同的 PR 宣告它，整組仍然照做，同一件事會做兩次。其餘的是：替另一張做的修正 commit 沒有照規定的寫法、`/idd-verify #N --pr P` 讀了使用者沒有指名的 issue、引用的文字被當成覆蓋率、兩處主規格還是舊的寫法，以及幾處訊息與說明不對。

## Root Cause

- `issue-group.py` 自己挑證據，只看 E1 與 E3，漏了 E7；而 `check-existing-work.sh` 的證據沒有說 PR 是不是從 fork 來的。
- close stage 只靠 subject 的結尾認出一個 commit 是誰的，但沒有一步把這種寫法寫清楚。
- `idd-verify` Step 0.7 在使用者指名 issue 時，仍然用 PR 正文提到的號碼換掉清單。
- 報告裡的標題與文字行，不論在哪裡都算。

## Proposed Solution

- 證據裡的 E1 與 E7 帶 `fork`。`issue-group.py` 只有一個地方決定什麼是這一組自己的：同一個 repository、不是 fork、主 issue 自己的 branch 開的 PR，E1 與 E7 一樣。其他的工作都擋下那一張並寫出來；查不出來（`unknown`）而有它自己的 branch 或 PR 時也擋。
- commit 的寫法寫在做 commit 的三個地方：`idd-all` Phase 3a 給 `idd-implement` 的話、Phase 4 的修正，以及 `references/batch-and-cluster.md`。訊息與 `rules/commit-issue-reference.md` 說明只是相關的號碼要怎麼寫。
- `idd-verify` 帶 `--pr` 時，使用者指名的 issue 就是清單。只給 `--pr` 而沒有用規格規則時，印一行並寫進報告。有一張宣告 `no behaviour change` 時，每一席都多一條規則，查那個宣告。
- `gate` 只算報告自己的標題與文字行；紀錄裡的 group 讀不懂時，照實說。
- 規格寫窄：只有會合併 PR 的 run 才查別組的 commit，rest run 由接手那一步先查。
- `references/issue-group.md` 寫明 branch 已經 push 之後怎麼拿掉一張。

## Non-Goals

- 不加檢查 commit 寫法的程式：它看不出一個只寫 `(#80)` 的 commit 是替誰做的。
- 不改 `check-existing-work.sh` 的 verdict。單張 issue 得到的答案與以前相同。
- 一組還沒開 PR 就停下時，單獨跑其中另一張仍然查不到它；只在說明文件寫明。

## Success Criteria

- 第 1、2 列的兩種情況，`issue-group.py start` 都停下，並寫出是哪個 PR。
- 這一組自己的 PR 仍然不擋，接著做的流程不變。

## Impact

- Affected specs: `idd-all-issue-group`、`idd-verify`、`north-star-tracker`、`cloud-session-runtime`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/check-existing-work.sh, plugins/issue-driven-dev/scripts/issue-group.py, plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/scripts/lib/reviewrules.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/issue-group.md, plugins/issue-driven-dev/references/batch-and-cluster.md, plugins/issue-driven-dev/references/pr-issue-matching.md, plugins/issue-driven-dev/rules/commit-issue-reference.md, plugins/issue-driven-dev/CHANGELOG.md
