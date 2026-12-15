import json
import sys
import tempfile
import unittest
from datetime import datetime
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import fleet_probe  # noqa: E402


def iso(ts):
    return datetime.fromtimestamp(ts).astimezone().isoformat()


class FakeHub:
    def __init__(self, tasks, online=True):
        self.tasks = tasks
        self.online = online

    def snapshot(self):
        return {'status': 'ready', 'online': self.online, 'tasks': self.tasks}


class FleetProbeTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self.claude = root / 'claude'
        self.codex = root / 'codex'
        (self.claude / 'proj').mkdir(parents=True)
        (self.codex / '2026' / '11' / '11').mkdir(parents=True)
        self.copilot = root / 'copilot'
        (self.copilot / 's1').mkdir(parents=True)
        self.root = root
        self.patches = [
            mock.patch.object(fleet_probe, 'CACHE', root / 'cache' / 'fleet.json'),
            mock.patch.object(fleet_probe, 'CLAUDE_ROOT', self.claude),
            mock.patch.object(fleet_probe, 'CODEX_ROOT', self.codex),
            mock.patch.object(fleet_probe, 'HUB_CLIENT', root / 'missing.py'),
            mock.patch.object(fleet_probe, 'COPILOT_ROOT', self.copilot),
            mock.patch.object(fleet_probe, 'COORDINATION_USAGE', root / 'missing-usage.py'),
            mock.patch.object(fleet_probe, 'OMARCHY_USAGE', root / 'omarchy-usage'),
        ]
        for p in self.patches:
            p.start()
        self.now = datetime.now().replace(hour=12, minute=0, second=0, microsecond=0).timestamp()

    def tearDown(self):
        for p in self.patches:
            p.stop()
        self.tmp.cleanup()

    def write(self, path, records):
        with open(path, 'a') as handle:
            for record in records:
                handle.write(json.dumps(record) + '\n')

    def claude_assistant(self, ts, mid, inp=100, out=50, cache=10, cache_read=999999):
        return {'type': 'assistant', 'timestamp': iso(ts), 'message': {
            'id': mid, 'content': [{'type': 'text', 'text': 'SECRET ANSWER'}],
            'usage': {'input_tokens': inp, 'output_tokens': out,
                      'cache_creation_input_tokens': cache, 'cache_read_input_tokens': cache_read}}}

    def claude_prompt(self, ts, text='SECRET PROMPT'):
        return {'type': 'user', 'timestamp': iso(ts), 'message': {'content': text}}

    def project(self, name, nested=''):
        home = self.root / 'home'
        folder = home / 'Work' / name
        (folder / '.git').mkdir(parents=True, exist_ok=True)
        if nested:
            (folder / nested).mkdir(parents=True, exist_ok=True)
        return home, str(folder / nested) if nested else str(folder)

    def test_a_claude_turn_is_a_session_mission_to_its_project(self):
        home, cwd = self.project('aldea-juego', 'src/deep')
        fleet_probe._PROJECTS.clear()
        log = self.claude / 'proj' / 's.jsonl'
        prompt = dict(self.claude_prompt(self.now - 20), cwd=cwd)
        answer = dict(self.claude_assistant(self.now - 10, 'm1'), cwd=cwd)
        self.write(log, [prompt, answer])
        with mock.patch.object(fleet_probe, 'HOME', home):
            snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        self.assertEqual(len(snap['sessions']), 1)
        s = snap['sessions'][0]
        self.assertEqual((s['engine'], s['status'], s['workspace'], s['source']), ('claude', 'running', 'aldea-juego', 'session'))
        self.assertTrue(s['id'].startswith('session-') and str(log) not in json.dumps(snap))
        self.assertNotIn('deep', json.dumps(snap['sessions']))
        self.assertEqual(snap['projects'], ['aldea-juego'])
        self.assertTrue(snap['agents']['claude']['busy'])
        # Quiet for longer than CLAUDE_IDLE: the turn ends and flies home as a sortie.
        with mock.patch.object(fleet_probe, 'HOME', home):
            later = fleet_probe.snapshot(now=self.now + fleet_probe.CLAUDE_IDLE + 5, use_hub=False)
            gone = fleet_probe.snapshot(now=self.now + fleet_probe.SESSION_RECENT + 30, use_hub=False)
        self.assertEqual([(x['id'], x['status'], x.get('recent')) for x in later['sessions']], [(s['id'], 'completed', True)])
        self.assertEqual(gone['sessions'], [])

    def test_codex_and_copilot_sessions_from_their_turns(self):
        home, cwd = self.project('workbench-hub')
        fleet_probe._PROJECTS.clear()
        codex = self.codex / '2026' / '11' / '11' / 'r.jsonl'
        self.write(codex, [
            {'type': 'session_meta', 'timestamp': iso(self.now - 50), 'payload': {'cwd': cwd, 'source': 'cli'}},
            {'type': 'event_msg', 'timestamp': iso(self.now - 40), 'payload': {'type': 'task_started'}},
        ])
        copilot = self.copilot / 's1' / 'events.jsonl'
        self.write(copilot, [
            {'type': 'session.start', 'timestamp': iso(self.now - 50), 'data': {'context': {'cwd': str(home)}}},
            {'type': 'assistant.turn_start', 'timestamp': iso(self.now - 30), 'data': {}},
        ])
        with mock.patch.object(fleet_probe, 'HOME', home):
            snap = fleet_probe.snapshot(now=self.now, use_hub=False)
            by = {s['engine']: s for s in snap['sessions']}
            self.assertEqual(by['codex']['workspace'], 'workbench-hub')
            self.assertEqual(by['copilot']['workspace'], '', 'the home folder itself is no project')
            self.write(codex, [{'type': 'event_msg', 'timestamp': iso(self.now + 5), 'payload': {'type': 'task_complete'}}])
            done = fleet_probe.snapshot(now=self.now + 10, use_hub=False)
        by = {s['engine']: s for s in done['sessions']}
        self.assertEqual((by['codex']['status'], by['codex']['recent']), ('completed', True))
        self.assertEqual(by['copilot']['status'], 'running')

    def test_a_folder_read_before_comes_from_the_first_line(self):
        home, cwd = self.project('notas-py')
        fleet_probe._PROJECTS.clear()
        codex = self.codex / '2026' / '11' / '11' / 'old.jsonl'
        self.write(codex, [{'type': 'session_meta', 'timestamp': iso(self.now - 50), 'payload': {'cwd': cwd}}])
        with mock.patch.object(fleet_probe, 'HOME', home):
            fleet_probe.snapshot(now=self.now, use_hub=False)
            cache = json.loads(fleet_probe.CACHE.read_text())
            cache['folders'] = {}  # as a cache from before sessions existed
            fleet_probe.CACHE.write_text(json.dumps(cache))
            self.write(codex, [{'type': 'event_msg', 'timestamp': iso(self.now + 1), 'payload': {'type': 'task_started'}}])
            snap = fleet_probe.snapshot(now=self.now + 2, use_hub=False)
        self.assertEqual(snap['sessions'][0]['workspace'], 'notas-py')

    def test_project_names_never_leave_home_or_name_it(self):
        home = self.root / 'h'
        (home / 'a b').mkdir(parents=True)
        fleet_probe._PROJECTS.clear()
        self.assertIsNone(fleet_probe.project_of(str(home), home))
        self.assertIsNone(fleet_probe.project_of('/etc/secret', home))
        self.assertIsNone(fleet_probe.project_of(str(home / 'a b'), home))

    def test_claude_tokens_prompts_and_dedupe(self):
        log = self.claude / 'proj' / 's.jsonl'
        self.write(log, [
            self.claude_prompt(self.now - 30),
            self.claude_assistant(self.now - 29, 'm1'),
            self.claude_assistant(self.now - 29, 'm1'),  # streamed duplicate
            {'type': 'user', 'timestamp': iso(self.now - 28),
             'message': {'content': [{'type': 'tool_result', 'content': 'x'}]}},
            self.claude_assistant(self.now - 27, 'm2', 1, 1, 0),
        ])
        snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        claude = snap['agents']['claude']
        self.assertEqual(claude['tokens_today'], 160 + 2)
        self.assertEqual(claude['prompts_today'], 1)
        self.assertEqual(len(snap['events']), 1)
        self.assertEqual(snap['events'][0]['agent'], 'claude')

    def test_incremental_reads_only_new_lines(self):
        log = self.claude / 'proj' / 's.jsonl'
        self.write(log, [self.claude_assistant(self.now - 60, 'a')])
        fleet_probe.snapshot(now=self.now, use_hub=False)
        self.write(log, [self.claude_assistant(self.now - 5, 'b')])
        snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        self.assertEqual(snap['agents']['claude']['tokens_today'], 320)

    def test_yesterday_records_do_not_count(self):
        log = self.claude / 'proj' / 's.jsonl'
        self.write(log, [self.claude_assistant(self.now - 86400, 'old'), self.claude_prompt(self.now - 86400)])
        snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        self.assertEqual(snap['agents']['claude']['tokens_today'], 0)
        self.assertEqual(snap['agents']['claude']['prompts_today'], 0)

    def test_codex_counts_fresh_input_and_output(self):
        log = self.codex / '2026' / '11' / '11' / 'r.jsonl'
        self.write(log, [
            {'type': 'response_item', 'timestamp': iso(self.now - 11), 'payload': {
                'type': 'message', 'role': 'user', 'content': [{'type': 'input_text', 'text': '<environment_context>x'}]}},
            {'type': 'response_item', 'timestamp': iso(self.now - 10), 'payload': {
                'type': 'message', 'role': 'user', 'content': [{'type': 'input_text', 'text': 'SECRET'}]}},
            {'type': 'event_msg', 'timestamp': iso(self.now - 9), 'payload': {'type': 'token_count', 'info': {
                'last_token_usage': {'input_tokens': 1000, 'cached_input_tokens': 800, 'output_tokens': 40}}}},
        ])
        snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        self.assertEqual(snap['agents']['codex']['tokens_today'], 240)
        self.assertEqual(snap['agents']['codex']['prompts_today'], 1)

    def test_output_never_contains_message_text(self):
        log = self.claude / 'proj' / 's.jsonl'
        self.write(log, [self.claude_prompt(self.now - 3, '<img src=x> SECRET PROMPT'),
                         self.claude_assistant(self.now - 2, 'z')])
        hub = FakeHub([{'id': 'a' * 32, 'status': 'running', 'execution': 'claude',
                        'summary': 'SECRET SUMMARY', 'metrics': None}])
        out = json.dumps(fleet_probe.snapshot(now=self.now, hub_client=hub))
        self.assertNotIn('SECRET', out)
        self.assertNotIn('<img', out)

    def test_hub_tokens_count_once_and_skip_history(self):
        done = {'id': 'b' * 32, 'status': 'completed', 'execution': 'auto',
                'metrics': {'engine': 'copilot', 'elapsed_ms': 3000,
                            'external_tokens': {'input': 900, 'output': 100}, 'local_tokens': None}}
        # First run: already finished task is history.
        snap = fleet_probe.snapshot(now=self.now, hub_client=FakeHub([done]))
        self.assertEqual(snap['agents']['copilot']['tokens_today'], 0)
        task = snap['hub']['tasks'][0]
        self.assertEqual((task['engine'], task['tokens'], task['status']), ('copilot', 1000, 'completed'))
        # A task that finishes later counts once.
        new = dict(done, id='c' * 32)
        fleet_probe.snapshot(now=self.now, hub_client=FakeHub([new, done]))
        snap = fleet_probe.snapshot(now=self.now, hub_client=FakeHub([new, done]))
        self.assertEqual(snap['agents']['copilot']['tokens_today'], 1000)

    def test_workspaces_are_validated_aliases(self):
        class Hub(FakeHub):
            def snapshot(self):
                d = super().snapshot()
                d['workspaces'] = ['hub', '<b>x</b>', 'a' * 81, 'work_bench-2']
                return d
        hub = Hub([{'id': 'd' * 32, 'status': 'running', 'execution': 'codex', 'workspace': '<img src=x>'},
                   {'id': 'e' * 32, 'status': 'queued', 'execution': 'codex', 'workspace': 'hub'}])
        snap = fleet_probe.snapshot(now=self.now, hub_client=hub)
        self.assertEqual(snap['hub']['workspaces'], ['hub', 'work_bench-2'])
        self.assertEqual([t['workspace'] for t in snap['hub']['tasks']], ['', 'hub'])

    def test_broken_hub_reports_unavailable(self):
        class Broken:
            def snapshot(self):
                raise ValueError('boom')
        snap = fleet_probe.snapshot(now=self.now, hub_client=Broken())
        self.assertEqual(snap['hub'], {'online': False, 'status': 'unavailable', 'tasks': [], 'workspaces': []})

    def test_no_coordination_plugin_is_no_hub_not_an_outage(self):
        snap = fleet_probe.snapshot(now=self.now)
        self.assertEqual(snap['hub'], {'online': False, 'status': 'missing', 'tasks': [], 'workspaces': []})

    def test_garbage_lines_and_huge_numbers_are_ignored(self):
        log = self.claude / 'proj' / 's.jsonl'
        with open(log, 'w') as handle:
            handle.write('not json\n{"type": "assistant"}\n')
        self.write(log, [self.claude_assistant(self.now - 1, 'h', inp=10 ** 12, out=-5, cache='x')])
        snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        self.assertEqual(snap['agents']['claude']['tokens_today'], 0)

    def codex_log(self, records):
        log = self.codex / '2026' / '11' / '11' / 'r.jsonl'
        self.write(log, records)
        return log

    def codex_event(self, ts, payload):
        return {'type': 'event_msg', 'timestamp': iso(ts), 'payload': payload}

    def codex_user(self, ts, text):
        return {'type': 'response_item', 'timestamp': iso(ts), 'payload': {
            'type': 'message', 'role': 'user', 'content': [{'type': 'input_text', 'text': text}]}}

    def codex_usage(self, ts, inp=100, cached=0, out=10, limits=None):
        return self.codex_event(ts, {'type': 'token_count', 'rate_limits': limits, 'info': {
            'last_token_usage': {'input_tokens': inp, 'cached_input_tokens': cached, 'output_tokens': out}}})

    def test_codex_subagent_and_preamble_are_not_prompts(self):
        self.codex_log([
            {'type': 'session_meta', 'timestamp': iso(self.now - 50), 'payload': {'source': 'cli'}},
            self.codex_user(self.now - 49, '# AGENTS.md instructions for /x SECRET'),
            self.codex_user(self.now - 48, 'SECRET typed'),
        ])
        sub = self.codex / '2026' / '11' / '11' / 'guardian.jsonl'
        self.write(sub, [
            {'type': 'session_meta', 'timestamp': iso(self.now - 40), 'payload': {'source': {'subagent': {'other': 'guardian'}}}},
            self.codex_usage(self.now - 40, 5000, 0, 0),  # replay of the parent's last usage
            self.codex_user(self.now - 39, 'SECRET review this'),
            self.codex_usage(self.now - 30, 300, 100, 20),
        ])
        snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        codex = snap['agents']['codex']
        self.assertEqual(codex['prompts_today'], 1)
        self.assertEqual(codex['tokens_today'], 220)
        self.assertNotIn('SECRET', json.dumps(snap))

    def test_codex_plan_limits_size_fuel(self):
        limits = {'primary': {'used_percent': 12.0, 'window_minutes': 300, 'resets_at': self.now + 600},
                  'secondary': {'used_percent': 51.0, 'window_minutes': 10080, 'resets_at': self.now + 86400}}
        self.codex_log([self.codex_usage(self.now - 20, limits=limits)])
        snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        self.assertEqual(snap['agents']['codex']['limit_used'], 51.0)
        self.assertNotIn('limit_used', snap['agents']['claude'])
        # A window that already reset no longer counts.
        snap = fleet_probe.snapshot(now=self.now + 90000, use_hub=False)
        self.assertEqual(snap['agents']['codex'].get('limit_used'), 0.0)

    def test_open_codex_turn_is_busy_until_it_ends(self):
        self.codex_log([self.codex_event(self.now - 600, {'type': 'task_started'}),
                        self.codex_user(self.now - 599, 'go')])
        snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        self.assertTrue(snap['agents']['codex']['busy'])
        self.assertLess(snap['agents']['codex']['last_activity'], self.now - 500)
        self.codex_log([self.codex_event(self.now - 1, {'type': 'task_complete'})])
        snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        self.assertFalse(snap['agents']['codex']['busy'])

    def test_ollama_journal_counts_numbers_only(self):
        t = self.now - 100
        lines = [
            '%.6f host ollama[1]: <|im_start|>user' % t,
            '%.6f host ollama[1]: SECRET PROMPT eval time = 5 ms / 999 tokens' % t,
            '%.6f host ollama[1]: slot launch_slot_: id  0 | task 0 | processing task, is_child = 0' % t,
            '%.6f host ollama[1]: slot print_timing: id  0 | task 0 | prompt eval time =     340.01 ms /   199 tokens (x)' % (t + 2),
            '%.6f host ollama[1]: slot print_timing: id  0 | task 0 |        eval time =    2122.35 ms /    92 tokens (x)' % (t + 2),
            '%.6f host ollama[1]: slot print_timing: id  0 | task 0 |       total time =    2462.36 ms /   291 tokens' % (t + 2),
            '%.6f host ollama[1]: slot      release: id  0 | task 0 | stop processing: n_tokens = 290, truncated = 0' % (t + 2),
            '-- cursor: s=abc',
        ]
        calls = []

        def reader(unit, cursor, since):
            calls.append((unit, cursor))
            return (lines if cursor is None else []), 's=abc'
        snap = fleet_probe.snapshot(now=self.now, use_hub=False, ollama_unit='workbench-ollama', journal_reader=reader)
        local = snap['agents']['local']
        self.assertEqual((local['tokens_today'], local['prompts_today']), (291, 1))
        self.assertFalse(local['busy'])
        self.assertEqual(snap['events'][-1]['agent'], 'local')
        snap = fleet_probe.snapshot(now=self.now, use_hub=False, ollama_unit='workbench-ollama', journal_reader=reader)
        self.assertEqual(snap['agents']['local']['tokens_today'], 291)
        self.assertEqual(calls, [('workbench-ollama', None), ('workbench-ollama', 's=abc')])
        self.assertNotIn('SECRET', json.dumps(snap))
        self.assertNotIn('im_start', fleet_probe.CACHE.read_text())

    def test_ollama_generation_in_progress_is_busy(self):
        line = '%.6f h o[1]: slot launch_slot_: id  0 | task 3 | processing task, is_child = 0' % (self.now - 5)
        snap = fleet_probe.snapshot(now=self.now, use_hub=False, ollama_unit='u',
                                    journal_reader=lambda *a: ([line], 'c'))
        self.assertTrue(snap['agents']['local']['busy'])

    def test_quick_hub_task_is_flagged_recent_once(self):
        queued = {'id': 'f' * 32, 'status': 'queued', 'execution': 'local', 'metrics': None}
        fleet_probe.snapshot(now=self.now, hub_client=FakeHub([queued]))
        done = dict(queued, status='completed', metrics={'engine': 'local', 'elapsed_ms': 900,
                                                         'local_tokens': {'input': 200, 'output': 50}})
        snap = fleet_probe.snapshot(now=self.now + 10, hub_client=FakeHub([done]))
        self.assertTrue(snap['hub']['tasks'][0]['recent'])
        self.assertEqual(snap['agents']['local']['tokens_today'], 250)
        snap = fleet_probe.snapshot(now=self.now + 20, hub_client=FakeHub([done]))
        self.assertNotIn('recent', snap['hub']['tasks'][0])

    def test_finished_after_a_long_gap_is_not_recent(self):
        fleet_probe.snapshot(now=self.now, hub_client=FakeHub([]))
        done = {'id': '1' * 32, 'status': 'completed', 'execution': 'codex', 'metrics': None}
        snap = fleet_probe.snapshot(now=self.now + 3600, hub_client=FakeHub([done]))
        self.assertNotIn('recent', snap['hub']['tasks'][0])

    def test_local_hub_tokens_not_doubled_with_ollama_journal(self):
        fleet_probe.snapshot(now=self.now, hub_client=FakeHub([]), ollama_unit='u', journal_reader=lambda *a: ([], None))
        done = {'id': '2' * 32, 'status': 'completed', 'execution': 'auto',
                'metrics': {'engine': 'none', 'elapsed_ms': 90, 'local_tokens': {'input': 70, 'output': 5}}}
        snap = fleet_probe.snapshot(now=self.now + 5, hub_client=FakeHub([done]), ollama_unit='u',
                                    journal_reader=lambda *a: ([], None))
        task = snap['hub']['tasks'][0]
        self.assertEqual((task['engine'], task['recent']), ('local', True))
        self.assertEqual(snap['agents']['local']['tokens_today'], 0)
        self.assertEqual(snap['agents']['local']['last_activity'], self.now + 5)

    def copilot_event(self, ts, kind, data):
        return {'type': kind, 'timestamp': iso(ts), 'data': data, 'id': 'x'}

    def test_copilot_logs_without_coordination(self):
        log = self.copilot / 's1' / 'events.jsonl'
        self.write(log, [
            self.copilot_event(self.now - 60, 'user.message', {'content': 'SECRET PROMPT', 'source': None}),
            self.copilot_event(self.now - 60, 'user.message', {'content': 'SECRET', 'source': 'agent-1'}),
            self.copilot_event(self.now - 59, 'assistant.turn_start', {'turnId': '0'}),
            self.copilot_event(self.now - 58, 'session.usage_record', {'usage': {
                'model': 'claude-sonnet-5.5', 'inputTokens': 41071, 'cacheReadTokens': 39073,
                'outputTokens': 164, 'cost': 1.0, 'initiator': 'user'}}),
        ])
        snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        copilot = snap['agents']['copilot']
        self.assertEqual((copilot['tokens_today'], copilot['prompts_today']), (1998 + 164, 1))
        self.assertTrue(copilot['busy'])
        self.assertNotIn('SECRET', json.dumps(snap) + fleet_probe.CACHE.read_text())
        self.write(log, [self.copilot_event(self.now - 1, 'assistant.turn_end', {'turnId': '0'})])
        self.assertFalse(fleet_probe.snapshot(now=self.now, use_hub=False)['agents']['copilot']['busy'])

    STUB_USAGE = '''
DEFAULT_UNIT = 'workbench-ollama'
calls = []
def snapshot(now=None, ollama_unit=None, use_hub=True, hub_client=None):
    calls.append((ollama_unit, use_hub, hub_client.snapshot()['status'] if hub_client else None))
    return {'agents': {
        'claude': {'tokens': 4000, 'prompts': 3, 'last_activity': now - 10, 'busy': False},
        'codex': {'tokens': 900, 'prompts': 1, 'last_activity': None, 'busy': True, 'limit_used': 54.0},
        'copilot': {'tokens': 300, 'prompts': 2, 'last_activity': now - 5, 'busy': False, 'premium_requests': 2.0},
        'local': {'tokens': 600, 'prompts': 7, 'last_activity': now - 1, 'busy': True}},
        'models': [{'agent': 'local', 'model': 'qwen2.5vl:7b', 'tokens': 600},
                   {'agent': 'codex', 'model': 'hub', 'tokens': 900}],
        'events': [{'agent': 'local', 'at': now - 1, 'tokens': 50}, {'agent': 'local', 'at': now - 9999, 'tokens': 1}]}
'''

    def install_usage(self, source):
        path = self.root / 'usage.py'
        path.write_text(source)
        return mock.patch.object(fleet_probe, 'COORDINATION_USAGE', path)

    def test_uses_coordination_usage_when_installed(self):
        # Logs here are ignored: Coordination's numbers win.
        self.write(self.claude / 'proj' / 's.jsonl', [self.claude_assistant(self.now - 2, 'z')])
        hub = FakeHub([{'id': 'a' * 32, 'status': 'running', 'execution': 'codex', 'metrics': None}])
        with self.install_usage(self.STUB_USAGE):
            module = fleet_probe.load_usage()
            snap = fleet_probe.snapshot(now=self.now, hub_client=hub, usage_module=module)
        self.assertEqual(snap['source'], 'coordination')
        self.assertEqual(set(snap['agents']), set(fleet_probe.AGENTS))
        self.assertEqual(snap['agents']['claude'], {'tokens_today': 4000, 'prompts_today': 3,
                                                    'last_activity': self.now - 10, 'busy': False})
        self.assertEqual(snap['agents']['codex']['limit_used'], 54.0)
        self.assertTrue(snap['agents']['local']['busy'])
        # Passengers: today's models ride in each agent's ship.
        self.assertEqual(snap['agents']['local']['models'], [{'model': 'qwen2.5vl:7b', 'tokens': 600}])
        self.assertNotIn('models', snap['agents']['codex'])
        self.assertEqual(snap['events'], [{'agent': 'local', 'at': self.now - 1, 'tokens': 50}])
        self.assertEqual(snap['hub']['tasks'][0]['engine'], 'codex')
        # Cosmos' unset ollamaJournal defers to Coordination's default unit; one Hub request is shared.
        self.assertEqual(module.calls, [('workbench-ollama', True, 'ready')])

    def test_falls_back_to_own_logs_when_usage_fails(self):
        self.write(self.claude / 'proj' / 's.jsonl', [self.claude_assistant(self.now - 2, 'z')])
        with self.install_usage('def snapshot(**kwargs):\n    raise RuntimeError("boom")\n'):
            snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        self.assertNotIn('source', snap)
        self.assertEqual(snap['agents']['claude']['tokens_today'], 160)
        with self.install_usage('this is not python ('):
            self.assertIsNone(fleet_probe.load_usage())

    def test_without_coordination_keeps_own_path(self):
        self.assertIsNone(fleet_probe.load_usage())
        self.write(self.claude / 'proj' / 's.jsonl', [self.claude_assistant(self.now - 2, 'z')])
        snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        self.assertNotIn('source', snap)
        self.assertEqual(snap['agents']['claude']['tokens_today'], 160)

    def quota(self, agent, **fields):
        directory = self.root / 'omarchy-usage'
        directory.mkdir(exist_ok=True)
        value = {'schemaVersion': 1, 'id': agent, 'accountName': 'someone@example.com', 'tierLabel': 'Max 5x',
                 'authHelpText': '', 'limitsStale': False, 'limitsFetchedAt': int((self.now - 60) * 1000),
                 'limits': [{'label': 'Session (5-hour)', 'percent': 0.25, 'resetsAt': iso(self.now + 3600)},
                            {'label': 'Weekly (7-day)', 'percent': 0.09, 'resetsAt': iso(self.now + 86400)}]}
        value.update(fields)
        (directory / (agent + '.json')).write_text(json.dumps(value))

    def test_omarchy_agents_quota_sizes_fuel_like_the_hub(self):
        self.quota('claude')
        self.quota('copilot', limits=[{'label': 'Monthly allowance', 'percent': 0.69, 'resetsAt': iso(self.now + 86400)}],
                   tierLabel='Pro+')
        snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        claude = snap['agents']['claude']
        self.assertEqual(claude['limit_used'], 25.0)
        self.assertEqual(claude['limit_window'], 'Session (5-hour)')
        self.assertEqual(claude['limit_source'], 'omarchy')
        self.assertEqual(claude['limit_tier'], 'Max 5x')
        self.assertEqual(claude['limit_resets'], round(self.now + 3600))
        self.assertEqual(snap['agents']['copilot']['limit_used'], 69.0)
        self.assertNotIn('limit_used', snap['agents']['local'])
        self.assertNotIn('someone@example.com', json.dumps(snap))

    def test_omarchy_quota_overrides_codex_logs_and_coordination(self):
        self.quota('codex', limits=[{'label': '5h window', 'percent': 0.03, 'resetsAt': iso(self.now + 600)}])
        with self.install_usage(self.STUB_USAGE):
            snap = fleet_probe.snapshot(now=self.now, use_hub=False, usage_module=fleet_probe.load_usage())
        self.assertEqual(snap['agents']['codex']['limit_used'], 3.0)

    def test_omarchy_quota_rules(self):
        self.quota('claude', limits=[{'label': 'Session (5-hour)', 'percent': 0.9, 'resetsAt': iso(self.now - 5)},
                                     {'label': 'Weekly (7-day)', 'percent': 0.4, 'resetsAt': iso(self.now + 5)}])
        self.assertEqual(fleet_probe.omarchy_quota('claude', self.now)['used'], 40.0)  # reset window counts 0
        self.quota('claude', limitsFetchedAt=int((self.now - 3600) * 1000))
        self.assertIsNone(fleet_probe.omarchy_quota('claude', self.now))  # stale
        self.quota('claude', limitsStale=True)
        self.assertIsNone(fleet_probe.omarchy_quota('claude', self.now))
        self.quota('claude', schemaVersion=2)
        self.assertIsNone(fleet_probe.omarchy_quota('claude', self.now))
        self.quota('claude', limits=[{'label': 'x', 'percent': 'lots'}])
        self.assertIsNone(fleet_probe.omarchy_quota('claude', self.now))
        self.quota('claude', authHelpText='Run claude login')
        self.assertEqual(fleet_probe.omarchy_quota('claude', self.now), {'login': True})
        snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        self.assertTrue(snap['agents']['claude']['login'])
        self.assertNotIn('limit_used', snap['agents']['claude'])
        self.assertIsNone(fleet_probe.omarchy_quota('missing', self.now))

    def test_roster_lists_omarchy_agents_beyond_the_core(self):
        self.quota('claude')
        self.quota('agy', name='Gemini', ready=True, limits=[], todayPrompts=0, todayTotalTokens=0)
        self.quota('cursor', name='Cursor', ready=False, limits=[], todayPrompts=0, todayTotalTokens=0)
        self.quota('grok', name='Grok', ready=True, limits=[], todayPrompts=2, todayTotalTokens=500)
        self.quota('bad id', name='x')
        directory = self.root / 'omarchy-usage'
        (directory / 'zai.json').write_text(json.dumps({'schemaVersion': 1, 'id': 'other'}))
        snap = fleet_probe.snapshot(now=self.now, use_hub=False)
        # Signed in or used today only: Cursor, neither, gets no hangar.
        self.assertEqual(snap['roster'], [{'id': 'agy', 'name': 'Gemini', 'ready': True},
                                          {'id': 'grok', 'name': 'Grok', 'ready': True}])
        self.assertNotIn('cursor', snap['agents'])
        self.assertEqual(snap['agents']['grok']['tokens_today'], 500)
        self.assertIsNone(snap['agents']['grok']['last_activity'])  # first look: no news yet
        self.assertNotIn('someone@example.com', json.dumps(snap))
        # More prompts later today: activity and a scout.
        self.quota('grok', name='Grok', ready=True, limits=[], todayPrompts=3, todayTotalTokens=900)
        snap = fleet_probe.snapshot(now=self.now + 30, use_hub=False)
        self.assertEqual(snap['agents']['grok']['last_activity'], self.now + 30)
        self.assertIn({'agent': 'grok', 'at': self.now + 30, 'tokens': 400}, snap['events'])
        # Gone from omarchy.agents: gone from the roster and the cache.
        (directory / 'grok.json').unlink()
        snap = fleet_probe.snapshot(now=self.now + 60, use_hub=False)
        self.assertEqual([r['id'] for r in snap['roster']], ['agy'])
        self.assertNotIn('grok', json.loads(fleet_probe.CACHE.read_text())['roster'])
        # Cursor starts being used: it appears, with a scout.
        self.quota('cursor', name='Cursor', ready=False, limits=[], todayPrompts=1, todayTotalTokens=40)
        snap = fleet_probe.snapshot(now=self.now + 90, use_hub=False)
        self.assertIn({'id': 'cursor', 'name': 'Cursor', 'ready': False}, snap['roster'])
        self.assertEqual(snap['agents']['cursor']['last_activity'], self.now + 90)

    def test_all_agents_adds_installed_clis(self):
        self.quota('agy', name='Gemini', ready=False, limits=[], todayPrompts=0, todayTotalTokens=0)
        with mock.patch.object(fleet_probe, 'cli_agents', return_value=[('claude', 'Claude Code'), ('aider', 'Aider'),
                                                                         ('agy', 'Gemini')]):
            snap = fleet_probe.snapshot(now=self.now, use_hub=False)
            self.assertEqual(snap['roster'], [])  # only active ones by default
            snap = fleet_probe.snapshot(now=self.now + 10, use_hub=False, all_agents=True)
        self.assertEqual(snap['roster'], [{'id': 'agy', 'name': 'Gemini', 'ready': False},
                                          {'id': 'aider', 'name': 'Aider', 'ready': False}])
        self.assertEqual(snap['agents']['aider']['tokens_today'], 0)

    def test_agents_detect_catalogue_loads(self):
        self.assertTrue(all(isinstance(a, str) and isinstance(n, str) for a, n in fleet_probe.cli_agents()))

    def test_roster_with_coordination_usage(self):
        self.quota('kimi', name='Kimi', ready=True, limits=[])
        with self.install_usage(self.STUB_USAGE):
            snap = fleet_probe.snapshot(now=self.now, use_hub=False, usage_module=fleet_probe.load_usage())
        self.assertEqual(snap['roster'], [{'id': 'kimi', 'name': 'Kimi', 'ready': True}])
        self.assertIn('kimi', snap['agents'])

    def test_cli_rejects_option_like_unit(self):
        self.assertFalse(fleet_probe.UNIT.fullmatch('--since=x'))
        self.assertTrue(fleet_probe.UNIT.fullmatch('system:ollama'))


if __name__ == '__main__':
    unittest.main()
