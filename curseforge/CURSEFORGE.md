# NgcFarm – CurseForge listing

## General tab

**Project name**
NgcFarm

**Logo**
`logo.png` (512×512, original artwork: no game assets, logos or trademarks)

**Summary** (one line, English)
Find the most profitable skinning farms, plan efficient routes and track loot value, gold/hour and XP/hour for every session.

**Class:** Addons

**Main category:** Professions

**Additional categories:** Auction & Economy · Map & Minimap · Quests & Leveling

**Allow Comments:** yes  **Unlisted project:** no (or yes for a private test release first)

---

## Description tab (paste as Markdown)

**NgcFarm** helps you decide *where* to farm and shows *how much* you are really making while you do it. It ranks skinnable mobs and nearby farming routes by expected gold per hour for your level and Skinning skill, and tracks every session: loot value, gold/h, XP/h and kills to level.

Built for **WoW Forever** (Classic-era world).

### Features

**Farming spots and routes**
- **500 farming spots (Skinning and cloth)**: every worthwhile skinnable or cloth-dropping mob with a dense spawn area, generated from the Classic database and Questie, plus hand-picked classics.
- **Single Mob** – compare skinnable mobs by loot + Skinning value per kill and how common they are.
- **Extended Farm** – a farm area around each spot: the main mob plus nearby mobs added only when they raise modeled gold/hour (walking included; respawn times are not modeled).
- Filters for your level, Skinning skill and faction; **No Skinning** mode values corpse loot only.
- Detailed breakdown per item: drop chance, vendor and Auction House price, value per kill or per loop.

**Live session tracking**
- Small, movable and scalable session window: gold per hour, total, **XP/h** and time to level.
- **Real gold**: coins you loot are counted as real gold; items are split into **corpse loot** and **Skins** at current prices.
- **Pause / Resume / Stop**; every stopped session is saved.
- A small gold **X** beside the names of the mobs you are farming (nameplates and tooltips), while the farm is running.

**Learns from your play**
- **Your kill rate**: kills, fight/loot/Skinning time are measured in every session; turn on *Use my kill rate* to rank spots and routes with it.
- **Your drop rates**: every corpse you loot and skin is counted per mob and shown next to the Classic baseline (green *you 38% (34)*); *Use my drop rates* blends them into the values.

**History**
- Every session with date, duration, spot, value (coins + items), gold/h, kills and XP.
- Totals and averages across all sessions; delete or merge records.

**Maps**
- Shade the selected farm area (about 10 m around every spawn) on the **world map** and **minimap** (rotating minimap supported).
- Works with **OpenMap**'s stitched map and adds a toggle to its menu.

**Prices**
- Uses **Blackthornes TS**, **Auctionator** or **TradeSkillMaster** – your choice in Options.
- Shows how fresh your AH data is and when a new scan is due.
- Gray items use vendor prices; other items use the better of vendor price and AH price after the AH cut (adjustable).

**Experimental: record your own farm**
- Turn it on in Options and press **Rec** in the session window: kills, spawn points, loot, coins and time are recorded.
- Stop saves it under **Extended Farm → Custom** with an estimated gold/h and a sample grade (gold / silver / bronze / poor).

### Commands
- `/ngc` – open the main window
- `/ngc hud` – session window
- `/ngc start`, `/ngc pause`, `/ngc resume`, `/ngc stop`, `/ngc report`
- `/ngc fee PERCENT` – Auction House cut
- `/ngc map` – explains what the map drawing and nameplate markers are doing

### Optional addons
- **Blackthornes TS** or **Auctionator** for Auction House prices (vendor prices work without them).
- **OpenMap** for drawing on its stitched world map.

### Good to know
- Values are **estimates**: drop rates and spawn positions come from a Classic baseline database (wowforeverfriends.org), not verified Forever data. Prices are only as fresh as your last AH scan.
- Coins are real gold; item values are what your loot is worth at current prices. Repairs and failed auctions are not included.
- No data is sent anywhere. Settings, history and recorded farms are stored in your SavedVariables.

---

## License tab
Recommended: **MIT License** – others may use and modify the code with attribution.
(Choose *All Rights Reserved* instead if you do not want copies or forks.)

## Screenshots worth adding
1. Main window – Extended Farm route with the cards and the mob list.
2. Session window during a farm (gold/h, XP/h).
3. History tab with totals.
4. World map / OpenMap with a drawn route.
5. Nameplates with the gold X beside farm mobs.
