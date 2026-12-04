-- Module shortcuts in the session window (NgcFarm 3.4), on the harness of test_visibility.lua.
-- Run with any Lua 5.1-compatible interpreter or via test_shortcuts.py. Mocked WoW APIs only:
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
        'MobMarkers.lua', 'SessionHUD.lua', 'SampleToast.lua', 'MapOverlay.lua', 'Modules.lua'}) do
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
local function open()
    HUD = ns.SessionHUD
    login()
    local f = hud()
    f.scripts.OnUpdate(f, 0)
    return f
end
local function tick(f, seconds, step)
    step = step or .05
    local t = 0
    while t < seconds - 1e-9 do f.scripts.OnUpdate(f, step); t = t + step end
end
local function alpha(f) return f.fade.alpha end
local function tipText(owner)
    GameTooltip.text, GameTooltip.lines = nil, nil
    owner.scripts.OnEnter(owner)
    return GameTooltip.text
end
local function mouseOff(f)
    for _, r in ipairs(f.mouseRegions) do if r.mouse ~= false then return false end end
    return true
end
local function mouseOn(f)
    for _, r in ipairs(f.mouseRegions) do if r.mouse ~= true then return false end end
    return true
end
local function layoutKey(f)
    return table.concat({f.width, f.height, tostring(f.point[1]), tostring(f.point[4]), tostring(f.point[5]), tostring(HUD.Collapsed())}, ',')
end

-- ---------------------------------------------------------------- 3.4: the client's addon list
-- addons: {name, title, meta = {...}, loaded, lod, enabled, register = fn}; scans counts reads of the list.
local baseFresh2 = fresh
fresh = function(...)
    addons, scans, loads, opened, geterrorhandler = {}, 0, {}, {}, nil
    local function byName(n)
        for i, a in ipairs(addons) do if a.name == n or i == n then return a end end
    end
    C_AddOns = {
        GetNumAddOns = function() scans = scans + 1; return #addons end,
        GetAddOnInfo = function(i)
            local a = byName(i)
            if not a then return nil, nil, nil, false, 'MISSING' end
            local loadable = a.enabled ~= false
            return a.name, a.title or a.name, '', loadable, (not loadable) and 'DISABLED' or (a.lod and not a.loaded and 'DEMAND_LOADED' or nil)
        end,
        GetAddOnMetadata = function(n, field) local a = byName(n); return a and a.meta and a.meta[field] end,
        IsAddOnLoaded = function(n) local a = byName(n); return a and a.loaded or false, a and a.loaded or false end,
        IsAddOnLoadOnDemand = function(n) local a = byName(n); return a and a.lod or false end,
        GetAddOnEnableState = function(n, who) assert(type(n) == 'string'); local a = byName(n); return (a and a.enabled ~= false) and 2 or 0 end,
        LoadAddOn = function(n)
            loads[#loads + 1] = n
            local a = byName(n)
            if not a then return false, 'MISSING' end
            if a.enabled == false then return false, 'DISABLED' end
            a.loaded = true
            if a.register then a.register() end
            events('ADDON_LOADED', n)
            return true
        end,
    }
    baseFresh2(...)
    local F = getmetatable(UIParent)
    function F:CreateTexture() return CreateFrame('Texture', nil, self) end
    function F:SetTexture(t) self.texture = t end
    function F:SetDesaturated(v) self.desaturated = v end
    function F:SetColorTexture() end
    for _, k in ipairs({'SetTexCoord', 'SetAllPoints', 'SetVertexColor', 'GetHighlightTexture', 'SetToplevel', 'Raise'}) do F[k] = function() end end
end

-- A module addon of NgcFarm: its TOC fields, and the registration its code runs when it loads.
local MODULES = {
    mailer = {addon = 'NgcFarm_Mailer', name = 'Mailer', label = 'Mailer', action = 'Open mailer', icon = 'Interface\\AddOns\\NgcFarm_Mailer\\Media\\mailer'},
    destroyer = {addon = 'NgcDestroyer', name = 'NgcDestroyer', label = 'Destroyer', action = 'Open bag cleanup', icon = 'Interface\\AddOns\\NgcDestroyer\\Media\\destroyer'},
    finances = {addon = 'NgcFinances', name = 'Finances', label = 'Finances', action = 'Open account finances', icon = 'Interface\\AddOns\\NgcFinances\\Media\\finances'},
}
local function install(id, opts)
    opts = opts or {}
    local d = MODULES[id] or {addon = 'Ngc_' .. id, name = id, label = id:sub(1, 1):upper() .. id:sub(2), action = 'Open ' .. id, icon = 'Interface\\AddOns\\Ngc_' .. id .. '\\icon'}
    local a = {name = d.addon, title = d.addon, lod = opts.lod, enabled = opts.enabled, loaded = false,
        meta = {['X-NgcFarm-Module'] = id, ['X-NgcFarm-Name'] = d.label, ['X-NgcFarm-Action'] = d.action, IconTexture = d.icon}}
    if opts.noMeta then a.meta = {IconTexture = d.icon} end
    a.register = function()
        local sc = {label = d.label, action = d.action, Open = opts.open or function() opened[#opened + 1] = id; return true end, Hint = opts.hint}
        if opts.shortcut ~= nil then sc = opts.shortcut end
        NgcFarmAPI.RegisterModule({id = id, name = d.name, icon = d.icon, description = 'x', Build = function() end, shortcut = sc})
    end
    addons[#addons + 1] = a
    -- Not load on demand and enabled: loaded with the UI, after NgcFarm (its dependency).
    if not opts.lod and opts.enabled ~= false then a.loaded = true; a.register() end
    return a
end
local function shown(f)
    local out = {}
    for _, b in ipairs(f.shortcuts) do if b.shown and b.entry then out[#out + 1] = b end end
    return out
end
local function ids(f)
    local out = {}
    for _, b in ipairs(shown(f)) do out[#out + 1] = b.entry.id end
    return table.concat(out, ',')
end
local function top(w) return -w.point[3] end          -- TOPLEFT, x, -y
local function left(w) return w.point[2] end
local function vertical(f) HUD:SetCollapsed(true); HUD:SetCollapsedLayout('vertical'); HUD:Refresh(); return f end
local function horizontal(f) HUD:SetCollapsed(true); HUD:SetCollapsedLayout('horizontal'); HUD:Refresh(); return f end
local function ty(line) return -line.point[3] end     -- font strings: TOPLEFT, x, -y

test('three modules: icons in the full window above the statistics, sorted, Mailer / Destroyer / Finances tooltips', function()
    install('mailer'); install('destroyer'); install('finances')
    local f = open()
    assert(ids(f) == 'destroyer,finances,mailer', ids(f))
    local b = shown(f)
    local size = HUD.ShortcutSize()
    for i, x in ipairs(b) do
        assert(x.width == size and x.height == size, 'small square icons')
        assert(left(x) == 10 + (i - 1) * (size + HUD.SHORTCUT_GAP), 'evenly spaced')
        assert(top(x) == top(b[1]), 'one row')
        assert(x.icon and x.icon.texture == MODULES[x.entry.id].icon, 'the module icon')
    end
    assert(top(b[1]) >= ty(f.state) + f.sizes.state, 'under the mode lines')
    local kills = f.statRows.kills.name
    assert(ty(kills) >= top(b[1]) + size + 4, 'the statistics start below the icons')
    assert(tipText(b[3]) == 'Mailer — Open mailer', tostring(GameTooltip.text))
    assert(tipText(b[1]) == 'Destroyer — Open bag cleanup' and tipText(b[2]) == 'Finances — Open account finances')
end)

test('a click opens the module window through its public Open and nothing else', function()
    install('mailer'); install('destroyer'); install('finances')
    local f = open()
    for _, x in ipairs(shown(f)) do
        assert(x.scripts.OnDragStart == nil, 'a click on an icon never moves the window')
        x.scripts.OnClick(x)
    end
    assert(table.concat(opened, ',') == 'destroyer,finances,mailer' and not f.dragging, table.concat(opened, ','))
    assert(#messages == 0, 'no message when it opens')
end)

test('no modules or every icon hidden: no row, no gap, the same height as before 3.4', function()
    local f = open()
    local full = f.height
    horizontal(f); local hz = f.height
    vertical(f); local v = f.height
    assert(#shown(f) == 0 and f.shortcutRows == 0)
    fresh({}, {})
    install('mailer'); install('destroyer'); install('finances')
    f = open()
    local size = HUD.ShortcutSize()
    assert(f.height == full + size + 7, 'full window grows by one row: ' .. f.height .. ' vs ' .. full)
    horizontal(f); assert(f.height == hz + size + 7, 'horizontal bar grows by one row')
    vertical(f); assert(f.height == v + size + 7, 'vertical grows by one row')
    for _, id in ipairs({'mailer', 'destroyer', 'finances'}) do HUD:SetShortcutShown(id, false) end
    assert(#shown(f) == 0 and f.height == v, 'all hidden: the row and its gap go')
    HUD:SetCollapsed(false); assert(f.height == full)
end)

test('every combination of hidden icons in every layout', function()
    install('mailer'); install('destroyer'); install('finances')
    local f = open()
    local list = {'destroyer', 'finances', 'mailer'}
    for _, layout in ipairs({'full', 'horizontal', 'vertical'}) do
        if layout == 'full' then HUD:SetCollapsed(false) elseif layout == 'horizontal' then horizontal(f) else vertical(f) end
        local base
        for mask = 0, 7 do
            local want = {}
            for i, id in ipairs(list) do
                local on = math.floor(mask / 2 ^ (i - 1)) % 2 == 1
                HUD:SetShortcutShown(id, on)
                if on then want[#want + 1] = id end
            end
            HUD:Refresh()
            assert(ids(f) == table.concat(want, ','), layout .. ' mask ' .. mask .. ': ' .. ids(f))
            for i, x in ipairs(shown(f)) do assert(left(x) == 10 + (i - 1) * (HUD.ShortcutSize() + HUD.SHORTCUT_GAP), 'no holes') end
            if mask == 0 then base = f.height else assert(f.height == base + HUD.ShortcutSize() + 7, layout .. ' height ' .. mask) end
        end
    end
    -- Saved by id; on is the default (nothing stored).
    HUD:SetShortcutShown('mailer', false); HUD:SetShortcutShown('finances', true)
    assert(NgcFarmDB.hud.shortcuts.mailer == false and NgcFarmDB.hud.shortcuts.finances == nil)
end)

test('collapsed layouts: icons between the buttons and Total, nothing overlaps; the hover card stays on Total', function()
    install('mailer'); install('destroyer'); install('finances')
    local f = horizontal(open())
    local size, b = HUD.ShortcutSize(), shown(f)
    assert(#b == 3 and top(b[1]) >= 9 + f.sizes.brand, 'under the title row')
    assert(top(b[1]) >= 6 + 18, 'under the header buttons')
    assert(ty(f.bar) >= top(b[1]) + size + 4, 'Total below the icons')
    assert(ty(f.bar) + f.sizes.bar <= f.height, 'fits')
    vertical(f)
    b = shown(f)
    local rec = -f.rec.point[3]
    assert(top(b[1]) >= rec + 18 + 4, 'under the header buttons row')
    assert(ty(f.vtotal) >= top(b[1]) + size + 4, 'Total below the icons')
    assert(-f.barHit.point[3] >= top(b[1]) + size, 'the hover card of Total starts below the icons')
    for _, x in ipairs(b) do assert(left(x) + size <= f.width - 10, 'inside the window') end
end)

test('too narrow: icons wrap to the next row without covering Total', function()
    for i = 1, 9 do install('mod' .. i) end
    local f = vertical(open())
    local size, gap = HUD.ShortcutSize(), HUD.SHORTCUT_GAP
    local b = shown(f)
    assert(#b == 9 and f.shortcutRows >= 2, 'wrapped: ' .. tostring(f.shortcutRows))
    local perRow = math.floor((f.width - 20 + gap) / (size + gap))
    local last = 0
    for i, x in ipairs(b) do
        assert(left(x) + size <= f.width - 10, 'inside the window: ' .. i)
        assert(left(x) == 10 + ((i - 1) % perRow) * (size + gap), 'columns')
        last = math.max(last, top(x) + size)
    end
    assert(ty(f.vtotal) >= last + 4, 'Total below the last row')
    -- The full window is wider: fewer rows.
    HUD:SetCollapsed(false)
    local rows = f.shortcutRows
    assert(rows >= 1 and rows <= 2 and ty(f.statRows.kills.name) >= top(shown(f)[#shown(f)]) + size)
end)

test('load on demand: shown, loaded by the first click, then opened; installed is not loaded', function()
    install('mailer'); install('finances', {lod = true})
    local f = open()
    assert(ids(f) == 'finances,mailer', ids(f))
    local fin = shown(f)[1]
    assert(fin.entry.state == 'loadable' and fin.icon.desaturated == true and fin.icon.texture == MODULES.finances.icon, 'icon from its TOC')
    tipText(fin)
    assert(GameTooltip.text == 'Finances — Open account finances' and find(table.concat(GameTooltip.lines or {}, '|'), 'Loads the module'))
    assert(not NgcFarmAPI or not ns.Modules.Get('finances'), 'not loaded before the click')
    fin.scripts.OnClick(fin)
    assert(loads[1] == 'NgcFinances' and #loads == 1 and ns.Modules.Get('finances'), 'loaded by the click')
    assert(opened[1] == 'finances', 'then opened')
    fin = shown(f)[1]
    assert(fin.entry.state == 'ready' and fin.icon.desaturated == false)
    fin.scripts.OnClick(fin)
    assert(#loads == 1 and opened[2] == 'finances', 'loaded once')
end)

test('disabled or uninstalled: no icon; Options keep the choice; hiding never turns a module off', function()
    install('mailer'); install('destroyer', {enabled = false}); install('finances', {lod = true, enabled = false})
    local f = open()
    assert(ids(f) == 'mailer', ids(f))
    local states = {}
    for _, e in ipairs(ns.Modules.Shortcuts()) do states[#states + 1] = e.id .. '=' .. e.state end
    assert(table.concat(states, ',') == 'destroyer=disabled,finances=disabled,mailer=ready', table.concat(states, ','))
    HUD:SetShortcutShown('mailer', false)
    assert(ids(f) == '' and ns.Modules.Get('mailer'), 'module still loaded')
    -- Uninstalled after a /reload: the choice is kept for when it comes back.
    local db = NgcFarmDB
    fresh(db, {}); install('destroyer')
    f = open()
    assert(ids(f) == 'destroyer' and NgcFarmDB.hud.shortcuts.mailer == false)
    fresh(db, {}); install('mailer'); install('destroyer')
    f = open()
    assert(ids(f) == 'destroyer', 'Mailer back, still hidden: ' .. ids(f))
    -- An old module version without the TOC field: only what registers counts.
    fresh({}, {}); install('mailer', {noMeta = true}); install('finances', {lod = true, noMeta = true})
    f = open()
    assert(ids(f) == 'mailer')
end)

test('context: a module that cannot open now says why in one chat line, never an error', function()
    install('mailer', {open = function() return false, 'Mailer: open a mailbox to prepare mail.' end,
        hint = function() return 'Mailbox closed: opens recipients.' end})
    install('destroyer', {open = function() error('boom') end})
    local f = open()
    local b = shown(f)
    tipText(b[2])
    assert(GameTooltip.text == 'Mailer — Open mailer' and (GameTooltip.lines or {})[1] == 'Mailbox closed: opens recipients.')
    b[2].scripts.OnClick(b[2])
    assert(find(messages[#messages], 'open a mailbox'), tostring(messages[#messages]))
    b[1].scripts.OnClick(b[1])
    assert(find(messages[#messages], 'Destroyer could not be opened'), tostring(messages[#messages]))
    -- Loading fails: a short line too.
    fresh({}, {}); local a = install('finances', {lod = true})
    f = open(); a.enabled = false
    local fin = shown(f)[1]; fin.scripts.OnClick(fin)
    assert(find(messages[#messages], 'Finances could not be loaded'), tostring(messages[#messages]))
end)

test('module API: default shortcut opens the module page; shortcut = false has none; registered later appears', function()
    install('mailer', {shortcut = false})
    local f = open()
    assert(ids(f) == '')
    -- A module without a shortcut table: its name and "Open <name>".
    NgcFarmAPI.RegisterModule({id = 'stash', name = 'Stash', icon = 'x', Build = function() end})
    assert(ids(f) == 'stash', 'appears when it registers: ' .. ids(f))
    local e = shown(f)[1].entry
    assert(e.label == 'Stash' and e.action == 'Open stash')
end)

test('availability is read on events only: never per frame or per refresh', function()
    install('mailer'); install('finances', {lod = true})
    local f = open()
    local n = scans
    assert(n >= 1)
    tick(f, 5); for _ = 1, 20 do HUD:Refresh() end
    HUD:SetCollapsed(true); HUD:SetCollapsed(false)
    assert(scans == n, 'no scan while shown: ' .. (scans - n))
    f:Hide(); f:Show()
    assert(scans == n + 1, 'read again when the window opens')
    events('ADDON_LOADED', 'SomeOtherAddon'); HUD:Refresh()
    assert(scans == n + 1, 'another addon changes nothing')
    events('ADDON_LOADED', 'NgcFinances'); HUD:Refresh()
    assert(scans == n + 2, 'a module addon loading: read again')
end)

test('mouseover and Hide in combat: icons keep the window shown, take no clicks while faded out', function()
    install('mailer'); install('destroyer')
    local f = open()
    HUD:SetMouseover(true)
    hover = f; tick(f, 1)                       -- the cursor over an icon is over the window
    assert(alpha(f) == 1 and shown(f)[1].mouse ~= false)
    hover = nil; tick(f, 1)
    assert(alpha(f) == 0 and mouseOff(f), 'faded: no clicks on icons either')
    -- An icon made while faded out takes no clicks either.
    install('finances'); f.scripts.OnUpdate(f, 0)
    for _, x in ipairs(f.shortcuts) do assert(x.mouse == false, 'new icon faded') end
    hover = f; tick(f, 1); assert(alpha(f) == 1 and mouseOn(f))
    HUD:SetHideInCombat(true); combat = true; events('PLAYER_REGEN_DISABLED')
    assert(not f:IsShown())
    combat = false; events('PLAYER_REGEN_ENABLED'); assert(f:IsShown() and #shown(f) == 3)
end)

test('font sizes and window scale: icons grow with the font, nothing overlaps, scale changes no layout', function()
    install('mailer'); install('destroyer'); install('finances')
    local f = open()
    local last
    for _, size in ipairs({8, 11, 16, 20}) do
        HUD:SetFontSize(size)
        for _, layout in ipairs({'full', 'horizontal', 'vertical'}) do
            if layout == 'full' then HUD:SetCollapsed(false) elseif layout == 'horizontal' then horizontal(f) else vertical(f) end
            local s, b = HUD.ShortcutSize(), shown(f)
            local below = top(b[1]) + s
            local nextLine = layout == 'full' and ty(f.statRows.kills.name) or layout == 'horizontal' and ty(f.bar) or ty(f.vtotal)
            assert(nextLine >= below + 4, layout .. ' ' .. size .. ': no overlap')
            for _, x in ipairs(b) do assert(left(x) + s <= f.width - 10, layout .. ' ' .. size .. ': inside') end
        end
        assert(not last or HUD.ShortcutSize() >= last); last = HUD.ShortcutSize()
    end
    local w, h = f.width, f.height
    for _, scale in ipairs({.6, 1.5, 2}) do HUD:SetScale(scale, true); HUD:Refresh(); assert(f.width == w and f.height == h) end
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
