**GitHub-side tracker**: #535

## Why

`idd-ci-gate.sh` 對以 git submodule 形式 checkout 的 repo 一律回 `error`（結束碼 4）。住在 umbrella repo 底下的 repo，`/idd-all` 在 verify 乾淨之後一定停在 Phase 4.5，close stage 的 CI 那一道也會停，沒有設定可以讓它繼續；錯誤訊息只列出不支援的型態，沒有說該怎麼辦。同一個 commit 在獨立 clone 裡閘門是能跑的，卡住的只有工作副本的型態。

閘門原本擋這些型態，是因為「設定檔可能來自別的 repo」。submodule checkout 的設定檔在它自己的工作樹裡，仍要通過未追蹤、擁有者與不經連結的檢查，上層 repo 的內容碰不到它。

## What Changes

- 支援 submodule checkout。三個條件都成立才算（封閉列舉）：`<root>/.git` 是一般檔案（不是符號連結）；git 回報的 git-dir 等於 common-dir，而且就是那個檔指向的資料夾；`git rev-parse --show-superproject-working-tree` 有值。成立時把 submodule 自己的工作樹當作 repo 根目錄，設定只讀它自己未追蹤的 `.claude/.idd/local.json`，不讀上層 repo 的。
- 其餘不支援的型態（符號連結的 `.git`、`--separate-git-dir`、submodule 的 linked worktree、bare repo 的 worktree）照舊回 4，訊息改成：這種工作副本不支援，請改用獨立 clone，在那裡設 `ci.command` 再跑閘門。

## Non-Goals

- submodule 的 linked worktree（它沒有自己的未追蹤設定，也沒有「主工作樹」可以對應）。
- 被檢查的 repo 自己含有 submodule 時的初始化（#655）。
- 其他 script 在 submodule checkout 裡的行為。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 設定的根目錄多一種（submodule checkout 自己的工作樹）；不支援型態的訊息改寫。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
