**GitHub-side tracker**: #842

## Why

這一批的三個 change（`idd-680-session-identity`、`idd-842-folder-before-branch`、`idd-384-meeting-in-a-chain`）新增的 requirement，與同一份規格裡較早的條文字面上衝突：封閉清單少了 submodule，鎖的身分只寫 `$PPID` 與 `--id`，chain 一律開 PR。

## What Changes

- 把那些條文補上例外，並指向新的 requirement。行為沒有再改。

## Non-Goals

(none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `concurrent-session-tree-lock`: 見 delta。
- `idd-all-chain`: 見 delta。
- `idd-all-rest`: 見 delta。

## Impact

- Affected specs: `concurrent-session-tree-lock`, `idd-all-chain`, `idd-all-rest`
- Affected code:
- Modified: 只有規格
