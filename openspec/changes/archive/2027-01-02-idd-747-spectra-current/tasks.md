## 1. 測試（先寫，先看到失敗）

- [x] 1.1 Example「what happens to a copy that npm installed」：suite `spectra-current`，用假的 `npm` 跑每一列；驗證：沒有 `spectra-current.sh` 時每一列都失敗
- [x] 1.2 Example「what happens to the desktop app」：用假的 `brew`、`gh`、`pgrep` 與一個假的 app 跑每一列；驗證：同上
- [x] 1.3 Example「when the hidden desktop app is named」：印出的指令實際跑一次，跑完用的是桌面版；驗證：同上
- [x] 1.4 Example「the preflight after the update」：真的 `spec-change.py preflight` 在更新前後各問一次；驗證：同上
- [x] 1.5 Example「where the update is called」：契約的那一段原樣用 bash 與 zsh 執行，三個 skill 只指過去、沒有複本；驗證：改契約與 skill 之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3] `scripts/spectra-current.sh`；驗證：suite 0 失敗，用 bash 3.2 跑也一樣
- [x] 2.2 [after: 1.4, 1.5] `references/spec-wrapper.md` 第 1 步的「保持 Spectra 最新」與狀態表，`idd-all` Step 3b.0、`idd-implement` Step 0.6、`idd-plan` Step 2 各一句
- [x] 2.3 兩份 README、`references/claude-code-remote-tools.md`、`CHANGELOG.md`

## 3. 規格

- [x] 3.1 「An attended run installs spxa after the person agrees once」改成只管第一次安裝；「A repository without Spectra stops and a third-party clone proceeds」加上更新之後再問一次
