**GitHub-side tracker**: #557

## Why

`archive-settle` 只比名稱與標題：MODIFIED 的內文沒有套用，或標題還在而段落文字掉了，仍回 `ok`。另外實測發現，capability 已經存在時，封存保留原本的 Purpose，delta 的 Purpose 安靜消失。

## What Changes

- `archive-settle` 比對段落與 requirement 的內文。
- `delta-check` 指出 capability 已有 Purpose 時 delta 寫了另一份。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 修改 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
