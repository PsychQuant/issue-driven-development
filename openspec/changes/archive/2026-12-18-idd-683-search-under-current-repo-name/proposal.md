**GitHub-side tracker**: #683

## Why

repo 改名或轉移到別的 owner 之後，手上的 `owner/repo` 若還是舊名稱，`gh issue view`、`gh issue create`、`gh issue list` 與 `gh api repos/<舊名稱>/…` 都跟著 GitHub 的轉址照常運作，看不出名稱已經過期。搜尋不跟著轉址：`gh issue list --search` 與 `gh pr list --search` 用舊名稱查會回零筆、沒有錯誤訊息，`gh search issues --repo <舊名稱>` 則失敗。靠搜尋找既有 issue 或 PR 的步驟會把「查不到」讀成「沒有」：查重回零筆而開出重複的 issue，`idd-list` 列不出任何 issue，`idd-close` 找不到已合併的 PR。config 檔裡寫死的 `github_repo` 不會自己更新，所以這個狀態會一直持續。

## What Changes

- 新增 `scripts/repo-current.py --repo <name>`：以 REST 讀 `GET repos/<name>` 的 `full_name`（跟著轉址，雲端 session 也能用），印出接下來要用的名稱。名稱沒變時照原樣印；變了就印現行名稱，並在 stderr 印一行 `ℹ`；讀不到時照原樣印，並在 stderr 印一行 `⚠`，不靜默沿用。
- 每個以 repo 名稱搜尋的步驟，在同一次 Bash 呼叫裡先跑這個指令，再搜尋。呼叫點是封閉列舉，寫在 `references/config-protocol.md` 的新一節。
- config 不改寫：名稱變了只提示，由人去改 `github_repo`。
- 新增 `repo-current-name` suite：實跑 `idd-issue` Step 2a 與 `idd-find` Step 2 的區塊，並檢查每個出現搜尋的檔案都在「已接上」或「未接上（附理由）」兩份清單之一。

## Non-Goals

- 指令裡沒有 repo 名稱的搜尋（`idd-verify` 輸入來源自動偵測的 `gh pr list --search`，gh 由目前目錄的 git remote 決定 repo）。
- 自動改寫 config 裡的 `github_repo`。
- 搜尋回零筆時再確認一次（issue 的第二個做法）；先取現行名稱已經涵蓋它。

## Capabilities

### New Capabilities

- `repo-current-name`: 以 repo 名稱搜尋之前，先取得 repo 在 GitHub 上的現行名稱。

### Modified Capabilities

(none)

## Impact

- Affected specs: `repo-current-name`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/repo-current.py`
  - New: `plugins/issue-driven-dev/scripts/tests/repo-current-name/test.sh`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`、`references/pr-flow.md`、`references/pr-issue-matching.md`、`references/discussions-intake.md`、`references/ic-r011-checkpoint.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`、`skills/idd-find/SKILL.md`、`skills/idd-ask/SKILL.md`、`skills/idd-list/SKILL.md`、`skills/idd-reorganize/SKILL.md`、`skills/idd-close/SKILL.md`、`skills/idd-report/SKILL.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
