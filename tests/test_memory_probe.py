import json
import os
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import memory_probe  # noqa: E402

NOW = 1_800_000_000.0


class MemoryProbeTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        base = Path(self.temp.name)
        self.root = base / 'project'
        self.coord = base / 'coordination'
        self.registry = base / 'memory.json'
        self.cache = base / 'cache.json'
        self.sizes = base / 'sizes.json'
        self.coord.mkdir()
        for folder, meta in [('omarchy-cosmos', {'name': 'Cosmos'}),
                             ('asturion', {'name': 'Asturion TUI', 'status': 'active'}),
                             ('workbench-hub', {'name': 'Workbench Hub', 'tags': ['plugin']}),
                             ('microdrama', {'name': 'Microdrama', 'status': 'paused'}),
                             ('aldea-juego', {'name': 'Aldea · juego‮', 'status': 'bogus'})]:
            (self.root / folder / 'agentes').mkdir(parents=True)
            (self.root / folder / '.project.json').write_text(json.dumps(meta), encoding='utf-8')
        self.doc('omarchy-cosmos', '[claude]revision.md')
        self.doc('workbench-hub', '[codex]fase-1.md')
        self.doc('workbench-hub', '[codex]fase-2.md')
        self.doc('workbench-hub', 'ORQUESTADOR.md')  # no [agent] prefix: not a document of the memory
        self.helpers(usage={'models': [
            {'agent': 'claude', 'model': 'claude-opus-5-5', 'tokens': 900},
            {'agent': 'claude', 'model': 'hub', 'tokens': 5000},  # Hub tasks' placeholder
            {'agent': 'codex', 'model': 'gpt-6.2-sol', 'tokens': 50},
            {'agent': 'local', 'model': 'qwen3:4b', 'tokens': 10},
            {'agent': 'local', 'model': 'qwen3:8b', 'tokens': 90}]},
            reports={'reports': []}, hub={'tasks': [], 'workspaces': []})

    def doc(self, project, name, text='# Nota\n'):
        path = self.root / project / 'agentes' / name
        path.write_text(text, encoding='utf-8')
        return path

    def helpers(self, usage, reports, hub):
        for script, data in [('usage.py', usage), ('coordination.py', reports), ('hub_client.py', hub)]:
            (self.coord / script).write_text(
                'import json, sys\nprint(json.dumps(%r))\n' % (data,), encoding='utf-8')

    def write_sizes(self, at=NOW, **projects):
        self.sizes.write_text(json.dumps({'at': at, 'projects': projects}), encoding='utf-8')

    def args(self, now=NOW, **flags):
        values = dict(projects_root=self.root, coordination=self.coord, registry=self.registry, cache=self.cache,
                      sizes=self.sizes, no_hub=False, no_measure=True, measure=False, now=now)
        values.update(flags)
        return memory_probe.argparse.Namespace(**values)

    def probe(self, now=NOW, **flags):
        return memory_probe.build(self.args(now, **flags), now)

    def by_id(self, snap):
        return {p['id']: p for p in snap['projects']}

    def test_cities_grow_with_documents_and_gigabytes(self):
        self.write_sizes(**{'microdrama': {'bytes': 40 * 1024 ** 3, 'language': 'python'},
                            'asturion': {'bytes': 30 * 1024 ** 2, 'language': 'go'}})
        snap = self.probe()
        projects = self.by_id(snap)
        self.assertEqual(projects['workbench-hub']['docs'], 2)
        self.assertEqual(projects['microdrama']['gb'], 40.0)
        self.assertEqual(projects['asturion']['language'], 'go')
        self.assertEqual(snap['planet']['docs'], 3)
        self.assertAlmostEqual(snap['planet']['gb'], 40.029, places=2)
        self.assertEqual(snap['planet']['cities'], 4)  # microdrama, asturion, two with documents
        self.assertNotIn('# Nota', json.dumps(snap))

    def test_moon_or_satellite_by_size_and_status_from_config(self):
        self.write_sizes(**{'microdrama': {'bytes': 40 * 1024 ** 3, 'language': 'python'},
                            'asturion': {'bytes': 30 * 1024 ** 2, 'language': 'go'}})
        projects = self.by_id(self.probe())
        self.assertEqual(projects['microdrama']['form'], 'moon')
        self.assertEqual(projects['asturion']['form'], 'satellite')
        self.assertEqual(projects['microdrama']['status'], 'paused')
        self.assertEqual(projects['aldea-juego']['status'], 'active')  # unknown status falls back
        self.assertEqual(projects['aldea-juego']['name'], 'Aldea · juego')
        self.assertEqual(projects['workbench-hub']['tags'], ['plugin'])

    def test_importance_orders_projects(self):
        self.helpers(usage={}, reports={'reports': [
            {'agent': 'claude', 'status': 'running', 'stale': False,
             'document': 'asturion/agentes/[claude]plan.md'}]}, hub={'tasks': [], 'workspaces': []})
        snap = self.probe()
        order = [p['id'] for p in snap['projects']]
        self.assertEqual(order[0], 'asturion')  # someone is working there
        self.assertTrue(self.by_id(snap)['asturion']['working'])
        self.assertLess(order.index('workbench-hub'), order.index('microdrama'))  # docs beat a paused project

    def test_crew_lists_each_agents_models_by_use(self):
        crew = self.probe()['crew']
        self.assertEqual([m['model'] for m in crew['local']], ['qwen3:8b', 'qwen3:4b'])
        self.assertEqual(crew['claude'], [{'model': 'claude-opus-5-5', 'tokens': 900}])

    def test_new_and_changed_documents_send_capsules_once(self):
        self.probe()
        changed = self.doc('omarchy-cosmos', '[claude]revision.md', '# Nota\nmás\n')
        os.utime(changed, (NOW + 5, NOW + 5))
        self.doc('asturion', '[local]prueba.md')
        writes = self.probe(NOW + 10)['transfers']
        self.assertEqual(sorted((w['project'], w['revision']) for w in writes),
                         [('asturion', False), ('omarchy-cosmos', True)])
        again = self.probe(NOW + 20)['transfers']
        self.assertEqual([w['id'] for w in again], [w['id'] for w in writes])

    def test_registered_reads_become_rockets(self):
        self.probe()
        ident = memory_probe.memory_id('omarchy-cosmos/agentes/[claude]revision.md')
        self.registry.write_text(json.dumps({'memories': [], 'transfers': [
            {'id': 'r1', 'kind': 'read', 'memory': ident, 'project': 'asturion', 'at': NOW + 1, 'agent': 'local'},
            {'id': 'r2', 'kind': 'read', 'memory': 'unknown', 'project': 'asturion', 'at': NOW + 2},
            {'id': 'r3', 'kind': 'read', 'memory': ident, 'project': '../etc', 'at': NOW + 3}]}),
            encoding='utf-8')
        snap = self.probe(NOW + 5)
        self.assertEqual([(t['id'], t['project']) for t in snap['transfers']], [('r1', 'asturion')])

    def test_hub_aliases_resolve_to_folders(self):
        self.helpers(usage={}, reports={'reports': []},
                     hub={'tasks': [{'id': 'a' * 32, 'status': 'running', 'workspace': 'hub'}],
                          'workspaces': ['asturion', 'hub', 'lab']})
        projects = self.by_id(self.probe())
        self.assertEqual(projects['workbench-hub']['aliases'], ['hub'])
        self.assertTrue(projects['workbench-hub']['working'])
        self.assertEqual(projects['asturion']['aliases'], ['asturion'])

    def test_alias_resolution(self):
        folders = {'asturion': '', 'workbench-hub': '', 'omarchy-workbench': '', 'omarchy-cosmos': '',
                   'omarchy-cosmos-theme': ''}
        self.assertEqual(memory_probe.resolve_alias('asturion', folders), 'asturion')
        self.assertEqual(memory_probe.resolve_alias('hub', folders), 'workbench-hub')
        self.assertEqual(memory_probe.resolve_alias('cosmos', folders), 'omarchy-cosmos')
        self.assertIsNone(memory_probe.resolve_alias('theme', {'a-theme': '', 'b-theme': ''}))
        self.assertIsNone(memory_probe.resolve_alias('../x', folders))

    def test_measure_sizes_and_language_without_git_or_symlinks(self):
        project = self.root / 'asturion'
        (project / 'cmd').mkdir()
        (project / 'cmd' / 'main.go').write_bytes(b'x' * 5000)
        (project / 'tool.py').write_bytes(b'x' * 1000)
        (project / '.git').mkdir()
        (project / '.git' / 'pack').write_bytes(b'x' * 100000)
        (project / 'node_modules').mkdir()
        (project / 'node_modules' / 'big.js').write_bytes(b'x' * 50000)  # counts in GB, not in language
        outside = Path(self.temp.name) / 'outside.bin'
        outside.write_bytes(b'x' * 70000)
        (project / 'link.bin').symlink_to(outside)
        memory_probe.measure(self.root, self.sizes)
        measured = json.loads(self.sizes.read_text())['projects']['asturion']
        self.assertEqual(measured['language'], 'go')
        self.assertGreaterEqual(measured['bytes'], 56000)
        self.assertLess(measured['bytes'], 100000)  # neither .git nor the symlink target

    def test_old_measurement_starts_one_detached_run(self):
        self.write_sizes(at=NOW - 3600)
        calls = []
        original = memory_probe.spawn
        memory_probe.spawn = calls.append
        try:
            self.probe(no_measure=False)
            self.probe(no_measure=False)  # the lock prevents a second run
        finally:
            memory_probe.spawn = original
        self.assertEqual(len(calls), 1)
        self.assertIn('--measure', calls[0])
        self.assertEqual(calls[0][calls[0].index('--sizes') + 1], str(self.sizes))

    def test_symlinked_documents_and_projects_are_ignored(self):
        outside = Path(self.temp.name) / 'secret.md'
        outside.write_text('secret', encoding='utf-8')
        (self.root / 'asturion' / 'agentes' / '[claude]link.md').symlink_to(outside)
        (self.root / 'linked').symlink_to(self.root / 'omarchy-cosmos')
        snap = self.probe()
        self.assertNotIn('asturion/agentes/[claude]link.md', {m['document'] for m in snap['memories']})
        self.assertNotIn('linked', self.by_id(snap))

    def test_missing_helpers_and_measurement_still_work(self):
        for script in self.coord.iterdir():
            script.unlink()
        snap = self.probe()
        self.assertFalse(snap['planet']['measured'])
        self.assertEqual(snap['crew'], {})
        self.assertEqual(snap['planet']['docs'], 3)


if __name__ == '__main__':
    unittest.main()
