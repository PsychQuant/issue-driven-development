**GitHub-side tracker**: #365

## Why

`/idd-edit --prepend-note` 把附註放在留言最上面。很多檢查看第一行認留言，加了附註就認不出來：實測一則 Implementation Complete 加了附註之後，`spec-change.py ic` 不再選中它，`idd-close` 的封存檢查就不執行。`idd-close` Step 3.6 的那一處已經修好（#708、#809），其他至少五處沒有。

維護者 2026-12-19 的決定：不逐處教檢查略過附註，由 `--prepend-note` 自己處理。

## What Changes

- 留言以 IDD 的標題或標記開頭時，附註放在那幾行底下；其他留言照舊放最上面。哪些開頭算，是封閉列舉，涵蓋每一個看第一行的檢查所認的形狀。
- 放在標題底下的附註不帶 `---`：分隔線會讓 `--correct --section '<那個標題>'` 只碰得到附註。理由有好幾行時每一行都加引用符號，免得 `**Spec**:` 這種行被讀成留言自己的內容。
- `idd-comment` 的 errata 指標不再排除「第一行是標題或標記」的留言：當初排除的原因就是附註會把標題擠下去。

## Non-Goals

- 改已經寫出去的附註。那些仍靠 `idd-close` Step 3.6 的做法。
- 改任何一個檢查。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `append-vs-modify-discipline`: `--prepend-note` 的附註放在哪裡。
- `in-place-correction`: errata 指標的適用範圍。

## Impact

- Affected specs: `append-vs-modify-discipline`, `in-place-correction`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/tests/prepend-note-placement/test.sh`
  - New: `plugins/issue-driven-dev/scripts/tests/prepend-note-placement/check.py`
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-comment/SKILL.md`
  - Modified: `plugins/issue-driven-dev/rules/append-vs-modify.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
