"""tracker.py — what makes an issue a tracker (#357, #179).

A tracker lists the issues that carry the work: the Epic that `idd-issue --bundle-mode` makes, a north-star roadmap.
It has no single deliverable, so it is never diagnosed, implemented or verified; it is closed after its children are.

The rule is a closed list of two signals, and nothing else makes an issue a tracker:

  1. a tracker label: `north-star` or `epic`, letter case aside;
  2. the first Phase line of the body as GitHub renders it, outside code blocks, says `tracking`.

The second signal exists because the label is not always there: the bundle handler attaches `epic` only in a
repository that has that label (#356). Read by scripts/tracker-check.py and scripts/rest-queue.py.
"""

import re

import rendered

TRACKER_LABELS = frozenset({"north-star", "epic"})
TRACKING = "tracking"
PHASE_RE = re.compile(r"^Phase\s*[:：]\s*(\S+)")


def phase_of(root):
    """The value of the first Phase line GitHub shows outside code blocks, lower case, or ''."""
    for _, run, _ in rendered.lines(root):
        found = PHASE_RE.match(rendered.line_text(run))
        if found:
            return found.group(1).lower()
    return ""


def label_signal(label_names):
    """The tracker label among `label_names`, lower case, or ''."""
    for name in label_names:
        if (name or "").lower() in TRACKER_LABELS:
            return name.lower()
    return ""


def signal(label_names, phase):
    """Why the issue is a tracker — 'label <name>' or 'Phase: tracking' — or '' when it is not one."""
    label = label_signal(label_names)
    if label:
        return "label " + label
    return "Phase: tracking" if phase == TRACKING else ""
