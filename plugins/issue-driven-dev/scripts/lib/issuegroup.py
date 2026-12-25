"""issuegroup.py — the other issues of a pull request that carries several (/idd-all #a #b --one-pr, #914), as
close-stage.py writes them into the run state and the result. One reading for the close stage, which asks each of them
before a merge, and for the steps of idd-all that hand them on (issue-group.py others)."""

from ghread import Stop


def group_of(rec):
    """The other issues of the pull request that a run state or a result names, as numbers: none when the field is absent.
    Stop when it is there and is not a list of issue numbers, an empty one or null included (init writes neither): an
    issue that is not asked about would be merged unlooked at."""
    if "group" not in rec:
        return []
    group = rec["group"]
    if not isinstance(group, list) or not group or not all(isinstance(m, int) and not isinstance(m, bool) and m > 0 for m in group):
        raise Stop("the other issues of the pull request (group) are not readable in the record of this run")
    return group
