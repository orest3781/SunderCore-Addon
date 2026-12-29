"""Package tests use temporary copies only."""
import hashlib
from pathlib import Path
import shutil
import tempfile
import unittest
from zipfile import ZipFile

from scripts.package import ADDON, build


class PackageTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name) / "SunderCore"
        self.output = Path(tmp.name) / "dist"
        shutil.copytree(ADDON, self.folder)
        self.toc = self.folder / "SunderCore.toc"

    def test_install_layout_and_checksum(self):
        (self.folder / "SunderCore.lua.bak").write_text("private")
        (self.folder / "debug.log").write_text("private")
        archive = build(self.folder, self.output)
        with ZipFile(archive) as package:
            self.assertEqual(package.namelist(), ["SunderCore/SunderCore.toc", "SunderCore/SunderCore.lua"])
            for name in package.namelist():
                self.assertEqual(package.read(name), (ADDON / Path(name).name).read_bytes())
        data = archive.read_bytes()
        digest = hashlib.sha256(data).hexdigest()
        self.assertEqual(archive.with_suffix(".zip.sha256").read_text(), f"{digest}  {archive.name}\n")
        self.assertEqual(build(self.folder, self.output).read_bytes(), data)

    def test_tag_must_match_version(self):
        with self.assertRaisesRegex(ValueError, "TOC version"):
            build(self.folder, self.output, "v0.0.0")
        self.assertFalse(self.output.exists())

    def test_unlisted_scripts_cannot_ship(self):
        with self.toc.open("a", encoding="utf-8") as handle:
            handle.write("\nOther.lua\n")
        with self.assertRaisesRegex(ValueError, "load order"):
            build(self.folder, self.output)

    def test_save_cannot_replace_code(self):
        for table in ("SunderCoreDB", "SunderCoreAtlasDB"):
            with self.subTest(table=table):
                (self.folder / "SunderCore.lua").write_text(f"{table} = {{}}\n")
                with self.assertRaisesRegex(ValueError, "game save"):
                    build(self.folder, self.output)
