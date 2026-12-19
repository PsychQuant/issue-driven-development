**GitHub-side tracker**: #831

## Why

`attach-upload.py` 上傳之後自己組網址，`--repo` 沒帶主機時固定寫 `github.com`；`process-attachments.sh` 也只認 `github.com` 的附件網址。`GH_HOST` 指向別的主機時，寫進 issue 的連結打不開，別的主機上的附件被回報成「沒有附件」。

## What Changes

- `attach-upload.py` 印出的網址用 `--repo` 的主機，沒有就用 `GH_HOST`，再沒有才是 `github.com`。
- `process-attachments.sh` 另外認 issue 所在主機的附件網址，經那一台的 API 下載；每個請求只帶那一台主機的 token。
- 看起來是附件但抓不了的連結逐一印在 stderr，不再說「沒有附件」。

## Non-Goals

- 沒有在真的 GitHub Enterprise 上試過；API 的位置照 GitHub 文件（`/api/v3`，`*.ghe.com` 是 `api.` 子網域）。
- 下載 `/storage/user/…` 這類要瀏覽器登入的連結。
- `github.com` 上 `/OWNER/REPO/assets/N/…` 這個舊形式仍然不認，與修改前相同。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `issue-attachments`: 修改一條、新增一條 requirement。

## Impact

- Affected specs: `issue-attachments`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/attach-upload.py`
  - Modified: `plugins/issue-driven-dev/scripts/process-attachments.sh`
  - Modified: `plugins/issue-driven-dev/rules/process-attachments.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/process-attachments/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
