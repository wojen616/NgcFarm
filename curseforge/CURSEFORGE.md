# NgcFarm – CurseForge listing

## General tab

**Project name**
NgcFarm

**Logo**
`logo.png` (512×512, original artwork: no game assets, logos or trademarks)

**Summary** (one line, English)
Record your own farms and see what they really bring in: loot, coins, gold/hour, XP/hour and your own drop chances.

**Class:** Addons

**Main category:** Professions

**Additional categories:** Auction & Economy · Map & Minimap · Quests & Leveling

**Allow Comments:** yes  **Unlisted project:** no (or yes for a private test release first)

---

## Description tab (paste as Markdown)

**NgcFarm** turns your own play into farms. Record a farm, or save the place you just farmed, and NgcFarm shows what it really brought in: kills, loot, coins, gold per hour, XP per hour and your own drop chances, valued with your Auction House prices.

Built for **WoW Forever** (Classic-era world).

### Features

**Your farms**
- **Rec** in the session window: start a new recording, save the place you just farmed (passive tracking), or continue a saved farm.
- One kind of farm with one or many mobs. **Activate** a farm to farm it: its kills and loot are added to it.
- Per farm: kills per mob, map points, every item with its pieces and value, coins, gold/h, kills/h and a **sample grade** (Bronze, Silver, Gold) from your own kills and time.
- **My drop**: sources with the item / sources you observed. Skinning is counted apart, never as a corpse drop.
- Mob portraits and item icons open their **Wowhead Forever** link.
- Sort your farms by gold/hour or name. Rename, remove and restore mobs, remove items, export and import farms as a text code.

**Live session**
- Movable, scalable session window: Kills, Items, Coins, Loot (by quality), Gold / h, Total, XP/h and time to level.
- **Passive tracking** counts your activity per place when no farm is active.
- One **Loot**: every item once, Skinning and cloth included. Coins are real gold; Loot is the value of your items at current prices.
- Auto-pause when idle, bag space, players nearby, collapsed bar with time to level.

**History**
- Every session with date, duration, farm, value (coins + loot), gold/h, kills and XP; chart and farms compared; merge or delete records.

**Maps and nameplates**
- The chosen farm's area on the **world map** (OpenMap supported) and **minimap**; TomTom arrow.
- A gold X beside your farm's mobs while you farm it; `K: n` kill counts beside enemy nameplates.

**Prices**
- **Blackthornes TS**, **Auctionator** or **TradeSkillMaster**, with a fallback to the next source and then the vendor price.
- Shows how fresh your AH data is. Items without a price are never counted as zero.

### Commands
- `/ngc` – open the main window
- `/ngc hud` – session window
- `/ngc start`, `/ngc pause`, `/ngc resume`, `/ngc stop`, `/ngc report`
- `/ngc fee PERCENT` – Auction House cut
- `/ngc map` – explains the map drawing and nameplate markers

### Optional addons
- **Blackthornes TS**, **Auctionator** or **TradeSkillMaster** for Auction House prices (vendor prices work without them).
- **OpenMap** for drawing on its stitched world map, **TomTom** for waypoints.

### Good to know
- Every farm value comes from what you recorded. Loot values are estimates at your latest AH prices; repairs and failed auctions are not included.
- No data is sent anywhere. Settings, history and farms are stored in your SavedVariables.

---

## License tab
Recommended: **MIT License** – others may use and modify the code with attribution.
(Choose *All Rights Reserved* instead if you do not want copies or forks.)

## Screenshots worth adding
1. Farms page – a farm with its cards, mobs and items.
2. Session window during a farm (gold/h, XP/h).
3. History tab with totals.
4. World map / OpenMap with a farm's area.
5. Nameplates with the gold X beside farm mobs.
