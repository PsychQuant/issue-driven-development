## 1. 文件與檢查

- [x] 1.1 `docs/idd-online/SKILL.md` 的 A、B 預設不停；依 requirement「Texts are posted without asking unless a listed condition holds」，停下的條件集中成「先看清單」七項，A、B 與第 4 節的兩種停頓都引用它。測試檔帶標記 spec-example: idd-online / when the texts are shown first。驗證：suite idd-online-doc 逐項比對清單。
- [x] 1.2 依 requirement「Every text and every commit passes a privacy check that needs no installation」，隱私檢查改成逐句看加一行可以直接執行的 `grep`，commit 在凍結之前查。測試檔帶標記 spec-example: idd-online / what the mechanical privacy line prints。驗證：從檔案抽出那一行，Example 的每一列各跑一次。
- [x] 1.3 依 requirement「Text of other people's pull requests is not read」，找已有的 PR 時只印號碼。測試檔帶標記 spec-example: idd-online / which open pull requests belong to the issue。驗證：從檔案抽出指令，對四個 PR 的資料執行。

## 2. 收尾

- [x] 2.1 `docs/commands.md` 的 `/idd-all` 一節連到這份檔；CHANGELOG 的 [Unreleased] 加條目（#752）。驗證：讀 docs 的 suite 通過。
