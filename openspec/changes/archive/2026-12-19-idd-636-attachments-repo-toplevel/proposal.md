**GitHub-side tracker**: #636

## Why

`scripts/process-attachments.sh` 沒帶 `--repo` 時自己找 target repo。PR #684 讓 walk-up 停在「同時有 `.git` 與 IDD 設定檔」的目錄，但還有四種情況會讀到別的 repo：

1. 內層 repo 完全沒有 IDD 設定時，仍讀外層 repo 的 `github_repo`。
2. 只有 legacy `.md` 設定的目錄不算邊界。
3. 從符號連結進入時，沿著連結所在的路徑往上找，不是沿著 repo 的實際路徑。
4. `origin` 只取 URL 的最後兩段，不看主機：路徑有三段以上的 URL、別的主機上的 repo 都被當成 GitHub 上的 `owner/repo`。

## What Changes

- 在 git repo 裡，walk-up 只讀這個 repo：從工作目錄的實際路徑到 repo 的最上層。三種設定檔（`.claude/.idd/local.json`、`.claude/issue-driven-dev.local.json`、`.claude/issue-driven-dev.local.md`）都算設定。
- repo 裡沒有設定寫 `github_repo` 時，用這個 repo 自己的 `origin`。
- 第一個例外：repo 裡完全沒有 IDD 設定檔，而上層的設定所在的 git repo，其 `origin` 與這個 repo 的 `origin` 是同一個 repository（同一個 repo 的另一份 clone 或 linked worktree）。這時沿用上層設定。main 上既有的行為（`.claude/worktrees/` 底下的 clone 沿用上層設定）因此不變。
- 第二個例外：這個 repo 是 git submodule，上層設定在它的 superproject 裡而且寫了 `"submodules": "off"`（`references/config-protocol.md` 既有的選項）。這時沿用 superproject 的設定，並在 stderr 說明。
- `origin` 由 `scripts/lib/gh_rest.py` 的 `parse_repo_url` 解析：本機路徑、路徑不是恰好兩段的 URL 都不算。主機必須是 gh 對一個不帶主機的 `OWNER/REPO` 會問的那一台（`GH_HOST`，沒設就是 `github.com`；ssh 別名先解成 HostName）。
- 不在任何 git repo 裡時，walk-up 照舊（到 `$HOME` 或 `/`）。

## Non-Goals

- 不改 skill 內嵌的 `find_idd_config`（`references/config-protocol.md`、`skills/idd-issue/SKILL.md`、`skills/idd-all/SKILL.md` 三份）。那三份要一起改，另開 issue。
- 不讓這支 script 對 GitHub Enterprise 的 `origin` 產生 `HOST/OWNER/REPO`；主機不符時回 exit 2，請使用者帶 `--repo`。

## Capabilities

### New Capabilities

- `issue-attachments`: `process-attachments.sh` 沒帶 `--repo` 時怎麼決定 target repo。

### Modified Capabilities

(none)

## Impact

- Affected specs: `issue-attachments`（新）
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/process-attachments.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh`
  - Modified: `plugins/issue-driven-dev/rules/process-attachments.md`
