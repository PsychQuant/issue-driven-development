**GitHub-side tracker**: #779

## Why

verify 第 1 輪找到的問題：`cloud-gh.sh` 從環境讀一個 Bash 工具沒有的變數，本機與雲端的 `/idd-close` 都會停住；另外有幾處雲端的說法比實際做到的多，規格也有兩句和程式不一致。

## What Changes

- `cloud-gh.sh` 自己找到所在的資料夾；測試照真實的方式（文字替換、環境裡沒有那個變數）跑區塊，並補上本機的一趟。
- 雲端的 clone 比合併還舊時，Step 1、1.6 連同 origin 的預設 branch 一起讀。
- `issue close`、`issue reopen` 在無人在場或有 `security` hold 時拒絕；reopen 的區塊先跑準備。
- `--shown` 用拒絕時印出的摘要值，不重算；Step 6.5 的改寫被拒絕時留下原檔與要送的指令。
- 套件清單補上 `mdurl`，自動安裝只用 wheel。
- 規格：十個 skill 有雲端說明；只在雲端成立的句子寫明「in a cloud session」。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cloud-session-runtime`

## Impact

- Affected specs: `cloud-session-runtime`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/cloud-gh.sh`, `plugins/issue-driven-dev/scripts/lib/cloud-gh-rest.sh`, `plugins/issue-driven-dev/scripts/cloud-close-prep.sh`, `plugins/issue-driven-dev/scripts/close-final-state.py`, `plugins/issue-driven-dev/scripts/requirements-egress.txt`, `plugins/issue-driven-dev/skills/idd-close/SKILL.md`, `plugins/issue-driven-dev/references/claude-code-remote-tools.md`, `plugins/issue-driven-dev/scripts/tests/close-cloud/test.sh`, `plugins/issue-driven-dev/scripts/tests/cloud-session/fake-gh.py`
