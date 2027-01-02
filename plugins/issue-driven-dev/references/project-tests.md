# 跑被開發專案的測試：預設平行（#467）

> 契約：`openspec/specs/project-test-policy`。指令由 `scripts/project-test.py` 組出來；本檔是說明。

IDD 的流程會在本機跑**被開發專案**的測試。這份文件規定 IDD 自己組測試指令時怎麼組。它不管 IDD 自己的測試套件，也不管 `idd-verify` 的 reviewer 怎麼平行（那是 #466）。

## IDD 在哪裡跑專案測試

封閉列舉，只有這三處，不得依性質相似類推：

| 位置 | 誰決定指令 |
|------|-----------|
| `idd-implement` Step 3 的 TDD 循環，與 commit 前的全套件測試 | 專案有 `project_tests.test_command` 就用它；沒有就用 `project-test.py plan` 印的指令。TDD 的紀律仍由 `superpowers:test-driven-development` 負責，這裡只決定「跑全套件時用哪一行指令」 |
| `idd-verify` 的 coordinator 或 reviewer 為了查證一個 finding 而跑測試 | 同上 |
| `idd-all` Phase 4.5 的 CI 閘門 | `ci.command`（`config-protocol.md` 的 `ci` 欄位）。那是專案自己的指令，IDD 不改寫，也不加平行旗標 |

## 兩個 runner

封閉列舉，只有這兩個，不得依性質相似類推到其他 runner（Node、Go、Rust 等照專案自己的指令跑，IDD 不加旗標）：

| runner | IDD 組的指令 | 依據 |
|--------|-------------|------|
| pytest | `python3 -m pytest -n auto`；專案的 `.py` 檔裡有 `scope="module"` 的 fixture 時加 `--dist loadfile`（同一個檔的測試留在同一個 worker） | `pytest` 本身是序列；平行要 `pytest-xdist` 的 `-n` |
| `swift test` | `swift test --parallel` | `swift test --help`（Apple Swift 6.4.2）：`--parallel/--no-parallel`，預設 `--no-parallel`；另有 `--num-workers` |

怎麼認 runner（`--runner` 沒給時）：資料夾有 `Package.swift` 是 swift；有 `pytest.ini`、`pyproject.toml`、`setup.cfg`、`tox.ini`、`setup.py`、`conftest.py` 之一是 pytest。兩種都有，或都沒有，helper 回 exit 3、不組指令：帶 `--runner` 再問一次，或用專案自己的指令。

## 怎麼用

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/project-test.py" plan --cwd "$CWD" --interaction "$INTERACTION"
```

印一行 JSON。`shell` 是要跑的指令，`mode` 是 `parallel`、`serial` 或 `project`，`report` 是要寫進報告的那一行。結束碼：

| exit | 意思 | 接下來 |
|------|------|--------|
| 0 | 有指令 | 跑 `shell` |
| 3 | 認不出 runner，或兩種都有 | 用專案自己的指令，或帶 `--runner` |
| 4 | 設定檔不是一般檔案或讀不出來，或 `project_tests` 的值不在表內 | 停下，回報 stderr 那一行；不猜指令 |
| 6 | 找到一個 `test_command`，但它的來源不被接受（見〈`test_command` 只從一個地方讀〉） | 停下，回報 stderr 那一行；不跑那個指令，也不改用 IDD 組的指令 |
| 5 | attended，而且沒裝 `pytest-xdist` | 問使用者一次（見下） |

helper 只印指令。它不跑測試、不安裝東西、不改檔案；唯一會啟動的程式是專案的 python，用來問一次 `import xdist`。

## 沒裝 pytest-xdist

IDD **不自動安裝** `pytest-xdist`：安裝會改使用者的 Python 環境。

- **attended**：`plan` 回 exit 5 與一個問題。問使用者一次：自己裝好再繼續，或這次用序列。裝好就重跑 `plan`；選序列就加 `--without-xdist` 重跑。同一個 session 不再問第二次。
- **`/idd-all` 的 run**（#918）：帶 `--interaction attended` 跑 `plan`；exit 5 時照 [`run-questions.md`](run-questions.md)問（`--site xdist`，`default:` 是「這次用序列」）。沒人回答就加 `--without-xdist` 重跑。
- **unattended**：`plan` 直接回序列的指令，`reason` 與 `report` 寫明「pytest-xdist is not installed」。

## 平行下有失敗時

平行跑出現失敗，不直接當成失敗，也不當成通過。三步：

1. 把失敗的測試交給 `rerun`，它印出序列重跑那幾個的指令（pytest 用 `-n 0` 加測試 id；swift 用 `--no-parallel` 加每個測試一個 `--filter`）：

   ```bash
   python3 "${CLAUDE_PLUGIN_ROOT}/scripts/project-test.py" rerun --cwd "$CWD" --runner pytest -- "tests/test_a.py::test_x"
   ```

2. 把平行失敗的 id 與序列重跑仍失敗的 id 各寫成一個檔（一行一個），交給 `classify`：

   ```bash
   python3 "${CLAUDE_PLUGIN_ROOT}/scripts/project-test.py" classify --parallel-failed "$PF" --serial-failed "$SF"
   ```

3. 照結束碼處理（封閉列舉，只有這三種）：

   | exit | `verdict` | 處理 |
   |------|-----------|------|
   | 0 | `pass` | 沒有失敗 |
   | 1 | `fail` | 序列下也失敗：是真的失敗，照一般的紅燈處理 |
   | 2 | `warning` | 只在平行下失敗、序列通過。**不算通過**：把 `report` 那一句原樣寫進報告（Implementation Complete 的 `**Tests**` 行、verify 的 Scope Check），交給人看。常見原因是 worker 之間共用了狀態 |

## 共用外部資源的測試要隔離

多個 worker 同時用同一份外部資源（同一個資料庫、同一個暫存資料夾、同一份使用者設定檔的外部工具）時，會互相卡住或輸出缺檔。要平行，先讓每個 worker 用自己的那一份：

- `pytest-xdist` 在每個 worker 的環境變數設 `PYTEST_XDIST_WORKER`（`gw0`、`gw1`…；不是平行執行時沒有這個變數）。用它選出各自的資源，例如 `profile_dir = base / os.environ.get("PYTEST_XDIST_WORKER", "main")`。
- `tmp_path` 這類 pytest 內建的 fixture 已經是每個測試一份，不必另外處理。
- 隔離不了的測試檔，專案可以在 `project_tests` 把平行關掉，或寫自己的 `test_command`。

## 設定

`.claude/.idd/local.json` 的 `project_tests`，欄位見 [`config-protocol.md`](config-protocol.md) 的 `project_tests` 一節：`parallel`（關掉平行；有 `pytest-xdist` 時 pytest 帶 `-n 0`，專案自己的 pytest 設定寫了 `-n auto` 也照序列跑）、`workers`（固定 worker 數）、`test_command`（專案自己的指令，IDD 照原樣跑、不加旗標）。

### `test_command` 只從一個地方讀

`test_command` 是會被 shell 執行的文字，所以來源比另外兩個鍵嚴，條件與 `idd-ci-gate.sh` 對 `ci.command` 的要求相同：

- 只讀 git 工作樹最上層自己的 `.claude/.idd/local.json`。上層目錄的設定檔、repo 裡子目錄的設定檔、舊檔名（`.claude/issue-driven-dev.local.json`）、不在 git 工作樹裡的資料夾，都不接受。
- 那個檔與通往它的兩層資料夾（`.claude`、`.claude/.idd`）必須是真的檔案與資料夾（不是 symbolic link）、屬於目前的使用者、group 與 others 不可寫。
- 那個檔不能被 git 追蹤；`.claude` 與 `.claude/.idd` 不能有 `.git`，也不能是 submodule。

以上是封閉列舉，不得依性質相似類推出別的可接受來源。任何一項不成立，`plan` 回 exit 6、stdout 不印東西、stderr 一句話說明原因；它不會退回 IDD 自己組的指令，因為專案既然寫了 `test_command`，預設指令很可能不是對的那一個。理由：上層目錄的設定檔可能不是這個 repo 的人放的，被追蹤的設定檔可能來自別人的 commit。

`parallel` 與 `workers` 不會被執行，仍從往上找到的第一個設定檔讀（被追蹤的也可以）。

這組檢查只有一份實作：`scripts/lib/configsource.py`，`idd-ci-gate.sh`（`ci.command`）與 `idd-clone.py` 也呼叫它（#841）。閘門另有三個條件不套用在這裡，因為它們保護的是閘門自己做的 checkout：clone 的 git config 設了 filter 或 include、`<root>/.git` 必須是一般形狀、linked worktree 讀主工作樹的設定。

## 報告要寫什麼

`Implementation Complete` 的 `**Tests**` 行與 verify 報告 `### Scope Check` 裡的 `Tests:` 行，寫 `plan` 印的 `report`：這一輪是平行還是序列、幾個 worker（`-n auto` 時抄 runner 自己印的 worker 數）、為什麼是序列。平行與序列的證據強度不同：序列通過不代表平行下穩定，平行通過不代表與執行順序無關。

## 沒有查證的事

- `-n auto` 在機器已經很忙時是否合適：沒有量過。預設不設上限；要限制就設 `project_tests.workers`。
- Swift Testing（`import Testing`）與 `--parallel` 的關係：只查證了 `swift test --help` 的旗標說明，沒有查證 Swift Testing 自己的預設。
- 平行是否比序列快：#467 記的那一次實測沒有證明這一點（當時機器另有重負載）。
