"""Fixed host claim, canonical existing-work lookup and one-shot admission."""
import json
import hashlib
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import time
import unittest

SCRIPTS = Path(__file__).resolve().parents[2]
ADAPTER = SCRIPTS / "online-execution-native.py"
JOURNAL = SCRIPTS / "online-execution-journal.py"
REPO = "owner/repo"
ROOT = {"repo": REPO, "repo_id": 55, "issue": 42, "issue_id": 1042}
REV = "a" * 40


class NativeExecution(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.gitdir = Path(os.environ["IDD_ONLINE_NATIVE_GIT"])
        cls.origin = cls.gitdir / "owner/repo.git"
        cls.main = cls.gitdir / "main"
        cls.git("commit", "--allow-empty", "-m", "initial")
        cls.git("push", str(cls.origin), "main")
        (cls.main / "wip.txt").write_text("uncommitted main must survive")

    @classmethod
    def git(cls, *args):
        return subprocess.check_output(["git", "-C", str(cls.main), *args],
                                       stderr=subprocess.DEVNULL, text=True).strip()

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)
        self.ledger = self.dir / "ledger"
        self.ledger.mkdir(mode=0o700)
        p = subprocess.run([sys.executable, "-I", str(JOURNAL), "init", "--journal-dir", str(self.ledger)],
                           text=True, capture_output=True, check=True)
        self.identity = json.loads(p.stdout)["journal_id"]
        self.packet = {"schema_version":1,"root":ROOT,"source":"named","scope":"chain","workflow_revision":REV}
        self.issue = {"number":42,"id":1042,"state":"open","created_at":"2026-12-01T00:00:00Z",
                      "repository_url":f"https://api.github.com/repos/{REPO}",
                      "html_url":f"https://github.com/{REPO}/issues/42","body":"fixture"}
        self.responses = {"user":{"id":19}, f"repos/{REPO}":{"id":55,"full_name":REPO,
                          "html_url":f"https://github.com/{REPO}","default_branch":"main"},
                          f"repos/{REPO}/issues/42":self.issue,"open":[],"merged":[]}
        self.stub = self.dir / "gh"
        self.stub.write_text(f"#!{sys.executable}\n" + """import fcntl,json,os,sys,time
from pathlib import Path
d=Path(os.environ['FIXTURE_ROOT'])
args=sys.argv[1:]
if args[0]!='api' or '--method' in args: sys.exit(91)
if config_host := os.environ.get('FIXTURE_REQUIRE_HOST'):
    if args[-2:] != ['--hostname',config_host]: sys.exit(95)
key=args[1]
with (d/'calls').open('a') as f:
    fcntl.flock(f,fcntl.LOCK_EX)
    f.write(key+'\\n')
config=json.loads((d/'responses').read_text())
if '-X' in args:
    if not config.get('intake') or key != 'repos/owner/repo/issues' or args[2:-2] != ['-X','POST','--input','-']:
        sys.exit(91)
    payload=json.load(sys.stdin)
    row=dict(config['repos/owner/repo/issues/42'], title=payload['title'], body=payload['body'], user={'id':19})
    try:
        with (d/'created').open('x') as f: json.dump(row,f)
    except FileExistsError: sys.exit(93)
    if config.get('lost'): sys.exit(1)
    print(json.dumps(row)); sys.exit(0)
if config.get('intake') and ('/issues?' in key or key.endswith('/issues/42')):
    row=json.loads((d/'created').read_text()) if (d/'created').exists() and config.get('visible',True) else None
    if row and ((config.get('late_edit') and (d/'saw-open-list').exists())
                or (config.get('late_edit_after_reserve') and (d/'open-list-reads').exists()
                    and len((d/'open-list-reads').read_text().splitlines())>=2)):
        row['body'] += 'edited after selection'
    print(json.dumps(([row] if row else []) if '/issues?' in key else row))
    sys.exit(0)
if '/pulls?' in key:
    from urllib.parse import parse_qs,urlparse
    q=parse_qs(urlparse(key).query)
    label='open' if q.get('state')==['open'] else 'merged'
    if config.get('fail_'+label): sys.exit(1)
    rows=config[label]
    if label=='open':
        (d/'saw-open-list').touch()
        with (d/'open-list-reads').open('a') as f: f.write('read\\n')
    if label=='open' and config.get('pause_at') == len((d/'open-list-reads').read_text().splitlines()):
        (d/'paused').touch()
        deadline=time.monotonic()+15
        while not (d/'unpause').exists():
            if time.monotonic()>deadline: sys.exit(96)
            time.sleep(.01)
    if config.get('barrier') and label=='open':
        with (d/'arrivals').open('a+') as f:
            fcntl.flock(f,fcntl.LOCK_EX)
            f.seek(0); n=len(f.readlines())
            f.write('arrived\\n'); f.flush()
        if n<2:
            deadline=time.monotonic()+12
            while len((d/'arrivals').read_text().splitlines())<2:
                if time.monotonic()>deadline: sys.exit(94)
                time.sleep(.01)
    if config.get('late_pr') and label=='open':
        with (d/'list-count').open('a+') as f:
            fcntl.flock(f,fcntl.LOCK_EX); f.seek(0); n=len(f.readlines())
            f.write('read\\n'); f.flush()
        if n: rows=config['late_pr']
    if config.get('duplicate_body') and label=='open':
        print(json.dumps(rows).replace('"body": "Refs #42"', '"body": "Refs #42", "body": ""')); sys.exit(0)
    print(json.dumps(rows)); sys.exit(0)
if key not in config: sys.exit(92)
if key.endswith('/issues/42') and config.get('late_close'):
    with (d/'issue-count').open('a+') as f:
        fcntl.flock(f,fcntl.LOCK_EX); f.seek(0); n=len(f.readlines())
        f.write('read\\n'); f.flush()
    if n: print(json.dumps(dict(config[key],state='closed'))); sys.exit(0)
print(json.dumps(config[key]))
""")
        self.stub.chmod(0o700)
        # Test-only Git URL mapping to a disposable bare origin. Disallow real
        # network even if the runtime accidentally misconstructs its origin.
        cfg = self.dir / "git-config"
        cfg.write_text(Path(os.environ["GIT_CONFIG_GLOBAL"]).read_text())
        subprocess.run(["git","config","--file",str(cfg),f"url.{self.origin}.insteadOf",f"https://github.com/{REPO}.git"],check=True)
        self.env = dict(os.environ, IDD_GH_BIN=str(self.stub), FIXTURE_ROOT=str(self.dir),
                        GIT_CONFIG_GLOBAL=str(cfg), GIT_ALLOW_PROTOCOL="file", IDD_CLOSE_STAGE_TEST="1")
        self.env.pop("CLAUDE_CODE_REMOTE",None)
        self.before = self.git("status","--porcelain")

    def start(self, packet=None, authority="fixed-local", writer=19, ledger_id=None):
        nxt=self.dir/"responses.next"
        nxt.write_text(json.dumps(self.responses))
        nxt.replace(self.dir/"responses")
        argv=[sys.executable,"-I",str(ADAPTER),"--authority",authority,"--repo",REPO,
              "--repo-id","55","--writer-id",str(writer),"--journal-dir",str(self.ledger),
              "--journal-id",ledger_id or self.identity]
        p=subprocess.Popen(argv,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,env=self.env)
        p.stdin.write(json.dumps(self.packet if packet is None else packet))
        p.stdin.close(); p.stdin=None
        return p

    def finish(self,p):
        raw,err=p.communicate(timeout=90)
        self.assertTrue(raw,err)
        out=json.loads(raw)
        for key in ("pr_reserved","create_authorized","verified","merge","close"):
            self.assertFalse(out[key],out)
        self.assertEqual(self.git("status","--porcelain"),self.before)
        self.assertEqual(self.git("branch","--show-current"),"main")
        self.assertEqual((self.main/"wip.txt").read_text(),"uncommitted main must survive")
        return p.returncode,out

    def call(self,**kwargs): return self.finish(self.start(**kwargs))

    def count(self):
        with sqlite3.connect(self.ledger/"execution.sqlite3") as db:
            return db.execute("SELECT count(*) FROM runs").fetchone()[0]

    def assert_held(self, result):
        code,out=result
        self.assertEqual(code,3,out)
        self.assertFalse(out["execution_reserved"],out)
        self.assertNotIn("owner_token",out)

    def setup_schedule(self):
        self.intake_ledger=self.dir/"intake"
        self.intake_ledger.mkdir(mode=0o700)
        script=SCRIPTS/"online-intake-journal.py"
        out=subprocess.check_output([sys.executable,"-I",str(script),"init",
                                     "--journal-dir",str(self.intake_ledger)],text=True)
        self.intake_id=json.loads(out)["journal_id"]
        self.responses["intake"]=True
        request="b"*64
        title="New issue"
        body=f"## Problem\nFixture only.\n<!-- idd:online-intake={request} -->\n"
        digest=hashlib.sha256((title+"\0"+body).encode()).hexdigest()
        self.intake_packet={"schema_version":1,"repo":REPO,"request_id":request,
                            "payload_sha256":digest,"title":title,"body":body,
                            "approval":{"status":"approved","repo":REPO,"request_id":request,
                                        "payload_sha256":digest}}
        (self.dir/"claude.json").write_text("{}")
        self.env.update(IDD_CLAUDE_JSON=str(self.dir/"claude.json"),
                        FIXTURE_REQUIRE_HOST="github.com")

    def schedule_start(self,source="intake",*,ledger_id=None,packet=None):
        nxt=self.dir/"responses.next"
        nxt.write_text(json.dumps(self.responses)); nxt.replace(self.dir/"responses")
        args=[sys.executable,"-I",str(SCRIPTS/"online-schedule-native.py"),
              "--authority","fixed-local","--repo",REPO,"--repo-id","55","--writer-id","19",
              "--journal-dir",str(self.ledger),"--journal-id",ledger_id or self.identity,
              "--scope","chain","--workflow-revision",REV,"--source",source]
        if source=="intake":
            args += ["--intake-journal-dir",str(self.intake_ledger),"--intake-journal-id",self.intake_id,
                     "--scrub-attested","warn"]
        data = self.intake_packet if source=="intake" else {"schema_version":1,"issue":42}
        p=subprocess.Popen(args,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,
                           text=True,env=self.env)
        p.stdin.write(json.dumps(data if packet is None else packet)); p.stdin.close(); p.stdin=None
        return p

    def schedule(self,**kwargs): return self.finish(self.schedule_start(**kwargs))

    def test_schedule_intake_and_patrol_one_root(self):
        self.setup_schedule()
        # First actually create and bind the issue, but lose visibility before the
        # execution adapter can make a reservation.
        self.responses.update(lost=True,visible=False)
        self.assert_held(self.schedule())
        self.assertTrue((self.dir/"created").exists())
        self.assertEqual(self.count(),0)
        self.responses.update(visible=True,barrier=True)
        one=self.schedule_start()
        two=self.schedule_start(source="patrol")
        results=[self.finish(one),self.finish(two)]
        self.assertCountEqual([c for c,_ in results],[0,3],results)
        self.assertEqual(self.count(),1)
        self.assertEqual(len([r for r in results if r[1]["execution_reserved"]]),1)
        self.assertTrue(all(r[1].get("root",ROOT)==ROOT for r in results))
        self.assert_held(self.schedule(source="named"))
        self.assert_held(self.schedule())
        self.assertEqual(sum(x=="repos/owner/repo/issues" for x in (self.dir/"calls").read_text().splitlines()),1)

    def test_schedule_invalid_execution_authority_prevents_issue_creation(self):
        self.setup_schedule()
        self.assert_held(self.schedule(ledger_id="e"*64))
        self.assertFalse((self.dir/"created").exists())
        self.assertEqual(self.count(),0)

    def test_schedule_intake_edit_between_readback_and_admission_holds(self):
        self.setup_schedule()
        self.responses["late_edit"]=True
        self.assert_held(self.schedule())
        self.assertTrue((self.dir/"created").exists())
        self.assertEqual(self.count(),0)
        self.assert_held(self.schedule())
        self.assertEqual(self.count(),0)

    def test_schedule_intake_edit_after_reservation_withholds_owner_permanently(self):
        self.setup_schedule()
        self.responses["late_edit_after_reserve"]=True
        self.assert_held(self.schedule())
        self.assertTrue((self.dir/"created").exists())
        self.assertEqual(self.count(),1)
        with sqlite3.connect(self.ledger/"execution.sqlite3") as db:
            self.assertEqual(db.execute("SELECT ready FROM native_nodes").fetchall(),[(0,)])
        self.responses["late_edit_after_reserve"]=False
        self.assert_held(self.schedule())
        self.assert_held(self.schedule(source="patrol"))
        self.assertEqual(self.count(),1)
        self.assertEqual(sum(x=="repos/owner/repo/issues" for x in (self.dir/"calls").read_text().splitlines()),1)

    def test_raw_intake_root_cannot_bypass_canonical_schedule(self):
        self.assert_held(self.call(packet=dict(self.packet,source="intake")))
        self.assertEqual(self.count(),0)
        self.assertFalse((self.dir/"calls").exists())

    def test_schedule_named_reads_actual_identity_and_rejects_forged_packet(self):
        self.setup_schedule()
        self.responses.pop("intake")
        self.assert_held(self.schedule(source="named",packet={"schema_version":1,"issue":42,"issue_id":999}))
        self.assertEqual(self.count(),0)
        code,out=self.schedule(source="named")
        self.assertEqual(code,0,out)
        self.assertEqual(out["root"],ROOT)
        self.assertTrue(out["execution_reserved"])
        self.assertEqual(self.count(),1)
        self.assertFalse((self.dir/"created").exists())

    def declaring(self):
        return {"number":88,"body":"Refs #42","created_at":"2026-12-02T00:00:00Z",
                "html_url":f"https://github.com/{REPO}/pull/88",
                "head":{"ref":"other/work","sha":"b"*40},"base":{"repo":{"id":55,"full_name":REPO}},
                "state":"open","merged_at":None}

    def test_direct_patrol_race_one_start_and_no_restart(self):
        self.responses["barrier"]=True
        one=self.start()
        two=self.start(packet=dict(self.packet,source="patrol",scope="node"))
        rows=[self.finish(one),self.finish(two)]
        self.assertCountEqual([code for code,_ in rows],[0,3])
        self.assertGreaterEqual(len((self.dir/"arrivals").read_text().splitlines()),2)
        winners=[r for code,r in rows if r["execution_reserved"]]
        self.assertEqual(len(winners),1)
        branch=winners[0]["branch"]
        # Only the returned token would permit the separately authorized
        # checkout. The fixture logs the sole dispatch, not a real model.
        for code,result in rows:
            if result["execution_reserved"]:
                workspace=self.dir/"isolated"
                subprocess.run(["git","clone","--quiet","--template=",str(self.origin),str(workspace)],check=True)
                subprocess.run(["git","-C",str(workspace),"checkout","--quiet","-b",result["branch"]],check=True)
                self.assertEqual(subprocess.check_output(["git","-C",str(workspace),"branch","--show-current"],text=True).strip(),branch)
                with (self.dir/"started").open("x") as marker:
                    marker.write(branch)
        self.assert_held(self.call(packet=dict(self.packet,source="named")))
        self.assertEqual(self.count(),1)
        self.assertEqual((self.dir/"started").read_text(),branch)

    def test_existing_declared_pr_and_failed_list_never_claim(self):
        self.responses["open"]=[self.declaring()]
        self.assert_held(self.call())
        self.responses.update(open=[],fail_open=True)
        self.assert_held(self.call())
        self.assertEqual(self.count(),0)
        self.responses["fail_open"]=False
        self.assertTrue(self.call()[1]["execution_reserved"])

    def test_partial_pr_row_cannot_look_clear(self):
        row=self.declaring()
        del row["body"]
        self.responses["open"]=[row]
        self.assert_held(self.call())
        self.assertEqual(self.count(),0)

    def test_duplicate_pr_body_and_incorrect_base_identity_hold(self):
        self.responses.update(open=[self.declaring()],duplicate_body=True)
        self.assert_held(self.call())
        self.responses["duplicate_body"]=False
        self.responses["open"]=[dict(self.declaring(),body="",base={"repo":{"id":9999,"full_name":REPO}})]
        self.assert_held(self.call())
        self.assertEqual(self.count(),0)

    def test_merged_declaration_requires_full_reopen_event(self):
        self.responses["merged"]=[dict(self.declaring(),state="closed",
                                       merged_at="2026-12-03T00:00:00Z")]
        self.assert_held(self.call())
        events=f"repos/{REPO}/issues/42/events?per_page=100&page=1"
        self.responses[events]=[{"event":"reopened"}]
        self.assert_held(self.call())
        self.assertEqual(self.count(),0)
        self.responses[events]=[{"event":"reopened","created_at":"2026-12-04T00:00:00Z"}]
        self.assertTrue(self.call()[1]["execution_reserved"])

    def test_missing_default_branch_and_missing_merge_status_hold(self):
        self.responses[f"repos/{REPO}"]["default_branch"]="not-fetched"
        self.assert_held(self.call())
        self.responses[f"repos/{REPO}"]["default_branch"]="main"
        row=dict(self.declaring(),state="closed")
        del row["merged_at"]
        self.responses["merged"]=[row]
        self.assert_held(self.call())
        self.assertEqual(self.count(),0)

    def test_native_read_pins_github_host_even_if_default_is_other_host(self):
        self.env.update(GH_HOST="elsewhere.invalid",FIXTURE_REQUIRE_HOST="github.com")
        self.assertTrue(self.call()[1]["execution_reserved"])

    def test_existing_remote_branch_is_resume_not_new_claim(self):
        self.git("push",str(self.origin),"main:refs/heads/idd/42-existing")
        try:
            self.assert_held(self.call())
            self.assertEqual(self.count(),0)
        finally:
            self.git("push",str(self.origin),":refs/heads/idd/42-existing")
        self.assertTrue(self.call()[1]["execution_reserved"])

    def test_inherited_negative_fetch_refspec_cannot_hide_existing_branch(self):
        self.git("push",str(self.origin),"main:refs/heads/idd/42-existing")
        try:
            subprocess.run(["git","config","--file",self.env["GIT_CONFIG_GLOBAL"],"--add",
                            "remote.origin.fetch","^refs/heads/idd/*"],check=True)
            self.assert_held(self.call())
            self.assertEqual(self.count(),0)
        finally:
            self.git("push",str(self.origin),":refs/heads/idd/42-existing")

    def test_closed_wrong_identity_board_and_untrusted_observations(self):
        self.issue["state"]="closed"
        self.assert_held(self.call())
        self.issue.update(state="open",id=9999)
        self.assert_held(self.call())
        self.issue["id"]=1042
        self.assert_held(self.call(authority="workboard"))
        self.assert_held(self.call(writer=99))
        self.assert_held(self.call(ledger_id="d"*64))
        self.assert_held(self.call(packet=dict(self.packet,existing_work="clear",issue_state="open")))
        self.assertEqual(self.count(),0)

    def child(self, owner, number=43, parent=ROOT, **changes):
        child = dict(ROOT, issue=number, issue_id=1000+number)
        self.responses[f"repos/{REPO}/issues/{number}"] = dict(
            self.issue, number=number, id=1000+number,
            html_url=f"https://github.com/{REPO}/issues/{number}")
        entry = {"issue_number":number,"spawned_by":"idd-implement",
                 "spawn_step":"Step 5.7","spawn_kind":"sister-bug",
                 "same_file_as_root":False,"same_skill_as_root":False,
                 "root_id":42,"filed_at":"2026-12-01T00:00:01Z","title":"fixture child"}
        pkt = {"schema_version":1,"root":ROOT,"parent":parent,"child":child,
               "run_id":owner["run_id"],"owner_token":owner["owner_token"],"spawn":entry}
        pkt.update(changes)
        return pkt

    def owners(self):
        with sqlite3.connect(self.ledger/"execution.sqlite3") as db:
            return db.execute("SELECT issue,run_id FROM owners ORDER BY issue").fetchall()

    def refused(self):
        with sqlite3.connect(self.ledger/"execution.sqlite3") as db:
            return db.execute("SELECT issue FROM refused ORDER BY issue").fetchall()

    def test_native_child_and_patrol_race_one_owner(self):
        owner = self.call()[1]
        pkt = self.child(owner)
        self.responses["barrier"] = True
        child = self.start(packet=pkt)
        patrol = self.start(packet=dict(self.packet,root=pkt["child"],source="patrol"))
        results = [self.finish(child),self.finish(patrol)]
        self.assertCountEqual([c for c,_ in results],[0,3],results)
        self.assertEqual(len(self.owners()),2)
        self.assertGreaterEqual(len((self.dir/"arrivals").read_text().splitlines()),2)
        if results[0][0] == 0:
            self.assertEqual(results[0][1]["status"],"member-admitted")
            self.assertEqual(self.owners()[1],(43,owner["run_id"]))
            self.assertEqual(self.refused(),[])
        else:
            self.assertEqual(self.refused(),[(43,)])
        self.assert_held(self.call(packet=pkt))
        self.assertEqual(len(self.owners()),2)

    def test_native_child_existing_owner_is_reported_and_not_reassigned(self):
        owner = self.call()[1]
        pkt = self.child(owner)
        other = self.call(packet=dict(self.packet,root=pkt["child"],source="patrol"))
        self.assertEqual(other[0],0)
        held = self.call(packet=pkt)
        self.assert_held(held)
        self.assertEqual(held[1]["blocked_member"],43)
        self.assertEqual(self.owners(),[(42,owner["run_id"]),(43,other[1]["run_id"])])
        self.assertEqual(self.refused(),[(43,)])

    def test_native_child_cap_records_filed_only(self):
        owner = self.call()[1]
        # Preexisting durable, released children simulate eight prior
        # completed admissions plus a ninth. The actual journal cap is
        # independently tested through real per-member transactions.
        with sqlite3.connect(self.ledger/"execution.sqlite3") as db:
            for i,n in enumerate(range(50,59),1):
                db.execute("INSERT INTO owners VALUES (?,?,?,?,?)",(55,1000+n,n,owner["run_id"],i))
                db.execute("INSERT INTO native_nodes VALUES (?,?,?,?,?,?,1)",
                           (owner["run_id"],1000+n,n,1042,1,19))
        pkt = self.child(owner)
        held = self.call(packet=pkt)
        self.assert_held(held)
        self.assertEqual(held[1]["blockers"],["chain_cap"])
        self.assertEqual(self.refused(),[(43,)])
        self.assertEqual(len(self.owners()),10)

    def test_native_child_requires_actual_open_clear_and_records_refusal(self):
        owner = self.call()[1]
        pkt = self.child(owner)
        self.responses["open"] = [dict(self.declaring(),body="Refs #43")]
        self.assert_held(self.call(packet=pkt))
        self.assertEqual(self.refused(),[(43,)])
        self.assertEqual(len(self.owners()),1)
        self.responses["open"] = []
        repeated = self.call(packet=pkt)
        self.assert_held(repeated)
        self.assertEqual((repeated[1]["status"],repeated[1]["blocked_member"]),("child-blocked",43))
        self.assertEqual(len(self.owners()),1)

    def test_native_child_depth_derived_from_admitted_parent(self):
        owner = self.call()[1]
        parent = ROOT
        for n in range(43,46):
            pkt = self.child(owner,n,parent)
            code,out = self.call(packet=pkt)
            self.assertEqual((code,out["status"]),(0,"member-admitted"),out)
            self.assertEqual(out["depth"],n-42)
            parent = pkt["child"]
        self.assert_held(self.call(packet=self.child(owner,46,parent)))
        self.assertEqual(self.refused(),[(46,)])
        self.assertEqual(len(self.owners()),4)

    def test_native_child_invalid_claims_do_not_write_refusal(self):
        owner = self.call()[1]
        pkt = self.child(owner)
        for changes in ({"owner_token":"d"*64},{"parent":dict(ROOT,issue=99,issue_id=1099)},
                        {"existing_work":"clear"},{"child":dict(ROOT,repo_id=99)},
                        {"spawn":dict(pkt["spawn"],root_id=99)}):
            self.assert_held(self.call(packet=dict(pkt,**changes)))
        self.assertEqual(self.owners(),[(42,owner["run_id"])])
        self.assertEqual(self.refused(),[])

    def test_native_child_ineligible_and_upstream_are_filed_only(self):
        owner = self.call()[1]
        a = self.child(owner,43)
        a["spawn"]["spawn_kind"] = "tangential"
        self.assert_held(self.call(packet=a))
        b = self.child(owner,44)
        b["spawn"].update(spawn_kind="upstream-tracking",same_file_as_root=True)
        self.assert_held(self.call(packet=b))
        self.assertEqual(self.owners(),[(42,owner["run_id"])])
        self.assertEqual(self.refused(),[(43,),(44,)])

    def journal(self, command, packet):
        p = subprocess.run([sys.executable,"-I",str(JOURNAL),command,"--journal-dir",str(self.ledger),
                            "--journal-id",self.identity],input=json.dumps(packet),text=True,capture_output=True)
        return p.returncode,json.loads(p.stdout)

    def prepare(self, owner, members, blocked=(), writer=19):
        data = {"schema_version":1,"root":ROOT,"run_id":owner["run_id"],
                "scope":"chain","workflow_revision":REV,"members":members,
                "member_ids":{str(n):1000+n for n in members},"blocked_members":list(blocked),
                "branch":owner["branch"],"base_ref":"main","base":"b"*40,"head":"c"*40,"remote_head":"c"*40}
        body = "Refs "+" ".join("#"+str(n) for n in members)
        title = "Draft fixture"
        data["publication"] = {"writer_id":writer,"text_sha256":
            hashlib.sha256(title.encode()+b"\0"+body.encode()).hexdigest()}
        digest=hashlib.sha256(b"idd-draft-candidate-v1\0"+json.dumps(
            data,sort_keys=True,separators=(",",":"),ensure_ascii=True).encode("ascii")).hexdigest()
        data.update(owner_token=owner["owner_token"],title=title,body=body,
                    approval={"status":"approved","candidate_sha256":digest})
        return self.journal("prepare",data)

    def pause_child(self, owner, *, after_reserve=False):
        pkt = self.child(owner)
        previous = len((self.dir/"open-list-reads").read_text().splitlines())
        self.responses["pause_at"] = previous + (2 if after_reserve else 1)
        child = self.start(packet=pkt)
        self.addCleanup(lambda: child.poll() is not None or child.kill())
        deadline = time.monotonic()+10
        while not (self.dir/"paused").exists():
            self.assertIsNone(child.poll(), "child exited before observation barrier")
            self.assertLess(time.monotonic(),deadline,"child did not reach observation barrier")
            time.sleep(.01)
        return pkt,child

    def test_native_prepare_holds_spawn_before_reservation(self):
        owner = self.call()[1]
        pkt,child = self.pause_child(owner)
        try:
            self.assertEqual(self.owners(),[(42,owner["run_id"])])
            result = self.prepare(owner,[42])
            self.assertEqual(result[0],3,result)
        finally:
            (self.dir/"unpause").touch()
            child_result=self.finish(child)
        self.assertEqual(child_result[0],0,child_result)
        self.assertEqual(self.prepare(owner,[42,43])[0],0)

    def test_native_prepare_holds_spawn_during_post_reservation_read(self):
        owner = self.call()[1]
        pkt,child = self.pause_child(owner,after_reserve=True)
        try:
            self.assertEqual(len(self.owners()),2)
            result=self.prepare(owner,[42,43])
            self.assertEqual(result[0],3,result)
        finally:
            (self.dir/"unpause").touch()
            child_result=self.finish(child)
        self.assertEqual(child_result[0],0,child_result)
        self.assertEqual(self.prepare(owner,[42,43])[0],0)

    def test_native_crash_before_reservation_holds_and_cannot_replay(self):
        owner = self.call()[1]
        pkt,child=self.pause_child(owner)
        child.kill()
        (self.dir/"unpause").touch()
        child.communicate(timeout=15)
        self.assertEqual(len(self.owners()),1)
        result=self.prepare(owner,[42])
        self.assertEqual(result[0],3,result)
        self.assert_held(self.call(packet=pkt))
        self.assertEqual(len(self.owners()),1)
        self.assertEqual(self.prepare(owner,[42])[0],3)

    def test_native_duplicate_pending_spawn_never_restarts_observation(self):
        owner = self.call()[1]
        pkt,child=self.pause_child(owner)
        try:
            calls=(self.dir/"calls").read_text()
            self.assert_held(self.call(packet=pkt))
            self.assert_held(self.call(packet=dict(pkt,spawn=dict(pkt["spawn"],title="changed"))))
            self.assertEqual((self.dir/"calls").read_text(),calls)
            self.assertEqual(self.prepare(owner,[42])[0],3)
        finally:
            (self.dir/"unpause").touch()
            result=self.finish(child)
        self.assertEqual(result[0],0,result)
        self.assertEqual(self.prepare(owner,[42,43])[0],0)

    def test_native_crash_after_reservation_is_not_a_known_held_member(self):
        owner=self.call()[1]
        pkt,child=self.pause_child(owner,after_reserve=True)
        child.kill()
        (self.dir/"unpause").touch()
        child.communicate(timeout=15)
        self.assertEqual(len(self.owners()),2)
        self.assertEqual(self.prepare(owner,[42,43])[0],3)
        self.assert_held(self.call(packet=pkt))
        self.assertEqual(self.prepare(owner,[42,43])[0],3)

    def test_native_prepare_requires_matching_terminal_record(self):
        owner=self.call()[1]
        self.assertEqual(self.call(packet=self.child(owner))[0],0)
        with sqlite3.connect(self.ledger/"execution.sqlite3") as db:
            db.execute("UPDATE native_spawns SET disposition='held'")
        self.assertEqual(self.prepare(owner,[42,43])[0],3)
        with sqlite3.connect(self.ledger/"execution.sqlite3") as db:
            db.execute("DELETE FROM native_spawns")
        self.assertEqual(self.prepare(owner,[42,43])[0],3)

    def test_native_child_schema3_hold(self):
        owner=self.call()[1]
        pkt=self.child(owner)
        before=(self.dir/"calls").read_text()
        with sqlite3.connect(self.ledger/"execution.sqlite3") as db:
            db.execute("PRAGMA user_version=3")
        self.assert_held(self.call(packet=pkt))
        self.assertEqual((self.dir/"calls").read_text(),before)
        self.assertEqual(self.prepare(owner,[42])[0],3)

    def test_native_child_raw_admit_cannot_bypass_actual_reads(self):
        owner = self.call()[1]
        pkt = self.child(owner)
        raw = {k:pkt[k] for k in ("schema_version","root","run_id","owner_token","child")}
        raw.update(issue_state="open",existing_work="clear")
        self.assert_held(self.journal("admit",raw))
        self.assertEqual(len(self.owners()),1)
        self.assertEqual(self.call(packet=pkt)[0],0)

    def test_native_child_refused_cannot_be_omitted_from_preparation(self):
        owner = self.call()[1]
        pkt = self.child(owner)
        self.responses["open"] = [dict(self.declaring(),body="Refs #43")]
        self.assert_held(self.call(packet=pkt))
        self.assertEqual(self.prepare(owner,[42])[0],3)
        self.assertEqual(self.prepare(owner,[42],[43],writer=99)[0],3)
        self.assertEqual(self.prepare(owner,[42],[43])[0],0)

    def test_native_child_wrong_writer_cannot_extend_run(self):
        owner = self.call()[1]
        pkt = self.child(owner)
        self.responses["user"]["id"] = 99
        self.assert_held(self.call(packet=pkt,writer=99))
        self.assertEqual(len(self.owners()),1)
        self.assertEqual(self.refused(),[])

    def test_native_child_schema2_hold(self):
        owner = self.call()[1]
        pkt = self.child(owner)
        with sqlite3.connect(self.ledger/"execution.sqlite3") as db:
            db.execute("PRAGMA user_version=2")
        self.assert_held(self.call(packet=pkt))
        self.assertEqual(len(self.owners()),1)

    def test_native_child_late_pr_holds_admission_and_cannot_parent(self):
        owner = self.call()[1]
        pkt = self.child(owner)
        self.responses["late_pr"] = [dict(self.declaring(),body="Refs #43")]
        result = self.call(packet=pkt)
        self.assert_held(result)
        self.assertEqual((result[1]["status"],result[1]["member"]),("member-held",43))
        self.assertEqual(self.owners(),[(42,owner["run_id"]),(43,owner["run_id"])])
        del self.responses["late_pr"]
        self.assert_held(self.call(packet=pkt))
        self.assert_held(self.call(packet=self.child(owner,44,pkt["child"])))
        self.assertEqual(len(self.owners()),2)
        self.assertEqual(self.prepare(owner,[42])[0],3)
        self.assertEqual(self.prepare(owner,[42,43])[0],0)

    def test_issue_closes_during_observation_is_held(self):
        self.responses["late_close"]=True
        self.assert_held(self.call())
        self.assertEqual(self.count(),0)

    def test_pr_appears_after_claim_never_exposes_token_or_restarts(self):
        self.responses["late_pr"]=[self.declaring()]
        self.assert_held(self.call())
        self.assertEqual(self.count(),1)
        del self.responses["late_pr"]
        self.assert_held(self.call())
        self.assertEqual(self.count(),1)


if __name__=="__main__":
    unittest.main()
