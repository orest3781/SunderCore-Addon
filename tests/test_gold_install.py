"""Exercise the public Gold installer in a temporary, fictional game tree."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from GoldSetup import install


class GoldInstallTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve() / "Interface"
        self.setup = self.root / "SundercoreGold-Setup"
        self.addons = self.root / "AddOns"
        self.tsm = self.addons / "TradeSkillMaster"
        self.folder = self.addons / "SundercoreGold"
        self.xml = self.tsm / "App" / "App.xml"
        self.builder = self.xml.parent / install.SETUP
        self.original = (b'<Ui xmlns="http://example.invalid/">\r\n'
                         b'    <Script file="Other.lua" />\r\n'
                         b'    <Script file="API.lua" />\r\n</Ui>\r\n')
        (self.setup / "Gold").mkdir(parents=True)
        for name in (*install.FILES, install.SETUP):
            shutil.copyfile(install.HERE / "Gold" / name, self.setup / "Gold" / name)
        shutil.copyfile(install.HERE / "install.py", self.setup / "install.py")
        for name, methods in install.REQUIRED.items():
            path = self.tsm / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("".join(f"function {method}() end\n" for method in methods), encoding="utf-8")
        self.xml.write_bytes(self.original)

    def run_setup(self, *args):
        return subprocess.run([sys.executable, "-B", str(self.setup / "install.py"), *args],
                              cwd=self.root, capture_output=True, text=True)

    def snapshot(self):
        return {p: (p.read_bytes(), p.stat().st_mtime_ns)
                for p in self.addons.rglob("*") if p.is_file()}

    def reject(self):
        before = self.snapshot()
        result = self.run_setup("--enable-sharing")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(before, self.snapshot())

    def test_sharing_requires_explicit_option(self):
        before = self.snapshot()
        result = self.run_setup()
        self.assertEqual(result.returncode, 0)
        self.assertIn("shared TSM profile", result.stdout)
        self.assertEqual(before, self.snapshot())
        self.assertFalse(self.folder.exists())

    def test_install_repeat_update_and_unhook(self):
        for _ in range(2):
            result = self.run_setup("--enable-sharing")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(self.xml.read_bytes(), self.original.replace(
                b"</Ui>", b'    <Script file="SundercoreGoldSetup.lua" />\r\n</Ui>'))
            self.assertEqual(self.builder.read_bytes(), (self.setup / "Gold" / install.SETUP).read_bytes())
            self.assertEqual(sorted(p.name for p in self.folder.iterdir()), sorted(install.FILES))
            for name in install.FILES:
                self.assertEqual((self.folder / name).read_bytes(), (self.setup / "Gold" / name).read_bytes())
            before = self.snapshot()
            install.configure(self.setup, remove=False)
            self.assertEqual(before, self.snapshot())
            # Simulate an upstream update that restores the original loader.
            self.xml.write_bytes(self.original)
        install.configure(self.setup, remove=False)
        before = self.snapshot()
        before.pop(self.xml)
        result = self.run_setup("--remove-hook")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.xml.read_bytes(), self.original)
        after = self.snapshot()
        after.pop(self.xml)
        self.assertEqual(after, before)
        install.configure(self.setup, remove=True)
        self.assertEqual(self.xml.read_bytes(), self.original)

    def test_loader_anomalies(self):
        for replacement in (b"", b'    <Script file="API.lua" />\r\n',
                            b'    <!-- <Script file="SundercoreGoldSetup.lua" /> -->\r\n',
                            b'    <Script file="SundercoreGoldSetup.lua" />\r\n' * 2):
            with self.subTest(replacement=replacement):
                xml = self.original.replace(b"</Ui>", replacement + b"</Ui>")
                self.xml.write_bytes(xml if replacement else xml.replace(b"API.lua", b"Missing.lua"))
                self.reject()
        self.xml.write_bytes(b"<Ui>")
        self.reject()

    def test_upgrade_adds_lots_only_to_incoming_per_character_declaration(self):
        toc = self.setup / "Gold" / "SundercoreGold.toc"
        original = toc.read_text(encoding="utf-8-sig")
        declaration = "## SavedVariablesPerCharacter: SundercoreGoldLots"
        self.assertIn("Craft.lua\nLots.lua\nDashboard.lua", original)
        self.assertIn(declaration, original)
        self.folder.mkdir()
        old = original.replace(declaration, "").replace("Lots.lua\n", "")
        (self.folder / toc.name).write_text(old, encoding="utf-8")
        for wrong in ("", declaration + ", Extra", "## SavedVariables: SundercoreGoldLots"):
            with self.subTest(wrong=wrong):
                toc.write_text(original.replace(declaration, wrong), encoding="utf-8")
                self.reject()
        toc.write_text(original, encoding="utf-8")
        install.configure(self.setup, remove=False)
        self.assertEqual((self.folder / toc.name).read_bytes(), toc.read_bytes())
        self.assertEqual((self.folder / "Lots.lua").read_bytes(), (toc.parent / "Lots.lua").read_bytes())

    def test_incompatible_or_incomplete_files(self):
        api = self.xml.parent / "API.lua"
        original = api.read_bytes()
        api.write_bytes(b"-- Changed upstream API")
        self.reject()
        api.write_bytes(original)
        (self.setup / "Gold" / "Market.lua").write_bytes(b"")
        self.reject()

    def test_unknown_scripts_are_preserved(self):
        self.folder.mkdir()
        (self.folder / "Account.lua").write_bytes(b"unrelated")
        self.reject()
        (self.folder / "SundercoreGold.toc").write_bytes(b"## SavedVariables: SundercoreGoldDB\n")
        self.builder.write_bytes(b"-- another extension")
        self.reject()
