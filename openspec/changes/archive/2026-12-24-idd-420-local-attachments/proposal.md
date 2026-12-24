**GitHub-side tracker**: #420

## Problem

附件只有一條路：上傳到 `attachments` release，或只留檔名、大小與 SHA-256。含個資或第三方私訊的檔案，即使是私有 repo 也不想上傳時，檔案在哪裡只能靠人記。手動放進 `.claude/.idd/attachments/issue-N/` 並寫進 manifest 的檔案，下一次 `idd-diagnose` 就會把條目清掉，`check` 看不到，`verify` 也不比對內容。

## Root Cause

- `scripts/attach-upload.py` 的結果只有上傳與未上傳，沒有「留在這台機器」。
- manifest 的條目都以網址為準：`download` 只用這一輪下載的結果重寫，`check` 只比網址。
- `verify` 只看檔案在不在。

## Proposed Solution

照維護者 2026-12-17 的決定：

- 設定 `attachments_mode`（`release` 預設、`local`）與單次旗標 `--no-upload`；`attach-upload.py` 自己讀設定，讀不出來就停下。
- `process-attachments.sh register-local`：先確定 git 忽略那個檔，再複製到 issue 的資料夾，在 manifest 寫本機條目。issue 用固定標題下的表格列檔名、相對路徑與 SHA-256。
- `download` 保留本機條目，`check` 讀那張表，`verify` 對有 SHA-256 的條目比對內容；檔案不在這個工作樹裡的本機條目只警告。
- 忽略規則除了 `.gitignore`，也寫進 git 目錄的 `info/exclude`：換 branch 或 stash 之後 `.gitignore` 的改動就不在了。
- 設定讀的是 issue 所在 repo 的 clone：`idd-issue` 收 `--cwd`，`idd-all` 帶過去。執行的資料夾不是那個 repo 的 clone、設定也沒有提到它時，先問，沒有回答就不上傳。寫了卻沒有人會讀的設定也停下。
- 不刪、不蓋掉唯一一份：`download` 不覆寫不是自己下載的檔案；寫同一個資料夾的 script 一次一個；`idd-worktree.sh cleanup` 看到沒有進 git 的附件就留著 worktree（exit 8）。

## Non-Goals

- 公開 repo 不自動切成 `local`。
- 不處理附件以外的本機檔案（逐字稿、來源文件）。
- 不替檔案備份或同步。

## Success Criteria

- `attachments_mode` 是 `local` 時沒有任何 `gh release` 呼叫，`git add -A` 只加進 manifest 與 `.gitignore`。
- 設定讀不出來、值不認得、或 `--no-upload` 沒有填好時，什麼都不做，exit 2。
- `download` 之後本機條目還在；內容改過的檔案讓 `verify` 回 1；不在這個工作樹裡的本機檔案不擋結案。
- 換到沒有 `.gitignore` 改動的 branch 之後，`git add -A` 仍然不會加進檔案；清 worktree 不會刪掉它。

## Impact

- Affected specs: `issue-attachments`, `idd-issue-multi-finding-source`, `idd-worktree-isolation`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/local_attachments.py
  - Modified: plugins/issue-driven-dev/scripts/attach-upload.py, plugins/issue-driven-dev/scripts/process-attachments.sh, plugins/issue-driven-dev/scripts/idd-worktree.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/worktree-isolation.md, plugins/issue-driven-dev/references/cross-repo-cwd.md, plugins/issue-driven-dev/rules/process-attachments.md, plugins/issue-driven-dev/skills/idd-issue/SKILL.md, plugins/issue-driven-dev/skills/idd-comment/SKILL.md, plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/skills/idd-config/SKILL.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/references/idd-caller-registry.md, plugins/issue-driven-dev/references/working-tree-writers.md, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/CLAUDE.md, docs/commands.md, plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh, plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh, plugins/issue-driven-dev/scripts/tests/attachment-retention/test.sh, plugins/issue-driven-dev/scripts/tests/idd-worktree/test.sh, plugins/issue-driven-dev/CHANGELOG.md
