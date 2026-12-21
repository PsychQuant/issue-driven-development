## ADDED Requirements

### Requirement: Every submodule of the checked commit is checked out before the command runs

`git submodule update` exits 0 and leaves a submodule out when its update mode is `none` or when it is not active. After the submodule step, and also when the commit has no `.gitmodules`, the gate SHALL confirm for every gitlink the checked commit records, and for every gitlink of each submodule it finds checked out, at any depth, that the directory holds a `.git` entry of its own and that its `HEAD` is the commit recorded for it. When one is not, the gate SHALL exit 4 with `RESULT=error` without running the command, and SHALL NOT report `fail`. The message SHALL name each such submodule by its path from the root of the checkout, with a reason. The reasons are a closed list of six, and no other is inferred: `update=none` (the update mode in the git config, else in `.gitmodules`); `not active` (`submodule.<name>.active` is false, or it is unset and either `submodule.active` is set or the submodule has no URL in the git config); `it has no entry in .gitmodules`; that it is at another commit than the one recorded; that git could not list what the commit records; and `git submodule update left it out` when none of the others can be read.

A repository says that a submodule is left out on purpose with `ci.optional_submodules` in `.claude/.idd/local.json`: a list of paths from the root of the checked commit (`deps/big`, and `deps/outer/in` for a submodule of the submodule at `deps/outer`). A gitlink whose path equals an entry, compared as written, SHALL NOT count as missing, and nothing below it is looked at. No pattern is expanded and no path is matched by prefix. The list does not change what git checks out. A value that is not a list of non-empty strings SHALL exit 4, in `run` and in `status`, whatever the mode.

#### Scenario: The commit turns a submodule off and the build needs it

- **GIVEN** a commit whose `.gitmodules` sets `update = none` for the submodule at `deps/none`, and a command that reads a file in it
- **WHEN** the gate runs on that commit
- **THEN** the gate exits 4, the command is not executed, and the message names `deps/none` and `update=none`

#### Scenario: The repository lists the submodule as optional

- **GIVEN** the same commit, and `ci.optional_submodules` holds `deps/none`
- **WHEN** the gate runs with a command that does not need `deps/none`
- **THEN** the gate exits 0

##### Example: submodules that are not checked out

| Commit and clone | `ci.optional_submodules` | Exit | RESULT | Command ran | Message names |
| ---------------- | ------------------------ | ---- | ------ | ----------- | ------------- |
| `.gitmodules` sets `update = none` for `deps/none`; `deps/lib` is ordinary | not set | 4 | error | no | `deps/none`, `update=none`, `optional_submodules`; not `deps/lib` |
| the same | `["deps/none"]` | 0 | pass | yes | |
| the same | `["deps", "deps/non", "deps/none/"]` | 4 | error | no | |
| the clone's git config sets `submodule.deps/lib.update` to `none` | not set | 4 | error | no | `update=none` |
| the clone's `submodule.active` does not match `deps/lib` | not set | 4 | error | no | `deps/lib`, `not active` |
| the submodule at `deps/outer` turns off its own submodule `in` | not set | 4 | error | no | `deps/outer/in`, `update=none` |
| the same | `["deps/outer/in"]` | 0 | pass | yes | |
| a gitlink at `vendor/x` and no `.gitmodules` | not set | 4 | error | no | `vendor/x`, `.gitmodules` |
| the same | `["vendor/x"]` | 0 | pass | yes | |
| any | `"deps/none"`, `[""]`, `[1]`, `{}`, `true` | 4 | error | no | |
| any | `[]` | 0 | pass | yes | |
