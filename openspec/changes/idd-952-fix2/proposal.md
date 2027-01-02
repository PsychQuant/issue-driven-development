**GitHub-side tracker**: #952

## Problem

#952 的 verify 第 2 輪沒有找到程式的新缺陷。它找到幾句規格寫得比程式做到的多，還有兩處測試沒有讀到 skill 的文字。

## Root Cause

- 幾句話的範圍太大：`.gitignore` 的 carve-out 只對最上層的 `.claude/` 成立；「不改已追蹤的檔」在對方已經追蹤設定檔時不成立；保留原來的時間，只對 skill 自己寫的格式成立。
- rest mode 那個沒有人選 direct-commit 的情況，沒有說 `start` 仍然要求寫入權。
- 規格說兩個 skill 的 target 都比對過，`idd-issue` 有兩個沒有。

## Proposed Solution

- 規格把句子縮小到程式做到的範圍，做不到的寫成已知限制。
- 測試改成比對 `idd-issue` 三個選項的 target 與寫入的內容，以及兩個 skill 在使用者自己的 repo 怎麼做。
- `idd-all` 的 SKILL.md、`parallel-orchestration.md` 與 `usecase-routing.md` 補上同一個例外。

## Non-Goals

- 不改任何 skill 或 script 的行為。程式那一邊的兩項在 verify 報告裡是 Follow-up。

## Success Criteria

- 報告試過的每一種改壞 skill 的方式，現在都讓對應的檢查失敗。
- 主規格與三份文件對 rest mode 的 path 說的是同一件事。

## Impact

- Affected specs: `git-ignore-block-writer-helper`, `third-party-target`, `idd-all-rest`, `idd-pr-hitl-modes`, `idd-clarify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/tests/third-party-clone/test.sh, plugins/issue-driven-dev/scripts/tests/clarify-existing-issue/test.sh, plugins/issue-driven-dev/scripts/tests/stage45-carveout-migration/test.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/parallel-orchestration.md, plugins/issue-driven-dev/references/usecase-routing.md, plugins/issue-driven-dev/CLAUDE.md, plugins/issue-driven-dev/CHANGELOG.md
