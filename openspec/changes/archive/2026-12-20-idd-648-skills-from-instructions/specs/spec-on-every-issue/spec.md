## ADDED Requirements

### Requirement: Spectra's skills are followed from their own text when the session lacks them

Where the contract or `idd-all` Phase 3b calls a Spectra skill (`spectra-discuss`, `spectra-propose`, `spectra-apply`, `spectra-verify`) and the session does not list it, the wrapper SHALL read the text that Spectra's command prints for it, `<command> instructions --skill <name>` with the name without the prefix `spectra-`, and SHALL follow that text with the same arguments. It SHALL NOT stop for a missing skill, and SHALL NOT replace the text with steps of its own. The Implementation Complete comment SHALL say which skills were followed this way and why.

The preflight SHALL run `<command> instructions --skill` for `propose`, `apply` and `verify`, in a repository where it has not answered otherwise before the check for the spec directory. When one of them exits with a code other than 0, prints nothing, or cannot be run, it SHALL answer `install-spectra` with an empty `install` and a message that begins with `update Spectra:` and names the command that printed nothing.

#### Scenario: a clone without the generated skill files

- **GIVEN** a repository whose generated Spectra skill files are not tracked, freshly cloned, and `spectra` on PATH
- **WHEN** an unattended run reaches the propose step
- **THEN** it follows the text of `spectra instructions --skill propose`, and the run goes on

##### Example: the preflight asks Spectra for the text of its skills

| `instructions --skill` | `status` | `install` | Exit |
| --- | --- | --- | --- |
| prints text for `propose`, `apply` and `verify` | `ready` | absent | 0 |
| `Unknown skill` and exit 1 | `install-spectra`, the message begins with `update Spectra:` | empty | 1 |
| exit 0 and no output | `install-spectra`, the same message | empty | 1 |
| prints for `propose` and `apply`, fails for `verify` | `install-spectra`, the same message | empty | 1 |

## MODIFIED Requirements

### Requirement: A repository without Spectra stops and a third-party clone proceeds

Before a wrapper creates any artifact or commit for an implementation, it SHALL run `scripts/spec-change.py preflight --cwd <dir> --can-write <yes|no>`, which prints one JSON line with `status`. Spectra's command is `spectra` (the desktop app) or `spxa` (the npm package `@kaochenlong/spxa`); the preflight SHALL count either one on PATH as Spectra, except as requirement "A missing Spectra command names its cause" states for an installed desktop app. `third-party` (the session account cannot write to the repository): the wrapper SHALL NOT create `openspec/`, SHALL NOT install anything, SHALL implement the issue as it was implemented before this capability, and SHALL declare `**Spec**: third-party clone`. `declined` (requirement "The owner of a repository can decline specs once"): the wrapper SHALL proceed as for `third-party`, with that requirement's declaration. `linked-worktree` (the working tree is a git linked worktree, where Spectra writes into the main working tree): the wrapper SHALL stop before it creates anything, and SHALL print the reason. `install-spectra` (neither command on PATH, or the command found cannot print the text of the skills the wrapper follows, as requirement "Spectra's skills are followed from their own text when the session lacks them" states) and `init-openspec` (no `openspec/` directory): the wrapper SHALL first decide whether the issue needs a spec, as requirement "An issue that needs no spec goes on without Spectra" states; when it does, the wrapper SHALL stop before it creates anything, and SHALL print the reason and how to install Spectra or the `init` command of the command found; `install-spectra` then stops unless the install step of requirement "An attended run installs spxa after the person agrees once" installs `spxa` and the preflight run again prints `ready`. `error` (the directory is not a git repository, `.spectra.yaml` cannot be read, or it names a spec directory that is absolute, empty, starts with `-` or leaves the repository): the wrapper SHALL stop and report it. The wrapper SHALL also stop when the command prints nothing, prints something that is not one JSON line, prints a status not named here, or prints a status with an exit code that does not belong to it. `ready`: the wrapper proceeds. The command SHALL exit 0 for `ready`, `third-party` and `declined`, 1 for the three stops and 2 for `error`. The wrapper SHALL pass `--can-write yes` only when the account's permission on the repository reads as write, maintain or admin, and `--can-write no` only when it reads as read, triage or none; when the permission cannot be read, the wrapper SHALL stop before it runs the preflight.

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
