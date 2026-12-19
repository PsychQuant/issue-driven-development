**GitHub-side tracker**: #461

## Why

`idd-worktree.sh create <N>` 用 `git worktree add` 建 worktree，submodule 的資料夾是空的。建置依賴 submodule 的 repo（例如套件清單以本地路徑引用 submodule 裡的套件），在 worktree 裡第一次建置就失敗，錯誤訊息只說檔案不存在，看不出原因。

CI 閘門的同一個問題（#655）已經修好。維護者 2026-12-17 的決定要兩張一起做；2026-12-19 定案兩邊各寫幾行，不抽共用 script。

## What Changes

- `create` 建好 worktree 之後，有 `.gitmodules` 就初始化沒有內容的 submodule（含 submodule 裡的 submodule），不跳密碼提示。已經有內容的 submodule 不動。
- 初始化失敗時 exit 6、stdout 沒有路徑。這次呼叫建的 worktree 與 branch 收回；原本就在的保留。
- 設成 `update=none` 而被 git 跳過的 submodule 不算失敗，stderr 列出它們。
- `cleanup`：git 不肯移除含有 submodule 的 worktree（除非強制），所以乾淨的 worktree 也要帶 `--force`。git 那一道檢查保護的東西改由 helper 自己看：讀 worktree 自己的 git 目錄底下 `modules/` 的每一個 repository（含巢狀的、與目前 commit 已經沒有的），有不在任何遠端 branch 或 tag 上的 commit、stash、未提交的改動，或任何一個檢查的指令失敗，就拒絕並 exit 5。全部檢查過且沒有東西才自己加 `--force`。

## Non-Goals

- 與 `idd-ci-gate.sh` 共用一段程式。閘門的 git 呼叫帶著它自己的防護參數、清過的環境與逾時，寫在 Python 裡；這支 helper 是 bash，只要幾行。
- 重用主 clone 已經抓下來的 submodule 物件。
- 第二個 session 的獨立 clone（`idd-clone.py`）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-worktree-isolation`: create 初始化 submodule 與它失敗時的結束碼；cleanup 對含 submodule 的 worktree 的判斷。

## Impact

- Affected specs: `idd-worktree-isolation`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-worktree.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-worktree/test.sh`
  - Modified: `plugins/issue-driven-dev/references/worktree-isolation.md`
  - Modified: `plugins/issue-driven-dev/references/pr-flow.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
