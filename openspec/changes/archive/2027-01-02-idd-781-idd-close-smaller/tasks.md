## 1. Step 6.5

- [x] 1.1 Example「the script answers as the block did」與「the audit of each choice」：`distribution-sync` suite 把搬動前的 bash 凍結在 `before-781/`，和新的 script 對同一批 repository 各跑一次；驗證：script 還沒寫時，這個 suite 有 186 項失敗
- [x] 1.2 [after: 1.1] `scripts/distribution-sync.py` 的 `detect` 與 `record`；Example「a lost audit does not stop the close」；驗證：兩邊的型態、候選、送給 `gh-egress.sh` 的參數與留言全文相同，包含讀不到留言與被拒絕的情況
- [x] 1.3 [after: 1.2] `idd-close` Step 6.5 改成呼叫 script，Step 4 印出結案留言的號碼；Example「placeholders stop the two commands」；驗證：從 `SKILL.md` 剪出的兩個指令在 bash 與 zsh 執行，placeholder 沒換掉時以 2 結束、不問 GitHub
- [x] 1.4 [after: 1.3] `references/distribution-detection.md` 拿掉第二份函式，改寫成輸出的說明；`distribution-detection`、`marketplace-members`、`close-cloud` 三個 suite 改成呼叫 script；驗證：三個 suite 0 失敗，案例表不變

## 2. `--retroactive`

- [x] 2.1 判準的定義、理由與歷史移到 `references/close-retroactive.md`；表、執行 helper 的 bash、三件必做的事與誠實規則留在 `SKILL.md`；驗證：`closing-summary-prose-drift` 與 `close-retroactive-table` 0 失敗，bash 的指令部分逐位元組相同，拿掉的每一段都在 reference 裡

## 3. 大小上限

- [x] 3.1 Example「what the check says about a size」「the reason has to be that of this limit」「it is named and not judged」：`skill-size` suite；驗證：`check.py` 還沒寫時 22 項全部失敗
- [x] 3.2 [after: 2.1, 3.1] `limits.tsv` 只有 `idd-close` 一列，上限是瘦身後的大小進位到 4096 的倍數；驗證：`skill-size` 0 失敗
- [x] 3.3 [after: 1.3] `cross-block-vars/limits.tsv` 的 `idd-close` 從 55 調低到 44；驗證：`cross-block-vars` 0 失敗

## 4. 收尾

- [x] 4.1 [after: 3.2] `CHANGELOG.md` 列出 change；驗證：改到的 suite 與讀 `idd-close/SKILL.md` 的 suite，結果和改動前的版本比對
