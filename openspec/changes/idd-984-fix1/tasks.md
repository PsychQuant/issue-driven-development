## 1. 測試

- [x] 1.1 Example「the directory of an issue holds its submodules」新的一列：`rest-queue` suite 放一個名稱長 256 個字母的檔案進 submodule，起始 repo 有與沒有這個 submodule 各一次；驗證：改動之前 `next` 以 0 結束，6 項失敗
- [x] 1.2 Example「a git command that fails while a directory is made」新的與改過的列：filter 第一次與每次都失敗、訊號結束底下的程式、密碼裡有 `/`、`.gitmodules` 沒有寫到的 submodule、clone 的 git 目錄不見了，以及「nothing any more, after that」只試一次；驗證：除了最後一項原本就成立，其他在改動之前共 11 項失敗
- [x] 1.3 Example「the gate without lib/submodules.py」：`config-source` suite 對有與沒有那個檔案的閘門各跑五種呼叫；驗證：有檔案時是 3、10、10、0、0，沒有時都是 4

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] requirement「The directory of an issue holds its submodules」與「A directory that cannot be made is tried again before the run stops」：`rest-queue.py` 的 `checkout_submodules`、`borrow_submodules`、`tried`、`git_words`，以及 `clone_into` 裡的 `clone`；驗證：`rest-queue` suite 改到的兩個區塊在 git 2.43 與 2.51 都通過
- [x] 2.2 requirement「Each issue of a rest run runs in a directory of its own」：只改一句，做不成 clone 時的結束碼是在再試之後
- [x] 2.3 [after: 1.3] requirement「The gate runs nothing without the module about submodules」：只有規格與測試，閘門的程式不改
- [x] 2.4 CHANGELOG
