"""Sundercore Gold packaging checks with fictional setup files."""
import hashlib
from pathlib import Path
import tempfile
import unittest
from zipfile import ZipFile

from scripts.package_gold import build


class GoldPackageTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name) / "GoldSetup"
        self.output = Path(tmp.name) / "dist"
        gold = self.folder / "Gold"
        gold.mkdir(parents=True)
        self.toc = gold / "SundercoreGold.toc"
        scripts = ["Catalog.lua", "Market.lua", "Check.lua", "Deals.lua", "Watch.lua",
                   "Craft.lua", "Lots.lua", "Dashboard.lua", "Account.lua"]
        self.names = ["README.md", "install.py", "Gold/SundercoreGold.toc",
                      *("Gold/" + script for script in scripts), "Gold/SundercoreGoldSetup.lua"]
        for name in self.names:
            (self.folder / name).write_bytes(f"fixture for {name}\n".encode())
        self.toc.write_text("## Interface: 16001\n## Version: 1.4.0\n"
                            "## Dependencies: TradeSkillMaster\n"
                            "## SavedVariables: SundercoreGoldDB, SundercoreGoldWatchDB\n"
                            "## SavedVariablesPerCharacter: SundercoreGoldLots\n"
                            + "\n".join(scripts) + "\n", encoding="utf-8")

    def test_install_layout_and_checksum(self):
        for extra in ("test.lua", "Gold/SundercoreGold.lua", "Gold/SundercoreGoldLots.lua", "Gold/TradeSkillMaster.lua",
                      "Gold/Account.lua.bak", ".env", "Gold/App.xml"):
            (self.folder / extra).write_bytes(b"private")
        archive = build(self.folder, self.output, "gold-v1.4.0")
        self.assertEqual(archive.name, "SundercoreGold-1.4.0.zip")
        with ZipFile(archive) as package:
            names = ["SundercoreGold-Setup/" + name for name in self.names]
            self.assertEqual(package.namelist(), names)
            for packed, source in zip(names, self.names):
                self.assertEqual(package.read(packed), (self.folder / source).read_bytes())
        data = archive.read_bytes()
        digest = hashlib.sha256(data).hexdigest()
        self.assertEqual(archive.with_suffix(".zip.sha256").read_bytes(),
                         f"{digest}  {archive.name}\n".encode())
        self.assertEqual(build(self.folder, self.output).read_bytes(), data)

    def test_tag_must_be_for_gold_and_match(self):
        for tag in ("v1.4.0", "gold-v1.3.0"):
            with self.subTest(tag=tag), self.assertRaisesRegex(ValueError, "TOC version"):
                build(self.folder, self.output, tag)
        self.assertFalse(self.output.exists())

    def test_unexpected_toc(self):
        original = self.toc.read_text(encoding="utf-8")
        for old, new in (("TradeSkillMaster", "OtherAddon"), ("1.4.0", "../release"),
                         ("Market.lua", "Private.lua"), ("WatchDB", "OtherDB"),
                         ("Lots.lua\nDashboard.lua", "Dashboard.lua\nLots.lua"),
                         ("Lots.lua\n", ""),
                         ("Account.lua", "Account.lua\n## Version: 1.4.0")):
            with self.subTest(new=new), self.assertRaises(ValueError):
                self.toc.write_text(original.replace(old, new), encoding="utf-8")
                build(self.folder, self.output)
        self.assertFalse(self.output.exists())

    def test_lots_must_be_per_character(self):
        toc = self.toc.read_text(encoding="utf-8")
        declaration = "## SavedVariablesPerCharacter: SundercoreGoldLots"
        for wrong in ("", declaration + ", Extra", declaration.replace("Lots", "DB"),
                      declaration + "\n" + declaration, "## SavedVariables: SundercoreGoldLots"):
            with self.subTest(wrong=wrong), self.assertRaises(ValueError):
                self.toc.write_text(toc.replace(declaration, wrong), encoding="utf-8")
                build(self.folder, self.output)
        self.assertFalse(self.output.exists())

    def test_missing_setup_hook(self):
        (self.folder / "Gold/SundercoreGoldSetup.lua").unlink()
        with self.assertRaisesRegex(ValueError, "setup file"):
            build(self.folder, self.output)

    def test_save_cannot_replace_source(self):
        for name in ("SundercoreGoldDB", "SundercoreGoldWatchDB", "SundercoreGoldLots",
                     "TradeSkillMasterDB", "SunderCoreDB", "SunderCoreAtlasDB"):
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "game save"):
                (self.folder / "Gold/Lots.lua").write_text(f"\n  {name} = {{}}\n", encoding="utf-8-sig")
                build(self.folder, self.output)
        self.assertFalse(self.output.exists())
