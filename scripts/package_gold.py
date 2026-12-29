"""Build the standalone Sundercore Gold setup archive and checksum."""
import argparse
import hashlib
from pathlib import Path
import re
from zipfile import ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
SETUP = ROOT / "GoldSetup"
PREFIX = "SundercoreGold-Setup/"
SCRIPTS = ("Catalog.lua", "Market.lua", "Check.lua", "Deals.lua", "Watch.lua",
           "Craft.lua", "Lots.lua", "Dashboard.lua", "Account.lua")
FILES = ("README.md", "install.py", "Gold/SundercoreGold.toc",
         *(f"Gold/{name}" for name in SCRIPTS), "Gold/SundercoreGoldSetup.lua")


def read_setup(folder):
    """Read only reviewed source names. Never traverse an installed addon tree."""
    for path in (folder, folder / "Gold"):
        if path.is_symlink() or not path.is_dir() or path.resolve() != path.parent.resolve() / path.name:
            raise ValueError(f"Missing or linked setup folder: {path}")
    files = {}
    for name in FILES:
        path = folder / name
        if path.is_symlink() or not path.is_file():
            raise ValueError(f"Missing or linked setup file: {path}")
        data = path.read_bytes()
        text = data.decode("utf-8-sig")
        if not text.strip() or "\x00" in text:
            raise ValueError(f"Expected text source in {name}")
        if name.endswith(".lua") and re.search(
                r"^(SundercoreGoldDB|SundercoreGoldWatchDB|SundercoreGoldLots|"
                r"TradeSkillMasterDB|SunderCoreDB|SunderCoreAtlasDB)\s*=",
                text.lstrip(), re.MULTILINE):
            raise ValueError(f"Unexpected game save in {name}")
        files[PREFIX + name] = data

    toc = files[PREFIX + "Gold/SundercoreGold.toc"].decode("utf-8-sig")
    fields = {}
    scripts = []
    for line in map(str.strip, toc.splitlines()):
        if line.startswith("##"):
            key, _, value = line[2:].partition(":")
            key = key.strip()
            if key in fields:
                raise ValueError(f"Duplicate TOC field: {key}")
            fields[key] = value.strip()
        elif line and not line.startswith("#"):
            scripts.append(line)
    version = fields.get("Version", "")
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise ValueError("Expected a three-part version in SundercoreGold.toc")
    if not fields.get("Interface", "").isdigit() or fields.get("Dependencies") != "TradeSkillMaster":
        raise ValueError("Expected a client interface number and TradeSkillMaster dependency")
    if (fields.get("SavedVariables") != "SundercoreGoldDB, SundercoreGoldWatchDB"
            or fields.get("SavedVariablesPerCharacter") != "SundercoreGoldLots"):
        raise ValueError("Unexpected SavedVariables declarations")
    if tuple(scripts) != SCRIPTS:
        raise ValueError("TOC load order and package file list differ")
    return version, files


def build(folder, output, tag=None):
    version, files = read_setup(folder)
    if tag is not None and tag != f"gold-v{version}":
        raise ValueError(f"Tag {tag!r} does not match Gold TOC version {version}")
    output.mkdir(parents=True, exist_ok=True)
    archive = output / f"SundercoreGold-{version}.zip"
    # Fixed timestamps, modes and order. Storing these small text files also
    # keeps checksums independent of the host's compression library.
    with ZipFile(archive, "w") as package:
        for name, data in files.items():
            entry = ZipInfo(name)
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            package.writestr(entry, data)
    with ZipFile(archive) as package:
        if package.namelist() != list(files) or any(
                package.read(name) != data for name, data in files.items()):
            raise ValueError("Archive contents differ from setup sources")
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    archive.with_suffix(".zip.sha256").write_text(
        f"{digest}  {archive.name}\n", encoding="ascii", newline="\n")
    return archive


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", help="Require the exact gold-vX.Y.Z tag from the TOC")
    args = parser.parse_args()
    try:
        print(build(SETUP, ROOT / "dist", args.tag))
    except (OSError, ValueError) as error:
        parser.error(str(error))
