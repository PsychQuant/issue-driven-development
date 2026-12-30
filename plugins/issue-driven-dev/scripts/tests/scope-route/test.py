"""Native entry scope selection; no issue/branch/PR writes in these tests."""
import json
import os
from pathlib import Path
import subprocess
import shutil
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[2] / "idd-scope.py"


class Scope(unittest.TestCase):
    def setUp(self):
        fixture = Path(os.environ["IDD_SCOPE_GIT_FIXTURE"])
        self.template = fixture / "template"
        self.tmp = tempfile.TemporaryDirectory(dir=fixture)
        self.addCleanup(self.tmp.cleanup)
        self.cwd = Path(self.tmp.name)
        shutil.copytree(self.template, self.cwd, dirs_exist_ok=True)
        self.env = dict(os.environ, CLAUDE_CODE_REMOTE="false")
        self.env.pop("IDD_CLOSE_STAGE_TEST", None)

    def call(self, *args, code=0, cloud=False, script=SCRIPT):
        env = dict(self.env, CLAUDE_CODE_REMOTE="true" if cloud else "false")
        p = subprocess.run(["python3", "-I", str(script), "--", *args],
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

    def grouped_parser(self, available=True):
        # Model the canonical parser boundary (the actual implementation of
        # --one-pr belongs to #970, not this PR). Model only accepted vs
        # unavailable capability; the real canonical parser owns validation.
        # No GitHub calls or writes.
        fixture = self.cwd / ("group-available" if available else "group-absent")
        fixture.mkdir()
        shutil.copy2(SCRIPT, fixture / SCRIPT.name)
        (fixture / "lib").symlink_to(SCRIPT.parent / "lib", target_is_directory=True)
        (fixture / "find-idd-config.sh").symlink_to(SCRIPT.parent / "find-idd-config.sh")
        (fixture / "rest-queue.py").write_text(
            "import json, sys\n"
            "args = sys.argv[3:]\n"
            f"available = {available!r}\n"
            "if '--one-pr' in args and not available:\n"
            "    print(json.dumps({'mode':'refuse','reason':'unknown flag --one-pr'})); sys.exit(1)\n"
            "print(json.dumps({'mode':'other'}))\n"
        )
        return fixture / SCRIPT.name

    def test_one_pr_preserves_exact_fixed_group_and_never_selects_chain(self):
        script = self.grouped_parser()
        original = ["#82", "#80", "--one-pr", "--review"]
        for selector in ([], ["node"]):
            r = self.call(*selector, *original, script=script)
            self.assertEqual(r["route"], "node")
            self.assertEqual(r["argv"], original)  # first named issue still leads
            self.assertEqual(r["chain_args"], [])
            self.assertFalse(r["write_authorized"])
        self.config(task_scope="chain")
        self.assertEqual(self.call(*original, script=script)["route"], "node")

    def test_one_pr_cannot_override_explicit_chain_or_be_dropped(self):
        script = self.grouped_parser()
        for params in (("chain", "#80", "#82", "--one-pr"),
                       ("#80", "#82", "--one-pr", "--scope", "chain"),
                       ("#80", "#82", "--one-pr", "--bfs")):
            r = self.call(*params, code=1, script=script)
            self.assertEqual(r["route"], "refuse")
            self.assertIn("one-pr", r["reason"])
            self.assertFalse(r["write_authorized"])

    def test_one_pr_requires_the_canonical_group_handler_to_accept_it(self):
        r = self.call("#80", "#82", "--one-pr", code=1, script=self.grouped_parser(False))
        self.assertIn("one-pr", r["reason"])

    def test_future_parser_flag_cannot_be_silently_discarded_in_chain(self):
        r = self.call("chain", "#80", "--future-mode", code=1, script=self.grouped_parser())
        self.assertIn("future-mode", r["reason"])

    def test_bare_multi_id_keeps_legacy_separate_batch(self):
        r = self.call("#82", "#80")
        self.assertEqual(r["route"], "node")
        self.assertEqual(r["argv"], ["#82", "#80"])
        self.assertEqual(r["chain_args"], [])
        self.assertEqual(self.call("chain", "#82", "#80")["route"], "chain-existing")
        self.config(task_scope="chain")
        self.assertEqual(self.call("#82", "#80")["route"], "chain-existing")

    def test_cap_and_bfs(self):
        r = self.call("chain", "#42", "#43", "--bfs", "--pr")
        self.assertEqual(r["roots"], [42, 43])
        self.assertEqual(r["chain_args"], ["#42", "#43", "--bfs"])
        self.assertEqual(self.call("chain", *[f"#{i}" for i in range(1, 12)], code=1)["route"], "refuse")

    def test_config_is_target_clone_not_session(self):
        self.config(task_scope="node")
        with tempfile.TemporaryDirectory(dir=self.template.parent) as target:
            shutil.copytree(self.template, target, dirs_exist_ok=True)
            r = self.call("#42", "--cwd", target)
            self.assertEqual(r["scope"], "chain")


if __name__ == "__main__":
    unittest.main(verbosity=2)
