**GitHub-side tracker**: #747

## Problem

第一輪 verify 找到三項擋住的問題。`npm install -g` 直接換掉正在用的 `spxa`：下載時被中斷或卡住，原本能用的那一份就不見了，run 停下；下載期間，同一台機器的其他 run 也找不到它。PATH 有相對項目時，更新的不是 IDD 接著會用的那一份。

其餘要修的：大版本上限比的不是 Spectra 的版本；新版印了字但以 1 結束時照樣換上；`/idd-all` 在 Phase 0 把「要更新 Spectra」當成一定會停；安裝那一題沒有說之後會自動更新；用 pnpm 或版本管理工具裝的 `spxa` 擋住桌面版時沒有說明；兩個帶標記的測試沒有驗到 Example 寫的事。

之後加上的一項：維護者問同意授權的那一行該放在哪裡。沒有 Spectra 的指令時，訊息請人自己跑安裝指令再重來，但雲端 session 裝的東西不會留到下一個 session，所以那裡這樣做沒有用。

## Root Cause

- npm 先搬走舊的 package 才下載新的，而 script 讓它直接對著正在用的那一份做。
- script 丟掉 PATH 的相對項目之後才找指令，沒有確認整個 run 用的是同一個檔案。
- npm 套件有自己的版本號，與裡面的 Spectra 版本分開編號；只比了前者。

## Proposed Solution

- 新版先裝進原來那一份旁邊的資料夾，在那裡確認可以用，再用改名對調。中斷時原來的那一份還在原位。
- `npm install` 加上等待時限與較少的重試，不執行套件的安裝腳本。
- PATH 照原樣與只留絕對項目時找到不同的檔案，就不更新。
- 新版裡的 Spectra 第一個數字不同時只說一聲。
- `update Spectra:` 在 Phase 0 印一行後往下走；更新關掉時照舊停下。
- 印出 `failed:` 時重問一次 preflight，照它的答案做。
- 安裝那一題說明之後會自動更新、怎麼關掉。
- 雲端 session 缺指令時，訊息多說一句：接受授權的人把安裝指令放進自己的雲端環境的 setup script。`references/claude-code-remote-tools.md` 新增一小節說明怎麼放。IDD 不替任何人放：公開的 plugin 不能代替別人接受授權。

## Non-Goals

- 新版沒有其他把關：發布之後下一次檢查就會裝上。風險寫在規格裡。這個選擇是 Claude 做的，依據是 2026-12-12 在 #742 的決定，之後可以改。
- 兩次改名之間的那一刻沒有指令，不另外處理，寫在規格裡。
- `type -P` 選到沒有執行權限的檔、preflight 不看 `~/Applications`：原本就這樣，不在這一輪。

## Success Criteria

- 下載時收到 SIGTERM 或 SIGKILL，原來的版本還在，preflight 仍是 `ready`。
- 下載期間開始的另一個 run 找得到指令，preflight 是 `ready`。
- PATH 的相對項目選到另一個檔案時，什麼都不安裝。
- 不在雲端時，缺指令的訊息一個字都沒有變；在雲端時，只有 npm 裝得起來的那一種多那一句。

## Impact

- Affected specs: `spec-on-every-issue`, `idd-pr-hitl-modes`
- Affected code:
  - New: plugins/issue-driven-dev/swift/Sources/IDDSystem/CloudSession.swift
  - Modified: plugins/issue-driven-dev/scripts/spectra-current.sh, plugins/issue-driven-dev/scripts/spec-preflight-early.sh, plugins/issue-driven-dev/scripts/spec-change.py, plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpectraCommand.swift, plugins/issue-driven-dev/scripts/tests/spectra-current/test.sh, plugins/issue-driven-dev/scripts/tests/spec-preflight-early/test.sh, plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh, plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/references/claude-code-remote-tools.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/CHANGELOG.md
