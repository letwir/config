"""Offline tests of the POSIX wrapper's embedded Python; never launch an LLM."""
import contextlib
import io
import json
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
SOURCE = (ROOT / 'scripts/invoke-pi-worker.sh').read_text(encoding='utf-8')
NAMESPACE = {'__name__': 'pi_worker_posix_test'}
exec(compile(SOURCE.split("<<'PY'\n", 1)[1].rsplit('\nPY', 1)[0], 'invoke-pi-worker.sh:python', 'exec'), NAMESPACE)
HANDOFF = '[SIGMA/1]\n<∑>\nRole: worker\nwas ki er bounded mock\nTarget: mock\nAcceptance: local checks\nScope: read-only; no edits\nKnown facts: N_A\n</∑>'


def assistant(text, **overrides):
    message = {'role': 'assistant', 'provider': 'openai-codex', 'model': 'gpt-6-luna',
               'thinkingLevel': 'low', 'stopReason': 'stop',
               'content': [{'type': 'text', 'text': text}]}
    message.update(overrides)
    return message


class PosixWrapperTests(unittest.TestCase):
    def test_handoff_and_opaque_triad_boundaries(self):
        validate = NAMESPACE['validate_handoff']
        self.assertTrue(validate(HANDOFF)[0])
        for triad in ('', 'was ki', 'was ki unknown target', 'Role: was ki er target',
                      'was ki er target\nma a er duplicate', '```text\nwas ki er opaque\n```'):
            self.assertFalse(validate(HANDOFF.replace('was ki er bounded mock', triad))[0], triad)
        self.assertTrue(NAMESPACE['validate_communication']('was ki er target\n```text\nma a er opaque\n```'))

    def run_mock(self, final, intermediate=None, handoff=HANDOFF):
        events = []
        if intermediate:
            events.append({'type': 'message_end', 'message': intermediate})
        events.append({'type': 'agent_end', 'messages': [final]})
        process = SimpleNamespace(returncode=0, stdout=('\n'.join(json.dumps(e) for e in events)).encode(), stderr=b'')
        output = io.StringIO()
        tmp_root = ROOT / 'scripts/.test-tmp'
        tmp_root.mkdir(exist_ok=True)
        with tempfile.TemporaryDirectory(dir=tmp_root) as tmp:
            real_mkstemp = tempfile.mkstemp
            def local_temp(**kwargs):
                return real_mkstemp(dir=tmp, **kwargs)
            args = ['invoke-pi-worker.sh', str(ROOT), '--profile', 'worker-easy',
                    '--handoff', handoff, '--workdir', str(ROOT), '--pi-executable', sys.executable]
            with patch.object(sys, 'argv', args), patch('subprocess.run', return_value=process) as launch, \
                    patch('tempfile.mkstemp', side_effect=local_temp), contextlib.redirect_stdout(output):
                with self.assertRaises(SystemExit) as exit_result:
                    NAMESPACE['main']()
            return exit_result.exception.code, json.loads(output.getvalue()), launch.call_count

    def test_runtime_identity_and_status_are_still_required(self):
        valid = 'RTS_STATUS: SUCCESS\nwas ki er bounded mock'
        code, result, calls = self.run_mock(assistant(valid))
        self.assertEqual((code, result['effective_status'], calls), (0, 'SUCCESS', 1))
        self.assertTrue(result['model_verified'])
        for overrides, reason in (({'provider': 'openai'}, 'model_mismatch'),
                                  ({'model': ''}, 'missing_model_proof'),
                                  ({'thinkingLevel': ''}, 'missing_thinking_proof')):
            code, result, _ = self.run_mock(assistant(valid, **overrides))
            self.assertEqual((code, result['failure_reason']), (1, reason))
        code, result, _ = self.run_mock(assistant('was ki er no status'))
        self.assertEqual((code, result['failure_reason']), (1, 'missing_or_malformed_rts_status'))

    def test_reply_and_intermediate_communication_fail_closed(self):
        valid = 'RTS_STATUS: SUCCESS\nwas ki er bounded mock'
        for final, intermediate in ((assistant('RTS_STATUS: SUCCESS'), None),
                                    (assistant(valid+'\nma a er duplicate'), None),
                                    (assistant(valid), assistant('ordinary intermediate'))):
            code, result, _ = self.run_mock(final, intermediate)
            self.assertEqual((code, result['failure_reason']), (1, 'invalid_reply_communication'))
        code, result, calls = self.run_mock(assistant(valid), handoff=HANDOFF.replace('was ki er bounded mock\n', ''))
        self.assertEqual((code, result['failure_reason'], calls), (1, 'invalid_handoff', 0))


if __name__ == '__main__':
    unittest.main()
