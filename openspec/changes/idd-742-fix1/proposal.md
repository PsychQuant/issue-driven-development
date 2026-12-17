**GitHub-side tracker**: #742

## Why

PR #786 的兩份審查（Codex 與 Claude）找到七項：只有 `spxa` 時封存那一步仍寫成 `spectra archive`、`spectra-discuss` 沒拿到改用 `spxa` 的附註；讀不到 `is_unattended` 或標記過期時仍印 `ask`；status 檢查數的是 JSON 值，一個物件拆成兩行也會過；`command -v` 會選到名為 `spectra` 的 alias；`node --version` 印出非文字的位元組時 preflight 會丟例外；一個測試把系統目錄放進 PATH、在目前目錄執行；Step 0.35 與 cloud-session-runtime 規格仍說雲端 run 一定停在 spec 階段。

## What Changes

- 契約第 5 步的封存改成 bash 區塊，用 `type -P` 選 `spectra` 或 `spxa` 的執行檔。所有選指令的區塊都改用 `type -P`，不再用 `command -v`。
- 給 Spectra skill 的附註也加到 `spectra-discuss`。
- preflight 區塊先驗：輸出要是一行、一個 JSON 物件、status 與結束碼相符，才印 `→ spec preflight:`；不合只印 `✗ spec preflight:`。
- 載不到 `unattended-state.sh`、或 `is_unattended` 回報標記過期或讀不到時，印 `✗ spectra install:` 並停下，不問。問不到人（headless 的 `claude -p`）或沒有回答，當作不同意。
- `node --version` 印出不是 UTF-8 文字的內容時，當作「沒有印出版本」。
- `spectra-install` suite 的 s34 只用測試替身與需要的工具組成 PATH，在測試 repo 裡執行，並先定義名為 `spectra` 的 alias。
- Step 0.35 的警告與 cloud-session-runtime 規格改成：無人值守的 run 停在 spec 階段，有人在場、有 Node.js 22.14 以上與 npm 時可以安裝。

## Non-Goals

- 雲端其他部分（#778）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 封存與選指令的方式、status 檢查、安裝前的判定、Node 版本的讀法。
- `cloud-session-runtime`: Step 0.35 與 spec 階段的說法。

## Impact

- Affected specs: `spec-on-every-issue`, `cloud-session-runtime`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`
  - Modified: `plugins/issue-driven-dev/references/spec-wrapper.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`、`skills/idd-implement/SKILL.md`、`skills/idd-plan/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh`、`scripts/tests/cloud-session/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
