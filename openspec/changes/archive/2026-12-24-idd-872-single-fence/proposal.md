**GitHub-side tracker**: #872

## Problem

`verify-round.py codex-prompt` 把已經包好資料標記的檔再包一層，外掛自己寫的說明句落在外層標記之內。跨模型那一席照規則把它們報成注入，每一輪多出幾則與改動無關的發現。

## Root Cause

- `cmd_codex_prompt` 對每個檔都呼叫 `fenced()`，不管寫檔的那一步是否已經包過。
- diff 外寫入的清單，標記之內還有外掛寫的判讀指示。

## Proposed Solution

- 檔案照寫它的那一步的格式包好時，原樣放進提示詞；認不出來就照舊包一層。
- 標記之內只留查到的內容與狀態，怎麼判讀移到標記之前。

## Non-Goals

- 不改 pai 引擎：它把整個 context block 再包一層，在另一個 repo。
- 不改五個 Claude 席位讀檔的方式。

## Success Criteria

- 用真正的步驟產生的檔組成的提示詞，任何一對標記之內沒有另一對標記，也沒有外掛的說明或指示。
- 沒有包好的檔仍然整份包在標記之內。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/scripts/tests/verify-round/test.sh, plugins/issue-driven-dev/scripts/tests/verify-external-writes-scan/test.sh, plugins/issue-driven-dev/CHANGELOG.md
