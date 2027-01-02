## 1. 測試

- [x] 1.1 Example「a host that installs its plugins from tags」逐列，以及以 `.` 或 `..` 結尾的 `path`；驗證：修正前的程式在這些列失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「In a marketplace host only the plugins the issue touched are candidates」的條件 2：`marketplace-members.py` 讀 `git-subdir` 的 `path`；驗證：suite `marketplace-members`、`distribution-detection`
- [x] 2.2 requirement「Every plugin is installed from a released version」：`marketplace-pins.py` 拒絕這種 `path`；驗證：suite `marketplace-pins`
- [x] 2.3 skill 名稱、README、`CHANGELOG.md`；驗證：suite `spec-path-refs`、`path-map-sync`、`docs-catalog-sync`
