## 1. 測試

- [x] 1.1 Example「where the objects of a submodule come from」、「which copies are used」與「the directory of an issue holds its submodules」：`rest-queue` suite 的 `the-submodules-of-a-directory` 記下每個 submodule repo 有沒有送出物件，再拿走起始 repo 的 submodule 來檢查資料夾；驗證：改動之前失敗
- [x] 1.2 Example「a git command that fails while a directory is made」：新的區塊 `a-directory-that-is-tried-again` 用假的 git 讓 clone 或 submodule 失敗一次、每次、被訊號結束、留下檔案；驗證：改動之前失敗
- [x] 1.3 同一個 Example 的最後一列：同一層最後一個 submodule 失敗時，已經 clone 好的那些最後也有檔案；驗證：只有重試、沒有補上檔案時失敗
- [x] 1.4 Example「the skill runs next in the background」：`rest-queue` suite 的 `the-skill` 檢查 `idd-all` 的文字；驗證：改動之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/submodules.py`：commit 記錄的 submodule 裡，哪些在起始 repo 有，從 `idd-ci-gate.sh` 搬出來共用；驗證：`idd-ci-gate` suite 沒有改而通過
- [x] 2.2 [after: 2.1] requirement「The directory of an issue holds its submodules」：`rest-queue.py` 的 `borrow_submodules`；驗證：`rest-queue` suite
- [x] 2.3 [after: 1.2] requirement「A directory that cannot be made is tried again before the run stops」：`rest-queue.py` 的 `tried` 與 `forget_empty`，取代第一版比對錯誤文字的做法；驗證：`rest-queue` suite
- [x] 2.4 [after: 1.4] 同一個 requirement 的最後一段：`idd-all` 第 3 步在背景執行 `next`，〈整個 run 停下〉寫明試過三次、為什麼不換下一張、照抄哪一行；驗證：`rest-queue` suite
- [x] 2.5 CHANGELOG
