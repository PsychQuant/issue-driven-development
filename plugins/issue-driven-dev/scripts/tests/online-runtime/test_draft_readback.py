"""Actual read-only REST adapter binds a frozen execution candidate."""
from copy import deepcopy
import json
import hashlib
import importlib.util
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from urllib.parse import urlencode

SCRIPTS = Path(__file__).resolve().parents[2]
JOURNAL = SCRIPTS / "online-execution-journal.py"
ADAPTER = SCRIPTS / "online-draft-readback.py"
REPO = "owner/repo"
WEB = "https://github.com/" + REPO
API = "https://api.github.com/repos/" + REPO
ROOT = {"repo": REPO, "repo_id": 55, "issue": 42, "issue_id": 1042}
HEAD, BASE, REV = "a"*40, "b"*40, "c"*40

class DraftFixture:
    prepare_on_setup = True

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)
        self.ledger = self.dir / "ledger"
        self.ledger.mkdir(mode=0o700)
        self.stub = self.dir / "gh"
        self.stub.write_text(f"#!{sys.executable}\n" + """import json, os, sys
from pathlib import Path
d = Path(os.environ['FIXTURE_ROOT'])
argv = sys.argv[1:]
with (d/'calls').open('a') as f: f.write(json.dumps(argv)+'\\n')
if len(argv) != 4 or argv[0] != 'api' or argv[2:] != ['--hostname','github.com']:
    sys.exit(91)
data = json.loads((d/'responses').read_text())
v = data.get(argv[1], {'fail': True})
if isinstance(v, dict) and 'sequence' in v:
    times = sum(json.loads(line)[1] == argv[1] for line in (d/'calls').read_text().splitlines())
    v = v['sequence'][min(times-1, len(v['sequence'])-1)]
if isinstance(v, dict) and v.get('fail'):
    print('sensitive diagnosis', file=sys.stderr)
    sys.exit(1)
print(json.dumps(v))
""")
        self.stub.chmod(0o700)
        self.identity = self.journal("init")[1]["journal_id"]
        _, self.owner = self.journal("reserve", {"schema_version":1,"authority":"fixed-local",
            "source":"intake","root":ROOT,"scope":"chain","workflow_revision":REV,
            "issue_state":"open","existing_work":"clear"})
        self.assertTrue(self.owner["execution_reserved"])
        self.assertEqual(self.journal("admit", {"schema_version":1,"root":ROOT,
            "run_id":self.owner["run_id"],"owner_token":self.owner["owner_token"],
            "child":dict(ROOT, issue=43, issue_id=1043),
            "issue_state":"open","existing_work":"clear"})[0], 0)
        branch = self.owner["branch"]
        self.candidate = {"schema_version":1,"root":ROOT,"run_id":self.owner["run_id"],
            "scope":"chain","workflow_revision":REV,"members":[42,43],
            "member_ids":{"42":1042,"43":1043},"blocked_members":[],
            "branch":branch,"base_ref":"main","base":BASE,"head":HEAD,"remote_head":HEAD}
        self.title, self.body = "Verified draft", "Solution\n\nRefs #42, #43\n"
        self.candidate["publication"]={"writer_id":19,"text_sha256":
            hashlib.sha256(self.title.encode()+b"\0"+self.body.encode()).hexdigest()}
        self.approval={"status":"approved","candidate_sha256":hashlib.sha256(
            b"idd-draft-candidate-v1\0"+json.dumps(self.candidate,sort_keys=True,
            separators=(",",":"),ensure_ascii=True).encode("ascii")).hexdigest()}
        self.prepared = dict(self.candidate,owner_token=self.owner["owner_token"],title=self.title,
                             body=self.body,approval=self.approval)
        if self.prepare_on_setup:
            self.assertEqual(self.journal("prepare", self.prepared)[0], 0)
        self.key = f"repos/{REPO}/pulls?" + urlencode({"state":"all","head":"owner:"+branch,"sort":"created","direction":"asc","per_page":100,"page":1})
        refrepo = {"id":55,"full_name":REPO}
        self.pr = {"number":88,"id":1088,"state":"open","draft":True,"html_url":WEB+"/pull/88",
                   "title":"Verified draft","body":"Solution\n\nRefs #42, #43\n","user":{"id":19},
                   "base":{"ref":"main","sha":BASE,"repo":refrepo},
                   "head":{"ref":branch,"sha":HEAD,"repo":refrepo}}
        self.responses = {"user":{"id":19},f"repos/{REPO}":{"id":55,"full_name":REPO,"html_url":WEB},
                          self.key:[deepcopy(self.pr)],f"repos/{REPO}/pulls/88":deepcopy(self.pr)}
        for n in (42,43):
            self.responses[f"repos/{REPO}/issues/{n}"] = {"number":n,"id":1000+n,"state":"open",
                "body":"issue","repository_url":API,"html_url":f"{WEB}/issues/{n}"}
        for ref,sha in ((branch,HEAD),("main",BASE)):
            self.responses[f"repos/{REPO}/git/ref/heads/{ref}"] = {"ref":"refs/heads/"+ref,
                "object":{"type":"commit","sha":sha}}

    def journal(self, command, data=None):
        argv = [sys.executable,"-I",str(JOURNAL),command,"--journal-dir",str(self.ledger)]
        if command != "init":
            argv += ["--journal-id",self.identity]
        p = subprocess.run(argv,input=json.dumps(data),text=True,capture_output=True,timeout=15)
        return p.returncode,json.loads(p.stdout)

    def call(self, code=3, *, candidate=None, authority="fixed-local", writer=19):
        (self.dir/"responses").write_text(json.dumps(self.responses))
        p = subprocess.run([sys.executable,"-I",str(ADAPTER),"--authority",authority,
            "--repo",REPO,"--repo-id","55","--writer-id",str(writer),
            "--journal-dir",str(self.ledger),"--journal-id",self.identity],
            input=json.dumps(candidate or self.candidate),text=True,capture_output=True,
            env=dict(os.environ,IDD_GH_BIN=str(self.stub),FIXTURE_ROOT=str(self.dir)),timeout=30)
        self.assertEqual(p.returncode,code,p.stderr+p.stdout)
        out = json.loads(p.stdout)
        for k in ("execution_reserved","pr_reserved","create_authorized","verified","merge","close"):
            self.assertFalse(out[k])
        self.assertNotIn("sensitive diagnosis",p.stderr)
        return out


class DraftReadback(DraftFixture, unittest.TestCase):
    def test_lost_post_readback_is_read_only_and_durable(self):
        for _ in range(2):
            out = self.call(0)
            self.assertEqual((out["status"],out["pr"],out["pr_id"],out["head"]),
                ("resume-existing-draft",88,1088,HEAD))
        paths = [json.loads(line) for line in (self.dir/"calls").read_text().splitlines()]
        self.assertTrue(all(p[0]=="api" and p[2:]==["--hostname","github.com"] for p in paths))
        self.assertTrue(any(p[1]==self.key for p in paths))
        self.assertTrue(any(p[1].endswith("/pulls/88") for p in paths))
        self.assertEqual(self.journal("prepare",self.prepared)[0],3)

    def test_unknown_and_duplicate_even_closed_never_replay(self):
        for rows in ([],[self.pr,dict(self.pr,number=89,id=1089,state="closed",html_url=WEB+"/pull/89")],{"fail":True}):
            self.responses[self.key]=rows
            self.call()
        self.responses[self.key]=[self.pr]
        self.call(0)

    def test_readback_actor_repo_state_head_and_base_must_match(self):
        for change in ({"user":{"id":20}},{"draft":False},{"state":"closed"},
                       {"head":dict(self.pr["head"],sha="d"*40)},
                       {"base":dict(self.pr["base"],sha="d"*40)},
                       {"head":dict(self.pr["head"],repo={"id":99,"full_name":REPO})},
                       {"body":"only context #42 #43"},
                       {"body":"Refs #42"},
                       {"body":"Refs #42 #43 #44"},
                       {"body":"Refs #42 #43\nCloses #42"},
                       {"body":"```\nRefs #42 #43\n```"}):
            wrong=dict(self.pr,**change)
            self.responses[self.key]=[wrong]
            self.responses[f"repos/{REPO}/pulls/88"]=wrong
            self.call()
        self.responses[self.key]=[self.pr]
        self.responses[f"repos/{REPO}/pulls/88"]=dict(self.pr,id=9000)
        self.call()

    def test_exact_text_digest_does_not_replace_canonical_declaration_gate(self):
        spec=importlib.util.spec_from_file_location("draft_adapter",ADAPTER)
        mod=importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        for body in ("only context #42 #43","Refs #42","Refs #42 #43 #44",
                     "Refs #42 #43\nCloses #42","```\nRefs #42 #43\n```"):
            with self.subTest(body=body):
                candidate=deepcopy(self.candidate)
                candidate["publication"]["text_sha256"]=hashlib.sha256(
                    self.title.encode()+b"\0"+body.encode()).hexdigest()
                with self.assertRaisesRegex(ValueError,"declarations"):
                    mod.pr_fields(dict(self.pr,body=body),REPO,55,19,candidate)
        self.assertEqual(mod.pr_fields(self.pr,REPO,55,19,self.candidate)[:2],(88,1088))

    def test_changed_title_or_body_preserving_refs_never_resumes(self):
        for change in ({"title":"Different title"}, {"body":"Changed private content\n\nRefs #42, #43\n"}):
            wrong=dict(self.pr,**change)
            self.responses[self.key]=[wrong]
            self.responses[f"repos/{REPO}/pulls/88"]=wrong
            self.call()
        self.responses[self.key]=[self.pr]
        self.responses[f"repos/{REPO}/pulls/88"]=self.pr
        self.call(0)

    def test_writer_switch_cannot_rebind_unreported_draft(self):
        changed=dict(self.pr,user={"id":20})
        self.responses["user"]={"id":20}
        self.responses[self.key]=[changed]
        self.responses[f"repos/{REPO}/pulls/88"]=changed
        self.call(writer=20)
        self.call(writer=20,candidate=dict(self.candidate,publication=dict(
            self.candidate["publication"],writer_id=20)))
        self.assertFalse((self.dir/"calls").exists())

    def test_member_and_remote_ref_identity_must_match(self):
        key=f"repos/{REPO}/issues/43"
        ok=self.responses[key]
        for change in ({"id":9999},{"state":"closed"},{"pull_request":{}},{"html_url":"https://github.com/other/repo/issues/43"}):
            self.responses[key]=dict(ok,**change)
            self.call()
        self.responses[key]=ok
        ref=f"repos/{REPO}/git/ref/heads/{self.candidate['branch']}"
        self.responses[ref]["object"]["sha"]="d"*40
        self.call()

    def test_remote_head_moved_during_readback(self):
        key=f"repos/{REPO}/git/ref/heads/{self.candidate['branch']}"
        before=self.responses[key]
        after=dict(before,object={"type":"commit","sha":"d"*40})
        self.responses[key]={"sequence":[before,after]}
        self.call()
        self.responses[key]=before
        self.call(0)

    def test_reconciled_pr_id_cannot_be_replaced(self):
        self.call(0)
        replacement=dict(self.pr,id=9000)
        self.responses[self.key]=[replacement]
        self.responses[f"repos/{REPO}/pulls/88"]=replacement
        self.call()
        self.responses[self.key]=[self.pr]
        self.responses[f"repos/{REPO}/pulls/88"]=self.pr
        self.call(0)

    def test_caller_cannot_supply_observations_or_wrong_authority(self):
        self.call(candidate=dict(self.candidate,status="unique",pr=88))
        self.call(authority="workboard")
        self.call(candidate=dict(self.candidate,head="d"*40,remote_head="d"*40))
        self.assertFalse((self.dir/"calls").exists())
        self.call(writer=99)

if __name__=="__main__":
    unittest.main()
