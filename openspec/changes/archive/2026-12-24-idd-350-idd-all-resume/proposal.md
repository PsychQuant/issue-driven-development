**GitHub-side tracker**: #350

## Problem

一張 issue 做到一半中斷之後再跑 `/idd-all #N`，既有的分支會接著用，但診斷每次都重跑一輪。

## Root Cause

- Phase 2 沒有條件，每次都呼叫 `idd-diagnose`。
- 沒有地方讀得出「診斷之後正文有沒有變」：`idd-update` 每個階段都改正文，修改時間與修改者都分不出那是不是新的內容；雲端 session 也讀不到編輯紀錄。
- 做到一半斷掉的 Diagnosis 與做完的看起來一樣。
- 決定（2026-12-17）：不新增 skill。`/idd-all #N` 自己接續：有受信任的診斷而且之後正文沒有變，就不重新診斷；Phase 欄與最新留言不一致時，以最新的受信任留言為準；不帶 issue 的用法不變。

## Proposed Solution

- `idd-diagnose` 讀正文之前先取它的 digest（不含 `## Current Status`），診斷全部做完之後寫在 Diagnosis 的標題下面。
- `idd-update` 在 `## Current Status` 的標題下留一行封記，之後讀得出那一塊還是不是它寫的樣子。封記對不上時，下一次 `idd-update` 換掉那一塊，並留一行記號，直到重新診斷過一次。
- `scripts/diagnosis-resume.py check` 在 Phase 2 開始時回答能不能沿用。條件全部成立才沿用；不成立、讀不到、分不出來，都照以前重新診斷。
- label 給的 type 與 Diagnosis 不同、之後結過案或被重新打開過，也重新診斷。
- 沿用時印出那則 Diagnosis（有幾天、預設 branch 之後多了幾個 commit）、最新的 Verify 與其他受信任的留言；外人的留言只列數量、作者與網址。這個目錄沒有 issue 的附件時先下載，抓不到就重新診斷。gate、沒有 branch 的 run 的檢查、雲端的前提檢查照跑。

## Non-Goals

- 不新增 skill 或旗標，不做「最近有動靜」的挑選。
- 不因為 Diagnosis 之後的其他留言、標題或程式的改動而重新診斷。
- 封記沒有金鑰：認得出意外的改動，認不出刻意偽造。
- `implemented` 之後再跑，仍然經過 Phase 3。

## Success Criteria

- 診斷做完、正文沒有變：Phase 2 不呼叫 `idd-diagnose`，中間 `idd-update` 跑過幾次都一樣。
- 正文改過任何一個字，包括寫在 Current Status 下面的字：重新診斷。
- 外人的 Diagnosis、斷掉的 Diagnosis、讀不到 GitHub：重新診斷。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `append-vs-modify-discipline`, `meeting-issue-type`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/diagnosis-resume.py, plugins/issue-driven-dev/scripts/tests/diagnosis-resume/test.sh
  - Modified: plugins/issue-driven-dev/scripts/lib/current_status_splice.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/skills/idd-update/SKILL.md, plugins/issue-driven-dev/references/pr-flow.md, plugins/issue-driven-dev/references/third-party-target.md, plugins/issue-driven-dev/references/actionability-gate.md, plugins/issue-driven-dev/references/idd-caller-registry.md, plugins/issue-driven-dev/rules/process-attachments.md, plugins/issue-driven-dev/scripts/tests/idd-update-splice/test.sh, plugins/issue-driven-dev/CHANGELOG.md
