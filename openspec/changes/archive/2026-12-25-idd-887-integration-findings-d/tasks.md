## 1. Prompt

- [x] 1.1 Example「what a prompt does with the bytes of the diff」：`verify-round.py` 讀 `diff.patch` 的位元組，讀不到與空的分開說；驗證：`verify-round` suite 對應的檢查在舊程式上失敗
- [x] 1.2 Example「which record of external writes a round gets」：`idd-verify` 的收集器只在這一輪沒有 issue、沒有 PR、清單傳到了而且是空的時候寫 `(none recorded.)`；驗證：`verify-round` suite 對應的檢查在舊的 SKILL.md 上失敗

## 2. 跨 shell 的值

- [x] 2.1 Example「what the freshness gate compares」：閘門自己帶 `INPUT_SOURCE` 與 `FROZEN_SHA`，其他值停下；驗證：`verify-diff-freshness` suite 對應的檢查在舊的 SKILL.md 上失敗
- [x] 2.2 印出 `ORIGINAL_BRANCH`，還原的區塊自己帶值；驗證：`checkout-keeps-ignored` suite 只用印出的值還原

## 3. 規格與文件

- [x] 3.1 Example「what each reader does with a refusal」：規格與 `lib/configsource.py` 的說明列出四個讀者；驗證：`config-source` suite 比對呼叫這個檢查的程式
- [x] 3.2 `references/verify-round.md` 與 `CHANGELOG.md` 寫明以上的改變
