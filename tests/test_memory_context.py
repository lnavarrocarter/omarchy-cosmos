import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

TOOL = Path(__file__).resolve().parents[1] / "tools" / "memory-context.py"


class MemoryContextTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.snapshot = self.root / "memory.json"
        self.relative = "cosmos/agentes/[codex]render.md"
        self.document = self.root / self.relative
        self.document.parent.mkdir(parents=True)
        self.document.write_text(
            "# Registro\n## Render C#\nVer [prueba](prueba.md).\n"
            "```md\n## Ejemplo\n```\n## Otro tema\nOmitido.\n", encoding="utf-8"
        )

    def cli(self, *args, check=True):
        return subprocess.run(
            [sys.executable, str(TOOL), "--projects-root", str(self.root),
             "--snapshot", str(self.snapshot), *args],
            check=check, capture_output=True, text=True,
        )

    def data(self):
        return json.loads(self.snapshot.read_text(encoding="utf-8"))

    def test_publish_and_read_across_models(self):
        self.cli("start", "render", "qwen", "cosmos", "--preset", "ocean")
        self.assertEqual(self.data()["memories"], [])
        memory = self.cli("publish", "render", self.relative, "Render C#").stdout.strip()
        self.cli("publish", "render", self.relative, "Render C#")
        self.cli("start", "studio", "other", "studio", "--preset", "forge")
        text = self.cli("read", "studio", memory).stdout
        self.assertIn("Ver [prueba](prueba.md).", text)
        self.assertIn("## Ejemplo", text)
        self.assertNotIn("Omitido", text)
        self.cli("end", "render")
        data = self.data()
        self.assertEqual([r["kind"] for r in data["transfers"]], ["write", "read"])
        self.assertEqual(data["transfers"][1]["project"], "studio")
        self.assertEqual(data["memories"][0]["model"], "qwen")
        self.assertNotIn("Ver [prueba]", self.snapshot.read_text(encoding="utf-8"))
        self.assertEqual([r["id"] for r in data["agents"]], ["studio"])

    def test_revisions_preserve_identity_and_reject_stale_reads(self):
        self.cli("start", "render", "qwen", "cosmos")
        memory = self.cli("publish", "render", self.relative, "Render C#").stdout.strip()
        self.document.write_text("## Render C#\nNueva decisión.", encoding="utf-8")
        self.assertEqual(self.cli("read", "render", memory, check=False).returncode, 1)
        updated = self.cli("publish", "render", self.relative, "Render C#").stdout.strip()
        self.assertEqual(memory, updated)
        self.assertTrue(self.data()["transfers"][-1]["revision"])

    def test_rejects_symlinks_outside_shared_project_directory(self):
        self.cli("start", "render", "qwen", "cosmos")
        outside = self.root / "private.md"
        outside.write_text("## Private\n", encoding="utf-8")
        (self.document.parent / "outside.md").symlink_to(outside)
        result = self.cli("publish", "render", "cosmos/agentes/outside.md", "Private", check=False)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(self.data()["memories"], [])


    def test_publish_records_author_and_times(self):
        self.cli("start", "render", "qwen", "cosmos")
        self.cli("publish", "render", self.relative, "Render C#")
        data = self.data()
        self.assertEqual(data["memories"][0]["author"], "codex")
        self.assertIsInstance(data["agents"][0]["seen"], float)
        self.assertIsInstance(data["transfers"][0]["at"], float)

    def test_recall_without_session(self):
        (self.root / "asturion").mkdir()
        text = self.cli("recall", "--agent", "claude", "--project", "asturion",
                        self.relative, "Render C#").stdout
        self.assertTrue(text.startswith(self.relative + " / Render C#"))
        self.assertIn("Ver [prueba](prueba.md).", text)
        self.assertNotIn("Omitido", text)
        data = self.data()
        memory = data["memories"][0]
        self.assertEqual((memory["project"], memory["author"], memory["section"]),
                         ("cosmos", "codex", "Render C#"))
        self.assertNotIn("Ver [prueba]", self.snapshot.read_text(encoding="utf-8"))
        read = data["transfers"][-1]
        self.assertEqual((read["kind"], read["project"], read["agent"], read["memory"]),
                         ("read", "asturion", "claude", memory["id"]))
        ship = data["agents"][0]
        self.assertEqual((ship["id"], ship["project"], ship["engine"], ship["transient"]),
                         ("claude@asturion", "asturion", "claude", True))
        # A second recall of the same section keeps one memory and one ship.
        self.cli("recall", "--agent", "claude", "--project", "asturion", self.relative, "Render C#")
        data = self.data()
        self.assertEqual(len(data["memories"]), 1)
        self.assertEqual(len(data["agents"]), 1)
        self.assertEqual(len(data["transfers"]), 2)

    def test_recall_whole_document_shares_the_probe_id(self):
        import hashlib
        (self.root / "asturion").mkdir()
        text = self.cli("recall", "--agent", "local", "--project", "asturion", self.relative).stdout
        self.assertIn("Omitido.", text)
        expected = hashlib.sha256(json.dumps([self.relative, ""]).encode()).hexdigest()[:20]
        self.assertEqual(self.data()["memories"][0]["id"], expected)

    def test_recall_rejects_unknown_project_and_paths_outside_agentes(self):
        result = self.cli("recall", "--agent", "claude", "--project", "nope", self.relative, check=False)
        self.assertEqual(result.returncode, 1)
        (self.root / "asturion").mkdir()
        (self.root / "cosmos" / "secret.md").write_text("# x\n", encoding="utf-8")
        for document in ("cosmos/secret.md", "../cosmos/agentes/[codex]render.md", str(self.document)):
            result = self.cli("recall", "--agent", "claude", "--project", "asturion", document, check=False)
            self.assertEqual(result.returncode, 1, document)
        result = self.cli("recall", "--agent", "claude", "--project", "../asturion", self.relative, check=False)
        self.assertEqual(result.returncode, 1)
