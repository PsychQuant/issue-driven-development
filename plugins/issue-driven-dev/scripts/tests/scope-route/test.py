"""Native entry scope selection; no issue/branch/PR writes in these tests."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[2] / "idd-scope.py"


class Scope(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.cwd = Path(self.tmp.name)
        subprocess.run(["git", "init", "-q", str(self.cwd)], check=True)
        self.env = dict(os.environ, CLAUDE_CODE_REMOTE="false")
        self.env.pop("IDD_CLOSE_STAGE_TEST", None)

    def call(self, *args, code=0, cloud=False):
        env = dict(self.env, CLAUDE_CODE_REMOTE="true" if cloud else "false")
        p = subprocess.run(["python3", "-I", str(SCRIPT), "--", *args],
                           cwd=self.cwd, env=env, text=True, capture_output=True)
        self.assertEqual(p.returncode, code, p.stderr + p.stdout)
        return json.loads(p.stdout)

    def config(self, **settings):
        d = self.cwd / ".claude" / ".idd"
        d.mkdir(parents=True, exist_ok=True)
        (d / "local.json").write_text(json.dumps(settings))

    def test_named_issue_defaults_chain(self):
        r = self.call("#42", "--review")
        self.assertEqual((r["route"], r["scope"]), ("chain-existing", "chain"))
        self.assertEqual(r["roots"], [42])
        self.assertEqual(r["chain_args"], ["#42", "--review"])

    def test_node_prefix_and_flag_preserve_arguments(self):
        for params in (("node", "#42", "--no-pr"), ("#42", "--scope=node", "--no-pr")):
            r = self.call(*params)
            self.assertEqual(r["route"], "node")
            self.assertEqual(r["argv"], ["#42", "--no-pr"])

    def test_config_node_and_explicit_chain(self):
        self.config(task_scope="node")
        self.assertEqual(self.call("#42")["scope"], "node")
        self.assertEqual(self.call("chain", "#42")["scope"], "chain")

    def test_never_pr_config_is_not_overridden_by_default_chain(self):
        self.config(pr_policy="never")
        self.assertEqual(self.call("#42", code=1)["route"], "refuse")
        self.assertEqual(self.call("#42", "--pr")["route"], "chain-existing")

    def test_pr_policy_ask_is_not_implicitly_approved(self):
        self.config(pr_policy="ask")
        self.assertEqual(self.call("#42", code=1)["route"], "refuse")
        self.assertEqual(self.call("#42", "--pr")["route"], "chain-existing")

    def test_invalid_config_does_not_choose_chain(self):
        self.config(task_scope="chn")
        self.assertEqual(self.call("#42", code=1)["route"], "refuse")

    def test_new_description_is_not_created_by_router(self):
        r = self.call("chain", "fix a bug's title", "--cwd", str(self.cwd))
        self.assertEqual(r["route"], "chain-new")
        self.assertEqual(r["description"], "fix a bug's title")
        self.assertEqual(r["roots"], [])
        self.assertFalse(r["write_authorized"])

    def test_internal_chain_child_never_recurses(self):
        r = self.call("#42", "--in-chain")
        self.assertEqual(r["route"], "internal-node")
        self.assertEqual(self.call("chain", "#42", "--in-chain", code=1)["route"], "refuse")

    def test_rest_is_not_chain(self):
        for args in ((), ("rest",), ("rest", "--scope", "node")):
            self.assertEqual(self.call(*args)["route"], "rest")
        self.assertEqual(self.call("rest", "--scope", "chain", code=1)["route"], "refuse")
        self.assertEqual(self.call("chain", code=1)["route"], "refuse")

    def test_explicit_cloud_chain_blocks_instead_of_node(self):
        self.assertEqual(self.call("chain", "#42", cloud=True, code=1)["route"], "refuse")
        self.assertEqual(self.call("node", "#42", cloud=True)["route"], "node")
        self.assertEqual(self.call("#42", cloud=True, code=1)["route"], "refuse")

    def test_chain_does_not_discard_incompatible_flags(self):
        for args in (("--no-pr",), ("--stop", "early"), ("--keep-branch",)):
            self.assertEqual(self.call("#42", *args, code=1)["route"], "refuse")
        self.assertEqual(self.call("node", "#42", "--stop", "early")["route"], "node")

    def test_no_ambiguous_scope_or_duplicate_roots(self):
        for args in (("chain", "#42", "--scope", "node"), ("#42", "#42"),
                     ("#42", "#0"), ("#42", "rest"), ("#42", "--scoep=node"),
                     ("#42", "--scope"), ("#42", "--cwd", "--review")):
            self.assertEqual(self.call(*args, code=1)["route"], "refuse")

    def test_cap_and_bfs(self):
        r = self.call("chain", "#42", "#43", "--bfs", "--pr")
        self.assertEqual(r["roots"], [42, 43])
        self.assertEqual(r["chain_args"], ["#42", "#43", "--bfs"])
        self.assertEqual(self.call(*[f"#{i}" for i in range(1, 12)], code=1)["route"], "refuse")

    def test_config_is_target_clone_not_session(self):
        self.config(task_scope="node")
        with tempfile.TemporaryDirectory() as target:
            subprocess.run(["git", "init", "-q", target], check=True)
            r = self.call("#42", "--cwd", target)
            self.assertEqual(r["scope"], "chain")


if __name__ == "__main__":
    unittest.main(verbosity=2)
