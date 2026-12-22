**GitHub-side tracker**: #856

## Why

PR #869 的審查找到兩處：repo 自己的 `.gitignore` 可以讓帶進 clone 的 `local.json` 變成會被提交的檔（它優先於 `.git/info/exclude`），#843 的 clone 也一樣；`next` 問閘門的是複製前的檔，複製之後沒有再問。

## What Changes

- 複製之前先在 clone 裡用 `git check-ignore` 問，複製之後再看 `git status`；git 不會忽略就不留下副本。rest 以 3 結束、不交出那一張；`idd-clone.py` 印 `config: not copied` 與原因。
- `next` 在 clone 裡對複製過來的檔再問一次閘門，才搬到定位、交出。
- 規格寫明：設定在 command 與 remote 之間互換不是停下的理由。

## Non-Goals

- clone 交出之後，issue 的工作自己改了 `.gitignore` 的情況不處理。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-rest`
- `concurrent-session-tree-lock`

## Impact

- Affected specs: `idd-all-rest`, `concurrent-session-tree-lock`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/lib/configcopy.py`
  - Modified: `plugins/issue-driven-dev/scripts/rest-queue.py`, `plugins/issue-driven-dev/scripts/idd-clone.py`, `plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh`, `plugins/issue-driven-dev/scripts/tests/idd-clone/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
