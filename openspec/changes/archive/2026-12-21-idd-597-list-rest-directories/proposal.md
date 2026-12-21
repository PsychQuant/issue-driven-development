**GitHub-side tracker**: #597

## Why

rest mode 每一張 issue 在自己的 clone（`<top>/.claude/worktrees/rest-<N>/`）裡跑，而且不刪任何資料夾（#478 的決定）：每一個都留著，由人看過之後刪。跑過幾次之後 clone 累積起來，要刪就得先逐個檢查裡面有沒有只存在那裡的東西（沒推的 commit、沒 commit 的改動、stash、tag）。

## What Changes

- `rest-queue.py dirs --cwd C --repo O/R`：列出那個資料夾底下每一個 `rest-<N>` 與 `.rest-<N>-…`，各自查到的事實：GitHub 上 issue 的狀態、它的 branch 的 PR 各自的結果，以及 clone 裡八種東西的數量與名稱（封閉清單）。
- 唯讀：不需要 token、不讀 run 的狀態、不拿鎖、不 fetch、不寫任何檔。`report` 結束 run 之後照樣能跑。
- 讀不到的寫讀不到；沒查的種類明列（封閉清單）。
- 不下結論：輸出不說哪個可以刪。刪不刪由人逐個決定。
- 總報告加一句：決定之前可以要求列出這些資料夾。報告不寫指令名。

## Non-Goals

- 不刪資料夾，也不判斷哪個可以刪：#478 試過兩輪自動判斷，每一輪都找到新的「只存在這裡」的情況（使用者設定下 fetch 會刪掉本機 tag、縮小的 refspec、git notes、hard link）。
- 不新增給人打的入口：人呼叫的 skill 仍是四個；`idd-all` 在人要求時呼叫這個子命令。
- 不接手留下的資料夾（#566）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-rest`: 見 delta。

## Impact

- Affected specs: `idd-all-rest`
- Affected code:
- Modified: `plugins/issue-driven-dev/scripts/rest-queue.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
