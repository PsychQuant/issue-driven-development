## 1. 測試

- [x] 1.1 Example「what a reviewer is told not to run」：兩個 profile 的五席都有固定的一條與設定的每一項；跨模型那一席沒有；驗證：改動之前的程式在這幾項失敗
- [x] 1.2 設定讀不懂的各種寫法都停下、不寫規則檔；驗證：同上
- [x] 1.3 Example「whose list counts」：每一列都有檢查；驗證：同上

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] requirement「Reviewers are told what they must not run」：`verify-round.py rules` 用 `find-idd-config.sh` 找設定、檢查欄位、寫進規則；驗證：`verify-round` suite 0 失敗
- [x] 2.2 requirement「The review rules reach a seat in its prompt」：`SKILL.md` 把受審的目錄交給 `rules`，手寫的提示詞一定要貼規則檔全文，其他 profile 的每個 lens 也貼；驗證：同上

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2] `references/config-protocol.md`、`references/verify-round.md` 與 `CHANGELOG.md` 寫明欄位與還沒有做的部分；驗證：文字與程式一致
