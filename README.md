# issue-driven-development

A Claude Code plugin marketplace for the [Issue-Driven Development (IDD)](https://github.com/PsychQuant/issue-driven-development/blob/main/plugins/issue-driven-dev/MANIFESTO.md) methodology.

> **TDD writes tests. SDD writes specs. IDD solves bugs.**

## Plugins

| Plugin | Version | Purpose |
|--------|---------|---------|
| [`issue-driven-dev`](./plugins/issue-driven-dev) | 7.2.0 | Core IDD workflow — issue → diagnose → implement → verify → close. 19 skills(`/idd-all` 預設把衍生的 issue 與 epic 的 children 一起解在同一個 PR,不要時用 `--no-chain` 或設定 `"chain": false`;含 `idd-issue` multi-finding source mode for batch routing across new + existing issues from a single source document) + 9 rules + 40 references. |
| `idd-route` (coming) | 0.1.0 | Data-driven agent routing: recommends an agent per IDD issue, chosen among the agents that the repo's statistics file has records of. Wraps the [PsychQuant/idd-route-swift](https://github.com/PsychQuant/idd-route-swift) binary. |

## Installation

```bash
claude plugin marketplace add anthropics/claude-plugins-official
claude plugin marketplace add PsychQuant/parallel-ai-agents
claude plugin marketplace add PsychQuant/codex-pro
claude plugin marketplace add PsychQuant/issue-driven-development
claude plugin install issue-driven-dev@issue-driven-development

# gh-egress.sh 的 Markdown parser：沒有它，issue 與留言都送不出去
python3 -m pip install -r ~/.claude/plugins/marketplaces/issue-driven-development/plugins/issue-driven-dev/scripts/requirements-egress.txt
```

四個 marketplace 都要加：`issue-driven-dev` 依賴的三個 plugin 在另外三個 marketplace，少了任何一個，Claude Code 就不載入 `issue-driven-dev`。依賴的 plugin 會跟著自動安裝。

parser 需要 Python 3.10 以上（macOS 內建的 `/usr/bin/python3` 是 3.9，要另外裝一個）。pip 回 `externally-managed-environment` 時（Homebrew、Debian、Ubuntu 的 Python），在 pip 指令加上 `--user --break-system-packages`，這四個套件就只裝給你這個使用者。有設 `CLAUDE_CONFIG_DIR` 時，把路徑裡的 `~/.claude` 換成那個目錄。這份套件清單跟著 `main` 走；裝好的版本要的套件版本不同時，`gh-egress.sh` 會拒絕送出，並印出它那個版本的 pip 指令。

會改變行為的 issue 還需要 Spectra 的指令，見下面的 Requirements。

裝到的是 `.claude-plugin/marketplace.json` 指定的正式版本，不是 `main`（#998）。這份 README 跟著 `main` 走，可能已經寫到還沒發布的改動。

想試 `main`：先照上面裝好，再 clone 這個 repo，用 `--plugin-dir` 開 Claude Code。只有那一次 session 用 clone 裡的內容，裝好的版本不變。把 clone 的路徑或某個 branch 加成 marketplace 沒有這個效果：裝到的一樣是指定的正式版本。

```bash
git clone https://github.com/PsychQuant/issue-driven-development.git
claude --plugin-dir issue-driven-development/plugins/issue-driven-dev
```

## Requirements

走完基本流程（issue → diagnose → implement → verify → close）需要：

- **`gh`**（已登入 GitHub；建立附件的 release 需要 2.19.0 以上）、`git`、`jq`、`python3` 3.10 以上，以及 bash 3.2 以上
- **三個 plugin**：`superpowers`、`parallel-ai-agents`、`codex-pro`，照上面的指令安裝時會自動裝好
- **Markdown parser**：issue、留言與 PR 的文字都經過 `gh-egress.sh`，它用 [`scripts/requirements-egress.txt`](./plugins/issue-driven-dev/scripts/requirements-egress.txt) 釘住的版本檢查 `@` 提及。沒裝或版本不同時拒絕送出（結束碼 12），訊息會列出試過哪些 `python3`
- **Spectra 的指令**（桌面版的 `spectra`，或 npm 套件的 `spxa`）：會改變行為的 issue 要留下規格改動。兩個都沒有時，有人在場的 run 在 npm 裝得起來的機器上會問要不要安裝，其他情況停下並說明原因。先裝好：`npm install -g @kaochenlong/spxa@latest`（需要 Node.js 22.14 以上；安裝即表示接受 Spectra 的授權）。宣告 `no behaviour change` 的 issue、你沒有寫入權的 repo，以及 IDD 設定寫了 `"spec": "none"` 的 repo，不需要它
- **[OpenAI Codex CLI](https://github.com/openai/codex) 與 ChatGPT Pro**：`/idd-verify` 的跨模型審查要用。先跑 `codex login`；這一席的程式還需要 `/usr/bin/swift`（macOS 裝 Xcode Command Line Tools）。少了它們，報告會寫這一席沒有完成。雲端 session 不跑這一席

用純文字描述開 issue 不需要其他 plugin。

某些情境需要額外裝 plugin:

- **`.docx` / Telegram / Apple Mail / Apple Notes 來源** — `/idd-issue` 從這些來源讀文字 + 抽附件需對應 MCP plugin
- **`idd-verify --loop` / `idd-all` (PR, unattended) mode** — 需要 [`ralph-loop`](https://github.com/anthropics/claude-plugins-official) 作為 outer driver(#28 預計補完整文件)
- **Claude Code 雲端 session 跑 `/idd-all`（#416，實驗性）** — 在雲端環境的 setup script 安裝 plugin 與 egress 依賴；GitHub 走 REST、verify 只有 Claude、停在 verified；合併之後，可以在有人在場的雲端 session 或本機跑 `/idd-close`；`/idd-comment`、`/idd-edit`（#958）、`/idd-config`（#960）與 `/idd-reorganize`（#959）在那裡也照原本的指令跑。見 [`references/claude-code-remote-tools.md`](./plugins/issue-driven-dev/references/claude-code-remote-tools.md)

完整 matrix 與 install 指令見 [`plugins/issue-driven-dev/README.md#requirements`](./plugins/issue-driven-dev/README.md#requirements)。

## 發布新版

使用者裝到哪一個版本，由 `.claude-plugin/marketplace.json` 的 `source` 決定（#998）。合併到 `main` 的改動，要等發版才會到使用者手上。

在本機、更新到最新的 `main` 上，跑 `/idd-release`（#1004）。它先列出這一版涵蓋什麼、有什麼對不上、建議哪個版本號，人選了「發布」，才照下面的步驟做，最後再裝一次確認。發布的那一步用 `/harness-devtools:plugin-deploy`（`harness-devtools` 3.5.0 以上）。不用 `/idd-release` 時，自己照順序做：

1. 發 `issue-driven-dev` 時，先跑 `bash plugins/issue-driven-dev/scripts/release-idd-binary.sh check`。結束碼是 1 時，先照那支程式開頭的步驟發布執行檔，更新本機的 `main`，再跑一次到結束碼是 0。要在第 2 步之前做：`main` 上有還沒推的 commit 時，執行檔發不出去。
2. 在那個 plugin 的 `CHANGELOG.md` 的 `[Unreleased]` 下面加上這一版的標題（`## [<版本>] - <日期>`），把它的 README 與這個檔案裡的版本也改好，commit，不用推。
3. 跑 `/harness-devtools:plugin-deploy <plugin>`。它改 `plugin.json`、`marketplace.json` 的版本與 `source.ref`，檢查過之後，把上一步的 commit、發版的 commit 與 tag 一次推出去。發 `issue-driven-dev` 時有兩點不同：
   - 它的說明要 plugin 用執行檔那個 release 的版本號。這裡不用：執行檔有自己的版本號（tag 是 `idd-bin-v<版本>`）。
   - 它讀不出 plugin 要用哪一版執行檔，所以停在 `PUBLISH: unchecked` 問你。第 1 步確認過了，加 `--release-checked` 重跑。
4. 跑 `python3 scripts/marketplace-pins.py check`，見「手動發布」的第 3 步。

不要用 `/harness-devtools:plugin-update` 發版：它預設不推 tag，遇到要升版號的情況就停下來。

### 手動發布

1. 在 `main` 上用一個 commit 改好：
   - 那個 plugin 的 `.claude-plugin/plugin.json`：`version`
   - `marketplace.json` 那一項：`version`，以及 `source.ref`，寫成 `<plugin>-v<版本>`。`idd-route` 0.2.1 發布時沒有 tag，所以現在寫的是 `sha`；它下次發版時，把 `sha` 換成 `ref`
   - CHANGELOG 與兩份 README 的版本

   發 `issue-driven-dev` 之前，先跑 `bash plugins/issue-driven-dev/scripts/release-idd-binary.sh check`。結束碼是 1 時，先照那支程式開頭的步驟發布執行檔。
2. 在這個 commit 上打同名的 tag，和 `main` 一起推。`P` 是 plugin，`V` 是要發布的版本：

```bash
P=issue-driven-dev V=7.2.0
git tag "$P-v$V" main && git push --atomic origin main "$P-v$V"
```

3. 跑 `python3 scripts/marketplace-pins.py check`。它到 GitHub 確認每個 plugin 指定的是那個版本的 tag，tag 在 `main` 的歷史裡，而且那裡的版本和 `marketplace.json` 寫的相同。CI 的 `marketplace-pins` 跑的是同一支，所以先用 PR 準備發版的話，那個 PR 的這一項會一直是紅的。不要用 GitHub 的按鈕合併它，改在 `main` 上做第 1、2 步：按鈕不會推 tag，從合併到 tag 推上去之間沒有人裝得起來。讀不到 GitHub 時它印 `unknown`，結束碼是 2。沒有改過 `url` 的話，這和你的改動無關，重跑就好。

推不上去時，先用 `git tag -d "$P-v$V"` 刪掉本機的 tag，把 `main` 更新好，再從第 2 步重來。不刪的話，tag 還指著更新之前的 commit。一個 commit 同時發兩個 plugin 時，兩個 tag 都打好，寫在同一個 `git push --atomic` 後面；推不上去時，兩個 tag 都要刪。

`--atomic` 讓 commit 與 tag 一起成功，或一起失敗。分開推的話，中間有一段時間 `marketplace.json` 指向不存在的 tag，所有人都裝不起來。雲端 session 推不了 tag，所以發版要在本機做。

## Why a separate marketplace?

IDD is a methodology unto itself with its own [MANIFESTO](./plugins/issue-driven-dev/MANIFESTO.md) and steady release cadence (38+ versions). Pulling it out of `psychquant-claude-plugins` (which has ~36 unrelated plugins) gives:

- Cleaner discoverability for users adopting IDD without the rest of the PsychQuant ecosystem
- Independent release cycle
- Room to grow related sister plugins (`idd-route`, future `idd-bench` / `idd-stats` / `idd-codex-companion`)

## Migration from psychquant-claude-plugins

If you previously installed `issue-driven-dev` from `psychquant-claude-plugins`, you need to switch source:

```bash
claude plugin uninstall issue-driven-dev@psychquant-claude-plugins
```

Then run the commands under [Installation](#installation).

Settings (`.claude/issue-driven-dev.local.json`, `.claude/.idd/`) and per-repo state are preserved — they live in your project repos, not in the plugin install.

## Workflow

```
issue → diagnose → implement → verify → close
  ①        ②           ③         ④       ⑤
```

Each step is one skill. See [the plugin README](./plugins/issue-driven-dev/README.md) for details.

## License

MIT

## 可追溯的 AI 討論（3.2.0）

`idd-discuss` 將明確指定的人與 AI 對話整理為本地草稿，取得本次發布授權後建立或追加
GitHub Discussion。它保留來源與更正歷史，使用穩定ID避免正常重試重複發布；不確定結果
先核對，不盲重送。`idd-ask --corpus all` 可查回 Discussion 主文、留言與回覆，並保留
既有 issue 檢索。這改善可追溯性，不代表所有 AI 溝通或正確性問題都已解決。

詳細契約見 [Discussion capture](plugins/issue-driven-dev/references/discussion-capture.md)。
