**GitHub-side tracker**: #488

## Why

`idd-implement` Step 0.4 把晚到的 session 移進 git 的 linked worktree。Spectra 在 linked worktree 裡會把檔案寫進主工作樹，所以 spec preflight 在那裡一律停下。#480 之後會改變行為的 issue 都要寫規格，於是主工作樹被另一個 session 佔用時，第二個 session 一張 issue 都做不了。規格 `concurrent-session-tree-lock` 仍寫第二個 session 在 linked worktree 執行，與 preflight 互相矛盾。

## What Changes

- 新增 `scripts/idd-clone.py`。`create <N> --repo-root <dir>` 在主資料夾的 `.claude/worktrees/clone-<N>` 建一個獨立的 clone，建法與 rest mode 相同（`git clone --reference-if-able <主資料夾> --dissociate` origin 的 URL）。`in-clone --cwd <dir>` 回答某個資料夾是不是這種 clone。
- `idd-implement` Step 0.4：tree lock 被別的 session 持有時呼叫 `idd-clone.py create`，不再呼叫 `idd-worktree.sh create`。
- clone 裡的本機 CI 設定：主資料夾未追蹤的 `.claude/.idd/local.json` 符合 CI 閘門對檔案的條件時，只把 `ci` 欄位複製過去；不符合或沒有，clone 裡就沒有設定，閘門照舊回 not-configured。
- `idd-verify` Step 5d 與 `idd-close` Step 4.5 在這種 clone 裡不寫 `routing-stats.jsonl`，各印一行說明。
- `references/worktree-isolation.md` 寫明：Spectra 的指令一律先 `cd` 到 clone 再呼叫。

## Non-Goals

- 不改 `idd-worktree.sh`。它仍是人手動開 worktree 的工具，`idd-close` 的 worktree GC 也照舊。
- 不重構 `rest-queue.py`。它的建法綁著 rest run 的狀態；這裡用同樣的 git 參數另寫一支小 helper。
- 不改 `idd-ci-gate.sh`。複製設定在建 clone 的這一側做，閘門對檔案的條件不變。
- 不在 close 時刪除 clone。clone 裡可能有還沒 push 的 commit。
- rest mode 的資料夾照舊寫 `routing-stats.jsonl`（#584 的行為有測試保障）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `concurrent-session-tree-lock`: 修改「Asymmetric escalation at idd-implement Step 0.5」，新增兩條 requirement（獨立 clone 的建法與內容、clone 裡不記錄 routing outcome）。

## Impact

- Affected specs: `concurrent-session-tree-lock`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/idd-clone.py`、`plugins/issue-driven-dev/scripts/tests/idd-clone/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`、`plugins/issue-driven-dev/skills/idd-verify/SKILL.md`、`plugins/issue-driven-dev/skills/idd-close/SKILL.md`、`plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/worktree-isolation.md`、`plugins/issue-driven-dev/references/working-tree-writers.md`、`plugins/issue-driven-dev/references/spec-wrapper.md`、`plugins/issue-driven-dev/references/agent-routing.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh`
