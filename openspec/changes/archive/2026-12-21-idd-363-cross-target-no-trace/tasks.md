測試在 `plugins/issue-driven-dev/scripts/tests/target-place/test.sh` 與 `scripts/tests/third-party-target/test.sh`。每個 Example 的檢查上方有 `spec-example: <capability> / <Example 標題>`。先寫測試、看到失敗，再改 script 與 skill。

## 1. 測試

- [x] 1.1 `target-place` suite：`relation`、`remember`、`access`、`name`、`record`，`gh` 是從檔案回答 `api repos/<name>` 的 stub，`HOME` 指到暫存目錄；驗證：script 還不存在時整個 suite 失敗
- [x] 1.2 `third-party-target` suite：把 `idd-clarify` Step 1、2、6，`idd-issue` Step 0.5.E、0.5.F、4.5、4.6 與 `idd-update` Step 5 的區塊從 SKILL.md 切出來，在 bash、`/bin/bash` 3.2、zsh 實跑；驗證：改 skill 前 190 項裡 115 項失敗

## 2. 實作（#363）

- [x] 2.1 [after: 1.1] `scripts/target-place.py`；驗證：`target-place` suite 全過
- [x] 2.2 [after: 2.1] `idd-clarify/SKILL.md`：Step 1 解析 `--repo`，Step 2 有 `--repo` 時不看目前的目錄，Step 6 沒有寫入權時只顯示；驗證：suite 的 idd-clarify 三段
- [x] 2.3 [after: 2.1] `idd-issue/SKILL.md`：Step 0.5.A、0.5.E、0.5.F、3.5 (c)、4.5、4.6；驗證：suite 的 idd-issue 四段
- [x] 2.4 [after: 2.3] `references/third-party-target.md`、`references/config-protocol.md`；驗證：suite 的內容檢查

## 3. 實作（#364）

- [x] 3.1 [after: 2.1] `idd-update/SKILL.md` Step 5：讀完正文之後問 `access`，不是 `write` 就寫本機紀錄並結束；驗證：suite 的 idd-update 段
- [x] 3.2 [after: 3.1] `scripts/tests/idd-update-splice/test.sh` 的 `gh` stub 回答 `api repos/o/r` 的權限、暫存的 plugin 根目錄放進 `target-place.py`，原有的斷言不改；驗證：121 項全過，證明有寫入權時行為不變
- [x] 3.3 [after: 3.1] `references/dashboard-comment.md` 的〈更新機制〉第 0 步，四個 lifecycle skill 的 dashboard 那一行各加一句；`references/working-tree-writers.md` 登記本機紀錄；驗證：suite 的內容檢查、`dashboard-comment` 與 `rest-queue` 的 inventory 檢查

## 4. 收尾

- [x] 4.1 [after: 3.3] CHANGELOG `[Unreleased]` 各加一條
- [x] 4.2 [after: 4.1] 在 bash 5 與 `/bin/bash` 3.2 跑改到的 suite 與執行到改過檔案的 suite；驗證：皆 0 失敗
