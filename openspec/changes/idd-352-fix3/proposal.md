**GitHub-side tracker**: #352

## Problem

#352 的 verify 第 3 輪（PR #1012）找到：

- PATH 上第一個 `python3` 沒有 Markdown parser 時，`idd-diagnose` Step 3.4 什麼都不寫，即使後面有一個裝了 parser 的。停下來的是 `idd-edit-helper.py existing-mentions`。`idd-diagnose` Step 0.5、Step 5 與 `idd-clarify` Step 6.5 也用它。base 就是這樣。
- 規格 `plain-summary` 的例子說 Step 3.4 在這種環境寫得進去，和上一項矛盾；帶這個標記的測試只跑了其中一支程式。
- 答完 Clarity 的列會改摘要，但是另外幾條較早的規格仍說只有 Status 那一格會變，或說區塊接在留言的最後。
- 規格寫了 `None` 加上 deferred record 的例子，測試沒有跑這一種。
- 問題都答完了，而正文已經被人改成認不出收合的樣子時，摘要仍叫人回答，也沒有提示。
- 「要你做的事」與它的清單中間有一個空行時，答完之後會多出「沒有」。
- 找 `python3` 時不看 parser 的版本，而且會在 plugin 的資料夾留下編譯檔。

## Root Cause

- `existing-mentions` 只用執行它的那一個 `python3`，沒有照 #580 往後找。
- 同樣的搜尋寫在三個地方，每一份都少了一點東西：版本、`-B`。
- 改規格時只改了自己新寫的要求，沒有把全部的主規格搜尋一遍。

## Proposed Solution

- 新增 `scripts/lib/parser_python.py`：一支小函式，照 `gh-egress.sh` 的規則在 PATH 上找第一個有釘版 parser 的 `python3`。`existing-mentions`、`summary_fold.py`、`clarity-rows.py`、`attach-upload.py` 與 `diagnosis-resume.py` 的 `body-digest`、`stamp` 都用它，原本各自寫的兩份拿掉。`gh-egress.sh` 不改。
- 都沒有時照舊停下來，並說缺的是哪兩個套件。
- 測試跑 Step 3.4 的整個區塊，第一個 `python3` 是真的 venv；其他呼叫的地方也各跑一次。
- 較早的規格與說明都補上摘要的那一項，也補上區塊在收合裡的位置。
- 拿不掉摘要的那一句時，stderr 說一行；清單前面的空行不影響結果。

## Non-Goals

- `idd-update` 的 `current_status_splice.py` 與 `diagnosis-resume.py check` 照舊只用第一個 `python3`。
- 不改寫 `gh-egress.sh` 自己的搜尋。
- 不去認被人改寫過的摘要或收合，只說一聲沒有改。

## Success Criteria

- 第一個 `python3` 是沒有 parser 的 venv、後面有一個裝了 parser 的時候，上面每一步寫出來的內容和沒有 venv 時相同。
- PATH 上沒有一個 `python3` 有 parser 時，什麼都不寫，並說缺的是什麼。
- 主規格、SKILL.md、references 與 rules 沒有一句和程式矛盾的舊句子。

## Impact

- Affected specs: `mention-markdown-safety`, `plain-summary`, `idd-clarify`, `gh-egress-call-sites`, `routing-vagueness-layer`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/parser_python.py
  - Modified: plugins/issue-driven-dev/scripts/idd-edit-helper.py, plugins/issue-driven-dev/scripts/lib/summary_fold.py, plugins/issue-driven-dev/scripts/clarity-rows.py, plugins/issue-driven-dev/scripts/attach-upload.py, plugins/issue-driven-dev/scripts/diagnosis-resume.py, plugins/issue-driven-dev/skills/idd-clarify/SKILL.md, plugins/issue-driven-dev/references/plain-summary.md, plugins/issue-driven-dev/rules/append-vs-modify.md, plugins/issue-driven-dev/CHANGELOG.md
  - Removed: (none)
