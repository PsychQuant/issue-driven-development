**GitHub-side tracker**: #580

## Why

`gh-egress.sh` 用 shell 找到的第一個 `python3` 做 Markdown mention 掃描。那個直譯器沒有裝指定版本的 parser 時（常見原因：某個專案的 `.venv/bin` 留在 `PATH` 最前面），wrapper 拒絕送出，訊息沒有說用了哪一個直譯器，還建議執行 `python3 -m pip install`，那會把套件裝進錯的環境。同一個 `PATH` 上往往有另一個裝了 parser 的 `python3`。

## What Changes

- 掃描先用 shell 找到的 `python3`。掃描失敗、而且那個直譯器載不了指定版本的 parser 時，才依 `PATH` 的順序問後面每個絕對路徑項目裡的 `python3`（`lib/mention_scan_text.py --probe`，與實際呼叫同樣帶 `-I`），用第一個載得了的重掃。
- 載得了 parser、掃描本身失敗的直譯器不換：照舊拒絕，訊息寫出用的是哪一個。
- 沒有任何一個載得了：拒絕（exit 12），訊息列出試過的每個直譯器與它的回答，安裝指令不再寫 `python3`，由人選直譯器。
- 沒有失敗時不多做任何事：正常路徑不多啟動一次直譯器。

## Non-Goals

- 不提供固定的、由 plugin 管理的直譯器或虛擬環境。
- wrapper 其他用 `python3` 的步驟（讀 body 檔、讀設定檔、REST 派送）不換直譯器：它們不需要 parser。
- 不搜尋相對路徑的 `PATH` 項目。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `mention-markdown-safety`: 新增「哪一個 python3 做掃描」的 requirement。

## Impact

- Affected specs: `mention-markdown-safety`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/gh-egress.sh`
  - Modified: `plugins/issue-driven-dev/scripts/lib/mention_scan_text.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/mention-markdown/test_mention_markdown.py`
