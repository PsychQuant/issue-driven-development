**GitHub-side tracker**: #410

## Why

`spec-change.py links --base` 回報 #410 改過的三條 requirement 沒有可執行的對照：兩條沒有 Example，一條既有的 Example（`verbatim check outcomes`）在測試裡沒有標記。

## What Changes

- `append-vs-modify-discipline` 的 verbatim-preserve requirement 加上 Example「the seven verbatim labels」；`discussions-intake` 的 Provenance requirement 加上 Example「the Provenance label line」。requirement 的文字不變。
- `scripts/tests/in-place-correction/test.sh` 補三個 `spec-example:` 標記，並檢查 `references/discussions-intake.md` 不再有寫在引用區塊外的舊標籤。
- `rules/append-vs-modify.md` 的 `/idd-edit` 一節補上 `issue:<N> --append`（#347）。

## Non-Goals

- 不改任何行為。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `append-vs-modify-discipline`: 加 Example。
- `discussions-intake`: 加 Example。

## Impact

- Affected specs: `append-vs-modify-discipline`, `discussions-intake`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh`
  - Modified: `plugins/issue-driven-dev/rules/append-vs-modify.md`
