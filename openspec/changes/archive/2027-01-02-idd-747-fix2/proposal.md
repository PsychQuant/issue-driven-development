**GitHub-side tracker**: #747

## Problem

第三輪 verify 找到一項擋住的問題。Homebrew 直接換掉桌面版，新版不能用時沒有換回舊版的做法，原本能往下走的 run 因此停下。npm 那一邊先試新版再換上，沒有這個問題。

其餘要修的：新版換到原位之後、確認能用之前被中斷時，舊版會被刪掉；run 的資料夾不是 session 的資料夾時，PATH 的相對項目仍會讓 script 更新沒有在用的那一份；訊息裡教人查原因的指令會換掉能用的版本；兩個 run 看的日期資料夾不同時會同時更新；無人值守的更新會替人接受新版的授權。另外有兩個測試看不出它該擋的錯，兩處規格寫得比程式做的多。

## Root Cause

- 桌面版沒有「先試再換」的地方，script 也沒有留下可以換回去的那一份。
- 收拾的那個函式只看原位有沒有檔案，不看那是不是確認過的版本。
- 一天一次的資料夾擋不住看著另一個資料夾的 run。

## Proposed Solution

- Homebrew 更新之前，先在 app 旁邊留一份複本。更新之後 app 不見了或印不出 skill 內文，就把複本放回去。留不了複本時只回報，不更新。
- 只有確認新版能在原位執行之後，才刪掉舊版；其他結束的方式都先放回舊版。npm 與桌面版共用這一個函式。
- 旁邊有別的 run 的資料夾時不更新；換上之前再讀一次裝好的版本，不是原來那一版就不換。
- 新的 `spxa` 執行之前，先比對兩版的 `LICENSE`；不同時留著舊版，說明在哪裡讀條款、怎麼自己更新。
- 教人查原因的指令改成裝進一個新的資料夾，而且不執行套件的安裝腳本。
- 契約的呼叫先 `cd` 到 run 的資料夾。
- 契約與三個 skill 的句子在測試裡都比對整句；假的 `npm` 記下沒有帶 `-g` 的呼叫。
- 規格寫明 Phase 0 不查更新有沒有用，以及哪些情況仍然會留下不能用的指令。

## Non-Goals

- npm 上一有新版，下一次檢查就會裝上並執行。這一點沒有變，風險寫在規格與 README。
- 桌面版的授權條款不比對。
- Phase 0 不先判斷更新有沒有用：要問 npm、GitHub 或 Homebrew 才知道有沒有新版，在那裡問等於把更新搬到 Phase 0。

## Success Criteria

- 桌面版更新之後不能用、app 不見、或更新途中收到 SIGTERM 時，3.0.0 都回到原位，preflight 仍是 `ready`。
- 新版在原位確認時收到 SIGTERM，原來的版本還在。
- 照著 `failed:` 那一行印的指令執行之後，裝好的版本沒有變。
- 新版的 `LICENSE` 不同時，新版沒有被執行，也沒有換上。

## Impact

- Affected specs: `spec-on-every-issue`, `idd-pr-hitl-modes`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/spectra-current.sh, plugins/issue-driven-dev/scripts/spec-preflight-early.sh, plugins/issue-driven-dev/scripts/tests/spectra-current/test.sh, plugins/issue-driven-dev/scripts/tests/spec-preflight-early/test.sh, plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/references/claude-code-remote-tools.md, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/CHANGELOG.md
