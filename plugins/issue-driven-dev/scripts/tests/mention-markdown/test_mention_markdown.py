"""Exercise the shared gate locally: no real GitHub dispatches or credentials."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

GATE = Path(__file__).resolve().parents[2] / 'gh-egress.sh'


class MentionMarkdownTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.work = Path(self.temp.name)
        self.env = dict(os.environ, IDD_CLAUDE_JSON=str(self.work / 'absent.json'))

    def injected(self, others=False):
        """The environment in which the gate's python loads the modules of self.work. The gate runs python3 -I, which
        ignores PYTHONPATH; a python3 first on PATH that drops the flag lets a fixture break the parser all the same."""
        shim = self.work / 'bin' / 'python3'
        shim.parent.mkdir()
        shim.write_text('#!/bin/sh\n[ "$1" = -I ] && shift\nexec "' + sys.executable + '" "$@"\n')
        shim.chmod(0o755)
        # #580: when the first python3 cannot load the parser the gate looks for another one on PATH. These fixtures
        # break the parser of the only python3 there is, unless the test asks for the rest of PATH (others=True).
        rest = self.env['PATH'] if others else self.tools()
        return dict(self.env, PYTHONPATH=str(self.work), PATH=str(shim.parent) + os.pathsep + rest)

    def tools(self):
        """A PATH entry with the tools the gate calls and no python3."""
        tools = self.work / 'tools'
        tools.mkdir()
        for name in ('bash', 'sh', 'cat', 'grep', 'sed', 'sort', 'mktemp', 'rm', 'dirname', 'cp', 'tr', 'wc', 'head',
                     'tail', 'awk', 'cut', 'env'):
            found = shutil.which(name)
            if found:
                (tools / name).symlink_to(found)
        return str(tools)

    def check(self, body, expected, attested=None, env=None, verb='check'):
        bodyfile = self.work / 'body.md'
        bodyfile.write_bytes(body.encode('utf-8'))
        # comment dispatches need an issue and a repository: gh-egress's REST transport refuses a missing one (#416)
        args = ['bash', str(GATE), verb] + (['5', '--repo', 'o/r'] if verb == 'comment' else []) + [
                '--body-file', str(bodyfile), '--scrub-attested', 'warn']
        if attested:
            args += ['--mention-attested', attested]
        result = subprocess.run(args, env=env or self.env, text=True, capture_output=True)
        self.assertEqual(result.returncode, expected, repr(body) + '\n' + result.stderr)
        return result

    def with_fake_gh(self, env):
        """env with a gh that only leaves a file behind, and the path of that file."""
        marker = self.work / 'dispatched'
        fake = self.work / 'gh'
        fake.write_text('#!/bin/sh\nprintf done > "$DISPATCH_MARKER"\necho https://github.com/o/r/issues/5\n')
        fake.chmod(0o755)
        return dict(env, IDD_GH_BIN=str(fake), DISPATCH_MARKER=str(marker)), marker

    def test_invalid_delimiters_cannot_hide_mentions(self):
        for body in [
            '```text\n```not-a-close\n```\n@octocat',
            '`text @octocat ``',
            '``text @octocat `',
            '````text\n```\n````\n@octocat',
            '~~~text\n~~~not-a-close\n~~~\n@octocat',
            '```text`invalid\n@octocat',
            '> ```text\n> ```not-a-close\n> ```\n> @octocat',
            '- ```text\n  ```not-a-close\n  ```\n\n@octocat',
            '```text\r```not-a-close\r```\r@octocat',
            '```text\r\n```not-a-close\r\n```\r\n@octocat',
        ]:
            with self.subTest(body=body):
                self.check(body, 11)

    def test_valid_code_nodes_are_inert(self):
        for body in [
            '`@octocat`', '``@octocat ` x``', '```@octocat `` x```',
            '```text\n@octocat\n```', '````\n@octocat\n```\n````',
            '~~~text\n@octocat\n~~~', '```\n@octocat',
            '    @octocat', '\t@octocat',
            '> ```\n> @octocat\n> ```', '> `@octocat`',
            '- ```\n  @octocat\n  ```', '- `@octocat`',
            '- item\n\n      @octocat',
            '```text\r@octocat\r```', '```text\r\n@octocat\r\n```',
            '`&#64;octocat`', '~~~\n&#x40;octocat\n~~~',
        ]:
            with self.subTest(body=body):
                self.check(body, 0)

    def test_removing_code_never_creates_email_or_url_exemption(self):
        for body in [
            'hello`code`@octocat', 'https://example.org/`code`@octocat',
            'https://example.org/`code`/@octocat',
            'https://exa`mple`.org/@octocat',
            'https://example.org/`code`&#64;octocat',
            'https://example.org/`code`\n@octocat',
        ]:
            with self.subTest(body=body):
                self.check(body, 11)

    def test_entity_mentions_stay_refused_even_when_attested(self):
        for entity in ['&#64;', '&#064;', '&#x40;', '&#x0040;', '&commat;']:
            with self.subTest(entity=entity):
                self.check(entity + 'octocat', 11, attested='octocat')
        self.check('&#64;&#111;ctocat', 11, attested='octocat')
        self.check('[label](/path \"&#64;octocat\")', 11, attested='octocat')
        self.check('[label](/&#64;octocat)', 11, attested='octocat')
        self.check('[ref]: /path \"&#64;octocat\"\n\ntext', 11, attested='octocat')

    def test_html_and_link_metadata_are_conservatively_scanned(self):
        for body in [
            '<div>\n`@octocat`\n</div>', '<!-- @octocat -->',
            '<span data-login="@octocat">text</span>',
            '[label](/@octocat)', '[label](https://example.org "@octocat")',
            '[ref]: /@octocat\n\ntext',
            '![alt @octocat](https://example.org/image.png)',
        ]:
            with self.subTest(body=body):
                self.check(body, 11)

    def test_existing_exemptions_and_attestation_remain(self):
        for body in ['user@example.org', 'https://example.org/@octocat',
                     '[link](https://example.org/@octocat)',
                     '<https://example.org/@octocat>']:
            with self.subTest(body=body):
                self.check(body, 0)
        self.check('@octocat', 0, attested='octocat')
        self.check('http://localhost/@octocat', 11)
        self.check('https://@octocat', 11)

    # spectra-scenario: mention-markdown-safety / Mention follows less-than after a URL
    def test_less_than_terminates_url_exemption(self):
        for body in ['https://example.org/<@octocat',
                     'https://example.org/<&#64;octocat']:
            with self.subTest(body=body):
                self.check(body, 11, attested=None if '<@' in body else 'octocat')
        self.check('https://example.org/@octocat', 0)
        self.check('<https://example.org/@octocat>', 0)

    # spectra-scenario: mention-markdown-safety / NUL would change Markdown syntax in shell substitution
    def test_nul_body_files_are_refused_before_shell_capture(self):
        bodyfile = self.work / 'nul.md'
        bodyfile.write_bytes(b'`\x00` @octocat ``')
        for flags in [['--body-file', str(bodyfile)], ['-F', str(bodyfile)],
                      ['--body-file=' + str(bodyfile)], ['-F' + str(bodyfile)]]:
            with self.subTest(flags=flags):
                result = subprocess.run(
                    ['bash', str(GATE), 'check', *flags, '--scrub-attested', 'warn'],
                    env=self.env, text=True, capture_output=True)
                self.assertEqual(result.returncode, 12, result.stderr)
                self.assertNotIn('ignored null byte', result.stderr)

    # spectra-scenario: mention-markdown-safety / Multiple body flags contain separate code delimiters
    def test_each_body_input_has_an_independent_markdown_boundary(self):
        bodyfile = self.work / 'second.md'
        bodyfile.write_text('@octocat')
        env, marker = self.with_fake_gh(self.env)
        for flags in [
            ['--body', '```', '--body', '@octocat'],
            ['--body=```', '--body=@octocat'],
            ['-b```', '-b@octocat'],
            ['--body', '```', '--body-file', str(bodyfile)],
            ['--body', '`', '--body', '@octocat `'],
        ]:
            with self.subTest(flags=flags):
                result = subprocess.run(
                    ['bash', str(GATE), 'check', *flags, '--scrub-attested', 'warn'],
                    env=self.env, text=True, capture_output=True)
                self.assertEqual(result.returncode, 11, result.stderr)
                # a dispatch takes one body: with two it is refused, whatever they hold
                result = subprocess.run(
                    ['bash', str(GATE), 'comment', '5', '--repo', 'o/r', *flags, '--scrub-attested', 'warn'],
                    env=env, text=True, capture_output=True)
                self.assertEqual(result.returncode, 14, result.stderr)
                self.assertIn('give the body once', result.stderr)
                self.assertFalse(marker.exists())

    # spectra-scenario: mention-markdown-safety / Non-link URL-shaped text
    def test_url_prefix_and_domain_require_parser_confirmed_ranges(self):
        for body in [
            'xhttps://example.org/@octocat', '[https://example.org/@octocat',
            'https://example.org_/@octocat', 'https://-example.org/@octocat',
            'https://example-.org/@octocat', 'https://example..org/@octocat',
            'https://example.org:bad/@octocat', 'https://example.org:999999/@octocat',
            'https://example_org.com/@octocat', 'https://localhost/@octocat',
            '{https://example.org/@octocat', '/https://example.org/@octocat',
            '_https://example.org/@octocat', '~https://example.org/@octocat',
            'prefix\u00a0https://example.org/@octocat',
            'https://user@example.org/@octocat',
            'https://user:secret@example.org/@octocat',
        ]:
            with self.subTest(body=body):
                self.check(body, 11)
        for prefix in ['', ' ', '\t', '\n', '*', '(']:
            with self.subTest(prefix=prefix):
                self.check(prefix + 'https://example.org/@octocat', 0)
        self.check('https://sub.example.org:443/@octocat', 0)
        self.check('https://example.org/path?q=value&tag=@octocat', 0)

    def test_urls_in_uncertain_contexts_are_conservatively_scanned(self):
        for body in [
            '<div>https://example.org/@octocat</div>',
            '<span data-url=" https://example.org/@octocat">text</span>',
            '<span> https://example.org/@octocat </span>',
            '[ref]: https://example.org/@octocat\n\ntext',
            'a | b\n--- | ---\nhttps://example.org/@octocat | text',
        ]:
            with self.subTest(body=body):
                self.check(body, 11)

    def test_url_ranges_never_weaken_code_boundaries(self):
        for body in [
            'https://example.org/`code`@octocat',
            'https://example.org/`code`&#64;octocat',
            'https://example.org/``code``/@octocat',
        ]:
            with self.subTest(body=body):
                self.check(body, 11)
        self.check('`text https://example.org/@octocat`', 0)
        self.check('```\nhttps://example.org/@octocat\n```', 0)

    def test_linkifier_dependency_failure_refuses_even_clean_body(self):
        (self.work / 'linkify_it.py').write_text('raise ImportError("fixture unavailable")\n')
        env = self.injected()
        self.check('ordinary prose', 12, env=env)

    def test_linkifier_runtime_failure_refuses_even_clean_body(self):
        (self.work / 'sitecustomize.py').write_text(
            'from linkify_it import LinkifyIt\n'
            'def fail(*a, **kw): raise RuntimeError("fixture linkifier failure")\n'
            'LinkifyIt.match = fail\n')
        env = self.injected()
        self.check('ordinary prose', 12, env=env)

    def test_unsupported_linkifier_version_refuses_even_clean_body(self):
        (self.work / 'sitecustomize.py').write_text(
            'import linkify_it\n'
            'linkify_it.__version__ = "999.0.0"\n')
        env = self.injected()
        self.check('ordinary prose', 12, env=env)

    # spectra-scenario: mention-markdown-safety / Only the account name is encoded
    def test_entity_derived_login_characters_are_refused_even_when_attested(self):
        login = 'alice'
        for index, char in enumerate(login):
            for encoded in ['&#' + str(ord(char)) + ';', '&#x' + format(ord(char), 'x') + ';']:
                body = '@' + login[:index] + encoded + login[index + 1:]
                attested = ','.join(filter(None, [login, login[:index]]))
                with self.subTest(body=body):
                    self.check(body, 11, attested=attested)
        self.check('@a&#108;ice', 11, attested='a')
        self.check('@&fjlig;oo', 11, attested='fjoo')
        self.check('@a&fjlig;oo', 11, attested='a,afjoo')
        self.check('@alice&#45;dev', 11, attested='alice,alice-dev')

    def test_zero_length_charrefs_inside_mentions_are_refused(self):
        for body in ['@&#1;victim', '@vi&#x0B;ctim', '@&#1;&#x0B;victim',
                     '@v&#1;i&#x0B;ctim', '@victi&#127;m']:
            for attested in ['victim', 'v,vi,victi', 'v,vi,victi,victim']:
                with self.subTest(body=body, attested=attested):
                    self.check(body, 11, attested=attested)

    def test_zero_length_charrefs_preserve_code_and_newline_boundaries(self):
        for body in ['`@&#1;victim`', '```\n@vi&#x0B;ctim\n```',
                     '@&#1;\nvictim', '@`code`&#1;victim',
                     'ordinary&#1; prose', '@&#1;_victim']:
            with self.subTest(body=body):
                self.check(body, 0)
        self.check('@vi&#1;\nctim', 0, attested='vi')
        self.check('&#1;@victim', 0, attested='victim')
        self.check('@victim&#1;', 0, attested='victim')

    def test_semicolonless_charrefs_cannot_bypass_attestation(self):
        for body in ['@&#97lice', '@&#x61lice', '@a&#108ice', '@a&#x6cice',
                     '&#64alice', '&#x40octocat']:
            with self.subTest(body=body):
                self.check(body, 11, attested='a,alice,octocat')

    def test_entity_check_respects_inert_ranges_and_fragment_boundaries(self):
        for body in ['`@&#97;lice`', '```\n@a&#108;ice\n```',
                     '`@&fjlig;oo`', 'https://example.org/@&#97;lice']:
            with self.subTest(body=body):
                self.check(body, 0)
        self.check('@`code`&#97;lice', 0)
        self.check('@\n&#97;lice', 0)
        self.check('@a`code`&#108;ice', 0, attested='a')
        self.check('ordinary prose &amp; entity', 0)
        self.check('&#32;@alice', 0, attested='alice')
        self.check('@&#10;&#97;lice', 0)
        self.check('@alice', 0, attested='alice')

    def test_missing_stdlib_charref_recognizer_refuses(self):
        (self.work / 'sitecustomize.py').write_text(
            'import html\n'
            'del html._charref\n')
        env = self.injected()
        self.check('ordinary prose', 12, env=env)

    def test_entity_decoder_failure_refuses_instead_of_empty_success(self):
        (self.work / 'sitecustomize.py').write_text(
            'import html\n'
            'def fail(*a, **kw): raise RuntimeError("fixture decoder failure")\n'
            'html.unescape = fail\n')
        env = self.injected()
        self.check('@&#97;lice', 12, env=env)

    # spectra-scenario: mention-markdown-safety / False fence close
    def test_check_and_issue_dispatch_share_the_same_refusal(self):
        env, marker = self.with_fake_gh(self.env)
        for verb in ['check', 'comment']:
            for body in ['```text\n```not-a-close\n```\n@octocat',
                         '`text @octocat ``']:
                with self.subTest(verb=verb, body=body):
                    self.check(body, 11, env=env, verb=verb)
                    self.assertFalse(marker.exists())
        self.check('`@octocat`', 0, env=env, verb='comment')
        self.assertEqual(marker.read_text(), 'done')

    # spectra-scenario: mention-markdown-safety / Table divides apparent inline code
    def test_gfm_table_cells_cannot_share_a_code_delimiter(self):
        self.check('a | b\n--- | ---\n`foo | @octocat`', 11)
        self.check('a | b\n--- | ---\n`foo | &#64;octocat`', 11,
                   attested='octocat')
        self.check('a | b\n--- | ---\nhttps://example.org/`code`@octocat | end', 11)
        self.check('a | b\n--- | ---\nplain | text', 0)

    def test_unknown_parser_nodes_keep_source_in_scan(self):
        (self.work / 'sitecustomize.py').write_text(
            'from markdown_it import MarkdownIt\n'
            'parse = MarkdownIt.parse\n'
            'def future_parse(self, *a, **kw):\n'
            '    tokens = parse(self, *a, **kw)\n'
            '    for token in tokens:\n'
            '        if token.type == "inline": token.type = "future_block"\n'
            '    return tokens\n'
            'MarkdownIt.parse = future_parse\n')
        env = self.injected()
        self.check('@octocat', 11, env=env)
        self.check('`@octocat`', 11, env=env)

    def test_unsupported_parser_version_refuses_even_clean_body(self):
        (self.work / 'sitecustomize.py').write_text(
            'import markdown_it\n'
            'markdown_it.__version__ = "999.0.0"\n')
        env = self.injected()
        self.check('ordinary prose', 12, env=env)

    # spectra-scenario: mention-markdown-safety / Parser is missing
    def test_parser_import_failure_refuses_even_clean_body(self):
        (self.work / 'markdown_it.py').write_text('raise ImportError("fixture unavailable")\n')
        env, marker = self.with_fake_gh(self.injected())
        for verb in ['check', 'comment']:
            with self.subTest(verb=verb):
                result = self.check('ordinary prose', 12, env=env, verb=verb)
                self.assertIn('No python3 on PATH loads the pinned Markdown parser', result.stderr)
                self.assertIn('requirements-egress.txt', result.stderr)
                self.assertFalse(marker.exists())

    def test_another_python3_on_path_scans_when_the_first_cannot_load_the_parser(self):
        # spec-example: mention-markdown-safety / which python3 runs the scan
        (self.work / 'markdown_it.py').write_text('raise ImportError("fixture unavailable")\n')
        env = self.injected(others=True)
        self.check('ordinary prose', 0, env=env)
        self.check('@octocat', 11, env=env)   # the scan of the second interpreter is the real one
        self.check('`@octocat`', 0, env=env)

    def test_an_unsupported_version_is_passed_over_like_a_missing_parser(self):
        (self.work / 'sitecustomize.py').write_text(
            'import markdown_it\n'
            'markdown_it.__version__ = "999.0.0"\n')
        env = self.injected(others=True)
        self.check('ordinary prose', 0, env=env)
        self.check('@octocat', 11, env=env)

    def test_a_scan_that_fails_with_a_loaded_parser_is_not_retried_elsewhere(self):
        (self.work / 'sitecustomize.py').write_text(
            'from markdown_it import MarkdownIt\n'
            'def fail(*a, **kw): raise RuntimeError("fixture parse failure")\n'
            'MarkdownIt.parse = fail\n')
        env = self.injected(others=True)
        self.check('ordinary prose', 12, env=env)

    def test_parser_runtime_failure_refuses_even_clean_body(self):
        (self.work / 'sitecustomize.py').write_text(
            'from markdown_it import MarkdownIt\n'
            'def fail(*a, **kw): raise RuntimeError("fixture parse failure")\n'
            'MarkdownIt.parse = fail\n')
        env = self.injected()
        self.check('ordinary prose', 12, env=env)

    def test_unicode_separators_do_not_shift_commonmark_source_lines(self):
        self.check('prefix\u2028continuation\n```\n@octocat\n```', 0)
        self.check('<!-- harmless\u2028@octocat -->\n```\ncode\n```', 11)
        self.check('```\ncode\u2028line\n```\n@octocat', 11)

    def test_missing_python_refuses_before_dispatch(self):
        fake_bin = self.work / 'bin'
        fake_bin.mkdir()
        python = fake_bin / 'python3'
        python.write_text('#!/bin/sh\nexit 127\n')
        python.chmod(0o755)
        env = dict(self.env, PATH=str(fake_bin) + os.pathsep + os.environ['PATH'])
        self.check('ordinary prose', 12, env=env)


if __name__ == '__main__':
    unittest.main()
