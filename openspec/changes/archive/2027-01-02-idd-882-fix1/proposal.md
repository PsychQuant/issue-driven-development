**GitHub-side tracker**: #882

## Problem

第一輪 verify 找到：停在 verify 之前的 run 不看先前的 verify 說過什麼。先前因安全漏洞而擋下的 commit 會被它 push 出去，寫著「由人決定」的 PR 正文會被它換成可以由之後的 rest run 合併。另外，規格與文件有幾處和程式不合：讀不懂的設定檔、只用 `--accept-report` 就能合併、rest 的接手條件，以及值遺失時怎麼停。

## Root Cause

- 原本每次 push 之前都有這次 run 自己的 verify，所以沒有地方需要讀先前的報告。停在 verify 之前的 run 少了這一步。
- 有標記的測試各自從抽出來的一小段開始，沒有從真的停下的狀態或整段 Step 0.2 開始，所以規格寫錯時測試照樣通過。

## Proposed Solution

- 新增 `scripts/earlier-verify.py`：Phase 5 在 push 之前讀 issue 上最新、出自有寫入權限的人或這個帳號的 Verify 報告。還有安全漏洞的列、沒有人回答有沒有，或報告讀不到，就不 push、不開 PR。有 `Needs decision` 或 `Rejected` 的列，或 PR 正文原本寫由人決定時，新的正文照舊寫由人決定。選報告與讀報告用 `close-stage.py` 既有的函式。
- `next` 讀不到 run 的紀錄時，正文也寫由人決定。
- 規格與文件改成程式實際的行為：讀不懂的設定檔讓 run 在 Step 0.2 結束；`--accept-report` 之前先跑一次 `close-stage.py gate`；值遺失時停下並寫出是哪一個；rest 也不接手還有獨立 clone 的 issue。

## Non-Goals

- 本機的 run 因安全漏洞停下時，不另外留下紀錄。
- 不改 `run --accept-report`：它仍然要紀錄裡有那一輪。
- `merged_branch` 有同樣寫錯的一句，在這張 issue 之前就有，留給之後。

## Success Criteria

- 最新的 Verify 有安全漏洞的列時，停在 verify 之前的 run 什麼都不 push。
- 最新的 Verify 有 `Needs decision` 的列時，PR 正文不寫之後的 rest run 可以合併。
- 從真的停下的紀錄開始，跑過 gate 之後 `--accept-report` 才合併。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `idd-all-rest`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/earlier-verify.py, plugins/issue-driven-dev/scripts/tests/earlier-verify/test.sh
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/references/close-stage-rerun.md, plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/CHANGELOG.md
