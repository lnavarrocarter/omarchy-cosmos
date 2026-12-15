import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import agents_detect as ad  # noqa: E402


class AgentsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def usage(self, agent, **fields):
        value = {'schemaVersion': 1, 'id': agent, 'name': agent.title(), 'ready': False, 'tierLabel': '',
                 'accountName': 'someone@example.com'}
        value.update(fields)
        (self.dir / (agent + '.json')).write_text(json.dumps(value))

    def test_omarchy_and_cli_agents_merge_without_secrets(self):
        self.usage('claude', name='Claude', ready=True, tierLabel='Max 5x')
        self.usage('agy', name='Gemini')
        self.usage('bad id')
        (self.dir / 'zai.json').write_text(json.dumps({'schemaVersion': 1, 'id': 'other'}))
        found = ad.agents(self.dir, which=lambda c: '/bin/' + c if c in ('claude', 'aider', 'gemini') else None)
        by = {a['id']: a for a in found}
        self.assertEqual(by['claude'], {'id': 'claude', 'name': 'Claude', 'omarchy': True, 'ready': True,
                                        'plan': 'Max 5x', 'cli': 'claude'})
        self.assertEqual(by['agy']['cli'], 'gemini')
        self.assertEqual(by['aider'], {'id': 'aider', 'name': 'Aider', 'omarchy': False, 'ready': False, 'plan': '', 'cli': 'aider'})
        self.assertNotIn('zai', by)
        self.assertNotIn('someone@example.com', json.dumps(found))
        # Signed in or installed first, in the catalogue's order.
        self.assertEqual([a['id'] for a in found], ['claude', 'agy', 'aider'])

    def test_hub_states(self):
        missing = ad.hub(self.dir / 'none.py', self.dir / 'none.json')
        self.assertEqual((missing['installed'], missing['online']), (False, False))
        client = self.dir / 'hub_client.py'
        client.write_text('')
        config = self.dir / 'client.json'
        config.write_text('{}')

        class Up:
            def snapshot(self):
                return {'status': 'ready', 'online': True, 'agents': ['codex', 'evil'], 'workspaces': ['a-b', 'bad space']}
        up = ad.hub(client, config, loader=lambda p: Up())
        self.assertEqual(up, {'installed': True, 'configured': True, 'online': True, 'agents': ['codex'], 'workspaces': ['a-b']})

        def broken(p):
            raise OSError('down')
        self.assertFalse(ad.hub(client, config, loader=broken)['online'])

    def test_ollama_models_and_refusals(self):
        class Opener:
            def open(self, request, timeout):
                self.url = request.full_url
                return io.BytesIO(json.dumps({'models': [{'name': 'qwen3:8b'}, {'name': 'bad name!'}]}).encode())
        opener = Opener()
        out = ad.ollama('http://127.0.0.1:11434', opener)
        self.assertEqual(out['models'], ['qwen3:8b'])
        self.assertTrue(out['online'])
        self.assertEqual(opener.url, 'http://127.0.0.1:11434/api/tags')
        self.assertFalse(ad.ollama('file:///etc/passwd', opener)['online'])

        class Down:
            def open(self, request, timeout):
                raise OSError('refused')
        self.assertFalse(ad.ollama('http://127.0.0.1:1', Down())['online'])

    def test_claude_key_is_only_a_yes_or_no(self):
        key = self.dir / 'key'
        out = ad.claude({}, key, lambda name: None)
        self.assertEqual(out, {'key': False, 'sdk': False})
        key.write_text('sk-secret')
        out = ad.claude({}, key, lambda name: object())
        self.assertEqual(out, {'key': True, 'sdk': True})
        self.assertNotIn('sk-secret', json.dumps(out))
        self.assertTrue(ad.claude({'ANTHROPIC_API_KEY': 'x'}, self.dir / 'none', lambda n: None)['key'])


if __name__ == '__main__':
    unittest.main()
