# NgcFarm

A farming companion for **WoW Forever** (Classic-era world, Interface 16001).
NgcFarm shows *where* your character makes the most gold and tracks *how much*
you are really making while you farm.

> Formerly **Skinning Gold** (1.x). Version 2.0 is the rebrand to NgcFarm with a
> new interface. See [CHANGELOG.md](CHANGELOG.md).

## Features

**Farms** (500, all generated from public Classic-baseline data and Questie)
- **Skinning / Tailoring switches** (icons beside *Farm areas* / *Custom*): detected from your
  character (Skinning learned → Skinning farms, Tailoring learned → cloth farms); left-click
  toggles, right-click goes back to automatic. With Skinning off every farm is valued as corpse
  loot; with both off every farm is listed as loot only.
- **Single Mob**: compare mobs by loot + Skinning value per kill and spawn availability.
- **Extended Farm**: a farm area around each spot. It starts with the main mob and adds nearby
  mobs only when they raise modeled gold/hour, including walking (respawn times are not
  modeled: every spawn is assumed to be up).
- Filters for level, Skinning skill and faction; a per-item breakdown (drop chance, vendor and
  AH price, value per kill or loop).
- **Right-click a farm**: the world map opens at its zone with the farm's spawn area drawn.
- **TomTom**: with TomTom loaded, *TomTom arrow* in the details points to the farm.

**Live session** (session window, movable and scalable)
- Gold/h, total, kills, XP/h and time to level; Pause / Resume / Stop; every session goes to History.
- **Passive tracking** (Options → Session → *Passive tracking*, on by default): when no farm is
  active and nothing is recorded, the window still counts kills (by NPC id), loot, coins, XP and
  time wherever you are - shown as **Passive** with the place you are in. Changing places never
  resets it: each stay in a subzone is kept as a recent location (map and subzone, time, active
  time, kills per mob, loot, coins, where the mobs were); coming back is a new stay. A session, an
  active farm or a recording pauses it, and it goes on afterwards with its counters; it also comes
  back after a /reload. Session statistics only: no farm is changed, no history entry, no drop data
  per NPC. Turning it off stops only this; farms, recordings and `K: n` go on.
- **R** (header, passive mode only) resets the passive session after a confirmation: its counters
  and recent locations are cleared and a new one starts here. Saved farms, `K: n`, history and
  settings stay. Blocked while a recent location's summary is open.
- **Active farm**: *Farm this* on a farm's details (looking at a farm never activates it) starts a
  new session (counters at 0) for that farm. The mode line shows *Active farm: name*; kills and
  loot of the farm's own mobs are added to the farm by themselves - **This session** and **Farm
  total** (saved + this session) in the window. A custom farm gets the increment merged once per
  session id when the session ends (Stop, another farm, a recording, Reset, logout or /reload, after
  which the farm is active again with a new session). Nothing from before the start counts, and
  loot of a corpse killed before the start stays out of the farm. Stop returns to Passive; the last
  session stays in the report and the hover card.
- **Real gold**: coins looted are real gold; items are split into corpse loot, Skins and Cloth at
  current prices (Skins / Cloth only when that farming is on).
- **Kills** from nameplate deaths and loot windows - only mobs you fought (your target, on your
  threat table or targeting you, not tapped by others).
- **Collapse** (chevron) to a two-line bar with the total and kills; hover it for a live card
  with every detail. While levelling the bar also shows **TTL** (time to next level, e.g.
  `TTL: 1h 24m`) at its right end; hover TTL for the XP/h it comes from. Total-only, XP/h,
  time to level on the bar, font size and opacity in Options.
- A small gold **X** beside farm mobs on nameplates and tooltips while a farm runs.
- Options → Session: **auto-pause** when idle (on, 3 min; idle time not counted, fighting
  resumes), **auto-start** in the chosen farm, **bag space** (free slots and when they will be
  full) and **players nearby** (crowding, with a better farm to try) - the last three off by default.

**Learns from your play**
- **Your kill rate**: kills and fight/loot/Skinning time per session (*Use my kill rate*).
- **Your drop rates**: drops counted per mob, shown next to the baseline (green *you 38% (34)*);
  *Use my drop rates* blends them in.

**Maps**
- The farm area on the world map (OpenMap supported) and the minimap: one connected outline
  (default) or a circle per spawn, adjustable radius.

**History**
- Every session: date, duration, farm, value (coins + items), gold/h, kills and XP; totals, best
  gold/h, delete and merge.
- **Chart**: gold/hour of the last 30 sessions with the average. **Farms**: your farms compared
  (sessions, time, average and best gold/h, kills/h).

**Prices**
- **Blackthornes TS**, **Auctionator** or **TradeSkillMaster** (DBMarket, DBMinBuyout, DBRecent,
  DBRegionMarketAvg; data from the TSM desktop app), with the age of your AH data shown.
- **Price fallback** (on by default): an item your source has no price for takes the next source
  that has one (TSM → Auctionator → Blackthornes), then the vendor price.

**Custom farms** (Options → Your data → *Record custom farms*)
- A **Rec** button in the session window records the mobs you kill (spawn points), the loot per
  mob, coins, XP and time; the title shows the live sample grade.
- **Stop** opens a summary (grade, estimate, mobs, kills, gold, loot): rename the farm (first mob
  killed by default), take mobs out (their kills and loot go too) and **Save**, **Later** (keep it
  unsaved, also over /reload) or **Discard** (click twice). A recording in progress at /reload or
  logout comes back unsaved after login.
- **Rec in passive mode** asks: **Start new recording** (from now on, nothing from before), **Save
  recent location** (the newest place with kills - where you are, or the last place you left - with
  its time, kills and active time shown first; greyed out with a reason when there is none),
  **Continue farm** when a saved farm is here, or **Cancel**. Save recent location opens the summary
  of a fixed copy of that place: mobs, loot, drop counts, sample grade, **Save** / **Cancel**. Take
  out mobs or items first if you like (only the farm changes, never your session data). The farm
  gets the real sample: kills, active time, observed corpses, items and positions. A saved place is
  never offered or saved twice; kills there afterwards are offered as a new part.
- **Rec starts or continues**: outside passive mode, with no saved custom farm here, Rec starts a
  new recording at once. Standing in a saved farm again (within 100 yd of its spawn points, same instance; a farm known
  only by its zone counts "in this zone") a small arrow appears beside Rec, and Rec asks: **New
  session** (a separate recording, saved as a new farm; saved farms are not changed), **Continue
  farm** (adds this session to the named farm) or **Cancel**. Several farms there: you choose one,
  nothing is picked for you. Also *Continue recording* on the farm's details page. Being in a farm
  never starts recording; while recording Rec stops, and an unsaved recording opens its save window.
  The new session is merged on **Save changes** (once: a session is never added twice); the save
  window shows the farm so far, this session and the result.
- **My kills** per mob (by NPC id) on the farm and, while continuing, "21 saved + 9 this session =
  30". **My drop chance** per item = corpses that had it / corpses observed (corpses opened alone
  while recording, area loot split per corpse by the game, plus kills of yours with nothing to
  loot), e.g. `20.0% — 6/30 obs. • 11 pcs`; raw counts are merged, never percentages. Kills not
  looted, corpses opened in a group, chests and quest rewards count as received loot only. Farms
  recorded before 2.12 keep everything but have no loot observations until continued.
- Extended Farm → **Custom**: grade icons (bronze 20+ kills & 5+ min, silver 75 & 15, gold 200
  & 30, poor below bronze), rename, remove mobs, delete, **Export** / **Import** as a text code. A chosen custom
  farm marks only its own mobs. Estimates blend the recording with the database loot tables at
  your kill rate, weighted by the grade.
- **Remove items from a farm's list**: a red **X** beside each item, in the save window before
  saving and in the farm's details later. The item leaves only that farm's list and its estimate:
  not your bags, not other farms; kills, drop chances, pieces received and the totals you earned
  stay. **Undo** / **Removed items** → **Restore** brings it back with all its statistics. In the
  save window the change is stored with Save / Save changes (Discard keeps the saved farm); in the
  details it is saved at once. Removed items stay removed when they drop again while continuing.
- **Sample notice** (Options → Session → *Show sample grade-up notice*, on by default): while
  recording or farming a custom farm, a short notice at the top of the screen when the farm reaches Bronze, Silver or Gold,
  with the kills and minutes that grade needs and the farm's values now (a continued farm counts
  its saved kills and time). No sound; it takes no clicks.
- No limit on the number of custom farms and nothing is deleted automatically; Options → Your data
  shows how many are saved and their estimated size (past 100: a reminder that they slow login).

**Reading the numbers** (the window keeps them short; the details are here and in tooltips)
- **Est. / hour** of a custom farm: the value of the listed items per recorded hour at current
  prices (coins are separate, under Kills / hour). It blends your recording with the database loot
  tables of the same mobs at your kill rate; the recording's share follows the sample grade (gold
  85%, silver 65%, bronze 45%, poor 25%), or 100% when the database knows under half of the kills.
  The card's tooltip shows the real share and, only when there are some, the removed items.
- **Sample** grades (2.20): bronze 20+ kills and 5+ min, silver 75+ and 15+, gold 200+ and 30+,
  otherwise poor. Both are needed (qualifying kills and recorded/active time); a value equal to a
  threshold counts. The grade is never stored: saved farms are graded from their own kills and time,
  so they follow the thresholds at once, without a burst of notices. The card's tooltip shows the
  next grade with your kills and minutes against its needs, and all thresholds.
- **Points on the map**: kills and sightings of one mob within 15 yd are one point; a sighting is
  where you stood when its nameplate appeared, so points are approximate, not confirmed spawns.
- **Drop chances** (line over the loot table): corpses that had the item / corpses observed; under
  20 observed corpses it is marked as a small sample.
- **Session window**: Total = coins looted + items at current prices; a `*` beside Gold/h means
  items without a price (they add nothing) or outdated AH prices (over 48 h); hover Gold/h.
- **While you farm**: auto-pause after the set minutes without kills, loot or combat (the idle time
  is not counted) and only entering combat resumes it; bag space projects the loot rate of the last
  15 minutes; players nearby counts nameplates of the last minute and mobs tapped by others in the
  last 5 minutes. The AH cut defaults to 5% (also `/ngc fee PERCENT`).

**Kill counts on nameplates** (Options → Your data → *Show kill counts on nameplates*, on by default)
- `K: 5` beside an enemy NPC's nameplate (`K: 0` for one you have no recorded kills of): your
  kills of that NPC on this character, in and out of sessions (your or your pet's kills that you
  fought, or corpses you opened; each corpse once). NPCs with the same name but a different NPC id
  are counted apart; players get no label. Only kills NgcFarm recorded (2.13 and later), not the
  character's whole history; farm statistics and drop chances are separate. Turning it off hides
  the labels; counting goes on. Below the switch: *Recorded: 5 kills • 1 NPC type*.
- Works with Blizzard's nameplates and with EllesmereUINameplates (the label sits right of the
  health bar, past WoW Forever's level box). Other nameplate addons are not tested.
- `/ngc plates` lists the nameplates on screen with their labels; `/ngc debug` turns on a chat
  line for every label placement and every counted kill (for a test in the game).

**Modules** (sidebar → Modules)
- Separate addons that add a page to NgcFarm, e.g. **NgcFarm Mailer**. A module lists
  `## Dependencies: NgcFarm` and registers itself with `NgcFarmAPI.RegisterModule{id, name,
  description, Build(page, api), OnShow(page)}`; `NgcFarmAPI.DB(id)` is its saved table,
  `NgcFarmAPI.Open(id)` opens its page, `NgcFarmAPI.UI` gives the NgcFarm look (THEME, label,
  button, toggle, edit, skin, tooltip, Money) and `NgcFarmAPI.ItemValue(item, count)` values items
  the way NgcFarm does (AH after the cut or vendor; nil without a price).
- **NgcFarm Mailer** (repo `NgcFarm_Mailer`): at a mailbox, lists what in your bags can be mailed
  (with values), fills mail to your banker (never sends), Take All on the banker, ignore list and
  a history of what went to the banker.

**NgcFarm Downloader** (separate Windows tool, repo `ngcfarm_downloader`)
- Keeps `Data/SpotsExtra.lua` and `Data/RouteData.lua` current (spawns, loot, farms), once a day or on
  demand, with backups and a summary of what changed; the main window shows when it last ran.

## Installation

1. Copy the addon files into `World of Warcraft/_forever_/Interface/AddOns/NgcFarm/`.
   This means `NgcFarm.toc` and the `Core/`, `Data/`, `UI/` and `Media/` folders. A release zip
   already contains the `NgcFarm/` folder. Since 2.11.1 the files live in those subfolders: when
   updating from 2.11.0 or older, delete the old `NgcFarm` folder first (or delete the old `*.lua`
   and `*.tga` files next to `NgcFarm.toc`); they are no longer loaded, only left behind.
2. Restart the game (a reload does not pick up new files).
3. Optional: Blackthornes TS, Auctionator or TradeSkillMaster for AH prices, OpenMap for the map
   overlay, TomTom for waypoints, NgcFarm Downloader for current data.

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
| `/ngc plates`, `/ngc debug` | kill labels on nameplates: what is shown now; debug lines on/off |

The main window has a sidebar with the pages (**Farming**, **History**, **Options**) and the modes
(Single Mob, Extended Farm). Options has sub-pages: Prices & results, Map, Session, Your data. The
window size is set with **Window Scale** in the header (saved).

## Data and accuracy

- Spawn positions and drop rates are a **Classic baseline**
  (wowforeverfriends.org / Questie), not verified Forever data. Your own drop rates
  and kill rate can refine the values.
- Item values use your latest AH scan. Repairs and failed auctions are not included.
- Nothing is sent anywhere. Everything is stored in SavedVariables (`NgcFarmDB`; kill counts per
  character in `NgcFarmCharDB`).

## Repository layout

```
NgcFarm.toc     the addon's TOC (load order of every Lua file below)
Core/           logic: prices, rankings, routes, session, tracking, history, recorder, modules API
Data/           data files: ImportedPrices.lua and the generated SpotsExtra.lua, RouteData.lua
UI/             windows and drawing: main window, session window, map overlay, nameplate markers
Media/          textures (.tga): logo, icon, switches, grade badges, buttons, map ring
tools/          data generators, updater, release builder and tests (not shipped)
curseforge/     CurseForge listing text and logo
release/        ready-to-install packages (NgcFarm-<version>.zip)
```

Main modules:

| File | |
|---|---|
| `Core/Prices.lua`, `Data/ImportedPrices.lua` | AH and vendor prices |
| `Data/SpotsExtra.lua`, `Data/RouteData.lua` | farm list and route data (generated, see tools / NgcFarm Downloader) |
| `Core/Recommendations.lua`, `Core/Routes.lua` | Single Mob ranking, Extended Farm model, background ranking |
| `Core/Core.lua`, `Core/Tracker.lua`, `Core/Leveling.lua` | session, real gold, kills/busy time, observed drops, XP |
| `Core/Kills.lua`, `UI/KillPlates.lua` | kill counts per character and NPC id, `K: n` on nameplates |
| `Core/Watch.lua` | auto-pause / auto-start, bag space, players nearby |
| `Core/History.lua`, `Core/Recorder.lua` | saved sessions and recorded custom farms |
| `Core/Modules.lua` | module registry and the global `NgcFarmAPI` |
| `UI/MobMarkers.lua`, `UI/SessionHUD.lua`, `UI/MapOverlay.lua`, `UI/UI.lua` | nameplates/tooltips, session window (summary of recordings), map drawing (preview, TomTom), main window |
| `UI/SampleToast.lua` | the sample grade-up notice |

## Development

The data tools need Python 3. Network access is needed for `www.wowforeverfriends.org`.

```sh
python tools/update_data.py --addons "<game>/Interface/AddOns"   # refresh spawns, loot tables and generated farms
python tools/update_data.py --dry-run                             # compare only
python tools/generate_spots.py --addons "<game>/Interface/AddOns" # Data/SpotsExtra.lua (every farm)
python tools/generate_route_data.py                               # Data/RouteData.lua
```

Release package: `python tools/build_release.py` writes `release/NgcFarm-<version>.zip`
(version and file list from `NgcFarm.toc`, textures from `Media/`).

Downloaded source data is cached in `tools/.route-cache/` (not in git).

Tests (mocked WoW API):

```sh
texlua tools/test_routes.lua
texlua tools/test_leveling.lua
python -m unittest discover tools -p "test_*.py"   # needs lupa; test_update_data needs tools/.route-cache
```
