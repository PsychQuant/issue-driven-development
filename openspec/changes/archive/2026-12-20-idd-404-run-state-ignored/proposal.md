**GitHub-side tracker**: #404

## Why

IDD 把每次 run 的狀態寫在目標 repo 的 `.claude/.idd/state/`，但沒有讓 git 忽略它。目標 repo 自己沒有這條規則時，`/idd-all` 先寫 unattended 標記、再檢查工作樹是否乾淨，於是被自己的標記擋下；rest mode 整個不能開始。沒有附件的 issue 還會留下一份空的 `_manifest.json`，跟著實作的 commit 進了部署者的 PR。#404 與 #564 是同一件事。

## What Changes

- `lib/runtime-ignore.sh` 新增 `idd_ignore_state_dir`：git 還不會忽略 `.claude/.idd/state/` 時，把規則加進本機的 `info/exclude`，自成一個區塊。`mark_unattended`、`close-stage.py` 第一次寫入前，以及 rest mode 的 `start` 之前都會呼叫。
- `mark_unattended` 寫不進去時回 1 並印一行；run 照常往下走，那一行進 Action items。
- `process-attachments.sh download`：issue 沒有附件、也沒有既有的 manifest 時什麼都不寫。

## Non-Goals

- 狀態的位置不動。把它搬離 `.claude/` 牽涉四份規格，與「IDD 在不屬於自己的 repo 上把狀態放哪裡」（#363）一起決定。
- 有附件的 issue 照舊 commit manifest（`rules/process-attachments.md`）。
- `rest-queue.py start` 自己的檢查不變。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 delta。
- `issue-attachments`: 見 delta。
- `idd-all-rest`: 見 delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `issue-attachments`, `idd-all-rest`
- Affected code:
- Modified: `plugins/issue-driven-dev/scripts/lib/runtime-ignore.sh`, `plugins/issue-driven-dev/scripts/lib/unattended-state.sh`, `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/scripts/process-attachments.sh`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md`, `plugins/issue-driven-dev/references/working-tree-writers.md`, `plugins/issue-driven-dev/references/unattended-contract.md`
