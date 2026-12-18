**GitHub-side tracker**: #574

## Why

在 marketplace host（一個 repo 自己放 `.claude-plugin/marketplace.json`，plugin 也放在同一個 repo 裡）結案時，`idd-close` Step 6.5 對任何改動都判成 `plugin`：只改 CLI 原始碼、只改測試基準檔的 issue 也會被問要不要同步（無人在場時記成待同步並列出要跑的命令）。這些改動沒有東西要同步，audit 裡的「pending sync」是誤導。

## What Changes

- `scripts/marketplace-members.py scan` 新增 `--issue N`。在 marketplace host 裡，候選只剩引用 `#N` 的 commit 碰到其 source 目錄的 plugin；一個都沒碰到時 verdict 是 `untouched`，沒有候選。
- 這個改動把一個詢問變成安靜略過，所以只在有正面證據時才收窄。六個條件寫成封閉列舉；任一不成立（找不到引用 `#N` 的 commit、git 讀取失敗、不是 host、commit 沒有改任何檔，或一個 plugin 都沒碰到而 `marketplace.json` 裡還有沒交代的 entry）就維持原本的判斷。commit 搬動的檔案以新舊兩個路徑計，merge commit 以它相對第一個 parent 的改動計。
- commit 改到 `.claude-plugin/marketplace.json` 本身時，保留全部候選。
- `idd-close` Step 6.5 把 issue 號交給這支指令；沒有碰到 plugin、`bin/` 也沒有 wrapper 時是 `n/a`，audit 寫 `no plugin touched (skipped)`，並列出讀了哪幾個 commit。wrapper 那一半不變。
- 候選被收窄時，Step 6.5 既有的「一個／多個候選」規則套用在收窄後的清單上。

## Non-Goals

- 改 `git log --grep="#N"` 的比對方式（沒有詞界，`#31` 也會找到 `#310`；#348）。多找到的 commit 只會讓更多 plugin 算作碰到。
- 讀 PR 的 merge commit 或 GitHub 上的 diff；只讀本機 `HEAD` 看得到的 commit。
- marketplace 在 repo 之外、或以 `github`／`url`／`git-subdir` 列出的 plugin：不是 host，不收窄。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `distribution-detection`: marketplace host 裡只有這張 issue 碰到的 plugin 是候選；audit 多一種文字。

## Impact

- Affected specs: `distribution-detection`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/marketplace-members.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`（Step 6.5）
  - Modified: `plugins/issue-driven-dev/references/distribution-detection.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
