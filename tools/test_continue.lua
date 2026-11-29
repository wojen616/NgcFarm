-- Continuing a saved custom farm, kill counters by NPC id and your own drop chances.
-- Run with any Lua 5.1-compatible interpreter (texlua) or via test_continue.py.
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

local function fresh(db)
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
    for _, name in ipairs({'ImportedPrices.lua', 'Prices.lua', 'SpotsExtra.lua', 'Recommendations.lua',
        'RouteData.lua', 'Routes.lua', 'Leveling.lua', 'History.lua', 'Recorder.lua', 'Tracker.lua', 'Core.lua', 'Watch.lua', 'MobMarkers.lua', 'SessionHUD.lua', 'MapOverlay.lua'}) do
        local before = #frames
        assert(loadchunk(read(name), '@' .. name))('NgcFarm', ns)
        if name == 'Leveling.lua' then levelEvents = frames[#frames] end
        if name == 'Core.lua' then coreFrame = frames[before + 1] end
    end
    coreFrame.scripts.OnEvent(coreFrame, 'ADDON_LOADED', 'NgcFarm')
end

local function plate(unit, npc, name, level)
    local p = CreateFrame('Frame'); p.namePlateUnitToken = unit
    p.UnitFrame = CreateFrame('Frame', nil, p)
    p.UnitFrame.name = p.UnitFrame:CreateFontString(); p.UnitFrame.name:SetText(name)
    plates[unit] = p; guids[unit] = 'Creature-0-1-2-3-' .. npc .. '-012345'
    units[unit] = {name = name, level = level}
    return p
end

local function marker(p)
    for _, f in ipairs(frames) do
        if f.kind == 'Frame' and f.parent == p.UnitFrame and type(f.text) == 'table' then return f end
    end
end

local function xp(value, level, max)
    player.xp, player.level, player.max = value, level or player.level, max or player.max
    coreFrame.scripts.OnEvent(coreFrame, 'PLAYER_XP_UPDATE', 'player')
end


local tests, order = {}, {}
local function test(name, fn) tests[name] = fn; order[#order + 1] = name end
local function find(text, part) return type(text) == 'string' and text:find(part, 1, true) ~= nil end

local function guid(npc, serial) return string.format('Creature-0-1-2-3-%d-%08X', npc, serial) end

-- One loot window. slots: {{item = id, n = pieces per source, from = {guid, ...}} or {coins = copper, from = {...}}}.
-- Also the chat line for each item you receive (what the session counts).
local function window(slots, noChat)
    function GetNumLootItems() return #slots end
    function GetLootSlotLink(i) return slots[i].item and ('|cffffffff|Hitem:' .. slots[i].item .. '::::::::60:::::|h[x]|h|r') or nil end
    function GetLootSlotType(i) return slots[i].coins and 2 or 1 end
    function GetLootSlotInfo(i) return nil, slots[i].coins and (slots[i].coins .. ' Copper') or 'x', slots[i].n end
    function GetLootSourceInfo(i)
        local out = {}
        for _, g in ipairs(slots[i].from or {}) do
            if type(g) == 'table' then out[#out + 1] = g[1]; out[#out + 1] = g[2]
            else out[#out + 1] = g; out[#out + 1] = slots[i].coins or slots[i].n or 1 end
        end
        return unpack(out)
    end
    ns.Recorder:OnLoot()
    if noChat then return end
    for _, s in ipairs(slots) do
        if s.item then
            local total = 0
            for _, g in ipairs(s.from or {}) do total = total + (type(g) == 'table' and g[2] or s.n or 1) end
            if #(s.from or {}) == 0 then total = s.n or 1 end
            coreFrame.scripts.OnEvent(coreFrame, 'CHAT_MSG_LOOT', 'You receive loot: |cffffffff|Hitem:' .. s.item .. '::::::::60:::::|h[x]|h|rx' .. total .. '.')
        end
    end
end

-- A corpse of npc opened alone: items = {{id, pieces}, ...}; no items: only coins.
local serial = 0
local function corpse(npc, items)
    serial = serial + 1
    local g = guid(npc, serial)
    local slots = {}
    for _, it in ipairs(items or {}) do slots[#slots + 1] = {item = it[1], n = it[2] or 1, from = {g}} end
    if #slots == 0 then slots[1] = {coins = 12, from = {g}} end
    window(slots)
    return g
end

local function events(name, ...)
    for _, fr in ipairs(frames) do
        if fr.events[name] and fr.scripts.OnEvent then fr.scripts.OnEvent(fr, name, ...) end
    end
end

-- /reload: logout events, everything loaded again with the saved variables, then login.
local function reload()
    events('PLAYER_LOGOUT')
    local db = NgcFarmDB
    fresh(db)
    events('PLAYER_LOGIN')
end

local function hud()
    NgcFarmDB.recording = true
    ns.SessionHUD:SetVisible(true)
    return ns.SessionHUD.frame
end
local function refresh() clock = clock + 3; ns.Recorder.ClearNearby(); ns.SessionHUD:Refresh() end

-- New farm (21 kills) saved; away and back: Continue recording; 9 more kills; Save changes = 30.
local function recordFirst(kills)
    local f = hud()
    local Rec = ns.Recorder
    f.rec.scripts.OnClick()
    assert(Rec.IsRecording(), 'recording')
    for i = 1, kills do corpse(113, (i % 3 == 0) and {{769, i == 3 and 2 or 1}} or nil) end
    f.rec.scripts.OnClick()
    local d = ns.SessionHUD.summary
    assert(d:IsShown() and d.save:GetText() == 'Save farm')
    d.save.scripts.OnClick()
    return Rec.List()[1], f, d
end

test('new farm: 21 kills, leave, come back, Continue recording, 9 more: 30 kills in the same farm', function()
    local Rec, HUD = ns.Recorder, ns.SessionHUD
    local farm, f, d = recordFirst(21)
    assert(#Rec.List() == 1 and farm.killCount == 21 and farm.npcs[1].id == 113 and farm.npcs[1].count == 21, tostring(farm.killCount))
    assert(farm.id == 1 and farm.uiMap == 1429 and farm.schema == ns.Recorder.SCHEMA and #farm.mergedSessions == 1, 'durable id, zone map, session id')
    assert(farm.drop.loot.obs[113] == 21 and farm.drop.loot.hits[113][769][1] == 7 and farm.drop.loot.hits[113][769][2] == 8)
    assert(farm.drop.kills[113] == 21)
    -- Away from the farm: nothing offered. Back: the session window offers to continue, nothing starts by itself.
    px = -7000; refresh()
    assert(not f.farmShown and not f.cont:IsShown(), 'nothing offered away from the farm')
    px = -9020; refresh()
    assert(f.farmShown and find(f.farm1:GetText(), 'Saved farm here:') and find(f.farm1:GetText(), farm.name), tostring(f.farm1:GetText()))
    assert(f.farm2:GetText() == 'my kills: 21' and f.cont:IsShown() and f.cont:GetText() == 'Continue recording')
    assert(not Rec.IsRecording(), 'entering the farm does not record')
    f.cont.scripts.OnClick()
    assert(Rec.IsRecording() and Rec.Current().continues == farm.id)
    HUD:Refresh()
    assert(find(f.farm1:GetText(), 'Continuing') and find(f.farm2:GetText(), '21 saved + 0 this session = '), f.farm2:GetText())
    for i = 1, 9 do corpse(113, i <= 3 and {{769, 1}} or nil) end
    HUD:Refresh()
    assert(find(f.farm2:GetText(), '21 saved + 9 this session = |cffffdb8730 kills'), f.farm2:GetText())
    assert(Rec.SessionKillsOf(farm.id, 113) == 9 and Rec.SessionKillsOf(farm.id + 1, 113) == 0)
    -- Stop: the save window shows saved / this session / after save; nothing is stored yet.
    f.rec.scripts.OnClick()
    assert(d:IsShown() and d.cmpShown and d.save:GetText() == 'Save changes' and farm.killCount == 21, 'not merged before Save')
    assert(find(d.cmp[1]:GetText(), 'Kills') and find(d.cmp[2]:GetText(), '\n21\n') and find(d.cmp[3]:GetText(), '+9') and find(d.cmp[4]:GetText(), '\n30\n'),
        d.cmp[2]:GetText() .. ' | ' .. d.cmp[3]:GetText() .. ' | ' .. d.cmp[4]:GetText())
    assert(find(d.mobRows[1].text:GetText(), '21 saved + 9 this session = |cffd9a06b30'), d.mobRows[1].text:GetText())
    assert(find(d.question:GetText(), farm.name) and find(d.brand:GetText(), 'continuing'))
    local draft = NgcFarmDB.recordDraft
    -- Double click: merged once.
    d.save.scripts.OnClick(); d.save.scripts.OnClick()
    assert(#Rec.List() == 1 and Rec.List()[1] == farm and farm.killCount == 30 and farm.npcs[1].count == 30, 'one farm, 30 kills: ' .. farm.killCount)
    assert(farm.drop.loot.obs[113] == 30 and farm.drop.loot.hits[113][769][1] == 10 and farm.drop.kills[113] == 30)
    assert(#farm.mergedSessions == 2 and NgcFarmDB.recordDraft == nil and farm.sessions == 2)
    local saves = 0
    for _, m in ipairs(messages) do if find(m, 'saved changes to') then saves = saves + 1 end end
    assert(saves == 1 and find(messages[#messages], '21 + 9 kills = 30'), messages[#messages])
    -- The same session again (window opened again, an old copy of the draft): never added twice.
    HUD:ShowRecordSummary(draft)
    assert(not d:IsShown() and NgcFarmDB.recordDraft == nil, 'already merged: not offered again')
    local same, how = Rec.CommitChanges(draft)
    assert(same == farm and how == 'already' and farm.killCount == 30)
    -- My drop chance from raw counts: 10 of 30 corpses had the meat.
    local r = Rec.DropRate(farm.drop, 769, 113)
    assert(r.hits == 10 and r.obs == 30 and math.abs(r.rate - 1 / 3) < 1e-9 and r.pieces == 11 and not r.small)
end)

test('several saved farms here: you choose; a zone-only match says so; nothing is picked for you', function()
    local Rec = ns.Recorder
    local a = recordFirst(3)
    local f = hud()
    px, py = -9030, 110
    f.rec.scripts.OnClick(); corpse(113); corpse(525); f.rec.scripts.OnClick(); ns.SessionHUD.summary.save.scripts.OnClick()
    local b = Rec.List()[1]
    assert(b ~= a and #Rec.List() == 2)
    -- A third farm recorded where the position could not be read: it knows only its zone map id.
    px = nil
    f.rec.scripts.OnClick(); corpse(6); f.rec.scripts.OnClick(); ns.SessionHUD.summary.save.scripts.OnClick()
    local c = Rec.List()[1]
    assert(#c.spawns == 0 and c.uiMap == 1429)
    px, py = -9010, 100; refresh()
    local near = Rec.Nearby(true)
    assert(#near == 3 and near[1].kind == 'area' and near[2].kind == 'area' and near[3].kind == 'zone' and near[3].farm == c)
    assert(f.farm1:GetText() == '3 saved farms here' and f.cont:GetText() == 'Continue recording...', tostring(f.farm1:GetText()) .. '|' .. tostring(f.cont:GetText()))
    f.cont.scripts.OnClick()
    local p = ns.SessionHUD.picker
    assert(p and p:IsShown() and not Rec.IsRecording(), 'a list, no recording yet')
    assert(p.rows[1]:IsShown() and p.rows[2]:IsShown() and p.rows[3]:IsShown() and find(p.rows[3].right:GetText(), 'zone'))
    local pick
    for i = 1, 3 do if p.rows[i].farmID == b.id then pick = p.rows[i] end end
    pick.scripts.OnClick(pick)
    assert(Rec.IsRecording() and Rec.Current().continues == b.id and not p:IsShown(), 'continues the farm you clicked')
    f.rec.scripts.OnClick(); ns.SessionHUD.summary.discard.scripts.OnClick(); ns.SessionHUD.summary.discard.scripts.OnClick()
    -- Elsewhere in the zone: the two farms with spawn points are not offered, the zone-only one is (and says so).
    px, py = -8600, 600; refresh()
    assert(find(f.farm1:GetText(), 'Saved farm in this zone:') and find(f.farm1:GetText(), c.name) and find(f.farm2:GetText(), 'zone match only'),
        f.farm1:GetText())
    -- Another zone: nothing.
    mapID = 1430; refresh()
    assert(not f.farmShown)
end)

test('Later keeps the session, Discard needs two clicks and leaves the farm as it was', function()
    local Rec, HUD = ns.Recorder, ns.SessionHUD
    local farm, f, d = recordFirst(5)
    refresh(); f.cont.scripts.OnClick()
    corpse(113); corpse(113)
    f.rec.scripts.OnClick()
    d.later.scripts.OnClick()
    assert(not d:IsShown() and type(NgcFarmDB.recordDraft) == 'table' and farm.killCount == 5, 'Later: nothing stored, nothing lost')
    refresh()
    assert(find(f.farm1:GetText(), 'Unsaved recording') and f.cont:GetText() == 'Open save window')
    assert(not Rec:Start(), 'no second recording while one waits')
    f.rec.scripts.OnClick()
    assert(d:IsShown() and not Rec.IsRecording(), 'Rec opens the waiting one')
    d.close.scripts.OnClick(); f.cont.scripts.OnClick()
    assert(d:IsShown(), 'opened from the session window')
    d.discard.scripts.OnClick()
    assert(d:IsShown() and NgcFarmDB.recordDraft and farm.killCount == 5)
    clock = clock + 10; d.discard.scripts.OnClick()
    assert(d:IsShown(), 'a late second click asks again')
    d.discard.scripts.OnClick()
    assert(not d:IsShown() and NgcFarmDB.recordDraft == nil and farm.killCount == 5 and #Rec.List() == 1 and farm.drop.loot.obs[113] == 5)
    assert(find(messages[#messages], 'the saved farm is unchanged'))
end)

test('/reload while recording: the session comes back unsaved and can be saved after login', function()
    local farm = recordFirst(4)
    local f = ns.SessionHUD.frame
    refresh(); f.cont.scripts.OnClick()
    corpse(113, {{769, 1}}); corpse(113)
    reload()
    local Rec, d = ns.Recorder, ns.SessionHUD.summary
    farm = Rec.List()[1]
    assert(not Rec.IsRecording() and farm.killCount == 4, 'nothing merged by the reload')
    assert(d and d:IsShown() and NgcFarmDB.recordDraft.recovered and NgcFarmDB.recordDraft.continues == farm.id)
    assert(find(d.gradeNote:GetText(), 'Recovered after a /reload'), d.gradeNote:GetText())
    -- Logging out again before deciding: still there.
    reload()
    d = ns.SessionHUD.summary
    assert(d:IsShown() and NgcFarmDB.recordDraft and ns.Recorder.List()[1].killCount == 4)
    d.save.scripts.OnClick()
    farm = ns.Recorder.List()[1]
    assert(farm.killCount == 6 and farm.drop.loot.obs[113] == 6 and #ns.Recorder.List() == 1)
    -- A new farm recorded across a reload is kept as well (before: saved without asking).
    f = hud(); f.rec.scripts.OnClick(); corpse(525)
    reload()
    assert(ns.SessionHUD.summary:IsShown() and NgcFarmDB.recordDraft and not NgcFarmDB.recordDraft.continues and #ns.Recorder.List() == 1)
end)

test('kills by NPC id: same name, different ids stay apart; GUIDs only deduplicate', function()
    local Rec = ns.Recorder
    local f = hud()
    f.rec.scripts.OnClick()
    -- Two "Defias Bandit" NPCs with different ids (the name is given to both kills).
    local names = {[116] = 'Defias Bandit', [6866] = 'Defias Bandit'}
    corpse(116); corpse(116); corpse(6866)
    for _, k in ipairs(Rec.Current().kills) do k.name = names[k.id] end
    f.rec.scripts.OnClick()
    local d = ns.SessionHUD.summary
    local twins = 0
    for _, r in ipairs(d.mobRows) do if r:IsShown() and find(r.text:GetText(), 'Defias Bandit |cff8f8f94#') then twins = twins + 1 end end
    assert(twins == 2, 'both rows show their id')
    d.save.scripts.OnClick()
    local farm = Rec.List()[1]
    local by = {}
    for _, n in ipairs(farm.npcs) do by[n.id] = n.count end
    assert(by[116] == 2 and by[6866] == 1 and farm.drop.loot.obs[116] == 2 and farm.drop.loot.obs[6866] == 1)
end)

test('duplicate events, area loot, several pieces, group, hidden sources, Skinning and empty corpses', function()
    local Rec = ns.Recorder
    local f = hud()
    f.rec.scripts.OnClick()
    local rec = Rec.Current()
    -- Area loot: one window, two corpses; Linen x2 from A and x1 from B in one slot, Wool only from A.
    local A, B = guid(113, 9001), guid(113, 9002)
    window({{item = 2589, from = {{A, 2}, {B, 1}}}, {item = 2592, n = 1, from = {A}}})
    assert(#rec.kills == 2 and rec.corpseCount == 2, 'two corpses, not the last kill')
    -- The same window again (LOOT_OPENED twice, or opened again later): nothing new.
    window({{item = 2589, from = {{A, 2}, {B, 1}}}}, true)
    window({{item = 2589, from = {{A, 2}}}}, true)
    assert(#rec.kills == 2 and rec.corpseCount == 2)
    -- Nameplate death of a mob you fought, then its corpse: one kill, one observation.
    plate('nameplate1', 113, 'Stonetusk Boar', 6); guids.nameplate1 = guid(113, 9003)
    function UnitThreatSituation(_, u) return u == 'nameplate1' and 1 or nil end
    ns.Tracker.Engage('nameplate1'); units.nameplate1.dead = true
    assert(Rec:CheckDeath('nameplate1') and not Rec:CheckDeath('nameplate1'))
    window({{item = 769, n = 1, from = {guid(113, 9003)}}})
    assert(#rec.kills == 3 and rec.corpseCount == 3)
    -- A kill you saw die but never looted is not an observation ...
    plate('nameplate2', 113, 'Stonetusk Boar', 6); guids.nameplate2 = guid(113, 9004)
    function UnitThreatSituation(_, u) return (u == 'nameplate1' or u == 'nameplate2') and 1 or nil end
    ns.Tracker.Engage('nameplate2'); units.nameplate2.dead = true; Rec:CheckDeath('nameplate2')
    assert(#rec.kills == 4 and rec.corpseCount == 3, 'unlooted: a kill, not an observation')
    -- ... unless it had nothing to loot: the client says so (checked a moment later) ...
    lootable[guid(113, 9004)] = false
    for _, fn in ipairs(timers) do fn() end
    assert(rec.corpses[guid(113, 9004)] and rec.corpses[guid(113, 9004)].kind == 'empty' and rec.corpseCount == 4)
    -- ... or Skinning it without a corpse window before (solo, your kill).
    plate('nameplate3', 113, 'Stonetusk Boar', 6); guids.nameplate3 = guid(113, 9005)
    function UnitThreatSituation(_, u) return 1 end
    ns.Tracker.Engage('nameplate3'); units.nameplate3.dead = true; Rec:CheckDeath('nameplate3')
    ns.Tracker._SkinCast(clock)
    window({{item = 2318, n = 1, from = {guid(113, 9005)}}})
    assert(rec.corpses[guid(113, 9005)].kind == 'empty' and rec.skinCount == 1 and #rec.kills == 5, 'Skinning: not a second kill')
    -- Skinning someone else's corpse (never saw it die): Skinning only, no kill, no corpse.
    window({{item = 2318, n = 1, from = {guid(113, 9006)}}})
    assert(#rec.kills == 5 and not rec.corpses[guid(113, 9006)] and rec.skinCount == 2)
    ns.Tracker._SkinCast(-1000)
    -- Group loot: the kill counts, the items count as received, the corpse is no observation.
    grouped = true
    local G = corpse(113, {{769, 3}})
    grouped = false
    assert(rec.corpses[G].kind == 'group' and #rec.kills == 6)
    -- Hidden source: nothing attributed to any mob.
    function issecretvalue(v) return v == 'secret' end
    window({{item = 2589, n = 1, from = {'secret'}}})
    issecretvalue = nil
    -- Your pet's fight is yours; a mob nobody of yours fought is not.
    plate('nameplate4', 113, 'Stonetusk Boar', 6); guids.nameplate4 = guid(113, 9007)
    plate('nameplate5', 113, 'Stonetusk Boar', 6); guids.nameplate5 = guid(113, 9008)
    local exists = UnitExists
    function UnitThreatSituation(who, u) return who == 'pet' and u == 'nameplate4' and 1 or nil end
    function UnitExists(u) return u == 'pet' or units[u] ~= nil end
    assert(ns.Tracker.Engage('nameplate4') and not ns.Tracker.Engage('nameplate5'))
    UnitExists = exists
    -- A chest (no NPC id): items without a corpse.
    window({{item = 4306, n = 2, from = {'GameObject-0-1-2-3-1000-00000001'}}})
    f.rec.scripts.OnClick()
    local draft = NgcFarmDB.recordDraft
    local dr = draft.drop
    assert(dr.loot.obs[113] == 5 and dr.loot.empty[113] == 2 and dr.group == 1 and dr.skin.obs[113] == 2, 'obs ' .. tostring(dr.loot.obs[113]))
    local linen = Rec.DropRate(dr, 2589, 113)
    assert(linen.hits == 2 and linen.obs == 5 and linen.pieces == 3, 'per corpse: A and B had it, 3 pieces')
    assert(Rec.DropRate(dr, 2592, 113).hits == 1 and Rec.DropRate(dr, 769, 113).hits == 1, 'group meat not counted')
    assert(dr.loose[2589] == 1 and dr.loose[4306] == 2 and dr.loose[769] == nil, 'unverified pieces kept apart')
    assert(draft.items[2589] == 4 and draft.items[769] == 4 and draft.items[4306] == 2, 'every piece received counts as loot')
    local t = Rec.DropTexts(4306, dr, draft, 2)
    assert(find(t.rate, 'source not verified') and t.short == nil)
    t = Rec.DropTexts(2589, dr, draft, 4)
    assert(t.rate == '40.0% — 2/5 obs. • 3 pcs' and find(t.sub, 'small sample') and t.small, t.rate)
    local skin = Rec.DropTexts(2318, dr, draft, 2)
    assert(find(skin.rate, '100.0% — 2/2') and find(skin.sub, 'Skinning'), skin.rate)
    -- Rows in the window: icon, name, pieces, my chance, a dim second line; a tooltip explains.
    local d = ns.SessionHUD.summary
    local row
    for _, r in ipairs(d.lootRows) do if r:IsShown() and r.data.id == 2589 then row = r end end
    assert(row and row.count:GetText() == '×4' and row.rate:GetText() == '40.0% — 2/5 obs. • 3 pcs' and find(row.sub:GetText(), 'small sample'))
    row.scripts.OnEnter(row)
    local tip = table.concat(GameTooltip.lines or {}, '\n')
    assert(find(tip, 'corpses with at least one / corpses observed') and find(tip, 'not the game') and find(tip, '1 from no observed corpse'), tip)
end)

test('raw counts are merged, never percentages; never over 100%', function()
    local R = ns.Recorder
    local function drop(hits, obs, pieces)
        return {v = 1, since = 1, kills = {[113] = obs}, loot = {obs = {[113] = obs}, empty = {}, hits = {[113] = {[769] = {hits, pieces}}}},
            skin = {obs = {}, hits = {}}, loose = {}, group = 0, hidden = 0}
    end
    local m = R.MergeDrop(drop(2, 20, 2), drop(3, 10, 4))
    local r = R.DropRate(m, 769, 113)
    assert(r.hits == 5 and r.obs == 30 and r.pieces == 6 and string.format('%.1f', r.rate * 100) == '16.7', 'not (10% + 30%) / 2')
    -- Example from the request: 6 of 30 corpses, 11 pieces: 20%, not 36.7%.
    local t = R.DropTexts(769, drop(6, 30, 11), {npcs = {{id = 113, name = 'Stonetusk Boar', count = 30}}}, 11)
    assert(t.rate == '20.0% — 6/30 obs. • 11 pcs' and not t.small and find(t.sub, 'Stonetusk Boar'), t.rate)
    local found = false
    for _, line in ipairs(t.lines) do if find(line[1], 'Pieces per observed corpse: 0.37 (an amount, not a chance)') then found = true end end
    assert(found, 'pieces per corpse named as an amount')
    local bad = drop(9, 5, 9)
    assert(R.DropRate(bad, 769, 113).rate == 1, 'clamped to 100%')
    -- Two mobs drop it: the farm-wide number is the mix of every observed mob.
    local mix = R.MergeDrop(drop(6, 30, 11), {v = 1, since = 1, kills = {}, loot = {obs = {[525] = 10}, empty = {}, hits = {[525] = {[769] = {4, 4}}}},
        skin = {obs = {}, hits = {}}, loose = {}, group = 0, hidden = 0})
    t = R.DropTexts(769, mix, {}, 15)
    assert(t.rate == '25.0% — 10/40 obs. • 15 pcs' and find(t.sub, 'mix of 2 observed mobs'), t.rate)
end)

test('old farms keep everything, get the current schema without made-up statistics, and can be continued', function()
    NgcFarmDB.customFarms = {{id = 4, name = 'Old boars', zone = 'Elwynn Forest', map = 0, seconds = 600, xp = 100, coins = 50, started = 10,
        kills = {{id = 113, name = 'Stonetusk Boar', x = -9000, y = 100}, {id = 113, name = 'Stonetusk Boar', x = -9010, y = 100}},
        npcs = {{id = 113, name = 'Stonetusk Boar', count = 2}}, items = {[769] = 5}, mobLoot = {[113] = {items = {[769] = 5}, coins = 50}},
        spawns = {{id = 113, name = 'Stonetusk Boar', x = -9005, y = 100, kills = 2}}, seen = {}, sightingCount = 0, walked = 40}}
    NgcFarmDB.customNextID, NgcFarmDB.customSchema = 5, nil
    local Rec = ns.Recorder
    local old = Rec.List()[1]
    assert(NgcFarmDB.customSchema == Rec.SCHEMA and old.schema == Rec.SCHEMA and old.excluded == nil and old.id == 4 and old.killCount == 2)
    assert(old.items[769] == 5 and #old.kills == 2 and old.mobLoot[113].coins == 50 and old.drop == nil, 'nothing removed, no drop statistics invented')
    local t = Rec.DropTexts(769, old.drop, old, 5)
    assert(t.rate == '|cff8f8f94—|r' and t.short == nil)
    -- No uiMap on old farms: found by its spawn points (area) only.
    local f = hud(); refresh()
    assert(find(f.farm1:GetText(), 'Old boars') and f.farm2:GetText() == 'my kills: 2')
    f.cont.scripts.OnClick()
    corpse(113, {{769, 1}}); corpse(113)
    f.rec.scripts.OnClick()
    local d = ns.SessionHUD.summary
    assert(find(d.cmp[2]:GetText(), 'unknown'), 'saved observations unknown')
    assert(find(d.note:GetText(), 'Earlier kills of this farm (2) have no loot observations'), d.note:GetText())
    d.save.scripts.OnClick()
    old = Rec.List()[1]
    assert(old.killCount == 4 and old.drop.loot.obs[113] == 2 and old.drop.kills[113] == 2 and old.items[769] == 6 and old.uiMap == 1429)
    assert(Rec.DropRate(old.drop, 769, 113).obs == 2, 'statistics only from the new session')
end)

test('a corpse from the last session is no new kill after continuing at once; export keeps the counts', function()
    local Rec = ns.Recorder
    local farm, f = recordFirst(2)
    local last = guid(113, serial)                  -- the last corpse of the saved session
    assert(farm.recentGUIDs and farm.recentGUIDs[last])
    refresh(); f.cont.scripts.OnClick()
    window({{item = 769, n = 1, from = {last}}}, true)
    assert(#Rec.Current().kills == 0 and Rec.Current().corpseCount == 0, 'already counted in the farm')
    f.rec.scripts.OnClick(); ns.SessionHUD.summary.discard.scripts.OnClick(); ns.SessionHUD.summary.discard.scripts.OnClick()
    local copy = Rec.Import(Rec.Export(farm))
    assert(copy and copy.id ~= farm.id and copy.killCount == farm.killCount and copy.drop.loot.obs[113] == farm.drop.loot.obs[113])
    assert(copy.mergedSessions == nil or #copy.mergedSessions == 0, 'session ids are not shared')
    -- Removing a mob takes its kills and observations.
    assert(Rec.RemoveNPC(copy, 113) and copy.killCount == 0 and copy.drop.loot.obs[113] == nil)
end)

local failed = 0
for _, name in ipairs(order) do
    fresh()
    serial = 0
    local ok, err = pcall(tests[name])
    if ok then print('ok   ' .. name) else failed = failed + 1; print('FAIL ' .. name .. '\n     ' .. tostring(err)) end
end
print(string.format('%d tests, %d failed', #order, failed))
TEST_FAILURES = failed
if failed > 0 and os.exit and not NO_EXIT then os.exit(1) end
