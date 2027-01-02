## MODIFIED Requirements

### Requirement: One check decides whether the config file may supply a command

Whether `.claude/.idd/local.json` at a root is the user's own untracked file SHALL be decided by one implementation, `scripts/lib/configsource.py`, and by no other code. Its readers are a closed list of five: `idd-ci-gate.sh` (for `ci.command`), `project-test.py` (for `project_tests.test_command`), `verify-round.py` (for `verify_forbidden`, capability `idd-verify`), `close-stage.py` (for `not_publishing`, capability `idd-pr-hitl-modes`) and `scripts/lib/configcopy.py` (before `idd-clone.py` or `rest-queue.py` copies the file's content into a clone it makes). Each reader SHALL pass its own way of running git, and SHALL keep its own answer to a refusal: the gate exits 4, `project-test.py` exits 6, `verify-round.py rules` exits 2 when the refused file holds `verify_forbidden` and passes over one that does not, `close-stage.py` takes no workflow off and says why, `idd-clone.py` copies nothing, `rest-queue.py` hands out no issue. The gate SHALL load the module by its file name beside the script, and SHALL exit 4 without running anything when it cannot.

The check refuses in these cases, a closed list of eleven; a reader adds no condition of its own to this question:

| code | what was found |
| --- | --- |
| `missing` | `.claude`, `.claude/.idd` or the file is not there |
| `unreadable` | one of the three cannot be examined |
| `symlink` | one of the three is a symbolic link |
| `other-user` | one of the three belongs to another user |
| `writable` | one of the three is writable by group or others |
| `not-directory` | `.claude` or `.claude/.idd` is not a directory |
| `not-regular` | the file is not a regular file |
| `nested-git` | `.claude` or `.claude/.idd` holds a `.git` entry |
| `git-failed` | git could not list what is tracked |
| `tracked` | the file is tracked by git, under any letter case of its name |
| `submodule` | `.claude` or `.claude/.idd` is a gitlink |

The tracked check SHALL be asked from the root. Which root is asked stays with the reader. The gate's two further rules are its own and are not part of this check: which root a kind of working copy reads (requirement "The command comes only from untracked local configuration"), and the refusal of a clone whose own git config sets a filter or an include, which guards the gate's checkout.

#### Scenario: A reader is given a check that refuses

- **GIVEN** a copy of the plugin whose `lib/configsource.py` refuses every file, and a repository whose config is acceptable
- **WHEN** each of the readers runs from that copy
- **THEN** the gate exits 4, `project-test.py plan` exits 6, `verify-round.py rules` exits 2 when the config holds `verify_forbidden`, `close-stage.py` takes no workflow off, and `idd-clone.py create` copies nothing

##### Example: what each reader does with a refusal

| Reader | The refused file | What it does |
| --- | --- | --- |
| `idd-ci-gate.sh status` | with `ci.command` | exit 4 |
| `project-test.py plan` | with `project_tests.test_command` | exit 6 |
| `verify-round.py rules` | with `verify_forbidden` | exit 2, no rules file |
| `verify-round.py rules` | without it | passes over it and names it |
| `close-stage.py run` | with `not_publishing` | every workflow counts, and the reason of a stop says why the list was not read |
| `idd-clone.py create` | any | makes the clone and copies nothing |

##### Example: what the shared check answers

| `.claude/.idd/local.json` at the root | Answer |
| ------------------------------------- | ------ |
| the user's own file, untracked, mode 644 | `ok` |
| no `.claude`; no `.claude/.idd`; no file | `missing` |
| `.claude`, `.claude/.idd` or the file is a symbolic link | `symlink` |
| the owner is another user | `other-user` |
| the file has mode 664 or 602; `.claude/.idd` has 775; `.claude` has 757 | `writable` |
| `.claude` is a file | `not-directory` |
| a directory or a FIFO in the file's place | `not-regular` |
| `.claude/.git` or `.claude/.idd/.git` exists | `nested-git` |
| the file is tracked; `.claude/.idd/LOCAL.JSON` is tracked | `tracked` |
| `.claude/.idd` is a gitlink | `submodule` |
| the root is in no git repository | `git-failed` |
