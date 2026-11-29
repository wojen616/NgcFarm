-- Kill counts per character and NPC id on nameplates ("K: 127", 2.13).
-- Run with any Lua 5.1-compatible interpreter (texlua) or via test_kill_counts.py.
-- Mocked WoW APIs only: nothing here was run in the game client.
ROOT = ROOT or (arg and arg[0] and arg[0]:match('^(.*)[/\\]tools[/\\][^/\\]+$')) or '.'
local loadchunk = loadstring or load

local function read(name)   -- an addon file by name, from Core/, Data/ or UI/
    for _, dir in ipairs({'Core/', 'Data/', 'UI/'}) do
        local f = io.open(ROOT .. '/' .. dir .. name, 'rb')
        if f then local text = f:read('*a'); f:close(); return text end
    end
    error('addon file not found: ' .. name)
end

local function fresh(db, chardb)
    ns = {}; clock = 1000; messages = {}; SlashCmdList = {}; frames = {}; plates = {}; guids = {}; units = {}
    player = {level = 10, xp = 100, max = 1000, rested = 0}
    NgcFarmDB = db; NgcFarmCharDB = chardb
    px, py, mapID, zoneName, grouped, timers, lootable = -9000, 100, 1429, 'Elwynn Forest', false, {}, {}
    function UnitPosition() return px, py, 0, 0 end
    function GetRealZoneText() return zoneName end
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
    function F:UnregisterEvent(k) self.events[k] = nil end
    function F:EnableMouse(v) self.mouse = v end
    function F:SetFrameLevel(v) self.level = v end
    function F:ClearAllPoints() self.point = nil end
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
    for _, k in ipairs({'SetFont', 'SetTextColor', 'SetJustifyH', 'SetFrameStrata',
        'SetClampedToScreen', 'SetMovable', 'RegisterForDrag', 'SetBackdrop', 'SetBackdropColor',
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
    for _, name in ipairs({'ImportedPrices.lua', 'Prices.lua', 'SpotsExtra.lua', 'Recommendations.lua',
        'RouteData.lua', 'Routes.lua', 'Leveling.lua', 'History.lua', 'Recorder.lua', 'Tracker.lua', 'Kills.lua', 'Core.lua', 'Watch.lua', 'MobMarkers.lua', 'KillPlates.lua', 'SessionHUD.lua', 'MapOverlay.lua'}) do
        local before = #frames
        assert(loadchunk(read(name), '@' .. name))('NgcFarm', ns)
        if name == 'Leveling.lua' then levelEvents = frames[#frames] end
        if name == 'Core.lua' then coreFrame = frames[before + 1] end
    end
    for _, fr in ipairs(frames) do
        if fr.events.ADDON_LOADED and fr.scripts.OnEvent then fr.scripts.OnEvent(fr, 'ADDON_LOADED', 'NgcFarm') end
    end
end


local tests, order = {}, {}
local function test(name, fn) tests[name] = fn; order[#order + 1] = name end

local function events(name, ...)
    for _, fr in ipairs(frames) do
        if fr.events[name] and fr.scripts.OnEvent then fr.scripts.OnEvent(fr, name, ...) end
    end
end
local function runTimers() local list = timers; timers = {}; for _, fn in ipairs(list) do fn() end end

-- A mob on a nameplate: a fresh Blizzard-like plate frame (UnitFrame with name and health bar).
local function newPlate(unit)
    local p = CreateFrame('Frame'); p.namePlateUnitToken = unit
    p.UnitFrame = CreateFrame('Frame', nil, p)
    p.UnitFrame.name = p.UnitFrame:CreateFontString()
    p.UnitFrame.healthBar = CreateFrame('StatusBar', nil, p.UnitFrame)
    return p
end
-- Give plate frame p (new when nil) to unit: a mob with this NPC id and GUID serial.
local function show(unit, npc, serial, name, p)
    p = p or newPlate(unit)
    p.namePlateUnitToken = unit
    plates[unit] = p
    guids[unit] = npc and string.format('Creature-0-1-2-3-%d-%08X', npc, serial or 1) or nil
    units[unit] = {name = name or ('Mob ' .. tostring(npc))}
    p.UnitFrame.name:SetText(units[unit].name)
    events('NAME_PLATE_UNIT_ADDED', unit)
    runTimers()
    return p
end
local function hide(unit) events('NAME_PLATE_UNIT_REMOVED', unit); plates[unit] = nil end

local function labelOf(p)
    for _, f in ipairs(frames) do
        if f.kind == 'Frame' and f.parent == p and type(f.text) == 'table' then return f end
    end
end
local function labelText(p) local l = labelOf(p); return l and l.shown and l.text:GetText() or nil end

-- Fight state used by Tracker.Engage / WasEngaged.
local threat, petThreat, target, tapDenied
local function fightMocks()
    threat, petThreat, target, tapDenied = {}, {}, nil, {}
    function UnitThreatSituation(who, u) if who == 'pet' then return petThreat[u] end return threat[u] end
    function UnitIsUnit(a, b) return a == 'target' and b == target end
    function UnitIsTapDenied(u) return tapDenied[u] == true end
    function UnitExists(u) return u == 'pet' and petThreat.exists or units[u] ~= nil end
end

-- unit fought (on your threat table) and killed: health ticks while alive, then dead.
local function kill(unit, how)
    events('PLAYER_REGEN_DISABLED')
    if how == 'pet' then petThreat.exists = true; petThreat[unit] = 1
    elseif how ~= 'none' then threat[unit] = 1 end
    events('UNIT_HEALTH', unit)
    units[unit].dead = true
    events('UNIT_HEALTH', unit)
    events('PLAYER_REGEN_ENABLED')
end

-- One loot window with these source GUIDs.
local function loot(list)
    function GetNumLootItems() return #list end
    function GetLootSlotLink() return nil end
    function GetLootSlotType() return 2 end
    function GetLootSlotInfo() return nil, '12 Copper', 1 end
    function GetLootSourceInfo(i) return list[i], 1 end
    events('LOOT_OPENED')
    events('LOOT_CLOSED')
end
local function g(npc, serial) return string.format('Creature-0-1-2-3-%d-%08X', npc, serial) end

local function reload()
    events('PLAYER_LOGOUT')
    local db, chardb = NgcFarmDB, NgcFarmCharDB
    fresh(db, chardb)
    fightMocks()
    events('PLAYER_LOGIN'); events('PLAYER_ENTERING_WORLD')
end

local K
local function setup() fightMocks(); K = ns.Kills; events('PLAYER_LOGIN'); events('PLAYER_ENTERING_WORLD') end

test('a kill out of any session is counted per NPC id and shown as K: n', function()
    setup()
    assert(not ns.Session.IsRunning() and not ns.Recorder.IsRecording())
    local p = show('nameplate1', 113, 1, 'Stonetusk Boar')
    assert(labelText(p) == 'K: 0', 'new mob type: ' .. tostring(labelText(p)))
    local l = labelOf(p)
    assert(l.mouse == false, 'takes no clicks')
    assert(l.point[1] == 'LEFT' and l.point[2] == p.UnitFrame.healthBar and l.point[3] == 'RIGHT', 'beside the health bar')
    assert(p.UnitFrame.name.point == nil and p.UnitFrame.healthBar.point == nil, 'nothing of the plate is moved')
    kill('nameplate1')
    assert(K.Count(113) == 1 and NgcFarmCharDB.kills.npc[113] == 1)
    assert(labelText(p) == 'K: 1', tostring(labelText(p)))
    -- Farm statistics untouched: no session kills, no observed drops / denominators.
    assert(NgcFarmDB.observed == nil or NgcFarmDB.observed[113] == nil, 'drop-chance denominators unchanged')
    assert(ns.Session.Current() == nil or (ns.Session.Current().kills or 0) == 0)
end)

test('all visible plates of the NPC id refresh; same name with another NPC id is separate', function()
    setup()
    local a = show('nameplate1', 113, 1, 'Boar')
    local b = show('nameplate2', 113, 2, 'Boar')
    local c = show('nameplate3', 524, 3, 'Boar')               -- same name, other NPC id
    kill('nameplate1')
    assert(labelText(b) == 'K: 1' and labelText(a) == 'K: 1', 'same NPC id refreshed')
    assert(labelText(c) == 'K: 0', 'other NPC id with the same name: ' .. tostring(labelText(c)))
    kill('nameplate3')
    assert(K.Count(113) == 1 and K.Count(524) == 1 and labelText(b) == 'K: 1' and labelText(c) == 'K: 1')
end)

test('each corpse once: death + plate removal + loot windows, also after /reload', function()
    setup()
    show('nameplate1', 113, 7)
    kill('nameplate1')
    hide('nameplate1')                                          -- removal of the dead plate checks again
    loot({g(113, 7)}); loot({g(113, 7)})                        -- corpse opened twice
    assert(K.Count(113) == 1, 'counted ' .. K.Count(113))
    -- A corpse only looted (death not seen): counted once.
    loot({g(113, 8), g(113, 8)}); loot({g(113, 8)})
    assert(K.Count(113) == 2)
    -- Area loot with two corpses in one window.
    loot({g(113, 9), g(524, 10)})
    assert(K.Count(113) == 3 and K.Count(524) == 1)
    reload()
    assert(ns.Kills.Count(113) == 3 and ns.Kills.Count(524) == 1, 'kept after /reload')
    loot({g(113, 9)})                                           -- the same corpse opened after the reload
    assert(ns.Kills.Count(113) == 3, 'no second count after /reload')
    local p = show('nameplate4', 113, 11)
    assert(labelText(p) == 'K: 3')
end)

test('only your kills: not fought, tapped by others, players; pets and groups', function()
    setup()
    show('nameplate1', 113, 1); kill('nameplate1', 'none')     -- killed by a guard next to you
    assert(K.Count(113) == 0, 'not fought')
    show('nameplate2', 113, 2); tapDenied.nameplate2 = true; kill('nameplate2')
    assert(K.Count(113) == 0, 'tagged by someone else')
    show('nameplate3', 113, 3); units.nameplate3.player = true; guids.nameplate3 = 'Player-1-00000003'; kill('nameplate3')
    assert(K.Count(113) == 0, 'a player')
    show('nameplate4', 113, 4); kill('nameplate4', 'pet')
    assert(K.Count(113) == 1, 'your pet\'s kill')
    grouped = true
    show('nameplate5', 113, 5); kill('nameplate5')               -- a group kill you fought in
    assert(K.Count(113) == 2, 'group kill you fought')
    show('nameplate6', 113, 6); target = 'nameplate6'; units.nameplate6.dead = true; events('UNIT_HEALTH', 'nameplate6')
    assert(K.Count(113) == 3, 'one-shot target')
end)

test('Skinning windows and Pick Pocket are no kills', function()
    setup()
    ns.Tracker._SkinCast(clock)
    loot({g(113, 21)})
    assert(K.Count(113) == 0, 'Skinning window')
    clock = clock + 10
    guids.target = g(113, 22); units.target = {name = 'Defias', dead = false}
    loot({g(113, 22)})
    assert(K.Count(113) == 0, 'living target: Pick Pocket')
    units.target.dead = true
    loot({g(113, 22)})
    assert(K.Count(113) == 1, 'its corpse later is a kill')
    loot({'GameObject-0-1-2-3-1731-00000001', 'Item-1-0-12345'})
    assert(K.Summary() == 1, 'objects and items are not mobs')
end)

test('a reused plate frame shows the new mob and no second label is made', function()
    setup()
    loot({g(113, 1)}); loot({g(113, 2)})
    local p = show('nameplate1', 113, 3)
    assert(labelText(p) == 'K: 2')
    local l, count = labelOf(p), #frames
    hide('nameplate1')
    assert(not l.shown, 'hidden with the plate')
    show('nameplate5', 524, 4, nil, p)                         -- the game gives the frame to another mob
    assert(labelOf(p) == l and labelText(p) == 'K: 0', 'new NPC id on the same label: ' .. tostring(labelText(p)))
    show('nameplate5', 113, 5, nil, p)                         -- shown again for the same unit token
    assert(labelText(p) == 'K: 2' and #frames == count, 'no new frames: ' .. (#frames - count))
    -- A missed removal: the old token pointing at the reused frame is dropped.
    show('nameplate7', 524, 6, nil, p)
    assert(ns.KillPlates.active.nameplate5 == nil and labelText(p) == 'K: 0')
end)

test('the option hides and shows at once, counting goes on, the choice is saved', function()
    setup()
    local a, b = show('nameplate1', 113, 1), show('nameplate2', 524, 2)
    assert(labelText(a) == 'K: 0' and labelText(b) == 'K: 0')
    ns.KillPlates:SetEnabled(false)
    assert(NgcFarmDB.killPlates == false and labelText(a) == nil and labelText(b) == nil, 'hidden at once')
    kill('nameplate1')
    assert(K.Count(113) == 1 and labelText(a) == nil, 'counted while hidden')
    local c = show('nameplate3', 113, 3)
    assert(labelText(c) == nil, 'new plates stay hidden')
    reload()
    assert(NgcFarmDB.killPlates == false and ns.Kills.Count(113) == 1)
    local d = show('nameplate4', 113, 4)
    assert(labelText(d) == nil)
    ns.KillPlates:SetEnabled(true)
    assert(labelText(d) == 'K: 1', 'shown at once with the current count')
end)

test('default on; player plates, friendly NPCs, hidden GUIDs and missing plates: no label, no error', function()
    setup()
    assert(ns.KillPlates.Enabled() and NgcFarmDB.killPlates == nil)
    local p = show('nameplate1', nil, nil, 'Somebody'); guids.nameplate1 = 'Player-1-00000001'; units.nameplate1.player = true
    events('NAME_PLATE_UNIT_ADDED', 'nameplate1')
    assert(labelText(p) == nil, 'player')
    local f = show('nameplate2', 1234, 2, 'Guard'); units.nameplate2.friendly = true
    events('NAME_PLATE_UNIT_ADDED', 'nameplate2')
    assert(labelText(f) == nil, 'friendly NPC')
    function issecretvalue(v) return v == 'secret' end
    local h = show('nameplate3', 113, 3); guids.nameplate3 = 'secret'
    events('NAME_PLATE_UNIT_ADDED', 'nameplate3')
    assert(labelText(h) == nil, 'hidden GUID')
    kill('nameplate3')
    assert(K.Summary() == 0, 'a hidden GUID is not counted')
    units.nameplate3.dead = false; guids.nameplate3 = g(113, 3)
    events('PLAYER_REGEN_ENABLED')
    assert(labelText(h) == 'K: 0', 'resolved after combat')
    events('NAME_PLATE_UNIT_ADDED', 'nameplate9')               -- no plate frame for it
    events('NAME_PLATE_UNIT_REMOVED', 'nameplate9')
    guids.nameplate4 = nil; units.nameplate4 = {name = 'x'}; plates.nameplate4 = newPlate('nameplate4')
    events('NAME_PLATE_UNIT_ADDED', 'nameplate4'); units.nameplate4.dead = true; events('UNIT_HEALTH', 'nameplate4')
    assert(labelText(plates.nameplate4) == nil)
    issecretvalue = nil
end)

test('the label clears the level box right of the bar; Ellesmere plates use their own bar and reserve', function()
    setup()
    local function rect(f, l, r, t, b)
        f.left, f.right, f.top, f.bottom = l, r, t, b
        function f:GetLeft() return self.left end
        function f:GetRight() return self.right end
        function f:GetTop() return self.top end
        function f:GetBottom() return self.bottom end
    end
    local p = newPlate('nameplate1')
    local bar = p.UnitFrame.healthBar
    rect(bar, 0, 100, 10, 0)
    local box = CreateFrame('Frame', nil, p.UnitFrame); rect(box, 105, 133, 12, -2)      -- level box 5 + 28 right
    local cast = CreateFrame('StatusBar', nil, p.UnitFrame); rect(cast, 0, 140, -4, -12) -- cast bar below: ignored
    local far = CreateFrame('Frame', nil, p.UnitFrame); rect(far, 100, 400, 10, 0)       -- huge frame: ignored
    function p.UnitFrame:GetChildren() return bar, box, cast, far end
    function p.UnitFrame:GetRegions() return self.name end
    show('nameplate1', 113, 1, nil, p)
    local l = labelOf(p)
    assert(l.point[2] == bar and l.point[4] == 4 + 33, 'past the level box: ' .. tostring(l.point[4]))
    -- Ellesmere: its own health bar and the room it reports right of it.
    local q = newPlate('nameplate2')
    local custom = CreateFrame('Frame', nil, q); custom.unit = 'nameplate2'
    custom.health = CreateFrame('StatusBar', nil, custom)
    EllesmereNameplates_NS = {plates = {nameplate2 = custom}, NP_ClassicBarReserve = function() return 0, 33 end}
    show('nameplate2', 113, 2, nil, q)
    local m = labelOf(q)
    assert(m.point[2] == custom.health and m.point[4] == 4 + 33, 'Ellesmere bar: ' .. tostring(m.point[4]))
    EllesmereNameplates_NS = nil
end)

test('session and farm statistics are unchanged by the kill counts', function()
    setup()
    ns.Session.Start(true)
    show('nameplate1', 113, 1)
    kill('nameplate1')
    loot({g(113, 1)})
    local s = ns.Session.Current()
    assert(ns.Tracker.SessionKills(s) == 1, 'session kills ' .. tostring(ns.Tracker.SessionKills(s)))
    assert(NgcFarmDB.observed[113].kills == 1, 'drop-chance denominator: one corpse')
    assert(K.Count(113) == 1)
    -- Counted globally without touching the farms: kills before the session are not in it.
    loot({g(113, 2)})
    assert(K.Count(113) == 2 and NgcFarmDB.observed[113].kills == 2 and ns.Tracker.SessionKills(s) == 2)
    ns.Session.Stop()
    loot({g(113, 3)})
    assert(K.Count(113) == 3 and NgcFarmDB.observed[113].kills == 2, 'paused session: only the kill count grows')
end)

test('UNIT_HEALTH is listened to out of a session only while fighting', function()
    setup()
    local T = ns.Tracker
    T.UpdateHealthEvents()
    assert(not T._events.events.UNIT_HEALTH, 'idle: off')
    events('PLAYER_REGEN_DISABLED')
    assert(T._events.events.UNIT_HEALTH and T._events.events.UNIT_THREAT_LIST_UPDATE, 'combat: on at once')
    events('PLAYER_REGEN_ENABLED')
    clock = clock + 1; T._events.scripts.OnUpdate(T._events, 1.1)
    assert(T._events.events.UNIT_HEALTH, 'still on just after combat')
    clock = clock + T.FIGHT_GRACE; T._events.scripts.OnUpdate(T._events, 1.1)
    assert(not T._events.events.UNIT_HEALTH, 'off again after the grace time')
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
