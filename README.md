![SunderCore · WoW Forever](docs/banner.svg)

<p align="center">
  <strong><a href="https://github.com/orest3781/SunderCore-Addon/releases/latest">Download the addon</a></strong>
  &nbsp; · &nbsp; <a href="#commands">Commands</a>
  &nbsp; · &nbsp; <a href="docs/player-guide.md">Player guide</a>
  &nbsp; · &nbsp; <a href="https://www.sundercore.com/#journal">Explore a journal ↗</a>
</p>

**SunderCore** keeps a local journal of your character in **WoW Forever** (interface `16001`). It remembers where you leveled, when you first equipped an item and what happened on a dungeon run. Atlas records your route between those moments.

Recording starts at login. The addon works on its own and uploads nothing. A separate companion powers the maps and profiles you can explore in the public journal.

**Looking for Auction House tools?** [Sundercore Gold 1.4.0](https://github.com/orest3781/SunderCore-Addon/releases/tag/gold-v1.4.0) is a separate companion for TradeSkillMaster. Open `/sgold dashboard` to check inventory across alts and posting limits. On **Listed**, choose **Relist** to save a lot’s cost and lost deposits for your next visit. [Read the setup guide](GoldSetup/README.md) before installing. Gold uses a shared TSM profile across your characters.

## Install

1. Download [SunderCore-1.12.1.zip](https://github.com/orest3781/SunderCore-Addon/releases/download/v1.12.1/SunderCore-1.12.1.zip) or use a local build. The addon ZIP contains the ready-to-install SunderCore folder.
2. Close WoW and extract the ZIP into `_forever_/Interface/AddOns/`. The file path should end in `AddOns/SunderCore/SunderCore.toc`.
3. Enable **SunderCore** on the character selection screen, enter the world and type `/sundercore` in chat.

You’ll see a line like this one from the test character.

```text
SunderCore • Rowan Tester (level 41) · /sundercore recent · /sundercore help
```

Type `/sundercore recent` to see your first entry. Walk outdoors for a few seconds and use `/sundercore status` to check the journal and Atlas counters. Use `/reload` when safe or log out to write the records to disk.

## Commands

| Type in chat | What happens |
| --- | --- |
| `/sundercore` | See your character and level, plus any active farm visit or interruption to Atlas recording. |
| `/sundercore status` | Check the journal size, Atlas count and Farms status. |
| `/sundercore recent` | Read up to three highlights in your own chat window, with consecutive travel grouped together. |
| `/sundercore recent 10` | Read the last ten individual records. Choose a number from 1 to 10. |
| `/sundercore find level 42` | Find the date and zone of a level in the saved journal. Omit 42 for your last ding. |
| `/sundercore find run Uldaman` | Find up to three recent visits, including time inside and elapsed time when available. |
| `/sundercore farms here` or `/sundercore here` | List starter guides in your current zone, plus recorded spots when SunderCore Farms is enabled. |
| `/sundercore help` | List the commands in game. |
| `/scatlas` | Check travel recording for this character. |
| `/scatlas off` · `/scatlas on` | Stop or resume Atlas. Past observations stay saved and the journal keeps running. |
| `/sclook` | Check your saved appearance and get instructions for refreshing it. |
| `/sundercore legacy` | Check saved account points, spending and outstanding challenges. |
| `/sundercore farms` | Open the planner when SunderCore Farms is enabled. |

## What gets saved

| Record | What to expect |
| --- | --- |
| **Armory** | Current gear, stats and appearance. Swapping a familiar ring between slots won’t create another milestone. |
| **Journal** | The latest 500 entries per character, including levels, zone changes and first equips. |
| **Instance reports** | Time inside, XP, deaths, boss results, quests and selected loot within the journal. |
| **Atlas** | Up to 8,192 private observations per character, including travel and the first names of party or raid members. Use `/scatlas off` to pause both. |
| **Legacy** | Saves perks, balances and account challenges. New private recordings also track objective gains and confirmed personal completions for each session. |

> [!IMPORTANT]
> Your account and character saves are both named `SunderCore.lua`. Keep them private and [back them up](docs/player-guide.md#back-up-or-upgrade) before upgrading or reusing a character name.

[Fix a recording problem](docs/player-guide.md#troubleshooting) · [Report a bug](https://github.com/orest3781/SunderCore-Addon/issues/new/choose) · [Release notes](CHANGELOG.md) · [Build and test](CONTRIBUTING.md)
