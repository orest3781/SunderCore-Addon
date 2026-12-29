"""Install the Sundercore Gold companion next to a compatible TradeSkillMaster."""
import argparse
from pathlib import Path
import sys
from tempfile import NamedTemporaryFile
from xml.etree import ElementTree

HERE = Path(__file__).resolve().parent
FILES = ("SundercoreGold.toc", "Catalog.lua", "Market.lua", "Check.lua",
         "Deals.lua", "Watch.lua", "Craft.lua", "Lots.lua", "Dashboard.lua", "Account.lua")
SETUP = "SundercoreGoldSetup.lua"
REQUIRED = {
    "App/API.lua": (
        "TSM_API.GetActiveProfile", "TSM_API.SetActiveProfile", "TSM_API.GetProfiles",
        "TSM_API.GetPlayerTotals", "TSM_API.GetCustomPriceValue", "TSM_API.IsCustomPriceValid",
        "TSM_API.FormatMoneyString", "TSM_API.GetItemName", "TSM_API.GetBagQuantity",
        "TSM_API.GetBankQuantity", "TSM_API.GetMailQuantity", "TSM_API.GetAuctionQuantity",
        "TSM_API.GetGuildQuantity"),
    "LibTSMTypes/Source/Group/Group.lua": ("Group.SetItemGroup", "Group.GetPathByItem", "Group.JoinPath"),
    "LibTSMApp/Source/Service/AddonSettings.lua": ("AddonSettings.GetDB",),
    "LibTSMApp/Source/Config/GroupOperationConfig.lua": ("GroupOperationConfig.Reload",),
    "LibTSMTypes/Source/Settings/Internal/DB.lua": (
        "SettingsDB:SetProfile", "SettingsDB:Get", "SettingsDB:Set",
        "SettingsDB:CreateProfile", "SettingsDB:DeleteProfile"),
    "LibTSMTypes/Source/GroupOperation/GroupOperation.lua": (
        "GroupOperation.Add", "GroupOperation.CreateGroup",
        "GroupOperation.WithDBRebuildPaused", "GroupOperation.NumOperations"),
    "LibTSMTypes/Source/Operation/Operation.lua": (
        "Operation.Create", "Operation.GetSettings", "Operation.TypeIterator"),
}


def edit_loader(original, remove):
    """Check the real XML elements, then edit only the registration line."""
    root = ElementTree.fromstring(original)
    lines = original.splitlines(keepends=True)

    def locate(name):
        tag = f'<Script file="{name}" />'.encode()
        matches = [i for i, line in enumerate(lines) if line.strip() == tag]
        scripts = [s for s in root.iter() if s.tag.split("}")[-1] == "Script"
                   and s.get("file", "").lower() == name.lower()]
        if len(matches) > 1 or len(matches) != len(scripts) or (
                original.lower().count(name.lower().encode()) != len(matches)):
            raise ValueError(f"Unrecognized or duplicate {name} registration in TSM App.xml.")
        return matches[0] if matches else None

    hook = locate(SETUP)
    if remove:
        if hook is not None:
            lines.pop(hook)
    else:
        anchor = locate("API.lua")
        if anchor is None or (hook is not None and hook <= anchor):
            raise ValueError("Expected the TSM API loader before the Gold setup script.")
        if hook is None:
            api = lines[anchor]
            lines.insert(anchor + 1, api.replace(b'file="API.lua"', f'file="{SETUP}"'.encode()))
    edited = b"".join(lines)
    ElementTree.fromstring(edited)
    return edited


def write_changes(changes):
    # Complete all validation and staging before updating any live file. Update
    # the XML last so it cannot enable a setup file that failed to copy.
    staged = []
    try:
        for path, data in changes:
            if path.exists() and path.read_bytes() == data:
                continue
            path.parent.mkdir(exist_ok=True)
            with NamedTemporaryFile(dir=path.parent, suffix=".tmp", delete=False) as tmp:
                staged.append((Path(tmp.name), path))
                tmp.write(data)
        for tmp, path in staged:
            tmp.replace(path)
    finally:
        for tmp, _ in staged:
            tmp.unlink(missing_ok=True)


def configure(here, *, remove):
    addons = here.parent / "AddOns"
    tsm = addons / "TradeSkillMaster"
    app = tsm / "App"
    xml = app / "App.xml"
    builder = app / SETUP
    folder = addons / "SundercoreGold"
    if not xml.is_file():
        raise ValueError("Extract SundercoreGold-Setup under Interface and install TradeSkillMaster in AddOns.")
    destinations = [addons, tsm, app, xml, builder]
    if not remove:
        destinations += [folder, *(folder / name for name in FILES)]
    for path in destinations:
        if path.is_symlink() or path.resolve() != path:
            raise ValueError(f"Refusing to modify a linked path: {path}")

    edited = edit_loader(xml.read_bytes(), remove)
    if builder.exists() and b"SundercoreGoldInstallV1 = install" not in builder.read_bytes().splitlines():
        raise ValueError(f"Unrecognized TSM setup script: {builder}")
    if remove:
        write_changes([(xml, edited)])
        return

    for file, methods in REQUIRED.items():
        body = (tsm / file).read_text(encoding="utf-8-sig")
        if not all("function " + method + "(" in body for method in methods):
            raise ValueError(f"Incompatible TradeSkillMaster API in {file}. Check the supported version.")
    if folder.exists() and any(folder.iterdir()):
        toc = folder / FILES[0]
        if not toc.is_file() or "## SavedVariables: SundercoreGoldDB" not in toc.read_text(encoding="utf-8-sig"):
            raise ValueError("The SundercoreGold addon folder is already in use.")

    source = here / "Gold"
    payload = {name: (source / name).read_bytes() for name in (*FILES, SETUP)}
    lines = [s.strip() for s in payload[FILES[0]].decode("utf-8-sig").splitlines()]
    scripts = [s for s in lines if s and not s.startswith("#")]
    # Validate the incoming declarations only. Older installs have no lots table.
    saves = [s for s in lines if s.startswith("## SavedVariables")]
    if sorted(saves) != ["## SavedVariables: SundercoreGoldDB, SundercoreGoldWatchDB",
                         "## SavedVariablesPerCharacter: SundercoreGoldLots"]:
        raise ValueError("Unexpected Gold SavedVariables declarations. Extract a fresh copy of the release ZIP.")
    if scripts != list(FILES[1:]) or not all(payload.values()) or (
            b"SundercoreGoldInstallV1 = install" not in payload[SETUP].splitlines()):
        raise ValueError("Incomplete Gold package. Extract a fresh copy of the release ZIP.")
    changes = [(folder / name, payload[name]) for name in FILES]
    write_changes([*changes, (builder, payload[SETUP]), (xml, edited)])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    choices = parser.add_mutually_exclusive_group()
    choices.add_argument("--enable-sharing", action="store_true", help="Install or update Gold.")
    choices.add_argument("--remove-hook", action="store_true", help="Remove only the TSM XML registration.")
    args = parser.parse_args()
    if not (args.enable_sharing or args.remove_hook):
        parser.print_help()
        print("No changes made. Installation adds a setup script to TradeSkillMaster and edits App.xml.\n"
              "On first login Gold switches your characters to a shared TSM profile.\n"
              "Close WoW and back up your addons and saves before installation.\n"
              "Run /sgold restore in game before disabling Gold or removing the hook.")
        return
    configure(HERE, remove=args.remove_hook)
    if args.remove_hook:
        print("Gold setup registration absent. Addon files, profiles and saves are unchanged.")
    else:
        print("Sundercore Gold installed. Restart WoW and type /sgold for help.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, ElementTree.ParseError) as exc:
        sys.exit(str(exc))
