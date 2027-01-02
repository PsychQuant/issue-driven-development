# Chain Flow Contract

> How `/idd-all` solves more than one issue on one branch and in one pull request (#457). The rules are in
> `openspec/specs/idd-all-chain/spec.md`, the code in `scripts/chain-queue.py`, `scripts/lib/chainstate.py` and
> `scripts/close-stage.py`. The skill only calls them (`skills/idd-all/SKILL.md` Step 0.4, Step 0.7, Phase 4.2, Phase 5, Phase 5c).

A chain is the default. There is no skill and no flag for it: `/idd-all #N` solves #N, and then the issues that this run filed while it solved #N. A run that files nothing behaves as before.

## What joins, and what does not

| Issue | In the chain |
|---|---|
| filed during the run as `sister-bug`, `follow-up-finding`, `tangential` or `sister-concern` (closed list, `references/spawn-manifest.md`) | yes, whether or not it touches the same file |
| filed during the run as `upstream-tracking` | no: the work is not in this repository's hands |
| an open child of the epic the run was started on, in the order of the epic's body; the children of a child that is an epic too | yes |
| an issue whose author, last editor or a commenter cannot write to the repository | no |
| what an epic lists that was written or last edited by an account that cannot write to the repository | no |
| a child that another open pull request or branch works on, a north-star roadmap, an issue that is closed when its turn comes | no |
| an issue past a limit | no |

**Whose text is taken.** No person looks at an issue between "it was filed" and "it is merged", and an epic decides which issues those are. So both are read only when people who can write to the repository wrote them (`scripts/lib/intent.py` `outsider`). An epic, the root and a nested one alike: its author and the last editor of its body. An issue: these two and everybody who commented; bots are exempt among the commenters. An account GitHub does not name, and an answer that cannot be read, count as "cannot write". This is asked when the issue's turn comes, and the close stage asks again right before the merge, for every issue and every epic. Children in HTML comments and code blocks are not children.

An issue that does not join stays filed. The Phase 6 report lists each with the reason.

**Limits.** At most 10 issues in one run, the first one included (an epic itself is not counted), and at most 3 levels of derived issues (issue → derived → derived → derived). They are hard limits against a run that does not end: no flag and no configuration raises them.

**Order.** The issue of the run first. Then the newest derived issue first, with everything it files before the next one. The children of an epic in the order of its body.

## When it is off

The first that holds; `chain-queue.py start` prints it in the line `→ Chain: off — …`.

| Off for | Why |
|---|---|
| a run with `--in-chain` | it is one issue of a chain itself; what it files joins the chain of the root |
| rest mode | one issue is in flight, and its folder, branch, push and merge are bound to that number. The list is read again before each issue, so a derived issue gets its own run and its own pull request |
| a Claude Code cloud session | `--in-chain` commits are not pushed on their own there, and such a session never merges (#416) |
| `--no-chain` | asked for, this run only |
| `"chain": false` in the config | asked for, every run (`references/config-protocol.md`). A value that is neither `true` nor `false`, or a config that cannot be read, is off too |
| a run on the direct-commit path | there is no pull request that the issues could share |
| a run that starts while the chain of another issue has not ended in the same clone | a clone holds one spawn manifest, and the sub-skills of that chain write to it. Use a worktree, or wait. A chain that nobody touched for 24 hours, or whose run is gone, does not count |

With the chain off an epic is not run: its own text says that its children are solved, not the epic.

`/idd-all #a #b` stays one run for each issue, one after the other. Each has its own chain and its own pull request.

## The loop

```
Step 0.7   close-stage.py init, then chain-queue.py start      state file + spawn manifest
Phase 1-4  the issue of the run, as always                     (an epic: nothing)
Phase 4.2  do
             chain-queue.py next      → {"do":"run","issue":M,"args":…} | {"do":"done","why":…}
             /idd-all #M --in-chain   diagnose, implement, verify, on the same branch; no push, no PR, no question
             chain-queue.py record    → verified | open | meeting | failed
           until done
Phase 4.5  the local CI gate, once, on the last commit
Phase 5    one push, one pull request, `Refs #a #b …`
Phase 5c   close-stage.py run: every issue passes → merge, then /idd-close for each issue
```

`next`, `record` and `report` take `--run-id`, the id that `close-stage.py init` printed, and refuse the chain of another run.

The queue is decided by the script and kept in `.claude/.idd/state/idd-all-chain-<N>.json`. After a compaction `next` gives the same issue again (`"again": true`) until its outcome is recorded.

The default branch is not merged in during the chain. Each issue is verified on its own commits: `--since` is the commit at which its run began. Together the ranges meet and cover the branch.

## Outcomes

`record` asks `scripts/chain-outcome.sh`, which reads the verify gate and not only the Phase field of the issue (its author can write that).

| Outcome | The next issues | The merge |
|---|---|---|
| `verified` | run | allowed when every other issue is `verified` too |
| `open`: 0 Blocking, In-scope fixes left | run | not done |
| `meeting`: no code to verify | run | not done; the issue is not in `Refs` |
| `failed` | not run | not done; the commits of every issue stay |

The root that did not pass its own verify starts no chain. A failed issue whose report may hold an open security vulnerability keeps the whole branch in the clone: nothing is pushed (`scripts/keep-commits.sh`).

The answer about that is written first. `record` marks the branch as withheld (`branch.<B>.iddwithheld`, `#M (no answer)`) before it does anything that can stop, for every `--security-left` but `no`, and takes the mark away when `chain-outcome.sh` has answered. While the outcome of an issue is not recorded, or the state of the chain cannot be read, `keep-commits.sh --check` refuses too, so Phase 5 pushes nothing.

An issue that ends `failed` ends the queue for everything that waits, also for children of an epic that have nothing to do with it. The next run takes them up.

## Merge and close

`close-stage.py run` merges a pull request with several issues only when the chain is finished and **every** issue in it passes the checks that a pull request with one issue passes: the gate on its own range, intent, type, no person in between, commits that name it. CI counts once, for the last commit. Otherwise the pull request stays open at verified, and the reason names the issue. No part of it is merged.

An issue that added no commit is checked like the others, but is not in `Refs` and is not closed. "No person in between" counts from when the issue was filed, for a derived one, and from the start of the run, for the children of an epic: not from the start of its own run, because the chain had decided by then that it joins. A chain that did not end is never "a run without a chain", also when `next` was never asked.

After the merge `/idd-close` runs for each issue, in order; one that does not close does not hold up the next. An epic is not closed: a person closes it when its children are closed.

Limits to know:

- When another pull request reaches the default branch during the chain, the close stage stops at `the branch is behind`. It does not merge the default branch in, because nobody would have reviewed that commit for any of the issues. Run `/idd-all #N` again (see below); for an epic a person goes on.
- A decision to merge one report (`--accept-report`) is for one issue and is refused for a chain.
- A stop mode (#595) decides how deep each issue is fixed. An issue beside the root whose loop it ends with an In-scope fix left is `open`, not `verified`, so the chain is not merged; for a run of one issue the same answer merges.

## A second run of the root

A chain that was not merged leaves commits of several issues on one branch. `close-stage.py reset` keeps its state, and `chain-queue.py start` of the next `/idd-all #N` decides by what the branch holds:

| The branch of this run | What `start` does |
|---|---|
| holds every commit of the earlier chain as it was | takes the issues up |
| holds none of them and names none of them, or all of them are on the default branch | begins with nothing of them, and says so. The records that withheld the branch for them go only when the branch has no commit beyond the default branch: squashed or rebased content is still there |
| holds a part of them, was rewritten (a rebase, an amend), or has another name; #N became an epic or is none any more; the state cannot be read | stops (exit 3) and says what to do by hand. It deletes nothing |

What taking up means:

- The pull request still names every issue (`Refs`), and the merge still asks every issue.
- The new verify of #N is about the whole branch, from the merge base to the head, so it reviews a merge of the default branch and the commits of the other issues too. That is the way out when `the branch is behind` stopped the first run. An epic has no verify of its own, so there it is no way out: a person brings the branch up to date, looks at it and merges.
- A `verified` issue is not run again. Its own report and its run record count as before. It is `open` instead and runs again when its text was changed since (what `idd-update` writes into Current Status does not count), when it was closed or opened again, when the record of its run is gone, and, for an epic, when its verify is older than 24 hours.
- A `failed` or `open` issue runs again after #N passed, and its verify begins where its first run began. What waited runs after it, also what #N filed before its own verify failed. People's comments on an issue that waited count from the new run on, which reads them. One that somebody began a branch or a pull request for meanwhile is left out.
- The list of every epic is read anew, of a nested or a derived one too. An issue that is solved on the branch and is no open child any more, or whose epic is off the list, ends the chain: a person decides about its commits. What somebody else wrote on the epic during the first run still stops the merge; no later run forgets it.
- An issue whose run died is `failed` with the note `its run did not end`, its branch is withheld until somebody answers for it, and it runs again.
- With the chain off in the second run (`--no-chain`) nothing more is run. The issues stay in `Refs`, and one that did not pass still stops the merge.
- A commit that #N's second run makes names #N, as in any run.

## Related

- `references/spawn-manifest.md` — how a skill tells the chain that it filed an issue
- `references/batch-and-cluster.md` — issues chosen by a person for one pull request
- `docs/design-patterns/default-dilemma.md` — why this was a separate skill first, and why it is the default now
