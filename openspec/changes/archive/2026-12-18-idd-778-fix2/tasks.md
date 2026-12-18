Tests are in `plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh` and `scripts/tests/gh-egress/test.sh`. Each of the seven points has a test that fails on the code before this change (checked by running the new tests against the earlier scripts: 17 failures, all new).

## 1. Tests

- [x] 1.1 Tests for the seven points and the Examples of this change; verification: they fail against the scripts of 22fb579d

## 2. Code

- [x] 2.1 [after: 1.1] `scripts/lib/cloud-session.sh`, `scripts/publish-gate.sh`, `scripts/keep-commits.sh`, `scripts/gh-egress.sh`, `skills/idd-all/SKILL.md` Phase 5; verification: cloud-session and gh-egress pass in bash 5 and /bin/bash 3.2
- [x] 2.2 [after: 2.1] `CHANGELOG.md`; the whole suite once in bash 5; verification: no failure that main does not have
