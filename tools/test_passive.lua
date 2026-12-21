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

test('passive -> recording: Rec asks first; a new recording starts at zero; the passive data wait and go on after it', function()
    local S, Rec = ns.Session, ns.Recorder
    login(); NgcFarmDB.recording = true
    local f = hud()
    for _ = 1, 12 do kill(113, {{769, 1}}) end
    local passiveID = S.Current().id
    f.rec.scripts.OnClick()
    local p = ns.SessionHUD.choice
    assert(p:IsShown() and not Rec.IsRecording() and S.Current().id == passiveID, 'Rec in passive mode opens the choice, nothing starts')
    assert(p.title:GetText() == 'Record a farm' and p.new:GetText() == 'Start new recording' and p.recent:GetText() == 'Save recent location' and p.cancel:GetText() == 'Cancel')
    p.new.scripts.OnClick()
    assert(Rec.IsRecording() and S.Current().id ~= passiveID and not S.IsPassive(), 'a new session')
    local r = S.GetReport()
    assert(r.kills == 0 and r.total == 0 and r.elapsed == 0 and next(S.Current().items) == nil, 'current counters at 0')
    ns.SessionHUD:Refresh()
    assert(find(f.context:GetText(), 'Recording') and find(f.state:GetText(), 'Running'), f.context:GetText())
    assert(not f.passiveReset:IsShown(), 'no R while recording')
    for _ = 1, 3 do kill(113, {{769, 1}}) end
    Rec:Tick(300)
    assert(S.GetReport().kills == 3 and #Rec.Current().kills == 3)
    f.rec.scripts.OnClick()                                  -- Stop: summary (draft), passive again
    local draft = NgcFarmDB.recordDraft
    assert(draft and draft.killCount == 3 and draft.items[769] == 3 and draft.drop.loot.obs[113] == 3, 'only the recording: nothing imported')
    assert(S.IsPassive() and S.Current().id == passiveID and S.GetReport().kills == 12, 'the same passive session goes on: ' .. S.GetReport().kills)
    assert(S.Current().items[769] == 12, 'the recording is not added to the passive totals')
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
    local farm = savedFarm(199, 3600)                         -- Silver; Gold needs 200 kills and 30 min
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
    assert(#toasts == 0 and farm.killCount == 201)
end)

-- 2.20: lower thresholds. The grade is never stored: saved farms are graded from their own kills and
-- time, and loading, choosing a farm or a /reload never replays a grade-up.
test('2.20 thresholds: saved farms regraded from their kills and time; no notice on login, choosing, /reload', function()
    local S, Rec = ns.Session, ns.Recorder
    for _, c in ipairs({{25, 360, 'bronze'}, {19, 3600, 'poor'}, {20, 299, 'poor'}, {20, 300, 'bronze'}, {100, 600, 'bronze'},
            {100, 900, 'silver'}, {160, 3000, 'silver'}, {200, 1800, 'gold'}}) do
        local farm = savedFarm(c[1], c[2])
        local grade = Rec.Evaluate(farm, {}).grade.key
        assert(grade == c[3], string.format('%d kills, %d s: %s, expected %s', c[1], c[2], grade, c[3]))
        assert(farm.killCount == c[1] and farm.seconds == c[2] and farm.grade == nil, 'saved data unchanged, no grade stored')
    end
    -- Saved before 2.20 as Gold (160 kills, 50 min; Gold needed 150 & 45): Silver now (Gold needs 200 kills).
    local farm = savedFarm(160, 3000)
    login()
    assert(#toasts == 0, 'login: nothing')
    local f = hud(); ns.SessionHUD:Refresh()
    S.ActivateFarm(farmKey(farm)); ns.SessionHUD:Refresh()
    assert(#toasts == 0 and Rec.IsTracking(1), 'choosing the farm: nothing')
    assert(find(f.brand:GetText(), 'grade_silver.tga'), f.brand:GetText())
    reload(); S, Rec = ns.Session, ns.Recorder
    assert(#toasts == 0 and Rec.IsTracking(1), '/reload: nothing replayed')
    for _ = 1, 39 do kill(113) end
    assert(#toasts == 0, '199 kills: still Silver')
    kill(113)
    assert(#toasts == 1 and toasts[1] == 'gold', '200 kills and 50 min: one real step up')
    reload(); S, Rec = ns.Session, ns.Recorder
    kill(113)
    assert(#toasts == 0, 'after a /reload the new grade is the start: nothing again')
    S.Finish(); S.Finish()
    assert(#toasts == 0 and Rec.Get(1).killCount == 201 and Rec.Evaluate(Rec.Get(1), {}).grade.key == 'gold')
end)

test('3.0: a generator farm cannot be made active; sessions write no drop data per NPC', function()
    local S = ns.Session
    login()
    kill(113)
    assert(NgcFarmDB.observed == nil or NgcFarmDB.observed[113] == nil)
    local ok = S.ActivateFarm({key = 113, name = 'Stonetusk Boar', npcs = {113}})
    assert(not ok and S.IsPassive(), 'refused: only your own farms (c<id>) can be active')
    S.Start(true)
    local f = hud()
    kill(113); kill(113); kill(525)
    ns.SessionHUD:Refresh()
    assert(S.GetReport().kills == 3 and NgcFarmDB.observed == nil, 'a session counts its kills; no drop data per NPC')
    assert(f.farm1:GetText() == '' and not f.farmShown, 'no farm lines for a plain session')
    assert(#ns.Recorder.List() == 0 and not ns.Recorder.IsTracking(), 'no farm made')
    S.Finish()
    assert(S.IsPassive())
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

-- ---------------------------------------------------------------- 2.19: locations, Rec, R
local function move(sub, map)
    subZone = sub
    if map then mapID = map end
    events('ZONE_CHANGED')
end
local function segs() return ns.Session.PassiveSession().segments end
local function choiceOf(f) f.rec.scripts.OnClick(); return ns.SessionHUD.choice end
local function tipOf(owner)
    GameTooltip.lines = {}
    owner.scripts.OnEnter(owner)
    return tostring(GameTooltip.text) .. '\n' .. table.concat(GameTooltip.lines or {}, '\n')
end

test('locations: several subzones never reset the totals; each visit is its own segment; blips and loading screens keep it', function()
    local S, P = ns.Session, ns.Passive
    login()
    local s = S.Current()
    assert(#segs() == 1 and segs()[1].subzone == 'Goldshire' and segs()[1].uiMap == 1429, 'first location')
    kill(113, {{769, 1}}); clock = clock + 120
    move('Fargodeep Mine')
    kill(525); kill(525); clock = clock + 60
    move('Goldshire')                                         -- back: a new segment, not merged
    kill(113); clock = clock + 30
    local r = S.GetReport()
    assert(r.kills == 4 and s.npcKills[113] == 2 and s.npcKills[525] == 2 and r.elapsed == 210, 'totals go on: ' .. r.kills .. ' / ' .. r.elapsed)
    assert(#segs() == 3, 'three visits: ' .. #segs())
    local a, b, c = segs()[1], segs()[2], segs()[3]
    assert(a.key ~= b.key and a.key == c.key and a.id ~= c.id, 'the same place again is a new segment')
    assert(P.Kills(a) == 1 and P.Kills(b) == 2 and P.Kills(c) == 1)
    assert(a.seconds == 120 and b.seconds == 60 and P.Seconds(c) == 30, 'active time per stay')
    assert(a.endedAt and b.endedAt and not c.endedAt and s.curSeg == c.id)
    assert(a.items[769] == 1 and a.mobLoot[113].items[769] == 1 and a.drop.loot.obs[113] == 1, 'loot where it was killed')
    -- The same event again, a moment without a subzone name, a loading screen without a map: nothing changes.
    events('ZONE_CHANGED'); move(nil); move('Goldshire')
    mapID = nil; events('ZONE_CHANGED_NEW_AREA'); events('PLAYER_ENTERING_WORLD'); mapID = 1429; events('ZONE_CHANGED')
    assert(#segs() == 3 and s.curSeg == c.id, 'blips keep the segment: ' .. #segs())
    -- Another map without a subzone name: the map is the location (explicit fallback), never the name alone.
    move(nil, 1433); kill(6)
    local d = segs()[4]
    assert(d.uiMap == 1433 and d.subzone == nil and d.key == '1433:' and P.Label(d) == 'Elwynn Forest')
    -- Loot of a corpse killed in one place and opened in the next belongs where it was killed.
    move('Goldshire', 1429)
    local g = die(113)
    move('Lion\'s Pride Inn')
    window({{item = 769, n = 2, from = {g}}})
    local here, there = segs()[#segs()], segs()[#segs() - 1]
    assert(there.mobLoot[113].items[769] == 2 and there.drop.loot.obs[113] == 1 and here.mobLoot[113] == nil, 'the kill\'s location')
    assert(S.Current().kills == 6 and ns.Kills.Count(113) == 3, 'K counts unchanged by locations')
end)

test('bounded history of locations: the oldest go, totals stay; idle time is not active time of the location (3.6.1: the session clock keeps it)', function()
    local S, P = ns.Session, ns.Passive
    login()
    for i = 1, P.MAX_SEGMENTS + 6 do move('Sub ' .. i); kill(113); clock = clock + 10 end
    move('Empty 1'); move('Empty 2')                         -- stays without anything are not kept
    assert(#segs() <= P.MAX_SEGMENTS, 'kept: ' .. #segs())
    assert(S.GetReport().kills == P.MAX_SEGMENTS + 6 and S.Current().npcKills[113] == P.MAX_SEGMENTS + 6, 'totals keep every kill')
    -- Idle: the minutes are not active time of the location (its farm snapshot keeps active time),
    -- but the passive session is never paused: its clock (GP/H) keeps them (3.6.1).
    move('Idle place'); kill(113)
    local g = segs()[#segs()]
    ns.Watch.CheckIdle(clock)                                 -- (sees the kill: active now)
    local before = S.GetReport().elapsed
    clock = clock + 400
    assert(ns.Watch.CheckIdle(clock) and S.IsRunning() and not S.IsPaused() and S.Current().idle, 'idle, not paused')
    assert(S.GetReport().elapsed == before + 400, 'the session clock keeps the idle time')
    assert(P.Seconds(g) == 0 and not g.runFrom, 'idle time taken off the location: ' .. P.Seconds(g))
    assert(not ns.Watch.CheckIdle(clock + 5) and P.Seconds(g) == 0, 'once')
    ns.Watch.OnCombat(clock)
    clock = clock + 20
    assert(S.IsRunning() and not S.Current().idle and P.Seconds(g) == 20, 'active again: ' .. P.Seconds(g))
end)

test('Rec: the choice shows the recent location; Cancel changes nothing; disabled without kills', function()
    local S = ns.Session
    login(); NgcFarmDB.recording = true
    local f = hud()
    local p = choiceOf(f)
    assert(p:IsShown() and not p.recent.enabled and find(p.recentInfo:GetText(), 'No recent kills'), 'nothing to save yet: ' .. p.recentInfo:GetText())
    assert(find(tipOf(p.recent), 'No recent kills'), 'the reason in its tooltip')
    assert(not p.cont:IsShown() and not p.sub:IsShown(), 'no saved farm here: no Continue farm')
    p.cancel.scripts.OnClick()
    kill(113, {{769, 1}}); kill(113); clock = clock + 90
    local before = S.GetReport().kills
    p = choiceOf(f)
    assert(p.recent.enabled and find(p.recentInfo:GetText(), 'Goldshire, Elwynn Forest'), p.recentInfo:GetText())
    assert(find(p.recentSub:GetText(), '2 kills') and find(p.recentSub:GetText(), '1:30 active') and find(p.recentSub:GetText(), 'since'), p.recentSub:GetText())
    p.cancel.scripts.OnClick()
    assert(not p:IsShown() and S.IsPassive() and S.GetReport().kills == before and not ns.Recorder.IsRecording() and #ns.Recorder.List() == 0)
    assert(not segs()[1].frozen and NgcFarmDB.recordDraft == nil, 'nothing frozen or drafted')
    assert(find(tipOf(f.rec), 'Record a new farm or save recent activity.'))
end)

test('Save recent location: current segment, or the last finished one with kills; real sample data; Save once', function()
    local S, Rec, P = ns.Session, ns.Recorder, ns.Passive
    login(); NgcFarmDB.recording = true
    local f = hud()
    move('Fargodeep Mine'); kill(525); clock = clock + 50        -- an earlier place
    move('Goldshire')
    for i = 1, 6 do kill(113, i <= 2 and {{769, 1}} or nil) end
    kill(6, {{2589, 1}})
    clock = clock + 300
    move('Lion\'s Pride Inn')                                   -- left; no kills here yet
    clock = clock + 100
    local p = choiceOf(f)
    assert(find(p.recentInfo:GetText(), 'Goldshire') and find(p.recentSub:GetText(), '7 kills') and find(p.recentSub:GetText(), '5:00 active'),
        p.recentInfo:GetText() .. ' / ' .. p.recentSub:GetText())
    p.recent.scripts.OnClick()
    local d = ns.SessionHUD.summary
    local draft = d.farm
    assert(d:IsShown() and not p:IsShown() and draft.fromPassive and NgcFarmDB.recordDraft == draft, 'summary of a snapshot')
    assert(draft.killCount == 7 and draft.npcs[1].id == 113 and draft.npcs[1].count == 6 and draft.npcs[2].count == 1, 'kills per NPC')
    assert(draft.seconds == 300, 'the location\'s active time only: ' .. draft.seconds)
    assert(draft.items[769] == 2 and draft.items[2589] == 1 and draft.coins == 4 * 12, 'loot and coins of its corpses')
    assert(draft.drop.loot.obs[113] == 6 and draft.drop.loot.hits[113][769][1] == 2 and draft.drop.kills[113] == 6, 'raw drop counts')
    assert(#draft.kills == 7 and #draft.spawns >= 1 and draft.uiMap == 1429 and draft.subzone == 'Goldshire', 'positions and place')
    assert(d.save:GetText() == 'Save' and d.discard:GetText() == 'Cancel' and not d.later:IsShown(), 'Save / Cancel')
    assert(find(d.statsLabel:GetText(), 'RECENT LOCATION') and find(d.stats:GetText(), 'Goldshire, Elwynn Forest') and find(d.stats:GetText(), '7 kills'), d.stats:GetText())
    assert(find(d.grade:GetText(), 'Poor sample') and find(d.gradeNote:GetText(), 'Bronze needs 20 kills and 5 min.'),
        'sample tier shown: 7 kills, 5:00 is under Bronze: ' .. d.grade:GetText() .. ' / ' .. d.gradeNote:GetText())
    ns.SessionHUD:Refresh()
    assert(not f.passiveReset.enabled and find(tipOf(f.passiveReset), 'Finish or close the farm summary first.'), 'R blocked')
    -- Double click Save: one farm.
    d.name:SetText('Goldshire boars')
    local source = draft.fromPassive
    d.save.scripts.OnClick(); d.save.scripts.OnClick()
    local farm = Rec.List()[1]
    assert(#Rec.List() == 1 and farm.name == 'Goldshire boars' and farm.killCount == 7 and farm.seconds == 300 and farm.id, 'one farm')
    assert(farm.fromPassive == nil and NgcFarmDB.recordDraft == nil and farm.mergedSessions[1] == draft.sessionID)
    assert(#ns.History.List() == 0 and (NgcFarmDB.observed == nil or next(NgcFarmDB.observed) == nil), 'no history entry, no drop data per NPC')
    local g = P.Find(S.PassiveSession(), source.segment)
    assert(g.savedAs == farm.id and not g.frozen, 'the segment is marked')
    -- Nothing to save twice: the next offer is the older place, and the saved one never comes back.
    local next1 = S.RecentLocation()
    assert(next1 and next1.subzone == 'Fargodeep Mine', 'the last finished one with kills')
    assert(Rec.Commit(P.BuildFarm(S.PassiveSession(), g)) == farm and #Rec.List() == 1, 'the same snapshot id is never stored twice')
    assert(S.GetReport().kills == 8 and ns.Kills.Count(113) == 6, 'saving changes no session total or K count')
end)

test('the snapshot is stable; later events are a later increment; Cancel offers it again', function()
    local S, Rec, P = ns.Session, ns.Recorder, ns.Passive
    login(); NgcFarmDB.recording = true
    local f = hud()
    for _ = 1, 4 do kill(113, {{769, 1}}) end
    clock = clock + 60
    local p = choiceOf(f); p.recent.scripts.OnClick()
    local d = ns.SessionHUD.summary
    local draft = d.farm
    local id = draft.fromPassive.segment
    -- Fighting on while the summary is open: the summary stays as it was.
    kill(113, {{769, 1}}); kill(113); clock = clock + 30
    assert(draft.killCount == 4 and draft.items[769] == 4 and draft.seconds == 60, 'snapshot unchanged')
    local cur = P.Current(S.Current())
    assert(cur.id ~= id and cur.cont == id and P.Kills(cur) == 2, 'the stay goes on in a new segment')
    -- Editing the summary changes only the draft.
    ns.SessionHUD:SummaryRemove(113)
    assert(draft.killCount == 0 and P.Kills(P.Find(S.PassiveSession(), id)) == 4, 'the source keeps its kills')
    -- Cancel: nothing saved; the place comes back whole (joined with what came after).
    d.discard.scripts.OnClick()
    assert(not d:IsShown() and NgcFarmDB.recordDraft == nil and #Rec.List() == 0, 'one click: nothing saved')
    local g = P.Find(S.PassiveSession(), id)
    assert(not g.frozen and S.Current().curSeg == id and P.Kills(g) == 6 and P.Seconds(g) == 90, 'joined again: ' .. P.Kills(g))
    -- Saved, then more kills here: only those are offered next (the increment).
    p = choiceOf(f); p.recent.scripts.OnClick()
    assert(d.farm.killCount == 6)
    d.save.scripts.OnClick()
    kill(113); kill(113); kill(113)
    local inc = S.RecentLocation()
    assert(inc and P.Kills(inc) == 3 and inc.cont == id, 'the later increment: ' .. (inc and P.Kills(inc) or 0))
    p = choiceOf(f); p.recent.scripts.OnClick()
    assert(d.farm.killCount == 3 and d.farm.sessionID ~= Rec.List()[1].mergedSessions[1])
    d.discard.scripts.OnClick()
end)

test('removing mobs and items before saving: kills and loot recalculated, time kept, sources untouched', function()
    local S, Rec, P = ns.Session, ns.Recorder, ns.Passive
    login(); NgcFarmDB.recording = true
    local f = hud()
    for i = 1, 5 do kill(113, {{769, 1}}) end
    for i = 1, 3 do kill(525, {{2318, 2}}) end
    clock = clock + 600
    local p = choiceOf(f); p.recent.scripts.OnClick()
    local d = ns.SessionHUD.summary
    local draft = d.farm
    assert(draft.killCount == 8 and draft.items[2318] == 6)
    ns.SessionHUD:SummaryRemove(525)
    assert(draft.killCount == 5 and draft.items[2318] == nil and draft.items[769] == 5 and draft.seconds == 600, 'exact loot of the mob out, time kept')
    assert(draft.drop.loot.obs[525] == nil and draft.drop.kills[525] == nil and draft.npcs[2] == nil)
    ns.SessionHUD:SummaryExclude(769, true)
    assert(Rec.IsExcluded(draft, 769) and draft.items[769] == 5, 'an item off the list, its statistics kept')
    local source = draft.fromPassive
    d.save.scripts.OnClick()
    local farm = Rec.List()[1]
    assert(farm.killCount == 5 and farm.excluded[769] and farm.seconds == 600 and farm.removedMobs == nil)
    assert(farm.items[2318] == nil and farm.items[769] == 5 and farm.mobLoot[525] == nil, 'the removed mob\'s loot is not on the farm')
    local g = P.Find(S.PassiveSession(), source.segment)
    assert(P.Kills(g) == 8 and g.mobLoot[525].items[2318] == 6, 'the passive data are not changed')
    assert(S.GetReport().kills == 8 and ns.Kills.Count(525) == 3, 'session totals and K counts kept')
    -- Later in the farm's details: removing a mob there changes only that farm (3.2: no Restore).
    assert(Rec.RemoveNPC(farm, 113) and farm.killCount == 0 and P.Kills(g) == 8)
    assert(#farm.npcs == 0 and next(farm.items) == nil and (farm.coins or 0) == 0 and farm.seconds == 600, 'an empty farm, its time kept')
    assert(Rec.Get(farm.id) == farm, 'the farm itself is not deleted')
    assert(ns.Kills.Count(525) == 3 and ns.Kills.Count(113) == 5, 'K counts never touched')

end)

test('R: passive only, in the header beside Rec, confirm or cancel; resets only the current passive session', function()
    local S, Rec, HUD = ns.Session, ns.Recorder, ns.SessionHUD
    login(); NgcFarmDB.recording = true
    local f = hud()
    local farm = savedFarm(); farm.map = 5                      -- a saved farm (elsewhere)
    NgcFarmDB.excludedItems = {[769] = true}
    assert(f.passiveReset:IsShown() and f.passiveReset.text == 'R', 'shown in passive mode')
    assert(f.passiveReset.point[1] == 'RIGHT' and f.passiveReset.point[2] == f.rec and f.passiveReset.point[4] == -HUD.R_OFFSET, 'beside Rec')
    local tip = tipOf(f.passiveReset)
    assert(find(tip, 'Reset passive session.') and find(tip, 'Saved farms and lifetime kills remain.'), tip)
    for _ = 1, 5 do kill(113, {{769, 1}}) end
    xp(400); clock = clock + 300
    local old = S.Current()
    local h = f.height
    -- Cancel: nothing changes.
    f.passiveReset.scripts.OnClick()
    local c = HUD.confirm
    assert(c:IsShown() and c.title:GetText() == 'Reset passive session?' and c.text:GetText() == 'Current counters and recent-location data will be cleared.')
    assert(c.reset:GetText() == 'Reset' and c.cancel:GetText() == 'Cancel')
    c.cancel.scripts.OnClick()
    assert(not c:IsShown() and S.Current() == old and S.GetReport().kills == 5, 'cancel keeps the session')
    -- Reset (double click: once).
    f.passiveReset.scripts.OnClick()
    c.reset.scripts.OnClick(); c.reset.scripts.OnClick()
    local s = S.Current()
    local r = S.GetReport()
    assert(S.IsPassive() and s ~= old and s.id ~= old.id and old.finished, 'a new passive session')
    assert(r.kills == 0 and r.total == 0 and r.coins == 0 and r.xp == 0 and r.elapsed == 0 and next(s.items) == nil, 'counters cleared')
    assert(#segs() == 1 and segs()[1].subzone == 'Goldshire' and segs()[1].id:find(s.id, 1, true) == 1, 'a new location of the new session')
    assert(S.RecentLocation() == nil, 'no location from before the reset')
    local resets = 0
    for _, m in ipairs(messages) do if find(m, 'passive session reset') then resets = resets + 1 end end
    assert(resets == 1, 'reset once')
    assert(ns.Kills.Count(113) == 5 and #Rec.List() == 1 and farm.killCount == 100 and farm.drop.loot.obs[113] == 100, 'K counts and saved farms remain')
    assert(NgcFarmDB.recording == true and NgcFarmDB.passive ~= false and NgcFarmDB.excludedItems[769], 'settings remain')
    ns.SessionHUD:Refresh()
    assert(f.height == h, 'the window keeps its size')
    -- Collected again at once.
    kill(113)
    assert(S.GetReport().kills == 1 and S.RecentLocation() ~= nil and ns.Passive.Kills(S.RecentLocation()) == 1)
    -- Hidden in other modes.
    S.Start(true); HUD:Refresh()
    assert(not f.passiveReset:IsShown(), 'not in a session')
    S.Finish(); HUD:Refresh()
    assert(f.passiveReset:IsShown())
end)

test('R and an open summary; a mode change under an open confirmation; late loot and timers after a reset', function()
    local S, Rec, HUD, P = ns.Session, ns.Recorder, ns.SessionHUD, ns.Passive
    login(); NgcFarmDB.recording = true
    local f = hud()
    for _ = 1, 3 do kill(113, {{769, 1}}) end
    local p = choiceOf(f); p.recent.scripts.OnClick()
    HUD:Refresh()
    assert(not f.passiveReset.enabled, 'R blocked while the summary is open')
    local ok, why = S.ResetPassive(S.Current().id)
    assert(not ok and why == 'summary' and S.GetReport().kills == 3, 'never silently: ' .. tostring(why))
    assert(not HUD:PassiveResetClick() and not (HUD.confirm and HUD.confirm:IsShown()))
    HUD.summary.save.scripts.OnClick()
    local farm = Rec.List()[1]
    HUD:Refresh()
    assert(f.passiveReset.enabled, 'free again after Save')
    -- The confirmation is for one passive session: a session started meanwhile is never reset by it.
    f.passiveReset.scripts.OnClick()
    local c = HUD.confirm
    local id = c.sessionID
    S.Start(true)
    local session = S.Current()
    c.reset.scripts.OnClick()
    assert(S.Current() == session and not S.IsPassive() and not session.finished, 'the new session is untouched')
    S.Finish()
    f.passiveReset.scripts.OnClick()
    S.Start(true); HUD:Refresh()
    assert(not c:IsShown(), 'a mode change closes the confirmation')
    S.Finish()
    -- The passive session the dialog was opened for is back (it waited): reset here, the old id is refused afterwards.
    assert(S.Current().id == id and S.ResetPassive(id))
    local now = S.Current().id
    assert(not S.ResetPassive(id) and S.Current().id == now, 'an old id never resets the new session')
    -- Late loot of a kill from before the reset and its empty check: no kill, no drop observation.
    local before = die(113)
    lootable[before] = false
    f.passiveReset.scripts.OnClick(); c.reset.scripts.OnClick()
    for _, t in ipairs(timers) do t() end
    timers = {}
    window({{item = 769, n = 1, from = {before}}})
    local s = S.Current()
    local g = P.Current(s)
    assert(s.kills == 0 and next(g.npcKills) == nil and next(g.drop.loot.obs) == nil and next(g.mobLoot) == nil, 'not a kill of the new session')
    assert(s.items[769] == 1 and g.items[769] == 1, 'received now (no source): in this session\'s earnings')
    kill(113)
    local snap = P.BuildFarm(s, P.Current(s))
    assert(snap.items[769] == nil and snap.drop.loose[769] == 1 and snap.killCount == 1, 'its item stays without a source')
    assert(farm.killCount == 3 and Rec.Get(farm.id) == farm, 'the saved farm is not touched by resets')
end)

test('/reload: the passive session and its locations come back; after a reset the cleared one never does; a long break starts fresh', function()
    local S, P = ns.Session, ns.Passive
    login()
    move('Fargodeep Mine'); kill(525); clock = clock + 40
    move('Goldshire'); kill(113, {{769, 1}}); kill(113); clock = clock + 100
    local id = S.Current().id
    reload(); S, P = ns.Session, ns.Passive
    assert(S.IsPassive() and S.Current().id == id and S.GetReport().kills == 3, 'restored')
    assert(math.abs(S.GetReport().elapsed - 140) < 1, 'time kept: ' .. S.GetReport().elapsed)
    assert(#segs() == 2 and S.Current().curSeg == segs()[2].id and P.Kills(segs()[2]) == 2, 'the same stay goes on in the same place')
    kill(113)
    assert(P.Kills(segs()[2]) == 3 and S.GetReport().kills == 4)
    -- R, then /reload: the cleared session stays cleared.
    assert(S.ResetPassive(S.Current().id))
    kill(6)
    local newID = S.Current().id
    reload(); S, P = ns.Session, ns.Passive
    assert(S.Current().id == newID and S.GetReport().kills == 1 and #segs() == 1 and P.Kills(segs()[1]) == 1, 'only the new session')
    assert(ns.Kills.Count(113) == 3 and ns.Kills.Count(525) == 1, 'K counts kept')
    -- A long break: a new passive session.
    events('PLAYER_LOGOUT')
    local saved = NgcFarmCharDB.passive
    assert(saved and saved.id == newID)
    saved.savedAt = saved.savedAt - P.RESTORE_SECONDS - 10
    fresh(NgcFarmDB, NgcFarmCharDB); login(); S = ns.Session
    assert(S.IsPassive() and S.Current().id ~= newID and S.GetReport().kills == 0, 'too old: fresh')
    -- Turning passive tracking off forgets it.
    kill(113); S.SetPassiveEnabled(false)
    events('PLAYER_LOGOUT')
    assert(NgcFarmCharDB.passive == nil)
end)

test('an active farm in front: the passive session waits; Save recent location still offers its places', function()
    local S, P = ns.Session, ns.Passive
    login(); NgcFarmDB.recording = true
    local f = hud()
    local farm = savedFarm()
    kill(113); kill(113)
    local id = S.Current().id
    S.ActivateFarm(farmKey(farm))
    kill(113); clock = clock + 60
    assert(S.PassiveSession().id == id and S.PassiveSession().suspended and S.GetReport().kills == 1)
    local g = S.RecentLocation()
    assert(g and P.Kills(g) == 2, 'the passive places are still there')
    S.Finish()
    assert(S.IsPassive() and S.Current().id == id and S.GetReport().kills == 2 and farm.killCount == 101, 'back: the same passive session')
    assert(#segs() == 2, 'a new stay after the farm session')
end)

test('header layout: R has its own spot left of the pictogram\'s, at any scale and collapsed; nothing overlaps', function()
    local HUD = ns.SessionHUD
    login(); NgcFarmDB.recording = true
    local f = hud()
    local function right(b) return -(b.point[4] or 0) end
    -- Offsets from the window's right edge: Rec 78 (+50 wide), the eye 3 px left of Rec (16 wide),
    -- the pictogram 3 px left of the eye (14 wide), R 3 px left of the pictogram (16 wide).
    local recLeft = HUD.WIDTH - HUD.REC_RIGHT - f.rec.width
    local eyeLeft = recLeft - 3 - f.eye.width
    local rRight, rLeft = recLeft - HUD.R_OFFSET, recLeft - HUD.R_OFFSET - f.passiveReset.width
    local resumeRight = recLeft - HUD.RESUME_OFFSET
    local resumeLeft = resumeRight - f.resume.width
    assert(f.eye.point[1] == 'RIGHT' and f.eye.point[2] == f.rec and f.eye.point[4] == -3 and f.eye:IsShown(), 'the eye beside Rec')
    -- 3.7: the module menu button 3 px left of R (18 wide), where R used to start; the window is 21 px wider.
    local menuRight = recLeft - HUD.MENU_OFFSET
    local menuLeft = menuRight - f.menu.width
    assert(f.menu.point[1] == 'RIGHT' and f.menu.point[2] == f.rec and f.menu:IsShown(), 'the menu button hangs on Rec')
    assert(resumeRight <= eyeLeft - 3 and rRight <= resumeLeft - 3 and menuRight <= rLeft - 3, 'no overlap: ' .. rLeft .. '..' .. rRight)
    assert(menuLeft >= HUD.HEAD_WIDTH and menuLeft >= 10 + HUD.BrandWidth(false), 'title and drag area left of the menu button')
    -- 3.12: Rec is a pictogram (22 px) and the arrow left the row: menu, R, eye, Rec, main window, X.
    assert(f.rec.width == HUD.REC_W and menuLeft == 138 and rLeft == 159 and resumeLeft == 178, menuLeft .. ', ' .. rLeft .. ', ' .. resumeLeft)
    assert(f.collapse.point[1] == 'TOPLEFT' and f.collapse.point[2] == HUD.ARROW_X and f.brand.point[2] == HUD.BRAND_X, 'the arrow at the left edge, the title after it')
    assert(f.passiveReset.width == 16 and f.passiveReset.height == 18 and f.eye.width == 16 and f.eye.height == 18)
    local h = f.height
    for _, scale in ipairs({.6, 1.5, 2}) do HUD:SetScale(scale, true); HUD:Refresh(); assert(f.height == h and f.passiveReset.point[2] == f.rec) end
    HUD:SetScale(1, true)
    HUD:SetCollapsed(true); HUD:Refresh()
    local cRecLeft = HUD.BAR_WIDTH - HUD.REC_RIGHT - f.rec.width
    assert(f.passiveReset:IsShown() and f.rec.width == 22 and cRecLeft - HUD.R_OFFSET - 16 >= 10 + HUD.BrandWidth(true), 'collapsed: beside the small Rec')
    assert(cRecLeft - HUD.MENU_OFFSET - HUD.MENU_SIZE == 138 and f.eye:IsShown() and f.eye.point[2] == f.rec, 'collapsed: the menu button where R was, the eye beside the small Rec')
    HUD:SetCollapsed(false)
    for _, fr in ipairs(frames) do assert(not (fr.point and fr.point[2] == f.passiveReset), 'nothing hangs on R') end
    -- Rec tooltip and the passive mode line.
    assert(find(f.context:GetText(), 'Passive') and find(f.context:GetText(), 'Goldshire'), f.context:GetText())
end)

test('2.20 thresholds in the Save recent location summary: 20 kills and exactly 5:00 active is Bronze; no notice in passive', function()
    local S = ns.Session
    login(); NgcFarmDB.recording = true
    local f = hud()
    move('Goldshire')
    for _ = 1, 20 do kill(113) end
    clock = clock + 300
    move('Lion\'s Pride Inn')
    clock = clock + 100
    local p = choiceOf(f)
    p.recent.scripts.OnClick()
    local d = ns.SessionHUD.summary
    assert(d.farm.killCount == 20 and d.farm.seconds == 300, d.farm.killCount .. ' / ' .. d.farm.seconds)
    assert(find(d.grade:GetText(), 'grade_bronze.tga') and find(d.grade:GetText(), 'Bronze sample'), d.grade:GetText())
    assert(find(d.gradeNote:GetText(), 'Silver needs 75 kills and 15 min.'), d.gradeNote:GetText())
    assert(#toasts == 0 and S.IsPassive(), 'passive tracking shows no grade-up notice')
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
