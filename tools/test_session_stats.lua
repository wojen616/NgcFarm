-- Session window statistics rows: Kills, Items, Coins, Loot by item quality, Gold / h, Total (NgcFarm 2.24).
-- Run with any Lua 5.1-compatible interpreter or via test_session_stats.py. Mocked WoW APIs only:
-- nothing here was run in the game client.
ROOT = ROOT or (arg and arg[0] and arg[0]:match('^(.*)[/\\]tools[/\\][^/\\]+$')) or '.'
local loadchunk = loadstring or load

local function read(name)   -- an addon file by name, from Core/, Data/ or UI/
    for _, dir in ipairs({'Core/', 'Data/', 'UI/'}) do
        local f = io.open(ROOT .. '/' .. dir .. name, 'rb')
        if f then local text = f:read('*a'); f:close(); return text end
    end
    error('addon file not found: ' .. name)
end

local function fresh(db, charDB)
    ns = {}; clock = 1000; messages = {}; SlashCmdList = {}; frames = {}; plates = {}; guids = {}; units = {}
    player = {level = 10, xp = 100, max = 1000, rested = 0}
    NgcFarmDB = db
    px, py, mapID, zoneName, grouped, timers, lootable = -9000, 100, 1429, 'Elwynn Forest', false, {}, {}
    function UnitPosition() return px, py, 0, 0 end
    function GetRealZoneText() return zoneName end
    subZone = 'Goldshire'
    function GetSubZoneText() return subZone end
    C_Map = {GetBestMapForUnit = function() return mapID end}
    function IsInGroup() return grouped end
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    function CanLootUnit(guid) return lootable[guid] end
    function UnitIsTapDenied() return false end
    function UnitThreatSituation() return nil end
    function UnitIsUnit() return false end
    function time() return 1795284500 end
    function GetTime() return clock end
    function GetRealmName() return 'CAMWOW EU5 Realm 6 PvP' end
    function UnitFactionGroup() return 'Horde' end
    function GetItemInfo() return 'Item', nil, 1 end
    function GetMaxPlayerLevel() return 60 end
    function UnitXP() return player.xp end
    function UnitXPMax() return player.max end
    function GetXPExhaustion() return player.rested > 0 and player.rested or nil end
    function UnitLevel(u) if u == 'player' then return player.level end return units[u] and units[u].level end
    function UnitName(u) return units[u] and units[u].name end
    function UnitExists(u) return units[u] ~= nil end
    function UnitIsPlayer(u) return units[u] and units[u].player or false end
    function UnitCanAttack(_, u) return units[u] and not units[u].friendly end
    function UnitIsDead(u) return units[u] and units[u].dead or false end
    function UnitClassification(u) return units[u] and units[u].class or 'normal' end
    function UnitGUID(u) return guids[u] end
    COMBATLOG_XPGAIN_FIRSTPERSON = '%s dies, you gain %d experience.'
    COMBATLOG_XPGAIN_EXHAUSTION1 = '%s dies, you gain %d experience. (%s exp %s bonus)'
    COMBATLOG_XPGAIN_EXHAUSTION4 = '%s dies, you gain %d experience. (%s exp %s penalty)'
    LOOT_ITEM_SELF = 'You receive loot: %s.'
    LOOT_ITEM_SELF_MULTIPLE = 'You receive loot: %sx%d.'
    local F = {}; F.__index = F
    function F:SetScript(k, v) self.scripts[k] = v end
    function F:HookScript(k, v) self.hooks[k] = v end
    function F:RegisterEvent(k) self.events[k] = true end
    function F:GetParent() return self.parent end
    function F:SetParent(p) self.parent = p end
    function F:SetSize(w, h) self.width, self.height = w, h end
    function F:SetWidth(w) self.width = w end
    function F:GetWidth() return self.width or 150 end
    function F:GetStringWidth() return #(self.text or '') * 7 end
    function F:GetJustifyH() return 'CENTER' end
    function F:GetFrameLevel() return 5 end
    function F:GetFont() return 'Fonts/Test.ttf', 12, 'OUTLINE' end
    function F:SetText(v) self.text = v end
    function F:GetText() return self.text end
    function F:SetPoint(...) self.point = {...} end
    function F:GetPoint() return unpack(self.point or {}) end
    function F:Show() local was = self.shown; self.shown = true; if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
    function F:Hide() self.shown = false end
    function F:IsShown() return self.shown end
    function F:IsForbidden() return false end
    function F:SetEnabled(v) self.enabled = v end
    function F:AddLine(t) self.lines = self.lines or {}; self.lines[#self.lines + 1] = t end
    local noop = function() end
    for _, k in ipairs({'SetFont', 'SetTextColor', 'SetFrameLevel', 'ClearAllPoints', 'SetJustifyH', 'SetFrameStrata',
        'SetClampedToScreen', 'SetMovable', 'EnableMouse', 'RegisterForDrag', 'SetBackdrop', 'SetBackdropColor',
        'SetBackdropBorderColor', 'SetOwner', 'StartMoving', 'StopMovingOrSizing', 'SetNormalTexture', 'SetPushedTexture',
        'SetHighlightTexture', 'RegisterForClicks'}) do F[k] = noop end
    function F:SetScale(v) self.scale = v end
    function F:GetScale() return self.scale or 1 end
    function F:GetHeight() return self.height or 100 end
    function F:GetLeft() return self.left end
    function F:GetTop() return self.top end
    function CreateFrame(kind, name, parent)
        local f = setmetatable({kind = kind, parent = parent, shown = true, scripts = {}, events = {}, hooks = {}}, F)
        frames[#frames + 1] = f
        if name then _G[name] = f end
        return f
    end
    function F:CreateFontString() return CreateFrame('FontString', nil, self) end
    UIParent = CreateFrame('Frame'); GameTooltip = CreateFrame('GameTooltip')
    function GameTooltip:GetUnit() return 'Creature', self.unit end
    GameTooltipTextLeft1 = GameTooltip:CreateFontString()
    DEFAULT_CHAT_FRAME = {AddMessage = function(_, m) messages[#messages + 1] = m end}
    C_NamePlate = {GetNamePlateForUnit = function(u) return plates[u] end, GetNamePlates = function() return {} end}
    NgcFarmCharDB = charDB
    for _, name in ipairs({'ImportedPrices.lua', 'Prices.lua', 'NpcNames.lua',
        'Leveling.lua', 'History.lua', 'Recorder.lua', 'Tracker.lua', 'Kills.lua', 'Passive.lua', 'Migrate.lua', 'Core.lua', 'Watch.lua',
        'MobMarkers.lua', 'SessionHUD.lua', 'SampleToast.lua', 'MapOverlay.lua'}) do
        local before = #frames
        assert(loadchunk(read(name), '@' .. name))('NgcFarm', ns)
        if name == 'Leveling.lua' then levelEvents = frames[#frames] end
        if name == 'Core.lua' then coreFrame = frames[before + 1] end
    end
    for _, fr in ipairs(frames) do
        if fr.events.ADDON_LOADED and fr.scripts.OnEvent then fr.scripts.OnEvent(fr, 'ADDON_LOADED', 'NgcFarm') end
    end
    toasts = {}
    local show = ns.SampleToast.Show
    ns.SampleToast.Show = function(self, grade, ...) toasts[#toasts + 1] = grade.key; return pcall(show, self, grade, ...) end
end
local tests, order = {}, {}
local function test(name, fn) tests[name] = fn; order[#order + 1] = name end
local function find(text, part) return type(text) == 'string' and text:find(part, 1, true) ~= nil end
local function guid(npc, serial) return string.format('Creature-0-1-2-3-%d-%08X', npc, serial) end
local function events(name, ...)
    for _, fr in ipairs(frames) do
        if fr.events[name] and fr.scripts.OnEvent then fr.scripts.OnEvent(fr, name, ...) end
    end
end
local function login() events('PLAYER_LOGIN'); events('PLAYER_ENTERING_WORLD') end
local function xp(value)
    player.xp = value
    coreFrame.scripts.OnEvent(coreFrame, 'PLAYER_XP_UPDATE', 'player')
end

-- A loot window through every addon frame (Recorder, Tracker, Kills, Watch), then the chat lines
-- of what you receive. slots: {{item = id, n = pieces, from = {guid}} or {coins = copper, from = {guid}}}.
local function window(slots)
    function GetNumLootItems() return #slots end
    function GetLootSlotLink(i) return slots[i].item and ('|cffffffff|Hitem:' .. slots[i].item .. '::::::::60:::::|h[x]|h|r') or nil end
    function GetLootSlotType(i) return slots[i].coins and 2 or 1 end
    function GetLootSlotInfo(i) return nil, slots[i].coins and (slots[i].coins .. ' Copper') or 'x', slots[i].n end
    function GetLootSourceInfo(i)
        local out = {}
        for _, g in ipairs(slots[i].from or {}) do out[#out + 1] = g; out[#out + 1] = slots[i].coins or slots[i].n or 1 end
        return unpack(out)
    end
    events('LOOT_OPENED')
    for _, s in ipairs(slots) do
        if s.item then coreFrame.scripts.OnEvent(coreFrame, 'CHAT_MSG_LOOT', 'You receive loot: |cffffffff|Hitem:' .. s.item .. '::::::::60:::::|h[x]|h|rx' .. (s.n or 1) .. '.')
        elseif s.coins then coreFrame.scripts.OnEvent(coreFrame, 'CHAT_MSG_MONEY', 'You loot ' .. s.coins .. ' Copper') end
    end
    events('LOOT_CLOSED')
end

local serial = 0
-- A mob of yours dies on its nameplate (fought: on your threat table). Returns its GUID.
local function die(npc, name)
    serial = serial + 1
    local g = guid(npc, serial)
    local unit = 'nameplate' .. (serial % 20 + 1)
    guids[unit] = g; units[unit] = {name = name or 'Mob', level = 5}
    events('NAME_PLATE_UNIT_ADDED', unit)
    function UnitThreatSituation(_, u) return u == unit and 1 or nil end
    ns.Tracker.Engage(unit)
    units[unit].dead = true
    events('NAME_PLATE_UNIT_REMOVED', unit)
    units[unit] = nil
    return g
end
-- Kill and loot: items = {{id, pieces}}; nothing: 12 copper.
local function kill(npc, items, name)
    local g = die(npc, name)
    local slots = {}
    for _, it in ipairs(items or {}) do slots[#slots + 1] = {item = it[1], n = it[2] or 1, from = {g}} end
    if #slots == 0 then slots[1] = {coins = 12, from = {g}} end
    window(slots)
    return g
end

-- A saved custom farm of Stonetusk Boars (113): kills, time, raw drop counts (769: 20 of 100 corpses).
local function savedFarm(kills, seconds, extra)
    kills, seconds = kills or 100, seconds or 3600
    local farm = {id = 1, name = 'Boars', zone = 'Elwynn Forest', map = 0, uiMap = 1429, started = 1795280000, created = 1795280000,
        killCount = kills, kills = {{id = 113, name = 'Stonetusk Boar', x = -9000, y = 100}},
        npcs = {{id = 113, name = 'Stonetusk Boar', count = kills}}, seen = {}, spawns = {{id = 113, name = 'Stonetusk Boar', x = -9000, y = 100, kills = kills}},
        seconds = seconds, items = {[769] = 20}, coins = 1000, xp = 0, walked = 100, sightingCount = 0,
        drop = {v = 1, since = 1795280000, kills = {[113] = kills}, loot = {obs = {[113] = kills}, empty = {}, hits = {[113] = {[769] = {20, 20}}}},
            skin = {obs = {}, hits = {}}, loose = {}, group = 0, hidden = 0},
        mergedSessions = {'S1795280000-1'}, schema = 3}
    for k, v in pairs(extra or {}) do farm[k] = v end
    NgcFarmDB.customFarms = {farm}; NgcFarmDB.customSchema = 3; NgcFarmDB.customNextID = 2
    return farm
end
local function farmKey(farm) return {key = 'c' .. farm.id, name = farm.name, npcs = {113}} end
local function hud() ns.SessionHUD:SetVisible(true); local f = ns.SessionHUD.frame; ns.SessionHUD:Refresh(); return f end

-- /reload: logout, everything loaded again with the saved variables, login.
local function reload()
    events('PLAYER_LOGOUT')
    fresh(NgcFarmDB, NgcFarmCharDB)
    login()
end


-- Mocks this file needs on top of the shared ones: alpha, mouse, the cursor over a frame, moving,
-- mouse buttons and combat.
local baseFresh = fresh
fresh = function(...)
    combat, buttonDown, hover, cursorX, cursorY = false, false, nil, 0, 0
    function InCombatLockdown() return combat end
    function IsMouseButtonDown() return buttonDown end
    function GetCursorPosition() return cursorX, cursorY end
    baseFresh(...)
    local F = getmetatable(UIParent)
    function F:SetAlpha(a) self.alpha = a end
    function F:GetAlpha() return self.alpha or 1 end
    function F:EnableMouse(on) self.mouse = on end
    function F:IsMouseOver() return hover == self end
    function F:StartMoving() self.dragging = true end
    function F:StopMovingOrSizing() self.dragging = false; self.stopped = (self.stopped or 0) + 1 end
    UIParent.GetEffectiveScale = function() return 1 end
end

local HUD

-- Textures for the session window (its line above Gold / h, the accent, the rule).
local statsFresh = fresh
fresh = function(...)
    statsFresh(...)
    local F = getmetatable(UIParent)
    function F:CreateTexture() return CreateFrame('Texture', nil, self) end
    F.SetColorTexture, F.SetAllPoints, F.SetTexture, F.SetVertexColor = function() end, function() end, function() end, function() end
end
local function plain(text) return (tostring(text or ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('|T.-|t', '')) end
local function y(line) return -line.point[3] end
local function tipOf(owner)
    GameTooltip.text, GameTooltip.lines = nil, nil
    owner.scripts.OnEnter(owner)
    return GameTooltip.text, GameTooltip.lines or {}
end

-- ---------------------------------------------------------------- 2.24 statistics rows
-- Items of our own (ids no price file knows): {quality, vendor price, AH market price}.
local REALM = 'CAMWOW EU5 Realm 6 PvP-Horde'
local SPEC = {
    [900000] = {0, 25, nil},            -- Poor: vendor only
    [900001] = {1, 10, 100},            -- Common
    [900002] = {2, 500, 10000},         -- Uncommon
    [900003] = {3, 1000, 50000},        -- Rare
    [900004] = {4, 2000, 200000},       -- Epic
    [900005] = {5, 5000, 1000000},      -- Legendary
    [900007] = {7, nil, 1000},          -- Heirloom: another quality
    [900009] = {2, nil, nil},           -- Uncommon without any price
    [900010] = {3, nil, 40000},         -- Rare, its item data arrives late
}
local loaded
local function useItems()
    loaded = {}
    BlackthornesTSDB = {prices = {[REALM] = {}}, vendorPaid = {}}
    for id, s in pairs(SPEC) do
        if s[3] then BlackthornesTSDB.prices[REALM][id] = {market = s[3], seen = time()} end
    end
    function GetItemInfo(item)
        local id = tonumber(item) or tonumber(tostring(item):match('item:(%d+)'))
        local s = SPEC[id]
        if not s then return 'Item', nil, 1 end
        if loaded[id] == false then return nil end
        return 'Item' .. id, nil, s[1], nil, nil, nil, nil, nil, nil, nil, s[2]
    end
    ns.Prices.InvalidateQuotes(); ns.Session.Invalidate()
end
local function loot(id, n)
    coreFrame.scripts.OnEvent(coreFrame, 'CHAT_MSG_LOOT', 'You receive loot: |cffffffff|Hitem:' .. id .. '::::::::60:::::|h[x]|h|r'
        .. ((n or 1) > 1 and ('x' .. n) or '') .. '.')
end
local function coins(copper) coreFrame.scripts.OnEvent(coreFrame, 'CHAT_MSG_MONEY', 'You loot ' .. copper .. ' Copper') end
local function net(market, n) return math.floor(market * n * .95) end
local function stats()
    HUD = ns.SessionHUD
    login()
    useItems()
    local f = hud()
    f.scripts.OnUpdate(f, 0)
    return f, f.statRows
end
local function refresh(f) ns.Session.Invalidate(); f.scripts.OnUpdate(f, 1.01) end
local function shownKeys(f)
    local list = {}
    for key, row in pairs(f.statRows) do if row.name:IsShown() then list[#list + 1] = {key, y(row.name)} end end
    table.sort(list, function(a, b) return a[2] < b[2] end)
    local keys = {}
    for i, e in ipairs(list) do keys[i] = e[1] end
    return table.concat(keys, ',')
end
local function qualitySums(r)
    local count, value = 0, 0
    for _, e in pairs(r.qualities) do count = count + e.count; value = value + e.value end
    return count, value
end

test('statistics: rows in order, three aligned columns, every basic quality at zero from the start', function()
    local f, rows = stats()
    assert(shownKeys(f) == 'kills,items,coins,loot,q0,q1,q2,q3,q4,q5,perHour,total', shownKeys(f))
    assert(rows.skins == nil and rows.cloth == nil, '3.0: no Skins / Cloth rows')
    for q = 0, 5 do
        local row = rows['q' .. q]
        assert(row.count:GetText() == '|cff6f6f740|r' and plain(row.value:GetText()) == '0' and row.mark:GetText() == '', 'q' .. q .. ' at zero')
    end
    -- Names on the left, quality names indented; pieces and values right-aligned columns of fixed width.
    assert(rows.loot.name.point[1] == 'TOPLEFT' and rows.loot.name.point[2] == 10 and rows.q2.name.point[2] == 10 + HUD.STAT_INDENT)
    local g = f.statGeom
    for _, key in ipairs({'q0', 'q3', 'q5'}) do
        local row = rows[key]
        assert(row.count.point[1] == 'TOPRIGHT' and row.value.point[1] == 'TOPRIGHT' and row.mark.point[1] == 'TOPRIGHT')
        assert(row.value.point[2] == -(10 + g.mark) and row.count.point[2] == -(10 + g.mark + g.value + HUD.STAT_GAP))
        assert(row.count.width == g.count and row.value.width == g.value and row.count:IsShown())
    end
    assert(not rows.loot.count:IsShown() and rows.loot.value.point[2] == rows.q0.value.point[2], 'same right edge, no pieces column')
    -- Colours: the game's quality colours on the names.
    assert(rows.q0.name:GetText() == '|cff9d9d9dPoor|r' and rows.q1.name:GetText() == '|cffffffffCommon|r'
        and rows.q2.name:GetText() == '|cff1eff00Uncommon|r' and rows.q3.name:GetText() == '|cff0070ddRare|r'
        and rows.q4.name:GetText() == '|cffa335eeEpic|r' and rows.q5.name:GetText() == '|cffff8000Legendary|r')
    -- A thin line above Gold / h; Total a size larger.
    assert(f.statRule:IsShown() and y(f.statRule) > y(rows.q5.name) and y(f.statRule) < y(rows.perHour.name))
    assert(f.sizes.statTotal > f.sizes.stat and rows.total.name:GetText() == 'Total' and rows.perHour.name:GetText() == 'Gold / h')
    -- XP/h stays a line of its own below the statistics.
    assert(f.xp:IsShown() and y(f.xp) > y(rows.total.name))
    -- No old lines: the big gold/h figure, the total line and the Loot / Skins / Cloth line are gone.
    assert(f.value == nil and f.total == nil and f.split == nil and f.title == nil)
end)

test('statistics: qualities, stacks, coins, loot and total agree with the session report', function()
    local f, rows = stats()
    local r0 = ns.Session.GetReport()
    kill(113); kill(113)                              -- two kills, 12 copper each
    loot(900000, 3); loot(900001, 4); loot(900002); loot(900003); loot(900004); loot(900005); coins(1234)
    clock = clock + 600; refresh(f)
    local r = ns.Session.GetReport()
    assert(r.itemCount == 11, 'pieces, stacks counted: ' .. r.itemCount)
    assert(r.coins == r0.coins + 1234 + 24, 'coins looted this session: ' .. r.coins)
    local want = {[0] = {3, 75}, [1] = {4, net(100, 4)}, [2] = {1, net(10000, 1)}, [3] = {1, net(50000, 1)}, [4] = {1, net(200000, 1)}, [5] = {1, net(1000000, 1)}}
    for q, w in pairs(want) do
        local e = r.qualities[q]
        assert(e and e.count == w[1] and e.value == w[2] and e.unknown == 0, 'quality ' .. q)
        assert(rows['q' .. q].count:GetText() == tostring(w[1]) and rows['q' .. q].value:GetText() == ns.Money(w[2]), 'row q' .. q)
    end
    local n, v = qualitySums(r)
    assert(n == r.itemCount and v == r.itemValue, 'qualities add up to Items and Loot')
    assert(r.total == r.coins + r.itemValue and r.itemValue == r.items, 'Total = Coins + Loot')
    assert(rows.kills.value:GetText() == tostring(r.kills) and r.kills == r0.kills + 2)
    assert(rows.items.value:GetText() == '11' and rows.coins.value:GetText() == ns.Money(r.coins))
    assert(rows.loot.value:GetText() == ns.Money(r.itemValue) and rows.total.value:GetText() == ns.Money(r.total))
    assert(rows.perHour.value:GetText() == ns.Money(r.perHour) and rows.loot.mark:GetText() == '' and rows.total.mark:GetText() == '')
    -- Tooltips: short, one line each when nothing is missing.
    local t, lines = tipOf(rows.items.hit); assert(t == 'Items' and lines[1] == 'Total items looted, including stack quantities.' and #lines == 1)
    t, lines = tipOf(rows.coins.hit); assert(t == 'Coins' and lines[1] == 'Gold collected during this session.' and #lines == 1)
    t, lines = tipOf(rows.loot.hit); assert(t == 'Loot' and lines[1] == 'Estimated value of every looted item, Skinning included.' and #lines == 1)
    t, lines = tipOf(rows.total.hit); assert(t == 'Total' and lines[1] == 'Coins + estimated loot value.' and #lines == 1)
    t, lines = tipOf(rows.q1.hit); assert(t == '|cffffffffCommon|r' and lines[1] == '4 items • ' .. ns.Money(net(100, 4)) and #lines == 1, tostring(lines[1]))
    t, lines = tipOf(rows.q2.hit); assert(lines[1] == '1 item • ' .. ns.Money(net(10000, 1)))
    assert(rows.q2.hit.scripts.OnDragStart, 'a row drags the window like the rest')
    -- The collapsed hover card uses the same meanings: Loot is every looted item.
    HUD:SetCollapsed(true); HUD:Refresh()
    IsShiftKeyDown = function() return true end             -- 3.10: the breakdown under Shift
    GameTooltip.lines = nil; f.barHit.scripts.OnEnter(f.barHit)
    IsShiftKeyDown = nil
    local card = table.concat(GameTooltip.lines, '\n')
    assert(card:find('Loot: ' .. ns.Money(r.itemValue), 1, true) and card:find('Total: ' .. ns.Money(r.total), 1, true), card)
    f.barHit.scripts.OnLeave(f.barHit); HUD:SetCollapsed(false)
end)

test('statistics: late item data keeps its pieces, joins its quality once, a missing price is never zero', function()
    local f, rows = stats()
    loot(900002, 2)
    loaded[900010] = false                        -- the client has no data for it yet
    loot(900010, 2)
    refresh(f)
    local r = ns.Session.GetReport()
    assert(r.itemCount == 4 and r.pending == 2 and r.unknown == 2, 'counted, waiting: ' .. r.pending)
    local n, v = qualitySums(r)
    assert(n == 2 and v == r.itemValue and r.qualities[3] == nil, 'not put under any quality yet')
    assert(rows.items.value:GetText() == '4' and rows.loot.mark:GetText() == HUD.STAT_MARK and rows.total.mark:GetText() == HUD.STAT_MARK)
    assert(rows.q3.count:GetText() == '|cff6f6f740|r', 'not guessed into Rare')
    local _, lines = tipOf(rows.loot.hit)
    assert(#lines == 2 and lines[2] == '* 2 items still loading item data.', tostring(lines[2]))
    -- The data arrives: classified once, nothing lost or added twice.
    loaded[900010] = nil
    coreFrame.scripts.OnEvent(coreFrame, 'GET_ITEM_INFO_RECEIVED', 900010)
    f.scripts.OnUpdate(f, 1.01)
    r = ns.Session.GetReport()
    assert(r.itemCount == 4 and r.pending == 0 and r.qualities[3].count == 2 and r.qualities[3].value == net(40000, 2))
    n, v = qualitySums(r)
    assert(n == 4 and v == r.itemValue and r.total == r.coins + r.itemValue)
    assert(rows.q3.count:GetText() == '2' and rows.loot.mark:GetText() == '')
    -- A known quality without any price: counted, marked, its value left out (not taken as 0 worth).
    loot(900009)
    refresh(f)
    r = ns.Session.GetReport()
    assert(r.qualities[2].count == 3 and r.qualities[2].unknown == 1 and r.qualities[2].value == net(10000, 2) and r.unknown == 1)
    assert(rows.q2.count:GetText() == '3' and rows.q2.mark:GetText() == HUD.STAT_MARK and rows.loot.mark:GetText() == HUD.STAT_MARK)
    assert(rows.q3.mark:GetText() == '', 'only the quality with the missing price')
    local t
    t, lines = tipOf(rows.q2.hit)
    assert(lines[1] == '3 items • ' .. ns.Money(net(10000, 2)) and lines[2] == '* 1 without a price adds nothing.', tostring(lines[2]))
    _, lines = tipOf(rows.loot.hit)
    assert(lines[2] == '* 1 item without a price adds nothing.' and #lines == 2, tostring(lines[2]))
    n, v = qualitySums(r)
    assert(n == r.itemCount and v == r.itemValue)
end)

test('statistics 3.0: one Loot - skinned items and cloth count once in Items, Loot, qualities, Total and gold/h; history too', function()
    local f, rows = stats()
    local S = ns.Session
    S.Start(true); refresh(f)
    -- A Skinning window right before the chat line: still one item of Loot, never a second count.
    ns.Tracker._SkinCast()
    loot(900001, 4); loot(900002); loot(900003); coins(100)
    refresh(f)
    local r = S.GetReport()
    assert(r.skinValue == nil and r.clothValue == nil and r.showSkins == nil, 'no separate Skins / Cloth numbers')
    assert(r.itemCount == 6 and r.itemValue == net(100, 4) + net(10000, 1) + net(50000, 1), 'every item once in Loot')
    assert(r.lootValue == r.itemValue and r.total == r.coins + r.itemValue, 'Total = Coins + Loot')
    local gph = S.GoldPerHour(r)                                -- 3.6.1: one GP/H calculation, nothing in the first minute
    assert(r.perHour == (gph or 0) and r.perHourReady == (gph ~= nil) and (gph == nil) == (r.elapsed < 60), 'gold/h from the recorded total and the session time')
    local n, v = qualitySums(r)
    assert(n == 6 and v == r.itemValue, 'the quality rows hold them once')
    assert(rows.loot.value:GetText() == ns.Money(r.itemValue) and rows.skins == nil and rows.cloth == nil)
    for _, key in ipairs({'kills', 'items', 'coins', 'loot', 'perHour', 'total'}) do assert(rows[key].name:IsShown(), key) end
    -- The hover card and the chat report say the same: no Skins / Cloth lines.
    HUD:SetCollapsed(true); HUD:Refresh()
    IsShiftKeyDown = function() return true end             -- 3.10: the breakdown under Shift
    GameTooltip.lines = nil; f.barHit.scripts.OnEnter(f.barHit)
    IsShiftKeyDown = nil
    local card = table.concat(GameTooltip.lines, '\n')
    assert(not card:find('Skins', 1, true) and not card:find('Cloth', 1, true) and not card:find('Skinned', 1, true), card)
    f.barHit.scripts.OnLeave(f.barHit); HUD:SetCollapsed(false)
    -- History: one item value (coins apart), the same as the window showed.
    local before = #(NgcFarmDB.history or {})
    clock = clock + 120
    S.Finish()
    local e = NgcFarmDB.history[#NgcFarmDB.history]
    assert(#NgcFarmDB.history == before + 1 and e.itemValue == r.itemValue and e.lootValue == r.itemValue and e.coins == r.coins)
    assert(e.total == e.coins + e.itemValue and e.skinValue == nil and e.clothValue == nil, 'no double counting in the history')
end)

test('statistics: reset, pause, a new session, an active farm and a recording start from zero; history kept', function()
    local f, rows = stats()
    local S = ns.Session
    loot(900002, 2); loot(900000)
    refresh(f)
    local passive = S.GetReport()
    assert(passive.passive and passive.itemCount == 3)
    local lifetime = ns.Kills.Summary()
    -- Start: a session of its own, zero.
    S.Start(true); refresh(f)
    assert(S.GetReport().itemCount == 0 and rows.items.value:GetText() == '0' and rows.q2.count:GetText() == '|cff6f6f740|r')
    loot(900002); refresh(f); assert(rows.q2.count:GetText() == '1')
    -- Paused: loot is not counted.
    S.Pause(); loot(900002); refresh(f); assert(S.GetReport().qualities[2].count == 1)
    S.Start(false); loot(900002); refresh(f); assert(S.GetReport().qualities[2].count == 2)
    -- Reset: zero again; lifetime kills and the history stay.
    local history = #(NgcFarmDB.history or {})
    S.Reset(); refresh(f)
    local r = S.GetReport()
    assert(r.itemCount == 0 and r.itemValue == 0 and next(r.qualities) == nil and rows.loot.value:GetText() == ns.Money(0))
    assert(ns.Kills.Summary() == lifetime and #(NgcFarmDB.history or {}) >= history)
    -- Stop: the passive session goes on with its own counts.
    S.Finish(); refresh(f)
    r = S.GetReport()
    assert(r.passive and r.itemCount == 3 and r.qualities[2].count == 2 and rows.items.value:GetText() == '3')
    -- An active farm: a new session.
    local farm = ns.Recorder.Commit({name = 'Test farm', kills = {}, npcs = {{id = 113, name = 'Boar', count = 0}}, items = {}, seconds = 0})
    assert(S.ActivateFarm({key = 'c' .. farm.id, name = 'Test farm', npcs = {113}}))
    refresh(f)
    assert(S.Context() == 'farm' and S.GetReport().itemCount == 0)
    loot(900004); refresh(f); assert(rows.q4.count:GetText() == '1' and rows.items.value:GetText() == '1')
    S.Finish()
    -- A recording: a new session as well.
    NgcFarmDB.recording = true
    assert(ns.Recorder:Start())
    refresh(f)
    assert(S.Context() == 'recording' and S.GetReport().itemCount == 0 and rows.items.value:GetText() == '0')
    loot(900003, 5); refresh(f)
    assert(rows.q3.count:GetText() == '5' and S.GetReport().itemCount == 5)
end)

test('statistics: quality switch, Total only first, collapse and expand; the collapsed layouts are untouched', function()
    local f, rows = stats()
    local all = shownKeys(f)
    local h = f.height
    HUD:SetShowQuality(false)
    assert(NgcFarmDB.hud.showQuality == false and shownKeys(f) == 'kills,items,coins,loot,perHour,total', shownKeys(f))
    assert(f.height < h)
    -- Total only wins over the breakdown switch.
    HUD:SetTotalOnly(true)
    assert(shownKeys(f) == 'kills,perHour,total', shownKeys(f))
    HUD:SetShowQuality(true)
    assert(shownKeys(f) == 'kills,perHour,total', 'Total only still wins')
    HUD:SetTotalOnly(false)
    assert(shownKeys(f) == all and f.height == h)
    -- Collapse: no row, rule or row hover area; the bar as before; expand: the same places again.
    local places = {}
    for key, row in pairs(rows) do places[key] = row.name:IsShown() and y(row.name) or false end
    local barWidth
    HUD:SetCollapsedLayout('horizontal')                     -- 3.10: vertical is the default
    HUD:SetCollapsed(true); HUD:Refresh()
    for key, row in pairs(rows) do
        assert(not row.name:IsShown() and not row.count:IsShown() and not row.value:IsShown() and not row.mark:IsShown() and not row.hit:IsShown(), key)
    end
    assert(not f.statRule:IsShown() and f.bar:IsShown() and f.width >= HUD.BAR_WIDTH and f.height <= 60)
    barWidth = f.width
    HUD:SetCollapsedLayout('vertical'); HUD:Refresh()
    assert(f.vtotal:IsShown() and not rows.total.name:IsShown() and f.width >= HUD.V_MIN_WIDTH and f.width < HUD.BAR_WIDTH)
    HUD:SetCollapsedLayout('horizontal'); HUD:Refresh()
    assert(f.width == barWidth)
    HUD:SetCollapsed(false); HUD:Refresh()
    for key, row in pairs(rows) do assert((row.name:IsShown() and y(row.name) or false) == places[key], key .. ' back in its place') end
    assert(f.height == h and f.width == HUD.WIDTH)
end)

test('statistics: updates never move a row; large values keep to their columns', function()
    local f, rows = stats()
    refresh(f)
    local function snapshot()
        local s = {f.width, f.height}
        for _, key in ipairs(f.statOrderKeys) do
            local row = rows[key]
            for _, part in ipairs({'name', 'count', 'value', 'mark'}) do
                local fs = row[part]
                s[#s + 1] = key .. part .. tostring(fs:IsShown()) .. (fs.point and table.concat({fs.point[1], fs.point[2], fs.point[3]}, ':') or '') .. ':' .. tostring(fs.width)
            end
        end
        return table.concat(s, '|')
    end
    local before = snapshot()
    loot(900000, 7); loot(900002, 3); coins(98765)
    clock = clock + 30; refresh(f)
    assert(snapshot() == before, 'new values, same layout')
    -- Very large values: from 10,000 g gold only (narrower than the widest full value).
    loot(900005, 2000)              -- 1,900,000,000 copper
    loaded[900010] = false; loot(900010)
    refresh(f)
    assert(snapshot() == before, 'still the same layout with large values and a mark')
    local r = ns.Session.GetReport()
    assert(rows.q5.count:GetText() == '2,000' and rows.q5.value:GetText() == '190,000|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t', rows.q5.value:GetText())
    assert(rows.loot.value:GetText() == HUD.CompactMoney(r.itemValue) and not rows.loot.value:GetText():find('Silver', 1, true))
    assert(rows.loot.mark:GetText() == HUD.STAT_MARK and HUD.StatMoney(99999999) == ns.Money(99999999), 'below 10,000 g: the full value')
end)

test('statistics: font sizes and scale; columns never overlap, the window widens with the font only', function()
    local F = getmetatable(UIParent)
    local setFont = F.SetFont
    function F:SetFont(_, size) self.fontSize = size end
    -- About 0.55 em a character and one em for each coin icon.
    function F:GetUnboundedStringWidth()
        local _, icons = tostring(self.text or ''):gsub('|T', '')
        return (#plain(self.text) * .55 + icons) * (self.fontSize or 12)
    end
    local f, rows = stats()
    loot(900002, 3); loot(900005, 40); loot(900000, 12345); coins(99999999)
    clock = clock + 3600
    local widths = {}
    for _, size in ipairs({8, 11, 16, 20}) do
        HUD:SetFontSize(size); refresh(f)
        widths[#widths + 1] = f.width
        local g = f.statGeom
        for _, key in ipairs(f.statOrderKeys) do
            local row = rows[key]
            if row.name:IsShown() then
                local nameRight = row.name.point[2] + row.name.width
                local valueLeft = f.width + row.value.point[2] - row.value.width
                assert(row.name:GetUnboundedStringWidth() <= row.name.width + .01, key .. ' name fits at ' .. size)
                assert(row.value:GetUnboundedStringWidth() <= row.value.width + .01, key .. ' value fits at ' .. size .. ': ' .. row.value:GetUnboundedStringWidth() .. ' > ' .. row.value.width)
                assert(f.width + row.mark.point[2] - row.mark.width >= f.width + row.value.point[2] - .01, key .. ' mark right of the value')
                if row.count:IsShown() then
                    local countLeft, countRight = f.width + row.count.point[2] - row.count.width, f.width + row.count.point[2]
                    assert(nameRight <= countLeft + .01 and countRight + HUD.STAT_GAP <= valueLeft + .01, key .. ' columns apart at ' .. size)
                    assert(row.count:GetUnboundedStringWidth() <= row.count.width + .01, key .. ' pieces fit at ' .. size)
                else
                    assert(nameRight <= valueLeft + .01, key .. ' name and value apart at ' .. size)
                end
            end
        end
        -- Rows one under the other, by their own font size.
        local prev
        for _, key in ipairs({'kills', 'items', 'coins', 'loot', 'q0', 'q1', 'q2', 'q3', 'q4', 'q5', 'perHour', 'total'}) do
            local row = rows[key]
            if prev then assert(y(row.name) >= y(prev.name) + (prev.big and f.sizes.statTotal or f.sizes.stat), key .. ' below ' .. prev.key .. ' at ' .. size) end
            prev = row
        end
        assert(y(rows.total.name) + f.sizes.statTotal <= y(f.xp) and y(f.xp) + f.sizes.xp <= f.height - 30, 'room for XP/h and the buttons at ' .. size)
    end
    assert(widths[1] <= widths[2] and widths[2] <= widths[3] and widths[3] <= widths[4] and widths[4] > widths[1], 'grows with the font')
    assert(widths[2] == HUD.WIDTH, 'the default font keeps the usual width: ' .. widths[2])
    local w, h = f.width, f.height
    for _, scale in ipairs({.6, 1.5, 2}) do HUD:SetScale(scale, true); refresh(f); assert(f.width == w and f.height == h, 'scale changes no layout') end
    F.SetFont = setFont; F.GetUnboundedStringWidth = nil
end)

test('statistics: another quality gets its own row once looted; the game colours are used', function()
    ITEM_QUALITY7_DESC = 'Heirloom'
    ITEM_QUALITY_COLORS = {[2] = {r = .1, g = 1, b = 0}}
    local f, rows = stats()
    assert(rows.q2.name:GetText() == '|cff1aff00Uncommon|r', rows.q2.name:GetText())
    assert(rows.q7 == nil and shownKeys(f):find('q5,perHour', 1, true))
    loot(900007, 2); refresh(f)
    rows = f.statRows
    assert(rows.q7 and rows.q7.name:GetText() == '|cff00ccffHeirloom|r' and shownKeys(f):find('q5,q7,perHour', 1, true), shownKeys(f))

    assert(rows.q7.count:GetText() == '2' and rows.q7.value:GetText() == ns.Money(net(1000, 2)))
    local r = ns.Session.GetReport()
    local n, v = qualitySums(r)
    assert(n == r.itemCount and v == r.itemValue and r.qualities[5] == nil, 'not folded into Legendary')
    local found = false
    for _, h in ipairs(f.hovers) do if h == rows.q7.hit then found = true end end
    assert(found, 'its tooltip area like the others')
    local t, lines = tipOf(rows.q7.hit)
    assert(t == '|cff00ccffHeirloom|r' and lines[1] == '2 items • ' .. ns.Money(net(1000, 2)))
    -- A new session: the row goes again (only the basic qualities stay at zero).
    ns.Session.Start(true); refresh(f)
    assert(not rows.q7.name:IsShown() and rows.q5.name:IsShown())
    ITEM_QUALITY7_DESC, ITEM_QUALITY_COLORS = nil, nil
end)

test('statistics: worked out on loot and item data only, never from the bags, not every frame', function()
    local f = stats()
    local P = ns.Prices
    local breakdown, calls = P.Breakdown, 0
    P.Breakdown = function(...) calls = calls + 1; return breakdown(...) end
    C_Container = setmetatable({}, {__index = function() error('the bags were read') end})
    GetContainerNumSlots = function() error('the bags were read') end
    loot(900002, 2)
    for _ = 1, 40 do f.scripts.OnUpdate(f, .05) end         -- two seconds of frames
    assert(calls == 1, 'once after the loot, not every frame: ' .. calls)
    loot(900003); f.scripts.OnUpdate(f, 1.01)
    assert(calls == 2)
    coreFrame.scripts.OnEvent(coreFrame, 'GET_ITEM_INFO_RECEIVED', 123456)   -- not ours: nothing to redo
    f.scripts.OnUpdate(f, 1.01); assert(calls == 2)
    P.Breakdown = breakdown
    C_Container, GetContainerNumSlots = nil, nil
end)

local failed = 0
for _, name in ipairs(order) do
    fresh({}, {})
    serial = 0
    local ok, err = pcall(tests[name])
    if ok then print('ok   ' .. name) else failed = failed + 1; print('FAIL ' .. name .. '\n     ' .. tostring(err)) end
end
print(string.format('%d tests, %d failed', #order, failed))
TEST_FAILURES = failed
if failed > 0 and os.exit and not NO_EXIT then os.exit(1) end
