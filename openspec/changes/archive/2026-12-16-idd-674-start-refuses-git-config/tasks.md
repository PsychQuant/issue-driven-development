## 1. start refuses GIT_CONFIG

- [x] 1.1 Requirement "What a rest run does not guard against", Example "the git location variables": start with GIT_CONFIG set exits 3, its reason line names GIT_CONFIG, and no run state is written (marker spec-example: idd-all-rest / the git location variables in plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh). Verified by the rest-queue suite; the new row fails before the change.
- [x] 1.2 Requirement "A rest run leaves the working tree it was started in as it was", Example "GIT_CONFIG does not move the writes of the helpers": with GIT_CONFIG set after start, next still leaves the named file as it was (marker spec-example: idd-all-rest / GIT_CONFIG does not move the writes of the helpers). Verified by the rest-queue suite.
- [x] 1.3 The skill's closed list of what a rest run does not guard against names GIT_CONFIG in its second kind. Verified by reading plugins/issue-driven-dev/skills/idd-all/SKILL.md against the requirement.
