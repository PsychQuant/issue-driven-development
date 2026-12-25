## 1. 測試

- [x] 1.1 Example「what the clean-up of Phase 6 leaves」：`close-stage/scenarios.sh` 的六列與 SKILL.md 的比對；驗證：在改動前都失敗
- [x] 1.4 Example「the clean-up of a run that never reached Step 0.7」：`close-stage/scenarios.sh`，跑的是 SKILL.md 給的那個指令；驗證：在改動前失敗
- [x] 1.2 Example「what init says when it cannot write」：`close-stage/scenarios.sh` 的三列；驗證：第三列以非 root 帳號執行，在改動前是 traceback 與 1
- [x] 1.3 鎖的測試：`lock_holder.py` 與六項檢查；驗證：拿掉鎖、把比對移到鎖外、拿掉 gate 或 `next` 的重看、拿掉有停止模式時的紀錄核對，五種改壞的版本各有失敗的檢查

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「A run that stops removes only its own record」：`reset` 的兩個選項可以一起給；SKILL.md Phase 6（meeting report 與還沒跑到 Step 0.7 的 run 在內）、abort 的例外、`references/unattended-contract.md`
- [x] 2.2 requirement「init says when it could not write the run state」：建不了資料夾時也以 3 結束，其他行為不變，寫進規格
- [x] 2.3 Phase 4 那一段的文字；`ledger_check` 與 `state_lock` 的說明寫明為什麼維持現狀

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2, 2.3] `CHANGELOG.md` 列出 change
