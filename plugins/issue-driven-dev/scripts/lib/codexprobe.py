"""codexprobe.py — one short request that tells whether the cross-model seat can run (#629, #634).

Three answers and no other: available; its quota is used up (HTTP 429 together with usage_limit_reached: waiting a few
minutes does not help, and every round until the reset would lack the seat); cannot tell (anything else: a plain 429, a
timeout, a login that failed, no program). "Cannot tell" is usually over in a moment, so the seat is dispatched as usual.
The request holds no text of the repository, is made once, and is ended after SECONDS.
"""
import contextlib
import datetime
import os
import re
import shutil
import signal
import subprocess
import tempfile

from ghread import child_env   # what no process of the helpers gets (#667)

SECONDS = 30        # codex-call's own limit for the request; GRACE more and the process is ended from here
GRACE = 5           # … and at most this long again for the process to be gone
AVAILABLE, QUOTA, UNKNOWN = 0, 10, 11
RESET_MAX = 60 * 86400   # a longer wait is not a number to repeat
# codex-call prints the first 500 characters of the answer: a number the cut went through has nothing after it
RESETS_RE = re.compile(r'"resets_in_seconds"\s*:\s*(0|[1-9][0-9]{0,9})\s*[,}]')


def resets_at(text):
    """The reset time with the machine's offset, or "" when the answer gives none that reads."""
    m = RESETS_RE.search(text)
    if not m or int(m.group(1)) > RESET_MAX:
        return ""
    then = datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(seconds=int(m.group(1)))
    return then.astimezone().strftime("%Y-%m-%d %H:%M%z")


def classify(code, said, answered, left=None):
    """(exit code, line) for one call: how it ended, what it printed on stderr, whether it wrote an answer. `left` is the
    pid of a call that still runs: the line names it, or nobody could tell this from any other timeout (#885)."""
    if code == 0 and answered:
        return AVAILABLE, "cross-model probe: available"
    if code and "HTTP 429" in said and "usage_limit_reached" in said:
        at = resets_at(said)
        return QUOTA, "cross-model probe: the quota is used up; " + (f"it resets at {at}" if at else "the answer gives no reset time")
    status = re.search(r"\bHTTP [0-9]{3}\b", said)
    why = "no answer in time" if code is None else "an empty answer" if code == 0 else f"exit {code}" + (f", {status.group(0)}" if status else "")
    still = f" the call (pid {left}) could not be ended;" if left else ""
    return UNKNOWN, f"cross-model probe: cannot tell ({why});{still} the seat is dispatched as usual"


@contextlib.contextmanager
def scratch():
    """A folder for one call. A call that cannot be ended may still write there: what is left then is no error (#877)."""
    d = tempfile.mkdtemp(prefix="idd-codex-probe-")
    try:
        yield d
    finally:
        shutil.rmtree(d, ignore_errors=True)


def probe(program, model, seconds, about=""):
    """(exit code, line) of one request. `about` is the second value of codexprofile.model_for: the layer the model is from,
    or why there is none (#971). Without a model the call is made all the same, for a codex-call that has one of its own, and
    the line says so first, or a refusal would read as an unknown quota. When the answer is "cannot tell" the line names the
    model: Codex refuses one that it does not know, and that hides a used-up quota. The words go before the answer: what
    reads the reset time takes the end of the line."""
    code, line = ask(program, model, seconds)
    if not model:
        said = f"no model could be resolved ({about or 'none was given'}), asked without one"
    elif code == UNKNOWN:
        said = "asked with the model " + "".join(c if c.isprintable() else "?" for c in model) + (f" ({about})" if about else "")
    else:
        return code, line
    return code, line.replace(": ", f": {said}: ", 1)


def ask(program, model, seconds):
    with scratch() as d:
        out, err = os.path.join(d, "answer"), os.path.join(d, "stderr")
        cmd = [program, "--output", out, "--effort", "low", "--max-time", str(seconds)] + (["--model", model] if model else []) \
            + ["--instructions", "Reply with the two letters OK.", "ping"]
        try:
            with open(err, "wb") as fh:
                ran = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=fh,
                                       env=child_env(), start_new_session=True)
        except OSError:
            return UNKNOWN, "cross-model probe: cannot tell (codex-call did not start); the seat is dispatched as usual"
        left = None
        try:
            code = ran.wait(timeout=seconds + GRACE)
        except subprocess.TimeoutExpired:
            code = None
            # #877: the call can end by itself between the wait and the signal. macOS then refuses the signal (EPERM: the
            # group holds only a zombie). The answer is the same. A call that really cannot be ended is not waited for
            # longer than GRACE.
            with contextlib.suppress(PermissionError, ProcessLookupError):
                os.killpg(ran.pid, signal.SIGKILL)   # its own session, made above
            with contextlib.suppress(subprocess.TimeoutExpired):
                ran.wait(timeout=GRACE)
            left = ran.pid if ran.poll() is None else None
        with open(err, "rb") as fh:
            said = fh.read(65536).decode("utf-8", "replace")
        return classify(code, said, os.path.isfile(out) and os.path.getsize(out) > 0, left)
