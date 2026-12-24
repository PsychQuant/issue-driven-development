**GitHub-side tracker**: #902

## Problem

封存的 commit 還沒推就用 `git reset` 退回、改好 delta 再封存時，`spectra archive` 以 1 結束，訊息是 `Archive recovery snapshot already exists`。契約第 5 步沒有寫這個訊息的意思，無人值守的 run 停在這裡，手動處理的人要自己猜快照能不能動。

## Root Cause

- 快照在 `.spectra/snapshots/` 底下，被 git 忽略，`git reset` 不會還原它。

## Proposed Solution

- 契約第 5 步加一段：確認先前的封存已經整個退回，把這個 change 的快照移到旁邊，再封存一次；確認不了就停下。

## Non-Goals

- 不刪除快照。
- 不處理已經推送的封存：那要照第 7 步另建一個 change。
- 不改 `spec-change.py`。

## Success Criteria

- 退回之後，那一段移開快照；主規格與 HEAD 不同、change 還在封存裡或不在 `changes/` 時，快照不動並說明原因。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh, plugins/issue-driven-dev/CHANGELOG.md
