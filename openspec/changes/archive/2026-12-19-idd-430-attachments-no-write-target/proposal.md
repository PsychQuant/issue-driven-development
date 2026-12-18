**GitHub-side tracker**: #430

## Why

`idd-issue` Step 4 把 `gh release view || gh release create` 與 `gh release upload` 寫死在 issue 所在的 repo 上，不看那個 repo 是誰的，也不看有沒有附件：

1. 沒有附件時仍會在 target repo 建立一個空的 `attachments` release（連同一個 tag）。
2. 對 target repo 沒有寫入權時，先嘗試建立 release，上傳失敗後整個步驟以 exit 1 結束；issue 已經開了，附件既沒上傳、issue 上也沒有任何紀錄。
3. 硬性規則寫「全部上傳」，沒有別的合規結果，所以第 2 種情況無論如何都違規。

## What Changes

- Step 4 的機械部分搬進 `scripts/attach-upload.py`，SKILL.md 只留呼叫它的幾行與結果表。
- 沒有附件：不呼叫 gh。
- 沒有寫入權（`--scrub-level` 是 `enforce`、空的或不認得的值）：不對 target 呼叫任何 `gh release`；issue body 經 `gh-egress.sh` 補一段「未上傳」清單（檔名、大小、SHA-256，不含本機路徑與原始檔名）；stderr 一行說明原因與檔案在本機的位置；exit 0。清單寫不進 body 時 exit 1。
- 有寫入權（`warn`、`light`）：行為與原本相同（release 不存在就建立、ASCII 檔名、撞名換名）。
- 硬性規則的文字加上這一個例外（封閉列舉，只有「沒有寫入權」一種）。
- `--public-policy skip` 與 `--record-file` 兩個選項給 `idd-comment` 用（#415）；`idd-issue` 不傳，行為不受影響。

## Non-Goals

- 「有寫入權但不是自己的 repo」要不要建立 release（Diagnosis 的 Open question 1，選項 A／B／C）：沒有維護者的答案，不做。這種 target 的行為與原本相同。
- 檔案不上傳時另外存到哪裡（Open question 2、3）：不新增設定欄位，不複製檔案；檔案留在原本暫存的位置，stderr 告訴使用者路徑。
- 不清理先前已經建在別人 repo 上的 release。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-issue-multi-finding-source`: 「preserve all source-type adapters」那條的附件規則加上「沒有寫入權」的例外與兩個 scenario。
- `issue-attachments`: 新增一條 requirement，定義 `scripts/attach-upload.py` 的三種結果。

## Impact

- Affected specs: `idd-issue-multi-finding-source`、`issue-attachments`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/attach-upload.py`
  - New: `plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/rules/process-attachments.md`
