**GitHub-side tracker**: #357

## Why

`idd-357-epic-is-a-tracker` 讓 `/idd-all` 拒絕 tracker，帶 `--in-chain` 時也一樣。`/idd-all-chain` 的迴圈對 queue 裡的每一張都呼叫 `/idd-all`，root 也在內，而且把沒有到 verified 的 run 當成失敗、丟掉同一個 root 底下還沒跑的 issue。所以 `/idd-all-chain #<Epic>` 照迴圈走會停在 root，children 一張都跑不到。chain 接 bundle children 的行為原本只寫在 skill 開頭的說明裡，迴圈沒有實作。

## What Changes

- `idd-all-chain` Phase 2 的迴圈加一段 `tracker-root`：從 queue 取出的 issue 是 tracker 時不呼叫 `/idd-all`，把它還開著的 children 照正文的順序排到 queue 前面，掛在同一個 root 底下。
- `scripts/tracker-check.py` 加 `children`：印出 tracker 還開著的 children。
- tracker root 不進 cluster PR 的 `Refs` 行；報告把它標成 tracker。

## Non-Goals

- 不改 chain 的其他行為；`idd-all-chain` 的規格檔不動（另一個進行中的變更在改它）。
- Phase 0.4 對 root 的 diagnosis-readiness 提問不改：tracker root 沒有 Diagnosis，attended 時仍會被問一次。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `north-star-tracker`: 新增一條 requirement。

## Impact

- Affected specs: `north-star-tracker`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tracker-check.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/tracker-check/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
