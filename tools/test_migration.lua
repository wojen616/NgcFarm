-- 3.0 data migration (Core/Migrate.lua) on copies of 2.x saved data built in the test - never a real
-- SavedVariables file. Run with any Lua 5.1-compatible interpreter (texlua) or via test_migration.py.
-- Mocked WoW APIs only: nothing here was run in the game client.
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
    UIParent = CreateFrame(); Minimap = CreateFrame(); Minimap:SetSize(140, 140); GameTooltip = CreateFrame()
    DEFAULT_CHAT_FRAME = {AddMessage = function(_, m) messages[#messages + 1] = m end}
    function UnitLevel() return 60 end
    C_TradeSkillUI = {GetProfessionInfoBySkillLineID = function(id) if id == 393 or id == 2947 then return {skillLevel = 300, maxSkillLevel = 300} end; return {skillLevel = 0, maxSkillLevel = 0} end}
    for _, name in ipairs({'ImportedPrices.lua', 'Prices.lua', 'NpcNames.lua',
        'History.lua', 'Recorder.lua', 'Tracker.lua', 'Kills.lua', 'Passive.lua', 'Migrate.lua', 'Core.lua', 'Watch.lua'}) do
        assert(loadchunk(read(name), '@' .. name))('NgcFarm', ns)
        if name == 'Core.lua' then coreFrame = frame end
    end
    coreFrame.scripts.OnEvent(coreFrame, 'ADDON_LOADED', 'NgcFarm')
end

local tests, order = {}, {}
local function test(name, fn) tests[name] = fn; order[#order + 1] = name end
local function load() coreFrame.scripts.OnEvent(coreFrame, 'ADDON_LOADED', 'NgcFarm') end
local function copy(v) if type(v) ~= 'table' then return v end local o = {} for k, x in pairs(v) do o[k] = copy(x) end return o end
local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= 'table' then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- Saved data of 2.24 (a copy made for the test, never a real file): one recorded farm, one imported,
-- a broken record, Single Mob / Extended Farm settings, a chosen generator farm, history with Skins /
-- Cloth as parts of the item value, drop data per NPC, the K counts of a character.
local function data224(mode)
    local farm = {id = 3, name = 'Boars', zone = 'Elwynn Forest', map = 0, uiMap = 1429, seconds = 1200, xp = 4000, coins = 900, killCount = 30,
        kills = {{id = 113, name = 'Stonetusk Boar', x = 1, y = 2}}, npcs = {{id = 113, name = 'Stonetusk Boar', count = 30}},
        items = {[769] = 25, [2318] = 12}, spawns = {{id = 113, name = 'Stonetusk Boar', x = 1, y = 2, kills = 30}}, seen = {},
        excluded = {[769] = 1795900000}, mergedSessions = {'S1-1', 'S2-2'}, sessions = 2, schema = 3,
        drop = {v = 1, since = 1, kills = {[113] = 30}, loot = {obs = {[113] = 28}, empty = {}, hits = {[113] = {[769] = {20, 25}}}},
            skin = {obs = {[113] = 12}, hits = {[113] = {[2318] = {12, 12}}}}, loose = {}, group = 0, hidden = 0}}
    local imported = {id = 4, name = 'From a friend', zone = 'Tanaris', map = 1, seconds = 3600, xp = 0, coins = 5000, killCount = 250, imported = true,
        kills = {{id = 5422, name = 'Scorpid Hunter', x = 5, y = 6}}, npcs = {{id = 5422, name = 'Scorpid Hunter', count = 250}},
        items = {[8154] = 40}, spawns = {{id = 5422, name = 'Scorpid Hunter', x = 5, y = 6, kills = 250}}, seen = {}, schema = 3,
        drop = {v = 1, since = 1, kills = {[5422] = 250}, loot = {obs = {[5422] = 200}, empty = {}, hits = {[5422] = {[8154] = {40, 40}}}},
            skin = {obs = {}, hits = {}}, loose = {}, group = 0, hidden = 0}}
    return {fee = .05, mode = mode or 'ultimate', listTab = 'custom', killsPerHour = 70, useMeasuredKPH = true, useObserved = true,
        useSkinning = true, useCloth = false, showLocked = true, recording = true, farmType = 'both', noSkinning = false,
        calibration = {samples = {{kills = 30, seconds = 600, busy = 400}}},
        mapSpot = 113, routeNPCs = {113, 525, 30}, activeFarm = {key = 1984, name = 'Young Thistle Boar', npcs = {1984}},
        customFarms = {farm, imported, 'junk', {id = 9, name = 'Odd', items = 'nope'}}, customNextID = 10, customSchema = 3,
        observed = {[113] = {kills = 40, skins = 12, copper = 900, loot = {[769] = {20, 25}}, skin = {[2318] = {10, 14}}}},
        history = {
            -- 2.x: lootValue + skinValue + clothValue = item value; total = coins + item value.
            {id = 1, started = 1, seconds = 977, total = 21086, coins = 4948, lootValue = 6763, skinValue = 6609, clothValue = 2766, mode = 'custom'},
            {id = 2, started = 2, seconds = 847, total = 63734, coins = 0, lootValue = 54970, skinValue = 8764, clothValue = 0, mode = 'ultimate'},
            -- A subset form (Loot already holding the Skins): still once.
            {id = 3, started = 3, seconds = 600, total = 1500, coins = 500, lootValue = 1000, skinValue = 300, mode = 'single'},
            -- Saved before 1.1.0: no split at all.
            {id = 4, started = 4, seconds = 300, total = 700}},
        historyNextID = 5, hud = {visible = true, font = 12}, priceSource = 'tsm', tsmPrice = 'dbminbuyout', mapOverlay = true,
        modules = {mailer = {banker = 'Bankalt'}}}
end

test('fresh install: nothing to migrate, no snapshot, no archive', function()
    NgcFarmDB = nil
    load()
    assert(NgcFarmDB.dataVersion == 3 and NgcFarmDB.backup30 == nil and NgcFarmDB.archivedFarms == nil and NgcFarmDB.fee == .05)
    assert(ns.Session.migration.status == 'fresh')
    assert(#ns.Recorder.List() == 0 and ns.Recorder.Enabled(), 'Rec available at once')
    load()
    assert(ns.Session.migration.status == 'current' and NgcFarmDB.backup30 == nil)
end)

test('2.x data: one model, a snapshot of what changed, archived generator farms, broken records kept apart', function()
    local before = data224('ultimate')
    NgcFarmDB = copy(before)
    NgcFarmCharDB = {kills = {v = 1, since = 1, npc = {[113] = 57, [5422] = 3}, recent = {}}}
    local kills = copy(NgcFarmCharDB.kills)
    local list = NgcFarmDB.customFarms
    load()
    local db, r = NgcFarmDB, ns.Session.migration
    assert(r.status == 'migrated' and r.from == 2 and r.archived == 2 and r.imported == 1 and r.broken == 2 and r.history == 4, 'report')
    assert(db.dataVersion == 3 and db.customFarms == list, 'the same farm list, changed in place')
    -- Your farms: ids, names, places, NPCs, items, kills, time, exclusions, merged sessions.
    local farm = ns.Recorder.Get(3)
    assert(farm and farm.name == 'Boars' and farm.zone == 'Elwynn Forest' and farm.uiMap == 1429 and farm.killCount == 30 and farm.seconds == 1200)
    assert(farm.items[769] == 25 and farm.items[2318] == 12 and farm.excluded[769] and #farm.mergedSessions == 2 and farm.coins == 900)
    assert(farm.drop.loot.obs[113] == 28 and farm.drop.skin.obs[113] == 12 and farm.legacy == nil)
    assert(ns.Recorder.Grade(farm.killCount, farm.seconds).key == 'bronze', 'its own sample is kept')
    -- Skinning windows stay apart from corpses: the leather is not a corpse drop.
    assert(ns.Recorder.DropRate(farm.drop, 2318, 113, 'loot') .hits == 0 and ns.Recorder.DropRate(farm.drop, 2318, 113, 'skin').rate == 1)
    -- An imported farm: someone else's numbers kept as legacy; no sample, no drop chance from them.
    local imp = ns.Recorder.Get(4)
    assert(imp.legacy.source == 'import' and imp.legacy.killCount == 250 and imp.legacy.seconds == 3600 and imp.legacy.items[8154] == 40)
    assert(imp.legacy.drop.loot.obs[5422] == 200 and imp.legacy.npcCounts[1].count == 250)
    assert(imp.killCount == 0 and imp.seconds == 0 and imp.drop == nil and imp.coins == 0 and next(imp.items) == nil and imp.npcs[1].count == 0)
    assert(ns.Recorder.Grade(imp.killCount, imp.seconds).key == 'poor' and imp.spawns[1].x == 5, 'not a Gold sample; still on the map')
    -- Broken records: set aside with the reason, not deleted, the rest of the list works.
    assert(#ns.Recorder.List() == 2 and #db.brokenFarms == 2 and db.brokenFarms[1].farm == 'junk' and db.brokenFarms[2].reason == 'items is not a table')
    -- Generator farms that were chosen / active: archived, kept apart from your farms.
    local archived = ns.Recorder.Archived()
    assert(#archived == 2 and db.activeFarm == nil and db.mapSpot == nil and db.routeNPCs == nil)
    local active, chosen = archived[1], archived[2]
    assert(active.key == 1984 and active.name == 'Young Thistle Boar' and active.kind == 'single' and active.zone == 'Teldrassil' and active.npcs[1].name == 'Young Thistle Boar')
    assert(chosen.key == 113 and chosen.kind == 'area' and #chosen.npcs == 3 and chosen.npcs[1].name == 'Stonetusk Boar' and chosen.zone == 'Elwynn Forest')
    -- History: one item value, Skins / Cloth once, the old fields untouched.
    for i, e in ipairs(db.history) do
        assert(e.itemValue + (e.coins or 0) == e.total, 'entry ' .. i .. ': no double counting')
        assert(e.skinValue == before.history[i].skinValue and e.lootValue == before.history[i].lootValue, 'old fields kept')
    end
    assert(db.history[1].itemValue == 6763 + 6609 + 2766 and db.history[2].itemValue == 54970 + 8764 and db.history[3].itemValue == 1000 and db.history[4].itemValue == 700)
    -- Removed settings: gone from the data, kept in the snapshot; everything else untouched.
    for _, key in ipairs(ns.Migrate.REMOVED_KEYS) do assert(db[key] == nil, key) end
    local b = db.backup30
    assert(b.from == 2 and b.to == 3 and b.data.mode == 'ultimate' and b.data.killsPerHour == 70 and b.data.mapSpot == 113 and #b.data.routeNPCs == 3)
    assert(b.data.activeFarm.key == 1984 and #b.data.calibration.samples == 1 and b.data.useSkinning == true and b.data.recording == true)
    assert(#b.data.farms == 3 and b.data.farms[1].farm.killCount == 250, 'the imported farm and the broken records as they were')
    assert(same(db.observed, before.observed), 'drop data per NPC kept as it was (legacy)')
    assert(db.hud.font == 12 and db.priceSource == 'tsm' and db.tsmPrice == 'dbminbuyout' and db.mapOverlay == true and db.modules.mailer.banker == 'Bankalt')
    assert(db.customNextID == 10 and db.historyNextID == 5)
    assert(same(NgcFarmCharDB.kills, kills), 'K counts untouched')
end)

test('each old mode: Single Mob, Extended Farm and the old Full value end in the same model', function()
    for _, mode in ipairs({'single', 'ultimate', 'full'}) do
        fresh()
        NgcFarmDB = data224(mode)
        NgcFarmDB.activeFarm = nil
        load()
        local db = NgcFarmDB
        local archived = ns.Recorder.Archived()
        assert(db.mode == nil and db.dataVersion == 3 and #ns.Recorder.List() == 2, mode)
        assert(#archived == 1 and archived[1].key == 113, mode)
        assert(archived[1].kind == (mode == 'single' and 'single' or 'area') and #archived[1].npcs == (mode == 'single' and 1 or 3), mode .. ': ' .. #archived[1].npcs)
    end
    -- A chosen farm of yours stays chosen; an active farm of yours stays active after login.
    fresh()
    NgcFarmDB = data224('ultimate')
    NgcFarmDB.mapSpot, NgcFarmDB.activeFarm, NgcFarmDB.routeNPCs = 'c3', {key = 'c3', name = 'Boars', npcs = {113}}, {113}
    load()
    assert(NgcFarmDB.mapSpot == 'c3' and NgcFarmDB.activeFarm.key == 'c3' and #NgcFarmDB.routeNPCs == 1 and #ns.Recorder.Archived() == 0)
    ns.Session.Restore()
    assert(ns.Session.ActiveFarm() and ns.Session.ActiveFarm().key == 'c3' and ns.Recorder.IsTracking(3))
    ns.Session.Finish()
end)

test('idempotent: a /reload or a second run changes nothing, the snapshot is never written twice', function()
    NgcFarmDB = data224('ultimate')
    load()
    local after = copy(NgcFarmDB)
    local snapshot = NgcFarmDB.backup30
    load(); load()
    assert(ns.Session.migration.status == 'current')
    assert(NgcFarmDB.backup30 == snapshot and same(NgcFarmDB, after), 'nothing changed by a /reload')
    assert(ns.Migrate.Run(NgcFarmDB).status == 'current')
    -- Even when the version is lost, the snapshot of the first run stays and nothing is archived twice.
    NgcFarmDB.dataVersion = nil
    local r = ns.Migrate.Run(NgcFarmDB)
    assert(r.status == 'migrated' and r.archived == 0 and r.imported == 0 and NgcFarmDB.backup30 == snapshot and #ns.Recorder.Archived() == 2)
    assert(same(NgcFarmDB.customFarms, after.customFarms) and same(NgcFarmDB.history, after.history))
end)

test('/ngc backup restore: the 2.x data comes back for a downgrade; 3.0 migrates again later', function()
    local before = data224('ultimate')
    NgcFarmDB = copy(before)
    load()
    local snapshot = NgcFarmDB.backup30
    SlashCmdList.NGCFARM('backup')
    assert(messages[#messages]:find('Migration snapshot from', 1, true) and messages[#messages]:find('NgcFarmDB.backup30', 1, true), messages[#messages])
    -- A session of the imported farm in 3.0: kept when going back too.
    local imp = ns.Recorder.Get(4)
    imp.killCount, imp.seconds, imp.items[8154] = 5, 120, 2
    SlashCmdList.NGCFARM('backup restore')
    assert(messages[#messages]:find('the 2.x data is back', 1, true))
    local db = NgcFarmDB
    assert(db.dataVersion == 2 and db.mode == 'ultimate' and db.killsPerHour == 70 and db.mapSpot == 113 and db.activeFarm.key == 1984 and #db.routeNPCs == 3)
    assert(imp.legacy == nil and imp.killCount == 255 and imp.seconds == 3720 and imp.items[8154] == 42 and imp.npcs[1].count == 250)
    assert(#ns.Recorder.Archived() == 0, 'archive entries of the migration removed')
    assert(db.backup30 == snapshot, 'snapshot kept')
    load()
    assert(ns.Session.migration.status == 'migrated' and db.mode == nil and #ns.Recorder.Archived() == 2 and db.backup30 == snapshot)
    assert(ns.Recorder.Get(4).legacy.killCount == 255, 'set aside again')
    -- No snapshot: nothing to restore.
    fresh(); NgcFarmDB = nil; load()
    SlashCmdList.NGCFARM('backup restore')
    assert(messages[#messages]:find('nothing restored', 1, true))
    SlashCmdList.NGCFARM('backup')
    assert(messages[#messages]:find('No migration snapshot', 1, true))
end)

test('archived farms: preview data, Convert to farm (zero sample, legacy kept apart) and Delete', function()
    NgcFarmDB = data224('ultimate')
    load()
    local R = ns.Recorder
    local list = R.Archived()
    local legacy, kills = R.LegacyObserved(list[2].npcs)
    assert(legacy[113].kills == 40 and kills == 40, 'older drop data of its mobs, shown')
    local farm = R.ConvertArchived(list[2].id)
    assert(farm and farm.name == 'Stonetusk Boar' and farm.zone == 'Elwynn Forest' and #farm.npcs == 3 and farm.npcs[1].count == 0)
    assert(farm.killCount == 0 and farm.seconds == 0 and next(farm.items) == nil and farm.drop == nil, 'nothing modelled becomes yours')
    assert(farm.legacy.source == 'observed' and farm.legacy.observed[113].kills == 40 and farm.converted.key == 113)
    assert(R.Grade(farm.killCount, farm.seconds).key == 'poor' and #R.Archived() == 1 and #R.List() == 3)
    -- Activating it collects a sample of its own from zero.
    assert(ns.Session.ActivateFarm({key = 'c' .. farm.id, name = farm.name, npcs = {113, 525, 30}}) and R.IsTracking(farm.id))
    ns.Session.Finish()
    assert(R.RemoveArchived(R.Archived()[1].id) and #R.Archived() == 0 and not R.RemoveArchived(999))
    assert(NgcFarmDB.observed[113].kills == 40, 'the legacy data itself stays')
end)

test('sample after the migration: only your own kills and time; no historical grade-up notices', function()
    NgcFarmDB = data224('ultimate')
    load()
    local toasts = 0
    ns.SampleToast = {Show = function() toasts = toasts + 1 end}
    local R, S = ns.Recorder, ns.Session
    -- The imported farm had a Gold sample in 2.x (250 kills, 60 min); now Poor - and no notice for anything.
    assert(R.Grade(R.Get(4).killCount, R.Get(4).seconds).key == 'poor' and R.Grade(R.Get(3).killCount, R.Get(3).seconds).key == 'bronze')
    assert(S.ActivateFarm({key = 'c3', name = 'Boars', npcs = {113}}) and R.IsTracking(3))
    R.CheckGrade(); R.CheckGrade()
    assert(toasts == 0, 'activating, regrading or a check never replays a grade')
    load(); R.CheckGrade()
    assert(toasts == 0, 'a /reload neither')
    S.Finish()
    -- Drop chance: corpses with the item / corpses observed, raw counts added (never pieces / kills).
    local farm = R.Get(3)
    local rate = R.DropRate(farm.drop, 769, 113, 'loot')
    assert(rate.hits == 20 and rate.obs == 28 and math.abs(rate.rate - 20 / 28) < 1e-9 and rate.pieces == 25)
    local merged = R.MergeDrop(farm.drop, {v = 1, kills = {[113] = 10}, loot = {obs = {[113] = 10}, empty = {}, hits = {[113] = {[769] = {2, 3}}}}, skin = {obs = {}, hits = {}}, loose = {}, group = 0, hidden = 0})
    local m = R.DropRate(merged, 769, 113, 'loot')
    assert(m.hits == 22 and m.obs == 38 and math.abs(m.rate - 22 / 38) < 1e-9, 'raw counts merged, not averaged percentages')
    assert(math.abs(m.rate - (20 / 28 + 2 / 10) / 2) > 1e-3)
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
