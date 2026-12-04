-- Which mobs a saved farm keeps (NgcFarm 3.0.3): only mobs with a qualifying kill in the farm's own sample.
-- Run with any Lua 5.1-compatible interpreter or via test_farm_mobs.py. Mocked WoW APIs only:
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

-- ---------------------------------------------------------------- 3.0.3 helpers
local FRAY, APE, BEAR, WOLF = 2929, 2521, 2356, 525
local NAMES = {[FRAY] = 'Frayfeather Hippogryph', [APE] = 'Groddoc Ape', [BEAR] = 'Ironfur Bear', [WOLF] = 'Mangy Wolf'}
-- A mob's nameplate shows up (seen, targeted or walked past) and goes away alive.
local function see(npc, opts)
    serial = serial + 1
    local g = guid(npc, serial)
    local unit = 'nameplate' .. (serial % 20 + 1)
    guids[unit] = g; units[unit] = {name = NAMES[npc] or 'Mob', level = 30}
    events('NAME_PLATE_UNIT_ADDED', unit)
    if opts and opts.target then
        function UnitIsUnit(a, b) return (a == 'target' and b == unit) or (b == 'target' and a == unit) end
        events('PLAYER_TARGET_CHANGED')
        function UnitIsUnit() return false end
    end
    events('NAME_PLATE_UNIT_REMOVED', unit)
    units[unit] = nil
    return g
end
-- A mob dies on its nameplate. how: 'yours' (on your threat table), 'pet' (only on your pet's),
-- 'denied' (tagged by another player), 'unfought' (nobody of yours fought it: a guard, another player).
local function death(npc, how)
    serial = serial + 1
    local g = guid(npc, serial)
    local unit = 'nameplate' .. (serial % 20 + 1)
    guids[unit] = g; units[unit] = {name = NAMES[npc] or 'Mob', level = 30}
    events('NAME_PLATE_UNIT_ADDED', unit)
    function UnitThreatSituation(who, u)
        if u ~= unit then return nil end
        if how == 'yours' and who == 'player' then return 1 end
        if how == 'pet' and who == 'pet' then return 1 end
        return nil
    end
    function UnitIsTapDenied(u) return how == 'denied' and u == unit end
    if how == 'pet' then units.pet = {name = 'Wolf pet'} end
    ns.Tracker.Engage(unit)
    units[unit].dead = true
    events('UNIT_HEALTH', unit)
    events('NAME_PLATE_UNIT_REMOVED', unit)
    units[unit] = nil; units.pet = nil
    function UnitThreatSituation() return nil end
    function UnitIsTapDenied() return false end
    return g
end
local function loot(g, items, skin)
    if skin then ns.Tracker._SkinCast(clock) end
    local slots = {}
    for _, it in ipairs(items or {}) do slots[#slots + 1] = {item = it[1], n = it[2] or 1, from = {g}} end
    if #slots == 0 then slots[1] = {coins = 12, from = {g}} end
    window(slots)
    if skin then ns.Tracker._SkinCast(-1e9) end
end
local function killOf(npc, items) local g = death(npc, 'yours'); loot(g, items); return g end
local function keys(list)
    local out = {}
    for _, n in ipairs(list or {}) do out[n.id ~= 0 and n.id or n.name] = (out[n.id ~= 0 and n.id or n.name] or 0) + (n.count or n.kills or 1) end
    return out
end
local function count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
local function startRecording(farmID)
    login(); NgcFarmDB.recording = true
    hud()
    assert(ns.Recorder:Start(farmID), 'recording started')
end
local function stop() ns.Recorder:Stop(false, true); return NgcFarmDB.recordDraft end
local function lastMessage() return messages[#messages] end
local function said(part) for _, m in ipairs(messages) do if find(m, part) then return true end end return false end
local function move(sub, map) subZone = sub; if map then mapID = map end; events('ZONE_CHANGED') end
-- A saved farm of two mobs: Frayfeather (100 kills) and Mangy Wolf (5).
local function savedTwo(extra)
    local farm = {id = 1, name = 'Hippogryphs', zone = 'Feralas', map = 0, uiMap = 1444, started = 1795280000, created = 1795280000,
        killCount = 105, kills = {{id = FRAY, name = NAMES[FRAY], x = -9000, y = 100}, {id = WOLF, name = NAMES[WOLF], x = -9010, y = 100}},
        npcs = {{id = FRAY, name = NAMES[FRAY], count = 100}, {id = WOLF, name = NAMES[WOLF], count = 5}}, seen = {},
        spawns = {{id = FRAY, name = NAMES[FRAY], x = -9000, y = 100, kills = 100}, {id = WOLF, name = NAMES[WOLF], x = -9010, y = 100, kills = 5}},
        seconds = 3600, items = {[769] = 20}, coins = 1000, xp = 0, walked = 100, sightingCount = 0,
        drop = {v = 1, since = 1795280000, kills = {[FRAY] = 100, [WOLF] = 5}, loot = {obs = {[FRAY] = 100, [WOLF] = 5}, empty = {}, hits = {[FRAY] = {[769] = {20, 20}}}},
            skin = {obs = {}, hits = {}}, loose = {}, group = 0, hidden = 0},
        mobLoot = {[FRAY] = {items = {[769] = 20}, coins = 900}, [WOLF] = {items = {}, coins = 100}},
        mergedSessions = {'S1795280000-1'}, schema = 5}
    for k, v in pairs(extra or {}) do farm[k] = v end
    NgcFarmDB.customFarms = {farm}; NgcFarmDB.customSchema = ns.Recorder.SCHEMA; NgcFarmDB.customNextID = 2
    return farm
end

-- ---------------------------------------------------------------- tests
test('the screenshot: 52 kills of one mob, two mobs only seen: only the killed mob is saved, no points of the others', function()
    local Rec, HUD = ns.Recorder, ns.SessionHUD
    startRecording()
    see(APE); see(BEAR, {target = true}); see(APE)          -- seen, one of them targeted, never killed
    for i = 1, 52 do
        px = -9000 + (i % 4) * 30
        killOf(FRAY, i % 3 == 0 and {{769, 1}} or nil)
        if i % 10 == 0 then see(BEAR) end                    -- walked past again
    end
    see(FRAY)                                                -- a Frayfeather seen alive: its own extra spawn point is fine
    Rec:Tick(900)
    local draft = stop()
    assert(draft and draft.killCount == 52, 'one kill per corpse (death + loot window): ' .. tostring(draft and draft.killCount))
    local npcs = keys(draft.npcs)
    assert(npcs[FRAY] == 52 and count(npcs) == 1, 'only the killed mob in the draft')
    assert(count(keys(draft.seen)) <= 1 and not keys(draft.seen)[APE] and not keys(draft.seen)[BEAR], 'no sightings of mobs never killed')
    for _, p in ipairs(draft.spawns) do assert(p.id == FRAY, 'spawn point of a mob never killed: ' .. tostring(p.name)) end
    assert(draft.sightingCount == 53 and keys(draft.seen)[FRAY] == 53, 'only the Frayfeather sightings are counted: ' .. draft.sightingCount)
    -- The summary lists one mob.
    local t, row = HUD.SummaryTexts(draft)
    assert(#t.mobRows == 1 and find(t.mobRows[1].text, NAMES[FRAY]) and find(t.mobRows[1].text, '52'), t.mobRows[1] and t.mobRows[1].text)
    assert(#row.members == 1 and t.saveable, 'one member, saveable')
    HUD:SummaryChoice(true)
    local farm = Rec.List()[1]
    assert(farm and farm.killCount == 52 and #farm.npcs == 1 and farm.npcs[1].id == FRAY)
    local saved = Rec.Evaluate(farm, {fee = .05})
    assert(#saved.members == 1 and saved.members[1].kills == 52, 'the Farms page lists only Frayfeather')
end)

test('historical K > 0 is not a kill of this sample; a sample of only sightings and loot saves nothing', function()
    local Rec, K = ns.Recorder, ns.Kills
    login()
    for _ = 1, 4 do killOf(APE) end                          -- killed earlier, elsewhere (passive)
    move('Somewhere else')
    assert(K.Count(APE) == 4, 'K counts the earlier kills')
    assert(Rec:Start(), 'recording')
    see(APE); see(APE); see(BEAR)
    killOf(FRAY)
    local draft = stop()
    assert(draft and not keys(draft.npcs)[APE] and not keys(draft.seen)[APE] and #draft.npcs == 1, 'the ape (K: 4) is not on the farm')
    ns.SessionHUD:SummaryChoice(true)
    -- Only sightings and a chest: nothing to save.
    local farms = #Rec.List()
    assert(Rec:Start(), 'a second recording')
    see(APE); see(BEAR)
    window({{item = 2589, n = 2}})                           -- loot with no corpse source (a chest)
    Rec:Tick(600)
    local none = stop()
    assert(none == nil and NgcFarmDB.recordDraft == nil and not ns.SessionHUD.summary:IsShown(), 'no draft, no summary')
    assert(said('No recorded kills to save. No farm saved.'), tostring(lastMessage()))
    assert(#Rec.List() == farms and K.Count(APE) == 4, 'nothing stored, K unchanged')
end)

test('a kill with your pet counts; a mob killed only by another player (or a guard) does not, and skinning it is no kill', function()
    local Rec, K, S = ns.Recorder, ns.Kills, ns.Session
    startRecording()
    local petKill = death(WOLF, 'pet'); loot(petKill)
    assert(#Rec.Current().kills == 1 and K.Count(WOLF) == 1 and S.GetReport().kills == 1, 'the pet\'s kill is yours (recording, K, session)')
    local theirs = death(BEAR, 'denied')                     -- tagged by another player
    local guard = death(APE, 'unfought')                     -- not tagged by anyone else, but you never fought it
    assert(#Rec.Current().kills == 1 and K.Count(BEAR) == 0 and K.Count(APE) == 0 and S.GetReport().kills == 1, 'nearby deaths are not your kills')
    loot(theirs, {{4234, 2}}, true)                          -- you skin the bear the other player looted
    assert(#Rec.Current().kills == 1 and K.Count(BEAR) == 0 and S.GetReport().kills == 1, 'a Skinning window is no kill')
    killOf(FRAY)
    local draft = stop()
    local npcs = keys(draft.npcs)
    assert(npcs[WOLF] == 1 and npcs[FRAY] == 1 and not npcs[BEAR] and not npcs[APE] and draft.killCount == 2)
    assert(not (draft.mobLoot or {})[BEAR] and not draft.drop.skin.obs[BEAR], 'no loot observations of a mob you did not kill')
    assert(draft.drop.loose[4234] == 2 and draft.items[4234] == 2, 'its leather stays received, without a verified corpse')
    assert(guard ~= nil)
end)

test('continuing: earlier mobs stay without new kills, new sightings add nothing, a removed mob killed again comes back with new kills only', function()
    local Rec = ns.Recorder
    local farm = savedTwo()
    assert(Rec.RemoveNPC(farm, WOLF), 'the wolf taken out on the Farms page')
    assert(farm.killCount == 100 and #farm.npcs == 1 and farm.coins == 900)
    startRecording(1)
    killOf(FRAY); killOf(FRAY)
    killOf(WOLF); killOf(WOLF); killOf(WOLF)                -- the removed mob killed again
    see(APE); see(BEAR, {target = true})
    local draft = stop()
    assert(draft and draft.continues == 1 and draft.killCount == 5, 'the session has its own kills: ' .. tostring(draft and draft.killCount))
    assert(keys(draft.npcs)[WOLF] == 3 and not keys(draft.seen)[APE] and not keys(draft.seen)[BEAR])
    ns.SessionHUD:SummaryChoice(true)
    farm = Rec.Get(1)
    assert(farm.killCount == 105 and keys(farm.npcs)[FRAY] == 102 and keys(farm.npcs)[WOLF] == 3, 'merged: ' .. farm.killCount)
    assert(farm.coins == 900 + 5 * 12 and farm.removedMobs == nil, 'the old wolf coins do not come back: ' .. farm.coins)
    for _, p in ipairs(farm.spawns) do assert(p.id == FRAY or p.id == WOLF, 'no point of ' .. tostring(p.name)) end
end)

test('continuing without killing every saved mob keeps them; a session with no qualifying kill changes nothing', function()
    local Rec = ns.Recorder
    local farm = savedTwo()
    startRecording(1)
    killOf(FRAY)
    local draft = stop()
    ns.SessionHUD:SummaryChoice(true)
    farm = Rec.Get(1)
    assert(farm.killCount == 106 and keys(farm.npcs)[WOLF] == 5 and keys(farm.npcs)[FRAY] == 101, 'the wolf stays with its earlier kills')
    assert(draft.continues == 1)
    -- Only sightings: refused at every layer.
    local before = farm.killCount
    local merged, how = Rec.CommitChanges({continues = 1, sessionID = 'S-none', killCount = 0, npcs = {}, seen = {{id = APE, name = NAMES[APE], count = 3}},
        spawns = {{id = APE, name = NAMES[APE], x = 1, y = 1, kills = 0, seen = 3}}, seconds = 600})
    assert(merged == nil and how == 'nokills' and farm.killCount == before and not keys(farm.seen)[APE] and #farm.spawns == 2)
    local new, why = Rec.Commit({name = 'x', sessionID = 'S-none-2', killCount = 0, npcs = {{id = APE, name = NAMES[APE], count = 0}}, seen = {}, spawns = {}})
    assert(new == nil and why == 'nokills' and #Rec.List() == 1, 'the storage layer refuses it too')
end)

test('active farm session: only kills of its own mobs, none: nothing merged', function()
    local Rec, S = ns.Recorder, ns.Session
    local farm = savedTwo()
    login()
    assert(S.ActivateFarm({key = 'c1', name = farm.name, npcs = {FRAY, WOLF}}))
    see(APE); death(BEAR, 'denied'); Rec:Tick(300)
    S.Finish()
    farm = Rec.Get(1)
    assert(farm.killCount == 105 and farm.seconds == 3600 and #(farm.mergedSessions) == 1, 'no kill of its mobs: nothing merged')
    assert(S.ActivateFarm({key = 'c1', name = farm.name, npcs = {FRAY, WOLF}}))
    killOf(FRAY); killOf(APE)
    S.Finish()
    farm = Rec.Get(1)
    assert(farm.killCount == 106 and keys(farm.npcs)[FRAY] == 101 and not keys(farm.npcs)[APE] and keys(farm.npcs)[WOLF] == 5)
end)

test('passive location: only mobs you killed there; skinned corpses of others stay out; removed mobs stay out', function()
    local Rec, HUD, S = ns.Recorder, ns.SessionHUD, ns.Session
    login(); NgcFarmDB.recording = true
    local f = hud()
    move('Dream Bough')
    for _ = 1, 6 do killOf(FRAY, {{769, 1}}) end
    killOf(WOLF)
    see(APE); see(BEAR, {target = true})
    local theirs = death(BEAR, 'denied')
    loot(theirs, {{4234, 1}}, true)
    clock = clock + 300
    f.rec.scripts.OnClick()
    ns.SessionHUD.choice.recent.scripts.OnClick()
    local d = HUD.summary
    local farm = d.farm
    assert(farm and farm.fromPassive and farm.killCount == 7, 'snapshot of the location: ' .. tostring(farm and farm.killCount))
    assert(count(keys(farm.npcs)) == 2 and not keys(farm.npcs)[BEAR] and not keys(farm.npcs)[APE])
    assert(not (farm.mobLoot or {})[BEAR] and not farm.drop.skin.obs[BEAR] and farm.drop.loose[4234] == 1, 'the skinned bear is not this farm\'s mob')
    for _, p in ipairs(farm.spawns) do assert(p.id == FRAY or p.id == WOLF, tostring(p.name)) end
    HUD:SummaryRemove(WOLF)
    HUD:SummaryChoice(true)
    local saved = Rec.List()[1]
    assert(saved and saved.killCount == 6 and #saved.npcs == 1 and saved.npcs[1].id == FRAY, 'saved without the removed wolf')
    assert(S.IsPassive())
end)

test('a summary with every mob removed cannot be saved: "No recorded kills to save."', function()
    local Rec, HUD = ns.Recorder, ns.SessionHUD
    startRecording()
    killOf(FRAY); killOf(FRAY)
    local draft = stop()
    HUD:SummaryRemove(FRAY)
    local t = HUD.SummaryTexts(draft)
    assert(not t.saveable and find(t.question, 'No recorded kills to save.'), t.question)
    HUD:SummaryChoice(true)
    assert(find(lastMessage(), 'No recorded kills to save.') and HUD.summary:IsShown() and HUD.summary.farm == draft, 'refused, the window stays')
    assert(#Rec.List() == 0 and NgcFarmDB.recordDraft == draft, 'nothing stored, the draft kept')
    assert(Rec.SaveDraft(draft) == nil and #Rec.List() == 0, 'the save layer refuses it as well')
    HUD:SummaryChoice(false); HUD:SummaryChoice(false)
    assert(NgcFarmDB.recordDraft == nil, 'Discard still works')
end)

test('old farms: records made only from sightings leave the active lists; missing counts and unclear data stay', function()
    local Rec, K = ns.Recorder, ns.Kills
    local old = {id = 1, name = 'Old', zone = 'Feralas', map = 0, seconds = 1800, items = {[769] = 4}, coins = 500, xp = 0, walked = 0,
        killCount = 30, kills = {{id = FRAY, name = NAMES[FRAY], x = 1, y = 1}},
        npcs = {{id = FRAY, name = NAMES[FRAY], count = 30}, {id = WOLF, name = NAMES[WOLF]}, {id = 777, name = 'Zero', count = 0}},
        seen = {{id = FRAY, name = NAMES[FRAY], count = 4}, {id = APE, name = NAMES[APE], count = 6}, {id = BEAR, name = NAMES[BEAR], count = 2},
            {id = WOLF, name = NAMES[WOLF], count = 1}, {id = 888, name = 'Looted', count = 1}},
        spawns = {{id = FRAY, name = NAMES[FRAY], x = 1, y = 1, kills = 30}, {id = FRAY, name = NAMES[FRAY], x = 50, y = 1, kills = 0, seen = 4},
            {id = APE, name = NAMES[APE], x = 90, y = 1, kills = 0, seen = 6}, {id = BEAR, name = NAMES[BEAR], x = 95, y = 1}, {id = WOLF, name = NAMES[WOLF], x = 99, y = 1, kills = 0, seen = 1}},
        sightingCount = 14, mobLoot = {[888] = {items = {[769] = 1}, coins = 0}},
        drop = {v = 1, since = 1, kills = {[FRAY] = 30}, loot = {obs = {[FRAY] = 30}, empty = {}, hits = {[FRAY] = {[769] = {4, 4}}}}, skin = {obs = {}, hits = {}}, loose = {}, group = 0, hidden = 0},
        schema = 4}
    local imported = {id = 2, name = 'Imported', imported = true, legacy = {source = 'import'}, killCount = 0, kills = {}, items = {}, seconds = 0,
        npcs = {{id = APE, name = NAMES[APE], count = 0}}, seen = {{id = BEAR, name = NAMES[BEAR], count = 3}}, spawns = {{id = BEAR, name = NAMES[BEAR], x = 1, y = 1, kills = 0, seen = 3}}, schema = 4}
    local noNpcs = {id = 3, name = 'Very old', killCount = 2, kills = {{id = FRAY, name = NAMES[FRAY]}}, items = {}, seconds = 60,
        seen = {{id = APE, name = NAMES[APE], count = 9}}, spawns = {}, schema = 1}
    NgcFarmDB.customFarms = {old, imported, noNpcs}; NgcFarmDB.customSchema = 4; NgcFarmDB.customNextID = 4
    NgcFarmCharDB.kills = {v = 1, since = 1, npc = {[APE] = 12}, recent = {}}
    local list = Rec.List()                                   -- loads and upgrades
    assert(#list == 3 and NgcFarmDB.customSchema == Rec.SCHEMA)
    local seen, npcs = keys(old.seen), keys(old.npcs)
    assert(not seen[APE] and not seen[BEAR] and not npcs[777], 'seen-only and zero-count mobs leave the lists')
    assert(seen[FRAY] == 4 and seen[WOLF] == 1 and seen[888] == 1, 'killed mobs, a missing count and a looted mob stay')
    assert(npcs[FRAY] == 30 and old.npcs[2].id == WOLF and old.npcs[2].count == nil, 'a missing count is not read as 0')
    local pts = {}
    for _, p in ipairs(old.spawns) do pts[#pts + 1] = p.id end
    assert(#old.spawns == 4, 'points: ' .. table.concat(pts, ','))
    for _, p in ipairs(old.spawns) do assert(p.id ~= APE, 'the ape\'s sighting point is gone') end
    assert(old.sightingCount == 6, 'sightings of the removed entries: ' .. old.sightingCount)
    assert(old.killCount == 30 and old.items[769] == 4 and old.coins == 500 and old.drop.loot.hits[FRAY][769][1] == 4 and old.mobLoot[888], 'kills and loot unchanged')
    local kept = old.sighted and old.sighted[1]
    assert(kept and #kept.seen == 2 and #kept.npcs == 1 and #kept.spawns == 1 and kept.sightings == 8, 'kept apart, not deleted')
    local row = Rec.Evaluate(old, {fee = .05})
    for _, m in ipairs(row.members) do assert(m.id ~= APE and m.id ~= BEAR and m.id ~= 777, 'listed: ' .. tostring(m.name)) end
    assert(#imported.npcs == 1 and #imported.seen == 1 and #imported.spawns == 1 and imported.sighted == nil, 'an imported farm is left as it is')
    assert(#noNpcs.seen == 1 and noNpcs.sighted == nil, 'a farm without a mob list is left as it is')
    assert(K.Count(APE) == 12, 'K counts untouched')
end)

test('group: a mob you fought with your group counts once; one a group member fought alone does not', function()
    local Rec, K = ns.Recorder, ns.Kills
    startRecording()
    grouped = true
    local g = killOf(FRAY)                                   -- death (fought) + loot window: one kill
    loot(g)                                                  -- opened again
    death(APE, 'unfought')                                   -- a group member's fight you were not in
    grouped = false
    assert(#Rec.Current().kills == 1 and K.Count(FRAY) == 1 and K.Count(APE) == 0, 'once, and only the fought one')
end)

-- ---------------------------------------------------------------- 3.2: removing a mob deletes its contribution
local function dump(v, depth)
    depth = depth or 0
    if type(v) ~= 'table' then return type(v) == 'string' and string.format('%q', v) or tostring(v) end
    local ks = {}
    for k in pairs(v) do ks[#ks + 1] = k end
    table.sort(ks, function(a, b) if type(a) ~= type(b) then return type(a) < type(b) end return a < b end)
    local out = {}
    for _, k in ipairs(ks) do out[#out + 1] = tostring(k) .. '=' .. dump(v[k], depth + 1) end
    return '{' .. table.concat(out, ',') .. '}'
end
local ITEM, ONLY_WOLF, WOLF_SKIN, BOAR_ONLY, CHEST, ODD = 2589, 3300, 8169, 769, 4234, 2770
-- Hippogryphs (190 kills) and wolves (20), by source: the shared cloth (Frayfeather 5, wolf 8), an item
-- only the wolf dropped, the wolf's Skinning, a chest of a session with only Frayfeathers, and a
-- session with both mobs whose XP and one item have no source. 769 was removed from the list by hand.
local function savedMixed()
    local farm = {id = 1, name = 'Mixed', zone = 'Feralas', map = 0, uiMap = 1444, started = 1795280000, created = 1795280000,
        killCount = 210, kills = {{id = FRAY, name = NAMES[FRAY], x = -9000, y = 100}, {id = WOLF, name = NAMES[WOLF], x = -9100, y = 100}},
        npcs = {{id = FRAY, name = NAMES[FRAY], count = 190}, {id = WOLF, name = NAMES[WOLF], count = 20}},
        seen = {{id = FRAY, name = NAMES[FRAY], count = 30}, {id = WOLF, name = NAMES[WOLF], count = 7}}, sightingCount = 37,
        spawns = {{id = FRAY, name = NAMES[FRAY], x = -9000, y = 100, kills = 190}, {id = WOLF, name = NAMES[WOLF], x = -9100, y = 100, kills = 15},
            {id = WOLF, name = NAMES[WOLF], x = -9200, y = 100, kills = 5}},
        seconds = 3600, walked = 100, excluded = {[BOAR_ONLY] = 1795280001},
        mobLoot = {[FRAY] = {items = {[ITEM] = 5, [BOAR_ONLY] = 20}, coins = 900}, [WOLF] = {items = {[ITEM] = 8, [ONLY_WOLF] = 2, [WOLF_SKIN] = 4}, coins = 300}},
        pool = {{npcs = {[FRAY] = true}, items = {[CHEST] = 3}, coins = 50, xp = 0}, {npcs = {[FRAY] = true, [WOLF] = true}, items = {[ODD] = 1}, coins = 0, xp = 500}},
        drop = {v = 1, since = 1795280000, kills = {[FRAY] = 190, [WOLF] = 20},
            loot = {obs = {[FRAY] = 90, [WOLF] = 20}, empty = {[FRAY] = 10, [WOLF] = 4}, hits = {[FRAY] = {[ITEM] = {5, 5}, [BOAR_ONLY] = {18, 20}}, [WOLF] = {[ITEM] = {6, 8}, [ONLY_WOLF] = {2, 2}}}},
            skin = {obs = {[WOLF] = 10}, hits = {[WOLF] = {[WOLF_SKIN] = {4, 4}}}}, loose = {[CHEST] = 3, [ODD] = 1}, group = 0, hidden = 0},
        mergedSessions = {'S1795280000-1'}, schema = 7}
    ns.Recorder.Recompute(farm)
    local other = {id = 2, name = 'Wolves elsewhere', zone = 'Elwynn Forest', map = 0, seconds = 600, killCount = 9, kills = {},
        npcs = {{id = WOLF, name = NAMES[WOLF], count = 9}}, seen = {}, spawns = {}, sightingCount = 0, walked = 0,
        mobLoot = {[WOLF] = {items = {[ITEM] = 2}, coins = 40}}, pool = {}, items = {[ITEM] = 2}, coins = 40, xp = 0,
        drop = {v = 1, kills = {[WOLF] = 9}, loot = {obs = {[WOLF] = 9}, empty = {}, hits = {[WOLF] = {[ITEM] = {2, 2}}}}, skin = {obs = {}, hits = {}}, loose = {}, group = 0, hidden = 0},
        schema = 7}
    NgcFarmDB.customFarms = {farm, other}; NgcFarmDB.customSchema = ns.Recorder.SCHEMA; NgcFarmDB.customNextID = 3
    NgcFarmCharDB.kills = {v = 1, since = 1, npc = {[WOLF] = 500, [FRAY] = 900}, recent = {}}
    return farm, other
end

test('removing a mob of a mixed farm: only its kills, loot, coins, points and observations go; the others, K and other farms stay', function()
    local Rec, K = ns.Recorder, ns.Kills
    login()
    local farm, other = savedMixed()
    local otherBefore, kBefore = dump(other), dump(NgcFarmCharDB.kills)
    assert(farm.items[ITEM] == 13 and farm.coins == 1250 and farm.xp == 500, 'sums before: ' .. tostring(farm.items[ITEM]))
    local shared = Rec.MyDrop(farm, ITEM)
    assert(shared.hits == 11 and shared.obs == 110 and shared.text == '10.0% (11/110)', shared.text)
    assert(Rec.MyDrop(farm, WOLF_SKIN).section == 'skin' and Rec.MyDrop(farm, WOLF_SKIN).text == '40.0% (4/10)')
    local before = Rec.Evaluate(farm, {fee = .05})
    assert(before.grade.key == 'gold' and before.routeKills == 210)
    local toasts0 = #toasts
    assert(Rec.RemoveMob(1, WOLF))
    -- Kills, points, sightings, observations.
    assert(farm.killCount == 190 and #farm.npcs == 1 and farm.npcs[1].id == FRAY and #farm.kills == 1)
    for _, p in ipairs(farm.spawns) do assert(p.id == FRAY, 'a wolf point is left') end
    assert(#farm.seen == 1 and farm.sightingCount == 30 and farm.seconds == 3600, 'time is never taken off')
    assert(farm.drop.kills[WOLF] == nil and farm.drop.loot.obs[WOLF] == nil and farm.drop.loot.hits[WOLF] == nil and farm.drop.skin.obs[WOLF] == nil)
    -- Loot by source: the shared item keeps the Frayfeathers' 5 (not 13, not 0); the wolf's own items go.
    assert(farm.items[ITEM] == 5 and farm.items[ONLY_WOLF] == nil and farm.items[WOLF_SKIN] == nil and farm.items[BOAR_ONLY] == 20)
    assert(farm.items[CHEST] == 3 and farm.items[ODD] == nil, 'a session with only Frayfeathers keeps its chest; a mixed one is set aside')
    assert(farm.coins == 950 and farm.xp == 0 and farm.uncertain.items[ODD] == 1 and farm.uncertain.xp == 500)
    assert(farm.drop.loose[CHEST] == 3 and farm.drop.loose[ODD] == nil)
    assert(farm.excluded[BOAR_ONLY], 'the item removed by hand stays removed')
    -- My drop: numerator and denominator of the mobs left only.
    local mine = Rec.MyDrop(farm, ITEM)
    assert(mine.hits == 5 and mine.obs == 90 and mine.text == '5.6% (5/90)' and mine.perNpc == nil, mine.text)
    assert(Rec.MyDrop(farm, WOLF_SKIN).text == '—' and Rec.MyDrop(farm, ONLY_WOLF).text == '—')
    -- Every view from the same sums.
    local row = Rec.Evaluate(farm, {fee = .05})
    assert(row.coins == 950 and row.total == row.coins + row.lootValue and math.abs(row.perHour - row.total) < 1e-6, 'coins, loot, total, gold/h')
    assert(row.killsPerHour == 190 and row.grade.key == 'silver' and #row.members == 1 and row.spawnCount == 1, 'kills/h, sample, mobs, map points')
    assert(row.lootValue < before.lootValue and row.total < before.total)
    assert(#toasts == toasts0, 'no sample notice from a removal')
    -- Nothing to bring it back; the mob is not blocked; others untouched.
    assert(farm.removedMobs == nil and farm.formerMobs[WOLF] == NAMES[WOLF])
    assert(dump(other) == otherBefore, 'the other farm with the same mob is not changed')
    assert(dump(NgcFarmCharDB.kills) == kBefore and K.Count(WOLF) == 500 and K.Count(FRAY) == 900, 'K counts identical')
    assert(not Rec.RemoveMob(1, WOLF), 'already gone')
end)

test('a removed mob killed again in the next session comes back with only the new kills and loot; reload and merging again add nothing', function()
    local Rec, K = ns.Recorder, ns.Kills
    login()
    local farm = savedMixed()
    assert(Rec.RemoveMob(1, WOLF))
    startRecording(1)
    killOf(FRAY)
    for _ = 1, 3 do killOf(WOLF, {{ITEM, 1}}) end
    see(WOLF)
    Rec:Tick(600)
    local draft = stop()
    assert(draft and keys(draft.npcs)[WOLF] == 3 and draft.killCount == 4, 'the session has its own wolf kills: ' .. tostring(draft and draft.killCount))
    local copy = {}
    for k, v in pairs(draft) do copy[k] = v end
    ns.SessionHUD:SummaryChoice(true)
    farm = Rec.Get(1)
    assert(keys(farm.npcs)[WOLF] == 3 and farm.killCount == 194, 'back with 3 kills, not 23: ' .. farm.killCount)
    assert(farm.items[ITEM] == 8 and farm.items[ONLY_WOLF] == nil and farm.items[WOLF_SKIN] == nil, 'only the new loot: ' .. tostring(farm.items[ITEM]))
    assert(farm.drop.loot.obs[WOLF] == 3 and farm.drop.loot.hits[WOLF][ITEM][1] == 3 and farm.drop.kills[WOLF] == 3 and farm.drop.skin.obs[WOLF] == nil)
    local mine = Rec.MyDrop(farm, ITEM)
    assert(mine.obs == 94 and mine.hits == 8, 'drop chance from the new observations only: ' .. mine.text)
    assert(farm.formerMobs == nil, 'on the farm again')
    assert(K.Count(WOLF) == 503, 'K counts every kill')
    local snapshot = dump(farm)
    -- Merging the same session again, or a /reload, adds nothing (session ids).
    local again, how = Rec.CommitChanges(copy)
    assert(how == 'already' and dump(Rec.Get(1)) == snapshot, 'merged once')
    reload()
    assert(dump(Rec.Get(1)) == snapshot, 'a reload rebuilds nothing')
    -- Seen only (nameplates), never killed: it does not come back.
    assert(Rec.RemoveMob(1, WOLF))
    startRecording(1)
    see(WOLF); see(WOLF, {target = true}); killOf(FRAY)
    local seenOnly = stop()
    assert(not keys(seenOnly.npcs)[WOLF] and not keys(seenOnly.seen)[WOLF])
    ns.SessionHUD:SummaryChoice(true)
    assert(not keys(Rec.Get(1).npcs)[WOLF] and Rec.Get(1).killCount == 192)
    assert(again ~= nil)
end)

test('active farm: a removed mob is followed again and comes back with its new kills; removal waits while the farm is recorded', function()
    local Rec, S, UI = ns.Recorder, ns.Session, nil
    local farm = savedTwo()
    login()
    assert(Rec.RemoveMob(1, WOLF) and farm.coins == 900)
    assert(S.ActivateFarm({key = 'c1', name = farm.name, npcs = {FRAY}}))
    -- While its session runs (or a session of it waits in the save window) nothing is removed.
    local ok, why = Rec.RemoveMob(1, FRAY)
    assert(ok == false and why == Rec.REMOVE_BUSY and keys(Rec.Get(1).npcs)[FRAY] == 100, 'blocked while active')
    assert(not Rec.RemoveNPC(Rec.Get(1), FRAY), 'the lower layer refuses as well')
    killOf(WOLF); killOf(APE)
    S.Finish()
    farm = Rec.Get(1)
    assert(keys(farm.npcs)[WOLF] == 1 and farm.killCount == 101 and farm.coins == 912, 'the wolf is back with one kill: ' .. farm.killCount)
    assert(not keys(farm.npcs)[APE])
    startRecording(1)
    assert(not Rec.RemoveMob(1, WOLF), 'blocked while the farm is continued')
    killOf(FRAY)
    stop()
    assert(NgcFarmDB.recordDraft and not Rec.RemoveMob(1, WOLF), 'blocked while its session waits to be saved')
    ns.SessionHUD:SummaryChoice(true)
    assert(Rec.RemoveMob(1, WOLF) and not keys(Rec.Get(1).npcs)[WOLF], 'allowed again')
    assert(UI == nil)
end)

test('removing the last mob leaves an empty farm that can be continued later', function()
    local Rec = ns.Recorder
    local farm = savedTwo()
    login()
    assert(Rec.RemoveMob(1, WOLF) and Rec.RemoveMob(1, FRAY))
    farm = Rec.Get(1)
    assert(farm and #farm.npcs == 0 and farm.killCount == 0 and next(farm.items) == nil and farm.coins == 0 and farm.seconds == 3600)
    assert(#farm.spawns == 0 and farm.drop.loot.obs[FRAY] == nil and #Rec.List() == 1, 'the farm is kept')
    local row = Rec.Evaluate(farm, {fee = .05})
    assert(row.total == 0 and row.killsPerHour == 0 and row.grade.key == 'poor' and #row.members == 0 and row.goldPerHour == 0)
    assert(Rec.MyDrop(farm, 769).text == '—')
    startRecording(1)
    killOf(FRAY, {{769, 1}})
    stop()
    ns.SessionHUD:SummaryChoice(true)
    farm = Rec.Get(1)
    assert(farm.killCount == 1 and keys(farm.npcs)[FRAY] == 1 and farm.items[769] == 1 and farm.seconds >= 3600, 'continued: ' .. farm.killCount)
end)

test('loot read at LOOT_READY (auto loot empties the window before LOOT_OPENED): its source is known, counted once', function()
    local Rec, S = ns.Recorder, ns.Session
    startRecording()
    local g = death(FRAY, 'yours')
    local slots = {{item = ITEM, n = 2, from = {g}}, {coins = 75, from = {g}}}
    function GetNumLootItems() return #slots end
    function GetLootSlotLink(i) return slots[i].item and ('|cffffffff|Hitem:' .. slots[i].item .. '::::::::60:::::|h[x]|h|r') or nil end
    function GetLootSlotType(i) return slots[i].coins and 2 or 1 end
    function GetLootSlotInfo(i) return nil, slots[i].coins and (slots[i].coins .. ' Copper') or 'x', slots[i].n end
    function GetLootSourceInfo(i) return g, slots[i].coins or slots[i].n end
    events('LOOT_READY')
    function GetNumLootItems() return 0 end                  -- auto loot took everything
    function GetLootSourceInfo() return nil end
    events('LOOT_OPENED')
    coreFrame.scripts.OnEvent(coreFrame, 'CHAT_MSG_LOOT', 'You receive loot: |cffffffff|Hitem:' .. ITEM .. '::::::::60:::::|h[x]|h|rx2.')
    coreFrame.scripts.OnEvent(coreFrame, 'CHAT_MSG_MONEY', 'You loot 75 Copper')
    events('LOOT_CLOSED')
    assert(#Rec.Current().kills == 1 and (S.Current().skins or 0) == 0, 'one kill, no Skinning window')
    local draft = stop()
    assert(draft.mobLoot[FRAY].items[ITEM] == 2 and draft.mobLoot[FRAY].coins == 75, 'attributed to the corpse')
    assert(draft.drop.loot.obs[FRAY] == 1 and draft.drop.loot.hits[FRAY][ITEM][1] == 1 and next(draft.pool) == nil, 'no loot without a source')
    assert(draft.items[ITEM] == 2 and draft.coins == 75)
end)

test('3.1 data: removed mobs and their Restore data migrate once; unclear loot is set aside, never subtracted again', function()
    local Rec = ns.Recorder
    -- Shaped like a real 3.1 farm: one mob left, four taken out (Restore entries; one estimated by kills).
    local SHORE, HUNTER, SCREAMER = 2368, 2369, 2370
    local farm = {id = 10, name = 'Daggerspine', zone = 'Hillsbrad Foothills', map = 0, seconds = 6016, killCount = 293, sessions = 7,
        kills = {{id = SHORE, name = 'Shorestalker', x = 1, y = 1}}, npcs = {{id = SHORE, name = 'Shorestalker', count = 293}},
        seen = {{id = SHORE, name = 'Shorestalker', count = 293}}, sightingCount = 293, spawns = {{id = SHORE, name = 'Shorestalker', x = 1, y = 1, kills = 293}},
        items = {[17057] = 102.3, [6308] = 21.07, [3770] = 12.74}, coins = 44060, xp = 0,
        mobLoot = {[SHORE] = {items = {[17057] = 17, [6308] = 11, [3770] = 1}, coins = 49}},
        drop = {v = 1, kills = {[SHORE] = 293}, loot = {obs = {[SHORE] = 230}, empty = {[SHORE] = 157}, hits = {[SHORE] = {[17057] = {17, 17}, [6308] = {8, 11}, [3770] = {1, 1}}}},
            skin = {obs = {}, hits = {}}, loose = {[17057] = 98, [3770] = 12}, group = 0, hidden = 0},
        removedMobs = {{key = HUNTER, name = 'Shorehunter', killCount = 17, kills = {}, items = {[17057] = 5}, mobLoot = {items = {[17057] = 5}, coins = 0}},
            {key = SCREAMER, name = 'Screamer', killCount = 6, kills = {}, items = {[17057] = 1.66}, coins = 730}},
        excluded = {[3770] = 1795000000}, mergedSessions = {'S1-1'}, schema = 6}
    local single = {id = 6, name = 'Frayfeather', seconds = 2271, killCount = 52, kills = {}, npcs = {{id = 5300, name = 'Frayfeather', count = 52}},
        items = {[4589] = 3, [5500] = 1}, coins = 120, xp = 0, mobLoot = {[5300] = {items = {[4589] = 3}, coins = 20}}, schema = 6}
    NgcFarmDB.customFarms = {single, farm}; NgcFarmDB.customSchema = 6
    NgcFarmCharDB.kills = {v = 1, since = 1, npc = {[HUNTER] = 71, [SCREAMER] = 28, [SHORE] = 300}, recent = {}}
    local kBefore = dump(NgcFarmCharDB.kills)
    Rec.List()                                                  -- loads and migrates
    assert(NgcFarmDB.customSchema == 7 and farm.schema == 7 and single.schema == 7)
    -- Only what was recorded per corpse of the mob left is counted; the rest may be the removed mobs'.
    assert(farm.items[17057] == 17 and farm.items[6308] == 11 and farm.items[3770] == 1 and farm.coins == 49, 'exact pieces: ' .. tostring(farm.items[17057]))
    for _, n in pairs(farm.items) do assert(n % 1 == 0, 'no estimated pieces left') end
    assert(math.abs(farm.uncertain.items[17057] - 85.3) < 1e-6 and math.abs(farm.uncertain.items[6308] - 10.07) < 1e-6 and farm.uncertain.coins == 44011)
    assert(farm.uncertain.reason == 'migration' and next(farm.pool) == nil and farm.drop.loose[17057] == nil)
    assert(farm.removedMobs == nil and farm.formerMobs[HUNTER] == 'Shorehunter' and farm.formerMobs[SCREAMER] == 'Screamer', 'no Restore data, not blocked')
    assert(farm.killCount == 293 and farm.seconds == 6016 and farm.drop.loot.obs[SHORE] == 230 and farm.excluded[3770], 'kills, time, observations, exclusions kept')
    -- A farm that never lost a mob keeps all of its loot.
    assert(single.items[4589] == 3 and single.items[5500] == 1 and single.coins == 120 and single.uncertain == nil and #single.pool == 1)
    assert(dump(NgcFarmCharDB.kills) == kBefore, 'K counts untouched')
    -- Twice: nothing is subtracted again (even if the schema numbers were lost).
    local once = dump(NgcFarmDB.customFarms)
    assert(Rec.MigrateLedger(farm) == nil and Rec.MigrateLedger(single) == nil)
    NgcFarmDB.customSchema = 6; farm.schema = 6; single.schema = 6
    Rec.List()
    farm.schema, single.schema = 7, 7
    assert(dump(NgcFarmDB.customFarms) == once, 'idempotent')
    -- The UI says what is not counted.
    local u = Rec.UncertainOf(farm)
    assert(u and u.coins == 44011 and u.pieces > 95)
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
