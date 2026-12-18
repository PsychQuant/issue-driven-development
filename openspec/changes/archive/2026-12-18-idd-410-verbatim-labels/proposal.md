**GitHub-side tracker**: #410

## Why

`/idd-edit --correct` 以封閉的標籤清單辨識「原話引文」。清單只有三個標籤時，本 repo 的 issue 裡引用區塊內帶標籤的原話引文有一部分不受保護，`--correct` 可以改寫它們。維護者 2026-12-17 的決定：採 Diagnosis 的 O2 加 O4。

## What Changes

- 標籤清單由三個改為七個，仍是封閉列舉、不得類推：`Original text`、`**Original`（前綴，涵蓋原本的 `**Original**`）、`**Point `、`**原始`、`**原文`、`(verbatim)`、`（逐字）`。
- 寫在引用區塊前一行的標籤不算；裸字 `verbatim`、`逐字`、`原文`、`原始` 不是標籤；AI 引用 AI 的區塊（`**Quoted residue**`）不算原話、不保護。
- 凍結語料 `scripts/tests/in-place-correction/verbatim-corpus.tsv`：2026-12-18 讀取本 repo 的 issue 正文與 comment，822 個引用區塊只留標籤形狀（引文本身不留）。區塊內帶標籤的原話引文 213 個，七個標籤保護 211 個（三個標籤時 187 個）；其他 609 個區塊 0 誤收。完成條件：97/100 以上、0 誤收。
- `references/discussions-intake.md` 的 Provenance 模板與 `idd-issue` 組 body 的區塊，把標籤改寫在引用區塊裡（`> **原文（opening post，逐字）**：`）。
- 同步重述清單的地方：兩份 spec、`rules/append-vs-modify.md`、`idd-edit`／`idd-verify`／`idd-diagnose`／`idd-reorganize` 四個 SKILL.md。

## Non-Goals

- 不承認引用區塊前一行的標籤（Diagnosis 的 O3）：要改區塊的定義，字彙是開放集合。
- 沒有標籤的 `> 「…」` 仍辨識不出來，只能靠寫入端的模板。
- 既有 issue 裡已經寫在區塊外的 Provenance 標籤不回頭改。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `in-place-correction`: verbatim block 的標籤清單改為七個，加上 Example 與凍結語料的完成條件。
- `append-vs-modify-discipline`: `verbatim-preserve` 重述的清單同步為七個。
- `discussions-intake`: Provenance 的標籤寫在引用區塊裡。

## Impact

- Affected specs: `in-place-correction`, `append-vs-modify-discipline`, `discussions-intake`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/rules/append-vs-modify.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`、`skills/idd-verify/SKILL.md`、`skills/idd-diagnose/SKILL.md`、`skills/idd-reorganize/SKILL.md`、`skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/discussions-intake.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh`
  - New: `plugins/issue-driven-dev/scripts/tests/in-place-correction/verbatim-corpus.tsv`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
