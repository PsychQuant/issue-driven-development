**GitHub-side tracker**: #350（以及 #397、#422、#891）

## Problem

整合分支的 verify 找出接續做到一半的 issue 與 chain 的幾個漏洞：

- 接續的 branch 已經有 commit，而沒有裝 ralph-loop 時，Step 0.6 切回預設 branch 再降級，同一張 issue 在預設 branch 上重做一次。
- `idd-diagnose` 因為釐清問題沒有回答而拒絕時，不寫新的 Diagnosis，gate 就讀到舊的那一則而放行。
- Phase 3b 沒有說 branch 已經有它的 change 時怎麼做，會 propose 第二次。
- chain 遇到 0 Blocking、但剩下的 In-scope fix 裡有安全漏洞的 issue 時照樣往下跑，並且 push。
- `idd-all-chain` 的規格只列 PASS、FAIL、SKIPPED，沒有 OPEN 與 △。

## Root Cause

- Step 0.6 假設 branch 是剛建的。
- Phase 2 只認 `Diagnose stopped:` 那一行，不看有沒有新的 Diagnosis。
- `--in-chain` 的 run 不 push，所以不為剩下的安全漏洞停下；chain 沒有接手這個判斷。

## Proposed Solution

- Step 0.6 先數 branch 的 commit；不是 0 或數不出來就停在那條 branch 上。
- Phase 2 在呼叫 `idd-diagnose` 前後各讀一次最新的 Diagnosis 是哪一則；沒有新的就結束。
- 新的 `scripts/spectra-resume.sh` 說出 branch 已經有的 change；Phase 3a 把要修的 Verify 交給 `idd-implement`。
- chain 把這種 root 當成失敗，並在 clone 的 git 設定記下來；Phase 3 看到紀錄就不 push、不開 PR。

## Non-Goals

- 不改 `--in-chain` 的 sub-run 自己怎麼停。
- 不改 `idd-diagnose` 拒絕時印什麼（另一個修正處理）。

## Success Criteria

- 四個情況各有一個修正前會失敗的測試。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `cloud-session-runtime`, `idd-all-chain`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/spectra-resume.sh, plugins/issue-driven-dev/scripts/tests/spectra-resume/test.sh
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md, plugins/issue-driven-dev/references/chain-flow.md, plugins/issue-driven-dev/scripts/diagnosis-resume.py, plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh, plugins/issue-driven-dev/scripts/tests/diagnosis-resume/test.sh, plugins/issue-driven-dev/scripts/tests/run-route/test.sh, plugins/issue-driven-dev/scripts/tests/checkout-keeps-ignored/test.sh
