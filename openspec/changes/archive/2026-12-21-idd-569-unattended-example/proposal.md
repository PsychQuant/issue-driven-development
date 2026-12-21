**GitHub-side tracker**: #569

## Why

#478 之後，不帶 issue 號的 `/idd-all`（只帶旗標）是 rest mode：逐張跑 repo 裡可以跑的 open issue。capability `choice-first-decision-rendering` 的 Scenario「Unattended mode auto-proceeds without blocking」仍拿 `/idd-all --pr` 當無人在場的例子，照字面讀是一個 rest run。MANIFESTO 裡同一句在 #478 已經改成 `/idd-all #N --pr`。

## What Changes

- 那個 Scenario 的例子改成 `/idd-all #N --pr`。
- 這條 requirement 由照著 SKILL.md 做事的模型執行，沒有程式可以測：加一行 `No executable check:` 寫明理由。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `choice-first-decision-rendering`: 一個 Scenario 的例子。

## Impact

- Affected specs: `choice-first-decision-rendering`
- Affected code:
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
