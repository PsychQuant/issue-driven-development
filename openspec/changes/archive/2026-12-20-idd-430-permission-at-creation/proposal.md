**GitHub-side tracker**: #430

## Why

`attach-upload.py` 在上傳前再看一次 release 在不在，不在就直接建立，沒有再看擁有者與 `--create-release`。

## What Changes

- 許可在真正建立的那一刻再判斷；不許就記成沒有上傳。

## Non-Goals

(none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `issue-attachments`

## Impact

- Affected specs: `issue-attachments`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/attach-upload.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh`
