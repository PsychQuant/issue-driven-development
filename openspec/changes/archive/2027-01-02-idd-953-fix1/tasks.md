## 1. 測試

- [x] 1.1 Example「what the identifier net does with a home path」新增與改過的列：`gh-egress` suite；驗證：Windows 路徑的前置字元、斜線寫法、`travis` 與 `jenkins` 的檢查在改程式之前失敗
- [x] 1.2 Example「home paths in texts put together at random」：`home-paths-random.py`，25 份文字、每份 40 條路徑、種子 1 到 25；驗證：在改程式之前失敗；改壞樣式的任一部分時，它或 1.1 的固定例子失敗
- [x] 1.3 Example「a payload with a macOS home path」：`discussion-publisher` suite 現有的測試加上標記

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] requirement「The wrapper checks titles and bodies for home paths of Linux and Windows」：`lib/egress_body.py` 的兩個樣式與帳號清單、`rules/privacy-scrubbing.md`、`CHANGELOG.md`；驗證：`gh-egress` suite
- [x] 2.2 requirement「The title and the body of a pull request go through the wrapper」「Issue writes pass the gates and leave over REST」「The scan looks for a python3 that loads the parser」「Authorised egress through existing gate」：「a home path」改成「a macOS home path」；驗證：這幾條的 Example 都有帶標記的測試
