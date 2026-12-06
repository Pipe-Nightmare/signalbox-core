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

    def test_readiness_wire_reports_recover_and_keep_last_known_work(self):
        args = ('readiness', REPO / 'Fixtures/readiness-recovery.json', '--now-nanoseconds', '65000000010')
        result = self.run_fixture(*args)
        self.assertEqual(result.returncode, 0, result.stderr.decode())
        self.assertEqual(result.stderr, b'')
        self.assertEqual(result.stdout, self.run_fixture(*args).stdout)
        value = json.loads(result.stdout)
        self.assertNotIn('issue', value)
        self.assertEqual(value['mode'], 'readiness-fixture')
        timeline = value['timeline']
        self.assertEqual([s['accepted'] for s in timeline],
                         [False, True, True, True, False, False, False, False, True, False, True, False])
        self.assertEqual(timeline[1]['contact']['requirementsMatch'], 'unknown')
        self.assertEqual(timeline[2]['contact']['requirementsMatch'], 'matched')
        self.assertEqual(timeline[3]['contact']['requirementsMatch'], 'mismatched')
        self.assertEqual(timeline[7]['contact']['source']['status'], 'unavailable')
        self.assertEqual(timeline[10]['contact']['source']['sequence'], 9)
        self.assertEqual(timeline[10]['contact']['requirementsMatch'], 'matched')
        self.assertEqual(value['contact']['source']['status'], 'unavailable')
        self.assertEqual(value['contact']['source']['receivedAtNanoseconds'], 10)
        self.assertEqual(value['contact']['source']['ageNanoseconds'], 65000000000)
        self.assertEqual(value['contact']['source']['values']['jobs']['job']['unknown']['knownLabel'],
                         'Preserved native work')
        self.assertNotIn('executionEnabled', result.stdout.decode())
        self.assertNotIn('fullGateProof', result.stdout.decode())
        stale = self.run_fixture(*args[:-1], '35000000010')
        self.assertEqual(json.loads(stale.stdout)['contact']['source']['status'], 'stale')
        missing = self.run_fixture('readiness', REPO / 'Fixtures/absent.json', '--now-nanoseconds', '10')
        self.assertEqual(json.loads(missing.stdout)['issue'], 'unreadable')

    def test_versioned_corpus_replays_frozen_outputs_and_rejects_future_major(self):
        root = REPO / 'Tests/SignalboxCoreTests/Fixtures/ContractV1'
        args = ('compatibility', root / 'corpus.json', '--now-nanoseconds', '0')
        result = self.run_fixture(*args)
        self.assertEqual(result.returncode, 0, result.stderr.decode())
        self.assertEqual(result.stderr, b'')
        self.assertEqual(result.stdout, self.run_fixture(*args).stdout)
        value = json.loads(result.stdout)
        self.assertEqual(value['mode'], 'compatibility-fixture')
        self.assertEqual(value['corpusRevision'], 'contract-v1.0.0')
        self.assertEqual(value['supportedMajor'], 1)
        self.assertEqual(value['authoredAgainstCoreRevision'], '4b9d449e6f9de4c06caa5d7ac65bbccff2aa322d')
        self.assertNotIn('issue', value)
        self.assertEqual(value['cases'], json.loads((root / 'expected.json').read_text()))
        self.assertNotIn(b'redaction-sentinel', result.stdout)
        self.assertNotIn(b'"frame"', result.stdout)
        rejected = self.run_fixture('compatibility', root / 'unsupported-major.json', '--now-nanoseconds', '0')
        self.assertEqual(rejected.returncode, 0)
        self.assertEqual(json.loads(rejected.stdout)['issue'], 'unsupportedVersion')
        self.assertEqual(json.loads(rejected.stdout)['cases'], [])
        missing = self.run_fixture('compatibility', root / 'absent.json', '--now-nanoseconds', '0')
        self.assertEqual(missing.returncode, 0)
        self.assertEqual(json.loads(missing.stdout)['issue'], 'unreadable')

    def test_attempt_history_fences_and_quarantines_without_gate_proof(self):
        args = ('attempts', REPO / 'Fixtures/attempt-recovery.json', '--now-nanoseconds', '104000000000')
        result = self.run_fixture(*args)
        self.assertEqual(result.returncode, 0, result.stderr.decode())
        self.assertEqual(result.stderr, b'')
        self.assertEqual(result.stdout, self.run_fixture(*args).stdout)
        value = json.loads(result.stdout)
        self.assertEqual(value['mode'], 'attempt-fixture')
        self.assertNotIn('issue', value)
        timeline = value['timeline']
        self.assertEqual(len(timeline), 29)
        self.assertEqual(timeline[8]['rejection'], 'staleAttempt')
        self.assertEqual(timeline[10]['rejection'], 'workerQuarantined')
        self.assertTrue(timeline[11]['snapshot']['workers'][0]['quarantined'])
        self.assertFalse(timeline[12]['snapshot']['workers'][0]['quarantined'])
        self.assertEqual(timeline[15]['snapshot']['admission'], 'paused')
        self.assertEqual(timeline[16]['rejection'], 'admissionStopped')
        self.assertEqual(timeline[21]['snapshot']['attempts'][2]['phase'], 'running')
        self.assertEqual(timeline[22]['snapshot']['attempts'][2]['phase'], 'running')
        self.assertEqual(timeline[23]['snapshot']['attempts'][2]['endReason'], 'authorizationExpired')
        self.assertEqual(timeline[24]['rejection'], 'notActive')
        records = value['snapshot']['attempts']
        self.assertEqual([a['outcome'] for a in records],
                         ['infrastructureInconclusive', 'succeeded', 'infrastructureInconclusive'])
        self.assertEqual([a['cleanup'] for a in records], ['confirmed'] * 3)
        self.assertEqual(timeline[2]['snapshot']['attempts'][0]['phase'], 'assigned')
        self.assertEqual(timeline[3]['snapshot']['attempts'][0]['phase'], 'running')
        self.assertFalse(value['snapshot']['workers'][0]['quarantined'])
        self.assertNotIn('gatePassed', value)

    def test_attempt_fixture_unknown_inputs_remain_inspectable(self):
        result = self.run_fixture('attempts', REPO / 'Fixtures/absent-attempts.json', '--now-nanoseconds', '0')
        self.assertEqual(result.returncode, 0)
        self.assertEqual(json.loads(result.stdout)['issue'], 'unreadable')
        result = self.run_fixture('attempts', REPO / 'Fixtures/attempt-recovery.json', '--now-nanoseconds', '0')
        self.assertEqual(result.returncode, 0)
        self.assertEqual(json.loads(result.stdout)['issue'], 'clockBeforeObservation')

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

    def test_result_replay_preserves_coverage_verdict_and_authority_boundaries(self):
        args = ('results', REPO / 'Fixtures/result-completeness.json', '--now-nanoseconds', '10')
        result = self.run_fixture(*args)
        self.assertEqual(result.returncode, 0, result.stderr.decode())
        self.assertEqual(result.stderr, b'')
        self.assertEqual(result.stdout, self.run_fixture(*args).stdout)
        value = json.loads(result.stdout)
        self.assertEqual(value['mode'], 'result-fixture')
        self.assertEqual([case['verdict'] for case in value['cases']], [0, 1, 2, 2, 0])
        self.assertEqual(len(value['cases'][0]['required']), 3)
        self.assertEqual(value['cases'][2]['diagnostics'][0], {'issue': 'missingPartition', 'partitionID': 'residual-debug'})
        self.assertEqual(value['cases'][3]['diagnostics'][0]['issue'], 'staleAttempt')
        self.assertEqual(value['cases'][4]['skippedTests'], 1)
        # The inspection process itself succeeds even when an assessed case cannot pass.
        self.assertNotIn('passStamp', value)
        unreadable = self.run_fixture('results', REPO / 'Fixtures/absent.json', '--now-nanoseconds', '10')
        self.assertEqual(unreadable.returncode, 0)
        self.assertEqual(json.loads(unreadable.stdout)['issue'], 'unreadable')

    def test_presentation_replay_retains_counts_lanes_uncertainty_and_separate_evidence(self):
        args = ('presentation', REPO / 'Fixtures/presentation-mixed-hosts.json', '--now-nanoseconds', '125')
        result = self.run_fixture(*args)
        self.assertEqual(result.returncode, 0, result.stderr.decode())
        self.assertEqual(result.stdout, self.run_fixture(*args).stdout)
        value = json.loads(result.stdout)
        self.assertEqual(value['mode'], 'presentation-fixture')
        self.assertEqual(value['logicalGateCount'], 1)
        self.assertEqual(value['knownOccupiedResourceCount'], 4)
        projection = value['projection']
        self.assertEqual(len(projection['resources']), 6)
        source = projection['sources'][0]
        self.assertEqual((source['status'], source['ageNanoseconds']), ('unavailable', 25))
        self.assertTrue(source['values']['resources'])
        simulator = next(row for row in projection['resources'] if len(row['claims']) == 2)
        self.assertTrue(simulator['hasPhysicalOccupancy'])
        self.assertEqual(len(projection['gates'][0]['jobs']), 2)
        queue = projection['queues']
        self.assertEqual(queue[0]['observation']['kind'], 'merge')
        self.assertEqual([q['observation']['laneID'] for q in queue[1:]],
                         ['numbered', 'landing-reserved', 'device-exclusive', 'arena', 'ios-ui', 'numbered'])
        self.assertNotIn('position', queue[3])
        self.assertEqual(queue[3]['observation']['blocker'], 'Held by another gate')
        device = projection['devices'][0]['observation']
        self.assertEqual((device['connection'], device['readiness'], device['lease']), ('attached', 'locked', 'available'))
        evidence = projection['gates'][0]['evidence'][0]['observation']
        self.assertEqual(evidence['tests']['verdict'], 0)
        self.assertNotIn('fullGateProof', evidence)
        self.assertNotIn('remoteAncestry', evidence)
        self.assertNotIn('acceptance', evidence)
        missing = self.run_fixture('presentation', REPO / 'Fixtures/absent.json', '--now-nanoseconds', '125')
        self.assertEqual(missing.returncode, 0)
        self.assertEqual(json.loads(missing.stdout)['issue'], 'unreadable')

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
