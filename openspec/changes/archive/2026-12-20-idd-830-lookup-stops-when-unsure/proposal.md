**GitHub-side tracker**: #830

## Why

`scripts/find-idd-config.sh` 把「git 讀不了 repo」當成「不在 repo 裡」，把讀不到或壞掉的設定檔當成「沒有寫 github_repo」。兩種都會改用別的設定或 origin，issue 可能貼到錯的 repo（審查回報）。

## What Changes

- 分不清時以獨立的結束碼 3 停下，印出檔案或 git 的原因。
- 呼叫端收到 2 或 3 就停下並說明，無人值守的 run 也一樣：貼到錯的 repo 比停下更糟。
- 上層的設定只在和這個 repo 有關時才讀，別的 repo 壞掉的設定不影響。

## Non-Goals

- 修復壞掉的設定檔。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-config-lookup`: 結束碼 3 與呼叫端的行為。

## Impact

- Affected specs: `idd-config-lookup`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/find-idd-config.sh`
  - Modified: `plugins/issue-driven-dev/scripts/check-closed-without-summary.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/find-idd-config/test.sh`
