## 1. 測試

- [x] 1.1 Example「what counts as a heading」：`skill-section` suite 裡縮排的程式碼區塊真的縮排，同一份 skill 也交給 CommonMark 解析器核對，節的大小另外核對一個有下層標題的與一個中文的；驗證：只核對測試本身時，改之前解析器找到兩個多的標題；只認行首圍欄、大小算到下一個標題、大小算 bytes 的程式都會失敗
- [x] 1.2 Example「a section longer than a page」與「what is refused」：區塊改成約 27,000 bytes，並核對拒絕時印出的原因；驗證：把門檻改成一半的程式與不拒絕而當掉的程式都會失敗
- [x] 1.3 Example「what the hook prints」：`compact-skill-note` suite 比對整行，並拿掉 `O_NOFOLLOW` 與 `O_NONBLOCK` 再讀一次；驗證：只印名稱與指令的 hook 會失敗，拿掉兩個旗標的那一項在改 hook 之前失敗
- [x] 1.4 `skill-abort-defined` 與 `spectra-install` 認得三個以上反引號的圍欄，`session-start-commit-rule` 在 `mktemp` 失敗時停下；驗證：`skill-abort-defined` 的掃描程式在改之前看不到四個反引號的區塊

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] requirement「A section of a skill can be read on its own」：`scripts/skill-section.py` 的說明文字與規格一致；驗證：`skill-section` suite
- [x] 2.2 [after: 1.3] requirement「After a compaction the session is told which skills to read back」：`hooks/compact-skill-note.py`；驗證：`compact-skill-note` suite
- [x] 2.3 [after: 2.1, 2.2] `CHANGELOG.md`
