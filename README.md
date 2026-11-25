# NgcFarm

A farming companion for **WoW Forever** (Classic-era world, Interface 16001).
NgcFarm shows *where* your character makes the most gold and tracks *how much*
you are really making while you farm.

> Formerly **Skinning Gold** (1.x). Version 2.0 is the rebrand to NgcFarm with a
> new interface. See [CHANGELOG.md](CHANGELOG.md).

## Features

**Farms**
- **Farm type** (sidebar): **Skinning**, **Cloth** or **Cloth + Skinning**.
  Around 230 Skinning farms and 270 cloth farms (humanoids dropping Linen to Runecloth),
  generated from the Classic database and Questie, plus hand-picked classics.
  Cloth farms value corpse loot only and need no Skinning.
- **Single Mob**: compare mobs by loot + Skinning value per kill and spawn availability.
- **Extended Farm**: a farm area around each spot. It starts with the main mob and
  adds nearby mobs only when they raise modeled gold/hour, including walking and
  respawn waiting.
- Filters for level, Skinning skill and faction. **No Skinning** mode values corpse loot only.
- A per-item breakdown: drop chance, vendor and Auction House price, value per kill or loop.

**Live session**
- A movable, scalable session window: gold/h, total, XP/h and time to level.
- **Real gold**: coins looted count as real gold. Items are split into corpse loot
  and Skins at current prices.
- Pause / Resume / Stop. Every stopped session goes to History.
- A small gold **X** beside the names of farm mobs (nameplates and tooltips) while a farm runs.
- Skins and Cloth are listed separately only when that farming is switched on;
  otherwise they count as ordinary loot. The XP/h line can be hidden in Options.

**Learns from your play**
- **Your kill rate**: kills and fight/loot/Skinning time are measured per session.
  *Use my kill rate* ranks farms with it.
- **Your drop rates**: drops are counted per mob and shown next to the Classic
  baseline (green *you 38% (34)*). *Use my drop rates* blends them into the values.

**Maps**
- The farm area on the world map (OpenMap supported) and the minimap. It is drawn
  either as one connected outline (default) or as a circle per spawn, with an
  adjustable radius.

**History**
- Every session: date, duration, farm, value (coins + items), gold/h, kills and XP.
  Totals, best gold/h, delete and merge.

**Prices**
- From **Blackthornes TS**, **Auctionator** or **TradeSkillMaster** (chosen in Options),
  with the age of your AH data shown. For TSM, pick DBMarket, DBMinBuyout, DBRecent
  or DBRegionMarketAvg. TSM's data comes from the TSM desktop app (TSM_AppHelper).

**Experimental: record your own farm**
- Turn it on in Options. A **Rec** button appears in the session window: it records the mobs
  you kill (merged into spawn points), your loot, coins, XP and the time spent farming.
- Stop saves a custom farm (Extended Farm → Custom; X on the row deletes it). Its estimate
  blends the recorded gold/h with what the database loot tables predict for the same mobs
  at your kill rate, weighted by the sample grade:
  gold (150+ kills, 45+ min, 85% recorded), silver (75 / 20, 65%), bronze (30 / 10, 45%),
  poor (25%). The grade is shown as an icon beside the farm name.

## Installation

1. Copy the addon files into `World of Warcraft/_forever_/Interface/AddOns/NgcFarm/`.
   This means `NgcFarm.toc`, every `.lua` file listed in it, and the `.tga` textures
   (`ring`, `pill`, `knob`, `logo`, `icon`, `menu`, `mark`, `grade_*`). A release zip already contains
   the `NgcFarm/` folder.
2. Restart the game (a reload does not pick up new files).
3. Optional: install Blackthornes TS, Auctionator or TradeSkillMaster for AH prices, and OpenMap for
   the map overlay.

### Coming from Skinning Gold 1.x

- Remove or disable the old `SkinningGold` addon folder so the two do not run together.
- To keep your history, options and observed drops, copy
  `WTF/Account/<account>/SavedVariables/SkinningGold.lua` to `NgcFarm.lua` in the
  same folder before starting the game. NgcFarm takes the data over on the first start.

## Usage

| Command | |
|---|---|
| `/ngc` (also `/ngcfarm`, `/sg`) | open the main window |
| `/ngc hud` | session window |
| `/ngc start`, `pause`, `resume`, `stop`, `report` | control the farming session |
| `/ngc fee PERCENT` | Auction House cut (default 5%) |
| `/ngc price ID [COUNT]` | price of an item |
| `/ngc map` | explains the map drawing and nameplate markers |

The main window has a sidebar with the pages (**Farming**, **History**, **Options**),
the modes and tools. Its size is set with **Window Scale** in the header (60–150%, saved).

## Data and accuracy

- Spawn positions, respawn timers and drop rates are a **Classic baseline**
  (wowforeverfriends.org / Questie), not verified Forever data. Your own drop rates
  and kill rate can refine the values.
- Item values use your latest AH scan. Repairs and failed auctions are not included.
- Nothing is sent anywhere. Everything is stored in SavedVariables (`NgcFarmDB`).

## Repository layout

```
NgcFarm.toc, *.lua, *.tga   the addon (load order in NgcFarm.toc; logo/icon/UI textures)
tools/                       data generators, updater, release builder and tests
curseforge/                  CurseForge listing text and logo
release/                     ready-to-install packages (NgcFarm-<version>.zip)
```

Main modules:

| File | |
|---|---|
| `Prices.lua`, `ImportedPrices.lua` | AH and vendor prices |
| `Spots.lua`, `SpotsExtra.lua`, `RouteData.lua` | farm data (generated, see tools; spawn counts from Questie) |
| `Recommendations.lua`, `Routes.lua` | Single Mob ranking, Extended Farm model, background ranking |
| `Core.lua`, `Tracker.lua`, `Leveling.lua` | session, real gold, kills/busy time, observed drops, XP |
| `History.lua`, `Recorder.lua` | saved sessions and recorded custom farms |
| `MobMarkers.lua`, `SessionHUD.lua`, `MapOverlay.lua`, `UI.lua` | nameplates/tooltips, session window, map drawing, main window |

## Development

The data tools need Python 3. Network access is needed for `www.wowforeverfriends.org`.

```sh
python tools/update_data.py --addons "<game>/Interface/AddOns"   # refresh spawns, loot tables and generated farms
python tools/update_data.py --dry-run                             # compare only
python tools/generate_spots.py --addons "<game>/Interface/AddOns" # SpotsExtra.lua
python tools/generate_route_data.py                               # RouteData.lua
```

Release package: `python tools/build_release.py` writes `release/NgcFarm-<version>.zip`
(version and file list from `NgcFarm.toc`).

Downloaded source data is cached in `tools/.route-cache/` (not in git).

Tests (mocked WoW API):

```sh
texlua tools/test_routes.lua
texlua tools/test_leveling.lua
python -m unittest discover tools -p "test_*.py"   # needs lupa; test_update_data needs tools/.route-cache
```
