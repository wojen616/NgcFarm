-- 3.3 Top loot: the loot log (one corpse once, by GUID), the ranking of items (value / 100 kills, AH
-- price), sources, filters, price history, Favorites and the page's clicks. Run with any Lua
-- 5.1-compatible interpreter (or via tools/test_top_loot.py / lupa). Mocked WoW APIs: nothing here
-- was run in the game client.
ROOT = ROOT or (arg and arg[0] and arg[0]:match('^(.*)[/\\]tools[/\\][^/\\]+$')) or '.'
local unpack = unpack or table.unpack
local loadchunk = loadstring or load

local function read(name)   -- an addon file by name, from Core/, Data/ or UI/
    for _, dir in ipairs({'Core/', 'Data/', 'UI/'}) do
        local f = io.open(ROOT .. '/' .. dir .. name, 'rb')
        if f then local text = f:read('*a'); f:close(); return text end
    end
    error('addon file not found: ' .. name)
end

local function fresh()
    ns = {}; clock = 1000; messages = {}; SlashCmdList = {}
    NgcFarmDB, NgcFarmCharDB, Auctionator, TSM_API = nil, nil, nil, nil   -- every test starts from a fresh install
    function time() return 1795284500 end
    function GetTime() return clock end
    function GetRealmName() return 'CAMWOW EU5 Realm 6 PvP' end
    function UnitFactionGroup() return 'Horde' end
    function GetItemInfo(id) return 'Item', nil, 1 end
    LOOT_ITEM_SELF = 'You receive loot: %s.'
    LOOT_ITEM_SELF_MULTIPLE = 'You receive loot: %sx%d.'
    local M = {}; M.__index = M
    function M:SetScript(k, v) self.scripts[k] = v end
    function M:RegisterEvent(k) self.events[k] = true end
    function M:SetText(v) self.text = tostring(v) end
    function M:GetText() return self.text or '' end
    function M:SetSize(w, h) self.width = w; self.height = h end
    function M:SetWidth(w) self.width = w end
    function M:SetHeight(h) self.height = h end
    function M:GetWidth() return self.width or 1400 end
    function M:GetHeight() return self.height or 900 end
    function M:GetStringHeight() local _, n = (self.text or ''):gsub('\n', ''); return (n + 1) * 15 end
    function M:IsShown() return self.shown end
    function M:Hide() self.shown = false end
    function M:Show() self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
    function M:GetChecked() return self.checked end
    function M:SetChecked(v) self.checked = v end
    function M:HasFocus() return false end
    function M:SetFocus() self.focused = true end
    function M:HighlightText(a, b) self.highlight = {a, b} end
    function M:GetFrameLevel() return 1 end
    function M:GetEffectiveScale() return 1 end
    function M:GetCenter() return 0, 0 end
    function M:GetPoint() return 'CENTER', nil, 'CENTER', 0, 0 end
    function M:SetPoint(...) self.point = {...} end
    function M:SetScrollChild(c) self.child = c end
    function M:SetVerticalScroll(v) self.scroll = v end
    function M:GetVerticalScroll() return self.scroll or 0 end
    function M:SetOwner() end
    function M:AddLine(line) self.lines = self.lines or {}; self.lines[#self.lines + 1] = line end
    local noop = function() end
    for _, k in ipairs({'SetJustifyH', 'SetJustifyV', 'SetFont', 'SetFontObject', 'SetTextColor',
        'SetAutoFocus', 'SetNumeric', 'SetMaxLetters', 'ClearFocus', 'SetAllPoints', 'SetColorTexture',
        'SetHighlightTexture', 'SetFrameStrata', 'SetFrameLevel', 'SetClampedToScreen', 'SetMovable',
        'EnableMouse', 'RegisterForDrag', 'RegisterForClicks', 'SetBackdrop', 'SetBackdropColor',
        'SetBackdropBorderColor', 'StartMoving', 'StopMovingOrSizing', 'ClearAllPoints', 'SetScale', 'SetTexture', 'SetNormalTexture', 'SetPushedTexture'}) do M[k] = noop end
    function CreateFrame(kind, name, parent)
        local f = setmetatable({scripts = {}, events = {}, shown = true, parent = parent}, M)
        if name then _G[name] = f end
        frame = f
        return f
    end
    function M:CreateFontString() return CreateFrame() end
    function M:CreateTexture() return CreateFrame() end
    function M:CreateLine() local l = CreateFrame(); l.isLine = true; return l end
    function M:SetStartPoint(_, _, x, y) self.from = {x, y} end
    function M:SetEndPoint(_, _, x, y) self.to = {x, y} end
    function M:GetParent() return self.parent end
    function M:SetParent(p) self.parent = p end
    function M:HookScript(k, v) self.hooks = self.hooks or {}; self.hooks[k] = v end
    function M:SetThickness(v) self.thickness = v end
    function M:SetFrameLevel(v) self.level = v end
    function M:GetChildren() return end
    function M:SetMaxLetters(n) self.maxLetters = n end
    function M:SetEnabled(v) self.enabledState = v end
    function M:GetRegions() return end
    function M:SetWordWrap(v) self.wrap = v end
    function M:SetVertexColor(...) self.color = {...} end
    function M:GetFontString() return self.fs end
    UIParent = CreateFrame(); Minimap = CreateFrame(); GameTooltip = CreateFrame()
    function GameTooltip:SetText(v) self.text = tostring(v); self.lines = {} end
    function GameTooltip:SetItemByID(id) self.text = 'item:' .. id; self.lines = {} end
    DEFAULT_CHAT_FRAME = {AddMessage = function(_, m) messages[#messages + 1] = m end}
    function UnitLevel() return 60 end
    function date(fmt, t) return 'D' .. tostring(t) end
    timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    names = {[900001] = 'Silk Cloth', [900002] = 'Wool Cloth', [900003] = 'Light Leather', [900004] = 'Runecloth',
        [900005] = 'Stringy Wolf Meat', [900006] = 'Shiny Fish Scales'}
    function GetItemInfo(id) if names[id] then return names[id], nil, 1 end end
    -- Where you are: map 1429 (Elwynn Forest, a zone), a cave map 9001 inside it, or map 1430.
    playerMap, subzone = 1429, 'Fargodeep Mine'
    local maps = {[1429] = {mapID = 1429, name = 'Elwynn Forest', mapType = 3, parentMapID = 1415},
        [9001] = {mapID = 9001, name = 'Fargodeep Mine', mapType = 4, parentMapID = 1429},
        [1430] = {mapID = 1430, name = 'Westfall', mapType = 3, parentMapID = 1415}}
    C_Map = {GetBestMapForUnit = function() return playerMap end, GetMapInfo = function(id) return maps[id] end}
    function GetRealZoneText() local m = maps[playerMap]; return m and m.name end
    function GetSubZoneText() return subzone end
    prices = {}
    BlackthornesTSDB = {prices = {['CAMWOW EU5 Realm 6 PvP-Horde'] = prices}}
    for _, name in ipairs({'ImportedPrices.lua', 'Prices.lua', 'NpcNames.lua', 'History.lua', 'Recorder.lua', 'Tracker.lua', 'Kills.lua',
        'LootLog.lua', 'TopLoot.lua', 'Passive.lua', 'Migrate.lua', 'Core.lua', 'Watch.lua', 'Media.lua'}) do
        assert(loadchunk(read(name), '@' .. name))('NgcFarm', ns)
        if name == 'Core.lua' then coreFrame = frame end
    end
    coreFrame.scripts.OnEvent(coreFrame, 'ADDON_LOADED', 'NgcFarm')
    ns.Kills._Reset()
    ns.ImportedPrices = nil                       -- only the prices of each test
end

local tests, order = {}, {}
local function test(name, fn) tests[name] = fn; order[#order + 1] = name end
local function close(a, b) return math.abs(a - b) < 1e-9 end

local serial = 0
local function guid(npc) serial = serial + 1; return string.format('Creature-0-1-2-3-%d-%08d', npc, serial) end
-- One loot window: slots = {{item = id or nil (coins), sources = {guid, qty, ...}}}; read like LOOT_READY.
local function window(slots)
    function GetNumLootItems() return #slots end
    function GetLootSlotLink(i) local s = slots[i]; return s.item and ('|cffffffff|Hitem:' .. s.item .. '::::|h[x]|h|r') or nil end
    function GetLootSlotType(i) return slots[i].item and 1 or 2 end
    function GetLootSourceInfo(i) return unpack(slots[i].sources) end
    return ns.LootLog.ReadWindow()
end
-- n corpses of an NPC opened alone, each with the items of items(i) = {[id] = pieces} (and coins).
local function corpses(npc, n, items)
    for i = 1, n do
        local g = guid(npc)
        local slots = {{sources = {g, 37}}}                 -- coins: never kept
        for id, q in pairs(items(i) or {}) do slots[#slots + 1] = {item = id, sources = {g, q}} end
        window(slots)
    end
end
local function price(id, copper, seen, field) prices[id] = {[field or 'market'] = copper, seen = seen or 1795284000} end
local function every(n, id, q) return function(i) if i % n == 0 then return {[id] = q} end end end

local function loadUI()
    assert(loadchunk(read('Modules.lua'), '@Modules.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    assert(loadchunk(read('TopLootPage.lua'), '@TopLootPage.lua'))('NgcFarm', ns)
    ns.UI:Toggle()
    ns.UI:SelectTab('toploot')
    return ns.UI.panel, ns.TopLootUI.Page()
end

test('loot log: one corpse once (LOOT_READY then LOOT_OPENED), stacks whole, coins out, by NPC and zone', function()
    local L = ns.LootLog
    local g = guid(113)
    local slots = {{item = 900001, sources = {g, 3}}, {sources = {g, 120}}, {item = 900005, sources = {g, 1}}}
    assert(window(slots) == 1 and window(slots) == 0, 'the second read of the window adds nothing')
    local s = L.Sample(113)
    assert(s.obs == 1 and s.items[900001][1] == 1 and s.items[900001][2] == 3 and s.items[900005][2] == 1)
    for id in pairs(s.items) do assert(id == 900001 or id == 900005, 'coins are not an item') end
    -- Area loot: two corpses in one window, each its own source.
    local a, b = guid(113), guid(113)
    window({{item = 900001, sources = {a, 2, b, 1}}})
    s = L.Sample(113)
    assert(s.obs == 3 and s.items[900001][1] == 3 and s.items[900001][2] == 6)
    -- A cave map goes up to its zone; the subzone is kept for the place text.
    playerMap = 9001
    corpses(113, 1, function() return {} end)
    assert(L.Sample(113, 1429).obs == 4 and L.Places(113)[1].name == 'Elwynn Forest' and L.Places(113)[1].sub == 'Fargodeep Mine')
    playerMap = 1430
    corpses(113, 2, function() return {} end)
    assert(L.Sample(113, 1430).obs == 2 and L.Sample(113).obs == 6 and #L.Zones() == 2)
    -- Survives a /reload: the same corpse later is not counted again (saved recent GUIDs).
    assert(window({{item = 900001, sources = {g, 3}}}) == 0)
end)

test('loot log: group loot, hidden GUIDs, Pick Pocket and objects are not observations; Skinning kept apart', function()
    local L = ns.LootLog
    function IsInGroup() return true end
    local g = guid(113)
    window({{item = 900001, sources = {g, 5}}})
    IsInGroup = nil
    window({{item = 900001, sources = {g, 5}}})
    assert(L.Sample(113).obs == 0, 'a corpse opened in a group never becomes an observation, even later alone')
    window({{item = 900001, sources = {}}})                                   -- no readable source
    window({{item = 900001, sources = {'GameObject-0-1-2-3-9999-00000001', 1}}})
    local living = guid(113)
    function UnitGUID(u) if u == 'target' then return living end end
    function UnitIsDead() return false end
    window({{item = 900001, sources = {living, 1}}})                          -- Pick Pocket
    UnitGUID, UnitIsDead = nil, nil
    assert(next(NgcFarmDB.lootLog.npc) == nil, 'nothing logged')
    -- Skinning right after a cast: its own sample.
    local c = guid(1131)
    window({{item = 900005, sources = {c, 1}}})
    ns.Tracker._SkinCast(clock)
    window({{item = 900003, sources = {c, 2}}})
    ns.Tracker._SkinCast(-1000)
    local s = L.Sample(1131)
    assert(s.obs == 1 and s.items[900003] == nil and s.skin.obs == 1 and s.skin.items[900003][2] == 2)
end)

test('loot log: a kill with nothing to loot is an empty observation; looting it later undoes that', function()
    local L = ns.LootLog
    function CanLootUnit() return false end
    local g = guid(113)
    assert(L.Died(g, 113) and #timers == 1)
    timers[1]()
    local s = L.Sample(113)
    assert(s.obs == 1 and s.empty == 1)
    window({{item = 900001, sources = {g, 2}}})
    s = L.Sample(113)
    assert(s.obs == 1 and s.empty == 0 and s.items[900001][2] == 2, 'the same corpse once')
    -- Looted before the check: no empty observation.
    local h = guid(113)
    L.Died(h, 113); window({{item = 900001, sources = {h, 1}}}); timers[2]()
    s = L.Sample(113)
    assert(s.obs == 2 and s.empty == 0)
    -- In a group: no check at all.
    function IsInGroup() return true end
    assert(not L.Died(guid(113), 113)); IsInGroup = nil
    -- Kills.CheckDeath hands its new kills to the log.
    local unit = guid(113)
    ns.Tracker.Verdict = function() return 'yours' end
    function UnitGUID() return unit end
    ns.Kills.CheckDeath('nameplate1')
    assert(#timers == 3, 'Kills.CheckDeath asked the log to check the corpse')
    CanLootUnit, UnitGUID = nil, nil
end)

test('19 kills do not qualify, 20 do; the threshold is per NPC, never the sum of mobs', function()
    local TL = ns.TopLoot
    price(900001, 1000)
    corpses(113, 19, every(2, 900001, 1))
    corpses(114, 19, every(2, 900001, 1))
    local r = TL.Build({view = 'top'})
    assert(#r.items == 0 and #r.under == 2 and r.under[1].kills == 19, '38 kills of two mobs are not 20 of one')
    corpses(113, 1, every(1, 900001, 1))
    r = TL.Build({view = 'top'})
    assert(#r.items == 1 and r.items[1].best.npc == 113 and r.items[1].best.kills == 20 and #r.items[1].sources == 1)
    -- 10 pieces / 20 kills x 100 x 10s = 50 g of this item per 100 kills.
    assert(close(r.items[1].best.perKill, .5) and close(r.items[1].value, 50000))
    -- The threshold never goes below 20; above it, the mob drops out again.
    assert(TL.ClampKills(5) == 20 and TL.ClampKills('abc') == 20 and TL.ClampKills(25.7) == 25)
    assert(#TL.Build({view = 'top', minKills = 10}).items == 1 and #TL.Build({view = 'top', minKills = 21}).items == 0)
end)

test('stacks: pieces per kill counts every piece; drop chance counts corpses with the item', function()
    price(900002, 500)
    corpses(113, 20, function(i) if i <= 5 then return {[900002] = 4} end end)   -- 5 corpses x 4 pieces
    local e = ns.TopLoot.Build({view = 'top'}).items[1]
    assert(e.best.pieces == 20 and close(e.best.perKill, 1) and close(e.best.chance, .25) and e.best.hits == 5)
    assert(close(e.value, 100 * 500))
    local V = (function() assert(loadchunk(read('Modules.lua'), '@Modules.lua'))('NgcFarm', ns); assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
        assert(loadchunk(read('TopLootPage.lua'), '@TopLootPage.lua'))('NgcFarm', ns); return ns.TopLootUI end)()
    local _, lines = V.PerKillTip(e.best)
    assert(lines[1] == '20 pieces / 20 kills. A stack counts whole.' and lines[2] == 'Drop chance: 25.0% (5 of 20 had it).', lines[2])
    local _, vlines = V.ValueTip(e)
    assert(vlines[1] == '100 items / 100 kills × current AH price. Estimated item value.', vlines[1])
end)

test('a new AH price changes the order without new kills; ties keep a stable order', function()
    local TL = ns.TopLoot
    corpses(113, 20, function() return {[900001] = 1, [900002] = 1} end)
    price(900001, 1000); price(900002, 2000)
    local r = TL.Build({view = 'top'})
    assert(r.items[1].id == 900002 and r.items[2].id == 900001)
    local rev = ns.LootLog.Rev()
    price(900001, 3000, 1795284400)
    r = TL.Build({view = 'top'})
    assert(ns.LootLog.Rev() == rev and r.items[1].id == 900001 and r.items[2].id == 900002, 'reordered by the price alone')
    -- Equal values: the AH price decides, then the item id - always the same order.
    price(900002, 3000, 1795284400)
    for _ = 1, 3 do
        r = TL.Build({view = 'top'})
        assert(r.items[1].id == 900001 and r.items[2].id == 900002)
    end
    -- AH price sort: one piece's price, highest first.
    corpses(114, 20, function() return {[900004] = 1} end)
    price(900004, 2500)
    r = TL.Build({view = 'top', sort = 'price'})
    assert(r.items[1].price == 3000 and r.items[3].id == 900004)
end)

test('top 10 are items (best NPC each, never a sum); a row opens at most 5 sources, best first', function()
    local TL = ns.TopLoot
    for i = 1, 12 do
        local id = 910000 + i
        names[id] = 'Thing ' .. i; price(id, 100 * i)
        corpses(200 + i, 20, function() return {[id] = 1} end)
    end
    local r = TL.Build({view = 'top'})
    assert(#r.items == 10 and r.items[1].id == 910012 and r.items[10].id == 910003, 'top 10 by value')
    -- One item from 7 mobs: the best mob is its value, the others are not added; 5 shown.
    price(900001, 10000)
    for k = 1, 7 do corpses(300 + k, 20, function(i) if i <= k then return {[900001] = 1} end end) end
    local e
    for _, x in ipairs(TL.Build({view = 'top'}).items) do if x.id == 900001 then e = x end end
    assert(e.best.npc == 307 and close(e.value, 7 / 20 * 100 * 10000), 'best source only')
    assert(#e.sources == 5 and e.more == 2 and e.sources[1].npc == 307 and e.sources[5].npc == 303)
    for i = 2, 5 do assert(e.sources[i - 1].value >= e.sources[i].value) end
end)

test('the log is not the farms: farms with the same mobs do not double it; removing a mob from a farm keeps it', function()
    local TL, R = ns.TopLoot, ns.Recorder
    price(900001, 1000)
    corpses(113, 20, every(2, 900001, 1))
    local before = TL.Build({view = 'top'}).items[1]
    local farm = {name = 'A', zone = 'Elwynn Forest', map = 0, seconds = 600, started = 1, killCount = 20,
        kills = {{id = 113, name = 'Stonetusk Boar'}}, npcs = {{id = 113, name = 'Stonetusk Boar', count = 20}},
        items = {[900001] = 10}, mobLoot = {[113] = {items = {[900001] = 10}, coins = 0}}, spawns = {}, seen = {}, sightingCount = 0, walked = 0}
    local a = R.Commit(farm)
    local copy = {}; for k, v in pairs(farm) do copy[k] = v end; copy.name = 'B'
    local b = R.Commit(copy)
    local after = TL.Build({view = 'top'}).items[1]
    assert(after.best.kills == before.best.kills and after.best.pieces == before.best.pieces and close(after.value, before.value))
    assert(#TL.FarmsOf(113) == 2, 'both farms offered by Open farm')
    assert(R.RemoveNPC(a, 113))
    after = TL.Build({view = 'top'}).items[1]
    assert(after.best.kills == 20 and after.best.pieces == 10, 'the log keeps its observations')
    assert(#TL.FarmsOf(113) == 1 and TL.FarmsOf(113)[1].id == b.id)
end)

test('no price and no price history make nothing up; Favorites keep pinned items outside the ranking', function()
    local TL = ns.TopLoot
    corpses(113, 20, function() return {[900001] = 1, [900002] = 1} end)
    price(900001, 1000)
    local r = TL.Build({view = 'top'})
    assert(#r.items == 1 and r.items[1].id == 900001 and r.unpriced == 1, 'no AH price: not ranked')
    assert(r.items[1].change == nil, 'first price: no change (not 0%)')
    -- A vendor price never stands in.
    NgcFarmDB.priceFallback = false
    assert(TL.Price(900002) == nil)
    NgcFarmDB.priceFallback = nil
    -- Pinned: listed in Favorites with "—", kept after it leaves the ranking.
    assert(TL.SetFavorite(900002, true) and TL.SetFavorite(900004, true))
    local f = TL.Build({view = 'favorites'})
    assert(#f.items == 2 and f.items[1].id == 900002 and f.items[1].price == nil and f.items[1].value == nil and f.items[1].best.npc == 113)
    assert(f.items[2].id == 900004 and f.items[2].best == nil, 'a pinned item with no source stays')
    assert(NgcFarmDB.topLoot.favorites[900002] and NgcFarmDB.topLoot.favorites[900004], 'saved in SavedVariables')
    for i = 1, 11 do names[920000 + i] = 'Pin ' .. i; TL.SetFavorite(920000 + i, true) end
    assert(#TL.Build({view = 'favorites'}).items == 13, 'no limit of 10')
    TL.SetFavorite(900004, false)
    assert(#TL.Build({view = 'favorites'}).items == 12 and NgcFarmDB.topLoot.favorites[900004] == nil)
end)

test('price history: a new point only for a different price, compared within one source and realm', function()
    local TL = ns.TopLoot
    corpses(113, 20, function() return {[900001] = 1} end)
    price(900001, 1000, 1795280000)
    for _ = 1, 5 do TL.Build({view = 'top'}) end
    local ctx = 'blackthornes|market|CAMWOW EU5 Realm 6 PvP-Horde'
    assert(#NgcFarmDB.topLoot.prices[ctx][900001] == 1, 'reading the same price again is not a new point')
    price(900001, 1250, 1795284000)
    local e = TL.Build({view = 'top'}).items[1]
    assert(#NgcFarmDB.topLoot.prices[ctx][900001] == 2 and close(e.change.pct, .25) and e.change.prev == 1000 and e.change.at == 1795280000)
    e = TL.Build({view = 'top'}).items[1]
    assert(close(e.change.pct, .25), 'the change stays until the price changes again')
    price(900001, 1000, 1795284200)
    e = TL.Build({view = 'top'}).items[1]
    assert(close(e.change.pct, -.2) and e.change.prev == 1250)
    -- Another realm (or source field): its own history, nothing compared across.
    function GetRealmName() return 'Other Realm' end
    BlackthornesTSDB.prices['Other Realm-Horde'] = {[900001] = {market = 5000, seen = 1795284300}}
    e = TL.Build({view = 'top'}).items[1]
    assert(e.price == 5000 and e.change == nil, 'no earlier price on this realm: "—"')
    function GetRealmName() return 'CAMWOW EU5 Realm 6 PvP' end
    BlackthornesTSDB.prices['CAMWOW EU5 Realm 6 PvP-Horde'][900001] = {min = 900, seen = 1795284400}
    e = TL.Build({view = 'top'}).items[1]
    assert(e.price == 900 and e.change == nil, 'min is not compared with market')
    -- Bounded.
    for i = 1, 10 do TL.RecordPrice(900001, 2000 + i, {provider = 'tsm', field = 'dbmarket', realm = 'x'}) end
    assert(#NgcFarmDB.topLoot.prices['tsm|dbmarket|x'][900001] == TL.HISTORY)
    local V = (function() assert(loadchunk(read('Modules.lua'), '@Modules.lua'))('NgcFarm', ns); assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
        assert(loadchunk(read('TopLootPage.lua'), '@TopLootPage.lua'))('NgcFarm', ns); return ns.TopLootUI end)()
    assert(V.ChangeText(nil):find('—', 1, true) and V.ChangeText({pct = .125}):find('arrow_up', 1, true) and V.ChangeText({pct = .125}):find('12.5%', 1, true))
    assert(V.ChangeText({pct = -.2}):find('arrow_down', 1, true) and V.ChangeText({pct = -.2}):find('ff7266', 1, true))
    local _, lines = V.ChangeTip({price = 1250, change = {prev = 1000, at = 7}})
    assert(lines[1]:find('Previous price', 1, true) and lines[2] == 'Since D7')
end)

test('filters: zone scope (no global numbers as local), threshold and search pick the best source anew', function()
    local TL = ns.TopLoot
    price(900001, 1000)
    playerMap = 1429
    corpses(113, 20, every(4, 900001, 1))            -- Elwynn: 0.25 per kill
    playerMap = 1430
    corpses(114, 20, every(2, 900001, 1))            -- Westfall: 0.5 per kill
    corpses(113, 20, function() return {[900001] = 1} end)   -- the same boar in Westfall: 1 per kill
    local e = TL.Build({view = 'top'}).items[1]
    assert(e.best.npc == 113 and e.best.kills == 40 and close(e.best.perKill, 25 / 40), 'all zones: the boar over both zones')
    e = TL.Build({view = 'top', zone = 1430}).items[1]
    assert(e.best.npc == 113 and e.best.kills == 20 and close(e.best.perKill, 1), 'Westfall only')
    e = TL.Build({view = 'top', zone = 1429}).items[1]
    assert(e.best.npc == 113 and e.best.kills == 20 and close(e.best.perKill, .25) and #e.sources == 1, 'Elwynn only: the wolf is not there')
    assert(TL.PlaceText(113, 1429) == 'Fargodeep Mine, Elwynn Forest' and TL.PlaceText(113):find('(+1)', 1, true))
    e = TL.Build({view = 'top', minKills = 40}).items[1]
    assert(e.best.npc == 113 and #e.sources == 1, 'the wolf has 20 kills: out at 40')
    assert(#TL.Build({view = 'top', search = 'silk'}).items == 1 and #TL.Build({view = 'top', search = 'wool'}).items == 0)
end)

test('old data makes no numbers: K counts and farm drop data are not in the log; it starts empty', function()
    local TL = ns.TopLoot
    NgcFarmCharDB = {kills = {v = 1, since = 1, npc = {[113] = 500}, recent = {}}}
    NgcFarmDB.customFarms = {{id = 1, name = 'Old', zone = 'Elwynn Forest', seconds = 3600, killCount = 300, schema = 7,
        npcs = {{id = 113, name = 'Stonetusk Boar', count = 300}}, items = {[900001] = 90},
        drop = {v = 1, kills = {[113] = 300}, loot = {obs = {[113] = 300}, empty = {}, hits = {[113] = {[900001] = {80, 90}}}}, skin = {obs = {}, hits = {}}, loose = {}, group = 0, hidden = 0}}}
    price(900001, 1000)
    ns.LootLog.events.scripts.OnEvent(ns.LootLog.events, 'ADDON_LOADED', 'NgcFarm')
    local r = TL.Build({view = 'top'})
    assert(#r.items == 0 and #r.under == 0, 'nothing from history that had no per-corpse loot record')
    assert(ns.LootLog.Since() == 1795284500 and next(NgcFarmDB.lootLog.npc) == nil, 'the log starts empty at install')
end)

test('the page: Top loot in the sidebar, rows, change colours, value tooltip, empty state', function()
    local panel, page = loadUI()
    assert(panel.tabs.toploot and panel.tabs.toploot.text:find('Top loot', 1, true) and panel.header:GetText() == 'Top loot' and page:IsShown())
    assert(panel.tabs.history.point[3] < panel.tabs.toploot.point[3] and panel.tabs.toploot.point[3] < panel.tabs.farming.point[3], 'Top loot right under Farms')
    assert(page.empty:IsShown() and page.empty:GetText():find('needs 20 looted kills', 1, true) and page.empty:GetText():find('not used', 1, true))
    corpses(113, 12, function() return {} end)
    ns.TopLootUI.Refresh()
    assert(page.empty:GetText():find('Stonetusk Boar 12/20', 1, true), page.empty:GetText())
    price(900001, 1000); price(900002, 30000)
    corpses(113, 8, function() return {[900001] = 2} end)
    corpses(118, 20, function(i) if i <= 2 then return {[900002] = 1} end end)
    ns.TopLootUI.Refresh()
    local r1, r2 = page.rows[1], page.rows[2]
    assert(r1:IsShown() and r2:IsShown() and not page.empty:IsShown())
    assert(r1.data.id == 900002 and r1.rank:GetText() == '1' and r1.name:GetText() == 'Wool Cloth' and r1.source:GetText() == 'Prowler', r1.source:GetText())
    assert(r2.data.id == 900001 and r2.value:GetText() == ns.Coins(80000) and r2.price:GetText() == ns.Coins(1000))
    assert(r1.change:GetText():find('—', 1, true) and page.priceLine:GetText():find('Blackthornes TS', 1, true) and page.priceLine:GetText():find('not guaranteed', 1, true))
    GameTooltip.lines = nil; r2.valueHover.scripts.OnEnter(r2.valueHover)
    assert(GameTooltip.text == 'Value / 100 kills' and GameTooltip.lines[1] == '80 items / 100 kills × current AH price. Estimated item value.', GameTooltip.lines[1])
    -- No gold/h anywhere on the page.
    for _, fs in ipairs({page.priceLine, page.scopeLine, page.footer}) do assert(not fs:GetText():find('/h', 1, true)) end
end)

test('the page: icon, star and row have their own clicks; an open row pushes the next ones down', function()
    local panel, page = loadUI()
    price(900001, 1000); price(900002, 2000)
    corpses(113, 20, function() return {[900001] = 1, [900002] = 1} end)
    corpses(114, 20, function(i) if i % 2 == 0 then return {[900002] = 1} end end)
    ns.TopLootUI.Refresh()
    local r1, r2 = page.rows[1], page.rows[2]
    assert(r1.data.id == 900002 and r2.point[3] == -ns.TopLootUI.ROW_H)
    -- The icon: the item tooltip, its click opens the Wowhead Forever link and nothing else.
    GameTooltip.lines = nil; r1.icon.scripts.OnEnter(r1.icon)
    assert(GameTooltip.text == 'item:900002' and GameTooltip.lines[1] == ns.Media.TIP)
    r1.icon.scripts.OnClick(r1.icon, 'LeftButton')
    assert(ns.Media.popup.box:GetText() == 'https://www.wowhead.com/forever/item=900002' and not page.expanded[900002])
    -- The star: Favorites, the row stays closed.
    r1.star.scripts.OnClick(r1.star)
    assert(ns.TopLoot.IsFavorite(900002) and not page.expanded[900002] and r1.star.tex.color[1] == 1)
    -- The row: opens its sources under it; the next row moves down by them.
    r1.scripts.OnClick(r1)
    assert(page.expanded[900002])
    local s1, s2 = page.srcRows[1], page.srcRows[2]
    assert(s1:IsShown() and s2:IsShown() and s1.data.npc == 113 and s2.data.npc == 114 and s1.kills:GetText() == '20' and s2.per:GetText() == '0.50')
    assert(page.notes[1]:IsShown() and page.notes[1].cols[1]:IsShown())
    local pushed = ns.TopLootUI.ROW_H + ns.TopLootUI.NOTE_H + 2 * (ns.TopLootUI.SRC_H + 2) + 6
    assert(r2.point[3] == -pushed and s1.point[3] < r1.point[3] and s2.point[3] > r2.point[3], 'no overlap')
    -- The portrait opens the NPC link; a hover cell click opens / closes the row too.
    s2.portrait.scripts.OnClick(s2.portrait, 'LeftButton')
    assert(ns.Media.popup.box:GetText() == 'https://www.wowhead.com/forever/npc=114')
    r1.valueHover.scripts.OnMouseUp(r1.valueHover, 'LeftButton')
    assert(not page.expanded[900002] and not page.srcRows[1]:IsShown() and r2.point[3] == -ns.TopLootUI.ROW_H)
    -- Favorites view: the pinned item, the same rows.
    ns.TopLootUI.Set('view', 'favorites')
    assert(page.rows[1]:IsShown() and page.rows[1].data.id == 900002 and not page.rows[2]:IsShown() and page.rows[1].rank:GetText() == '')
end)

test('the page: Open farm opens a farm, several farms give a choice, none: no button; filters redraw', function()
    local panel, page = loadUI()
    price(900001, 1000)
    corpses(113, 20, function() return {[900001] = 1} end)
    corpses(114, 20, function() return {[900001] = 1} end)
    local R = ns.Recorder
    local function farm(name, npc)
        return R.Commit({name = name, zone = 'Elwynn Forest', map = 0, seconds = 600, started = 1, killCount = 5,
            kills = {{id = npc, name = 'x'}}, npcs = {{id = npc, name = 'x', count = 5}}, items = {}, spawns = {}, seen = {}, sightingCount = 0, walked = 0})
    end
    local a, b = farm('Boars A', 113), farm('Boars B', 113)
    ns.TopLootUI.Refresh()
    page.rows[1].scripts.OnClick(page.rows[1])
    local boar, wolf
    for _, s in ipairs(page.srcRows) do if s:IsShown() then if s.data.npc == 113 then boar = s else wolf = s end end end
    assert(boar.farm:IsShown() and boar.farm:GetText() == 'Open farm (2)' and not wolf.farm:IsShown())
    boar.farm.scripts.OnClick(boar.farm)
    assert(page.farmMenu:IsShown() and page.farmMenu.buttons[1]:GetText() == 'Boars A' and page.farmMenu.buttons[2]:GetText() == 'Boars B')
    page.farmMenu.buttons[2].scripts.OnClick(page.farmMenu.buttons[2])
    assert(panel.tab == 'farming' and panel.mode == 'detail' and panel.selected == 'c' .. b.id and not page:IsShown(), 'the farm chosen is open')
    assert(#NgcFarmDB.customFarms == 2, 'no farm made')
    -- Filters: threshold up and down (never under 20), zone menu, search.
    ns.UI:SelectTab('toploot')
    ns.TopLootUI.Set('minKills', 5)
    assert(NgcFarmDB.topLoot.minKills == 20 and page.kills:GetText() == '20' and page.minus.enabledState == false)
    page.plus.scripts.OnClick(page.plus)
    assert(NgcFarmDB.topLoot.minKills == 25 and not page.rows[1]:IsShown() and page.empty:IsShown())
    page.minus.scripts.OnClick(page.minus)
    assert(NgcFarmDB.topLoot.minKills == 20 and page.rows[1]:IsShown())
    page.zoneButton.scripts.OnClick(page.zoneButton)
    assert(page.zoneMenu:IsShown() and page.zoneMenu.buttons[1]:GetText() == 'All zones' and page.zoneMenu.buttons[2]:GetText() == 'Current zone (Elwynn Forest)'
        and page.zoneMenu.buttons[3]:GetText() == 'Elwynn Forest')
    page.zoneMenu.buttons[2].scripts.OnClick(page.zoneMenu.buttons[2])
    assert(NgcFarmDB.topLoot.zone == 'current' and page.zoneButton:GetText() == 'Zone: Elwynn Forest' and page.scopeLine:GetText():find('Elwynn Forest only', 1, true))
    playerMap = 1430
    ns.TopLootUI.Refresh()
    assert(not page.rows[1]:IsShown() and page.empty:GetText():find('in this zone', 1, true), 'nothing looted in Westfall')
    playerMap = nil
    function GetRealZoneText() return nil end
    ns.TopLootUI.Refresh()
    assert(page.scopeLine:GetText():find('current zone unknown', 1, true) and page.rows[1]:IsShown(), page.scopeLine:GetText() .. ' / ' .. tostring(page.empty:GetText()))
    page.search:SetText('zzz'); page.search.scripts.OnTextChanged(page.search, true)
    assert(page.empty:GetText() == 'No item matches "zzz".')
end)

test('recalculated only when something changed: the pairs are cached by the log revision and the filters', function()
    local TL, L = ns.TopLoot, ns.LootLog
    price(900001, 1000)
    corpses(113, 20, function() return {[900001] = 1} end)
    local calls, sample = 0, L.Sample
    L.Sample = function(...) calls = calls + 1; return sample(...) end
    TL.Build({view = 'top'}); local first = calls
    for _ = 1, 5 do TL.Build({view = 'top'}); TL.Build({view = 'favorites'}) end
    assert(first == 1 and calls == 1, 'no rebuild of the pairs without a change')
    price(900001, 2000); TL.Build({view = 'top'})
    assert(calls == 1, 'a price change does not rebuild the pairs (prices are applied on top)')
    TL.Build({view = 'top', zone = 1429}); assert(calls == 2)
    corpses(113, 1, function() return {} end); TL.Build({view = 'top'}); assert(calls == 3)
    L.Sample = sample
end)

local failed = 0
for _, name in ipairs(order) do
    fresh()
    local ok, err = pcall(tests[name])
    if ok then print('ok   ' .. name) else failed = failed + 1; print('FAIL ' .. name .. '\n     ' .. tostring(err)) end
end
print(string.format('%d tests, %d failed', #order, failed))
TEST_FAILURES = failed
if failed > 0 and os.exit and not NO_EXIT then os.exit(1) end
