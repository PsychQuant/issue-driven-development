**GitHub-side tracker**: #831

## Why

三個缺口：`check` 比對的兩份清單排序方式不同，會把剛下載過的當成新的；主機名稱比對分大小寫；`github.com/OWNER/REPO/assets/N/ID` 這種舊圖片網址被當成沒有附件。

## What Changes

- 兩份清單都用 `LC_ALL=C` 排序。
- 主機名稱先轉成小寫再比對與選 token。
- 舊圖片網址加進封閉清單。

## Non-Goals

- 別的主機上的 `/OWNER/REPO/assets/N/…` 仍然只印出來。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `issue-attachments`

## Impact

- Affected specs: `issue-attachments`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/attachment_links.py`
  - Modified: `plugins/issue-driven-dev/scripts/process-attachments.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh`
