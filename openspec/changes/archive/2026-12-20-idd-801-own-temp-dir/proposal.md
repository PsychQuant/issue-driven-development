**GitHub-side tracker**: #801

## Why

`idd-edit-helper.py` 拒收 `/var` 底下的內文檔，只放行自己行程的 `TMPDIR`。macOS 的使用者暫存目錄在 `/var/folders/…/T`；檔案放在那裡、helper 的 `TMPDIR` 卻指向別處時（sandbox 內外、兩個步驟的環境不同），合法的檔案被拒，訊息也沒說怎麼辦。

## What Changes

- 另外放行系統給這個帳號的暫存目錄（macOS 的 `DARWIN_USER_TEMP_DIR`），不看 `TMPDIR`。
- 因系統路徑被拒時，訊息列出哪些暫存目錄可以用。

## Non-Goals

- `/etc`、其他 `/var` 路徑、credential 目錄照舊拒絕。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `in-place-correction`: 新增一條 requirement。

## Impact

- Affected specs: `in-place-correction`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
