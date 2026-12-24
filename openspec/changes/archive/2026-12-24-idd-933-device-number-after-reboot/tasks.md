## 1. 認得沒有動過的資料夾

- [x] 1.1 requirement「One decision says who may write in the directory of an issue」：`reststate.recorded_folder` 以 `folderid.recorded` 判斷，`is_handout` 與 `rest-queue.py` 的 `adopt` 都用它；驗證：`rest-queue` suite 的 Example「the volume has another device number」，改之前的版本失敗六項
- [x] 1.2 requirement「A round's files live in a directory of their own until the round ends」：`verify-round.py` 的 `own_probe` 用同一個函式；驗證：`verify-round` suite 的 Example「the volume has another device number」，改之前的版本失敗三項
- [x] 1.3 複製品、另一個 clone、另一個 volume 的資料夾仍然拒絕；驗證：同兩個 Example，拿掉 inode 的比對、或拿掉同一個 volume 的條件，各有檢查失敗

## 2. 收尾

- [x] 2.1 [after: 1.1, 1.2, 1.3] `references/verify-round.md`、`skills/idd-all/SKILL.md` 與 `CHANGELOG.md` 說同一條規則；驗證：改到的 suite 0 失敗
