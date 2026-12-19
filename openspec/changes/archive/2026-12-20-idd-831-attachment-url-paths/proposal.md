**GitHub-side tracker**: #831

## Why

issue 的內文是別人能寫的，而 `process-attachments.sh` 帶著 token 下載內文裡符合樣式的網址。路徑含 `.`、`..`（或它們的編碼）時，curl 會正規化到樣式沒有核對過的路徑。這段樣式在這一批之前就有（審查回報）。

## What Changes

- 判斷搬進 `scripts/lib/attachment_links.py`：每一種附件網址照確切的段數核對。
- 路徑任何一段解碼後是 `.`、`..`，或含編碼的斜線、反斜線時，不請求，在 manifest 記成 `unsafe_filename`。
- curl 加 `--path-as-is` 與 `--globoff`。轉址到別的主機時不帶 token（curl 7.58 起的行為，現在有測試用真的 curl 核對）。
- 開頭像附件、段數不對的連結不請求，印在 stderr。

## Non-Goals

- 標籤名稱含斜線（網址裡是 `%2F`）的 release 附件不再下載，會記成 `unsafe_filename`；`/idd-issue` 上傳用的 release 名稱不能含斜線，不受影響。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `issue-attachments`: 修改一條、新增一條 requirement。

## Impact

- Affected specs: `issue-attachments`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/lib/attachment_links.py`
  - Modified: `plugins/issue-driven-dev/scripts/process-attachments.sh`
  - Modified: `plugins/issue-driven-dev/rules/process-attachments.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
