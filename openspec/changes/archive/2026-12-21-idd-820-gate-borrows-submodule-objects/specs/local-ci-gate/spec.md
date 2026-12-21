## ADDED Requirements

### Requirement: The submodule step borrows objects the clone already holds

A linked worktree keeps its submodule repositories apart from the clone's. Before `git submodule update --init --recursive`, the gate SHALL look at each submodule that the `.gitmodules` at the top of the checkout names and that the checked commit records as a gitlink. When the clone holds a repository for it at `<git common directory of the clone>/modules/<name>` (a directory that has an `objects` directory), the gate SHALL run `git submodule init` once and then `git submodule update --reference <that directory> -- <path>` for it, so that objects already on disk are not fetched. The update is run without `--init`, so a submodule that git leaves out (not active, update mode `none`) is left out here too. A name with an empty, `.` or `..` component, or one that resolves outside that `modules` directory, SHALL NOT be borrowed.

The gate SHALL give a borrowed checkout up, by removing that submodule's repository and directory from the temporary worktree, in two cases and no other: the command did not exit 0 within the time left, or the recorded commit is not reachable from the remote-tracking branches and tags the new clone got from the URL (with the clone's objects at hand git would check out a commit the URL never offered, which without them fails). The plain step then runs for every submodule as before, so a submodule given up, one the clone does not hold, and every submodule of a submodule are cloned from their URLs. Borrowing SHALL NOT change the exit code, the result or the content the command sees. The whole submodule step, borrowing included, SHALL share one time limit of `ci.timeout_seconds`.

#### Scenario: The clone has the submodule initialized

- **GIVEN** a clone that has the submodule at `deps/lib` checked out, and a commit that records it
- **WHEN** the gate runs on that commit
- **THEN** the submodule's repository in the temporary worktree names the clone's copy as an alternate, and `deps/lib` holds the content the commit records

##### Example: where the objects of a submodule come from

| Clone | The submodule in the gate's checkout | Exit |
| ----- | ------------------------------------ | ---- |
| has `deps/lib` initialized | borrows the clone's objects (an alternate is set) | 0 |
| never initialized `deps/lib` | cloned from the URL, no alternate | 0 |
| its copy of `deps/lib` has no objects | the content is the commit's | 0 |
| its copy of `deps/lib` lacks one file's object | the content is the commit's | 0 |
| records a submodule commit that the URL offers on no branch or tag but hands out by id | given up and cloned as before, no alternate | 0 |
| records a submodule commit that only the clone has | the step fails, as without a reference | 4 |
| has `deps/lib` initialized and not `deps/two` | `deps/lib` borrows, `deps/two` is cloned from the URL | 0 |
