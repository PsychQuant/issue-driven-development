**GitHub-side tracker**: #457（以及 #393）

## Problem

一張 issue 在跑的途中常常帶出別的 issue：sister bug、verify 的 follow-up、tangential、sister concern。把它們一起解的是另一個 skill `/idd-all-chain`，幾乎沒有人記得叫它，所以衍生的 issue 各自再跑一輪、各開一個 PR。它也停在 verified，從來不合併（#393）。

## Root Cause

- 「要不要一起解」做成另一個 skill，使用者每次都得自己想起來。
- chain 的佇列寫在 SKILL.md 的文字裡，跨 Bash 呼叫與 compaction 之後沒有人記得跑到哪一張。
- 收尾階段（`close-stage.py`）只認得一個 PR 一張 issue，多張 issue 的 PR 因此只能交給人。

## Proposed Solution

- `/idd-all` 預設就 chain：#N 通過 verify 之後，這次 run 開的四種 issue 在同一條 branch 上逐一解掉，只開一個 PR；#N 是 epic 時解它的 open children。不問、不需要 flag。
- 新的 `scripts/chain-queue.py` 與 `scripts/lib/chainstate.py` 決定下一張、把佇列留在磁碟；上限 10 張、3 層，沒有 flag 可以提高。
- `close-stage.py` 對多張 issue 的 PR 逐張查 gate，報告的範圍要接得起來並蓋住整條 branch，每一張都通過才合併，合併之後逐張 close；有一張沒通過就停在 verified，寫明原因。
- 關掉的方法兩個：`--no-chain` 管一次，設定 `"chain": false` 管全部。rest mode、雲端 session、direct-commit、讀不到設定時也不 chain。
- issue 與 epic 的清單只在寫的人都有寫入權時才採用；合併前再查一次，epic 也查。
- 沒有合併的 chain 由下一次 `/idd-all #N` 接手：branch 還留著那幾張的 commit 就沿用，改寫過就停下並說明。
- skill `idd-all-chain` 移除，不留別名。

## Non-Goals

- rest mode 不 chain：它一次只有一張 in flight，資料夾、branch、push 與 merge 都綁在那一張的號碼上；衍生的 issue 在重讀清單時接住，各自一個 PR。
- 雲端 session 仍然不合併（#416）。
- 一個 PR 放好幾個 root 不再支援；`/idd-all #a #b` 每張一個 PR。
- 不決定版本號。

## Success Criteria

- `tests/chain` 每一組情境在改動之前都不存在或失敗，改動之後通過。
- 沒有任何使用中的文字還叫人用 `/idd-all-chain`。

## Impact

- Affected specs: `idd-all-chain`, `idd-pr-hitl-modes`, `idd-all-rest`, `idd-spawn-manifest`, `idd-existing-work-lookup`, `idd-worktree-isolation`, `north-star-tracker`, `skill-block-values`, `gh-egress-call-sites`, `cloud-session-runtime`, `actionability-gate`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/chain-queue.py, plugins/issue-driven-dev/scripts/lib/chainstate.py, plugins/issue-driven-dev/scripts/tests/chain/test.sh
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/keep-commits.sh, plugins/issue-driven-dev/scripts/manifest-append.sh, plugins/issue-driven-dev/scripts/chain-outcome.sh, plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/lib/stopmode.py, plugins/issue-driven-dev/scripts/lib/intent.py, plugins/issue-driven-dev/references/chain-flow.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/references/usecase-routing.md
  - Removed: plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md, plugins/issue-driven-dev/scripts/check-diagnosis-readiness.sh, plugins/issue-driven-dev/scripts/issue-body.py
