## 1. 測試

- [x] 1.1 Example「what the stats files hold」與「where the skill finds the script」：新的 `route-candidates` suite 執行 script，並照原文執行兩個 skill 的區塊；驗證：兩個區塊的檢查在改動之前的 skill 上失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `route-candidates.py` 與兩個 skill；驗證：`route-candidates` 0 失敗
- [x] 2.2 [after: 2.1] 其他寫著舊名單的文件，回填的預設值寫明不是查到的模型；驗證：suite 檢查名單沒有寫回去
