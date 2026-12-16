#!/usr/bin/env python3
"""Run test.sh's blocks in parallel (#593): each block builds its own throwaway repositories.

A line `# ── block: <name> ──` in test.sh starts a block; the lines before the first one are the
prelude (the helpers every block needs). Each block runs in a bash of its own, with the prelude in
front and its own $WORK, IDD_TEST_JOBS of them at a time (default: the number of cores).

  # ── block: <name> (rows) ──     one table: a loop whose body starts with `this_row || continue`,
                                  followed by `rows_end`. Each row runs in a process of its own.
  # ── block: <name> (serial) ──   runs alone, after every other block has ended (its checks
                                  depend on how long a step takes).

The suite fails when a block ends before its summary, exits with a code other than 0, runs no
check, or when the blocks that ran are not the blocks the file marks: a block that stopped half
way cannot read as a pass with fewer checks. A block gets nothing another block defines, so a
function defined after the first block line, indented or not, is refused before any block runs, and a block in
which bash reports a variable of this file as not set fails (inside $( ) such a read ends only
the $( ), and the checks after it would run on an empty value). How bash words that report is
read from bash itself before any block runs, in the environment the blocks get: in a locale with
translated messages the words differ, and a pattern written here in English would match nothing.

A check over the whole suite cannot see what another block did. The runner names one folder for
the run in IDD_RQ_AUDIT_DIR; a block may leave a file <block>[.row-<n>].log there (lib.sh does:
the log of the watcher of ../spawn-audit), and a block marked (serial) at the end of the file
reads them all. When any process left such a log, a process without one fails the suite.

test.sh starts this runner with PYTHONCOERCECLOCALE=0 and the caller's own value in IDD_RQ_COERCE:
Python then leaves LC_CTYPE as it found it, and the blocks get the locale of whoever ran the suite.

  run_parallel.py [file]     file: the script to run (default: test.sh beside this file)
  IDD_TEST_JOBS=N            blocks at a time
  IDD_RQ_VERBOSE=1           print the output of every block, with the seconds it took, not only of the ones that failed
"""
import concurrent.futures as cf, os, re, shutil, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
PREFIX = "# ── block:"
MARK = re.compile(r"^# ── block: ([a-z0-9][a-z0-9-]*)(?: \((serial|rows)\))? ──$")
ROWS = re.compile(r"^idd-rq-rows: (\d+) of (\d+)$", re.M)
FUNC = re.compile(r"^\s*(?:function\s+([A-Za-z_][A-Za-z0-9_-]*)|([A-Za-z_][A-Za-z0-9_-]*)\s*\(\))")
PROBE = "idd_rq_probe_never_set"
SHELL = ["bash", "-c", 'eval "$(cat)"']   # the script arrives on stdin (an argument has a size limit); the file is $0, as bash file has it


def split(lines):
    """→ prelude, [(name, kind, lines)], problems"""
    prelude, blocks, problems = [], [], []
    for n, line in enumerate(lines, 1):
        if line.startswith(PREFIX):
            m = MARK.match(line)
            if not m:
                problems.append(f"line {n}: not a block line this runner reads: {line}")
                continue
            if m.group(1) in [b[0] for b in blocks]:
                problems.append(f"line {n}: a second block named {m.group(1)}")
            blocks.append((m.group(1), m.group(2) or "", []))
        elif line.startswith("print_summary"):
            continue   # the summary of a serial run; here every block prints its own
        elif blocks:
            m = FUNC.match(line)
            if m:
                problems.append(f"line {n}: the function {m.group(1) or m.group(2)} is defined after the first block line: "
                                "a block gets only what stands before the first block")
            blocks[-1][2].append(line)
        else:
            prelude.append(line)
    if not blocks and not problems:
        problems.append("the file marks no block")
    return prelude, blocks, problems


def block_env(name, row=None, logs=None):
    """The environment of one block: the caller's, with the block's name, its row and the folder of the run's logs"""
    env = dict(os.environ, IDD_RQ_BLOCK=name)
    env.pop("IDD_RQ_ROW", None)
    env.pop("IDD_RQ_AUDIT_DIR", None)
    if "IDD_RQ_COERCE" in env:   # test.sh set PYTHONCOERCECLOCALE=0 for this runner only: the block gets the caller's value back
        env.pop("PYTHONCOERCECLOCALE", None)
        mine = env.pop("IDD_RQ_COERCE")
        if mine:
            env["PYTHONCOERCECLOCALE"] = mine
    if row is not None:
        env["IDD_RQ_ROW"] = str(row)
    if logs:
        env["IDD_RQ_AUDIT_DIR"] = logs
    return env


def unset_pattern(line, path):
    """The line bash printed for the read of PROBE → a pattern for that line with any variable and any line number, or None"""
    if not line.startswith(path) or line.count(PROBE) != 1:
        return None
    before, after = line[len(path):].split(PROBE)
    if not re.search(r"\d", before) or not after.strip():
        return None   # no line number, or nothing after the name: not the report this runner looks for
    return re.compile("^" + re.escape(path) + re.sub(r"\d+", r"\\d+", re.escape(before)) + "(.+)" + re.escape(after) + "$", re.M)


def learn_unset(path):
    """Ask bash, as a block is run, for its report of a variable that is not set → pattern, or None with what it printed"""
    text = subprocess.run(SHELL + [path], input=f'set -u\n: "${PROBE}"\n'.encode("utf-8"), stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, env=block_env("the-probe")).stdout.decode("utf-8", "replace")
    for line in text.splitlines():
        found = unset_pattern(line, path)
        if found:
            return found, text
    return None, text


def run(path, prelude, block, row=None, unset_re=None, logs=None):
    """One block (or one row of it) in a bash of its own → output, exit code, checks passed, checks failed, rows lines, seconds, variables bash found not set"""
    name, _, body = block
    start = time.time()
    src = "\n".join(prelude + body + [f'print_summary "{name}"']) + "\n"
    with tempfile.TemporaryFile() as out:
        rc = subprocess.run(SHELL + [path], input=src.encode("utf-8"), stdout=out,
                            stderr=subprocess.STDOUT, env=block_env(name, row, logs)).returncode
        out.seek(0)
        text = out.read().decode("utf-8", "replace")
    found = list(re.finditer(r"^─── %s ───\nPASS: (\d+)\nFAIL: (\d+)$" % re.escape(name), text, re.M))
    passed, failed = (int(found[-1].group(1)), int(found[-1].group(2))) if found else (None, None)
    rows = ROWS.findall(text)
    unset = unset_re.findall(text) if unset_re else []
    return text, rc, passed, failed, rows, time.time() - start, unset


def problem_of(result, row, of):
    """What is wrong with one process of a block, or None. row: None, 0 (the question how many rows) or the row's number"""
    _, rc, passed, failed, rows, _, unset = result
    if passed is None:
        return "ended before its summary"
    if unset:
        return f"read {unset[0]}, a variable that is not set"
    if rc != 0 and not failed:
        return f"exited {rc} with no failing check"
    if row is None:
        return "ran no check" if passed + failed == 0 else None
    if len(rows) != 1:
        return f"printed {len(rows)} lines of rows (a rows block holds one table, ended by rows_end)"
    ran, total = int(rows[0][0]), int(rows[0][1])
    if row == 0:
        if passed + failed:
            return "runs a check outside its rows"
        return None if ran == 0 and total > 0 else f"answered {ran} of {total} when asked how many rows it has"
    if (ran, total) != (1, of):
        return f"row {row} ran {ran} of {total} rows (expected 1 of {of})"
    return "ran no check" if passed + failed == 0 else None


def main():
    path = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.join(HERE, "test.sh")
    label = os.path.basename(HERE) if len(sys.argv) < 2 else os.path.basename(path)
    with open(path, encoding="utf-8") as fh:
        lines = fh.read().splitlines()
    prelude, blocks, problems = split(lines)
    marked = sum(1 for l in lines if l.startswith(PREFIX))
    try:
        jobs = max(1, int(os.environ.get("IDD_TEST_JOBS") or os.cpu_count() or 4))
    except ValueError:
        problems.append(f"IDD_TEST_JOBS is not a number: {os.environ['IDD_TEST_JOBS']}")
    unset_re = None
    if not problems:
        unset_re, said = learn_unset(path)
        if unset_re is None:
            problems.append("bash's report of a variable that is not set could not be read, so no block could be checked for one; "
                            "bash printed: " + (said.strip() or "nothing"))
    if problems:
        print("\n".join(f"  ✗ {label}: {p}" for p in problems))
        print(f"\n─── {label} (no block was run) ───\nPASS: 0\nFAIL: {len(problems)}")
        return 1
    verbose = bool(os.environ.get("IDD_RQ_VERBOSE"))
    passed = failed = processes = 0
    ran, bad, started = set(), [], []
    logs = tempfile.mkdtemp(prefix="idd-rq-logs.")
    go = lambda b, row=None: run(path, prelude, b, row, unset_re, logs)

    def take(block, row, of, result):
        nonlocal passed, failed, processes
        processes += 1
        started.append(block[0] if row is None else f"{block[0]}.row-{row}")
        what = problem_of(result, row, of)
        if result[2] is not None:
            passed += result[2]; failed += result[3]
        title = block[0] if row is None else f"{block[0]}, row {row}" if row else f"{block[0]}, the number of its rows"
        if what:
            failed += 1
            bad.append(title)
            print(f"  ✗ block {title}: {what}")
        elif row != 0:
            ran.add((block[0], row))
        if what or result[3] or verbose:
            print(f"── block {title} ({result[5]:.0f} s) ──\n{result[0]}")
        sys.stdout.flush()
        return what

    with cf.ThreadPoolExecutor(jobs) as ex:
        tables = [b for b in blocks if b[1] == "rows"]
        tasks = [(b, None, None) for b in blocks if b[1] == ""]
        for b, result in zip(tables, list(ex.map(lambda b: go(b, 0), tables))):
            if not take(b, 0, None, result):
                total = int(result[4][0][1])
                tasks += [(b, r, total) for r in range(1, total + 1)]
        for (b, row, of), result in zip(tasks, ex.map(lambda t: go(t[0], t[1]), tasks)):
            take(b, row, of, result)
    for b in blocks:
        if b[1] == "serial":
            take(b, None, None, go(b))
    left = {f[:-4] for f in os.listdir(logs) if f.endswith(".log")}
    shutil.rmtree(logs, ignore_errors=True)
    without = sorted(set(started) - left) if left else []
    if without:
        failed += 1
        print(f"  ✗ {label}: {len(without)} of {processes} processes left no log in the folder of the run, and the others did: "
              + ", ".join(without[:5]) + (" …" if len(without) > 5 else ""))
    blocks_ran = {name for name, _ in ran}
    if len(blocks_ran) != marked or blocks_ran != {b[0] for b in blocks}:
        failed += 1
        print(f"  ✗ {label}: blocks that ran to their summary: {len(blocks_ran)}, blocks the file marks: {marked}")
    if bad:
        print("reported above: " + "; ".join(bad))
    print(f"\n─── {label} ({marked} blocks in {processes} processes, {jobs} at a time) ───\nPASS: {passed}\nFAIL: {failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
