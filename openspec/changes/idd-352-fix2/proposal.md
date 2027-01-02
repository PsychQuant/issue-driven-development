**GitHub-side tracker**: #352

## Problem

#352 的 verify 第 2 輪（PR #1012）找到：

- `/idd-issue --from-discussion` 組正文的區塊在 bash 5.3 會把有 HTML 的貼文整節丟掉，issue 照樣建立；貼文沒有 HTML 時，bash 5.2 與 5.3 會少一個空行。
- 貼文有沒有 HTML 由 parser 判斷，而 GitHub 與它不完全一樣：包在很多層清單或引用裡的 `</details>` 它看不到，照樣會提早結束收合。
- PATH 上第一個 `python3` 沒有 Markdown parser 時，原本能做的寫入都停下來；`/idd-close` 說成「留言讀不到」。
- `/idd-issue --multi-finding` 自己寫 `### Clarity Surface`，但是沒有改摘要；Step 4 的 `#### Choice Default Record` 另貼一則時，摘要也不提，規格沒有說。
- 摘要的那一項換一種寫法就不會改，也沒有說；項目的內容寫在下一層清單時，拿掉那一句會多出「沒有」。
- 找收合與那一項的兩個式子，文字一長就很慢。
- 規格與說明有三處和程式不同：`verify-round.py check` 會擋下一部分的字、不能用的字的清單不完整、`append-vs-modify.md` 說 `summary_fold.py` 會把句子拿掉。

## Root Cause

- `$( … )` 裡有 here-document 時，bash 5.2 與 5.3 會重組後面的命令，`{ a; b; }` 一行裡的分號會不見。
- 「有 HTML 才放到收合下面」需要一支和 GitHub 看法完全相同的 parser，我們沒有。
- 新的步驟要用 parser，卻沒有照 #580 找另一個 `python3`。
- 會加 Clarity 列的地方漏算一個。

## Proposed Solution

- 討論串貼文的引用一律放在收合下面，不管裡面有什麼。`summary_fold.py html`、它的結束代碼與它的隨機測試都拿掉。正文的每個命令自己一行。
- `summary_fold.py` 與 `clarity-rows.py` 在這個 `python3` 沒有 parser 時，問 PATH 上第一個有的；都沒有才停，而且說缺的是 parser。
- multi-finding 草擬好的正文建立前先經過 `clarity-rows.py summary`，和另外兩條路相同。
- 找不到那一項時在 stderr 說一行；內容在下一層清單時，拿掉句子之後那一行是空的。
- Choice Default Record 另貼一則的情形寫明不涵蓋：`/idd-all` 最後的報告會列出來。
- 兩個式子改成每個位置只讀一次。
- 不能用的字寫成一條規則，清單是例子；規格說出 `verify-round.py check` 擋什麼、不擋什麼。

## Non-Goals

- 不為 Choice Default Record 多讀多寫一次 Diagnosis。
- 不檢查 verify 報告的摘要用了哪些字；`verify-gate.py` 與 `verify-round.py` 不改。
- 人自己改寫過的「要你做的事」（例如冒號寫在粗體裡）不去認，只說一聲沒有改。

## Success Criteria

- 不管貼文裡有什麼，issue 的其餘各節都在收合裡，貼文一字不差地在收合下面；bash 3.2、5.2、5.3 與 zsh 結果相同。
- PATH 上有任何一個 `python3` 有 parser，三個地方就照常寫入；都沒有時說缺的是 parser。
- 六萬字的怪異輸入在幾秒內讀完。

## Impact

- Affected specs: `plain-summary`, `idd-clarify`, `idd-close-residue-acknowledgement`
- Affected code:
  - New: (none)
  - Modified: plugins/issue-driven-dev/scripts/lib/summary_fold.py, plugins/issue-driven-dev/scripts/lib/current_status_splice.py, plugins/issue-driven-dev/scripts/clarity-rows.py, plugins/issue-driven-dev/skills/idd-issue/SKILL.md, plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/plain-summary.md, plugins/issue-driven-dev/references/discussions-intake.md, plugins/issue-driven-dev/rules/append-vs-modify.md, plugins/issue-driven-dev/CHANGELOG.md
  - Removed: (none)
