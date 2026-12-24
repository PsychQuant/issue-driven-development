## ADDED Requirements

### Requirement: An archive undone before the push can be done again

`spectra archive` leaves a snapshot under `.spectra/snapshots/<date>-<change>`, which git ignores, so a `git reset` that undoes the archive commit leaves it there, and the next archive of the change stops with exit 1 and `Archive recovery snapshot already exists`. `references/spec-wrapper.md` step 5 SHALL name this message and give a block that moves the snapshots of this change, and no others, to a directory of its own under `.spectra/snapshots-set-aside/`, and deletes nothing. The block SHALL move them only when the earlier archive is undone as a whole: the change is under `changes/`, no directory of the archive is `<date>-<change>`, and the `specs/` of the spec directory has no difference from HEAD, untracked files counted whatever `status.showUntrackedFiles` says. When one of these does not hold, no snapshot is found or the move fails, it SHALL print one line that begins with `✗ spec re-archive:` and says which, in bash and in zsh, and the run stops. After the move the delta check and the archive are run once more; when the archive stops again, the run stops. An archive commit that was pushed SHALL NOT be undone: another change follows, as after a verify round.

#### Scenario: the earlier archive was undone with git reset

- **GIVEN** an archive commit that was not pushed and was undone with `git reset --hard`, and a snapshot of the change that is still there
- **WHEN** `spectra archive` stops because of the snapshot and the block runs
- **THEN** the snapshot is moved aside, and the archive can be run again

##### Example: when the snapshot is moved aside

| state of the working tree | snapshot of the change | the line begins with |
| --- | --- | --- |
| the change under `changes/`, not in the archive, main specs as in HEAD | moved, whole | `→ spec re-archive: moved the snapshot to` |
| the same, and the delta was changed since | moved, whole | `→ spec re-archive: moved the snapshot to` |
| a main spec changed, or a new one, not committed | stays | `✗ spec re-archive: openspec/specs differs from HEAD` |
| the change is also in the archive | stays | `✗ spec re-archive: idd-1-x is still under openspec/changes/archive` |
| the change is not under `changes/` | stays | `✗ spec re-archive: openspec/changes/idd-1-x is not in the working tree` |
| no snapshot of this change | none | `✗ spec re-archive: no snapshot of idd-1-x` |
| the directory for it cannot be made | stays | `✗ spec re-archive: the snapshot could not be moved` |

In every row the snapshots of changes whose names only begin or end alike stay where they are.
