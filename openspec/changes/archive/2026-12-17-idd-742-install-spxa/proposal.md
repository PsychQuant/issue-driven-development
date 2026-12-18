**GitHub-side tracker**: #742

## Why

機器上沒有 `spectra` 時，spec preflight 回 `install-spectra`，IDD 停下，請人裝桌面版；Linux 沒有桌面版可裝。Spectra 另外在 npm 發布了指令（`@kaochenlong/spxa`，裝出來的名字是 `spxa`）。維護者 2026-12-17 決定：不再用 Swift 小工具管 npm 的子程序、逾時與訊號（那段跑了五輪 verify 都沒收斂），改成有人在場、同意之後，skill 用一個 Bash 指令跑 `npm install -g @kaochenlong/spxa@latest`，時限交給 Bash 工具，裝完重跑 preflight。

## What Changes

- `spec-change.py preflight` 認得 `spxa`：PATH 上有 `spectra` 或 `spxa` 就當作有 Spectra。`init-openspec` 的訊息寫出找到的那個指令。
- 兩者都沒有時仍回 `install-spectra`（結束碼 1），訊息寫出是哪一個原因：桌面版已裝但指令不在 PATH（說明怎麼連結，不提 npm）、Windows（見 #745）、平台不支援、沒有 Node.js、Node.js 太舊、沒有 npm，或可以用 npm 安裝。只有最後一種多一個欄位 `"install": "npm"`。Linux 的訊息不提 `brew --cask`。
- preflight 多兩個只給測試用的旗標 `--platform` 與 `--appdir`，wrapper 不傳。
- 契約第 1 步的 preflight 區塊把 `status` 與結束碼一起驗（`ready`、`third-party` 配 0，三種停止配 1，`error` 配 2），不合就印 `✗ spec preflight:` 並停下。idd-all Step 3b.0 的同一個區塊照改。
- 契約第 1 步新增安裝：`install` 是 `npm`、而且有人在場時問一次；同意就跑契約寫死的那一個 npm 指令，失敗就停下說是 npm 失敗；成功就重跑 preflight 一次，仍是 `install-spectra` 就停下說 `spxa` 不在 PATH。無人值守、沒有 `install`、或不同意時，照舊把訊息轉給人並停下。
- IDD 呼叫 Spectra 的 bash 區塊（契約第 3、4 步、idd-plan 的查詢、idd-all Step 0.35、3b.0.5 與 tasks 路徑）在第一行選 `spectra`，沒有就用 `spxa`。
- 沒有寫入權的 clone 照舊 `third-party`，不裝任何東西。

## Non-Goals

- 保持最新、桌面版在 IDD 安裝之後才裝的優先順序（#747）。
- Windows（#745）。
- 不建 `spectra -> spxa` 連結、不寫任何狀態檔、不跑 `spxa --version`（#749），也沒有 Swift 小工具（#750 描述的情況隨之消失）。
- 判斷 Linux 是 glibc 還是 musl：交給 npm，裝不起來就是 npm 失敗那一種停止。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: preflight 認得 `spxa` 並寫出裝不起來的原因；契約第 1 步驗 status 與結束碼並在同意後安裝；呼叫 Spectra 的區塊在沒有 `spectra` 時用 `spxa`。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`
  - Modified: `plugins/issue-driven-dev/references/spec-wrapper.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`、`skills/idd-implement/SKILL.md`、`skills/idd-plan/SKILL.md`
  - New: `plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/spec-change/test.sh`、`scripts/tests/spec-wrapper-contract/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
