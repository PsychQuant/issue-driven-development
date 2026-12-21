**GitHub-side tracker**: #475

## Why

PR #853 的審查（三個 Codex 席位）在這個 change 的程式上找到的缺陷，這一輪修正。縮短的程式從環境變數讀整份清單；清單大於一個行程能收的大小時，Python 根本起不來，到不了縮短那一步。

## What Changes

- 清單先用 shell 內建的 `printf` 寫進暫存目錄的檔案，Python 從檔案讀。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spectra-archive-post-ic`

## Impact

- Affected specs: `spectra-archive-post-ic`
- Affected code:
  - Modified: `.claude/scripts/spectra-archive-post-ic.sh`, `.claude/scripts/tests/spectra-archive-post-ic/test.sh`
