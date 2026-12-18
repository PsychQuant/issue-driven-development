**GitHub-side tracker**: #407

## Why

`/idd-edit --correct` 的歸檔是被 git ignore 的目錄，也是更正前內容在本機唯一能還原的一份。`git clean` 清掉被 ignore 的檔案時會把它一起刪掉，沒有任何提示。#351 只在文件加了一句警告，而那句警告（「`git clean -X`（或 `-x`）會把它刪掉」）不準：用 git 2.55 在三種配置（`.claude` 部分被追蹤、完全未追蹤、整個寫進 `.gitignore`）實測，`-x` 或 `-X` 要同時帶 `-d`、或後面接了路徑才會刪；不帶 `-d` 也不接路徑時 git 不進入歸檔所在的目錄。

維護者 2026-12-17 的決定：位置不搬，在 read-guard hook 加一條，擋 Claude 在有歸檔的 repo 裡執行會刪掉歸檔的 `git clean`，並把文件的警告改成實際會刪的形式；擋不到人在自己終端機執行的 `git clean`，這點接受。威脅模型是 agent 出錯：會隨手執行 `git clean -fdx` 的正是 agent。

決定寫的是「同時帶 `-d` 與 `-x` 或 `-X`」。實測另外發現「`-x` 或 `-X` 加上路徑」（`git clean -fx .`）不帶 `-d` 也會刪，所以這個 change 把它列為第二種被擋的形式；決定裡列為不擋的 `git clean -fx`、`git clean -fX`（不帶 `-d`、不接路徑）仍然不擋。

## What Changes

- `hooks/archive-read-guard.py` 加一條規則與它自己的拒絕訊息：工作目錄在歸檔附近時，Bash、PowerShell、Monitor 的指令含 `git` 程式名、`clean`、帶 `x` 或 `X` 的短旗標，再加上帶 `d` 的短旗標或 `clean` 之後不是選項的字，就拒絕。不把字歸屬到個別指令，`-n` 試跑不豁免。
- `skills/idd-edit/SKILL.md`〈Backup 管理〉、`CHANGELOG.md` 3.5.0 的警告、`README.md` 的 hook 說明改成實際會刪的形式，並寫明 hook 擋 Claude、擋不到人。
- `scripts/tests/correction-archive/test.sh` 加 J 節：用真的 git 在三種配置下驗證哪些形式會刪、哪些不會（48 項），以及 hook 擋與不擋的形式。

## Non-Goals

- 搬移歸檔位置（維護者決定不搬）。
- 擋人在自己終端機執行的 `git clean`。
- 解析 `git -C`、`--git-dir` 或 `cd` 的目標：範圍只看工作目錄是否在歸檔附近；作用在別處 repo 的 `git clean` 列為已知限制。
- 其他會刪檔的指令（`rm -rf`、`git stash --all`）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `correction-archive`: 新增一條 requirement，read guard 拒絕會刪掉歸檔的 `git clean`。

## Impact

- 影響的程式：`plugins/issue-driven-dev/hooks/archive-read-guard.py`
- 影響的文件：`plugins/issue-driven-dev/skills/idd-edit/SKILL.md`、`plugins/issue-driven-dev/README.md`、`plugins/issue-driven-dev/CHANGELOG.md`
- 影響的測試：`plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh`
- 使用者看得到的改變：在有歸檔的 repo 裡，Claude 執行 `git clean -fdx`、`git clean -fx .` 這類指令會被拒絕，連同一行裡接在 `git clean -fx` 後面的其他指令或重導向也會；拒絕訊息說明原因與可以改用的寫法。
