## 1. 入口

- [x] 1.1 requirement「A person types four commands」：15 個 skill 的 frontmatter 加上 `user-invocable: false`；驗證：Example「the frontmatter of each skill」在 `skill-description-contract` 對每個 skill 各檢查一次，舊的文字失敗 15 項
- [x] 1.2 `README.md`（含 Quick Start）、`CLAUDE.md`、`usecase-routing.md`、`docs/commands.md` 寫明四個入口與其他 skill 怎麼說；驗證：同一個 suite 檢查四份文件點名的是同樣四個

## 2. 同步由 skill 自己做

- [x] 2.1 requirement「A skill synchronises the status itself」：六處加上 `idd-comment` 與 `idd-close` 各一處同樣的句子都改掉；驗證：Example「the places that told a person to run it」
- [x] 2.2 `idd-all` 的 meeting action item 不再叫人跑 `/idd-update`；驗證：`actionability-gate` 執行那個 bash 區塊，看印出來的文字

## 3. `(no phase)`

- [x] 3.1 requirement「Blocked-state output is preserved as a distinct display group」加上沒有 phase 的那一列；驗證：Example「what the row of an undiagnosed issue shows」

## 4. 收尾

- [x] 4.1 [after: 1.1, 1.2, 2.1, 2.2, 3.1] `CHANGELOG.md` 列出 change；驗證：改到的 suite 0 失敗
