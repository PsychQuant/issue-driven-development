## MODIFIED Requirements

### Requirement: The target repository of process-attachments.sh is read from the repository it runs in

When `scripts/process-attachments.sh` is called without `--repo`, it SHALL decide the target repository as follows. The working directory is the one given with `--cwd`, else the caller's, and its real path SHALL be used (symbolic links resolved).

Inside a git repository the script SHALL read IDD configuration files only between the working directory and the top of that repository, nearest first. The configuration files are these three and no other: `.claude/.idd/local.json`, `.claude/issue-driven-dev.local.json`, and the front matter of `.claude/issue-driven-dev.local.md`, in that order within one directory. The first `github_repo` found SHALL be the target.

When no configuration file of the repository names `github_repo`, the target SHALL be the repository its `origin` remote names. There are two exceptions and no other SHALL be inferred from similarity. Both apply only when the repository holds no IDD configuration file at all; the script then looks further up for the first `github_repo` and SHALL use it only in one of these two cases: (1) the directory holding that configuration is inside a git repository whose `origin` names the same repository as this one's `origin` (letter case aside); (2) this repository is a git submodule, the configuration lies in its superproject, and that configuration sets `"submodules": "off"`, in which case one line on stderr SHALL say so. When such a configuration of the superproject sets `"submodules": "off"` and names no `github_repo`, the target SHALL be the repository the superproject's `origin` names, and when that names none the script SHALL exit 2; the submodule's own `origin` SHALL NOT be used. In every other case (another repository, a directory in no repository, an `origin` that cannot be read on either side, a configuration file above that names no `github_repo`) the configuration above SHALL NOT be used.

An `origin` names a repository only when its URL reads as a host and exactly two path parts, and the host is the one `gh` asks for a bare `OWNER/REPO`: the value of `GH_HOST`, else `github.com`; the alias of an ssh URL is resolved to its HostName first. In a Claude Code cloud session, and only there, an `http` or `https` URL whose host is `127.0.0.1` or `localhost`, the git proxy of the session, SHALL read as the repository of `github.com` that its last two path parts name. A local path, any other URL with more path parts and a URL on another host SHALL NOT name the target. The script SHALL NOT print the URL of a remote; for another host it SHALL print the host.

When nothing names the target, the script SHALL exit 2 with a message that names `--repo owner/repo`, SHALL ask GitHub nothing and SHALL write no manifest.

Outside any git repository the walk SHALL go from the working directory up to `$HOME` or `/`, whichever comes first, and the first `github_repo` SHALL be the target.

#### Scenario: inner clone without any configuration under a configured repository

- **WHEN** a clone whose `origin` is `inner-owner/inner` holds no IDD configuration file and lies in a subdirectory of a repository whose configuration names `outer-owner/outer`
- **THEN** the issue is read from `inner-owner/inner`

#### Scenario: second clone of the same repository under `.claude/worktrees/`

- **WHEN** a clone without a configuration lies under a repository with the same `origin`, whose configuration names `tracker-owner/tracker`
- **THEN** the issue is read from `tracker-owner/tracker`

#### Scenario: the working directory is reached through a symbolic link

- **WHEN** the working directory is a symbolic link into a repository, and the directory that holds the link has a configuration naming another repository
- **THEN** the issue is read from the repository the link leads into

#### Scenario: origin on another host

- **WHEN** no configuration names `github_repo` and `origin` is `https://gitlab.com/o/r.git`
- **THEN** the script exits 2, names the host and `--repo owner/repo`, asks GitHub nothing and writes no manifest

##### Example: where the target comes from

| working directory | IDD configuration in its repository | `origin` of its repository | configuration above the repository | target |
| --- | --- | --- | --- | --- |
| inner clone | `local.json` with only `ci` | `inner-owner/inner` | names `outer-owner/outer` | `inner-owner/inner` |
| inner clone | none | `inner-owner/inner` | in a repository with origin `outer-owner/outer`, names `outer-owner/outer` | `inner-owner/inner` |
| inner clone | legacy `.md` without `github_repo` | `inner-owner/inner` | names `outer-owner/outer` | `inner-owner/inner` |
| inner clone | legacy `.md` with `github_repo: md-owner/md` | `inner-owner/inner` | names `outer-owner/outer` | `md-owner/md` |
| clone under `.claude/worktrees/` | none | `Outer-Owner/Outer` over ssh | in a repository with origin `outer-owner/outer`, names `tracker-owner/tracker` | `tracker-owner/tracker` |
| linked worktree of the outer repository | none | `outer-owner/outer` | the same repository, names `tracker-owner/tracker` | `tracker-owner/tracker` |
| inner clone | none | none | names `outer-owner/outer` | none: exit 2 |
| submodule of the outer repository | none | `lib-owner/lib` | the superproject's, names `outer-owner/outer` | `lib-owner/lib` |
| submodule of the outer repository | none | `lib-owner/lib` | the superproject's, names `outer-owner/outer` and sets `"submodules": "off"` | `outer-owner/outer` |
| submodule of a superproject with origin `super-owner/super` | none | `lib-owner/lib` | the superproject's, sets `"submodules": "off"`, no `github_repo` | `super-owner/super` |
| submodule of a superproject without an origin | none | `lib-owner/lib` | the superproject's, sets `"submodules": "off"`, no `github_repo` | none: exit 2 |
| submodule of the outer repository | none | `lib-owner/lib` | the superproject's, names neither `github_repo` nor `submodules` | `lib-owner/lib` |
| inner clone that is no submodule | none | `inner-owner/inner` | names `outer-owner/outer` and sets `"submodules": "off"` | `inner-owner/inner` |
| repository under a plain directory | none | `proj-owner/proj` | in no repository, names `ws-owner/ws` | `proj-owner/proj` |
| plain directory, in no repository | (not applicable) | (not applicable) | names `ws-owner/ws` | `ws-owner/ws` |
| repository | none | `https://gitlab.com/group/sub/repo.git` | none | none: exit 2 |
| repository | none | `https://gitlab.com/o/r.git` | none | none: exit 2, the message names `gitlab.com` |
| repository, `GH_HOST=ghe.example.test` | none | `https://ghe.example.test/o/r.git` | none | `o/r` |
