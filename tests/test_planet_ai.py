import json
import sys
import unittest
from pathlib import Path
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import planet_ai as pa  # noqa: E402


class CleanTest(unittest.TestCase):
    def test_keeps_only_valid_values(self):
        spec = pa.clean({'style': 'plaid', 'colors': ['#AABBCC', 'red', '#000000', 7], 'rings': 'yes',
                         'ringColors': ['nope'], 'spot': '#zzzzzz', 'rim': '#FFFFFF',
                         'name': '<img src=x>Nova' + 'x' * 80})
        self.assertEqual(spec['style'], 'bands')
        self.assertEqual(spec['colors'], ['#aabbcc', '#000000'])
        self.assertIs(spec['rings'], True)
        self.assertNotIn('ringColors', spec)
        self.assertNotIn('spot', spec)
        self.assertEqual(spec['rim'], '#ffffff')
        self.assertNotIn('<', spec['name'])
        self.assertLessEqual(len(spec['name']), 40)

    def test_rejects_too_few_colours_and_non_objects(self):
        self.assertIsNone(pa.clean({'colors': ['#111111']}))
        self.assertIsNone(pa.clean('planet'))


class OfflineTest(unittest.TestCase):
    def read(self, text):
        return pa.clean(pa.offline(text))

    def test_styles_and_rings(self):
        ice = self.read('un mundo helado azul con anillos rosados')
        self.assertEqual(ice['style'], 'ice')
        self.assertTrue(ice['rings'])
        self.assertEqual(ice['ringColors'][0], pa.RAMPS['pink'][3], 'rosados -> pink rings')
        self.assertEqual(self.read('planeta de lava')['style'], 'lava')
        self.assertEqual(self.read('gigante morado con tormentas')['style'], 'storm')
        self.assertFalse(self.read('desierto rojo sin anillos')['rings'])
        self.assertEqual(self.read('a frozen world with pink rings')['ringColors'][0], pa.RAMPS['pink'][3])

    def test_ocean_keeps_water_blue_and_land_green(self):
        p = self.read('a green ocean world with white clouds')
        self.assertEqual(p['style'], 'ocean')
        self.assertEqual(p['colors'][0], pa.RAMPS['blue'][1])
        self.assertEqual(p['colors'][2], pa.RAMPS['green'][2])

    def test_machine_world_is_tech_with_six_colours_and_a_ring(self):
        spec = pa.clean(pa.offline('planeta tecnológico con naves nodrizas, océanos y fisuras naranjas'))
        self.assertEqual(spec['style'], 'tech')
        self.assertEqual(len(spec['colors']), 6)
        self.assertIs(spec['rings'], True)

    def test_anything_gives_a_planet(self):
        for text in ['xyz', '!!!', 'qwerty uiop', 'a' * 300]:
            self.assertIsNotNone(self.read(text), text)


class CreateTest(unittest.TestCase):
    def test_auto_skips_claude_unless_allowed(self):
        calls = []
        out = pa.create('blue ice', claude_fn=lambda *a: calls.append('claude'),
                        ollama_fn=lambda *a: {'style': 'ice', 'colors': ['#111111', '#222222'], 'rings': True,
                                              'ringColors': ['#333333'], 'spot': '#444444', 'rim': '#555555',
                                              'name': 'Glace'})
        self.assertEqual(out['engine'], 'ollama')
        self.assertEqual(calls, [])
        self.assertEqual(out['planet']['name'], 'Glace')
        self.assertTrue(0 <= out['planet']['seed'] < 1000)

    def test_failures_fall_through_to_offline(self):
        def broken(*a):
            raise OSError('connection refused')
        out = pa.create('lava', claude_on=True, claude_fn=broken, ollama_fn=broken)
        self.assertEqual(out['engine'], 'offline')
        self.assertEqual(len(out['notes']), 2)

    def test_offline_engine_never_touches_models(self):
        def boom(*a):
            raise AssertionError('called')
        self.assertEqual(pa.create('ice', engine='offline', claude_on=True, claude_fn=boom, ollama_fn=boom)['engine'],
                         'offline')

    def test_description_is_bounded(self):
        seen = []
        pa.create('x ' * 500, engine='ollama', ollama_fn=lambda t, *a: seen.append(t) or {})
        self.assertLessEqual(len(seen[0]), pa.MAX_DESCRIPTION)
        with self.assertRaises(ValueError):
            pa.create('   ')


class OllamaTest(unittest.TestCase):
    def test_request_shape_and_model_discovery(self):
        sent = []

        def opener(url, payload=None, timeout=90):
            sent.append((url, payload))
            if url.endswith('/api/tags'):
                return {'models': [{'name': 'qwen3:8b'}]}
            return {'response': json.dumps({'style': 'ice', 'colors': ['#111111', '#222222']})}
        out = pa.ollama('cold', 'http://127.0.0.1:11434/', '', opener=opener)
        self.assertEqual(out['style'], 'ice')
        url, body = sent[1]
        self.assertEqual(url, 'http://127.0.0.1:11434/api/generate')
        self.assertEqual(body['model'], 'qwen3:8b')
        self.assertEqual(body['format'], pa.SCHEMA)
        self.assertFalse(body['stream'])

    def test_bad_url_is_refused(self):
        with self.assertRaises(ValueError):
            pa.ollama('x', 'file:///etc/passwd', 'm', opener=lambda *a, **k: {})


class ClaudeTest(unittest.TestCase):
    def fake_sdk(self, stop='end_turn', text='{"style": "lava", "colors": ["#111111", "#ff9447"]}'):
        captured = {}

        class Messages:
            def create(self, **kw):
                captured.update(kw)
                return SimpleNamespace(stop_reason=stop, content=[SimpleNamespace(type='text', text=text)])

        class Client:
            def __init__(self, **kw):
                captured['client'] = kw
                self.beta = SimpleNamespace(messages=Messages())
        return SimpleNamespace(Anthropic=Client), captured

    def test_request_uses_structured_output_and_fallbacks(self):
        sdk, sent = self.fake_sdk()
        out = pa.claude('a lava world', '', sdk=sdk)
        self.assertEqual(out['style'], 'lava')
        self.assertEqual(sent['model'], pa.DEFAULT_CLAUDE_MODEL)
        self.assertEqual(sent['fallbacks'], 'default')
        self.assertIn('server-side-fallback-2026-07-01', sent['betas'])
        self.assertEqual(sent['output_config']['format']['schema'], pa.SCHEMA)
        self.assertNotIn('thinking', sent)

    def test_refusal_is_an_error(self):
        sdk, _ = self.fake_sdk(stop='refusal', text='')
        with self.assertRaises(RuntimeError):
            pa.claude('x', 'claude-opus-5-5', sdk=sdk)


if __name__ == '__main__':
    unittest.main()


PLANET = {'name': 'Hubworld', 'style': 'ocean', 'colors': ['#102030', '#204060', '#3a8a4a', '#e9cf93', '#eef0f7'],
          'rings': False, 'ringColors': ['#a3a9c2', '#6b7290'], 'spot': '#e2524a', 'rim': '#58c8ff'}


class FakeHub:
    def __init__(self, states, agents=('codex', 'claude'), workspaces=('notas', 'omarchy-cosmos'), online=True):
        self.states = list(states)
        self.agents = list(agents)
        self.workspaces = list(workspaces)
        self.online = online
        self.calls = []

    def snapshot(self):
        return {'status': 'ready', 'online': self.online, 'agents': self.agents, 'workspaces': self.workspaces, 'tasks': []}

    def call(self, path, body=None):
        self.calls.append((path, body))
        if path == '/tasks':
            return {'id': 'a' * 32, 'status': 'queued'}
        if path.endswith('/cancel'):
            return {}
        return self.states.pop(0) if len(self.states) > 1 else self.states[0]


class HubTest(unittest.TestCase):
    def run_hub(self, client, **kw):
        return pa.hub('a green ocean world', client=client, sleep=lambda s: None, **kw)

    def test_task_shape_and_answer_with_words_around(self):
        done = {'status': 'completed', 'result': {'summary': 'Here it is:\n' + json.dumps(PLANET) + '\nEnjoy',
                                                  'metrics': {'engine': 'codex'}}}
        client = FakeHub([{'status': 'queued'}, {'status': 'running'}, done])
        planet, label = self.run_hub(client)
        self.assertEqual(planet['name'], 'Hubworld')
        self.assertEqual(label, 'hub · codex')
        path, body = client.calls[0]
        self.assertEqual(path, '/tasks')
        self.assertEqual(body['execution'], 'auto')
        self.assertTrue(body['allow_external'])
        self.assertEqual(body['workspace'], 'omarchy-cosmos')  # preferred over the first one
        self.assertTrue(body['request_key'].startswith('cosmos-planet-'))
        self.assertIn('do not read, run or change', body['prompt'])
        self.assertIn('a green ocean world', body['prompt'])

    def test_named_agent_and_workspace(self):
        done = {'status': 'completed', 'result': {'summary': json.dumps(PLANET)}}
        client = FakeHub([done])
        _, label = self.run_hub(client, agent='claude', workspace='notas')
        self.assertEqual(client.calls[0][1]['execution'], 'claude')
        self.assertEqual(client.calls[0][1]['workspace'], 'notas')
        self.assertEqual(label, 'hub · claude')
        with self.assertRaises(RuntimeError):
            self.run_hub(FakeHub([done]), agent='copilot')  # not on this Hub
        with self.assertRaises(RuntimeError):
            self.run_hub(FakeHub([done]), workspace='nope')
        local = FakeHub([done])
        self.run_hub(local, agent='local')
        self.assertFalse(local.calls[0][1]['allow_external'])

    def test_offline_failed_and_slow_tasks(self):
        with self.assertRaises(RuntimeError):
            self.run_hub(FakeHub([{}], online=False))
        with self.assertRaises(RuntimeError):
            self.run_hub(FakeHub([{'status': 'failed'}]))
        slow = FakeHub([{'status': 'running'}])
        ticks = iter(range(0, 10000, 100))
        with self.assertRaises(RuntimeError):
            pa.hub('x', client=slow, sleep=lambda s: None, clock=lambda: next(ticks), timeout=250)
        self.assertTrue(slow.calls[-1][0].endswith('/cancel'))
        asks = FakeHub([{'status': 'needs_input'}])
        with self.assertRaises(RuntimeError):
            self.run_hub(asks)
        self.assertTrue(asks.calls[-1][0].endswith('/cancel'))

    def test_create_uses_hub_only_when_on_or_chosen(self):
        calls = []
        def fake(text, agent, workspace):
            calls.append((agent, workspace))
            return PLANET, 'hub · claude'
        out = pa.create('ocean', hub_fn=fake, ollama_fn=lambda *a: {})
        self.assertEqual(calls, [])
        self.assertEqual(out['engine'], 'offline')
        out = pa.create('ocean', hub_on=True, hub_agent='claude', hub_workspace='w', hub_fn=fake)
        self.assertEqual(out['engine'], 'hub · claude')
        self.assertEqual(calls, [('claude', 'w')])
        out = pa.create('ocean', engine='hub', hub_fn=fake)
        self.assertEqual(out['engine'], 'hub · claude')


class CharacterTest(unittest.TestCase):
    def test_clean_keeps_a_checked_character(self):
        spec = pa.clean({'style': 'lava', 'colors': ['#000000', '#ff0000'], 'rings': False, 'terrain': 9,
                                'swirl': float('nan'), 'haze': True, 'ringTilt': -0.3, 'features': ['rift', 'evil', 'rift',
                                'aurora', 'cities', 'craters'], 'mood': 'angry', 'lore': '<i>Arde</i>\nsin  fin'})
        self.assertEqual(spec['terrain'], 2.5)
        self.assertNotIn('swirl', spec)
        self.assertNotIn('haze', spec)
        self.assertEqual(spec['ringTilt'], -0.3)
        self.assertEqual(spec['features'], ['rift', 'aurora', 'cities'])
        self.assertNotIn('mood', spec)
        self.assertEqual(spec['lore'], 'iArde/i sin fin')

    def test_what_a_model_leaves_out_varies_with_the_description(self):
        a = pa.vary({'swirl': 0.9}, 'un mundo de hielo')
        b = pa.vary({}, 'un mundo de fuego')
        self.assertEqual(a['swirl'], 0.9)
        for k, (lo, hi) in pa.RANGES.items():
            self.assertTrue(lo <= a[k] <= hi and lo <= b[k] <= hi, k)
        self.assertNotEqual([a[k] for k in pa.RANGES], [b[k] for k in pa.RANGES])
        self.assertIn(b['mood'], pa.MOODS)
        self.assertEqual(pa.vary({}, 'x'), pa.vary({}, 'x'))

    def test_offline_reads_character_words(self):
        p = pa.create('un mundo de lava salvaje con volcanes y una gran grieta', engine='offline')['planet']
        self.assertEqual(p['style'], 'lava')
        self.assertEqual(p['features'], ['volcanoes', 'rift'])
        self.assertEqual(p['mood'], 'wild')
        p = pa.create('planeta oceánico tranquilo con islas, ciudades y una luna', engine='offline')['planet']
        self.assertEqual((p['style'], p['mood'], p['terrain']), ('ocean', 'calm', 2.2))
        self.assertEqual(p['features'], ['cities', 'moonlet'])

    def test_the_prompts_ask_for_personality(self):
        self.assertIn('personality', pa.INSTRUCTIONS)
        self.assertIn('lore', pa.hub_prompt('x'))
        self.assertIn('features', pa.SCHEMA['required'])


class CliTest(unittest.TestCase):
    answer = json.dumps({'name': 'Floréa', 'style': 'ocean', 'colors': ['#123456', '#abcdef', '#fedcba'], 'rings': False,
                         'ringColors': ['#ffffff', '#000000'], 'spot': '#ff0000', 'rim': '#00ff00', 'lore': 'Una.'})

    def test_auto_picks_the_fullest_tank_and_keeps_the_reserve(self):
        quotas = {'claude': (True, 22.0), 'codex': (True, 4.0), 'copilot': (True, 81.3)}
        which = lambda name: '/bin/' + name  # noqa: E731
        self.assertEqual(pa.cli_candidates('auto', which, lambda a: quotas[a]), ['codex', 'claude'])
        quotas['codex'] = (False, None)  # signed out
        self.assertEqual(pa.cli_candidates('auto', which, lambda a: quotas[a]), ['claude'])
        self.assertEqual(pa.cli_candidates('copilot', which, lambda a: quotas[a]), ['copilot'], 'named: your call')
        self.assertEqual(pa.cli_candidates('auto', lambda n: None, lambda a: quotas[a]), [])
        self.assertEqual(pa.cli_candidates('auto', which, lambda a: (None, None)), ['claude', 'codex', 'copilot'])

    def test_the_commands_give_no_tools_and_keep_nothing(self):
        argv, out = pa.cli_command('claude', 'P', '/tmp/x')
        self.assertEqual(argv[:4], ['claude', '-p', '--tools', ''])
        self.assertIn('--no-session-persistence', argv)
        argv, out = pa.cli_command('codex', 'P', '/tmp/x')
        self.assertIn('read-only', argv)
        self.assertIn('--ephemeral', argv)
        self.assertEqual(out, '/tmp/x/answer.txt')
        argv, _ = pa.cli_command('copilot', 'P', '/tmp/x')
        self.assertEqual(argv[argv.index('--available-tools') + 1], '')
        self.assertNotIn('--allow-all-tools', argv)

    def test_a_planet_from_the_first_agent_that_answers(self):
        calls = []

        def run(argv, cwd, **kw):
            calls.append((argv[0], cwd))
            if argv[0] == 'codex':
                return SimpleNamespace(returncode=1, stdout='', stderr='boom')
            return SimpleNamespace(returncode=0, stdout='Here you go:\n' + self.answer + '\n', stderr='')
        planet, label = pa.cli('x', 'auto', run=run, which=lambda n: n,
                               usage=lambda a: (True, {'codex': 1.0, 'claude': 30.0, 'copilot': 50.0}[a]))
        self.assertEqual(planet['name'], 'Floréa')
        self.assertEqual(label, 'claude (CLI)')
        self.assertEqual([c[0] for c in calls], ['codex', 'claude'])
        self.assertTrue(all('cosmos-planet-' in c[1] and not Path(c[1]).exists() for c in calls), 'temp folders removed')

    def test_my_agents_falls_to_the_clis_without_a_hub(self):
        def no_hub(*a):
            raise RuntimeError('the Coordination plugin (hub_client.py) is not installed')
        out = pa.create('un mundo', engine='hub', hub_fn=no_hub, cli_fn=lambda t, a: (json.loads(self.answer), 'codex (CLI)'))
        self.assertEqual(out['engine'], 'codex (CLI)')
        # In auto the CLIs are only asked when allowed.
        out = pa.create('un mundo', engine='auto', hub_fn=no_hub, ollama_fn=lambda *a: (_ for _ in ()).throw(OSError()),
                        cli_fn=lambda t, a: (json.loads(self.answer), 'codex (CLI)'))
        self.assertEqual(out['engine'], 'offline')
        out = pa.create('un mundo', engine='auto', cli_on=True, hub_fn=no_hub,
                        cli_fn=lambda t, a: (json.loads(self.answer), 'codex (CLI)'))
        self.assertEqual(out['engine'], 'codex (CLI)')
