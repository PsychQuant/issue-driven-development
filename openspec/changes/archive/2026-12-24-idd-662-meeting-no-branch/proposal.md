**GitHub-side tracker**: #662

## Problem

對一張已經診斷成 meeting 的 issue 跑 `/idd-all`，在 PR path 上會先因為工作樹不乾淨或人在別的 branch 而中止，還沒有讀到 type。停在 diagnosed 時，報告也沒有說怎麼用 `/idd-all` 寫出會議計畫。

## Root Cause

- 建 branch 的區塊只看 path，不看 type。meeting 不寫 code，這些前置條件對它沒有意義。
- 決定（2026-12-17）：開始時先讀最新受信任的診斷；type 已經是 meeting 就不檢查工作樹、不建 branch。

## Proposed Solution

- 建 branch 的區塊先讀最新受信任的 Diagnosis。是 meeting 就印一行、結束，不碰工作樹與 branch；讀不到或還沒有診斷，照原來的流程。
- 建 branch 的區塊把「這個 run 沒有 branch」記在 git 目錄的一個檔裡，之後的步驟都讀它：不收、不切換、不刪除使用者的 branch，報告也不把那上面的 commit 算成這個 run 的。
- 重跑的 Diagnosis 不再是 meeting 或讀不到時，這個 run 沒有 branch 可以實作，在 Phase 2 停下，請使用者再跑一次；降級成 direct-commit 時也一樣。
- 雲端的 run 中止時，保留 commit 的那一步認得沒有 branch 的 run，不 push 使用者的 branch。
- 停在 diagnosed 的報告與 Action items 寫明用 `/idd-all #N --no-pr` 重跑可以寫會議計畫。

## Non-Goals

- 不改怎麼判斷有沒有人在場。
- 不因為已有新的診斷就略過 Phase 2 的診斷。

## Success Criteria

- 有未 commit 的檔、人在別的 branch 上時，已診斷的 meeting 照常往下，目前的 branch、檔案與 branch 清單都不變。
- 其他 type、還沒診斷、讀不到留言、或外人寫的診斷，結果與以前相同。

## Impact

- Affected specs: `meeting-issue-type`, `cloud-session-runtime`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/no-branch-run.sh
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/scripts/keep-commits.sh, plugins/issue-driven-dev/references/claude-code-remote-tools.md, plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh, plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh, plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh, plugins/issue-driven-dev/CHANGELOG.md
