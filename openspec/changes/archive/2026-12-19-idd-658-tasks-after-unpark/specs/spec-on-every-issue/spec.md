## ADDED Requirements

### Requirement: The tasks of a change are read after it is unparked

A wrapper that needs the tasks of a change after `spectra-propose` (to rewrite the list of its own Implementation Plan comment, or to post `## Spec tasks`) SHALL read them with `spec-change.py tasks --cwd <dir> --change <name>`. The helper SHALL ask Spectra for the parked list at the top of the repository, SHALL run `spectra unpark <name>` first when the list names the change, and SHALL then read `tasks.md` of the change in the spec directory of the working tree: every checkbox item, in file order, without its checkbox.

The helper SHALL answer `stop` with exit code 1, and print no tasks, when the parked list cannot be read or is not an object with a `parked` array of named changes, when the unpark fails, when `tasks.md` is absent or is not a regular file, or when it holds no checkbox item. On any answer other than `ok` the wrapper SHALL stop and report, and SHALL NOT rewrite the plan comment or post a task list.

#### Scenario: the change was parked by the propose

- **WHEN** `spectra-propose` has parked `idd-7-x` and `idd-implement` Step 2 reads its tasks
- **THEN** the change is unparked before `tasks.md` is read
- **AND** the plan comment is rewritten with the tasks of `tasks.md`

#### Scenario: the tasks cannot be read

- **WHEN** the change is neither in the working tree nor in the parked list
- **THEN** the helper prints `"status": "stop"` and exits 1
- **AND** the plan comment is left as it is

##### Example: the tasks of a change are read after it is unparked

| the change | parked list | answer | exit | Spectra calls |
| --- | --- | --- | --- | --- |
| in the working tree, three checkbox items | does not name it | `ok`, `unparked` false, the three tasks in file order | 0 | `list --parked --json` |
| not in the working tree | names it | `ok`, `unparked` true, its tasks | 0 | `list --parked --json`, then `unpark` |
| not in the working tree | names it; the unpark fails | `stop` | 1 | both |
| not in the working tree | does not name it | `stop` | 1 | `list --parked --json` |
| `tasks.md` without a checkbox item | does not name it | `stop`, the reason says there is no task | 1 | `list --parked --json` |
| `tasks.md` is a symbolic link | does not name it | `stop` | 1 | `list --parked --json` |
| in the working tree | the command fails, or prints `{"parked": {}}` | `stop` | 1 | `list --parked --json` |
