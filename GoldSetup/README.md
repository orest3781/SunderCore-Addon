# Sundercore Gold 1.4.0

Auction House tools for **WoW Forever** (interface 16001). Requires a compatible copy of **TradeSkillMaster** (TSM) and Python 3.10 or newer for setup. Tested offline against TSM 4.15.15. The [SunderCore journal](https://github.com/orest3781/SunderCore-Addon) is optional.

**Before you install** — Gold creates a shared TSM profile and switches the account's characters to it at login, including new characters. It saves your previous profile assignments. The installer registers a setup script in TSM's `App/App.xml` so Gold can create its groups and operations. TSM is installed separately. Back up your TSM addon folder and the game's `WTF` folder with WoW closed. Keep those backups private.

## Install or update

1. For a new Gold profile, turn off global operations in TSM first. Close WoW completely.
2. Extract **SundercoreGold-1.4.0.zip** directly into `_forever_/Interface/`. You should see `SundercoreGold-Setup` alongside `AddOns`.
3. From the `Interface` directory, run the command below if you want shared profiles. Use `python3` if that is your Python 3 command.

```sh
python SundercoreGold-Setup/install.py --enable-sharing
```

4. Start WoW, enable both addons and type `/sgold` in chat. If sharing was previously disabled, use `/sgold use` to rejoin. Your edits to existing operations are preserved. Run setup again after a TSM update if it removes the setup script.

### Restore or remove

Close the Auction House and leave combat. Type `/sgold restore` **before disabling Gold** and verify your old profiles are active. This restores the backed-up assignments and disables automatic sharing. It leaves the Gold profile and watchlist intact. Log out normally and close WoW so the changes are saved. To unregister the setup script, run this command from `Interface`.

```sh
python SundercoreGold-Setup/install.py --remove-hook
```

The command only removes the registration. You can then remove `AddOns/SundercoreGold`, the unregistered `AddOns/TradeSkillMaster/App/SundercoreGoldSetup.lua` and the extracted setup folder. Keep your saved variables and backups.

## At the Auction House

Type `/sgold` for help. Gold reads local TSM data. It never buys, posts, cancels or crafts items for you.

| Command | What to check |
| --- | --- |
| `/sgold dashboard` | Open or refresh the trading window without printing chat. `/sgold dash` also works. |
| `/sgold plan` | Up to five eligible bag listings ordered by estimated proceeds after a 5% cut. The starter supply summary separates held stock and auctions for you and your alts. |
| `/sgold stock 2592` | Wool by character, faction and ruleset. Read bags, bank, mail and auctions in order. Other markets are excluded from the local totals. |
| `/sgold prices 2772` | Sniper, Shopping, posting floor and cached minimum for the base item. Omit the item to see starter supplies. |
| `/sgold deals` | Browse the active 04 Deals groups. The original catalog contains 26 trade goods. Use `/sgold deals 2` for the next page or `/sgold deals ready` to filter. |
| `/sgold check 2772 20 1g60s` | Check a 20-stack at a **total** price of 1g 60s. The resale estimate defaults to the cached TSM minimum for one item. |
| `/sgold watch` | List watches in this market. Add an item by shift-clicking its link after the command. |
| `/sgold craft 2997 5` | With a profession open, compare the output of five crafts against selling the same materials loose. |

Item lookups accept an ID or a shift-clicked link. Only the watchlist keeps separate identities for supported variants. Base-ID price and inventory data can include other suffixes. Check a current Shopping or Post Scan before trading. TSM may have old information about alts, mail, auctions and prices.

### One window for a market visit

Run `/sgold dashboard`. **Overview** combines Ready deals with active stock and listings. Click **Ready**, **Listed**, **Free**, **Watches** or **All** to focus on one group. You can start on a tab with a command such as `/sgold dash listed`. Use **Previous** and **Next** to move between pages, and hover a row for details. Drag the window to move it. Close it with **Close** or Escape.

The window reads the active profile's base items and your watches in the current market. **Free** is what you carry above the Auctioning keep quantity. **Held** includes bags, bank and mail across characters. **Listed** is how many units are on auction. **Room** is how many more units the Shopping rule allows. A question mark means the quantity could not be verified. A dash means no usable value. The totals count each base ID once even if you watch several variants.

The **Refreshed** timer shows how long ago Gold read TSM's cache. It turns amber and says **Stale** at three minutes. The underlying TSM scan age is unknown. Run a fresh scan in TSM when needed, then click **Refresh**. Refresh also picks up inventory changes and sales. Switching tabs leaves the snapshot unchanged. Changing your active TSM profile closes the dashboard.

On **Free** and **Listed**, read **Bag posting** for the reason beside each item. For example, **35c below floor** means the minimum is short of your Auctioning minimum by 35c each. **5/5 listed** means five units across your characters already fill the cap. **Post 5** means up to five spare units fit the cap and the estimated price passes the configured range check. **Est. each** on Free shows that price. Hover for details. These estimates share the rules used by `/sgold plan`. Check custom undercuts, resets and current auctions with a TSM Post Scan.

### Should I relist an auction?

Open `/sgold dash listed` and click **Relist** beside an item you listed on this character. The **Listed** count includes alts. The **Yours** count excludes them. Gold sees total units by base item, so confirm the quantity for one lot, especially when several stacks or variants are listed.

Enter what you paid for the whole lot and any deposits lost or forfeited by cancelling. Use `0` for no cost, and enter amounts such as `30s` or `1g20s`. Bare numbers are copper. The estimate updates as you type. It compares the cached buyout with the posting range and calculates the break-even price per unit and profit for the lot after a 5% cut. A profitable price may still be below your floor. A missing buyout leaves profit unknown.

For five ore costing 30s plus a lost 1s deposit, break-even is **6s 53c each**. Selling at 5s 40c each would lose 5s 35c. Selling at 7s 10c each would earn 2s 72c. Gold never cancels or posts auctions.

### Remember This Lot

1. Open `/sgold dash listed`, choose **Relist** and enter the quantity, total original cost and lost deposits for one lot. Click **Remember This Lot** to keep those three values across visits and UI reloads. Without this step your inputs are temporary.
2. Reopen **Relist** on that item to use your saved figures with the current snapshot. **Refresh** reads the TSM cache and keeps edits on screen. **Update Lot** replaces the saved figures. Leaving the calculator discards unsaved edits.
3. When **Review** appears, check your character, quantity, cost and deposits. Correct any amounts, including deposits lost since your last visit. **Confirm Lot** saves the reviewed figures and restores the estimate. A price change alone does not require confirmation.

You can remember one lot per base item for this character and market. If you have several stacks or variants, verify which one you mean. Gold checks your own listed quantity and compares active auction IDs when WoW provides a complete set. If those IDs change or become unavailable, Gold asks you to review the lot. **Count only** means Gold can miss a replacement with the same total quantity between checks. A change in an alt’s stock alone does not affect your saved cost.

Use **Forget Lot** to clear the saved record and inputs. Once a listing has sold, use `/sgold lots` to see your saved items and `/sgold forget 2772` to remove the Iron Ore entry. Use `/sgold lots 2` for the next page. These commands only affect remembered costs. WoW stores them locally in the per-character `SundercoreGoldLots` save, separately from the shared TSM profile and watchlist.

### Reading Deals

Each Ready row in Deals and the dashboard shows the minimum resale price per item to cover the cached buyout after a 5% cut. It rounds up to the next whole copper when necessary. At 7s 50c each, a resale of 7s 90c each covers the cost. This assumes zero lost deposits. Use `/sgold check` for custom fees, deposits and profit goals.

Ready means the last known minimum is within the active Shopping limit and the current market has restock room. It does not guarantee current supply or resale profit. A Sniper match is labeled separately. The Shopping restock switches control which inventory counts toward the target. This addon limits alt stock to your TSM faction and ruleset, even when TSM is configured for a wider region. The listing calculations use market-wide posted counts to avoid double-posting from alts.

The starter rule requires at least 25% regional sale rate. Direct rate thresholds reflect your edits. Complex expressions are evaluated by TSM and may have a generic unavailable-price explanation. No known target or an unreadable market prevents an item from appearing as ready.

### Checking a stack

```text
/sgold check <item> <quantity> <total cost> [resale each or auto] [lost deposits] [cut percent] [total profit goal]
/sgold check 2772 20 1g60s 12s 2s 5 10s
```

Enter whole copper amounts or compact money like `1g60s`. Use `?` for an unknown purchase cost. The last four arguments default to the cached minimum, zero lost deposits, a 5% cut and a break-even goal. A manual resale price applies to one item. Deposits and the goal apply to the full stack.

At 12s each, all 20 would return 2g 28s after fees. Subtracting 1g 60s and 2s lost deposits leaves **66s profit**. To earn 10s, pay at most 2g 16s. A lower Shopping ceiling still applies. Also check how many you need and how many you can post. With three held against a target of five, the stack exceeds the target by 18.

### Tracking slow sales

`/sgold watch <link>` preserves a recognized random suffix and bonus IDs. Watches show “under 1 hour” for the first hour, then whole hours until 24 hours, then whole days. Adding the same variant again keeps its original date. An ID alone tracks a broad match. Prices and stock are always labeled as base-item estimates.

Use `/sgold watch list 2` for a second page. Use `/sgold watch remove #2` to remove just the second watch by its displayed number, or supply the same link. Removing a bare ID only removes the broad watch. Watches are account-wide within a market and stored separately from profile backups. Watch ages are independent of listing age or actual sales.

### Crafting and purchased reagents

For automatic input counts, open your own profession and leave one learned recipe for the requested output visible. The result accounts for yield and every required input, including materials you farmed. It shows both sides after 5% fees, before lost deposits. HOLD flags a floor, inventory or posting issue. Missing prices prevent a comparison.

- `/sgold craft 2997 5 2592:15` enters **manual totals** for five bolts from fifteen wool. Include every input. Use this form for a variable yield or a choice of reagents.
- For a recipe that uses thread, append `2320@20c` to an automatic lookup to charge 20c for each thread you need to buy. In manual totals, use `2320:4@20c` for four purchased threads. The purchase is charged once to the crafted option and excluded from the loose materials.
