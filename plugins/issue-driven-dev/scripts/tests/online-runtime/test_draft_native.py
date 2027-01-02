"""Fixed-local draft one-shot publication through the actual canonical gate."""
from copy import deepcopy
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_draft_readback import DraftFixture, SCRIPTS, REPO, HEAD

ADAPTER = SCRIPTS / "online-draft-native.py"


class NativeDraft(DraftFixture, unittest.TestCase):
    prepare_on_setup = False

    def setUp(self):
        super().setUp()
        # Persistent mock service: POST stores the draft before replying. List
        # visibility is separately controllable to simulate eventual consistency.
        self.stub.write_text(f"#!{sys.executable}\n" + """import fcntl, json, os, sys, time
from pathlib import Path
d = Path(os.environ['FIXTURE_ROOT'])
argv = sys.argv[1:]
post = '-X' in argv
payload = json.load(sys.stdin) if post else None
if argv[-2:] != ['--hostname','github.com'] or argv[0] != 'api':
    sys.exit(91)
with (d/'calls').open('a') as f:
    fcntl.flock(f, fcntl.LOCK_EX)
    f.write(json.dumps([argv,payload])+'\\n')
    f.flush()
config = json.loads((d/'responses').read_text())
key = argv[1]
if post:
    if key != 'repos/owner/repo/pulls' or argv[2:-2] != ['-X','POST','--input','-']:
        sys.exit(92)
    row = config['draft']
    temp=d/('accepted-'+str(os.getpid()))
    temp.write_text(json.dumps(row))
    os.link(temp,d/'accepted')
    temp.unlink()
    if config.get('wait_after_post'):
        deadline=time.monotonic()+15
        while not (d/'release').exists():
            if time.monotonic()>deadline: sys.exit(94)
            time.sleep(0.02)
        (d/'released').touch()
    if config.get('lost'):
        sys.exit(1)
    print(json.dumps(row))
    sys.exit(0)
if key == config['list_key']:
    if config.get('list_fail'):
        sys.exit(1)
    if config.get('barrier') and not (d/'accepted').exists():
        with (d/'arrivals').open('a+') as f:
            fcntl.flock(f,fcntl.LOCK_EX)
            f.seek(0)
            n=len(f.readlines())
            if n<2:
                f.write('arrived\\n')
                f.flush()
        if n<2:
            deadline=time.monotonic()+8
            while len((d/'arrivals').read_text().splitlines())<2:
                if time.monotonic()>deadline: sys.exit(94)
                time.sleep(0.01)
            print('[]')
            sys.exit(0)
    if (d/'accepted').exists() and not config.get('hide'):
        row = json.loads((d/'accepted').read_text())
        print(json.dumps([config.get('replacement',row)]))
    else:
        print(json.dumps(config.get('initial',[])))
    sys.exit(0)
if key.endswith('/pulls/88') and (d/'accepted').exists():
    row = json.loads((d/'accepted').read_text())
    print(json.dumps(config.get('replacement',row)))
    sys.exit(0)
if key not in config:
    sys.exit(93)
print(json.dumps(config.get(key+':after',config[key]) if (d/'accepted').exists() else config[key]))
""")
        self.stub.chmod(0o700)
        self.responses.update({"draft": self.pr, "list_key": self.key})
        (self.dir / "claude.json").write_text("{}")
        self.env = dict(os.environ, IDD_GH_BIN=str(self.stub), FIXTURE_ROOT=str(self.dir),
                        IDD_CLAUDE_JSON=str(self.dir/"claude.json"))
        self.env.pop("CLAUDE_CODE_REMOTE",None)
        self.env.pop("IDD_CLOUD_HOLD",None)

    def argv(self, authority="fixed-local", writer=19):
        return [sys.executable,"-I",str(ADAPTER),"--authority",authority,
                "--repo",REPO,"--repo-id","55","--writer-id",str(writer),
                "--journal-dir",str(self.ledger),"--journal-id",self.identity,
                "--scrub-attested","warn"]

    def start(self, packet=None, **kwargs):
        tmp=self.dir/"responses.next"
        tmp.write_text(json.dumps(self.responses))
        tmp.replace(self.dir/"responses")
        p=subprocess.Popen(self.argv(**kwargs),stdin=subprocess.PIPE,stdout=subprocess.PIPE,
                           stderr=subprocess.PIPE,text=True,env=self.env)
        p.stdin.write(json.dumps(self.prepared if packet is None else packet))
        p.stdin.close()
        p.stdin=None
        return p

    def finish(self,p):
        stdout,stderr=p.communicate(timeout=60)
        self.assertTrue(stdout, f"native adapter emitted no result: {stderr}")
        out=json.loads(stdout)
        for k in ("execution_reserved","pr_reserved","create_authorized","verified","merge","close"):
            self.assertFalse(out[k],out)
        self.assertNotIn(self.owner["owner_token"],stdout+stderr)
        return p.returncode,out

    def call(self, packet=None, **kwargs):
        return self.finish(self.start(packet,**kwargs))

    def posts(self):
        path=self.dir/"calls"
        calls=[json.loads(x) for x in path.read_text().splitlines()] if path.exists() else []
        return [data for argv,data in calls if "-X" in argv]

    def test_exact_publication_and_restart_only_one_post(self):
        self.responses["barrier"]=True
        p1=self.start()
        p2=self.start()
        results=[self.finish(p1),self.finish(p2)]
        self.assertTrue(any(code==0 for code,_ in results),results)
        self.assertEqual((self.dir/"arrivals").read_text().splitlines(),["arrived","arrived"])
        self.assertEqual(self.posts(),[{"title":self.title,"body":self.body,
                         "base":"main","head":self.candidate["branch"],"draft":True}])
        for _ in range(2):
            code,out=self.call()
            self.assertEqual((code,out["status"],out["pr"],out["pr_id"],out["head"]),
                             (0,"resume-existing-draft",88,1088,HEAD))
        self.assertEqual(len(self.posts()),1)

    def test_lost_post_hidden_then_resume_never_replays(self):
        self.responses.update(lost=True,hide=True)
        for _ in range(3):
            code,out=self.call()
            self.assertEqual(code,3,out)
        self.assertEqual(len(self.posts()),1)
        self.responses["hide"]=False
        code,out=self.call()
        self.assertEqual((code,out["status"],out["pr_id"]),(0,"resume-existing-draft",1088))
        self.assertEqual(len(self.posts()),1)

    def wait_file(self,name):
        deadline=time.monotonic()+10
        while not (self.dir/name).exists():
            self.assertLess(time.monotonic(),deadline,f"missing fixture marker: {name}")
            time.sleep(0.02)

    def test_process_crash_after_accepted_post_does_not_allow_replay(self):
        self.responses.update(wait_after_post=True,hide=True)
        p=self.start()
        self.addCleanup(lambda: p.kill() if p.poll() is None else None)
        self.addCleanup(lambda: (self.dir/"release").touch())
        self.wait_file("accepted")
        # Simulate coordinator disappearance before recording the positive
        # receipt. The separately started egress may still be alive.
        p.kill()
        p.communicate(timeout=10)
        self.assertNotEqual(p.returncode,0)
        self.assertEqual(self.call()[0],3)
        self.assertEqual(len(self.posts()),1)
        (self.dir/"release").touch()
        self.wait_file("released")
        self.responses["hide"]=False
        code,out=self.call()
        self.assertEqual((code,out["pr_id"]),(0,1088))
        self.assertEqual(len(self.posts()),1)

    def test_positive_receipt_pins_identity_before_list_visibility(self):
        self.responses["hide"]=True
        code,_=self.call()
        self.assertEqual(code,3)
        self.assertEqual(len(self.posts()),1)
        self.responses.update(hide=False,replacement=dict(self.pr,id=9999))
        self.assertEqual(self.call()[0],3)
        del self.responses["replacement"]
        code,out=self.call()
        self.assertEqual((code,out["pr_id"]),(0,1088))
        self.assertEqual(len(self.posts()),1)

    def test_preexisting_or_unknown_branch_never_reserves_or_posts(self):
        self.responses["initial"]=[self.pr]
        self.assertEqual(self.call()[0],3)
        self.responses["initial"]=[dict(self.pr,state="closed")]
        self.assertEqual(self.call()[0],3)
        self.responses.update(initial=[],list_fail=True)
        self.assertEqual(self.call()[0],3)
        self.assertEqual(self.posts(),[])
        self.responses["list_fail"]=False
        self.assertEqual(self.call()[0],0)
        self.assertEqual(len(self.posts()),1)

    def test_wrong_authority_owner_or_approval_has_no_side_effect(self):
        self.assertEqual(self.call(authority="workboard")[0],3)
        self.assertEqual(self.call(writer=99)[0],3)
        self.assertEqual(self.call(dict(self.prepared,owner_token="0"*64))[0],3)
        self.assertEqual(self.call(dict(self.prepared,approval=dict(self.approval,status="unknown")))[0],3)
        self.assertEqual(self.call(dict(self.prepared,title="Changed"))[0],3)
        self.assertFalse((self.dir/"calls").exists())
        self.assertEqual(self.call()[0],0)

    def test_closed_member_or_moved_ref_stops_before_post(self):
        key=f"repos/{REPO}/issues/43"
        old=deepcopy(self.responses[key])
        self.responses[key]["state"]="closed"
        self.assertEqual(self.call()[0],3)
        self.responses[key]=old
        key=f"repos/{REPO}/git/ref/heads/{self.candidate['branch']}"
        old=deepcopy(self.responses[key])
        self.responses[key]["object"]["sha"]="d"*40
        self.assertEqual(self.call()[0],3)
        self.assertEqual(self.posts(),[])
        self.responses[key]=old
        self.assertEqual(self.call()[0],0)

    def test_invalid_declaration_not_sent_even_if_exact_approved(self):
        p=deepcopy(self.prepared)
        p["body"]="Refs #42, #43\nCloses #42\n"
        p["publication"]["text_sha256"]=hashlib.sha256((p["title"]+"\0"+p["body"]).encode()).hexdigest()
        shared={k:v for k,v in p.items() if k not in ("body","title","owner_token","approval")}
        p["approval"]["candidate_sha256"]=hashlib.sha256(b"idd-draft-candidate-v1\0"+json.dumps(
            shared,sort_keys=True,separators=(",",":"),ensure_ascii=True).encode()).hexdigest()
        self.assertEqual(self.call(p)[0],3)
        self.assertEqual(self.posts(),[])
        self.assertEqual(self.call()[0],0)

    def test_actual_gate_rejection_is_not_a_second_publication_opportunity(self):
        p=deepcopy(self.prepared)
        p["body"] += "Private file /Users/fixture/secret.\n"
        p["publication"]["text_sha256"]=hashlib.sha256((p["title"]+"\0"+p["body"]).encode()).hexdigest()
        shared={k:v for k,v in p.items() if k not in ("body","title","owner_token","approval")}
        p["approval"]["candidate_sha256"]=hashlib.sha256(b"idd-draft-candidate-v1\0"+json.dumps(
            shared,sort_keys=True,separators=(",",":"),ensure_ascii=True).encode()).hexdigest()
        self.assertEqual(self.call(p)[0],3)
        self.assertEqual(self.call(p)[0],3)
        # Changing the publication to a safe body would need a new decision,
        # not reuse of the original irreversible reservation.
        self.assertEqual(self.call()[0],3)
        self.assertEqual(self.posts(),[])

    def test_ref_moved_after_post_holds_until_exact_remote_restored(self):
        key=f"repos/{REPO}/git/ref/heads/{self.candidate['branch']}"
        self.responses[key+":after"]=dict(self.responses[key],object={"type":"commit","sha":"d"*40})
        for _ in range(2):
            self.assertEqual(self.call()[0],3)
        self.assertEqual(len(self.posts()),1)
        del self.responses[key+":after"]
        self.assertEqual(self.call()[0],0)
        self.assertEqual(len(self.posts()),1)


if __name__ == "__main__":
    unittest.main()
