import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import system_probe as sp  # noqa: E402


class SystemProbeTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def test_ram_uses_available_memory(self):
        (self.root / 'meminfo').write_text('MemTotal: 1000 kB\nMemFree: 100 kB\nMemAvailable: 250 kB\n')
        self.assertEqual(sp.ram(self.root), 75.0)

    def test_cpu_from_two_samples(self):
        samples = iter(['cpu  100 0 100 800 0 0 0 0\n', 'cpu  150 0 150 900 0 0 0 0\n'])
        stat = self.root / 'stat'

        def fake_sleep(_):
            stat.write_text(next(samples))
        stat.write_text(next(samples))
        with mock.patch.object(sp.time, 'sleep', fake_sleep):
            self.assertEqual(sp.cpu(self.root), 50.0)

    def test_amd_counter_and_garbage(self):
        for i, v in enumerate(['37', 'nope']):
            d = self.root / f'card{i}' / 'device'
            d.mkdir(parents=True)
            (d / 'gpu_busy_percent').write_text(v)
        self.assertEqual(sp.amd(self.root), [{'usage': 37.0}])

    def test_disk_is_home_size_and_share_used(self):
        out = sp.disk('/x', usage=lambda path: (1000, 431, 569))
        self.assertEqual(out, {'used': 43.1, 'total': 1000})
        self.assertEqual(sp.disk('/x', usage=lambda path: (0, 0, 0))['used'], 0.0)

    def test_values_are_clamped(self):
        self.assertEqual(sp.clamp('140'), 100.0)
        self.assertEqual(sp.clamp(-3), 0.0)
        self.assertIsNone(sp.clamp('x'))

    def test_no_workbench_no_projects(self):
        self.assertEqual(sp.projects(self.root / 'missing.py'), [])

    def test_project_names_are_cleaned_and_bounded(self):
        probe = self.root / 'probe.py'
        names = ['<img src=x>Kua', 'a' * 90] + ['p%d' % i for i in range(20)]
        probe.write_text('import json\nprint(json.dumps({"projects": %s}))\n'
                         % json.dumps([{'name': n, 'path': '/secret'} for n in names]))
        out = sp.projects(probe)
        self.assertEqual(len(out), sp.MAX_PROJECTS)
        self.assertEqual(out[0], {'name': 'img srcxKua', 'id': 'secret'})
        self.assertEqual(len(out[1]['name']), 40)
        self.assertNotIn('/secret', json.dumps(out))

    def test_project_names_keep_punctuation_and_folder_id(self):
        probe = self.root / 'probe.py'
        rows = [{'name': 'Aldea · juego\u202e', 'path': '/home/u/Local/project/aldea-juego'},
                {'name': 'Sin carpeta', 'path': '/home/u/Local/project/../x y'}]
        probe.write_text('import json\nprint(json.dumps({"projects": %s}))\n' % json.dumps(rows))
        self.assertEqual(sp.projects(probe), [{'name': 'Aldea · juego', 'id': 'aldea-juego'},
                                              {'name': 'Sin carpeta'}])

    def test_snapshot_shape(self):
        with mock.patch.object(sp, 'cpu', return_value=10.0), mock.patch.object(sp, 'ram', return_value=20.0), \
                mock.patch.object(sp, 'nvidia', return_value=[]), mock.patch.object(sp, 'amd', return_value=[]), \
                mock.patch.object(sp, 'disk', return_value={'used': 50.0, 'total': 10}):
            self.assertEqual(sp.snapshot(), {'cpu': 10.0, 'ram': 20.0, 'gpus': [], 'disk': {'used': 50.0, 'total': 10}})
        with mock.patch.object(sp, 'cpu', return_value=10.0), mock.patch.object(sp, 'ram', return_value=20.0), \
                mock.patch.object(sp, 'nvidia', return_value=[]), mock.patch.object(sp, 'amd', return_value=[]), \
                mock.patch.object(sp, 'disk', side_effect=OSError):
            self.assertNotIn('disk', sp.snapshot())


if __name__ == '__main__':
    unittest.main()
