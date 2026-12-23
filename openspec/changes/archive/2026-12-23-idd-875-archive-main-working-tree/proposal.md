**GitHub-side tracker**: #875

## Why

`/idd-edit --correct` 把被取代的舊版存在主工作樹，免得移除 linked worktree 時一起消失。主工作樹只在共用的 git 目錄叫 `.git` 時找得到：submodule 的是 `.git/modules/<名稱>`，helper 就退回 linked worktree 自己，歸檔在那裡、又被 git ignore，`git worktree remove` 會無聲地刪掉唯一的舊版。

## What Changes

- 歸檔位置改問 `scripts/lib/mainworktree.py`（#865）；問不出來時結束碼 7、不寫，`--correct` 不改任何東西。
- `restore` 除了主工作樹，也找各 linked worktree 裡舊版留下的歸檔；同一個 id 在兩處而內容不同時停下。

## Non-Goals

- 不搬動舊位置的歸檔。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `correction-archive`

## Impact

- Affected specs: `correction-archive`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`, `plugins/issue-driven-dev/scripts/lib/mainworktree.py`, `plugins/issue-driven-dev/references/working-tree-writers.md`, `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
