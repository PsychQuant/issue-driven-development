## MODIFIED Requirements

### Requirement: The run makes the spec directory itself

When an issue needs a spec and the preflight answers `init-openspec`, the wrapper (and `idd-all` Phase 3b) SHALL run `spec-change.py init --cwd <dir> --issue <N>` on the branch of the issue, SHALL tell the user which files it committed, and SHALL go on when the preflight run again answers `ready`. It SHALL NOT ask, and SHALL stop only when `init` does not print `ok`.

`idd-plan`, which runs before the issue has a branch, SHALL NOT run it: it writes the plan with a new change name, and `idd-implement` makes the directory on the branch of the issue.

`init` SHALL run `<command> init --tools claude` at the top of the repository, without `--tools claude` when `.claude/skills/` already holds an entry whose name starts with `spectra-`, because Spectra overwrites those files. It SHALL put `.claude/settings.json` back byte for byte as it was before, and remove it when there was none. It SHALL make one commit, whose subject ends in `(#<N>)`, of the files that are new or changed by the command and that git reports: the spec directory, `.spectra.yaml`, `.gitignore`, `CLAUDE.md`, and the `spectra` files under `.claude/skills/` and `.claude/commands/`. Nothing else that was staged SHALL go into that commit. A `CLAUDE.md` or `.gitignore` that had uncommitted changes before SHALL be left out of the commit and, when the command changed it, named in `left`. It SHALL print one JSON line: `status` `ok` with `committed` and `left`, exit 0, or `status` `error` with `reason`, exit 2. With a spec directory present it SHALL NOT run Spectra: when HEAD holds the directory it does nothing and prints `ok`; when no commit holds it and git reports files in it (an earlier `init` whose commit failed), it SHALL commit the files Spectra makes, without any change under `changes/`, and with `CLAUDE.md` or `.gitignore` only when it differs from HEAD by nothing but Spectra's own section (else it is named in `left`). The preflight SHALL answer `init-openspec` for such a directory, not `ready`, and `error` when git ignores it. A repository without any commit, and an empty directory, are not judged this way. It is an `error`, with nothing committed, when no Spectra command is found, when the directory is a git linked worktree, when the command fails, and when git reports no new file under the spec directory. An issue number that is not a decimal number is a usage error, exit 64.

#### Scenario: an unattended run in a repository without a spec directory

- **GIVEN** a repository the account can write to, without a spec directory, and an issue that changes behaviour
- **WHEN** `/idd-all` runs unattended
- **THEN** the branch of the issue gains a commit that holds the spec directory, and the run goes on to propose

##### Example: what init makes and commits

| repository before | result | the commit |
| --- | --- | --- |
| no Spectra file | `ok` | the spec directory, `.spectra.yaml`, `.gitignore`, `CLAUDE.md` and the skill files; no `.claude/settings.json` is left |
| the same, run a second time | `ok`, Spectra is not asked to init | none |
| `.claude/skills/spectra-propose/` with the project's own text | `ok`, the text stays; `init` without `--tools` | no skill file |
| `.claude/settings.json` that is not valid JSON, and a `CLAUDE.md` | `ok`; the settings keep their bytes and `CLAUDE.md` keeps its text | `CLAUDE.md` with Spectra's section |
| `CLAUDE.md` with uncommitted changes, and another file staged | `ok`, `left` names `CLAUDE.md`; the other file is still staged | neither of the two |
| Spectra fails | `error`, exit 2 | none |
| a hook refuses the commit | `error`, exit 2; the preflight then answers `init-openspec` | none |
| the same, run again without the hook, with an open change in the directory | `ok`, Spectra is not run; the preflight then answers `ready` | the files Spectra made, `CLAUDE.md` with its section included, the change not |
| the same, with a line of one's own in `CLAUDE.md` | `ok`, `left` names `CLAUDE.md` | without `CLAUDE.md` |
| `.gitignore` covers the new directory | `error`, exit 2, and the preflight answers `error` afterwards | none |
| a linked worktree | `error`, Spectra is not run | none |

##### Example: who makes the spec directory

| step | under `init-openspec`, for an issue that needs a spec |
| --- | --- |
| `idd-plan` | makes nothing, looks nothing up, names a new change |
| `idd-implement` Step 0.6, `idd-all` Phase 3b | runs `init`, then the preflight again |
