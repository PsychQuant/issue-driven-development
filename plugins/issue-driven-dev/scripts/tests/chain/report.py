"""report.py <comments.json> <issue> <base> <head> [Class:Severity:Finding ...] — add a verify report of `me` as GitHub renders it."""
import html, json, os, sys, time
path, n, base, head, rows = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], [r.split(":", 2) for r in sys.argv[5:]]
count = lambda c: sum(r[0] == c for r in rows)
high = any(c == "Blocking" or (c == "In-scope fix" and s not in ("LOW", "INFO", "P3")) for c, s, _ in rows)
line = f"{'FAIL' if high else 'PASS'}</strong> — {count('Blocking')} blocking, {count('In-scope fix')} in-scope fix, {count('Follow-up')} follow-up"
body_html = (f"<h2>Verify: #{n} — round 1</h2><p>6 / 6 reviewers completed</p><p>Round check: cross-model completed; severity 0 / 0 covered</p>"
             f"<h3>Aggregate</h3><p><strong>{line}</p><p><strong>Reviewed</strong>: <code>{base}..{head}</code></p><p>1 / 1 requirements addressed</p>"
             "<table><thead><tr><th>#</th><th>Severity</th><th>Finding</th><th>Source</th><th>Action</th></tr></thead><tbody>"
             + "".join(f"<tr><td>{i}</td><td>{s}</td><td>{html.escape(f)}</td><td>codex</td><td>{c}</td></tr>" for i, (c, s, f) in enumerate(rows, 1))
             + "</tbody></table>")
fx = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "close-stage", "fixtures")
comments = json.load(open(path)) if os.path.exists(path) else [
    {"id": int(n) * 100, "html_url": "u1", "user": {"login": "me"}, "author_association": "OWNER", "created_at": "2026-01-01T00:00:00Z",
     "updated_at": "2026-01-01T00:00:00Z", "body": open(f"{fx}/diag-simple.md").read(), "body_html": open(f"{fx}/diag-simple.html").read()}]
t = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 86400))   # as in the close-stage suite: after any init
k = int(n) * 100 + len(comments)
comments.append({"id": k, "node_id": f"IC_{k}", "html_url": f"https://example.test/{n}/c{k}", "user": {"login": "me", "type": "User"},
                 "author_association": "OWNER", "created_at": t, "updated_at": t, "body": f"## Verify: #{n} — round 1\n", "body_html": body_html})
json.dump(comments, open(path, "w"))
