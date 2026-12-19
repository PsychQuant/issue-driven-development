## ADDED Requirements

### Requirement: The run makes the spec directory itself

When an issue needs a spec and the preflight answers `init-openspec`, the wrapper (and `idd-all` Phase 3b) SHALL run `spec-change.py init --cwd <dir> --issue <N>` on the branch of the issue, SHALL tell the user which files it committed, and SHALL go on when the preflight run again answers `ready`. It SHALL NOT ask, and SHALL stop only when `init` does not print `ok`.

`init` SHALL run `<command> init --tools claude` at the top of the repository, without `--tools claude` when `.claude/skills/` already holds an entry whose name starts with `spectra-`, because Spectra overwrites those files. It SHALL put `.claude/settings.json` back byte for byte as it was before, and remove it when there was none. It SHALL make one commit, whose subject ends in `(#<N>)`, of the files that are new or changed by the command and that git reports: the spec directory, `.spectra.yaml`, `.gitignore`, `CLAUDE.md`, and the `spectra` files under `.claude/skills/` and `.claude/commands/`. Nothing else that was staged SHALL go into that commit. A `CLAUDE.md` or `.gitignore` that had uncommitted changes before SHALL be left out of the commit and, when the command changed it, named in `left`. It SHALL print one JSON line: `status` `ok` with `committed` and `left`, exit 0, or `status` `error` with `reason`, exit 2. With a spec directory present it SHALL run nothing and print `ok`. It is an `error`, with nothing committed, when no Spectra command is found, when the directory is a git linked worktree, when the command fails, and when git reports no new file under the spec directory. An issue number that is not a decimal number is a usage error, exit 64.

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
| `.gitignore` covers the new directory | `error`, exit 2 | none |
| a linked worktree | `error`, Spectra is not run | none |

## MODIFIED Requirements

### Requirement: A repository without Spectra stops and a third-party clone proceeds

Before a wrapper creates any artifact or commit for an implementation, it SHALL run `scripts/spec-change.py preflight --cwd <dir> --can-write <yes|no>`, which prints one JSON line with `status`. Spectra's command is `spectra` (the desktop app) or `spxa` (the npm package `@kaochenlong/spxa`); the preflight SHALL count either one on PATH as Spectra, except as requirement "A missing Spectra command names its cause" states for an installed desktop app. `third-party` (the session account cannot write to the repository): the wrapper SHALL NOT create `openspec/`, SHALL NOT install anything, SHALL implement the issue as it was implemented before this capability, and SHALL declare `**Spec**: third-party clone`. `declined` (requirement "The owner of a repository can decline specs once"): the wrapper SHALL proceed as for `third-party`, with that requirement's declaration. `linked-worktree` (the working tree is a git linked worktree, where Spectra writes into the main working tree): the wrapper SHALL stop before it creates anything, and SHALL print the reason. `install-spectra` (neither command on PATH, or the command found cannot print the text of the skills the wrapper follows, as requirement "Spectra's skills are followed from their own text when the session lacks them" states) and `init-openspec` (no `openspec/` directory): the wrapper SHALL first decide whether the issue needs a spec, as requirement "An issue that needs no spec goes on without Spectra" states; when it does, the wrapper SHALL, under `init-openspec`, make the directory itself as requirement "The run makes the spec directory itself" states, and SHALL, under `install-spectra`, stop before it creates anything and print the reason and how to install Spectra; `install-spectra` stops unless the install step of requirement "An attended run installs spxa after the person agrees once" installs `spxa` and the preflight run again prints `ready`. `error` (the directory is not a git repository, `.spectra.yaml` cannot be read, or it names a spec directory that is absolute, empty, starts with `-` or leaves the repository): the wrapper SHALL stop and report it. The wrapper SHALL also stop when the command prints nothing, prints something that is not one JSON line, prints a status not named here, or prints a status with an exit code that does not belong to it. `ready`: the wrapper proceeds. The command SHALL exit 0 for `ready`, `third-party` and `declined`, 1 for `linked-worktree`, `install-spectra` and `init-openspec`, and 2 for `error`. The wrapper SHALL pass `--can-write yes` only when the account's permission on the repository reads as write, maintain or admin, and `--can-write no` only when it reads as read, triage or none; when the permission cannot be read, the wrapper SHALL stop before it runs the preflight.

#### Scenario: The maintainer's own repository has no Spectra

- **GIVEN** a repository the session account can write to and neither `spectra` nor `spxa` on PATH
- **WHEN** `idd-implement` starts on a Simple-tier issue that changes behaviour in an unattended run
- **THEN** preflight prints `install-spectra`, the wrapper stops with the message, and no commit is made

##### Example: preflight by write access and Spectra state

| `--can-write` | Linked worktree | Spectra's command on PATH | `openspec/` exists | `status` | Exit |
| --- | --- | --- | --- | --- | --- |
| `no` | no | `spectra` | yes | `third-party` | 0 |
| `no` | yes | none | no | `third-party` | 0 |
| `yes` | yes | `spectra` | yes | `linked-worktree` | 1 |
| `yes` | no | none | yes | `install-spectra` | 1 |
| `yes` | no | none | no | `install-spectra` | 1 |
| `yes` | no | `spectra` | no | `init-openspec` | 1 |
| `yes` | no | `spectra` | yes | `ready` | 0 |
| `yes` | no | `spxa` only | yes | `ready` | 0 |
| `yes` | no | `spxa` only | no | `init-openspec`, the message names `spec-change.py init` and `spxa init` | 1 |
| `yes` | `--cwd` is not a git repository | any | any | `error` | 2 |
| `yes` | no | `spectra` | yes, but `.spectra.yaml` cannot be read | `error` | 2 |
| a value other than `yes` or `no` | any | any | any | usage error | 64 |
