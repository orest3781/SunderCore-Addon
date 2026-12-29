"""Build the installable addon from a fixed file list using the Python standard library."""
import argparse
import hashlib
from pathlib import Path
import re
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
ADDON = ROOT / "SunderCore"
FILES = ("SunderCore.toc", "SunderCore.lua")


def read_addon(folder):
    for name in FILES:
        path = folder / name
        if path.is_symlink() or not path.is_file():
            raise ValueError(f"Missing or linked addon file: {path}")
    toc = (folder / FILES[0]).read_text(encoding="utf-8-sig")
    metadata = dict(re.findall(r"^## (\w+):[ \t]*(.+)$", toc, re.MULTILINE))
    version = metadata.get("Version", "")
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        raise ValueError("Expected a three-part version in SunderCore.toc")
    if not metadata.get("Interface", "").isdigit():
        raise ValueError("Missing client interface number")
    if (metadata.get("SavedVariables") != "SunderCoreDB" or
            metadata.get("SavedVariablesPerCharacter") != "SunderCoreAtlasDB"):
        raise ValueError("Unexpected SavedVariables declarations")
    scripts = [line.strip() for line in toc.splitlines() if line.strip() and not line.startswith("#")]
    if scripts != list(FILES[1:]):
        raise ValueError("TOC load order and package file list differ")
    lua = (folder / FILES[1]).read_text(encoding="utf-8-sig")
    # The two private save files also have the name SunderCore.lua.
    if 'SlashCmdList.SUNDERCORE =' not in lua or re.search(
            r"^(?:SunderCoreDB|SunderCoreAtlasDB)\s*=", lua, re.MULTILINE):
        raise ValueError("Expected the addon source. Check for a misplaced game save.")
    return version, {f"SunderCore/{name}": (folder / name).read_bytes() for name in FILES}


def build(folder, output, tag=None):
    version, files = read_addon(folder)
    if tag is not None and tag != f"v{version}":
        raise ValueError(f"Tag {tag!r} does not match TOC version {version}")
    output.mkdir(parents=True, exist_ok=True)
    archive = output / f"SunderCore-{version}.zip"
    with ZipFile(archive, "w") as package:
        for name, data in files.items():
            # ZipInfo defaults to a fixed timestamp. Normalize file modes across hosts.
            entry = ZipInfo(name)
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            package.writestr(entry, data, compress_type=ZIP_DEFLATED)
    with ZipFile(archive) as package:
        if package.namelist() != list(files) or any(
                package.read(name) != data for name, data in files.items()):
            raise ValueError("Archive contents differ from the addon")
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    checksum = archive.with_suffix(".zip.sha256")
    checksum.write_text(f"{digest}  {archive.name}\n", encoding="ascii", newline="\n")
    return archive


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", help="Require the exact vX.Y.Z tag from the TOC")
    parser.add_argument("--installed", type=Path, help="Compare with an installed SunderCore folder")
    args = parser.parse_args()
    try:
        if args.installed and read_addon(args.installed) != read_addon(ADDON):
            raise ValueError("Installed addon files differ from this checkout")
        print(build(ADDON, ROOT / "dist", args.tag))
    except (OSError, ValueError) as error:
        parser.error(str(error))
