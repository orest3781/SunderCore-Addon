# Release history

## gold-v1.1.0

**Sundercore Gold** is the optional Auction House companion for WoW Forever. The journal stays at 1.9.0 and installs independently.

- See held and listed items separately for you and your alts with `/sgold plan` and `/sgold stock 2592`. Other markets are labeled and excluded.
- Run `/sgold deals ready` for Shopping candidates or `/sgold deals` to see the limits and reasons for skipped items.
- Check total cost, fees, lost deposits, profit and remaining demand with `/sgold check 2772 20 1g60s`.
- Shift-click a link after `/sgold watch` to track days watched by suffix. Prices and stock cover the base item.
- Open your profession and run `/sgold craft 2997 5` to compare raw materials and five crafts after fees. Purchased reagents can use manual costs.

**Install** — Requires TradeSkillMaster and Python 3.10+. Back up TSM and your saves first. Setup adds a script to TSM's loader and Gold switches your characters to a shared profile at login. Extract **SundercoreGold-1.1.0.zip** into `_forever_/Interface/` with WoW closed and [follow the setup and restore guide](https://github.com/orest3781/SunderCore-Addon/blob/gold-v1.1.0/GoldSetup/README.md). Use `/sgold restore` before disabling the addon.

Market data can be stale. Verify the current auction before trading. Tested with offline simulations and TSM 4.15.15. Live in-game behavior is unverified.

## v1.9.0

- Type `/sundercore farms here` or `/sundercore here` for starter farms in your current zone. See the target, materials, suggested level and Skinning requirement. The optional Farms addon adds your saved spots.
- Search up to 500 saved entries with `/sundercore find level 42`. Leave off the number to see your last level.
- Use `/sundercore find run Uldaman` for the last three matching visits. The results separate elapsed time from time inside and flag missing exits.
- These commands read existing records locally. Save formats and recording settings are unchanged.

**Install** — Back up your saves, close WoW and extract **SunderCore-1.9.0.zip** into `_forever_/Interface/AddOns/`. Enable SunderCore and type `/sundercore help` in chat.

[Player guide](https://github.com/orest3781/SunderCore-Addon/blob/v1.9.0/docs/player-guide.md) · [Report a problem](https://github.com/orest3781/SunderCore-Addon/issues/new/choose)

## v1.8.0

- Read up to three highlights in your own chat window with `/sundercore recent`. Consecutive travel shares one line.
- Use `/sundercore recent 10` to read up to ten individual records. The command accepts a count from 1 to 10.
- Existing saves and recording settings carry over. The command reads only this character’s journal.

**Install** — Close WoW, extract **SunderCore-1.8.0.zip** into `_forever_/Interface/AddOns/`, enable SunderCore and type `/sundercore recent` in chat. The ZIP includes the standalone addon. Back up both SavedVariables files before upgrading.

[Player guide](https://github.com/orest3781/SunderCore-Addon/blob/v1.8.0/docs/player-guide.md) · [Report a problem](https://github.com/orest3781/SunderCore-Addon/issues/new/choose)

## v1.7.1

First standalone GitHub package of the **WoW Forever** recorder for interface **16001**. This release preserves the 1.7.1 addon code and existing save names.

- Keep a journal of levels, zone visits, first equips and instance runs.
- Check appearance capture with `/sclook` and account progress with `/sundercore legacy`.
- Record up to 8,192 local Atlas observations per character. Use `/scatlas off` to pause travel recording without clearing the trail.

**Install** — With WoW closed, extract **SunderCore-1.7.1.zip** into `_forever_/Interface/AddOns/`. Enable **SunderCore** and type `/sundercore` in chat. The ZIP includes only the in-game addon. Back up both SavedVariables files before upgrading.

[Player guide](https://github.com/orest3781/SunderCore-Addon/blob/v1.7.1/docs/player-guide.md) · [Report a problem](https://github.com/orest3781/SunderCore-Addon/issues/new/choose)
