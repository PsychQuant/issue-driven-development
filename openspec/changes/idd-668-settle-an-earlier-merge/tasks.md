## 1. The close of a session that stopped

- [ ] 1.1 Requirement "A rest run keeps its review flag", Example "the session that took the run over takes the close of one that stopped": settle-merge hands the close to the token of the run when the issue is open, and refuses any other token (marker spec-example: idd-all-rest / the session that took the run over takes the close of one that stopped in plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh). Verified by the rest-queue suite.
- [ ] 1.2 Requirement "A rest run keeps its review flag", Example "an earlier close stage is settled without a merge": the five rows (marker spec-example: idd-all-rest / an earlier close stage is settled without a merge in plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh). Verified by the close-stage suite.
- [ ] 1.3 Requirements "The commands of one rest run do not overlap" and "One decision says who may write in the directory of an issue": settle-merge is in the list of commands that take the token. Verified by the token table of the rest-queue suite.

## 2. A run that names its issue

- [ ] 2.1 Requirement "idd-all runs rest mode as a loop over the single-issue pipeline", Example "a run that names the issue settles an earlier run before it records its own": the block of Step 0.7 does what each row says (marker spec-example: idd-all-rest / a run that names the issue settles an earlier run before it records its own in plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh). Verified by the rest-queue suite, which runs the block.
