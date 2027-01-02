**GitHub-side tracker**: #959

## Why

`/idd-reorganize` 要把建立在錯誤前提上的下游產物一個不漏地列出來。在雲端 session 裡，Step 2 的五行指令有三行被擋（GraphQL），深度 1 的 clone 又讓 `git log` 安靜地回空的，整段沒有一處停下。照著往下裁定，漏掉的正是這個 skill 要找的東西。Re-baseline 也沒有寫用哪個指令貼。

## What Changes

- 清點收成 `scripts/reorganize-downstream.py list`，本機與雲端同一個指令，讀五個來源：留言、GitHub 在 timeline 記下的引用（與 sub-issue、互相擋住的 issue）、commit、`idd/N-*` branch、Spectra change。commit 與 change 看每一條 branch，不只 `idd/N-*`；timeline 記下、但已經不在任何 branch 上的 commit 也列。
- 每個來源各自說讀到幾筆，或沒有讀到與原因；有一個沒讀到就以 3 結束，Step 2 停下問，沒有人在場就到此為止。
- 雲端先補齊 shallow clone 的歷史，也讀 origin 現在的每一條 branch。origin 不是這個 repo 的 clone 不算讀到。
- Step 4 經 `gh-egress.sh` 貼出；貼之前 `reorganize-downstream.py check` 核對沒讀到的來源在「沒有查的來源」各有一行。
- 對照文件拿掉 not ported 那一列，更正「`gh api search/…` 不能用」。
- `idd-reorganize` 不再用名稱搜尋，從 `repo-current-name` 的清單拿掉。
- 規格裡直接使用 `scripts/lib/issuerefs.py` 的程式清單加上 `reorganize-downstream.py`。

`idd-find`、`idd-ask` 能不能在雲端跑，不在這裡。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cloud-session-runtime`
- `idd-existing-work-lookup`
- `repo-current-name`

## Impact

- Affected specs: `cloud-session-runtime`, `idd-existing-work-lookup`, `repo-current-name`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/reorganize-downstream.py`, `plugins/issue-driven-dev/scripts/tests/reorganize-cloud/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-reorganize/SKILL.md`, `plugins/issue-driven-dev/scripts/cloud-post-prep.sh`, `plugins/issue-driven-dev/scripts/lib/cloud-post.sh`, `plugins/issue-driven-dev/scripts/lib/cloud-gh.sh`, `plugins/issue-driven-dev/references/claude-code-remote-tools.md`, `plugins/issue-driven-dev/references/config-protocol.md`, `plugins/issue-driven-dev/references/pr-issue-matching.md`, `plugins/issue-driven-dev/README.md`
