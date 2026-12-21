## 1. 測試與實作

- [x] 1.1 測試：`gh-egress` suite 加 pr-create、pr-edit 的送出內容與每一種拒絕（attestation、家目錄路徑、mention、空正文、email、缺旗標、雲端的 privacy line 與 hold）；`gh-egress-rollout` suite 把 PR 的兩列改成「算」、加七列，並斷言四個呼叫點已改走 wrapper。驗證：實作前兩個 suite 失敗
- [x] 1.2 [after: 1.1] `scripts/gh-egress.sh`、`scripts/lib/gh_egress_rest.py`：兩個動作；`--base`、`--head` 讀值但不進 digest；pr-edit 套用 edit 的空正文下限。驗證：`gh-egress` suite 在 bash 5 與 /bin/bash 3.2 都是 0 失敗
- [x] 1.3 [after: 1.2] 同一個 commit 裡把 skill 與 reference 的直接呼叫全部改掉，`scripts/egress-callsites.py` 加三項。驗證：`python3 plugins/issue-driven-dev/scripts/egress-callsites.py` 結束碼 0；`gh-egress-rollout`、`cloud-session` suite 在兩個 bash 都是 0 失敗
- [x] 1.4 [after: 1.3] `rules/privacy-scrubbing.md`、`references/claude-code-remote-tools.md` 的動作列舉，CHANGELOG 條目
