# Playing with SunderCore

[Install the addon](../README.md#install) · [Command reference](../README.md#commands) · [Back up or upgrade](#back-up-or-upgrade) · [Troubleshooting](#troubleshooting)

## Read the counters

Type `/sundercore` for your character and level. The same line tells you if Atlas is off or unavailable, or if a farm visit is recording or paused. Use `/sundercore recent` to see highlights and `/sundercore help` to find other commands.

Use `/sundercore status` for the journal and Atlas counters and the status of the optional Farms addon. These values reflect what the game has in memory. WoW writes the files when you log out or use `/reload`.

**Journal 17/500** means the character has 17 entries. A level or a new zone can add one. The items you wear at login form a baseline. The first time you equip a new item ID after that, it can earn a journal entry. SunderCore remembers the ID even after the entry rolls off. Recognized fishing poles are excluded from gear milestones.

**Atlas on (86/8192)** means travel recording is enabled with 86 observations stored. Every three seconds Atlas checks for movement and skips small changes when the area and travel mode stay the same. It also marks events such as a death or quest turn-in. Once the buffer fills, new observations replace the oldest. The displayed count stays at 8,192.

### Where did I level up?

Type `/sundercore find level` for your latest ding, or `/sundercore find level 42` for a specific one. Search covers the most recent 500 journal entries for the logged-in character.

For a quick recap, type `/sundercore recent`. Consecutive zone changes share a line so a flight can leave room for a level or equip. A fresh character can have just a starting location. Dungeon visits show recorded time inside and any recorded boss wins. Deaths belong to your character. An unfinished report can change.

Use `/sundercore recent 10` to see up to ten individual entries, including each zone. You can choose any number from 1 through 10. Both commands read the journal in memory and work without a reload or companion.

### How long did that dungeon take?

Use `/sundercore find run Shadowfang` to see up to three visits. A partial name works when it matches one dungeon. If several match, use the full name. Time inside excludes breaks outside the portal. Elapsed time runs from recorded entry to exit. An active run or a missing exit can leave that total unknown.

### What can I farm here?

Type `/sundercore farms here` or `/sundercore here`. The starter catalog covers ten camps across eight zones. It uses English zone names. Check your skill rank on the corpse for Skinning. A zone with no listed guides may still have farms. When the optional Farms addon is active, you can also see up to five recent distinct spots from your included visits. Use `/scfarms history` for the rest.

The [field guide](https://www.sundercore.com/#farms) starts with the selected character’s saved zone. In-game chat checks your current location immediately.

The starter observations come from [Efficient Games / EG Link contributors](https://efficient.games/wowf) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). SunderCore selected the targets, shortened the descriptions and suggests two levels above the highest observed enemy level. Neither drops nor safety are guaranteed.

### Stop or resume a trail

Use `/scatlas off` on the character you want to pause. Atlas saves a stop marker and keeps the earlier observations. Use `/scatlas on` to start a new trail. The long forms are `/sundercore atlas off` and `/sundercore atlas on`. Check the setting with `/sundercore atlas`.

A quick UI reload can resume the same trip. Logging out and back in starts a new trip. A missing map position, loading screen, long pause or large jump can break the line. Inside an instance, Atlas omits outdoor coordinates to avoid drawing a route at the entrance.

### Who was in my group?

When a trail starts or resumes, Atlas checks who is in your party or raid. It checks again when the group changes. It saves other characters’ first names in your private trail. Characters with the same first name appear once. A group record confirms membership at that moment, even if someone was in another zone.

Older trails and times when the game hides names may have no group information. Atlas records a solo observation only when the game confirms you were alone. Use `/scatlas off` to pause both travel and group recording.

## Understand a dungeon report

A dungeon or raid visit has one main journal entry. Leaving pauses the timer. Returning to the same instance ID within an hour can continue the previous report, including after a corpse run. If Polestar is present, SunderCore can use its instance IDs and entry times to distinguish separate visits.

Reports include time inside, XP gained, peak group size, your deaths and up to 64 rows each for boss results, quest turn-ins and loot. SunderCore reads your localized loot messages to identify items. It keeps quest items and uncommon or better drops when quality is known. The journal excludes raw chat and party names.

## Check appearance, Legacy and Farms

- **Transmog** — In the local Armory, choose **Transmog** below your portrait to compare applied looks with equipped gear. After installing this update, load the addon and let your gear appear, then use `/reload` or log out. No barber visit is needed for equipment appearances. The portrait may show an older outfit.

- **Appearance** — Use `/sclook` or `/sundercore look`. For a fresh capture, sit in a barber chair in your normal form, leave the chair and use `/reload`. You don’t need to buy a change.
- **Legacy** — Use `/sundercore legacy` after the client has loaded your progress. Apply or undo staged perk changes before checking. A partial read can leave the last good values in place.
- **Challenge progress** — With Atlas recording enabled, play normally and log out or `/reload` to save. The private companion shows objectives that advanced and personally confirmed completions under the selected session’s story in **Recap**. Older sessions lack the starting measurements. Expand **All challenges & builds** for the current account checklist.
- **Farms** — The separate SunderCore Farms addon supplies the planner. `/sundercore farm` and `/sundercore farms` forward commands to it. For example, `/sundercore farms start Eastwind Shore` passes the visit name to the planner. A status check alone never starts a visit.

## Back up or upgrade

Close WoW completely. Starting in the client’s `_forever_` folder, copy the following files to a private backup. Preserve the directory structure so identical filenames stay separate.

| Location | Contents |
| --- | --- |
| `WTF/Account/<account>/SavedVariables/SunderCore.lua` | `SunderCoreDB` contains the account roster, profiles, journals and Legacy data. |
| `WTF/Account/<account>/<realm>/<character>/SavedVariables/SunderCore.lua` | `SunderCoreAtlasDB` contains one character’s travel settings, timestamps, movement, coordinates, group observations and measured challenge gains. Back up each character you play. |

The account file can include names, game identifiers, realm, money and bind location. The addon itself uploads nothing. If you run a companion or publisher, check its sharing settings separately.

1. Keep a copy of your current `Interface/AddOns/SunderCore/` folder with the backup.
2. Replace only that addon folder with the `SunderCore/` folder from the [latest addon ZIP](https://github.com/orest3781/SunderCore-Addon/releases/latest). Leave the `WTF` folder in place.
3. Restart WoW, check `/sundercore recent` and confirm the previous entries are present. To roll back, close WoW and restore the matching addon and save files together.

Back up before deleting and recreating a character. When SunderCore detects a replacement with the same name it starts a fresh profile, gear history and Atlas trail.

## Troubleshooting

| Symptom | Next step |
| --- | --- |
| WoW doesn’t list SunderCore | Close the client. Make sure `SunderCore.toc` sits directly inside `AddOns/SunderCore/`. Check you extracted the correct release asset for interface 16001. |
| `Waiting for character data` | Finish loading, leave combat and try `/sundercore` again. |
| Atlas count stays still | Check `/scatlas`, then travel outdoors for several seconds. A full buffer keeps the same count. |
| `Unknown save version` | The recorder leaves the newer Atlas data untouched. Keep a backup and use a compatible addon version. |
| `Farms unavailable` | The core recorder works independently. Enable SunderCore Farms if you want the planner. |
| No map window opens | Use `/sundercore recent` in chat for highlights. Maps and the full journal require a separate viewer. |

[Report an issue](https://github.com/orest3781/SunderCore-Addon/issues/new/choose) with the addon version, steps and redacted status or error text. Keep both saves, screenshots with personal details and full logs off GitHub.
