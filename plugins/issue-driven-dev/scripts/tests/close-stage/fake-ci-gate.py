#!/usr/bin/env python3
"""A stand-in for idd-ci-gate.sh used by the close-stage suite.

Exit code from $FAKE_GH_DIR/ci-gate.rc (default 10: remote mode, so a scenario that says nothing about local CI
exercises the remote-check path as before). Prints RESULT=<name> like the real gate and logs the call to
calls.log as ["ci-gate", args...]. If $FAKE_GH_DIR/on-ci-gate.sh exists it is run once before answering.
`status` answers from ci-gate-status.rc (default 0) and ci-gate.hash, and does not run that hook.
With `--mode local` (#888) run and status answer from ci-gate-local.rc and ci-gate-local-status.rc instead (default 3, no
command is configured); the hook is on-ci-gate-local.sh then.
"""
import json, os, sys
d = os.environ["FAKE_GH_DIR"]
local = "-local" if sys.argv[-2:] == ["--mode", "local"] else ""
with open(os.path.join(d, "calls.log"), "a") as fh:
    fh.write(json.dumps(["ci-gate"] + sys.argv[1:]) + "\n")
hook = os.path.join(d, f"on-ci-gate{local}.sh")   # runs once, while "CI runs": lets a scenario change what GitHub says meanwhile
if os.path.exists(hook) and not (local and sys.argv[1:2] == ["status"]):
    import subprocess
    os.rename(hook, hook + ".done")
    subprocess.run(["bash", hook + ".done"], capture_output=True)
if sys.argv[1:2] == ["status"]:   # #659: what the gate would run now — the command's hash from ci-gate.hash, exit from ci-gate-status.rc
    p = os.path.join(d, f"ci-gate{local}-status.rc")
    rc = int(open(p).read().strip()) if os.path.exists(p) else (3 if local else 0)
    h = os.path.join(d, "ci-gate.hash")
    if rc == 0 and os.path.exists(h):
        print(f"COMMAND_SHA256={open(h).read().strip()}")
    print("RESULT=" + {0: "configured", 3: "not-configured", 4: "error", 10: "remote"}.get(rc, "unknown"))
    sys.exit(rc)
p = os.path.join(d, f"ci-gate{local}.rc")
rc = int(open(p).read().strip()) if os.path.exists(p) else (3 if local else 10)
names = {0: "pass", 1: "fail", 2: "timeout", 3: "not-configured", 4: "error", 10: "remote"}
if os.path.exists(os.path.join(d, "ci-gate.stderr")):   # what the gate says on stderr (#884)
    sys.stderr.write(open(os.path.join(d, "ci-gate.stderr")).read())
print(f"RESULT={names.get(rc, 'unknown')}")
sys.exit(rc)
