## 1. 測試

- [x] 1.1 `scripts/tests/in-place-correction/test.sh`：既有的對照表上方加 `spec-example: in-place-correction / verbatim check outcomes`；K 段加 `spec-example: append-vs-modify-discipline / the seven verbatim labels` 與 `spec-example: discussions-intake / the Provenance label line`，並檢查 reference 沒有舊標籤；驗證：`python3 plugins/issue-driven-dev/scripts/spec-change.py links --base 524be653 --cwd .` 的 missing 是空的

## 2. 文件

- [x] 2.1 [after: 1.1] `rules/append-vs-modify.md` 的 `/idd-edit` 一節補上 `issue:<N> --append`；驗證：內容檢查
