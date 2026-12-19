## ADDED Requirements

### Requirement: An issue that needs no spec goes on without Spectra

When the preflight answers `init-openspec` or `install-spectra`, the wrapper SHALL answer the question of the contract's step 2 (does the issue change the behaviour of any skill, script, hook or rule) before it acts on the status. When the issue is one of the four closed cases, the wrapper SHALL declare `**Spec**: no behaviour change` and go on, and SHALL NOT create a spec directory, install anything or ask about it. Only these two statuses are handled this way; `linked-worktree` and `error` stop whatever the issue is. The declaration is reviewed by `idd-verify` as any other: a behaviour change under it is a HIGH finding. The Spectra tier always writes a spec, so `idd-all` Phase 3b acts on the status at once.

#### Scenario: a manuscript repository without a spec directory

- **GIVEN** a repository that holds only documents and has no spec directory
- **WHEN** `idd-implement` runs on an issue that corrects a sentence
- **THEN** it declares `**Spec**: no behaviour change` and finishes, and no spec directory is created

##### Example: what a missing spec directory or command holds

| `status` | the issue is one of the four cases | the wrapper |
| --- | --- | --- |
| `init-openspec` | yes | goes on and declares `no behaviour change` |
| `install-spectra` | yes | goes on and declares `no behaviour change`; nothing is installed or asked |
| `init-openspec` | no | acts on the status |
| `install-spectra` | no | acts on the status |
| `linked-worktree` | either | stops |

## MODIFIED Requirements

### Requirement: A repository without Spectra stops and a third-party clone proceeds

Before a wrapper creates any artifact or commit for an implementation, it SHALL run `scripts/spec-change.py preflight --cwd <dir> --can-write <yes|no>`, which prints one JSON line with `status`. Spectra's command is `spectra` (the desktop app) or `spxa` (the npm package `@kaochenlong/spxa`); the preflight SHALL count either one on PATH as Spectra, except as requirement "A missing Spectra command names its cause" states for an installed desktop app. `third-party` (the session account cannot write to the repository): the wrapper SHALL NOT create `openspec/`, SHALL NOT install anything, SHALL implement the issue as it was implemented before this capability, and SHALL declare `**Spec**: third-party clone`. `declined` (requirement "The owner of a repository can decline specs once"): the wrapper SHALL proceed as for `third-party`, with that requirement's declaration. `linked-worktree` (the working tree is a git linked worktree, where Spectra writes into the main working tree): the wrapper SHALL stop before it creates anything, and SHALL print the reason. `install-spectra` (neither command on PATH) and `init-openspec` (no `openspec/` directory): the wrapper SHALL first decide whether the issue needs a spec, as requirement "An issue that needs no spec goes on without Spectra" states; when it does, the wrapper SHALL stop before it creates anything, and SHALL print the reason and how to install Spectra or the `init` command of the command found; `install-spectra` then stops unless the install step of requirement "An attended run installs spxa after the person agrees once" installs `spxa` and the preflight run again prints `ready`. `error` (the directory is not a git repository, `.spectra.yaml` cannot be read, or it names a spec directory that is absolute, empty, starts with `-` or leaves the repository): the wrapper SHALL stop and report it. The wrapper SHALL also stop when the command prints nothing, prints something that is not one JSON line, prints a status not named here, or prints a status with an exit code that does not belong to it. `ready`: the wrapper proceeds. The command SHALL exit 0 for `ready`, `third-party` and `declined`, 1 for the three stops and 2 for `error`. The wrapper SHALL pass `--can-write yes` only when the account's permission on the repository reads as write, maintain or admin, and `--can-write no` only when it reads as read, triage or none; when the permission cannot be read, the wrapper SHALL stop before it runs the preflight.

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
| `yes` | no | `spxa` only | no | `init-openspec`, the message names `spxa init` | 1 |
| `yes` | `--cwd` is not a git repository | any | any | `error` | 2 |
| `yes` | no | `spectra` | yes, but `.spectra.yaml` cannot be read | `error` | 2 |
| a value other than `yes` or `no` | any | any | any | usage error | 64 |
