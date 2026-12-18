**GitHub-side tracker**: #541

## Why

同一台機器上兩個 session 各自對同一個 repo 跑 `idd-ci-gate.sh`，`ci.command` 相同。其中一方停掉自己的閘門之後，把另一方正在跑的檢查當成自己的殘留行程終止了；另一方的閘門於是回報 `fail`、`Exit code: -15`，紀錄與測試失敗只差在結束碼。這張 issue 要的三項裡，`idd-all` 的說明（第二項）已經在 PR #731 做完；剩下兩項會改變 `local-ci-gate` 描述的輸出，所以走這個 change：

1. 閘門沒有給 session 辨認「哪一組行程是我的」的依據：暫存目錄的名稱是隨機的，兩邊的指令列相同。
2. 檢查被訊號終止時，紀錄看不出它與測試失敗不同。

## What Changes

- 檢查啟動時（不是結束時），閘門在 stdout 印一行 `PGID=<id>`，並把同一個 id 寫進 log 所在資料夾的 `pgid` 檔。`<id>` 是檢查所在的 process group id。沒有啟動檢查的 run（結束碼 3、10，或在檢查之前就回 4）不印。
- 檢查的結束碼是負值（被訊號終止）時，紀錄的結束碼那一行多一句：檢查被哪個訊號終止、不是檢查自己結束。判定仍是 `fail`。
- `idd-all` Phase 4.5 的〈同一台機器上別的 session 的閘門〉補上 `PGID=` 的用途與紀錄的那一句。

## Non-Goals

- 被訊號終止時改回另一個結果（例如 `error`）或自動重跑。
- submodule 初始化那一步的 process group（只印檢查的）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 紀錄那一條加上被訊號終止的句子；新增一條：閘門印出檢查的 process group id。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/ci-gate-stopped/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
