## 1. Verify round 1 of #667

- [x] 1.1 Test the Example "GIT_CONFIG does not move the writes of the helpers" against what it states: `next` exits 0 and its output names #5 (row 1), and the new row 3, the read side (`scripts/tests/rest-queue/test.sh`)
- [x] 1.2 Test the Example "every process the helpers start goes without GIT_CONFIG": a scan of the source, and `reststate._out` (`scripts/tests/rest-queue/test.sh`)
- [x] 1.3 Test the Example "delete-branch under GIT_CONFIG" (`scripts/tests/close-stage/scenarios.sh`); each new check fails on a mutant of the code it guards
- [x] 1.4 CHANGELOG: the headline of the #667 entry names the two helpers and points to #674
