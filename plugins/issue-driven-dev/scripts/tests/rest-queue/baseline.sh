#!/usr/bin/env bash
# baseline.sh — only for the pull request of #593, removed in its last commit: the checks of one run, one per
# line with its mark, sorted. Two runs ran the same checks with the same results when their lists are equal.
#   bash test.sh > run.log 2>&1; bash baseline.sh run.log > list.txt
LC_ALL=C grep -E '^  (✓|✗) ' "${1:?the log of a run}" | LC_ALL=C sort
