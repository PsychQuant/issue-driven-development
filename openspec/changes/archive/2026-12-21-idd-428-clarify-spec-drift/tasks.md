## 1. 測試

- [x] 1.1 `spec-example: idd-clarify / how Step 4.8.A decides` 的測試（新 suite clarify-unattended）
- [x] 1.2 spec-path-refs：讀不到的檔不當成沒有懸空路徑；`mktemp -d` 失敗時停下

## 2. 規格

- [x] 2.1 兩條 requirement 的 delta；Purpose 一段直接改

## 3. 收尾

- [x] 3.1 在 bash 5 與 `/bin/bash` 3.2 跑 clarify-unattended、spec-path-refs；驗證：皆 0 失敗
