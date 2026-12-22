# NgcFarm

A farming companion for **WoW Forever** (Classic-era world, Interface 16001).
You make your own farms by playing: record a farm, or save the place you just farmed from
passive tracking. NgcFarm then shows what each farm really brought in - kills, loot, coins,
gold/h, XP/h and your own drop chances - valued with your Auction House prices.

> Formerly **Skinning Gold** (1.x). 2.x also generated farms from public Classic data; 3.0
> removed that: every number comes from what you recorded. See [CHANGELOG.md](CHANGELOG.md).

## How you use it

1. **Record a farm** - press **Rec** in the session window (or *Record a farm* on the Farms page)
   and choose:
   - **Start new recording**: kills, loot, coins, XP and time from now on;
   - **Save recent location** (passive tracking): the newest place where you killed mobs, with its
     own kills, loot and active time;
   - **Continue farm**: a new session of a saved farm here, added to it once when you save.
2. **Stop** opens the summary: rename the farm, take out mobs or items you do not want on it, then
   **Save** (or *Later* / *Discard*).
3. **Farms page**: a searchable list of your farms (sample grade, name, zone, kills, gold/h). Click a
   farm for its details, **Back to farms** returns to the list as you left it. In the details:
   **Activate** (its kills and loot are added to it when the session ends), **Continue recording**,
   rename, remove mobs, remove items (for good), export, delete (click twice). Looking
   at a farm never activates it or changes your session. **Sort** the list by Gold / h or name
   (kept over /reload); search filters first.

There is one kind of farm, with one or many mobs. Skinning and cloth are ordinary loot.

4. **Top loot page**: which items are worth farming now - your own looted items ranked by their value
   per 100 kills at current AH prices (or by AH price). Open an item to see the mobs you got it from,
   where, and open the farm you saved for them. Star items to watch them in **Favorites**.

## Features

**Session window** (movable, scalable, collapsible)
- Rows: **Kills**, **Items** (pieces), **Coins**, **Loot**, loot by quality (Poor ... Legendary),
  **Gold / h**, **Total**; XP/h and time to level (below max level only: at max level, 60 on WoW Forever, every XP display is hidden and the windows close up); bag space (backpack, bags and Reagent Bag; never the bank) and players nearby (optional).
- **Passive tracking** (on by default): when no farm is active and nothing is recorded, kills, loot,
  coins, XP and time are still counted - per place you stay in (map and subzone). **R** resets it
  after a confirmation (saved farms, history and `K: n` stay).
- **Active farm**: a new session for that farm; the window shows *This session* and *Farm total*.
- Collapsed bar (vertical by default, or horizontal) with the total, kills and **TTL**, and the resize grip in its corner; the vertical one also
  shows **GP/H** (Total / session time, idle included in Passive; *collecting data…* for the
  first minute) right above Total, and a kills row with the game's skull raid marker and kills per
  hour (`Kills: [skull] 125 · 340 k/h`, the same session time as GP/H, *—* for the first minute). Its hover card shows the essentials; hold **Shift** for the details (also in other tooltips with a *Shift: details* line); Show on mouseover; Hide in combat; auto-pause when idle; auto-start in the chosen farm (off by default).
- **The arrow** (left edge of the title row) cycles the window: Full -> Vertical -> Horizontal ->
  Micro -> Full; right-click goes back. Settings -> Session -> *Arrow cycles through* leaves layouts out.
  The other header buttons are the same everywhere: module menu, R, eye, Rec, main window, X.
- **Micro**: one small line: the arrow, **GP/H** (the same number; gold and silver, `—` for the
  first minute), the session time, the **module menu** button, **R** (Reset: a passive session asks first) and **X**.
  Hover GP/H or the time for the hover card; drag the line to move it; the grip scales it.
- **Module menu**: the small NgcFarm icon in the header (right end of the title row in the vertical
  panel, first header button elsewhere) opens a grid of up to 4 icons per row: **Farms** (the farm
  list) first, then one icon per available module (Mailer, Destroyer, Finances, Buff, ...); a click only
  opens the window and closes the menu. It closes on a second click, a click elsewhere, Escape or with
  the panel, and opens towards the side of the screen with room. Each icon can be hidden in
  Settings -> Session -> Module menu.

**Farms**
- Each farm: zone, time recorded, kills per mob (by NPC id), the places you killed them (map points;
  seeing one of those mobs elsewhere adds a point too), every item received with its pieces and
  value, coins, XP.
- **Only mobs you killed**: a mob is on a farm only with at least one kill of yours in that farm's
  own data (the recording, the location, the session, or the farm being continued). Seeing,
  targeting or walking past a mob, or kills of it elsewhere (`K: n`), never add it. A kill of yours
  is a mob tagged by you or your group that you or your pet fought, or a corpse you opened; Skinning
  a corpse is not a kill. A recording with no such kill is not saved ("No recorded kills to save.").
- **Gold / hour** = (coins + loot value) / recorded time. **Sample** grade from your own kills and
  time: Bronze 20 kills and 5 min, Silver 75 and 15, Gold 200 and 30 (both needed).
- **Pictures and links**: a portrait for each mob and an icon for each item; left-click opens one
  small window with the full **Wowhead Forever** link selected (Ctrl+C to copy, Escape closes).
  Portraits: the mob's display id once learned (target, mouseover, nameplate), the live portrait while
  the mob is around, otherwise the game's own model of that NPC id with the portrait camera; a
  placeholder only while it loads or when the client cannot show that NPC (its link still works).
- **Item categories** (3.5): the farm's loot list is grouped by the item class the game gives
  (Trade Goods, Consumable, Weapon, Armor ... in its own language), in a stable order (class id,
  Other last), the value sort inside each group. A header shows the arrow, the category, the number
  of different items and the group's value at current prices (`*` = an item without a price); a click
  folds or opens it. Open by default, remembered per farm (`NgcFarmDB.lootGroups`), kept through price
  and data refreshes. An item whose data has not loaded yet waits in **Other** and moves to its
  group when it arrives. Folding only changes the view: Total, Loot and gold/h count every item.
- **My drop** per item (`AH • My drop: 12.5% (5/40)`): sources that had the item / sources you
  observed, for the farm's mobs. A source is a corpse you opened alone (area loot is split per corpse
  by the game) or a kill of yours with nothing to loot; several pieces from one corpse count once.
  Skinning is its own population (`Skinning: ...`), never mixed with corpse loot. Raw counts are
  added when sessions are merged, the percentage is computed last. `—` = no source data for it.
- Removing an item (X) takes it off that farm's list **for good**: it never comes back there (new
  drops, Continue, merged sessions). Its pieces, Loot and drop statistics stay, so kills and other
  items' drop chances do not change. Removing a mob (X, confirmed) deletes what it brought into
  that farm: its kills, map points, loot observations and its loot and coins per corpse. Loot of
  unknown source from a session it was killed in is set aside ("Not counted"), never given to the
  other mobs. There is no Restore and the mob is not blocked: a new kill in a later session (Continue
  recording or the active farm) adds it again with only the new numbers. The recorded time stays;
  your `K: n` counts, other farms and the history are never changed.
- **Export / Import** as a text code. An imported farm keeps the sender's numbers apart (shown,
  never your sample or drop chance); your own sample starts at zero.
- The chosen farm's area on the **world map** (OpenMap supported) and the **minimap**; TomTom arrow;
  right-click a farm in the list to preview its area. A small gold **X** marks the chosen or active
  farm's mobs on nameplates while a farm session runs.
- **Archived farms**: farms of the removed 2.x generator that were chosen or active when you
  updated. Preview, **Convert to farm** (its mobs and zone; the sample starts at zero) or delete.

**Values**
- **Coins**: coins you looted (real gold). **Loot**: every item received (corpse, Skinning, chests
  ...) once, at current prices - an estimate, not gold you have sold for. **Total** = Coins + Loot.
- Prices: **Blackthornes TS**, **Auctionator** or **TradeSkillMaster** (DBMarket, DBMinBuyout,
  DBRecent, DBRegionMarketAvg), with *Price fallback* to the next source and then the vendor price.
  Gray items use the vendor price; others the better of vendor and AH after the AH cut. The header
  shows how fresh your AH data is.
- A missing price is never zero: those items add nothing and the value gets a `*`. Outdated AH
  prices (over 48 h) are marked too.

**History**
- Every session: date, duration, farm, value (coins + loot), gold/h, kills, XP; totals, chart of
  the last 30 sessions, farms compared; merge and delete.

**Kill counts on nameplates** - `K: 5` beside enemy nameplates: your kills of that NPC on this
character (Settings -> Your data). Works with Blizzard's and EllesmereUI nameplates.

**Modules** - separate addons that add a page (sidebar -> Modules), e.g. **NgcFarm Mailer**. They
use the global `NgcFarmAPI` (`RegisterModule`, `DB`, `Open`, `UI`, `Money`, `ItemValue`). A module
gets an icon in the session window's module menu: `RegisterModule{..., description, shortcut = {label, action, description, Open, Hint}}`, and
`## X-NgcFarm-Module: <id>` in its TOC lets NgcFarm find it installed before it loads (load on demand).

## Updating from 2.x

The first start of 3.0 moves your saved data to the new model once (`NgcFarmDB.dataVersion = 3`):
- your farms, their ids, names, places, mobs, items, kills, time and exclusions stay as they are;
- an imported farm keeps its numbers as *imported* (not yours) and starts its own sample at zero;
- history entries get one item value (`total - coins`; Skins and Cloth were parts of it, never
  added again); their old fields stay;
- the chosen or active farm of the generator goes to **Archived farms**;
- settings of removed features (modes, Skinning/Tailoring switches, kill-rate and drop-rate models,
  Record custom farms) are removed; your other settings, `K: n` counts and passive session stay;
- a record that cannot be read is set aside in `NgcFarmDB.brokenFarms`, never deleted.

Before changing anything a copy of what changes is kept in the same SavedVariables file
(`NgcFarmDB.backup30`, written once). `/ngc backup` shows it; `/ngc backup restore` puts the 2.x data
back if you want to go back to 2.24.

## Installation

1. Copy `NgcFarm.toc` and the `Core/`, `Data/`, `UI/` and `Media/` folders into
   `World of Warcraft/_forever_/Interface/AddOns/NgcFarm/` (a release zip already contains the
   `NgcFarm/` folder). When updating, delete the old `NgcFarm` folder first: 3.0 no longer ships
   `Data/SpotsExtra.lua`, `Data/RouteData.lua`, `Core/Routes.lua` or `Core/Recommendations.lua`.
2. Restart the game (a reload does not pick up new files).
3. Optional: Blackthornes TS, Auctionator or TradeSkillMaster for AH prices, OpenMap for the map
   overlay, TomTom for waypoints.

### Coming from Skinning Gold 1.x

Remove the old `SkinningGold` folder and copy `WTF/Account/<account>/SavedVariables/SkinningGold.lua`
to `NgcFarm.lua` in the same folder before starting the game; NgcFarm takes the data over.

## Usage

| Command | |
|---|---|
| `/ngc` (also `/ngcfarm`, `/sg`) | open the main window |
| `/ngc hud [reset]` | session window |
| `/ngc start`, `pause`, `resume`, `stop`, `report` | control the session |
| `/ngc fee PERCENT` | Auction House cut (default 5%) |
| `/ngc price ID [COUNT]` | price of an item |
| `/ngc map` | explains the map drawing and nameplate markers |
| `/ngc plates`, `/ngc debug` | kill labels on nameplates: what is shown now; debug lines on/off |
| `/ngc backup [restore]` | the 3.0 migration snapshot; put the 2.x data back |

The main window has a sidebar: **Farms**, **History**, **Settings** and **Modules**. Farms opens the
farm list (with *Archived farms* there when there are some); your farms are never listed in the
sidebar. Settings has sub-pages: Prices, Map, Session, Your data.

**Top loot** (3.3)
- A ranking of **items** (at most 10), not of mobs; coins are never in it. Built from the **loot log**:
  one account-wide record of the loot windows of your own kills, per NPC id and zone - each corpse
  once (by its GUID), opened alone (group loot is not counted), or a kill of yours with nothing to
  loot. Skinning is kept apart. Farms never write to it: saving, merging or deleting farms, or taking
  a mob out of a farm, changes nothing in it. It starts empty when you install 3.3: older kills have
  no per-corpse record and are never used.
- Per pair mob - item: **pieces per kill** (a stack counts whole) and **drop chance** (corpses with
  the item / corpses), from the same corpses. **Value / 100 kills** = pieces per kill x 100 x the
  current AH price of one piece (NgcFarm's price source and fallback, before the AH cut); an item's
  value is its **best** mob, never a sum. A mob counts only with **20 or more** looted kills (raise it
  with *Min. kills*); filters: zone (all, current, one zone you looted in) and item name.
- Each row: place, icon (item tooltip, click: Wowhead Forever link), AH price, change against the
  previous different price of the same source and realm (green up, red down, "—" when there is none),
  value / 100 kills, best source, star, +. Click the row for up to 5 mobs: portrait, where you looted
  it, kills, pieces, per kill, value / 100 and **Open farm** (a choice when several farms have that mob).
- No AH price: "—", not ranked (no vendor price instead); a starred item stays in **Favorites**. No
  gold/h here: there is no reliable time per mob.

## Data and accuracy

- Everything a farm shows comes from your own play. Item values use your latest AH scan; repairs,
  deposits and items that do not sell are not included.
- `Data/NpcNames.lua` holds only NPC names (and the zone of former farming spots), used when the
  client hides a mob's name and as the location of archived farms. No drop or spawn tables.
- Nothing is sent anywhere. Everything is stored in SavedVariables (`NgcFarmDB`, with the loot log
  in `NgcFarmDB.lootLog` and Top loot settings, favorites and price history in `NgcFarmDB.topLoot`; kill counts and
  the passive session per character in `NgcFarmCharDB`).

## Repository layout

```
NgcFarm.toc     the addon's TOC (load order of every Lua file below)
Core/           logic: prices, session, tracking, passive locations, farms, history, migration, modules API
Data/           ImportedPrices.lua (your realm scan) and NpcNames.lua
UI/             main window, session window, map overlay, nameplate markers and kill counts, notice
Media/          textures (.tga)
tools/          price import, release builder and tests (not shipped)
curseforge/     CurseForge listing text and logo
release/        ready-to-install packages (NgcFarm-<version>.zip)
```

| File | |
|---|---|
| `Core/Prices.lua`, `Data/ImportedPrices.lua` | AH and vendor prices |
| `Core/Core.lua`, `Core/Tracker.lua`, `Core/Leveling.lua` | session, coins and loot, kills/busy time, XP |
| `Core/Passive.lua` | places of the passive session, Save recent location |
| `Core/Recorder.lua` | your farms: recording, continuing, merging, mobs and items, drop chances, archive |
| `Core/Migrate.lua` | the 3.0 data migration and its snapshot |
| `Core/LootLog.lua`, `Core/TopLoot.lua`, `UI/TopLootPage.lua` | the loot log, the Top loot ranking and price history, its page |
| `Core/Kills.lua`, `UI/KillPlates.lua` | kill counts per character and NPC id, `K: n` on nameplates |
| `Core/Watch.lua` | auto-pause / auto-start, bag space, players nearby |
| `Core/History.lua`, `Core/Modules.lua` | saved sessions; module registry and `NgcFarmAPI` |
| `UI/UI.lua`, `UI/SessionHUD.lua`, `UI/MapOverlay.lua`, `UI/MobMarkers.lua`, `UI/SampleToast.lua` | main window, session window, map drawing, farm mob markers, sample notice |
| `UI/Media.lua` | mob portraits, item icons, the Wowhead Forever link window |

## Development

Release package: `python tools/build_release.py` writes `release/NgcFarm-<version>.zip`
(version and file list from `NgcFarm.toc`, textures from `Media/`).
`python tools/import_prices.py` imports a Blackthornes TS scan into `Data/ImportedPrices.lua`.

Tests (mocked WoW API, nothing runs the game client):

```sh
texlua tools/test_main_window.lua
texlua tools/test_migration.lua
python -m unittest discover tools -p "test_*.py"   # needs lupa
```
