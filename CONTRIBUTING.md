# Working on SunderCore

The [SunderCore folder](SunderCore/) is the complete in-game addon. Keep a checkout outside the client’s `AddOns` directory. Edit the checkout, then install the packaged copy to test it in game. An edit to your installed copy will not update the repository.

## Run the checks

Use a Lua interpreter and Python 3.10 or later. The suites stub the WoW APIs and use fictional characters. They need no game data, companion, network connection or Python packages. Run from the repository root.

```sh
lua tests/addon.lua
lua tests/addon_atlas.lua
python -m unittest discover -s tests -v
python scripts/package.py
```

GitHub Actions runs the Lua suites on Lua 5.1 and 5.4. Use `python3` if that’s the Python 3 command on your system.

| File | What it checks |
| --- | --- |
| [addon.lua](tests/addon.lua) | Character identity, delayed game data, milestones, gear swaps, encounters, loot, appearance and Legacy. |
| [addon_atlas.lua](tests/addon_atlas.lua) | Chat commands, optional Farms integration, recording gaps, reloads, buffer rollover and unknown save versions. |
| [test_package.py](tests/test_package.py) | ZIP contents, checksum, repeatable builds, tag mismatch and accidental inclusion of saves. |

The [packager](scripts/package.py) reads the version from [SunderCore.toc](SunderCore/SunderCore.toc) and writes a ZIP and SHA-256 checksum to `dist/`. With this checkout immediately inside `Interface/`, compare the installed addon to the source without changing the install.

```sh
python scripts/package.py --installed ../AddOns/SunderCore
```

## Test a change in game

1. [Back up both kinds of save](docs/player-guide.md#back-up-or-upgrade). Install the ZIP with WoW closed.
2. Enter the world and check `/sundercore`. Walk outdoors and check that `/scatlas` advances on a character with space left in the buffer.
3. Stop Atlas, reload and verify the setting persists. Restore the original setting. Check that journal history survived the reload.
4. Exercise the changed behavior. Document the client interface, optional addons involved and any untested cases in the pull request.

## Protect existing records

Keep the addon folder, TOC name and both SavedVariables declarations stable. If you change a save format, add a synthetic fixture for the previous version and a test for a newer, unrecognized version. Exercise partial API reads during login or combat. Keep travel coordinates out of the account journal.

Only add a new runtime file after updating the TOC load order, the explicit file list in the packager and the layout test. Keep fixtures fictional. Never commit `WTF`, SavedVariables, machine paths, publishing credentials, archive databases or player logs.

## Cut a release

1. Update `## Version` in the TOC and the download filename in the README. Start a section in [CHANGELOG.md](CHANGELOG.md) with a heading such as `## v1.7.2`. That section becomes the GitHub release notes.
2. Run the checks and `python scripts/package.py --tag v1.7.2` using the new version. Inspect the ZIP and try the installation steps above.
3. Once the reviewed commit passes checks on `main`, tag that commit and push the specific tag. For example, use `git tag -a v1.7.2 -m "SunderCore 1.7.2"` followed by `git push origin v1.7.2`.
4. The [workflow](.github/workflows/addon.yml) reruns the tests and requires a matching TOC version and release notes. It publishes the ZIP and checksum to [Releases](https://github.com/orest3781/SunderCore-Addon/releases). Verify the downloaded files before sharing the link.
