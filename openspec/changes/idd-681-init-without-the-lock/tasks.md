## 1. init without the lock

- [ ] 1.1 Requirement "The commands of one rest run do not overlap", Example "the lock of the run that made the directory cannot be opened": the two rows (marker spec-example: idd-all-rest / the lock of the run that made the directory cannot be opened in plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh). Verified by the rest-queue suite.
- [ ] 1.2 The same requirement, Example "a run that names the issue goes on in a directory a run left": gate exits 0 and run after init gets to its own guardrails in the rows that go on (marker spec-example: idd-all-rest / a run that names the issue goes on in a directory a run left in plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh). Verified by the rest-queue suite.
- [ ] 1.3 The text of requirement "idd-all runs rest mode as a loop over the single-issue pipeline" names the codes of init when the lock cannot be taken. Verified by reading it against cmd_init.
