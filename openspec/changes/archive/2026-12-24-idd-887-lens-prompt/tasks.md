## 1. 測試

- [x] 1.1 Example「what the prompt of a Claude seat holds」：跑 `SKILL.md` 的命令，讀五份 prompt；驗證：與 `codex-prompt.md` 的同一段逐 byte 相同，標記之外沒有別人寫的文字，`SKILL.md` 沒有任何一席的任務文字
- [x] 1.2 Example「what stops a prompt」：每個輸入各拿掉、清空一次，以及對不上的組合；驗證：結束碼 2，說明缺什麼，之前的 prompt 也不在
- [x] 1.3 Example「which text a seat gets under another profile」；驗證：lens 文字與 `references/verify-profiles.md` 相同

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3] requirement「A program writes the prompt of each Claude seat」：`lens-prompt`，與 `codex-prompt` 共用資料區塊；驗證：1.1 到 1.3 通過，`codex-prompt.md` 除了隨機標記之外與改動前相同
- [x] 2.2 [after: 2.1] requirement「The review rules reach a seat in its prompt」：`SKILL.md` 的五份範本換成一則只給路徑的派席訊息；驗證：`verify-round`、`verify-scratch-paths`、`verify-external-writes`、`spec-wrapper-contract`、`dispatch-model` 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.2] `references/verify-round.md`、`references/verify-profiles.md` 與 `CHANGELOG.md` 寫明；驗證：文字與程式一致
