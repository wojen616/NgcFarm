-- Items taken off a farm's list (save window, main data) and the sample grade-up notice.
-- Run with any Lua 5.1-compatible interpreter (texlua) or via test_exclusions.py.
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
    for _, name in ipairs({'ImportedPrices.lua', 'Prices.lua', 'NpcNames.lua',
        'Leveling.lua', 'History.lua', 'Recorder.lua', 'Tracker.lua', 'Migrate.lua', 'Core.lua', 'Watch.lua', 'MobMarkers.lua', 'SessionHUD.lua', 'SampleToast.lua', 'MapOverlay.lua'}) do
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
-- 2.19: in passive mode Rec asks first (Record a farm); Start new recording is the plain start.
function startRec(f)
    f.rec.scripts.OnClick()
    local p = ns.SessionHUD.choice
    if p and p:IsShown() and not ns.Recorder.IsRecording() then p.new.scripts.OnClick() end
end
local function refresh() clock = clock + 3; ns.Recorder.ClearNearby(); ns.SessionHUD:Refresh() end

-- New farm (21 kills) saved; away and back: Continue recording; 9 more kills; Save changes = 30.
local function recordFirst(kills)
    local f = hud()
    local Rec = ns.Recorder
    startRec(f)
    assert(Rec.IsRecording(), 'recording')
    for i = 1, kills do corpse(113, (i % 3 == 0) and {{769, i == 3 and 2 or 1}} or nil) end
    f.rec.scripts.OnClick()
    local d = ns.SessionHUD.summary
    assert(d:IsShown() and d.save:GetText() == 'Save farm')
    d.save.scripts.OnClick()
    return Rec.List()[1], f, d
end


local MEAT, LEATHER, PELT = 769, 2318, 4865

-- A recording of the given corpses: each entry {npc, {{item, n}, ...}}. Returns the save window.
local function record(corpses, continueID)
    local f = hud()
    local Rec = ns.Recorder
    if continueID then assert(Rec:Start(continueID), 'continue') else startRec(f) end
    assert(Rec.IsRecording(), 'recording')
    for _, c in ipairs(corpses) do corpse(c[1], c[2]) end
    f.rec.scripts.OnClick()
    local d = ns.SessionHUD.summary
    assert(d:IsShown(), 'save window')
    return d, f
end
local function boars(n, items) local out = {} for i = 1, n do out[i] = {113, items and items(i) or nil} end return out end
local function mixed(i) return (i % 2 == 0) and {{MEAT, 1}} or {{LEATHER, 1}} end

local function rowFor(d, id) for _, r in ipairs(d.lootRows or {}) do if r:IsShown() and r.data and r.data.id == id then return r end end end
local function removedFor(d, id) for _, r in ipairs(d.removedRows or {}) do if r:IsShown() and r.restore.itemID == id then return r end end end
local function totalLine(d) return (d.money:GetText() or ''):match('Total ([^|]+)|r') end

test('new farm: X takes an item off the list before saving, Undo and Restore bring it back, Save stores it', function()
    local Rec = ns.Recorder
    local d = record(boars(10, mixed))
    local meat = rowFor(d, MEAT)
    assert(meat and rowFor(d, LEATHER), 'both items listed')
    assert(meat.remove:GetText():find('X', 1, true) and meat.remove.itemID == MEAT, 'red X on the row')
    meat.remove.scripts.OnEnter(meat.remove)
    assert(GameTooltip.text == "Remove the item from this farm's list", tostring(GameTooltip.text))
    local total, grade = totalLine(d), d.grade:GetText()
    meat.remove.scripts.OnClick(meat.remove)
    assert(not rowFor(d, MEAT) and rowFor(d, LEATHER), 'meat is off the list')
    assert(d.removedShown and removedFor(d, MEAT) and d.undo:IsShown(), 'listed under Removed items, Undo offered')
    assert(find(d.lootLabel:GetText(), '1 listed') and find(d.removedLabel:GetText(), 'REMOVED ITEMS (1)'), d.lootLabel:GetText())
    assert(totalLine(d) == total, 'what you received does not change: ' .. tostring(totalLine(d)) .. ' vs ' .. tostring(total))
    assert(find(d.money:GetText(), 'Listed items') and find(d.money:GetText(), 'still in the totals'), d.money:GetText())
    assert(d.grade:GetText() == grade, '3.0: gold/h is what you received, the list does not change it')
    assert(NgcFarmDB.recordDraft.excludeAdd[MEAT], 'kept in the draft (survives a /reload)')
    assert(#Rec.List() == 0, 'nothing stored before Save')
    -- Undo, then remove again and restore with the Restore button.
    d.undo.scripts.OnClick()
    assert(rowFor(d, MEAT) and not d.removedShown and not d.undo:IsShown() and NgcFarmDB.recordDraft.excludeAdd == nil)
    assert(d.grade:GetText() == grade and totalLine(d) == total)
    rowFor(d, MEAT).remove.scripts.OnClick(rowFor(d, MEAT).remove)
    local r = removedFor(d, MEAT)
    r.restore.scripts.OnClick(r.restore)
    assert(rowFor(d, MEAT) and not d.undo:IsShown(), 'restored')
    rowFor(d, MEAT).remove.scripts.OnClick(rowFor(d, MEAT).remove)
    d.save.scripts.OnClick(); d.save.scripts.OnClick()
    local farm = Rec.List()[1]
    assert(#Rec.List() == 1 and farm.excluded and farm.excluded[MEAT] and not farm.excluded[LEATHER], 'stored by item id in the farm')
    assert(farm.excludeAdd == nil and farm.excludeDel == nil and farm.schema == Rec.SCHEMA)
    assert(farm.items[MEAT] == 5 and farm.items[LEATHER] == 5 and farm.killCount == 10, 'raw pieces and kills kept')
    assert(farm.drop.loot.obs[113] == 10 and farm.drop.loot.hits[113][MEAT][1] == 5 and farm.drop.kills[113] == 10, 'observations kept')
    assert(farm.mobLoot[113].items[MEAT] == 5, 'loot per mob kept')
    local row = Rec.Evaluate(farm, {})
    assert(row.listedCount == 1 and row.excludedCount == 1 and row.hidden[1].item.id == MEAT and row.details[1].item.id == LEATHER)
    assert(row.lootValue > row.listedValue and math.abs(row.lootValue - row.listedValue - row.hiddenValue) < 1e-6, 'listed + removed = everything received')
end)

test('continued farm: changes are a draft until Save changes; Discard leaves the saved list; a dropped excluded item stays off', function()
    local Rec = ns.Recorder
    local d = record(boars(6, mixed))
    rowFor(d, MEAT).remove.scripts.OnClick(rowFor(d, MEAT).remove)
    d.save.scripts.OnClick()
    local farm = Rec.List()[1]
    local excludedAt = farm.excluded[MEAT]
    local leatherRate = Rec.DropRate(farm.drop, LEATHER, 113)
    -- Continue: the meat drops again. It is recorded but not put back on the list.
    d = record(boars(4, function() return {{MEAT, 1}, {LEATHER, 1}} end), farm.id)
    assert(not rowFor(d, MEAT) and rowFor(d, LEATHER) and removedFor(d, MEAT), 'excluded before: still off the list')
    assert(find(removedFor(d, MEAT).count:GetText(), '×4 this session') and find(removedFor(d, MEAT).count:GetText(), '×7 after saving'), removedFor(d, MEAT).count:GetText())
    -- Take the leather off too, then Discard: the saved farm is exactly as it was.
    rowFor(d, LEATHER).remove.scripts.OnClick(rowFor(d, LEATHER).remove)
    assert(farm.excluded[LEATHER] == nil and next(farm.excluded) == MEAT, 'the saved farm is not touched by the window')
    d.discard.scripts.OnClick(); d.discard.scripts.OnClick()
    assert(farm.excluded[MEAT] == excludedAt and farm.excluded[LEATHER] == nil and farm.killCount == 6 and farm.items[MEAT] == 3)
    -- Again: take the leather off, bring the meat back (Restore), Save changes once.
    d = record(boars(4, function() return {{MEAT, 1}, {LEATHER, 1}} end), farm.id)
    rowFor(d, LEATHER).remove.scripts.OnClick(rowFor(d, LEATHER).remove)
    local r = removedFor(d, MEAT); r.restore.scripts.OnClick(r.restore)
    assert(rowFor(d, MEAT) and removedFor(d, LEATHER) and not removedFor(d, MEAT))
    assert(NgcFarmDB.recordDraft.excludeAdd[LEATHER] and NgcFarmDB.recordDraft.excludeDel[MEAT], 'changes kept apart in the draft')
    d.save.scripts.OnClick(); d.save.scripts.OnClick()
    farm = Rec.List()[1]
    assert(#Rec.List() == 1 and farm.excluded[LEATHER] and farm.excluded[MEAT] == nil, 'Save changes stored the new list')
    assert(farm.killCount == 10 and farm.items[MEAT] == 7 and farm.items[LEATHER] == 7 and #farm.mergedSessions == 2, 'one merge, raw counts added once')
    assert(farm.drop.loot.obs[113] == 10 and farm.drop.loot.hits[113][MEAT][1] == 7, 'hidden drops were still recorded: restored with every statistic')
    -- Restoring the meat changes no other statistic: kills and the leather's denominator are the corpses.
    assert(Rec.DropRate(farm.drop, LEATHER, 113).obs == 10 and leatherRate.obs == 6)
end)

test('a draft with removed items survives /reload; Later keeps it; Save after login applies it once', function()
    local Rec = ns.Recorder
    local d = record(boars(4, mixed))
    rowFor(d, LEATHER).remove.scripts.OnClick(rowFor(d, LEATHER).remove)
    d.later.scripts.OnClick()
    reload()
    d = ns.SessionHUD.summary
    assert(d:IsShown() and not rowFor(d, LEATHER) and removedFor(d, LEATHER), 'the removal came back with the draft')
    d.save.scripts.OnClick()
    local farm = ns.Recorder.List()[1]
    assert(farm.excluded[LEATHER] and farm.items[LEATHER] == 2)
    reload()
    farm = ns.Recorder.List()[1]
    assert(farm.excluded[LEATHER] and farm.schema == ns.Recorder.SCHEMA, 'still excluded after /reload')
    assert(ns.Recorder.Evaluate(farm, {}).excludedCount == 1)
end)

test('main data: SetExcluded saves at once, restores, never touches kills, other drop chances or other farms', function()
    local Rec = ns.Recorder
    local d = record(boars(8, mixed)); d.save.scripts.OnClick()
    local a = Rec.List()[1]
    px, py = -8000, 500
    d = record(boars(4, mixed)); d.save.scripts.OnClick()
    local b = Rec.List()[1]
    assert(a ~= b and a.id ~= b.id)
    local before = Rec.DropRate(a.drop, LEATHER, 113)
    local changes = 0
    Rec.OnChange(function() changes = changes + 1 end)
    assert(Rec.SetExcluded(a.id, MEAT, true) and not Rec.SetExcluded(a.id, MEAT, true), 'once')
    assert(changes == 1 and a.excluded[MEAT] and (b.excluded == nil or b.excluded[MEAT] == nil), 'only that farm')
    assert(Rec.Evaluate(b, {}).listedCount == 2 and Rec.Evaluate(a, {}).listedCount == 1, 'the same item is visible on the other farm')
    local after = Rec.DropRate(a.drop, LEATHER, 113)
    assert(after.obs == before.obs and after.hits == before.hits and a.killCount == 8 and a.drop.kills[113] == 8)
    assert(Rec.DropRate(a.drop, MEAT, 113).obs == 8, 'its own statistics are kept')
    assert(Rec.SetExcluded(a.id, MEAT, false) and a.excluded == nil and Rec.Evaluate(a, {}).listedCount == 2, 'restored, empty field removed')
    assert(not Rec.SetExcluded(a.id, MEAT, false) and not Rec.SetExcluded(999, MEAT, true))
    -- Every item off the list: an empty list, the totals stay.
    Rec.SetExcluded(a.id, MEAT, true); Rec.SetExcluded(a.id, LEATHER, true)
    local row = Rec.Evaluate(a, {})
    assert(row.listedCount == 0 and #row.details == 0 and row.excludedCount == 2 and row.listedValue == 0 and row.lootValue > 0)
    assert(row.total == row.lootValue + row.coins and row.perHour > 0, 'Loot and gold/h keep every item received')
    -- Export / import carries the list.
    local copy = Rec.Import(Rec.Export(a))
    assert(copy.excluded[MEAT] and copy.excluded[LEATHER] and copy.id ~= a.id)
end)

test('save window: all items removed shows an empty list; a change in the main data redraws an open window', function()
    local Rec = ns.Recorder
    local d = record(boars(4, mixed)); d.save.scripts.OnClick()
    local farm = Rec.List()[1]
    d = record(boars(2, mixed), farm.id)
    rowFor(d, MEAT).remove.scripts.OnClick(rowFor(d, MEAT).remove)
    rowFor(d, LEATHER).remove.scripts.OnClick(rowFor(d, LEATHER).remove)
    assert(#Rec.List() == 1 and farm.excluded == nil)
    assert(not rowFor(d, MEAT) and not rowFor(d, LEATHER) and find(d.loot:GetText(), 'all removed'), d.loot:GetText())
    d.undo.scripts.OnClick(); d.undo.scripts.OnClick()
    assert(rowFor(d, MEAT) and rowFor(d, LEATHER) and not d.undo:IsShown())
    -- The saved farm loses the meat in the main window while the save window is open: shown at once.
    Rec.SetExcluded(farm.id, MEAT, true)
    assert(not rowFor(d, MEAT) and removedFor(d, MEAT), 'the open window follows the saved list')
    d.save.scripts.OnClick()
    assert(farm.excluded[MEAT] and farm.killCount == 6)
end)

test('old saved variables: no exclusions, broken fields are cleaned once', function()
    NgcFarmDB.customFarms = {
        {id = 4, name = 'Old boars', seconds = 600, kills = {{id = 113, name = 'Boar'}}, npcs = {{id = 113, name = 'Boar', count = 1}}, items = {[MEAT] = 2}, schema = 2},
        {id = 5, name = 'Odd', seconds = 600, kills = {}, npcs = {}, items = {[MEAT] = 1}, excluded = {[MEAT] = true, x = 3, [-1] = 4, [2.5] = 1}, schema = 2}}
    NgcFarmDB.customSchema = 2
    local list = ns.Recorder.List()
    assert(NgcFarmDB.customSchema == ns.Recorder.SCHEMA and ns.Recorder.SCHEMA == 5)

    local old, odd = ns.Recorder.Get(4), ns.Recorder.Get(5)
    assert(old.excluded == nil and old.items[MEAT] == 2 and ns.Recorder.Evaluate(old, {}).listedCount == 1, 'no field: nothing excluded')
    assert(odd.excluded[MEAT] == 0 and odd.excluded.x == nil and odd.excluded[-1] == nil and odd.excluded[2.5] == nil)
    assert(#list == 2)
end)

-- ------------------------------------------------------------------ sample grade-up notice
local function toast() return ns.SampleToast.frame end
local shows
local function countShows()
    shows = {}
    local real = ns.SampleToast.Show
    ns.SampleToast.Show = function(self, grade, kills, seconds)
        shows[#shows + 1] = {grade = grade.key, kills = kills, seconds = seconds}
        return real(self, grade, kills, seconds)
    end
end
local function tick(seconds, dt)
    dt = dt or 2
    local fr = ns.Recorder.events
    for _ = 1, math.floor(seconds / dt + .5) do fr.scripts.OnUpdate(fr, dt) end
end

test('notice on a kill: exactly at the threshold, with the grade, its thresholds and the current values', function()
    countShows()
    local f = hud()
    startRec(f)
    local rec = ns.Recorder.Current()
    rec.seconds = 300                                          -- 5 min recorded (Bronze needs 5)
    for _ = 1, 19 do corpse(113) end
    assert(#shows == 0 and not (toast() and toast():IsShown()), '19 kills: still Poor')
    corpse(113)
    assert(#shows == 1 and shows[1].grade == 'bronze' and shows[1].kills == 20, 'Bronze at exactly 20 kills and 5 min')
    local t = toast()
    assert(t:IsShown() and t.header:GetText() == 'SAMPLE' and t.title:GetText() == 'Bronze')
    assert(t.now:GetText() == 'Now:  20 kills  •  5 min recorded', t.now:GetText())
    assert(t.need:GetText() == 'Bronze needs 20+ kills and 5+ min', t.need:GetText())
    assert(t.point[1] == 'TOP' and t.point[2] == UIParent and t.point[3] == 'TOP' and t.point[4] == 0 and t.point[5] < 0, 'top centre of the screen')
    -- Animation: fade in, hold, fade out, hidden; the frame is reused afterwards.
    local A = ns.SampleToast.AlphaAt
    assert(A(0) == 0 and math.abs(A(.1) - .5) < 1e-9 and A(.2) == 1 and A(3.2) == 1 and math.abs(A(3.6) - .5) < 1e-9 and A(4.01) == nil)
    t.scripts.OnUpdate(t, 1); t.scripts.OnUpdate(t, 2.5)
    assert(t:IsShown())
    t.scripts.OnUpdate(t, 1)
    assert(not t:IsShown() and t.scripts.OnUpdate == nil, 'hidden, no update loop left')
    for _ = 1, 10 do corpse(113) end
    assert(#shows == 1, 'more kills in the same grade: nothing')
    f.rec.scripts.OnClick(); ns.SessionHUD.summary.save.scripts.OnClick()
    assert(#shows == 1 and toast() == t, 'saving shows nothing again')
end)

test('notice by recorded time alone, at exactly the minute threshold, with no new kill', function()
    countShows()
    local f = hud()
    startRec(f)
    for _ = 1, 20 do corpse(113) end
    assert(#shows == 0)
    tick(298)
    assert(#shows == 0 and ns.Recorder.Current().seconds < 300)
    tick(2)
    assert(#shows == 1 and shows[1].grade == 'bronze' and shows[1].seconds >= 300 and shows[1].seconds < 302, tostring(shows[1] and shows[1].seconds))
    tick(60)
    assert(#shows == 1, 'once')
end)

test('continued farm: grade from saved + this session, nothing at the start, nothing on Save changes', function()
    countShows()
    local Rec = ns.Recorder
    local d = record(boars(30)); 
    local draft = NgcFarmDB.recordDraft
    draft.seconds = 600                                           -- 10 min: Bronze
    d.save.scripts.OnClick()
    local farm = Rec.List()[1]
    assert(Rec.Evaluate(farm, {}).grade.key == 'bronze')
    for _ = 1, 45 do corpse(113) end                              -- not recording: nothing happens
    assert(#shows == 0)
    assert(Rec:Start(farm.id))
    assert(#shows == 0, 'starting a farm that already has a grade shows nothing')
    for _ = 1, 45 do corpse(113) end                              -- 75 kills, but 10 min: still Bronze
    assert(#shows == 0, 'kills alone are not enough: both are needed')
    tick(296)
    assert(#shows == 0, '14 min 56 s: still Bronze')
    tick(4)                                                        -- 15 min with the saved time
    assert(#shows == 1 and shows[1].grade == 'silver' and shows[1].kills == 75, tostring(shows[1] and shows[1].kills))
    assert(toast().need:GetText() == 'Silver needs 75+ kills and 15+ min')
    ns.SessionHUD.frame.rec.scripts.OnClick()
    ns.SessionHUD.summary.save.scripts.OnClick(); ns.SessionHUD.summary.save.scripts.OnClick()
    assert(#shows == 1 and Rec.Evaluate(Rec.List()[1], {}).grade.key == 'silver', 'saved as Silver, no second notice')
end)

test('several grades at once: one notice with the highest; a second step updates the same frame', function()
    countShows()
    local f = hud()
    startRec(f)
    local rec = ns.Recorder.Current()
    rec.seconds = 30 * 60
    for i = 1, 199 do rec.kills[i] = {id = 113, name = 'Boar', t = 0} end   -- (a bulk change, no checks yet)
    corpse(113)
    assert(#shows == 1 and shows[1].grade == 'gold' and toast().title:GetText() == 'Gold', 'Gold only, not Bronze and Silver')
    local frame = toast()
    -- Two steps while the notice is visible: one frame, the newest grade.
    ns.SampleToast:Show(ns.Recorder.GRADES[3], 20, 300)
    ns.SampleToast:Show(ns.Recorder.GRADES[2], 75, 900)
    assert(toast() == frame and frame:IsShown() and frame.title:GetText() == 'Silver')
    local named = 0
    for _, fr in ipairs(frames) do if fr == _G.NgcFarmSampleToast then named = named + 1 end end
    assert(named == 1)
end)

test('option off during the notice hides it at once; on again replays nothing; grades still followed', function()
    countShows()
    local f = hud()
    startRec(f)
    local rec = ns.Recorder.Current()
    rec.seconds = 300
    for _ = 1, 20 do corpse(113) end
    assert(toast():IsShown())
    ns.SampleToast:SetEnabled(false)
    assert(NgcFarmDB.sampleToast == false and not toast():IsShown() and toast().scripts.OnUpdate == nil)
    rec.seconds = 900
    for _ = 1, 55 do corpse(113) end                         -- Silver reached while off
    assert(not toast():IsShown() and ns.Recorder.GradeRank(ns.Recorder.LiveGrade()) == 3)
    ns.SampleToast:SetEnabled(true)
    assert(NgcFarmDB.sampleToast == true and not toast():IsShown(), 'nothing replayed')
    tick(10); corpse(113)
    assert(not toast():IsShown(), 'still Silver: nothing')
end)

test('no notice after /reload, on opening the save window, or when items are removed or restored', function()
    countShows()
    local Rec = ns.Recorder
    local f = hud()
    f.rec.scripts.OnClick()
    Rec.Current().seconds = 300
    for _ = 1, 20 do corpse(113, {{MEAT, 1}}) end
    assert(#shows == 1)
    reload()
    countShows()
    local d = ns.SessionHUD.summary
    assert(d:IsShown() and #shows == 0 and not (toast() and toast():IsShown()), 'a farm that has a grade shows nothing after /reload')
    rowFor(d, MEAT).remove.scripts.OnClick(rowFor(d, MEAT).remove)
    d.undo.scripts.OnClick()
    d.save.scripts.OnClick()
    local farm = ns.Recorder.List()[1]
    ns.Recorder.SetExcluded(farm.id, MEAT, true); ns.Recorder.SetExcluded(farm.id, MEAT, false)
    ns.SessionHUD:ShowRecordSummary(NgcFarmDB.recordDraft)
    assert(#shows == 0)
end)

-- 2.20: lower thresholds (Bronze 20 kills & 5 min, Silver 75 & 15, Gold 200 & 30), one table.
test('2.20 thresholds: below, exactly at and above each one; kills alone or time alone are not enough', function()
    local R = ns.Recorder
    local function g(k, s) return R.Grade(k, s).key end
    local want = {{'gold', 'Gold', 200, 30}, {'silver', 'Silver', 75, 15}, {'bronze', 'Bronze', 20, 5}, {'poor', 'Poor', 0, 0}}
    assert(#R.GRADES == #want, 'the four grades, none removed or added')
    for i, w in ipairs(want) do
        local x = R.GRADES[i]
        assert(x.key == w[1] and x.name == w[2] and x.kills == w[3] and x.minutes == w[4], 'grade ' .. i .. ': ' .. tostring(x.key))
    end
    local cases = {
        {0, 0, 'poor'}, {nil, nil, 'poor'}, {5, 60, 'poor'},
        -- Bronze: below, exactly at, above
        {19, 299, 'poor'}, {19, 300, 'poor'}, {20, 299, 'poor'}, {20, 299.9, 'poor'}, {20, 300, 'bronze'}, {21, 301, 'bronze'},
        -- Silver
        {74, 900, 'bronze'}, {75, 899, 'bronze'}, {75, 899.9, 'bronze'}, {75, 900, 'silver'}, {76, 901, 'silver'},
        -- Gold
        {199, 1800, 'silver'}, {200, 1799, 'silver'}, {200, 1800, 'gold'}, {201, 1801, 'gold'}, {5000, 36000, 'gold'},
        -- kills alone (time short)
        {20, 0, 'poor'}, {75, 120, 'poor'}, {200, 299, 'poor'}, {100000, 299, 'poor'}, {200, 300, 'bronze'}, {200, 899, 'bronze'}, {200, 1799, 'silver'},
        -- time alone (kills short)
        {0, 300, 'poor'}, {19, 36000, 'poor'}, {74, 36000, 'bronze'}, {199, 36000, 'silver'},
    }
    for _, c in ipairs(cases) do
        assert(g(c[1], c[2]) == c[3], string.format('%s kills, %s s: %s, expected %s', tostring(c[1]), tostring(c[2]), g(c[1], c[2]), c[3]))
    end
    assert(R.NextGrade(R.GRADES[4]).key == 'bronze' and R.NextGrade(R.GRADES[3]).key == 'silver' and R.NextGrade(R.GRADES[2]).key == 'gold'
        and R.NextGrade(R.GRADES[1]) == nil, 'next grade')
    assert(R.GradeThresholds() == 'Bronze 20+ kills & 5+ min, Silver 75 & 15, Gold 200 & 30', R.GradeThresholds())
    assert(ns.SampleToast.Texts(R.GRADES[1], 200, 1800).need == 'Gold needs 200+ kills and 30+ min')
    -- One source: grade, next grade, notice and tooltip line all follow Recorder.GRADES.
    local saved = R.GRADES[3].kills
    R.GRADES[3].kills = 25
    local ok = g(24, 300) == 'poor' and g(25, 300) == 'bronze' and ns.SampleToast.Texts(R.GRADES[3], 25, 300).need == 'Bronze needs 25+ kills and 5+ min'
        and R.GradeThresholds():find('Bronze 25+ kills', 1, true) ~= nil
    R.GRADES[3].kills = saved
    assert(ok, 'every reader follows Recorder.GRADES')
end)

test('notices with one condition met: an hour with 19 kills shows nothing until the 20th kill', function()
    countShows()
    local f = hud()
    startRec(f)
    local rec = ns.Recorder.Current()
    rec.seconds = 3600
    for _ = 1, 19 do corpse(113) end
    tick(10)
    assert(#shows == 0, 'time alone: still Poor')
    corpse(113)
    assert(#shows == 1 and shows[1].grade == 'bronze' and shows[1].kills == 20, 'the 20th kill: Bronze (Silver needs 75 kills)')
    for _ = 1, 54 do corpse(113) end
    assert(#shows == 1, '74 kills: still Bronze')
    corpse(113)
    assert(#shows == 2 and shows[2].grade == 'silver', '75 kills: Silver')
end)

test('notices with one condition met: 200 kills at once wait for 5, 15 and 30 minutes; one notice each', function()
    countShows()
    local f = hud()
    startRec(f)
    local rec = ns.Recorder.Current()
    for i = 1, 199 do rec.kills[i] = {id = 113, name = 'Boar', t = 0} end
    rec.seconds = 0
    corpse(113)
    assert(#rec.kills == 200 and #shows == 0, 'kills alone: still Poor')
    tick(296)
    assert(#shows == 0 and rec.seconds < 300, tostring(rec.seconds))
    tick(4)
    assert(#shows == 1 and shows[1].grade == 'bronze' and toast().need:GetText() == 'Bronze needs 20+ kills and 5+ min', '5 min: Bronze')
    tick(596)
    assert(#shows == 1 and rec.seconds < 900)
    tick(4)
    assert(#shows == 2 and shows[2].grade == 'silver' and toast().need:GetText() == 'Silver needs 75+ kills and 15+ min', '15 min: Silver')
    tick(896)
    assert(#shows == 2 and rec.seconds < 1800)
    tick(4)
    assert(#shows == 3 and shows[3].grade == 'gold' and toast().need:GetText() == 'Gold needs 200+ kills and 30+ min', '30 min: Gold')
    tick(600); corpse(113)
    assert(#shows == 3, 'Gold is the highest: nothing more')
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
