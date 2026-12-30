## MODIFIED Requirements

### Requirement: The directory of an issue holds its submodules

`next` SHALL check out the submodules of the clone it makes for an issue, at any depth, without a password prompt and without running a hook, before the clone is moved to its place. If git reports the observed HTTP/2 curl 92 RPC failure or fetch-pack unexpected disconnect, `next` SHALL retry the same recursive update once in the same pinned temporary clone, under the same no-prompt and no-hook constraints. It SHALL NOT retry an unrecognized error. Only successful recursive checkout allows the directory to be moved to its place. When git cannot do it, including a failed retry, `next` SHALL exit `3` with a reason that names the submodules and gives git's final words, as it does when the clone itself fails, and SHALL hand out nothing.

#### Scenario: a repository with a submodule

- **WHEN** `next` hands out an issue of a repository whose default branch has a submodule
- **THEN** the submodule has its content in the directory of the issue

##### Example: the directory of an issue holds its submodules

| the submodule of the default branch | `next` | the directory |
| --- | --- | --- |
| cannot be fetched, with an unrecognized failure | exits 3, prints nothing on stdout, does not retry | not made |
| transient transport failure, then success | retries once, exits 0 and names the issue | holds the content of the submodule, and `git status` is empty |
| transient transport failure twice | retries once, exits 3, prints nothing on stdout and preserves final diagnostic | not made |
| can be fetched | exits 0 and names the issue | holds the content of the submodule, and `git status` is empty |
