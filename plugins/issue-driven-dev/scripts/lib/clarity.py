"""clarity.py — what the Status cell of a Clarity Surface row means (#322, #835). One list for the two readers: the
diagnosis gate (scripts/clarity-gate.py) and the close stage (scripts/lib/intent.py)."""

VALUES = ("surfaced", "deferred", "resolved", "dismissed", "passed")   # a closed list
OPEN = ("surfaced", "deferred")


def value_of(cell):
    """Which of the five values the Status cell holds, exactly as spelled, alone or followed by a space and more text
    (`resolved @ <time> (reason: …)`); None for any other cell, an empty one included: it counts as unresolved."""
    for v in VALUES:
        if cell == v or cell.startswith(v + " "):
            return v
    return None
