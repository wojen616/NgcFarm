# NgcFarm changelog

## 3.13.0 — Module menu button in Micro (2026-12-22)
- **Micro: the module menu button** (the small NgcFarm icon) on the right, first of the buttons,
  as in every layout: `[arrow]  GP/H …  1:23:45  [icon] [R] [X]`. It opens the same menu. No
  icon to show (all hidden in Options): no button and no room kept.

## 3.12.2 — Clearer settings texts (2026-12-21)
- **Settings**: shorter, clearer descriptions and tooltips (prices, map, nameplates, session window,
  while you farm); *Show XP/h* and *Total only* got tooltips; *Show time to level when collapsed* is
  now *Show TTL in small layouts*; the heading *Module shortcuts* is now *Module menu*, where those
  icons live since 3.7.0; *Window scale* in sentence case.
- **Bags**: "Ordinary bags" is now "Regular bags" (the same word as NgcFarm Destroyer).
- TOC note shortened. No behaviour changes.

## 3.12.1 — Micro: R works again (2026-12-21)
- **Micro: R (Reset) did nothing in 3.12.0**: the hover area of GP/H and the time reached over R
  and X and took their clicks. It now ends before R again (as in 3.11.0).

## 3.12.0 — One header for every size, the arrow cycles, Settings scroll (2026-12-21)
- **Session window header, the same in every layout**: the arrow at the left edge of the title
  row (Micro: of its line), then the title; on the right the module menu, R, the eye, Rec, main
  window and X, in this order everywhere (the vertical panel has them in their own row under
  the title). Rec is a pictogram in every layout (the tooltip says Rec / Stop).
- **The arrow cycles through the sizes**: Full window -> Vertical -> Horizontal -> Micro -> Full
  window; right-click goes one step back. Tooltip: the current size and where a click and a
  right-click go. A step keeps the window's top-left corner; the session is never touched.
- **Options -> Session -> Arrow cycles through: Vertical / Horizontal / Micro** (all in by
  default; at least one stays). Replaces "Collapsed layout".
- **Micro has X** (hides the window, as everywhere), right of R.
- **Settings scroll**: the sub-pages (Session is the long one) scroll with the mouse wheel or
  the scroll bar above the footer; nothing runs under Reload UI / Close any more.
- **Modules by their short name** in the sidebar (and its order): "Buff", not "NgcFarm Buff"
  (`Modules.Label`: shortcut label, else the TOC's X-NgcFarm-Name, else the registered name).

## 3.11.0 — Micro layout (2026-12-21)
- **Options -> Session -> Collapsed layout: Micro** (next to Horizontal and Vertical; saved in
  `NgcFarmDB.hud.collapsedLayout = 'micro'`, kept over /reload). Collapsed, the session window is
  one line: `[arrow]  GP/H 1,234g 56s   1:23:45  [R]`.
  - **Arrow**: the existing collapse button; switches Micro <-> full window, the session and its
    counters are not touched.
  - **GP/H**: `Session.GoldPerHour` (the GP/H row / Gold / h number); gold and silver, copper
    only under 1 g, gold only from 1,000 g; `—` without a session and for the first minute.
  - **Session time**: `r.elapsed` of the session report (the full window's status clock).
  - **R**: the full window's Reset (`HUD.ResetClick`): a passive session asks first, another
    session starts again at once (same kind).
  - Title, the other header buttons, statistics, TTL, warnings: hidden. Hovering GP/H or the
    time shows the session hover card; the whole line drags the window; the small grip scales it.
  - Widths measured once per font size (GP/H at 999g 99s *, clock 88:88:88; coin icons added
    when the client leaves them out of the width): values never move or overlap anything.
- The full window, Horizontal and Vertical are unchanged.

## 3.10.0 — Shorter tooltips, vertical by default, resize grip when collapsed (2026-12-10)
- **"NgcFarm session" hover card**: what you read while farming comes first (Mode, Status, GP/H,
  Total, Kills with k/h, XP/h, missing prices, Bags, a crowded spot, the recording and its sample,
  the active farm). Coins / Loot split, bag split, GP/H time and its note, location, lifetime
  kills, last session, next sample grade and the Rec hint are **under Shift** (a grey
  "Shift: details" line says so). Pressing or releasing Shift redraws the open tooltip.
- Same Shift details in other tooltips (`{text, more = true}` in HUD.Tip and UI.Tooltip).
  Shortened: kills row ("Kills": count · k/h), Bags (split + rate, no repeat of the title),
  Passive, XP / hour, Gold / hour, the recording window's Decide later / Cancel / Discard /
  Remove this mob / Remove, Remove this mob on a farm, the farm cards, Merge sessions, module
  menu options and Top loot (price change, value, AH price, source, looted kills).
- **Collapsed layout: Vertical is the default** (no saved choice = vertical); choosing Horizontal
  in Options -> Session is kept as before.
- **Resize grip in the collapsed window too** (bottom-right, 10 px in the corner padding;
  16 px in the full window). Drag scales the window, right-click resets to 100%, as before.

## 3.9.0 — XP hidden at max level (2026-12-10)
- **At max level (WoW Forever: 60) every XP display is gone**, not shown as 0, `—` or "max level":
  the full window's XP/h line (with "level in"), TTL on the horizontal bar and the vertical panel's
  TTL row (and its tooltip), the XP/h row of the "NgcFarm session" hover card, XP in the recording /
  location summary and its notes, and XP/h / XP on the farm details cards. The rows close up and the
  windows take their height (and the bar its width) as without them; GP/H, Total, coins, loot,
  kills, k/h and bags stay.
- **One check**: `ns.Leveling.ShowXPStats()` (via `Leveling.AtMaxLevel`). The limit comes from the
  Forever client API (IsPlayerAtEffectiveMaxLevel / IsLevelAtEffectiveMaxLevel,
  GetMaxLevelForPlayerExpansion, GetMaxPlayerLevel, MAX_PLAYER_LEVEL), 60 only when the client
  gives none - never a retail constant.
- **Detected on login, /reload and the level-up itself**: PLAYER_LEVEL_UP's new level is used at
  once (UnitLevel can still give 59) and the window is refreshed in the same moment. The XP to the
  end of level 59 still counts in the session.
- Below max level nothing changes (the XP-disabled note now reads "XP/h: — (XP disabled)").
  Saved XP, sessions and history are not touched: History still shows the XP of older sessions.

## 3.8.1 — "Kills:" label back in the kills row (2026-12-10)
- The vertical panel's kills row is `Kills: [skull] 12 · 40 k/h` again with its label (same gold
  colour as GP/H and Total), then the skull, the count and k/h as in 3.8.0. The panel's width is
  measured with the label, so a six-digit count and a five-digit k/h still fit.

## 3.8.0 — Kills per hour in the vertical panel (2026-12-10)
- **Kills row with a skull and k/h**: the vertical collapsed panel shows `[skull] 125 · 340 k/h`
  instead of `Kills: 125`. The skull is the game's own raid target marker (cell 8 of
  `Interface\TargetingFrame\UI-RaidTargetingIcons`, the sheet Forever's own unit menu uses), as
  tall as the row's font; no new graphics.
- **k/h = kills of the current session / the same session time as GP/H** (idle included in
  Passive, stands during an explicit pause, kept over a /reload). The first 60 seconds show
  `— k/h`, then a whole number. It follows the time every second, not only a kill. Reset and R
  clear the kills and k/h with the time.
- **One calculation**: `Session.KillsPerHour(r)` (shares GP/H's per-hour rule) feeds the row, the
  report (`killsPerHour`, new `killsPerHourReady`) and the hover card's Kills row (now `125  (340 k/h)`).
- **Tooltip of the kills row**: "Kills this session · average kills per hour" with the kills, the
  average and the session time. The hover card stays over GP/H and Total; the row still drags the window.
- The panel's width is measured for a six-digit kill count and a five-digit k/h. Horizontal bar,
  full window, other rows and buttons unchanged.

## 3.7.0 — Module menu behind the NgcFarm icon (2026-12-09)
- **The row of module icons is gone** from the session window (every layout). The window is as tall
  as without modules again; GP/H, Total, Kills and TTL move up under the header buttons.
- **NgcFarm icon in the header**: a small button with NgcFarm's own icon. Vertical panel: right end
  of the title row (the title stops before it). Full window and horizontal bar: the first header
  button, where R used to start (the window is 21 px wider; R, the pictogram, the eye and the other
  buttons keep their order). A click opens or closes the menu and never starts moving the window.
- **Module menu**: a small dark panel with a gold border and a compact grid of icons, at most 4 per
  row, as tall as the icons need: **Farms** first, then every module that can be used now (loaded, or
  load on demand), e.g. Mailer, Destroyer, Finances and **NgcFarm_Buff** when it is installed.
  Disabled or missing addons leave no empty cell. Each icon keeps its action (opens the module's
  window, loads a load-on-demand module first) and has a tooltip: name, short description (the
  module's `description`, else its TOC Notes) and what a click does.
- Closes on a second click on the button, a click anywhere else, **Escape**, choosing a module, and
  with the window (hidden, faded out by Show on mouseover, hidden in combat). While open it keeps a
  Show-on-mouseover window shown.
- Opens below the button with its right edge under the button (into the window); near the bottom
  edge it opens above, near the left edge to the right, and it is always held inside the screen. It
  follows the window when it is moved or scaled (window scale and UI scale).
- Options -> Session -> Module shortcuts still hides single icons (now in the menu); with no icon
  left the button goes too.
- Module API: `shortcut.description` (optional) for the tooltip; TOC `X-NgcFarm-Description` / `Notes`
  are used for modules that are not loaded yet.
- Tests: `tools/test_shortcuts.lua` rewritten for the menu (13: header button, no row, grid, hidden /
  missing modules, tooltips, opening modules, load on demand, every way of closing, placement at
  screen edges and scales, scans); the old failures (pre-3.4.1 layout) are gone; passive / leveling /
  main-window tests updated for the button. Whole suite 46 OK. Not tested in the game client.

## 3.6.2 — GP/H from the whole session (2026-12-09)
- **Cause of the wrong GP/H** (e.g. ~1,418g/h after 5g): in Passive the auto-pause (3 min without
  kills, loot windows or combat) paused the session **and took the idle minutes off its clock**, so
  the passive clock held only the seconds around fights (0:12 for 5 kills) while the loot was the
  whole session's. Loot and time were the same session; zone changes and /reload kept both (no
  reset); bag contents are never counted (only "You receive loot" / coin chat lines). Loot received
  while auto-paused (gathering, chests without a fight) was even dropped.
- **Passive is never paused for idling** any more: its clock keeps the idle time while tracking is
  on, loot received while idle counts, the status shows *Passive (idle)* as before. The location
  history (recent-location farms) still counts active seconds only. Farm / recording sessions keep
  their auto-pause (idle time not counted there, unchanged).
- **One GP/H calculation** (`Session.GoldPerHour`): Total / session time, no cap and no factor.
  The first **60 seconds** show **GP/H: collecting data…**; then the average of the whole session,
  refreshed every second without new loot. The panel's GP/H row, the full window's *Gold / h* row and
  the hover card use it (`report.perHour` / `perHourReady` come from it too).
- Hover card: **GP/H** (exact), **GP/H time** (the time used, *idle included* in Passive) and a note:
  loot is valued at the chosen price source, an estimate, not necessarily gold earned.
- An explicit pause stops time and loot (as before); a reset (Reset, passive R) clears time, loot and
  GP/H together; /reload brings the passive session back with its time and loot (time offline not
  counted, as before).
- Tests: `tools/test_visibility.lua` GP/H tests rewritten (start / 12 s / 59 s / 60 s, the 5g in
  10 min with 8 min idle = 30g/h check, loot while idle, pause / resume, reset and R, zone change,
  /reload); passive, leveling, session-stats and HUD tests updated to the new rules. Pre-existing
  failures unchanged (`test_shortcuts.lua` 11/13, one `test_main_window.lua` case). Not tested in
  the game client.

## 3.6.1 — Reagent Bag in "Bags: X free" (2026-12-09)
- **Fixed**: the free-slot counter (Options -> *Bag space*) counted only the backpack and bags 1-4,
  so it showed too little room with a Reagent Bag equipped. **Bags: X free** is now the sum of the
  free slots in the backpack, the ordinary bags and the Reagent Bag (e.g. 9 + 2 -> *Bags: 11 free*).
- Bag ids come from the client: `Enum.BagIndex.Backpack` / `ReagentBag` and
  `Constants.InventoryConstants.NumBagSlots` / `NumReagentBagSlots` (no fixed slot number; a client
  without `ReagentBag` has no Reagent Bag). The bank (character / account tabs) and the keyring are
  never counted; profession bags still are not. The Reagent Bag counts whatever bag family it reports.
- **full in ~Y min** uses the same bags. The rate is the slots filled, corrected by bags put on or
  taken off (from the bag sizes), so equipping a new bag no longer upsets the forecast.
- The warning (red) also shows when the ordinary bags are full and only Reagent Bag slots are left.
- Still one **Bags** row. Its tooltip in the full window and the collapsed hover card show the split:
  ordinary bags + Reagent Bag (free of slots), with a note that Reagent Bag slots take only reagents.
- Refreshed at once on `BAG_UPDATE_DELAYED` (contents) and `BAG_CONTAINER_UPDATE` (bags put on or
  taken off), besides the window's one-second refresh.
- Tests: three new bag tests in `tools/test_visibility.lua` (20 OK); the old bag test in
  `test_main_window.lua` passes unchanged. `test_shortcuts.lua` 11/13 and one `test_main_window.lua`
  case still fail exactly as before (pre-3.4.1 icon layout). Not tested in the game client.

## 3.6.0 — GP/H in the collapsed panel (2026-12-09)
- The **vertical collapsed panel** (e.g. *NgcFarm  Passive*) has a new row **GP/H** right above
  **Total**: GP/H, Total, Kills, TTL.
- GP/H = the Total shown below it / the session time in hours, from the same report (same price
  source, same `*` for unpriced or stale prices, same gold / silver / copper icons and the same
  compact gold-only form from 1,000 g). The time is the session clock (not TTL): it stands while the
  session is paused and starts from 0 after **R** (reset), so GP/H stands / resets with it.
- No time yet (a fresh session or after a reset): **GP/H: —**, never a division by zero.
- Refreshed every second while the window is shown, so it follows the time going by, not only loot.
- The panel width is measured for the GP/H text too and its height grows by one row; the module
  icons, buttons, their actions, the hover card (now over GP/H, Total and Kills) and the saved
  position are unchanged. The horizontal bar and the full window (it already has *Gold / h*) are
  not changed.
- Tests: two new GP/H tests and the vertical layout tests extended in `tools/test_visibility.lua`
  (17 OK). `test_shortcuts.lua` / one `test_main_window.lua` case still fail exactly as before
  (expect the pre-3.4.1 icon layout). Not tested in the game client.

## 3.5.1 — Category fold fix (2026-12-05)
- **Fixed**: a click on a loot category header froze the game for seconds and the group stayed open.
  The click method `UI:ToggleLootGroup` had the same name as the fold-state function
  `UI.ToggleLootGroup`, replaced it and called itself without end (stack overflow), so the state was
  never changed.
- A header click now only changes the view: the farm's fold state flips (`NgcFarmDB.lootGroups`),
  the rows already painted are hidden or shown, the arrow and tooltip follow, the rows and buttons
  below move and the page height / scroll range follow (no empty space left). No prices, farm
  evaluation, drop statistics or window redraw on a click. Rows of folded groups are painted with
  the list (hidden), so opening a group needs no refill.
- No tests written or run for this release (asked).

## 3.5.0 — Loot in item categories (2026-12-05)
- The **loot list of a farm** is grouped by **item class from the game** (`GetItemInfoInstant`, the
  class id to group by, `GetItemClassInfo` for the localized name); no item id lists. Stable order by
  class id, **Other** last; inside a group the list keeps its value sort. Only categories with items.
- **Collapsible headers** across the whole table (same look as the Mailer lists: gold arrow, class
  name, number of different items) plus the group's **value** under the Value column at current
  prices (`*` when an item of the group has no price). A click on the header folds / opens it;
  icon, name, prices and X keep their own clicks.
- Open by default; the state is kept **per farm** in `NgcFarmDB.lootGroups[farmID]` and survives
  price and data refreshes (deleting the farm forgets it). Folding removes the hidden rows' space,
  the scroll range follows and the scroll position stays.
- An item without loaded data waits in **Other**; when its data arrives the window refreshes and it
  moves to its category.
- Rows unchanged: Item, Pieces, Vendor / item, AH net / item, Value, X, icons with the Wowhead
  Forever link, tooltips, AH / Vendor, My drop and Skinning, permanent removal. Removing an item
  updates its group's count and value; an empty group goes. Total, Loot and gold/h still count every
  item, folded or not.
- No tests written or run for this release (asked).

## 3.4.1 — Farms shortcut, centred icons (2026-12-04)
- **Farms icon** first in the session window's shortcut row (the NgcFarm logo): opens the main window
  on the farm list. Tooltip "Farms — Open farm list". Always available, with or without modules; its
  own switch in Settings -> Session -> Module shortcuts (on by default, `NgcFarmDB.hud.shortcuts.farms`).
- The icons are **centred** in the window with equal gaps (each row when they wrap) and centred again
  when an icon is shown or hidden; no holes. Still above Total; Show on mouseover and Hide in combat
  unchanged.
- Tests were not updated for this release (asked): `tools/test_shortcuts.lua` still expects
  left-aligned icons without Farms.

## 3.4.0 — Module shortcuts in the session window (2026-12-04)
- **Module shortcuts**: a row of small icons (each module's own logo) above Total in every layout of
  the session window: under the header buttons in the collapsed bar (horizontal and vertical), above
  the statistics in the full window. A click opens the module's window through its public interface
  only (Mailer: its window at a mailbox, its page elsewhere; Destroyer: its page; Finances: its
  window) - it never sends mail, deletes items or starts anything. Tooltip: "Mailer — Open mailer",
  "Destroyer — Open bag cleanup", "Finances — Open account finances", plus the module's context line.
  A module that cannot open now says why in one chat line instead of an error.
- **From the module registry**: `NgcFarmAPI.RegisterModule` takes an optional `shortcut` table
  (`label`, `action`, `icon`, `Open`, `Hint`; `false` for none); a module without it gets one that
  opens its page. API version 3. Nothing in the session window knows a module by name.
- **Availability** from the client's addon list (`C_AddOns`, WoW Forever): a module addon declares
  `## X-NgcFarm-Module: <id>` (plus optional `X-NgcFarm-Name` / `X-NgcFarm-Action`) in its TOC, so an
  installed module is found without loading it. Loaded: shown. Load on demand: shown (desaturated),
  the first click loads it, then opens it. Disabled or uninstalled: no icon. The list is read when the
  session window opens, on the Session options page and when a module addon loads - never per frame.
- **Options -> Session -> Module shortcuts**: a switch per installed module (on by default); disabled
  modules are listed dimmed with *Disabled*. Saved in the session window settings by module id
  (`NgcFarmDB.hud.shortcuts[id] = false`), kept while a module is disabled or uninstalled; hiding an
  icon never turns the module off.
- **Layout**: icons wrap to the next row when the window is too narrow, never over the statistics;
  with no icon shown the row and its gap go away and the window is exactly as tall as before. Icon
  size follows the font size; window scale changes nothing in the layout. Show on mouseover counts the
  icons as part of the window (pointing at them keeps it shown; faded out they take no clicks), Hide in
  combat hides them with the window, and a click on an icon never drags the window or reaches a button.
- Tests: `tools/test_shortcuts.lua` (13, mocked WoW API: every combination of hidden icons in every
  layout, wrapping, load on demand, disabled and uninstalled modules, context messages, no per-frame
  scans, mouseover and combat, font sizes and scale) and the options section in `test_main_window.lua`.

## 3.3.0 — Top loot (2026-12-04)
- **Top loot page** (sidebar, under Farms): the items worth farming now, from your own loot and the
  current AH prices. A ranking of items (top 10), not of mobs or wealth; coins are never in it.
- **Loot log** (`NgcFarmDB.lootLog`, account-wide, new): every loot window of your own kills, per NPC
  id and zone, each corpse once by its GUID (read at LOOT_READY and LOOT_OPENED, a second read adds
  nothing, recent GUIDs survive a /reload); corpses opened in a group, loot without a readable corpse,
  Pick Pocket and objects are not observations; a kill of yours with nothing to loot (checked like
  the recordings) is an observation with no items, and looting it later turns it into a normal one.
  Skinning windows are a sample of their own. Coins are not kept. Farms never read or write it, so a
  kill saved in several farms counts once and removing a mob from a farm changes nothing in it. The
  log starts empty: older kills have no per-corpse record (K counts and farm drop data are not used).
- **Numbers:** pieces per kill (a stack counts whole) and drop chance (corpses with the item) from the
  same corpses and zone scope; Value / 100 kills = pieces per kill x 100 x AH price of one piece; the
  item's value and best source is its best mob only. A mob needs 20+ looted kills (Skinning: skinned
  corpses) in the scope; *Min. kills* raises it, never below 20. Ties keep a stable order.
- **Sort:** Value / 100 kills (default) or AH price. **Filters:** zone (All, Current, any zone in the
  log; numbers are kept per zone, so a zone shows only what you looted there; current zone unknown:
  all zones, said in the header) and search by item name.
- **Rows:** place, icon (item tooltip, click: Wowhead Forever link), name, AH price, change, value /
  100 kills, best source, star, +/-. The row click opens up to 5 sources (portrait with its link, NPC,
  where you looted it, kills, pieces, per kill, value / 100, Open farm - a menu when several saved farms
  have the mob; no farm is ever made); the next rows move down. Icon, star and portrait have their own
  clicks. Short tooltips on the price, change, value, sources, kills and per kill.
- **Prices:** NgcFarm's price source and fallback order (Prices.Market), one piece, before the AH cut;
  the header shows the source and the data age. No price: "—", not ranked, never a vendor price; a
  starred item stays in Favorites. **Price history** (`NgcFarmDB.topLoot.prices`): a new point only
  when the item's price differs from its last one, per context (provider, field, realm), at most 6;
  the change is against the previous distinct price of the same context, "—" when there is none.
- **Favorites:** the star pins an item (saved), no limit, kept when it leaves the ranking or has no
  price, with the same sources.
- The ranking is rebuilt only when the log, prices or filters change (pairs cached by the log revision
  and filters; prices applied on top); never per frame.
- Not tested in the game client.

## 3.2.0 — removing a mob deletes its data; loot by source (2026-12-04)
- **X on a mob deletes its contribution to that farm** (after "Remove this NPC and its recorded loot
  from this farm? / Global kill counts will remain unchanged."): its kills (count and positions), map
  points, sightings, loot observations (corpses, empty corpses, Skinning) and its loot and coins per
  corpse. Nothing is kept to bring it back: the **Restore** button, the "(removed)" rows and their
  texts are gone. The mob is **not blocked**: killed again in a later session of the farm (Continue
  recording, or the active farm, which now follows mobs taken out of it too), it comes back with only
  the new kills and loot. A nameplate alone never brings it back. The K counts, other farms and the
  history are never changed; the recorded time is never taken off.
- **Loot by source (schema 7):** a farm keeps its loot per mob (exact, per corpse) and a small pool of
  what could not be linked to one corpse (chests, quest items, hidden sources, XP), one bucket per set
  of mobs killed in a session. Removing a mob subtracts exactly its own loot (an item 8 + 5 from two
  mobs keeps the other mob's 5) and sets aside every pool bucket it was part of ("Not counted: ... of
  unknown source"), instead of an estimate by its share of kills. Coins, Loot, Total, Gold / h,
  Kills / h, My drop (numerator and denominator of the mobs left), the sample grade, map points, the
  summary and the Farms list are all recomputed from the same sums. No sample notice from a removal.
- **Removal waits while the farm is recorded** (its active-farm session, Continue recording, or its
  session waiting in the save window): a short message says so, nothing is half removed. Removing the
  last mob leaves an empty farm ("No mobs on this farm now.") that can be continued later.
- **Migration of saved data (once, versioned):** Restore data (`removedMobs`, old `removedNPCs`) are
  deleted, those mobs are not blocked. A farm that ever lost a mob keeps only the loot recorded per
  corpse of the mobs left; the rest of its totals (which may hold the removed mobs' loot, and pieces
  an older version estimated by kills) is set aside in `farm.uncertain` and shown as "Not counted".
  Kills, time, observations and item exclusions are kept; a farm that never lost a mob keeps all of its
  loot. A farm already migrated is never changed again. `tools/migrate_savedvariables.py` runs the
  same migration on a SavedVariables file offline (read as data only, written through a checked
  temporary file).
- **Loot windows read at LOOT_READY as well:** with auto loot (and quick-loot addons) the window can
  be empty by LOOT_OPENED, which is the likely reason why most loot and coins were received without
  a known corpse (on one farm 157 of 230 observed corpses looked empty and 4g40s of 4g41s in coins had
  no source). Each window is read once.
- Not tested in the game client.

## 3.1.1 — mob portraits fixed (2026-11-30)
- **Mob portraits no longer stay a "?":** in 3.1.0 a portrait came only from a creature display id
  read from a hidden model of a unit, which was never stored in the game, and the live portrait of a
  unit was drawn only while the list was being filled. Now a mob row shows, for its own NPC id: a
  stored display id (static picture), else a unit of that NPC around now (target, mouseover, focus,
  nameplate; GUID checked right before drawing), else a native model of the NPC id with the portrait
  camera (`SetCreature`, as Blizzard's tutorial and quest frames show an NPC), one per visible row,
  released when the row leaves the view. The placeholder stays under the model until the client has
  loaded it, and is left only when the client cannot load that NPC.
- **Rows update at once:** when a mob of a visible row becomes your target, mouseover, focus or a
  nameplate, its rows switch to its portrait without reopening the window; other rows never change.
  A live portrait is not replaced by a weaker picture of the same NPC.
- **Old farms fill in by themselves:** display ids are learned from units with a checked GUID (a
  token used again before the model loaded teaches nothing) and from loaded row models, saved as
  numbers in `NgcFarmDB.npcDisplays` and used after closing the window, a zone change and /reload.
  Broken entries in that cache are dropped once; farms, kills and samples are not touched.
- Click, tooltip ("Click for Wowhead Forever link."), size and edge unchanged; the model sits under
  a separate hover layer and never takes the mouse. Item icons unchanged.

## 3.1.0 — farm lists: portraits, icons, My drop, sorting (2026-11-30)
- **Mob portraits:** each mob row starts with a square portrait (fixed size, thin edge, hover). It is
  the NPC's creature display id, learned from a unit whose GUID gives that NPC id (target, mouseover,
  nameplate) and drawn as a static picture; a mob not seen yet shows a neutral placeholder. A target
  change never redraws other rows. Only numbers are saved (`NgcFarmDB.npcDisplays`).
- **Item icons:** each loot row starts with the item's icon (quality edge). Not loaded yet: a
  placeholder, then only that row is redrawn. Reused rows never show an earlier item.
- **Wowhead Forever links:** left-click on a portrait or an icon opens one small window: the name,
  the full link selected in a text box (`https://www.wowhead.com/forever/npc=<id>` or
  `.../forever/item=<id>`), "Ctrl+C to copy", X. Escape closes it. Built from the record's id only;
  no valid id: a short message instead. "[copy link]" is gone from the mob names (the old link went
  to another site).
- **My drop** in every loot row, under the name: `AH • My drop: 12.5% (5/40)`, `Skinning: ...` for
  Skinning items, `—` without source data. Sources with the item / observed sources of the farm's
  mobs (not only the mobs that dropped it); several pieces of one corpse count once. Group corpses,
  chests, quest rewards and kills you did not loot are not sources. Raw counts are merged, the
  percentage is computed last; one decimal, `<0.1%` for a tiny rate, never over 100%. Old data
  without observations stays `—` (nothing is rebuilt from piece counts).
- **Short tooltips:** icon (name + "Click for Wowhead Forever link."), name (the game's item
  tooltip), My drop ("5 of 40 observed sources.", per mob when there are several, "Your sample, not
  the official drop rate."), AH / vendor price (source, age, "Estimated value."). The long item
  tooltip (item id, every price, formulas) is gone.
- **Pieces** is the number of pieces received. Whole numbers; an estimate left by removing a mob
  from an old farm (by its share of kills) is shown as `~n` with a one-line tooltip.
- **Removing an item is permanent:** the X ("Remove permanently from this farm.") writes the
  item id into the farm's exclusions; "Removed items", Restore and Undo are gone. In the save window
  it is a draft (Discard / Later keep the saved farm as it was); on a saved farm it is stored at
  once. Existing removed items stay removed (schema 6; a waiting draft cannot bring one back). Pieces,
  Loot, kills and other items' drop chances do not change; Mailer's Ignored list is not touched.
- **Sort the farm list:** "Gold / h: High to low" (default), "Low to high", "Name: A–Z", "Name: Z–A",
  beside the list heading, kept in `NgcFarmDB.farmSort`. Gold / h is the value each row shows; farms
  without a computable gold/h (`— /h`) go last both ways; ties by name, then farm id. Search filters
  first; selection, scroll position and Back to farms are kept. Sorting never activates a farm.

## 3.0.3 — only mobs you killed are saved in a farm (2026-11-30)
- **Bug:** a saved farm listed mobs that were only seen (a nameplate, a target, walking past) with
  0 kills, and their sightings became map points. Cause: every hostile nameplate shown while
  recording was stored as a sighting (`seen`, spawn points with 0 kills), and the farm's mob list
  added those entries as "seen" mobs.
- **Rule:** a mob is on a farm only with at least one qualifying kill of yours in that farm's own
  sample: the recording, the passive location being saved, the active-farm session, and for
  Continue / Save changes the saved farm itself (its mobs stay even if not killed again). The `K: n`
  counts are never read for this: a kill of the same NPC elsewhere does not qualify it. Mobs you
  removed from a farm are not brought back by a continued session (killed again, they go to the
  removed mobs too, so Restore brings back everything).
- Applied when the summary is built (mobs, sightings, spawn points, loot observations of mobs with
  no kill) and again when storing (`Commit`, `Save changes`). Sightings stay only for mobs with kills
  (extra spawn points); they never count as kills or as the sample.
- **No kills, nothing saved:** a recording, location or session with no qualifying kill is not
  stored: "No recorded kills to save." (also when every mob was removed in the summary; the window
  stays open). An active-farm session with no kill of its mobs adds nothing.
- **One kill rule** for `K: n`, sessions, passive locations and recordings (`Tracker.Verdict`): a
  nameplate death of a mob tagged by you or your group (not tap-denied), not a player, that you or
  your pet fought (threat, it targeted you or your pet, or it was your target); or a corpse you
  opened. Each corpse once by GUID. A Skinning window is never a kill by itself any more (sessions,
  passive locations and recordings counted a corpse first opened by Skinning; the `K: n` counts
  already did not). Its pieces stay received, without a verified corpse.
- **Existing farms** (once, schema 5): records that exist only because a mob was seen, for a mob the
  farm's data show was never killed in it (seen entries, mobs with a count of exactly 0, spawn
  points with exactly 0 kills), move to `farm.sighted` (kept, not shown). Missing counts are not
  read as 0; imported and converted farms and farms without a mob list are left as they are. Kills,
  loot, coins, time, `K: n` and other farms do not change.

## 3.0.2 — Farms as one button with its own list page (2026-11-30)
- **Sidebar:** **Farms**, **History**, **Settings**, **Modules**. Farms is a single navigation button;
  individual farms (and the archive) are no longer listed in the sidebar, so the number of saved
  farms never changes it. Farms stays marked while a farm's details are shown.
- **Farms page:** header, *Record a farm*, *Import*, *Archived farms* (when there are some), a
  **search** box (name or zone) and a scrollable full-width list: sample grade icon, name, zone,
  sample / kills / recorded time, gold/h and kills/h. Empty: "No saved farms yet." with *Record a
  farm* above; a search with no match says so.
- **Details** open in the same area (no extra window) with **< Back to farms**. Going back, to
  another page and back, or clicking Farms keeps the search text, the list's scroll position and the
  farm last opened (marked). Saving, renaming and deleting refresh the list without /reload; deleting
  the farm shown returns to the list. A saved recording, an import or a conversion opens that farm.
  Browsing never activates a farm, resets the session or starts a recording. No data changed.

## 3.0.1 — one Farms place in the sidebar (2026-11-30)
- The sidebar showed **Farms** twice (a menu entry above History and the heading of your farms).
  Now it is **History**, **Settings**, then **Farms** once, like **Modules**: the heading opens the
  Farms page and your farms (and **Archived farms**) are listed under it. One mark in that section:
  the farm shown, or the heading when no listed farm is shown.

## 3.0.0 — milestone: farms from your own play (2026-11-30)
- **One kind of farm**, with one or many mobs, made only by you: **Rec** (Start new recording / Save
  recent location from passive tracking / Continue farm) and the save summary. Saved farms can be
  activated, continued and edited. The UI says *Farm*; internally the storage stays
  `NgcFarmDB.customFarms` (ids and fields unchanged).
- **Main window:** the sidebar is **Farms**, **History**, **Settings** (was Options), then a
  **Farms** section with your saved farms (and **Archived farms** when there are some) where
  *Modes* was, then **Modules**. The Farms page: *Record a farm*, *Import*, the archive button,
  your farms on the left, the chosen farm on the right (Activate, TomTom, name, Gold / hour,
  Kills / hour, Sample, mobs, collected coins / loot / total, items with pieces and value, my drop
  chance, removed items, Delete (click twice), Export, Continue recording).
- **Removed:** Single Mob and Extended Farm with their rankings, the farm generator and its data
  (`Core/Recommendations.lua`, `Core/Routes.lua`, `Data/SpotsExtra.lua`, `Data/RouteData.lua`, the
  data tools), "recording + loot tables" estimates, the Skinning / Tailoring switches, *Show
  unavailable*, *Use my kill rate*, *Use my drop rates*, the Level / Skinning / Kills/h inputs, the
  drop / spawn data line, "try another farm" when crowded, `/ngc skins` and the *Record custom
  farms* switch (Rec is always there). Drop data per NPC (`NgcFarmDB.observed`) and kill-rate
  samples are no longer written.
- **One Loot:** no separate Skins / Cloth anywhere (session window rows, hover card, chat report,
  history, farm details, tooltips, settings). Every item received counts once in Items, Loot, the
  quality rows, Total, Gold / h, the history and the farm. Coins = coins looted; Loot = the value of
  the items really received at current prices (an estimate, not a sale); Total = Coins + Loot;
  Gold / h = Total / active (recorded) time. A missing price is never zero (`*`).
- **Sources stay apart where it matters:** Skinning windows are never corpse observations, area
  loot is split per corpse, a re-opened corpse adds nothing, loot without a verified corpse stays
  unattributed. **My drop chance** = corpses with the item / corpses observed, raw counts merged.
- **Farms:** Gold / hour from coins + all loot (an item off the list stays in Loot; the listed
  items' value is shown apart). Removing a mob takes exactly its numbers out (loot per corpse, else
  its observed pieces, else by kills - never a drop table) and **Restore** puts them back; K counts
  and other farms are untouched. Imported farms keep the sender's numbers as *imported* (shown,
  never a sample or drop chance); their own sample starts at zero. Sample grades unchanged (Bronze
  20 & 5 min, Silver 75 & 15, Gold 200 & 30, both needed), only from your own kills and time.
- **Markers and map:** the gold X marks the active farm's mobs (or the chosen farm's) during a farm
  session; mobs are recognised by NPC id, by name only when the client hides the GUID (names seen
  this login, your farms, `Data/NpcNames.lua`). The map draws your farm's recorded points.
- **Prices:** Blackthornes TS, Auctionator, TradeSkillMaster, the fallback chain and vendor prices
  are unchanged; the AH status counts your looted items instead of generator items.
- **Data migration** (`Core/Migrate.lua`, `NgcFarmDB.dataVersion = 3`, once, idempotent): a snapshot
  of every changed part in `NgcFarmDB.backup30` (written once); farms kept as they are; imported
  farms' numbers set aside; unreadable records moved to `NgcFarmDB.brokenFarms`; history entries get
  `itemValue = total - coins` (old fields kept); the generator farm that was chosen or active goes to
  `NgcFarmDB.archivedFarms` (preview, *Convert to farm* with a zero sample, delete); settings of
  removed features removed. `/ngc backup` shows the snapshot, `/ngc backup restore` puts the 2.x data
  back for a downgrade. No grade-up notice is replayed by the migration or a /reload.
- Tests: new tools/test_migration.lua (fresh install, every old mode, imported and broken farms,
  history without double counting, archive and conversion, sample and drop chance, restore, /reload)
  and tools/test_main_window.lua (replaces test_routes.lua); the other suites updated.

## 2.24.0 — milestone: statistics rows and loot by quality in the full session window (2026-11-30)
- **Full session window:** the big gold/h figure, the `Total:` line and the `Loot • Skins • Cloth`
  line are replaced by rows with the name on the left and right-aligned columns for pieces and
  value: `Kills`, `Items`, `Coins`, `Loot`, then indented `Poor` … `Legendary` (pieces and value,
  quality names in the game's colours), `incl. Skins` / `incl. Cloth` when that farming counts,
  a thin line, `Gold / h` and `Total` (a size larger). Kills left the status line (a row now).
  XP/h (with "level in"), bag / crowd warnings and the farm lines stay below.
- **Meanings (one session model, Core GetReport):** Items = pieces looted (stacks counted);
  Coins = coins looted this session; Loot = estimated value of every looted item (the same quotes
  as before, Skins and Cloth included once); Total = Coins + Loot; Gold / h unchanged. New report
  fields `itemCount`, `itemValue`, `pending`, `qualities`, from `Prices.Breakdown` (the same
  cached quotes as `Prices.Basket`, recalculated with it on loot, item data and price changes).
  No valuation rule changed; history, chat report and saved farms are as before.
- **Quality rows:** Poor to Legendary always shown (zero dimmed), another quality (Heirloom, …)
  gets a row of its own once looted. Items whose item data has not loaded keep their pieces in
  Items and join their quality when the data arrives. A missing price is not zero: the row and
  Loot / Gold / h / Total get a discreet `*` (its own column, so nothing shifts) and the tooltip
  says how many items are loading or have no price.
- **Option** Options -> Session -> *Show loot quality breakdown* (on by default): off hides only
  the quality rows. *Total only* still wins: Kills, Gold / h and Total.
- **Layout:** columns measured once per font size (longest name, `888,888`, `9,999g 99s 99c`;
  from 10,000 g a value shows gold only), so updates never move a row; a large font widens the
  window, the default font keeps 269 px. The collapsed layouts are unchanged; the collapsed hover
  card now uses the same meaning of Loot (`incl. Skins` / `incl. Cloth`).
- Tests: new tools/test_session_stats.lua (qualities, stacks, late item data, missing prices,
  Skins/Cloth once, sums, reset / pause / new session / active farm / recording, switches,
  collapse / expand, large values, fonts and scale, no bag reads, not every frame); updated
  test_session_hud.py, test_leveling.lua, test_routes.lua, test_visibility.lua.

## 2.23.0 — vertical layout for the collapsed session window (2026-11-29)
- **Option** Options -> Session -> *Collapsed layout*: *Horizontal* (the bar so far, default) or
  *Vertical*, saved in `NgcFarmDB.hud.collapsedLayout`. It applies at once (no /reload) and only
  to the collapsed window; the full window is unchanged.
- **Vertical:** five rows. `NgcFarm  Passive` (the tag only while the passive session is the
  current mode; the grade icon as before), the header buttons in their usual order and
  conditions (R, eye, Rec, collapse, main window, X; the same buttons, moved to a row of their
  own), `Total:` with the coin icons, `Kills:`, `TTL:`. The values are the horizontal bar's own.
- **TTL** follows *Show time to level when collapsed*: off or at max level the fifth row and its
  room go away; no data shows `TTL: —`. Its tooltip still shows XP/h; no XP/h row.
- **Size:** narrower and taller than the bar, measured once per font size (a typical total, a
  six-digit kill count, TTL's widest text, the title; at least the row of buttons), so kills and
  TTL updates never resize it. From 1,000 g the total shows gold only and from a million kills
  `1.2M`; the hover card over Total / Kills has the exact values. The title row drags the window.
- **Switching** keeps the top-left corner (clamped to the screen), clears the old anchors, keeps
  the buttons, handlers, session and statistics, and never shows a window closed with X or hidden
  by a fight. Show on mouseover uses the window's current rectangle.
- Tests in tools/test_visibility.lua (rows and order, both layouts, switching during a session,
  collapse / expand, passive / recording, TTL on / off / max level / no data, large values, font
  sizes and scale, top-left corner, mouseover and Hide in combat, /reload) and test_routes.lua.

## 2.22.0 — Show on mouseover and Hide in combat for the session window (2026-11-29)
- **Eye in the header** between R and Rec (order: R, eye, Rec, the other buttons; the resume
  pictogram sits between R and the eye when shown). It switches *Show on mouseover*: off, the window
  is shown as usual; on, the whole window (header too, collapsed or not) fades out 0.3 s after the
  cursor leaves it (0.2 s fade) and fades back in (0.15 s) when the cursor is over its rectangle.
  Coming back within the delay cancels the hide. Gold border and icon while on; tooltips
  "Show on mouseover: On / Off". The window is 19 px wider for the eye, so R, the pictogram and
  the title keep their places.
- **No overlay.** The cursor is checked against the window's own rectangle (its current size and
  place, header, texts and buttons included), so moving between them never flickers. A faded-out
  window takes no clicks; it takes them again as soon as it fades in. Size, place and collapsed
  state never change. Kept shown while you move it, while a mouse button pressed on it is held and
  while Rec's choice or R's confirmation is open; tooltips never keep it.
- **Hide in combat** (Options -> Session, off by default): the window is hidden for the whole
  fight, with no mouse area, and comes back by the other settings when the fight ends. A move or a
  resize in progress ends where it is (the place is saved). Switching it mid-fight applies at once.
- **One visibility rule** (`SessionHUD:ApplyVisibility`): closed with X stays closed (the cursor
  never reopens it, opening it again keeps Show on mouseover), then Hide in combat during a fight,
  then Show on mouseover, then normal. Checked at login, /reload (also during a fight), reopening
  and the combat events; no timers, so nothing can show the window during a fight.
- **Options** -> Session: *Show session window on mouseover* (in step with the eye) and *Hide in
  combat*, saved in `NgcFarmDB.hud.mouseover` / `hideInCombat`. Turning mouseover off restores the
  window at once. Sessions, recording, passive tracking, the active farm and their timers run on
  while the window is out of sight.
- Tests: tools/test_visibility.lua (eye, fades, delay, holds, X, combat with every combination,
  fights during fades / moves / resizes, settings changed mid-fight, /reload in combat, statistics
  while hidden, no mouse area while unseen) and the options switches in test_routes.lua.

## 2.21.0 — time to level on the collapsed session bar (2026-11-29)
- **TTL on the collapsed bar.** The second line of the collapsed session window shows
  `TTL: 1h 24m` (`TTL: 24m` under an hour, `TTL: <1m` under a minute) at its right end, under the
  header buttons. Without a believable estimate (no XP yet, 0 XP/h, 100 h or more) it shows
  `TTL: —`, never 0 or infinity. Hidden at max level and with XP turned off.
- **One estimate.** TTL uses the session report's time to level (Core `secondsToLevel` from the
  session XP/h), through the same filter (`SessionHUD.LevelETA`) as the full window's XP line and
  the bar's hover card. Pause freezes it with the session, Reset clears it, a level-up starts on
  the next level. It refreshes with the window's existing one-second update (no new OnUpdate).
- **Time to level without seconds.** The full window's XP line and the bar's hover card show
  "level in 1:24" (H:MM) instead of H:MM:SS.
- **Tooltip only over TTL:** "Time to next level" and the XP/h it comes from, or "Not enough XP
  data." The total keeps its session card; TTL's area also drags the window.
- **Option:** Options -> Session -> *Show time to level when collapsed* (on by default, saved in
  `NgcFarmDB.hud.showTTL`). It applies at once and is independent of *Show XP/h*.
- **Layout.** Room for TTL's widest text is measured once per font size, so a changing time or total
  never moves the bar. With TTL the collapsed bar is wider (room for a typical total and kills
  beside TTL; it grows with the font size), its height is unchanged and the font is never shrunk.
  A total that is still too long drops the "Total" label, then shortens the bag warning. With TTL
  off (or at max level) the bar is as before. The full window is unchanged. The title on the
  wider bar uses the extra room (a passive "Passi..." tag is cut later), still left of R and Rec.
- Tests: formats, no data / 0 XP/h / slow rate, XP gain and level-up, pause and reset, max level,
  collapse and expand, the option (also with Show XP/h off), long gold and kill counts, font sizes
  and window scale, tooltips kept apart.

## 2.20.0 — lower sample grade thresholds (2026-11-29)
- **Lower sample grades.** Bronze needs 20 kills and 5 min (was 30 and 10), Silver 75 and 15 (was
  75 and 20), Gold 200 and 30 (was 150 and 45). Both are still needed, a value equal to a threshold
  counts, and Poor stays the starting grade below Bronze. The counts are unchanged: qualifying kills
  of the farm and its recorded time (the active time of a saved recent location).
- **One table.** `Recorder.GRADES` is the only place with the thresholds; the grade, the session
  window title and tooltip, the SAMPLE card and its next-grade tooltip, the recording and *Save
  recent location* summaries, the grade-up notice and the new thresholds line in the SAMPLE card and
  notice option tooltips all read it (the summary no longer has its own next-grade loop).
- **Saved farms regraded, nothing replayed.** The grade is never stored, so every saved farm is
  graded from its saved kills and time with the new thresholds; no data is changed or reset. A farm
  that was Gold with 150-199 kills is Silver now (Gold needs 200 kills). Loading, opening a farm,
  choosing an active farm or a /reload shows no grade-up notice: a recording or active farm starts
  from the grade it already has, and only a real step up afterwards shows one.
- The passive tracking option's description is shorter (under the 70-character limit).
- Tests: every threshold below, exactly at and above, kills alone and time alone, notices by kill
  and by time, saved farms regraded without notices after login, choosing and /reload, the Save
  recent location summary.

## 2.19.0 — passive locations, Rec saves a recent location, R resets the passive session (2026-11-29)
- **Passive tracking goes on everywhere.** Changing zone or subzone never resets the passive
  session. Each stay in one place is a *location* (segment): map id and subzone (the map itself
  when no subzone name is known, never the zone name alone), start and end, active time (auto-pause
  takes idle time off), kills per NPC id with where they died, loot windows per corpse (raw drop
  counts), items, coins and XP received there. Coming back to a place is a new location; a moment
  without a subzone name, a loading screen or the same zone event twice change nothing. The newest
  12 locations are kept (the oldest without kills go first); trimming never lowers the session
  totals. Locations are counted by the session's own handlers (Core.lua, Tracker.lua) - no new
  listener counts kills or loot, and nothing scans in OnUpdate (zone events only).
- **The passive session waits instead of ending.** Start, an active farm or a recording pauses it
  (clock stopped, location closed); Stop brings it back with its counters and locations. Corpses
  killed meanwhile are not its kills. It is saved per character at logout and comes back after a
  /reload or a short break (30 min); later a new one starts.
- **Rec in passive mode** opens *Record a farm*: **Start new recording** (counts from now on;
  nothing from before is imported or deleted), **Save recent location** (the newest location with
  kills: the current one, or the last one you left; its place, time, kills and active time are shown
  first; disabled with a short reason when there is none), **Continue farm** when a saved custom
  farm is here (as before), **Cancel** (nothing changes). Stopping a recording with Rec is unchanged.
  Outside passive mode Rec behaves as in 2.16.
- **Save recent location** freezes that location and opens the summary with a fixed copy: name,
  place, time range, active time, kills, mobs, loot with drop chances, sample grade, **Save** /
  **Cancel**. Mobs (their kills, loot and coins exactly, XP by share; time is never cut) and items
  (off the list, statistics kept) can be removed first, and later in the farm's details - only the
  farm changes, never the passive data, `K: n` or other farms. The farm gets the real sample: kills,
  active time of that location only, observed corpses, items and kill positions (spawn points).
  Loot without a known corpse is shown as unverified, never given a source; a mob not looted is not
  an empty observation (only a corpse the client says has no loot). New kills while the summary is
  open go into a new location; Cancel joins it back. A saved location is marked (never offered
  again); the same snapshot is never stored twice (double click, window opened again).
- **R** (new, header, left of the resume arrow's spot beside Rec; passive mode only, does not move
  or resize anything, collapsed too): *Reset passive session.* - *Clear current counters and recent
  locations. Saved farms and lifetime kills remain.* It asks *Reset passive session?* - *Current
  counters and recent-location data will be cleared.* - **Reset** / **Cancel**. Reset ends the
  passive session (time, kills, loot, coins, XP and locations at 0) and starts a new one here with a
  new id; passive tracking stays on. Saved farms, their samples, `K: n`, history, drop data,
  settings and excluded items are not touched. The confirmation belongs to one passive session: a
  mode change closes it, and a stale one never resets a newer session or a recording. While a
  recent location's summary is open R is disabled (*Finish or close the farm summary first.*).
  After a reset Rec offers nothing from before it; a corpse killed before it adds no kill or
  observation afterwards (its items count as received, without a source); delayed checks of the
  old session are ignored. A /reload after a reset keeps the new session. The bottom Reset button
  in passive mode asks the same.
- Texts: Rec - *Record a new farm or save recent activity.*; the mode line shows the place you are
  in; the Passive tooltip and the hover card show the place and lifetime kills (`K: n`, kept by R).
- tools: test_passive.lua adds locations over several subzones, separate visits, blips and loading
  screens, bounded locations and auto-pause, the Rec choice (new recording, recent location,
  cancel), current vs last finished location, sample data, removing mobs and items, snapshot
  stability and no double save, Cancel joining back, R with confirm / cancel / double click, reset
  with an open summary, a mode change under the confirmation, late loot and timers after a reset,
  /reload (with and without reset, long break), an active farm in front, header layout at several
  scales and collapsed. test_continue / test_exclusions follow the new Rec choice. Mocked WoW API
  only: not run in the game client.

## 2.18.0 — shorter tooltips and descriptions, options layout fixed (2026-11-29)
- **Session window**: the tooltip over the whole window (statistics, prices, XP, buttons, passive
  mode and moving in one card) is gone. The header has its own: *Session - Drag to move. Hiding this
  window does not stop tracking.* Each element explains itself in a title and one or two lines:
  Gold/h, Total, XP/h (with time to level), the mode line (Passive / Session / Active farm /
  Recording), Start / Pause / Resume (follows the button), Stop, Reset, Rec (new farm, continue a
  saved one, stop recording, unsaved recording). Missing or outdated prices appear only when there
  are some (an orange `*` beside Gold/h, explained in its tooltip); the permanent note line under the
  statistics is gone. The hover areas move the window too.
- **Custom farm details**: the paragraph under EST. / HOUR, KILLS / HOUR and SAMPLE is gone. Each card
  shows its value and one short caption; its tooltip has the details: the real recorded / loot-table
  share and the removed items (only when there are some), kills/h and coins/h, the next grade with
  kills and minutes against its needs (from the grade table). The second, near-identical "recorded"
  amount is gone. *N points on the map* sits at the right of the farm's summary, with how points are
  made in its tooltip (no longer called spawn points). Drop chances: one line over the loot table
  (*Drop chances: 27 corpses observed*, *small sample* only under 20), meaning and limits in its
  tooltip. Price warnings appear only for affected items. MOBS IN THIS ROUTE follows the cards
  directly; the cards grow with a caption that wraps instead of running out of them.
- **Options**: one short sentence per setting (e.g. *Show a brief notice when your sample reaches
  a higher grade.*); aggregation periods, the grade list, defaults and "Off hides it at once" moved
  to the README or the setting's tooltip (over its switch and name).
- **Options layout**: rows used fixed 30 px steps, so a description that wrapped to two or three
  lines ran into the next setting (Show sample grade-up notice over Passive tracking). Every page is
  now a list of blocks stacked by measured height: a row is as tall as its tallest part (switch,
  name or wrapped description) plus a fixed gap, the next row starts where it ends, and the page
  is as tall as its content. Descriptions get their own column on a wide page and go under the
  name on a narrow one; the columns never overlap. The layout is redone when texts, the page size
  or the UI scale change, not per frame.
- Texts corrected to match the code: auto-pause resumes when combat starts (loot does not resume
  it); Stop prints the summary in chat (or opens the save window while recording).
- README: new section *Reading the numbers* with the technical details taken out of the window.

## 2.17.0 — passive tracking and the active farm (2026-11-29)
- **Passive tracking** (Options → Session → *Passive tracking*, on by default; tooltip *Track session
  statistics when no farm or recording is active.*, saved as `NgcFarmDB.passive`). When no farm is
  active and nothing is recorded, a passive session collects what any session does - kills (also per
  NPC id, `session.npcKills`), loot and its value, coins, Skinning, XP and time - with the same
  definitions and filters (same event handlers: Core.lua for chat loot/coins/XP, Tracker.lua for
  loot windows and nameplate deaths; nothing new listens). The window shows **Passive**. It never
  writes farm data: no custom farm is created or changed, no drop observations per NPC
  (`NgcFarmDB.observed`), no calibration sample, no history entry. Off stops only the passive session;
  a farm session, a recording and the per-character `K: n` counts go on. Auto-pause pauses it quietly.
  UNIT_HEALTH is listened to during passive tracking only while fighting (as without a session).
- **Session model**: every session has an id (`session.id`) and a context - Passive, Session (Start
  without a farm), Active farm, Recording. A new context always begins a new session: the current
  counters start at 0, the previous session is closed (passive: dropped; others: archived as before).
  Saved farm statistics, history, `K: n` and other farms are never reset.
- **Active farm**: *Farm this* (top right of a farm's details, database or custom) makes it the active
  farm; looking at a farm does not, and clicking the active farm again changes nothing (no reset).
  *Auto-start in the chosen farm* activates the chosen farm too. The window shows *Active farm: name*,
  **This session** and **Farm total**; Reset starts a new session of the same farm; Stop ends it and
  returns to Passive. Recording ends an active farm first (its increment merged).
- **Custom farm, automatic**: the recording collector follows the active custom farm (Recorder:Track):
  only its own mobs (NPC ids of its recorded kills) count - kills, corpses, loot and coins of their
  corpses, raw drop observations, Skinning - plus the session's time (auto-pause idle time taken off)
  and XP. No spawn points, sightings or path are added (the farm's definition stays). Saved result,
  this session's increment and the combined total are kept apart; the increment is merged into the
  farm by itself when the session ends (Stop, another farm, a recording, Reset, logout or /reload),
  once per session id (`mergedSessions`). After a /reload the farm is active again with a new
  session (`NgcFarmDB.activeFarm`). Raw counts are added and the rates computed again (never averaged).
  Removed items stay removed (their raw counts grow). A farm deleted while active gets nothing and
  passive tracking starts. Sample grade and the grade-up notice include this session; only a real
  step up shows the notice (choosing the farm, a reload or the merge never do).
- **Database farm**: the session counts its NPCs' kills (This session) and the farm total is your
  looted kills of those NPCs (`NgcFarmDB.observed`, written by farming sessions as before). The
  database definitions are not changed.
- **Session boundaries**: a corpse whose kill was counted before the session (or recording) began -
  known from the per-character kill counts, which see every kill of yours - adds no kill and no drop
  observation to the new session or farm; its items still count in the new session's earnings when
  received. Loot without a readable source is never attributed to a mob by an active farm.
- **Bounded memory**: the Tracker's corpse GUID lists keep at most 600 entries (30 min); the kill
  counts' in-login list follows its saved 30-minute list.
- **Stop report**: `/ngc stop` and the hover card (*Last session*) show the session that just ended,
  not the passive one after it; the recording's save window is separate as before.
- tools: new test_passive.lua (+ .py): default on, option off/on/saved, passive → recording, passive
  → active farm (100 saved + 8 = 108), no reset on a second click, Reset, switching farms, /reload
  (nothing lost or twice), late loot of an earlier kill, unattributed loot, discarded recording,
  removed items, K counts, grade-up notice only on a real step, database farm, bounded GUIDs, no
  UNIT_HEALTH while passive. Existing suites updated where Stop now returns to Passive. Mocked WoW
  API only: not run in the game client.

## 2.16.0 — Rec starts or continues a custom farm (2026-11-29)
- **Rec is the one start for recording.** The separate *Continue recording* button and its lines
  ("Saved farm here / my kills") are gone from the session window; the window keeps its size
  without them (no empty row, no overlapping text). The farm data and the continue mechanism
  (durable farm id, session delta, one merge on Save changes, removed items, statistics) are
  unchanged.
- **No saved custom farm here**: Rec starts a new recording at once, as before - no question.
- **A saved custom farm here** (the existing match: spawn points within 100 yd in the same instance,
  or only the zone map for a farm without positions - never the zone name alone when a map id is
  known): Rec opens a small window *Start recording* - "A saved custom farm is available here." -
  with **New session** (a separate recording saved as a new farm; saved farms are not changed),
  **Continue farm** (a new session of the named farm, added to it on Save changes) and **Cancel**
  (nothing changes; Escape and X do the same). The farm to continue is named; a zone-only match
  says "in this zone" instead of "here".
- **Several saved farms**: listed with kills and distance (or "in this zone"); none is chosen for
  you - click one to select it, Continue farm is enabled only then. New session stays possible.
- **Resume pictogram**: a small arrow (the game's own refresh icon, tinted) left of Rec when
  continuing is possible; it has its own fixed spot, so the header buttons never move. Clicking it
  is clicking Rec (the choice opens, nothing starts). Rec's tooltip then reads *Record a new
  session or continue a saved custom farm.* with the farm's name or the number of farms.
- **Safety**: while recording, Rec stops as before. An unsaved recording: Rec opens its save window
  (save, Later or Discard) - never dropped by Rec. The chosen farm is checked again when the choice
  opens, whenever a farm is saved / renamed / removed (a removed farm leaves the list, its selection
  too) and at the click; a recording started elsewhere meanwhile closes the choice.
- **Updates without scanning**: availability is recomputed on zone changes, farm changes, opening
  the session window and when a recording or session ends; in the window's existing 1 s refresh
  only after you moved 25 yards (farm areas have no event). No new OnUpdate.
- The farm's details page keeps its *Continue recording* button (it names the farm itself).
- tools: test_continue.lua updated (Rec with no / one / several farms, New session leaves the saved
  farm untouched, continue adds once and keeps removed items, Cancel, unsaved recording, a farm
  removed while the choice is open, pictogram anchors, event/movement refresh, collapsed and
  scaled window). Mocked WoW API only: not run in the game client.

## 2.15.2 — kill counts on nameplates shown again (2026-11-29)
- **Fixed: `K: n` never appeared beside mobs** although the option was on and kills were recorded.
  The counting and the saved counts were fine (per character, by NPC id, number keys). The label
  was made, but before it was shown it measured the room right of the health bar, and on this
  client (12.x engine) positions of nameplate pieces can come back as secret values (the aura
  rows of EllesmereUINameplates' plates, among others). Comparing a secret value raises an error,
  so the update stopped before the label was shown, on every nameplate. Now every position read
  is checked (secret, missing or refused counts as unknown and is never compared), the room comes
  from Ellesmere's own number or WoW Forever's level box (5 + 28) when it cannot be measured, and
  the label is shown even when placing it fails (then beside the nameplate itself).
- Lifecycle: a nameplate frame given to another unit drops the old unit's NPC id, text and
  position first; an NPC id that is hidden for now shows no label (never the last unit's count).
  Turning the option on labels the nameplates already on screen at once; off hides them at once;
  kills keep being counted. Still one label per frame and no per-frame scanning. Friendly
  Ellesmere plates and Blizzard's `HealthBarsContainer` bar are found too. The label is a little
  larger and brighter (10 pt, outlined).
- Counts saved under a string NPC id key (a hand-edited file) are read too and merged into the
  number key on the next kill; nothing is reset.
- **Options → Your data**: the switch keeps its name; the description is now *Show your recorded
  kills beside enemy nameplates.*, the tooltip *Counts are saved per character. Hiding the labels
  does not stop tracking.*, and the statistics are one short line under it: *Recorded: 5 kills •
  1 NPC type* (singular and plural).
- **`/ngc plates`** lists the nameplates on screen with their NPC id, count and label state;
  **`/ngc debug`** (saved, off by default) prints one line per label placement (unit, NPC id,
  count, which bar it is anchored to and how far right) and per counted kill, never per frame.
- Tests: secret positions on Ellesmere and Blizzard plates, string keys, option on with plates
  already shown, frame reuse without a guessed id, debug lines, the new option texts and summary.
  Mocked WoW APIs only; not yet checked in the game client.

## 2.15.1 — Extended Farm without respawn waiting (2026-11-29)
- **Removed (obsolete): respawn waiting in the Extended Farm model.** Like the respawn timers in
  2.14.0, it relied on Classic-baseline respawn times, which dynamic respawns make unreliable.
  A loop now takes walking + kills x seconds per kill; every spawn is assumed to be up when you
  get there. Before, a small core waited for its slowest respawn, so nearby mobs were added
  "for free"; now a location joins the farm only when its loot is worth the extra walking and
  fighting time. Gold/hour, "min to clear" and the order of Extended Farms change accordingly.
- Texts updated (farm details, tooltips, README, CurseForge description). The respawn values stay
  in the route data (general mob data from the Downloader); nothing reads them any more.
- No saved data changes: rankings are recalculated on the fly.

## 2.15.0 — remove items from custom farms, sample notice (2026-11-29)
- **Remove an item from a custom farm's list**: a small red **X** beside each item, with the
  tooltip *Remove the item from this farm's list*.
  - In the save window after Stop (new farm or Save changes of a continued farm): the item leaves
    the list at once; **Undo** (last removal) or **Removed items → Restore** brings it back. Only
    the unsaved recording changes; Save / Save changes stores the list together with the session in
    one step (never twice), Discard leaves the saved farm exactly as it was. A recording waiting
    over /reload keeps its removals.
  - In the details of a saved custom farm (main window): saved at once in SavedVariables, every
    open view redraws (main window, an open save window continuing that farm), no /reload. The
    scroll position stays; **Removed items** lists them with **Restore**.
  - Built-in farm areas have no X; their definitions are never changed.
- **What removing means**: the item is excluded from that one farm's list, by item id and the
  farm's id - the same item can be removed on one farm and listed on another; there is no global
  ignore list. Nothing is deleted: pieces received, loot observations (corpses, occurrences, per
  NPC), loot per mob and kills are kept, so drop chances of other items (same corpses as the
  denominator) and kill counts do not change. An item dropped by several mobs of the farm is
  removed for the whole farm.
- Continuing a farm: removed items stay removed; when they drop again their raw statistics are
  recorded but they are not put back on the list. Restore shows them with everything collected,
  also while hidden.
- **Values**: what you received does not change (save window: Coins / Items / Total, the farm's
  *Loot + coins* in Saved / This session / After save). The estimate (EST. / HOUR, gold/h in the
  list, the database model of the same mobs) counts the listed items only; the save window and the
  details say so ("Listed items", "estimate (listed items)"). Sorting by value and the item counts
  ("2 items listed • 1 removed") follow the list; a list with every item removed says so.
- **Sample notice** (Options → Session → *Show sample grade-up notice*, on by default): while
  recording a custom farm, when its sample reaches a higher grade a notice appears at the top
  centre of the screen: *SAMPLE*, the grade icon and name, "Now: 44 kills • 31 min recorded" and
  "Bronze needs 30+ kills and 10+ min". The grades, icons and thresholds are the existing ones
  (gold 150 kills & 45 min, silver 75 & 20, bronze 30 & 10; both needed, a value equal to the
  threshold counts). Fade in 0.2 s, 3 s, fade out 0.8 s, then hidden; one reused frame anchored to
  the screen, takes no clicks, moves nothing, no sound.
  - When: a real step up of the recording - after a kill, or by recorded time alone (checked with
    the recorder's existing 2 s timer; no timer of its own). A continued farm is graded on its saved
    kills and time plus this session (the session window's grade icon and *Sample* line now use the
    same sums), so starting it shows nothing. Several grades at once: only the highest; a second
    step while the notice is visible updates the same frame.
  - Never: on opening windows or choosing a farm, after /reload or login, on Save / Save changes
    (nothing is added again), on Discard or a recovered recording, on removing or restoring items or
    mobs, for a lower grade.
  - Off hides a notice at once and the next ones; grades are followed either way, so turning it on
    again replays nothing. Saved in `NgcFarmDB.sampleToast`.
- Saved variables: custom farm schema 3 adds `excluded = {[itemID] = time}` per farm (farms without
  it have no exclusions; broken entries are dropped once on login). An unsaved recording keeps its
  window changes in `excludeAdd` / `excludeDel` until saved. Export / Import carry the list.

## 2.14.0 — respawn timers removed (2026-11-29)
- **Removed (obsolete): respawn timers.** Dynamic respawns on the server make respawn forecasts
  unreliable, so the feature is gone rather than left as an option:
  - the *Respawn timers* toggle (Options -> Map) and the countdowns it drew at spawn points on the
    world map and the minimap, with their update loop;
  - learning respawn intervals from recordings (time between two kills at one spawn point) and
    their use in the Extended Farm model with *Use my drop rates* (that option now blends in your
    drop rates only).
- The Map options page ends with the circle radius / style row; nothing else moved.
- Kills (session counts, nameplate deaths, *My kills* per NPC id), recording and continuing custom
  farms, drop statistics and spawn locations work as before. The Extended Farm gold/hour model
  still waits for the Classic-baseline respawn time of the slowest selected mob.
- Saved variables: on login the leftovers of the feature are removed - `NgcFarmDB.respawnTimers`
  and `respawn` inside each `NgcFarmDB.observed[npc]` entry. Kill, skin, coin and loot counts,
  custom farms and all other settings are kept; running it again changes nothing.

## 2.13.0 — kill counts on nameplates (2026-11-29)
- **K: 127** beside a mob's nameplate health bar: how many of that mob this character killed, by
  NPC id (two mobs with one name stay apart), in every farm and session and also with no session
  or recording running. A new mob type shows `K: 0`. Mobs only: players, pets, friendly NPCs never
  killed and units with a hidden GUID get no label.
- A kill is the same one sessions and custom farms use: a mob you or your pet fought (on the
  threat table, it targeted you or your pet, or your target) dying on its nameplate while not
  tapped by someone else, or a corpse whose loot window you open. In a group: mobs your group
  tagged that you fought. A Skinning window and Pick Pocket (loot of a living target) are not
  kills; objects and items are not mobs. Each corpse counts once by its GUID however it was seen
  (death, plate removal, loot windows, area loot); the GUIDs of the last 30 min (at most 300) are
  saved, so a /reload between the death and the loot window does not count it twice. Without a
  readable GUID nothing is counted.
- Its own statistic: session kills, farm kill counts and the drop-chance denominators
  (`NgcFarmDB.observed`, custom farm drop stats) are not changed. Kills from before 2.13 were never
  recorded per character and the farms' counts overlap, so nothing old is added: the counts start
  at 0 (Options -> Your data says since when).
- Saved per character in `NgcFarmCharDB.kills` (new `SavedVariablesPerCharacter`):
  `{v, since, npc = {[npcID] = kills}, recent = {[guid] = time}}`.
- Options -> Your data -> **Show kill counts on nameplates** (`NgcFarmDB.killPlates`, on by
  default): takes effect at once on the visible nameplates; off hides the labels only, counting
  goes on and nothing is deleted.
- The label is our own small frame on the nameplate (one per nameplate frame, reused when the game
  gives the frame to another unit; NPC id and text are set again every time). It takes no clicks
  and changes or moves nothing of the plate. It sits right of the health bar, past what is already
  there (WoW Forever's level box, a border); with Ellesmere nameplates by its own health bar.
- Updated by events only (nameplate added/removed, a kill of that NPC id, the option); no OnUpdate.
  To see deaths outside a session, `UNIT_HEALTH` / `UNIT_THREAT_LIST_UPDATE` are now also listened
  to while you are in combat (and 5 s after), not only while a session runs.

## 2.12.0 — continue custom farms, my kills, my drop chances (2026-11-29)
- **Continue recording** a saved custom farm. Back in a saved farm (your position within 100 yd of
  one of its spawn points, on the same instance) the session window shows the farm, your kills
  there and a *Continue recording* button; with several saved farms there it opens a list to
  choose from (nothing is picked for you). A farm that knows only its zone (no positions) is offered
  as "Saved farm in this zone ... zone match only". The farm's details page has the button too.
  Entering a farm never starts recording. While recording the session window says whether it is a
  new farm or which farm it continues, with "21 saved + 9 this session = 30 kills".
- Stop -> the save window shows the farm so far, this session and the result after saving (kills,
  time, loot + coins, corpses observed); **Save changes** merges the session into the same farm
  (same id, no copy). Each recording has a session id; a farm remembers the ids merged into it, so
  a second click, the window opened again or a /reload never adds a session twice. **Later** keeps
  the recording unsaved (the session window can open it again), **Discard** needs a second click
  and leaves the saved farm untouched. Rec opens a waiting recording instead of starting another.
- A recording in progress at /reload or logout is kept as an unsaved draft and the save window
  comes back after login (before: a new farm was saved without asking). Saved variables are
  written by the game at reload/logout only, so a client crash still loses the session.
- **My kills** per mob on the custom farm (Custom tab and save window), counted by NPC id: two mobs
  with one name stay apart (their id is shown). GUIDs only stop one mob from counting twice.
  A qualifying kill is unchanged: a mob you (or now also your pet) fought dying on its nameplate
  while not tapped by someone else, or a corpse whose loot window you open. A Skinning window
  alone is no longer a kill (anyone may skin a looted corpse), unless nameplate deaths cannot be
  seen at all.
- **My drop chance** per item in the save window and on the details page: corpses that had the item
  / corpses observed, e.g. `20.0% — 6/30 obs. • 11 pcs`, with the source mob (or "mix of N
  observed mobs"), "small sample" under 20 observations and a tooltip on how it is counted.
  Observed corpse = the first loot window that lists it as a source while recording alone
  (area loot names the corpse and quantity of every slot, so nothing is given to the last kill;
  opening it again adds nothing), plus kills of yours with nothing to loot (Skinning them without a
  corpse window, or the client reporting no loot a moment after the death). Corpses opened in a
  group, kills never looted, chests, quest rewards and hidden sources count as received pieces
  only ("source not verified"). Skinning windows have their own rate. Pieces per corpse is shown as
  an amount, never as a chance; rates never exceed 100%.
- Saved data (schema 2, `NgcFarmDB.customSchema`): per farm `killCount`, `drop` (raw counts per NPC
  id: kills, corpses observed, empty corpses, item occurrences and pieces, Skinning, unverified
  pieces, group corpses), `mergedSessions` (last 40 ids), `recentGUIDs` (corpses of the last 30
  min, at most 200, so a corpse of the last session is no new kill right after continuing), `uiMap`
  and `sessions`. No full GUID or event history is kept. Older farms are upgraded without removing
  anything: their kills stay, their drop chances are "not available" (nothing is made up from item
  counts) until a continued session collects them; the details page says since when they count.
- Export / Import carries the kill count and the drop statistics (checked on import).
- tools: test_continue.lua / .py (continuing, save window, reload recovery, NPC ids, area loot,
  group, hidden sources, Skinning, empty corpses, merging, migration). Mocked WoW APIs only.

## 2.11.2 — performance (2026-11-25)
- Recording a custom farm: the live map drawing of the recording is rebuilt only when kills or
  sightings change (and at most every 2 s), instead of every 2 s regardless; spawn points are
  merged per mob, so long recordings (hundreds of kills and sightings) no longer cause a short
  hitch every 2 seconds.
- Prices: the 5-second quote cache no longer builds a key string (and looks up the realm) for every
  lookup; a ranking asks for the same items thousands of times. Item data arriving from the
  server (GET_ITEM_INFO_RECEIVED, which fires for every item the client loads: Auction House,
  bags, chat links) now drops only that item's price; the session and the main window recalculate
  only for items in the session or valued before their data had loaded (before: every such event
  threw away all prices and refreshed the open main window).
- Minimap farm area: no new tables or strings 10 times a second while you move; texture colour,
  size and line thickness are set only when they change.
- Kill detection: a nameplate mob that is not fighting you yet is re-checked at most twice a second
  on health changes (it was checked on every health change of every nameplate); getting on its
  threat table (UNIT_THREAT_LIST_UPDATE) marks it as fought at once. Fought-mob GUIDs are
  forgotten when the session stops instead of piling up until /reload.
- Recording: mob names by NPC id from an index instead of a search through all 500 farms.
- No change to features, values or saved data.

## 2.11.1 (2026-11-25)
- Folder structure: the addon's files moved out of the main folder into subfolders: `Core/`
  (logic), `Data/` (ImportedPrices.lua and the generated SpotsExtra.lua, RouteData.lua), `UI/`
  (windows, map drawing, nameplate markers) and `Media/` (all .tga textures). NgcFarm.toc lists the
  new paths in the same load order; every texture path (addon icon in the AddOn list, logo,
  switches, grade badges, session buttons, map ring, nameplate mark) points into `Media/`.
  Nothing else changed: same features, same saved data.
- Updating from 2.11.0 or older: delete the old `NgcFarm` folder before unpacking (the old files
  next to NgcFarm.toc are no longer loaded, only left behind). Restart the game.
- tools: the generators write into `Data/`; build_release.py packs the subfolders; tests read
  the files from their folders. Needs NgcFarm Downloader 1.4.2 (older versions report SpotsExtra.lua
  and RouteData.lua as missing and change nothing).

## 2.11.0 — milestone (2026-11-25)
- Modules: separate addons can add a page to NgcFarm. Sidebar -> Modules lists them; a module
  registers through the global NgcFarmAPI (RegisterModule, DB, Open, UI with the NgcFarm look,
  ItemValue: items valued the way NgcFarm values them; API version 2). A module that fails to
  build shows its error on its page. First module: NgcFarm Mailer 0.5.0 (own repository).
- Custom farms: no limit any more and nothing is deleted automatically (before: the oldest farm
  was dropped past 40). Past 100 farms a chat reminder; Options -> Your data shows how many farms
  are saved and their estimated size.
- Data refreshed from wowforeverfriends.org on 2026-11-25 (spawns and loot item files downloaded
  again): no changes at the source, the data-check dates in the main window are current.

## 2.10.1 — milestone (2026-11-25)
- The "Farm area on map" switch is gone from the header (it is in Options -> Map); the Session
  window button sits next to Window Scale.

## 2.10.0 (2026-11-25)
- Options split into sub-pages: Prices & results, Map, Session, Your data (the last one opened is
  remembered). The session settings are full rows with descriptions again (While you farm:
  auto-pause, auto-start, bag space, players nearby).
- Respawn timers (Options -> Map, off by default): after a kill, the nearest database spawn of that
  mob counts down to its respawn on the world map and the minimap (Classic timer, or your recorded
  one when shorter).
- README rewritten for the current features.

## 2.9.4 (2026-11-25, develop)
- Spots.lua removed: SpotsExtra.lua (generated by tools/generate_spots.py and NgcFarm Downloader
  1.4.0+) is the whole farm list. The ten original farms use generated map points; their hand
  notes are gone. Needs NgcFarm Downloader 1.4.0 (older versions ask for Spots.lua).

## 2.9.3 (2026-11-25, develop)
- Options -> "Bag space": the free-slots / bags-full estimate can be switched off and is off by
  default (no bag sampling or warnings until you turn it on). The session-automation row in Options
  has shorter labels; hover a switch for its description.

## 2.9.2 (2026-11-25, develop)
- Options -> "Players nearby (crowding)": the players-nearby / crowded-farm check can be switched
  off and is off by default (no players are detected or shown until you turn it on).

## 2.9.1 (2026-11-25, develop)
- The ten original hand-picked farms are generated like all others (loot, Skinning, spawns from
  the public data), so NgcFarm Downloader keeps them current too (500 farms). Spots.lua keeps only
  what a generator cannot know: their map point, zone, faction and note (ns.SpotOverrides).
- A newer SpotsExtra.lua never adds a farm twice when an older Spots.lua still defines it.

## 2.9.0 (2026-11-25, develop)
- Recordings keep the loot per mob (when the corpse is readable): removing a mob from a custom
  farm takes exactly what it dropped (items and coins); other mobs fall back to the drop tables.
- Kills count only mobs you fought (on your threat table, targeting you or your target, and not
  tapped by others): a mob killed next to you by a guard or another player no longer counts.
- Respawn timers from your recordings (time between two kills at one spawn) replace the Classic
  baseline when shorter, with "Use my drop rates" on.
- Ice Thistle Yeti: Superior Mana Potion (<1%) removed to match the source.
- Price fallback (Options, on by default): an item your price source has no price for takes the
  next source that has one - TSM, Auctionator, Blackthornes TS - then the vendor price.
- Bags: free slots and when they will be full at the current loot rate (last 15 min), in the
  session window, the collapsed bar (warning) and the hover card.
- Auto-pause (Options, on, 3 min): no kills, loot or combat for that long pauses the session and
  the idle minutes are not counted; fighting resumes it. Auto-start (Options, off): fighting
  inside the chosen farm starts a session.
- Crowding: other players' nameplates in the last minute and mobs tapped by others (5 min); 3+
  players or 5+ tapped mobs shows "Crowded" with a better-ranked farm to try.
- History: Chart view (gold/hour of the last 30 sessions as bars, with the average; hover a bar)
  and Farms view (your farms compared: sessions, time, average and best gold/h, kills/h).
  Recorded sessions take the custom farm's name when it is saved.
- Custom farms: Export (share) gives a text code; Import on the Custom tab adds a farm from a
  code (checked field by field, never run as code).
- TomTom: with TomTom loaded, a "TomTom arrow" button in the details sets a waypoint to the
  middle of the farm's spawns.

## 2.8.0 — milestone (2026-11-25)
- Skinning and Tailoring are detected from your character: Skinning farms when Skinning is
  learned (or the client does not tell), cloth farms when Tailoring is learned.
- Options "No Skinning (loot only)" and the sidebar "Farm type" section are gone. Instead two
  icons beside Farm areas / Custom switch Skinning and Tailoring (coloured = on, grey = off;
  left-click toggles, right-click back to automatic). Skinning off hides Skinning farms and values
  everything as corpse loot; both off lists every farm as loot only. Custom farms always count
  both (no switches on the Custom tab; their sessions show Skins and Cloth).
- Right-click a farm in the list: the world map opens at its zone with the farm's spawn area
  drawn (circles / outline) - a preview that keeps the chosen farm and the map setting.

## 2.7.0 (2026-11-25)
- Custom farms: remove a mob (X) in the recording summary before saving, or later in the
  Custom tab. Its kills, spawn points and sightings go, and its share of the loot (by the
  database drop tables; unknown items, coins and XP by kills); the estimate, gold/h and grade
  are recalculated and the farm lists what was removed.
- Custom tab: the farm name can be edited (Enter or Rename).
- A chosen custom farm marks only its own recorded mobs on nameplates (no database or nearby farms).
- Session window title shows the live sample grade icon while recording (poor -> bronze ->
  silver -> gold); the hover card shows the grade and what the next one needs.
- Collapsed session window: two lines - title and buttons, then total gold and kills (250 wide).

## 2.6.1 (2026-11-25)
- Session kills also come from nameplate deaths (your tagged mobs; not tap-denied), so kills
  count without looting and with hidden GUIDs; each mob once (a looted corpse is not counted
  again). Fixes the kill count on the session bar, card, report and History staying at 0.

## 2.6.0 (2026-11-25)
- Stopping a recording (Stop on the Rec button, or the session Stop while recording) opens a
  summary window in the NgcFarm style: the addon's grade (gold / silver / bronze / poor) with
  the estimated gold/h and what the next grade needs, zone, time, kills, spawn points, coins,
  item value, total and gold/h, XP, the mobs (kills, seen) and the loot with values.
- The farm name is editable there (starts with the first mob killed); Save farm stores and
  selects it, Discard drops it. Until you choose, the recording is kept and the window comes
  back after a /reload. A recording with nothing in it says so and saves nothing.

## 2.5.7 (2026-11-25)
- After Stop the farm just recorded becomes the chosen one (Extended Farm -> Custom, shown on
  the map). Only when nothing was saved (no kills, sightings or loot) does the previous choice return.

## 2.5.6 (2026-11-25)
- Recording deselects the chosen farm: no highlighted farm, the details say a custom farm
  is being recorded and farms cannot be picked until Stop, which brings the previous
  choice back. The session hover card shows "Custom (recording)" instead of a nearby farm.
- A recorded farm is named after the first mob killed ("Scorpid Hunter", then
  "Scorpid Hunter 2"); without kills it is still zone + start time. Existing farms keep their names.

## 2.5.5 (2026-11-25)
- Collapsed session bar also shows the kill count and keeps the Rec / Stop button
  (as a pictogram) when recording is enabled; the bar is a little wider (290).

## 2.5.4 (2026-11-25)
- Session window: chevron button in the title bar collapses it to a single bar with the
  total gold (remembered across reloads). Hovering the total shows a live card with the
  farm, status and time, gold/h, total, coins, loot / skins / cloth, kills (and per hour),
  skinned, XP/h, price warnings and recording time. Dragging the bar still moves it.

## 2.5.3 (2026-11-25)
- Header: the data line has its own row and a shorter text ("Data (wowforeverfriends.org,
  Classic baseline): updated 25.11 00:40 by NgcFarm Downloader"); the header text is wider
  and limited to two lines, so it no longer runs into the line below.

## 2.5.2 (2026-11-25)
- Main window data line shows when NgcFarm Downloader last updated the farm data
  ("updated by NgcFarm Downloader 25.11 00:35"); outdated data now points to NgcFarm Downloader.

## 2.5.0 — milestone (2026-11-24)
Audit and optimisation of the 2.3–2.4 development builds.
- Farm areas: spawns are bucketed in a grid, so building a farm area is about 4× faster.
- Farm list: shows the best 100 farms (fewer frames to build and update); a selected farm stays selected.
- Window timer refreshes rank the farm areas in the background (no frame hitch every couple of minutes).
- Session window: texts are set only when they change; the Loot / Skins / Cloth line is fitted only when it changes.
- Events: player-only spell cast events; nameplate health only while recording; loot patterns cached.
- Kills-to-level code removed (no longer shown); the leveling module only tracks XP.
- Recorded farms are saved compactly (kills and spawn points; path and sightings summarised); up to 40 farms.

## 2.4 (development)
- Experimental recording rebuilt: Rec / Stop in the session window, spawn points from kills and nameplate
  sightings, kills from nameplate deaths, graded samples (gold / silver / bronze / poor), X to delete.
- While recording, no chosen farm applies (no markers, map shows the recording).
- Stop recording ends the farming session.
- Session window: Total only option, wrapped lines no longer overlap, Loot / Skins / Cloth fits one line.
- Fixed: "blocked from an action only available to the Blizzard UI" (combat log is off limits).

## 2.3 (development)
- Farm type: Skinning, Cloth, Cloth + Skinning (about 270 cloth farms).
- Nameplates: small gold X for farm mobs instead of [SG]; KTL removed.
- Session window: Skins / Cloth only when that farming is on; XP/h line optional.
- Show unavailable: reachable locked farms are mixed into the ranking.

## 2.2 — milestone
- Logo, addon icon, minimap icon, main window button in the session window.

## 2.1
- TradeSkillMaster as a price source; header tools; session window opens on first start.

## 2.0
- Rebrand from Skinning Gold to NgcFarm; EllesmereUI-style interface; window scale.
