**GitHub-side tracker**: #646

## Why

`/idd-all` 在 Phase 0 只看 Spectra 的指令在不在。repo 沒有規格目錄時，要到 `idd-implement` 的 spec preflight 才停：那時 Diagnosis 已經貼出、branch 已經建好。#501 與 #646 記的是同一件事，實際發生過三次。CI 閘門的提早檢查已由 #588 做了；剩下的是設定檔被 git 追蹤時，訊息沒有說怎麼修。

## What Changes

- 新的 `scripts/spec-preflight-early.sh`：問同一支 `spec-change.py preflight`，只有確定之後一定會停的答案才停。
- `idd-all` 在印出 path 之後、寫標記與建 branch 之前呼叫它；rest mode 與批次只問一次；`idd-all-chain` 在建 cluster branch 之前問一次。
- `idd-ci-gate.sh` 對被追蹤的 `local.json` 說明怎麼修與先後順序；`references/config-protocol.md` 寫明同一件事。

## Non-Goals

- 這張不自動建規格目錄；`spec-change.py` 有 `init` 子指令時（#503）就不再為它停下。
- CI 閘門對被追蹤的設定檔仍以 4 結束。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 delta。
- `local-ci-gate`: 見 delta。
- `cloud-session-runtime`: 見 delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `local-ci-gate`, `cloud-session-runtime`
- Affected code:
- New: `plugins/issue-driven-dev/scripts/spec-preflight-early.sh`, `plugins/issue-driven-dev/scripts/tests/spec-preflight-early/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`, `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`, `plugins/issue-driven-dev/references/config-protocol.md`
