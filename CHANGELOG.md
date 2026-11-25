# NgcFarm changelog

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
