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

    def test_two_host_snapshots_preserve_identity_and_gap_uncertainty(self):
        arguments = ('snapshots', REPO / 'Fixtures/identity-two-hosts.json', '--now-nanoseconds', '125')
        result = self.run_fixture(*arguments)
        self.assertEqual(result.returncode, 0, result.stderr.decode())
        self.assertEqual(result.stdout, self.run_fixture(*arguments).stdout)
        value = json.loads(result.stdout)
        self.assertEqual(value['mode'], 'snapshot-fixture')
        first, second = value['sources']
        self.assertNotEqual(first['source']['machine'], second['source']['machine'])
        one = first['values']['resources']['slot-1']
        two = second['values']['resources']['slot-1']
        self.assertEqual(one['process']['processID'], two['process']['processID'])
        self.assertNotEqual(one['process']['machine'], two['process']['machine'])
        self.assertEqual(first['status'], 'unknown')
        self.assertTrue(first['snapshotRequired'])
        self.assertEqual(first['sequence'], 1)
        self.assertEqual(first['ageNanoseconds'], 25)
        self.assertEqual(value['timeline'][2]['issue'], 'snapshotRequired')
        self.assertEqual(value['timeline'][3]['issue'], 'outOfOrder')
        explicit = first['values']['jobs']['job-1']['explicit']['_0']
        inferred = second['values']['jobs']['job-1']['inferred']['_0']
        item = explicit['batchMembers'][0]['workItems'][0]
        other = inferred['batchMembers'][0]['workItems'][0]
        self.assertEqual(item['identity']['id'], other['identity']['id'])
        self.assertNotEqual(item['identity']['repository'], other['identity']['repository'])
        self.assertEqual(len(explicit['batchMembers'][0]['workItems']), 2)
        self.assertIn('unknown', first['values']['jobs']['legacy'])

    def test_snapshot_recovery_and_stale_values_remain_visible(self):
        fixture = REPO / 'Fixtures/snapshot-recovery.json'
        result = self.run_fixture('snapshots', fixture, '--now-nanoseconds', '31000000114')
        self.assertEqual(result.returncode, 0, result.stderr.decode())
        value = json.loads(result.stdout)
        first, second = value['sources']
        self.assertEqual(first['status'], 'stale')
        self.assertEqual(first['ageNanoseconds'], 31000000000)
        self.assertFalse(first['snapshotRequired'])
        self.assertEqual(first['sequence'], 4)
        self.assertEqual(second['status'], 'unavailable')
        self.assertEqual(second['issue'], 'unreadable')
        self.assertTrue(second['values']['resources'])
        self.assertEqual(value['timeline'][4]['status'], 'partial')
        self.assertEqual(value['timeline'][5]['status'], 'unavailable')
        self.assertEqual(value['timeline'][6]['status'], 'current')
        self.assertEqual(value['timeline'][6]['ageNanoseconds'], 0)

    def test_snapshot_unreadable_is_source_labelled(self):
        result = self.run_fixture('snapshots', REPO / 'Fixtures/absent.json', '--now-nanoseconds', '125')
        self.assertEqual(result.returncode, 0)
        value = json.loads(result.stdout)
        self.assertEqual(value['issue'], 'unreadable')
        self.assertEqual(value['sources'], [])
        self.assertEqual(value['provenance']['path'], str(REPO / 'Fixtures/absent.json'))

    def test_protocol_trust_replay_explains_rejections_and_redacts_pins(self):
        args = ('protocol', REPO / 'Fixtures/protocol-trust.json', '--now-nanoseconds', '125')
        result = self.run_fixture(*args)
        self.assertEqual(result.returncode, 0, result.stderr.decode())
        self.assertEqual(result.stdout, self.run_fixture(*args).stdout)
        self.assertEqual(result.stderr, b'')
        value = json.loads(result.stdout)
        self.assertEqual(value['mode'], 'protocol-fixture')
        cases = value['cases']
        self.assertEqual(cases[0]['operation'], 'capabilities')
        self.assertEqual(cases[0]['capabilities']['xcodeBuild'], '18C99')
        self.assertEqual(cases[0]['capabilities']['capacities'][0]['count'], 1)
        self.assertEqual(cases[0]['capabilities']['allowedWorkKinds'], ['simulatorUnit'])
        self.assertEqual(cases[1]['trustRejection'], 'revoked')
        self.assertEqual(cases[2]['frameRejection'], 'unsupportedMajor')
        self.assertEqual(cases[3]['frameRejection'], 'malformed')
        self.assertEqual(cases[4]['frameRejection'], 'malformed')
        self.assertEqual(cases[5]['trustRejection'], 'pendingApproval')
        self.assertEqual(cases[6]['trustRejection'], 'unpaired')
        self.assertEqual(cases[7]['trustRejection'], 'pinMismatch')
        self.assertEqual(cases[8]['operation'], 'heartbeat')
        self.assertEqual(cases[9]['trustRejection'], 'controllerMismatch')
        for hidden in (b'redaction-sentinel', b'11111111-1111', b'22222222-2222',
                       b'33333333-3333', b'a' * 64, b'b' * 64, b'fingerprint'):
            self.assertNotIn(hidden, result.stdout)

    def test_protocol_unreadable_remains_uncertain(self):
        result = self.run_fixture('protocol', REPO / 'Fixtures/absent.json', '--now-nanoseconds', '125')
        self.assertEqual(result.returncode, 0, result.stderr.decode())
        value = json.loads(result.stdout)
        self.assertEqual(value['issue'], 'unreadable')
        self.assertEqual(value['cases'], [])

    def test_artifact_replay_binds_exact_manifest_and_explains_rejections(self):
        import hashlib
        args = ('artifacts', REPO / 'Fixtures/artifact-eligibility.json', '--now-nanoseconds', '125')
        result = self.run_fixture(*args)
        self.assertEqual(result.returncode, 0, result.stderr.decode())
        self.assertEqual(result.stderr, b'')
        self.assertEqual(result.stdout, self.run_fixture(*args).stdout)
        value = json.loads(result.stdout)
        self.assertEqual(value['mode'], 'artifact-fixture')
        self.assertEqual(value['receivedAtNanoseconds'], 125)
        cases = value['cases']
        self.assertTrue(cases[0]['eligible'])
        manifest = json.loads((REPO / 'Fixtures/artifact-eligibility.json').read_text())['cases'][0]['manifest']
        canonical = json.dumps(manifest, sort_keys=True, separators=(',', ':'), ensure_ascii=False).encode()
        self.assertEqual(cases[0]['manifestDigest']['sha256'], hashlib.sha256(canonical).hexdigest())
        expected = ['manifestDigestMismatch', 'xcodeMismatch', 'missingEntry', 'entryDigestMismatch',
                    'runtimeMismatch', 'architectureMismatch', 'unsafePath', 'escapingLink',
                    'simulatorUIUnverified', 'remotePointerUI', 'remotePhysicalDevice',
                    'pathSensitivityUnverified', 'hardwareUnverified']
        self.assertEqual([case['rejection'] for case in cases[1:]], expected)
        self.assertTrue(all(not case['eligible'] for case in cases[1:]))
        self.assertEqual(cases[3]['path'], 'Products/current')
        self.assertEqual(cases[4]['path'], 'Products/Unit.xctest/Tests')

    def test_artifact_unreadable_is_explicit_uncertainty(self):
        result = self.run_fixture('artifacts', REPO / 'Fixtures/absent.json', '--now-nanoseconds', '125')
        self.assertEqual(result.returncode, 0, result.stderr.decode())
        value = json.loads(result.stdout)
        self.assertEqual(value['issue'], 'unreadable')
        self.assertEqual(value['cases'], [])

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
