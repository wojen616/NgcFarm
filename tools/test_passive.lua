-- Passive tracking, the active farm and session boundaries (NgcFarm 2.17).
-- Run with any Lua 5.1-compatible interpreter or via test_passive.py. Mocked WoW APIs only:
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
    for _, name in ipairs({'ImportedPrices.lua', 'Prices.lua', 'SpotsExtra.lua', 'Recommendations.lua',
        'RouteData.lua', 'Routes.lua', 'Leveling.lua', 'History.lua', 'Recorder.lua', 'Tracker.lua', 'Kills.lua', 'Core.lua', 'Watch.lua',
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

test('passive tracking is on by default and collects kills, loot, coins, XP and time', function()
    local S = ns.Session
    assert(S.PassiveEnabled() and NgcFarmDB.passive == nil, 'on by default, nothing saved until changed')
    login()
    assert(S.IsPassive() and S.IsRunning() and S.Context() == 'passive', 'after login: passive')
    local f = hud()
    assert(find(f.context:GetText(), 'Passive') and find(f.state:GetText(), 'Passive'), f.context:GetText() .. ' / ' .. f.state:GetText())
    assert(not find(f.context:GetText(), 'Recording') and not f.farmShown, 'no recording, no farm lines')
    kill(113, {{769, 2}}); kill(113); kill(525)
    xp(250); clock = clock + 600
    local s, r = S.Current(), S.GetReport()
    assert(r.kills == 3 and s.npcKills[113] == 2 and s.npcKills[525] == 1, 'kills by NPC id')
    assert(s.items[769] == 2 and r.coins == 24 and r.xp == 150 and r.elapsed == 600 and r.passive)
    assert(NgcFarmDB.observed == nil or next(NgcFarmDB.observed) == nil, 'no drop observations per NPC from passive tracking')
    assert(ns.Kills.Count(113) == 2 and ns.Kills.Count(525) == 1, 'K counts go on')
    assert(not ns.MobMarkers:IsMarked(113) or not S.IsFarming(), 'no farm marks while passive')
    -- Logout: nothing archived, no farm made or changed.
    local farm = savedFarm(); NgcFarmDB.mapSpot = 'c1'
    kill(113)
    events('PLAYER_LOGOUT')
    assert(#ns.History.List() == 0, 'passive sessions are not archived')
    assert(farm.killCount == 100 and #ns.Recorder.List() == 1 and farm.drop.loot.obs[113] == 100, 'a matching farm is not changed')
end)

test('the option: off stops only passive tracking; on starts it again; saved in SavedVariables', function()
    local S = ns.Session
    login()
    kill(113)
    S.SetPassiveEnabled(false)
    assert(NgcFarmDB.passive == false and S.Current() == nil and S.Context() == 'idle')
    local f = hud()
    assert(find(f.context:GetText(), 'Passive tracking off'), f.context:GetText())
    kill(113)
    assert(S.Current() == nil and ns.Kills.Count(113) == 2, 'nothing collected, K counts go on')
    S.SetPassiveEnabled(true)
    assert(S.IsPassive() and S.GetReport().kills == 0, 'on: a new passive session')
    -- Off while a farm is active: the farm session goes on; after its Stop nothing starts.
    local farm = savedFarm()
    assert(S.ActivateFarm(farmKey(farm)))
    S.SetPassiveEnabled(false)
    kill(113)
    assert(S.ActiveFarm() and S.GetReport().kills == 1 and ns.Recorder.IsTracking(1), 'the farm session is not touched')
    S.Finish()
    assert(S.Current() == nil or S.Current().finished, 'off: no passive after Stop')
    assert(farm.killCount == 101)
    -- Off while recording: the recording goes on.
    NgcFarmDB.recording = true
    assert(ns.Recorder:Start())
    S.SetPassiveEnabled(true); S.SetPassiveEnabled(false)
    assert(ns.Recorder.IsRecording() and S.IsRunning(), 'recording untouched')
    -- Saved: a reload keeps it off.
    ns.Recorder:Stop(true, false, true)
    reload(); S = ns.Session
    assert(not S.PassiveEnabled() and not S.IsPassive())
end)

test('passive -> recording: a new session with zero counters; earlier passive data stays out', function()
    local S, Rec = ns.Session, ns.Recorder
    login(); NgcFarmDB.recording = true
    local f = hud()
    for _ = 1, 12 do kill(113, {{769, 1}}) end
    local passiveID = S.Current().id
    f.rec.scripts.OnClick()
    assert(Rec.IsRecording() and S.Current().id ~= passiveID and not S.IsPassive(), 'a new session')
    local r = S.GetReport()
    assert(r.kills == 0 and r.total == 0 and r.elapsed == 0 and next(S.Current().items) == nil, 'current counters at 0')
    ns.SessionHUD:Refresh()
    assert(find(f.context:GetText(), 'Recording') and find(f.state:GetText(), 'Running'), f.context:GetText())
    for _ = 1, 3 do kill(113, {{769, 1}}) end
    Rec:Tick(300)
    assert(S.GetReport().kills == 3 and #Rec.Current().kills == 3)
    f.rec.scripts.OnClick()                                  -- Stop: summary (draft), passive again
    local draft = NgcFarmDB.recordDraft
    assert(draft and draft.killCount == 3 and draft.items[769] == 3 and draft.drop.loot.obs[113] == 3, 'only the recording')
    assert(S.IsPassive() and S.GetReport().kills == 0, 'passive again with zero counters')
    assert(ns.SessionHUD.summary:IsShown() and ns.SessionHUD.summary.farm == draft, 'the summary is kept apart')
    assert(S.LastFinished().report.kills == 3, 'snapshot of the finished recording session')
end)

test('passive -> active farm: counters reset, 100 saved + 8 = 108 (not 120 or 116), merged once', function()
    local S, Rec = ns.Session, ns.Recorder
    login()
    local farm = savedFarm()
    for _ = 1, 12 do kill(113, {{769, 1}}) end                -- passive: 12 kills of the farm's mob
    local f = hud()
    local ok, how = S.ActivateFarm(farmKey(farm))
    assert(ok and how == 'started' and S.Context() == 'farm' and Rec.IsTracking(1) and not Rec.IsRecording())
    assert(NgcFarmDB.mapSpot == 'c1' and NgcFarmDB.activeFarm.key == 'c1')
    ns.SessionHUD:Refresh()
    assert(S.GetReport().kills == 0 and find(f.context:GetText(), 'Active farm:') and find(f.context:GetText(), 'Boars'))
    assert(find(f.farm1:GetText(), 'This session:') and find(f.farm1:GetText(), '0 kills') and find(f.farm2:GetText(), 'Farm total:') and find(f.farm2:GetText(), '100 kills'),
        f.farm1:GetText() .. ' / ' .. f.farm2:GetText())
    for i = 1, 8 do kill(113, i <= 2 and {{769, 1}} or nil) end
    kill(525, {{769, 1}}); kill(525)                         -- not the farm's mob: session only
    Rec:Tick(600)
    ns.SessionHUD:Refresh()
    assert(S.GetReport().kills == 10, 'the session counts every kill')
    assert(find(f.farm1:GetText(), '8 kills') and find(f.farm2:GetText(), '108 kills'), f.farm1:GetText() .. ' / ' .. f.farm2:GetText())
    local g, kills = Rec.LiveGrade()
    assert(kills == 108 and farm.killCount == 100, 'live 108, saved 100 until the session ends')
    assert(ns.Kills.Count(113) == 20 and ns.Kills.Count(525) == 2, 'K counts: every kill, unchanged rules')
    SlashCmdList.NGCFARM('stop')
    assert(farm.killCount == 108 and farm.npcs[1].count == 108 and farm.drop.loot.obs[113] == 108, 'merged once: ' .. farm.killCount)
    assert(farm.drop.loot.hits[113][769][1] == 22 and farm.items[769] == 22, 'drops of its own mobs only')
    local rate = Rec.DropRate(farm.drop, 769, 113, 'loot')
    assert(math.abs(rate.rate - 22 / 108) < 1e-9, 'drop chance from the summed raw counts')
    assert(farm.seconds == 3600 + 600 and farm.npcs[2] == nil and #farm.spawns == 1 and #farm.kills == 1, 'definition unchanged')
    assert(farm.coins == 1000 + 6 * 12, 'coins of its own corpses: ' .. farm.coins)
    assert(S.IsPassive() and NgcFarmDB.activeFarm == nil, 'Stop: passive again')
    -- Merged again by the same session id: nothing twice.
    local again, how2 = Rec.CommitChanges({continues = 1, sessionID = farm.mergedSessions[#farm.mergedSessions], killCount = 8})
    assert(how2 == 'already' and farm.killCount == 108)
end)

test('the active farm clicked again does not reset; viewing a farm does not activate it', function()
    local S = ns.Session
    login()
    local farm = savedFarm()
    NgcFarmDB.mapSpot = 'c1'                                 -- shown in the main window
    assert(S.IsPassive() and not S.ActiveFarm(), 'viewing is not activating')
    S.ActivateFarm(farmKey(farm))
    kill(113); kill(113)
    local id = S.Current().id
    local ok, how = S.ActivateFarm(farmKey(farm))
    assert(ok and how == 'already' and S.Current().id == id and S.GetReport().kills == 2, 'no reset')
end)

test('Reset clears only the current counters; switching farms merges the first and starts at 0', function()
    local S, Rec = ns.Session, ns.Recorder
    login()
    local farm = savedFarm()
    local other = {id = 2, name = 'Wolves', killCount = 10, kills = {}, npcs = {{id = 525, name = 'Mangy Wolf', count = 10}}, seconds = 600,
        items = {}, coins = 0, xp = 0, spawns = {}, seen = {}, schema = 3, mergedSessions = {}}
    table.insert(NgcFarmDB.customFarms, other)
    S.ActivateFarm(farmKey(farm))
    kill(113); kill(113); kill(113); Rec:Tick(120)
    S.Reset()
    assert(S.ActiveFarm().key == 'c1' and S.GetReport().kills == 0, 'Reset: same farm, zero counters')
    assert(farm.killCount == 103 and ns.Kills.Count(113) == 3, 'saved stats and K counts kept')
    kill(113)
    S.ActivateFarm({key = 'c2', name = 'Wolves', npcs = {525}})
    assert(farm.killCount == 104 and S.GetReport().kills == 0 and Rec.IsTracking(2), 'switch: the first merged, a new session')
    kill(113); kill(525)
    S.Finish()
    assert(farm.killCount == 104 and other.killCount == 11, 'each kill to one farm only, by its own mobs')
    assert(#ns.History.List() == 3, 'three farm sessions in the history')
end)

test('/reload with an active farm: nothing lost, nothing twice; corpses from before are no new kills', function()
    local S, Rec = ns.Session, ns.Recorder
    login()
    local farm = savedFarm()
    S.ActivateFarm(farmKey(farm))
    kill(113, {{769, 1}}); kill(113)
    local lying = die(113)                                   -- killed, not looted yet
    Rec:Tick(300)
    reload(); S, Rec = ns.Session, ns.Recorder
    farm = Rec.Get(1)
    assert(farm.killCount == 103 and farm.seconds == 3900, 'merged at logout: ' .. farm.killCount)
    assert(S.ActiveFarm() and S.ActiveFarm().key == 'c1' and Rec.IsTracking(1) and S.GetReport().kills == 0, 'active again, new session')
    window({{item = 769, n = 1, from = {lying}}})            -- the corpse from before the reload
    assert(#Rec.Current().kills == 0 and next(Rec.Current().corpses) == nil and S.GetReport().kills == 0, 'not a kill of the new session')
    reload(); S, Rec = ns.Session, ns.Recorder
    farm = Rec.Get(1)
    assert(farm.killCount == 103 and farm.drop.loot.obs[113] == 102, 'a second reload adds nothing: ' .. farm.drop.loot.obs[113])
    -- The last session id is remembered: merging it again adds nothing.
    local last = farm.mergedSessions[#farm.mergedSessions]
    assert(select(2, Rec.CommitChanges({continues = 1, sessionID = last, killCount = 5})) == 'already' and farm.killCount == 103)
end)

test('late loot of a kill from the previous session stays out of the farm; unknown sources are not guessed', function()
    local S, Rec = ns.Session, ns.Recorder
    login()
    local farm = savedFarm()
    local before = die(113)                                  -- passive kill
    S.ActivateFarm(farmKey(farm))
    window({{item = 769, n = 1, from = {before}}})           -- looted after activating
    local s = S.Current()
    assert(s.kills == 0 and #Rec.Current().kills == 0 and next(Rec.Current().corpses) == nil, 'no kill, no observation')
    assert(s.items[769] == 1, 'received now: in this session\'s earnings')
    -- A loot window without a readable source while the farm is active: no kill is guessed.
    function issecretvalue(v) return v == 'secret' end
    units.target = {name = 'Stonetusk Boar', level = 6, dead = true}; guids.target = 'secret'
    window({{item = 769, n = 1, from = {'secret'}}})
    issecretvalue = nil; units.target = nil; guids.target = nil
    assert(#Rec.Current().kills == 0, 'unverified loot is not attributed')
    kill(113, {{769, 1}})
    S.Finish()
    assert(farm.killCount == 101 and farm.drop.loot.obs[113] == 101 and farm.drop.loot.hits[113][769][1] == 21 and farm.items[769] == 21)
end)

test('cancelling (discarding) a recording leaves the saved farm and earlier data as they were', function()
    local S, Rec = ns.Session, ns.Recorder
    login(); NgcFarmDB.recording = true
    local farm = savedFarm()
    local f = hud()
    S.ActivateFarm(farmKey(farm))
    kill(113)
    assert(Rec:Start(1))                                      -- Continue recording: the active farm's session ends first
    assert(farm.killCount == 101 and Rec.IsRecording() and S.GetReport().kills == 0)
    kill(113); kill(113)
    f.stop.scripts.OnClick()
    local d = ns.SessionHUD.summary
    assert(d:IsShown() and S.IsPassive())
    d.discard.scripts.OnClick(); d.discard.scripts.OnClick()
    assert(farm.killCount == 101 and NgcFarmDB.recordDraft == nil and farm.drop.loot.obs[113] == 101, 'nothing of the discarded recording')
end)

test('item exclusions stay; K counts are separate; no historical grade-up notice', function()
    local S, Rec = ns.Session, ns.Recorder
    login()
    local farm = savedFarm(149, 3600)                         -- Silver; Gold needs 150 kills and 45 min
    Rec.SetExcluded(1, 769, true)
    S.ActivateFarm(farmKey(farm))
    assert(#toasts == 0, 'choosing the farm shows no notice')
    kill(113, {{769, 1}})
    assert(#toasts == 1 and toasts[1] == 'gold', 'a real step up: one notice')
    kill(113)
    assert(#toasts == 1)
    reload(); S, Rec = ns.Session, ns.Recorder
    assert(#toasts == 0 and Rec.IsTracking(1), 'after a reload: nothing replayed')
    farm = Rec.Get(1)
    assert(farm.excluded[769] and farm.items[769] == 21, 'a new drop feeds the raw counts, the item stays off the list')
    assert(ns.Kills.Count(113) == 2)
    S.Finish(); S.Finish()
    assert(#toasts == 0 and farm.killCount == 151)
end)

test('a database farm: its own NPC kills this session, your drop data as the farm total; passive writes none', function()
    local S = ns.Session
    login()
    kill(113)
    assert(NgcFarmDB.observed == nil or NgcFarmDB.observed[113] == nil)
    S.ActivateFarm({key = 113, name = 'Stonetusk Boar', npcs = {113}})
    local f = hud()
    kill(113); kill(113); kill(525)
    ns.SessionHUD:Refresh()
    assert(S.GetReport().kills == 3 and NgcFarmDB.observed[113].kills == 2, 'farming session: observations as before')
    assert(find(f.farm1:GetText(), '2 farm kills') and find(f.farm1:GetText(), '3 in all') and find(f.farm2:GetText(), '2 looted kills'),
        f.farm1:GetText() .. ' / ' .. f.farm2:GetText())
    assert(#ns.Recorder.List() == 0 and not ns.Recorder.IsTracking(), 'no custom farm made')
    S.Finish()
    assert(S.IsPassive() and ns.Session.LastFinished().farm == 'Stonetusk Boar')
    kill(113)
    assert(NgcFarmDB.observed[113].kills == 2, 'passive again: no observations')
end)

test('bounded memory and no extra health events while passive', function()
    local T = ns.Tracker
    login()
    for i = 1, T.MAX_GUIDS + 50 do T.Remember(T._seen(), 'Creature-0-1-2-3-113-' .. i, clock) end
    assert(T.GUIDCount('seen') <= T.MAX_GUIDS, 'GUIDs kept: ' .. T.GUIDCount('seen'))
    T.UpdateHealthEvents()
    assert(not T._events.events.UNIT_HEALTH, 'passive out of combat: UNIT_HEALTH not listened to')
    ns.Session.Start(true); T.UpdateHealthEvents()
    assert(T._events.events.UNIT_HEALTH, 'a farming session listens as before')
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
