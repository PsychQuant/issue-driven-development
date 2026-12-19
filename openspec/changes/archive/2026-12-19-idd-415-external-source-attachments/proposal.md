**GitHub-side tracker**: #415

## Why

用 `/idd-comment --type note` 記錄一則帶 PDF 的 Telegram 訊息時，留言寫成「檔案只在 Telegram 群組裡」，沒有試著下載。工具做得到，是 skill 沒有要求：

1. `idd-issue` Step 1 的 Telegram 說明寫的是不存在的工具名（`download_file`），又寫死「MCP 不支援下載」，所以一律走手動 fallback。實際的工具是 `download_message_media`。
2. `idd-comment` 完全沒有附件步驟；資料保留規則只寫在 `idd-issue`。

維護者 2026-10-18 的決定：(a) 規則套用到 `idd-comment` 每一個引用外部來源的 type；(b) 預設下載到 session 暫存；(c) 目標 repo 公開時，第三方附件預設不上傳，只記檔名、大小、SHA-256 並寫明「公開 repo，未上傳」，使用者明說才上傳。

## What Changes

- `rules/process-attachments.md` 新增〈外部來源帶來的檔案〉一節，作為 `idd-issue` 與 `idd-comment` 共用的單一來源：下載用哪個工具與參數、deferred 工具先載入定義、下載到 session 暫存、只有呼叫失敗才走手動並附失敗原因、下載後交給 `scripts/attach-upload.py`。
- `idd-issue` Step 1：adapter 表與 Telegram 流程改成先用 `download_message_media`；刪掉「不支援下載」與 che-msg#17；fallback 範本帶失敗原因。
- `idd-comment`：Step 0 加 `retain_attachments` task，新增 Step 2.7，以 `--public-policy skip --record-file` 呼叫 `attach-upload.py`（決定 c）；鐵律加一條。
- README 的 optional dependency 表與 `docs/commands.md` 的 `/idd-comment` 段各補一句。

## Non-Goals

- 決定 (c) 是否也套用到 `idd-issue`（Diagnosis 的 Open question）：沒有維護者的答案。`idd-issue` 現有的規則（有寫入權就上傳，不看 repo 是否公開）與 `idd-issue-multi-finding-source` 那條 SHALL 不動。
- 不把檔案另存到專案的歸檔目錄；公開 repo 的檔案在 session 結束後只剩清單（#420 的範圍）。
- 不改 `idd-comment` 的 `allowed-tools`。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `issue-attachments`: 新增一條 requirement，規定外部來源帶來的檔案怎麼下載與保留。

## Impact

- Affected specs: `issue-attachments`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/tests/attachment-retention/test.sh`
  - Modified: `plugins/issue-driven-dev/rules/process-attachments.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-comment/SKILL.md`
  - Modified: `plugins/issue-driven-dev/README.md`
  - Modified: `docs/commands.md`
