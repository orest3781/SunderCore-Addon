# Release history

## v1.12.1

**Session XP after reloads and logout**

WoW can stop reporting XP just before it saves your character. SunderCore now keeps the last confirmed XP reading for the current session and level so the recap can show your full gain after `/reload` or logout.

- XP updates count even when you stand still or earn XP in combat.
- A level change, an unreadable XP update or a new recording clears the previous reading. If SunderCore cannot confirm the final XP, the recap can still show a partial gain.

**Update** — [Back up your saves](https://github.com/orest3781/SunderCore-Addon/blob/v1.12.1/docs/player-guide.md#back-up-or-upgrade), close WoW Forever and extract **SunderCore-1.12.1.zip** into `_forever_/Interface/AddOns/`. Existing saves stay compatible.

## v1.12.0

**Transmog in the private Armory** shows applied appearances and hidden slots alongside your equipped gear. Stats and journal milestones still follow the items you equip. If WoW stops reporting appearances during logout, SunderCore keeps the last confirmed outfit for that gear.

**Upgrading from 1.9.0?** New recordings also include Legacy challenge progress and the first names of party or raid members in your private session recap. Atlas is on by default. Use `/scatlas off` to pause travel and group recording for a character. The addon itself uploads nothing.

**Install or update** — [Back up your saves](https://github.com/orest3781/SunderCore-Addon/blob/v1.12.0/docs/player-guide.md#back-up-or-upgrade), close WoW Forever and extract **SunderCore-1.12.0.zip** into `_forever_/Interface/AddOns/`. Enter the world and type `/sundercore status` to check recording. Once your gear loads, use `/reload` or log out to save your first look.

The separate local companion displays the recap and Armory. Choose **Transmog** below your portrait to view the saved outfit. The portrait itself may show an older look.

## v1.11.0

**Challenge progress in Recap** tracks changed Legacy objectives and confirmed completions automatically with each private recording. The companion shows the gains beneath your session story. The full account checklist and planner now live under **All challenges & builds**.

Use `/reload` to load the update if WoW is already open. Keep recording enabled and log out or reload after playing to save the measurements. Older recordings stay intact.

## gold-v1.4.0

**Remember This Lot** keeps the cost of your auction between visits. Sundercore Gold is the optional TradeSkillMaster companion for WoW Forever. The [SunderCore journal](https://github.com/orest3781/SunderCore-Addon/releases/tag/v1.9.0) installs separately.

- In `/sgold dash listed`, open **Relist** and choose **Remember This Lot** to save one lot’s quantity, original cost and lost deposits per character, market and base item.
- Check the figures and use **Confirm Lot** after the listed quantity or available auction IDs change. Price updates alone keep your estimate visible. When only totals are available, double-check replacements of the same size.
- Choose **Update Lot** to save edits or **Forget Lot** to remove the entry. After a sale, use `/sgold lots` and `/sgold forget <item ID>`.

**Install or update** — With WoW closed, back up your TSM and WTF folders. Download **SundercoreGold-1.4.0.zip** under Assets, extract it into `_forever_/Interface/` and [follow the setup and restore guide](https://github.com/orest3781/SunderCore-Addon/blob/gold-v1.4.0/GoldSetup/README.md). Setup requires TradeSkillMaster and Python 3.10+. It adds a script to TSM’s loader and switches your characters to a shared profile at login. Restart WoW to load the new module. Use `/sgold restore` before disabling Gold.

Remembered costs are stored locally in a separate per-character save. Existing profile backups and watches carry over. Trading stays manual. Tested with simulated auctions and reloads. Live in-game behavior is unverified.

## gold-v1.3.0

**Sundercore Gold** is the optional TradeSkillMaster companion for WoW Forever. Upgrade directly from Gold 1.1.0. The [SunderCore journal](https://github.com/orest3781/SunderCore-Addon/releases/tag/v1.9.0) installs separately.

- Open `/sgold dashboard` for bag stock, listings across alts and buying opportunities. **Ready** shows the break-even price after a 5% cut. Watches show hours on the first day, then whole days.
- Open `/sgold dash listed` and choose **Relist** on your own item. Enter the lot cost and lost deposits to check profit, break-even and the posting floor. Refresh keeps the inputs while you still have the item listed.
- Check **Bag posting** on **Free** and **Listed** for the quantity you can post or what’s holding it back. Look for price gaps, reserves and full posting caps.
- The window marks its snapshot **Stale** after three minutes. **Refresh** reads cached TSM data. The underlying scan age is unknown. Verify prices with a Post Scan before trading.

**Install or update** — Download **SundercoreGold-1.3.0.zip** under Assets. With WoW closed, back up your TSM and WTF folders, extract the archive into `_forever_/Interface/` and [follow the setup and restore guide](https://github.com/orest3781/SunderCore-Addon/blob/gold-v1.3.0/GoldSetup/README.md). Setup requires TradeSkillMaster and Python 3.10+. It adds a script to the TSM loader and switches your characters to a shared profile at login. Use `/sgold restore` before disabling Gold.

Existing profile assignments and watch dates carry over. Buying, cancelling and posting are manual. Tested with offline simulations and TSM 4.15.15. Live in-game behavior is unverified.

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
