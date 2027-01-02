## Context

`.claude/.idd/local.json` 是一個 clone 自己的設定，通常不進 git，所以別台機器、別的協作者與新的雲端 container 都讀不到。這個設定說的是 repo 的性質，每個 run 都要看得到。

## Decisions

### 路徑用 `.claude/.idd/repo.json`，即使 `.claude/` 常被忽略

忽略規則只影響還沒追蹤的檔。讀取走 git 的物件（預設 branch 上的那個 commit），不看工作樹，所以忽略規則擋不住讀取；檔案進 git 之後，之後的修改也照常看得到。唯一的影響是第一次 `git add` 要加 `-f`，而且 `git status` 不會提醒：`repo-settings.py set` 會說，開工那一行也會說「工作樹裡有一份，但還不算數」。換成 repo 根目錄的新資料夾可以省掉這個 `-f`，代價是 IDD 的檔散在兩處。`.claude` 本身是 submodule 或 symbolic link 的 repo 放不了這個檔，`set` 對 symbolic link 會拒絕。

### 不認得的欄位算讀不懂

打錯的欄位名稱（`auto-merge`）若被略過，維護者會以為設定有效。舊版的 IDD 讀到新版才有的欄位時也停下，不會悄悄略過 repo 的規則。

### 設定不改 run 的 review 旗標

`--review` 會讓 verify 不釘住範圍、沒有停止模式時只修 Blocking。這個設定只管誰合併，所以其他步驟與能合併的 run 完全相同，留給人的 PR 是修好的。

### rest 在既有工作檢查的 repo 裡讀

rest 不在啟動它的 repo 裡 fetch，所以在 `rest-check.git` 裡讀。

## Risks / Trade-offs

- 打開設定的 repo，rest 會一次留下多個 open PR，彼此可能衝突。
- 之後把設定拿掉，先前那些 PR 的正文仍寫著由人合併，rest 不會接手它們。
