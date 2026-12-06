#!/usr/bin/env python3
"""Exercise the built inspection product; never launch a build, service or remote job."""
import json
import os
from pathlib import Path
import subprocess
import sys
import unittest

BINARY, REPO, ARENA = map(Path, sys.argv[1:4])
del sys.argv[1:4]
PROFILE_ROOT = ARENA / 'fixture-codecov'
PROFILE_ROOT.mkdir(parents=True, exist_ok=True)


class FixtureCommandTests(unittest.TestCase):
    def run_fixture(self, *arguments):
        return subprocess.run(
            [str(BINARY), *map(str, arguments)], cwd=REPO, capture_output=True,
            env={**os.environ, 'LLVM_PROFILE_FILE': str(PROFILE_ROOT / 'cli-%p.profraw')},
            check=False,
        )

    def inspect(self, name):
        result = self.run_fixture(REPO / 'Fixtures' / name, '--now-nanoseconds', '125')
        self.assertEqual(result.returncode, 0, result.stderr.decode())
        self.assertEqual(result.stderr, b'')
        return result.stdout, json.loads(result.stdout)

    def test_active_replays_identically_and_links_job(self):
        raw, value = self.inspect('active.json')
        self.assertEqual(raw, self.inspect('active.json')[0])
        self.assertEqual(value['mode'], 'fixture')
        self.assertEqual(value['state'], 'active')
        self.assertEqual(value['resources'][0]['machine'], 'Studio')
        self.assertEqual(value['resources'][0]['jobID'], value['jobs'][0]['id'])
        self.assertEqual(value['freshness']['ageNanoseconds'], 25)

    def test_empty_is_known(self):
        _, value = self.inspect('empty.json')
        self.assertEqual(value['state'], 'empty')
        self.assertEqual(value['resources'], [])
        self.assertEqual(value['jobs'], [])
        self.assertNotIn('issue', value)
        self.assertEqual(value['freshness']['ageNanoseconds'], 25)

    def test_unreadable_reports_unknown_with_source(self):
        _, value = self.inspect('intentionally-absent.json')
        self.assertEqual(value['state'], 'unknown')
        self.assertEqual(value['issue'], 'unreadable')
        self.assertEqual(value['provenance']['kind'], 'fixture')
        self.assertEqual(value['provenance']['path'], str(REPO / 'Fixtures' / 'intentionally-absent.json'))
        self.assertNotIn('observedAtNanoseconds', value['freshness'])
        self.assertNotIn('ageNanoseconds', value['freshness'])

    def test_bad_arguments_are_usage_errors(self):
        for arguments in [(), ('active.json',), ('active.json', '--wrong', '125'),
                          ('active.json', '--now-nanoseconds', '-1'),
                          ('active.json', '--now-nanoseconds', '18446744073709551616')]:
            with self.subTest(arguments=arguments):
                result = self.run_fixture(*arguments)
                self.assertEqual(result.returncode, 64)
                self.assertEqual(result.stdout, b'')
                self.assertIn(b'usage:', result.stderr)


if __name__ == '__main__':
    unittest.main()
