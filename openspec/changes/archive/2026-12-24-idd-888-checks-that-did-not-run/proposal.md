**GitHub-side tracker**: #888

## Problem

`ci.mode` 是 `remote` 時，GitHub 沒有啟動的 job（沒有分配到執行機器，或帳務問題）以 `cancelled` 或 `failure` 結束，close stage 把它當成 CI 失敗：run 停下，訊息像 CI 紅了，還記成這個 commit 的失敗。

## Root Cause

- `close-stage.py` 只讀 `gh pr checks` 的 `bucket`，`fail` 與 `cancel` 放在同一個清單，沒有讀 job。
- `idd-ci-gate.sh` 在 `ci.mode` 是 `remote` 時一律以 10 結束，設定了 `ci.command` 也沒有辦法叫它跑。

## Proposed Solution

- 「沒有跑」要有 GitHub 的兩樣證據：job 的步驟是空的，而且它的 check run 有註記說沒有啟動。對不上、讀不到就算失敗。
- `gh pr checks` 只列每個 check 最新的一次。有 job 沒有啟動時，讀這個 commit 的每一次 check run：先前失敗過、這次 run 記過失敗，或清單讀不完整，就算失敗。因此而略過的 job 分不出來，只寫出名稱。
- 清單上通過的 check 可能蓋住另一個同名的 job。那個 job 失敗過或沒有啟動，照樣算，除非 `run_attempt` 或 workflow run 的資料顯示通過的是同一個 job 重跑的那一次。
- 沒過的 check 全部沒有跑、而且設定了 `ci.command`：對同一個 commit 跑本機 CI 閘門（新的 `--mode local`），由它決定；合併前再讀一次遠端 check，原本沒有啟動的 job 已經重跑時不合併。
- 沒有設定就停下，寫明原因、重跑的指令與怎麼設定；不記成這個 commit 的 CI 失敗。
- 本機模式的 `remote_ci_failed` 寫明哪一項沒有啟動。

## Non-Goals

- run 不自己重跑 GitHub 的 job，由維護者決定要不要。
- 不改發布前對遠端 CI 的要求（`idd-close` 的 distribution sync）。

## Success Criteria

- 有任何一個 check 真的失敗時，不會合併，本機閘門也不會跑。
- 失敗過的 check 重跑之後沒有啟動時，不會合併，本機閘門也不會跑。
- 註記、job 或 check run 的清單讀不到時，和現在一樣停下。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `local-ci-gate`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/lib/ghread.py, plugins/issue-driven-dev/scripts/idd-ci-gate.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/close-stage-rerun.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/MANIFESTO.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py, plugins/issue-driven-dev/scripts/tests/close-stage/fake-ci-gate.py, plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh, plugins/issue-driven-dev/scripts/tests/merge-and-close-contract/test.sh
  - New: plugins/issue-driven-dev/scripts/tests/close-stage/fixtures/real-job-not-acquired.json, plugins/issue-driven-dev/scripts/tests/close-stage/fixtures/real-job-ran-and-failed.json, plugins/issue-driven-dev/scripts/tests/close-stage/fixtures/real-job-cancelled-by-a-person.json, plugins/issue-driven-dev/scripts/tests/close-stage/fixtures/real-check-runs-all.json, plugins/issue-driven-dev/scripts/tests/close-stage/fixtures/real-jobs-of-a-rerun.json
