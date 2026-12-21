**GitHub-side tracker**: #840

## Why

#444 讓「最新的 Diagnosis」接受執行流程的帳號自己貼的留言：在這個帳號沒有寫入權的 repo（fork workflow、`github_repo` 指向上游），它的留言 `author_association` 是 `NONE`。其他挑留言的讀取沒有跟著改：`spec-change.py plan` 與 `ic` 各有一份自己的名單，所以在這種 repo 上，執行者自己的 Implementation Plan 讀成 `none`，自己的 Implementation Complete 讀不到。

## What Changes

- 「誰的留言算數」收成一條規則，放在 `scripts/lib/commentauthor.py`：作者有寫入權，或是執行流程的帳號。`lib/diagnosis.py` 改用它。
- `spec-change.py plan` 與 `ic` 加 `--authors writers|writers-or-operator`。預設 `writers`，與現在相同。
- `idd-implement` 與契約的 plan 查詢、`idd-verify` 讀 Implementation Complete 時帶 `--authors writers-or-operator`。
- `idd-close` 的規格閘門與 `meeting-deliverable.py` 維持只認有寫入權的帳號，並寫明原因。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/lib/commentauthor.py`, `plugins/issue-driven-dev/scripts/tests/comment-author-rule/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/scripts/lib/diagnosis.py`, `plugins/issue-driven-dev/scripts/latest-diagnosis.py`, `plugins/issue-driven-dev/scripts/meeting-deliverable.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
