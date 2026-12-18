**GitHub-side tracker**: #549

## Why

`idd-close` Step 6.5 判斷「這個 repo 是不是某個 marketplace 的 plugin」時，只讀 `source` 是字串的 entry。`source` 是物件的 entry（`git-subdir`、`github`、`url`）在比對之前就被濾掉，結果是：sync 的詢問與發版前的 remote CI 檢查都沒有出現，closing summary 的 audit 還寫成 `not a distribution repo`。偵測其實沒有判斷這筆 entry，紀錄卻寫成判斷過、結果為否。同一段過濾寫在四個地方（skill 的兩個 helper、reference 的同兩個、`scripts/lib` 的一個），沒有任何測試跑過 marketplace 這一半。

## What Changes

- 新增 `scripts/marketplace-members.py scan --repo-root DIR [--cwd DIR]`，作為 marketplace 這一半唯一的實作。它讀路徑字串，也讀物件型的 `github`、`url`、`git-subdir`：entry 指向的 repo 等於這個 repo 的 `origin` 時是成員，plugin 名稱取 entry 的 `name`。
- 判斷的 source 形式寫成封閉列舉。不在列舉裡的、讀不出 repo 的、`origin` 讀不到的，一律是「沒有判斷」，不是「不是成員」。
- audit 的 `- **Detected**:` 在沒有東西要同步時只有列舉出來的幾種文字；偵測沒有判斷時寫 `not determined: …` 並列出是哪些 entry，不寫 `not a distribution repo`。
- `idd-close` Step 6.5、`references/distribution-detection.md` 與 `scripts/lib/resolve-plugin-candidates.sh` 改成呼叫這支指令，不再各自留一份 jq 過濾。
- 新增 `marketplace-members` suite；`distribution-detection` suite 檢查 skill 與 reference 都沒有留下 marketplace 的 jq 讀取。

## Non-Goals

- 讀 Claude Code 已登記的 marketplace 清單，去找 walk-up 以外的 `marketplace.json`。偵測仍然只讀從 repo 根目錄往上到 `$HOME` 的那些檔。
- `metadata.pluginRoot` 底下的 bare name（`"source": "formatter"`）。
- wrapper 這一半（`has_binary_wrapper`、MCP 與 CLI 的檔名判斷）不變。

## Capabilities

### New Capabilities

- `distribution-detection`: `idd-close` Step 6.5 怎麼判斷一個 repo 是不是 marketplace 的 plugin，以及沒有東西要同步時 audit 寫什麼。

### Modified Capabilities

(none)

## Impact

- Affected specs: `distribution-detection`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/marketplace-members.py`
  - New: `plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/lib/resolve-plugin-candidates.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`（Step 6.5）
  - Modified: `plugins/issue-driven-dev/references/distribution-detection.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/distribution-detection/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
