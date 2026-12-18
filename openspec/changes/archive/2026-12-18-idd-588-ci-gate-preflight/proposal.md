**GitHub-side tracker**: #588

## Why

`/idd-all` 只在 Phase 4.5 與 close stage 才知道本機 CI 閘門有沒有設定。repo 的 `.claude/.idd/local.json` 沒有 `ci` 時（新安裝的預設狀態），unattended run 會先把實作與兩輪 verify 做完（每輪約 150 萬 subagent token、約 30 分鐘），然後停在閘門、不能開 PR 也不能合併。使用者隔天補上設定後，run-state 已超過 24 小時，同一個 commit 還要再 verify 一次。

## What Changes

- `idd-ci-gate.sh` 新增 `status [--cwd <clone>]`：以 `run` 的同一套檢查讀設定，不執行指令、不建 worktree、不寫紀錄。結果是封閉列舉：0 configured（另印 `COMMAND_SHA256=`）、3 not-configured、4 error、10 remote。
- 新增 `scripts/ci-preflight.sh --stage <start|implement> --interaction <…> --cwd <clone>`：問 `status`，印一行 `→ CI gate:` 的處置。
- `idd-all` Step 0.65（mode 定案之後，每個 run 一次；rest mode 整個 run 一次）：告知。attended 立刻問指令；unattended 立刻告訴使用者這次 run 的 code work 會在 Phase 3 之前停下。這一步不停下 run，因為這時還不知道 issue 是不是 meeting。
- `idd-all` Phase 2.9（code work 進 Phase 3 之前）：結束碼的處置與 Phase 4.5 相同，提前到實作之前。本機、unattended、沒有指令時停下，不實作、不 verify、不寫 config，到 Phase 6 回報怎麼設定。meeting 不經過這一步；雲端 session 沒有指令時照舊由遠端 CI 決定。
- 24 小時的 run-state 期限不放寬；`idd-all` 的 Phase 5c 寫明為什麼 HEAD 與 merge base 沒變也要重新 verify。

## Non-Goals

- 在 Phase 0 就停下 unattended run（meeting issue 不需要閘門，而 type 要到 Diagnosis 才知道）。
- rest mode 在沒有設定時整個 run 不開始（「整個 run 停下」是封閉列舉；這裡照「那一張停下」處理）。
- 放寬 24 小時的 run-state 期限，或讓只因閘門停下的 run 沿用上一份乾淨的 verify 報告。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 新增 `status`，以及 `idd-all` 在實作之前檢查閘門設定的兩個位置。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/ci-preflight.sh`
  - New: `plugins/issue-driven-dev/scripts/tests/ci-preflight/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
