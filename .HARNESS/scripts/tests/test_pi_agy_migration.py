"""Offline Pi+agy migration invariants; no dispatch, credentials, or external writes."""
import hashlib
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
RETIRED_DIRS = (
    'crabcode', 'opencode',
    *(f'skills/{name}' for name in (
        'sdk', 'statusline', 'update-cli-config', 'update-cursor-settings', 'canvas',
        'create-hook', 'loop', 'migrate-to-skills', 'split-to-prs', 'create-rule',
        'create-skill', 'create-subagent', 'hatch-pet')),
    *(f'skills/.system/{name}' for name in (
        'create-statusline', 'match-settings-to-the-task', 'skill-installer', 'skill-creator')),
)

def text(path):
    return (ROOT / path).read_text(encoding='utf-8')


def records(path):
    rows = {}
    for line in text(path).splitlines():
        if not line.startswith(('R|', 'L|')):
            continue
        parts = line.split('|', 5)
        if len(parts) != 6 or parts[1] in rows:
            raise AssertionError(f'{path}: malformed or duplicate record')
        rows[parts[1]] = parts
    return rows


class MigrationTests(unittest.TestCase):
    def test_exact_retired_paths_absent_and_standalone_utilities_retained(self):
        for path in RETIRED_DIRS:
            self.assertFalse((ROOT / path).exists(), path)
        for path in ('rules/default.rules', 'agents/CALL.md', 'agents/worker-llama.md',
                     'agents/worker-gpt-fallback.md', 'skills/.system/.codex-system-skills.marker'):
            self.assertFalse((ROOT / path).exists(), path)
        self.assertFalse(list((ROOT / 'agents').glob('*.toml')))
        for path in ('skills/llama2coder/SKILL.md', 'skills/.system/imagegen/SKILL.md',
                     'skills/.system/openai-docs/SKILL.md', 'skills/.system/review-agent/SKILL.md'):
            self.assertTrue((ROOT / path).is_file(), path)

    def test_pi_profiles_remain_exact_and_read_only_attackers_cannot_mutate(self):
        expected = {
            'worker-easy': ('gpt-6-luna', 'low'),
            'worker-medium': ('gpt-6-luna', 'medium'),
            'worker-hard': ('gpt-6.1-sol', 'high'),
            'attacker-low': ('gpt-6-luna', 'low'),
            'attacker-medium': ('gpt-6.1-sol', 'high'),
        }
        self.assertEqual({p.stem for p in (ROOT / 'agents/pi').glob('*.md')}, set(expected))
        for profile, (model, effort) in expected.items():
            body = text(f'agents/pi/{profile}.md')
            front = body.split('---', 2)[1]
            self.assertIn(f'model: openai-codex/{model}\n', front)
            self.assertIn(f'thinking: {effort}\n', front)
            self.assertIn('agents/SUBAGENTS.lrf', body)
            if profile.startswith('attacker'):
                self.assertRegex(front, r'(?m)^tools: read$')
                self.assertRegex(front, r'(?m)^maxSubagentDepth: 0$')

    def test_manual_navigation_and_canonical_routing_are_resolvable(self):
        manual = records('rules/MANUAL.lrf')
        self.assertIn('navigation=../README-forLLM.md; protocol=SKILL.lrf', manual['skill'][5])
        self.assertTrue((ROOT / 'README-forLLM.md').is_file())
        self.assertTrue((ROOT / 'rules/SKILL.lrf').is_file())
        self.assertFalse((ROOT / 'rules/README-forLLM.md').exists())
        for name in ('agent.attacker-routing', 'agent.attacker-verification'):
            row = manual[name]
            self.assertEqual(row[0], 'L')
            match = re.search(r'\]\(([^)]+)\)', row[5])
            if match is None:
                raise AssertionError(f'{name}: expected Markdown link in {row[5]!r}')
            target = match.group(1)
            self.assertEqual((ROOT / 'rules' / target).resolve(), (ROOT / 'agents/SUBAGENTS.lrf').resolve())
        load = records('rules/LOAD.lrf')
        self.assertEqual(load['load.subagents'][2], 'tag:subagent')
        self.assertNotIn('load.llama2coder', load)

    def test_per_invocation_choice_and_single_communication_contract(self):
        rows = records('agents/SUBAGENTS.lrf')
        router = rows['worker.router'][5]
        for policy in ('each eligible caller independently chooses Pi or agy',
                       'currently available model/reasoning per invocation',
                       'no separate agy consent or mandatory difficulty mapping',
                       'correlated terminal provider/model/thinkingLevel', 'no silent substitution'):
            self.assertIn(policy, router)
        codec = rows['subagent.invocation-codec'][5]
        for policy in ('ALL LLM-to-LLM communications', 'intermediate messages', 'replies',
                       'exactly one physical standalone line', 'affect is not authority',
                       'opaque code/quotes/data never count', 'handoff triad immediately after Role'):
            self.assertIn(policy, codec)
        for profile in (ROOT / 'agents/pi').glob('*.md'):
            self.assertIn('subagent.invocation-codec applies to ALL', profile.read_text(encoding='utf-8'))
        active = [ROOT/'AGENTS.md', *(ROOT/'rules').glob('*.lrf'),
                  *(ROOT/'agents').glob('*.md'), *(ROOT/'agents/pi').glob('*.md'),
                  *(ROOT/'etl').glob('*.seq')]
        for path in active:
            if path.name == 'README.md':
                continue  # Human documentation has a separate writer.
            self.assertNotRegex(path.read_text(encoding='utf-8'),
                                r'Crabcode|OpenCode|\.harness/opencode|rules/README-forLLM\.md', str(path))

    def test_retained_escalation_evidence_and_security_gates(self):
        rows = records('agents/SUBAGENTS.lrf')
        routing = rows['subagent.attacker-routing'][5]
        for gate in ('RTS_STATUS: ESCALATE', 'reasoning_insufficiency',
                     'bounded_assessment_completed=true', 'further_reasoning_needed=true',
                     'blocked_by=[]', 'unresolved_analysis=nonempty', 'same-parent/root',
                     'one-shot', 'read-only leaf-only', 'unavailable', 'FAILED'):
            self.assertIn(gate, routing)
        verification = rows['subagent.attacker-verification'][5]
        for gate in ('actual correlated Researcher', 'post-triage', 'parent proceed',
                     'INSUFFICIENT_EVIDENCE', 'no Main-only substitute', 're-gate',
                     'prohibit credential/secret', 'destructive data changes'):
            self.assertIn(gate, verification)
        blind = rows['subagent.verifier-blackhat'][5]
        for gate in ('DISCOVERY_COMPLETE', 'BOTH coverage', 'premature exposure', 'INCOMPLETE'):
            self.assertIn(gate, blind)
        self.assertIn('correction-cycles<=3', rows['subagent.security-review-etl'][5])

    def test_distribution_local_hashes_and_ids_match(self):
        manifest = json.loads(text('rules/client-distribution.json'))
        self.assertEqual(manifest['consumers'], ['Pi', 'agy'])
        self.assertEqual(len(manifest['entries']), 1)
        for entry in manifest['entries']:
            self.assertEqual(entry['kind'], 'HarnessProject')
            for item in entry['chain']:
                prefix = '{HarnessRoot}\\'
                self.assertTrue(item['path'].startswith(prefix))
                path = ROOT / item['path'][len(prefix):].replace('\\', '/')
                self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest().upper(), item['sha256'])
                if item['kind'] == 'lrf':
                    self.assertEqual(sorted(records(path.relative_to(ROOT).as_posix())), item['ids'])
        runtime = json.loads(text('rules/skill-runtime.json'))
        self.assertEqual([c['name'] for c in runtime['clients']], ['Pi'])
        self.assertEqual(runtime['optionalClients'], [])
        self.assertIn('agy', [tool['name'] for tool in runtime['tools']])

    def test_codec_versions_and_sync_targets(self):
        for path in ('POLYGLYPH.md', 'POLYGLYPH.core.md'):
            self.assertIn('1.4.2-draft', text(path))
        self.assertIn("Name = 'pi'", text('scripts/sync-harness.ps1'))
        self.assertIn('TARGETS=("$HOME_PATH/.pi/agent/skills")', text('scripts/sync-harness.sh'))
        for path in ('scripts/sync-harness.ps1', 'scripts/sync-harness.sh', 'rules/skill-runtime.json'):
            self.assertNotRegex(text(path), r'\.(?:codex|cursor|gemini|opencode|claude)[/\\]')


if __name__ == '__main__':
    unittest.main()
