**GitHub-side tracker**: #958

## Why

`/idd-comment` 與 `/idd-edit` 在新的雲端 container 裡一則都貼不出去、也改不了：送出前的檢查缺套件，隱私等級靠 GraphQL 讀而判錯，@ 的名單讀不到，`show-first` 的 session 沒有辦法把看過的文字送出去。`/idd-close` 的 reopen 因此在雲端另走一條路，之後沒有人更新 Current Status（#961 併入）。

## What Changes

- 「確認 hold、讀得到 repo、裝好套件」從 `cloud-close-prep.sh` 抽到 `scripts/lib/cloud-post.sh`；新增 `scripts/cloud-post-prep.sh`，兩個 skill 開頭各跑一次，並印出 REST 讀到的隱私等級，讀不到是 `enforce`。
- 雲端的 @ 名單改讀 `repos/R/assignees`；名單沒有姓名，姓名找不到時請使用者給 login。
- `idd-comment` Step 4 與 `idd-edit-helper.py apply` 能帶 `--shown`；`prepare` 印出要給人看的那份全文的摘要值，歸檔之前先看 hold 與隱私比對。`restore` 與手動復原也看。
- 就地更正照做，寫入之前印出 `ARCHIVE=container-only`，指到 GitHub 的編輯紀錄（提案 A）。
- 沒有人在場時，要先問的編輯由 helper 拒絕。
- 雲端不上傳附件，列出檔名、大小、SHA-256。
- `/idd-close` 的 reopen 改回呼叫 `/idd-comment`。

本機行為不變。沒有人回應時要不要繼續（#918）、`idd-config`、`idd-reorganize` 不在這裡。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cloud-session-runtime`
- `issue-attachments`
- `correction-archive`

## Impact

- Affected specs: `cloud-session-runtime`, `issue-attachments`, `correction-archive`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/cloud-post-prep.sh`, `plugins/issue-driven-dev/scripts/lib/cloud-post.sh`, `plugins/issue-driven-dev/scripts/tests/comment-cloud/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-comment/SKILL.md`, `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`, `plugins/issue-driven-dev/skills/idd-close/SKILL.md`, `plugins/issue-driven-dev/scripts/idd-edit-helper.py`, `plugins/issue-driven-dev/scripts/attach-upload.py`, `plugins/issue-driven-dev/scripts/cloud-close-prep.sh`, `plugins/issue-driven-dev/scripts/lib/cloud-session.sh`, `plugins/issue-driven-dev/rules/tagging-collaborators.md`, `plugins/issue-driven-dev/rules/privacy-scrubbing.md`, `plugins/issue-driven-dev/rules/process-attachments.md`, `plugins/issue-driven-dev/references/claude-code-remote-tools.md`, `plugins/issue-driven-dev/README.md`, `README.md`
