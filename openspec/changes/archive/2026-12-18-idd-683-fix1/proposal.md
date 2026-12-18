**GitHub-side tracker**: #683

## Why

第一輪只找了帶 `--search` 旗標與 `gh search` 的指令。repo 名稱寫在搜尋字串裡的搜尋（GraphQL `search(query: "repo:<名稱> …")`）沒有被找到：`idd-report` Step 6 找既有報告的 Discussion、`idd-ask` 與 `discussion-capture.md` 經 `idd-discussions-read.py search` 找 Discussion。repo 改名或轉移之後，這幾處一樣用舊名稱查。另外，`references/config-protocol.md` 把 `idd-verify` 那個不帶 `--repo` 的 PR 搜尋寫得像是不受影響，實際上 gh 會從 git remote 取名稱，轉移之後 remote 通常還是舊名稱。

## What Changes

- `idd-report` Step 6、`idd-ask` Step 2 的 Discussion 搜尋、`references/discussion-capture.md` 的 Reader 區塊，搜尋前先跑 `scripts/repo-current.py`。
- `references/config-protocol.md` 的清單補上這三處；`idd-verify` 那一項改寫成「沒有接上、仍受影響、待處理」。
- `repo-current-name` suite 的掃描多認四種寫法：GraphQL `search(query:`、由變數組成的 `repo:`、REST 的 `search/issues`、Discussion reader 的 `search` 指令。

## Non-Goals

- `idd-verify` 輸入來源自動偵測的 PR 搜尋（指令裡沒有 repo 名稱）。
- 在 `scripts/lib/discussions_api.py` 內部取現行名稱：呼叫它的步驟已經先取。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `repo-current-name`: 搜尋的定義含名稱寫在搜尋字串裡的 GraphQL 搜尋；清單多三處；`idd-verify` 那一項的說法。

## Impact

- Affected specs: `repo-current-name`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-report/SKILL.md`、`skills/idd-ask/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`、`references/discussion-capture.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/repo-current-name/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
