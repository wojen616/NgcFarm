-- Module shortcuts in the session window (NgcFarm 3.4; 3.7: the module menu behind the NgcFarm icon), on the harness of test_visibility.lua.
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
-- ---------------------------------------------------------------- 3.7: the module menu
-- Mocks for the menu: OnHide runs on Hide (as in the game), frame edges, effective scale, events off.
local baseFresh3 = fresh
fresh = function(...)
    baseFresh3(...)
    local F = getmetatable(UIParent)
    function F:Hide() local was = self.shown; self.shown = false; if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
    function F:UnregisterEvent(k) self.events[k] = nil end
    function F:GetRight() return self.right end
    function F:GetBottom() return self.bottom end
    function F:GetEffectiveScale() return self.effective or 1 end
    function F:GetHeight() return self.height or 100 end
    UIParent.width, UIParent.height = 1920, 1080
    UIParent.GetEffectiveScale = function() return 1 end
    UISpecialFrames = {}
end

local function menu() return HUD.menu end
local function icons()
    local out = {}
    local m = menu()
    if not (m and m.shown) then return out end
    for _, b in ipairs(m.buttons) do if b.shown and b.entry then out[#out + 1] = b end end
    return out
end
local function ids()
    local out = {}
    for _, b in ipairs(icons()) do out[#out + 1] = b.entry.id end
    return table.concat(out, ',')
end
local function click(b) b.scripts.OnClick(b) end
local function openMenu(f) click(f.menu); return menu() end
-- The button's edges on the screen (bottom-left origin) as the game would report them.
local function at(b, left, top) b.left, b.right, b.top, b.bottom = left, left + HUD.MENU_SIZE, top, top - HUD.MENU_SIZE end
local function vertical(f) HUD:SetCollapsed(true); HUD:SetCollapsedLayout('vertical'); HUD:Refresh(); return f end
local function horizontal(f) HUD:SetCollapsed(true); HUD:SetCollapsedLayout('horizontal'); HUD:Refresh(); return f end
local function ty(line) return -line.point[3] end
local function mouseDownAnywhere(m) if m.events.GLOBAL_MOUSE_DOWN then m.scripts.OnEvent(m, 'GLOBAL_MOUSE_DOWN', 'LeftButton') end end

test('header: the NgcFarm icon is the first header button in every layout (3.12); no drag', function()
    install('mailer'); install('destroyer'); install('finances')
    local f = vertical(open())
    local b = f.menu
    assert(b and b:IsShown() and b.icon.texture == HUD.MENU_ICON and HUD.MENU_ICON:find('NgcFarm\\Media\\icon', 1, true), 'NgcFarm icon')
    assert(b.width == HUD.MENU_SIZE and b.height == HUD.MENU_SIZE, 'small button')
    assert(b.point[1] == 'RIGHT' and b.point[2] == f.rec and b.point[4] == -HUD.MENU_OFFSET, 'vertical: first of the header buttons, in their row')
    assert(f.brand.width == f.width - HUD.BRAND_X - 10, 'the title takes its row after the arrow: ' .. tostring(f.brand.width))
    assert(-f.rec.point[3] >= 7 + HUD.MENU_SIZE, 'the header buttons have their own row')
    assert(b.scripts.OnDragStart == nil and b.scripts.OnDragStop == nil, 'a click never starts moving the window')
    click(b); assert(not f.dragging and not f.moving)
    click(b)
    horizontal(f)
    assert(b.point[1] == 'RIGHT' and b.point[2] == f.rec and b.point[4] == -HUD.MENU_OFFSET, 'horizontal: first of the header buttons')
    HUD:SetCollapsed(false); HUD:Refresh()
    assert(b.point[1] == 'RIGHT' and b.point[2] == f.rec, 'full window: first of the header buttons')
    assert(tipText(b) == 'Modules')
end)

test('the old row is gone: every layout as tall as with no modules, statistics move up', function()
    local f = open()
    local full = f.height
    horizontal(f); local hz = f.height
    vertical(f); local v, vTotal = f.height, ty(f.vtotal)
    fresh({}, {})
    install('mailer'); install('destroyer'); install('finances'); for i = 1, 6 do install('mod' .. i) end
    f = open()
    assert(f.height == full, 'full window: ' .. f.height .. ' vs ' .. full)
    horizontal(f); assert(f.height == hz, 'horizontal bar')
    vertical(f); assert(f.height == v and ty(f.vtotal) == vTotal, 'vertical: Total right under the header buttons')
    assert(ty(f.vgph) == -f.rec.point[3] + 18 + 8, 'GP/H right under the buttons row')
    assert(f.shortcuts == nil, 'no icons in the window itself')
    for _, region in ipairs({f.vgph, f.vtotal, f.vkills}) do assert(region:IsShown()) end
end)

test('menu: a grid of at most four columns, Farms first, as tall as the icons need, no holes', function()
    install('mailer'); install('destroyer'); install('finances')
    local f = vertical(open())
    local m = openMenu(f)
    assert(m and m:IsShown() and ids() == 'farms,destroyer,finances,mailer', ids())
    local size, gap, pad = HUD.MenuIconSize(), HUD.MENU_GAP, HUD.MENU_PAD
    assert(m.cols == 4 and m.rows == 1 and m.width == pad * 2 + 4 * size + 3 * gap and m.height == pad * 2 + size, 'one row of 4')
    for i, b in ipairs(icons()) do
        assert(b.width == size and b.height == size and b.point[2] == pad + (i - 1) * (size + gap) and b.point[3] == -pad, 'cell ' .. i)
        assert(b.icon.texture == (i == 1 and ns.Modules.FARMS.icon or MODULES[b.entry.id].icon), 'its own icon')
    end
    click(f.menu)
    install('mod1'); install('mod2')        -- six icons: two rows, the second one with two
    m = openMenu(f)
    assert(#icons() == 6 and m.cols == 4 and m.rows == 2 and m.height == pad * 2 + 2 * size + gap, 'two rows')
    local b = icons()
    assert(b[5].point[2] == pad and b[5].point[3] == -(pad + size + gap) and b[6].point[2] == pad + size + gap, 'second row from the left')
    click(f.menu); HUD:SetShortcutShown('mod1', false); HUD:SetShortcutShown('destroyer', false)
    m = openMenu(f)
    assert(ids() == 'farms,finances,mailer,mod2' and m.rows == 1, 'hidden icons leave no hole: ' .. ids())
    click(f.menu); HUD:SetShortcutShown('mod2', false); HUD:SetShortcutShown('mailer', false)
    m = openMenu(f)
    assert(m.cols == 2 and m.width == pad * 2 + 2 * size + gap, 'fewer icons: a narrower menu')
end)

test('menu: only modules that are available; disabled or missing addons leave no empty place', function()
    install('mailer'); install('destroyer', {enabled = false}); install('finances', {lod = true, enabled = false})
    local f = open()
    openMenu(f)
    assert(ids() == 'farms,mailer', ids())
    click(f.menu)
    for _, id in ipairs({'farms', 'mailer'}) do HUD:SetShortcutShown(id, false) end
    assert(not f.menu:IsShown(), 'nothing to show: no button')
    vertical(f); assert(f.brand.width == f.width - HUD.BRAND_X - 10, 'the title takes its row after the arrow')
    click(f.menu); assert(not (menu() and menu():IsShown()), 'a hidden button opens nothing')
    HUD:SetShortcutShown('mailer', true); assert(f.menu:IsShown())
end)

test('tooltips: name, short description and the action; the module\'s own context line', function()
    install('mailer', {hint = function() return 'Mailbox closed: opens recipients.' end})
    local f = open()
    openMenu(f)
    local farms, mailer = icons()[1], icons()[2]
    assert(tipText(farms) == 'Farms' and GameTooltip.lines[1] == ns.Modules.FARMS.description, tostring(GameTooltip.lines and GameTooltip.lines[1]))
    assert(find(GameTooltip.lines[2], 'Open farm list'))
    assert(tipText(mailer) == 'Mailer', tostring(GameTooltip.text))
    local text = table.concat(GameTooltip.lines, '|')
    assert(find(text, 'x|') and find(text, 'Click: Open mailer.') and find(text, 'Mailbox closed'), text)
    -- Not loaded yet (load on demand): the description comes from its TOC.
    fresh({}, {}); local a = install('finances', {lod = true}); a.meta.Notes = 'Gold of your whole account.'
    f = open(); openMenu(f)
    tipText(icons()[2])
    text = table.concat(GameTooltip.lines, '|')
    assert(GameTooltip.text == 'Finances' and find(text, 'Gold of your whole account.') and find(text, 'Loads the module'), text)
end)

test('choosing a module opens it through its public Open, closes the menu, nothing else', function()
    install('mailer'); install('destroyer'); install('finances')
    local f = open()
    openMenu(f)
    for _, b in ipairs(icons()) do assert(b.scripts.OnDragStart == nil, 'icons never move anything') end
    click(icons()[4])
    assert(table.concat(opened, ',') == 'mailer' and not menu():IsShown(), 'opened, menu closed')
    for _, id in ipairs({'destroyer', 'finances'}) do
        openMenu(f)
        for _, b in ipairs(icons()) do if b.entry.id == id then click(b) end end
        assert(not menu():IsShown())
    end
    assert(table.concat(opened, ',') == 'mailer,destroyer,finances' and #messages == 0 and not f.dragging, table.concat(opened, ','))
    -- Farms: the main window on the farm list.
    local listed = 0
    ns.UI = {OpenFarmList = function() listed = listed + 1 end}
    openMenu(f); click(icons()[1])
    assert(listed == 1 and not menu():IsShown())
end)

test('load on demand from the menu: loaded by the first click, then opened; a failure says why in chat', function()
    install('mailer'); install('finances', {lod = true})
    local f = open()
    openMenu(f)
    local fin = icons()[2]
    assert(fin.entry.id == 'finances' and fin.entry.state == 'loadable' and fin.icon.desaturated == true)
    click(fin)
    assert(loads[1] == 'NgcFinances' and opened[1] == 'finances' and not menu():IsShown())
    openMenu(f)
    fin = icons()[2]
    assert(fin.entry.state == 'ready' and fin.icon.desaturated == false)
    click(fin); assert(#loads == 1 and opened[2] == 'finances')
    fresh({}, {})
    install('mailer', {open = function() return false, 'Mailer: open a mailbox to prepare mail.' end})
    install('destroyer', {open = function() error('boom') end})
    f = open(); openMenu(f)
    click(icons()[3]); assert(find(messages[#messages], 'open a mailbox'), tostring(messages[#messages]))
    openMenu(f); click(icons()[2]); assert(find(messages[#messages], 'Destroyer could not be opened'), tostring(messages[#messages]))
end)

test('closing: the button again, a click outside, Escape, the window hidden, faded out or hidden by a fight', function()
    install('mailer'); install('destroyer')
    local f = open()
    local m = openMenu(f)
    assert(m:IsShown() and m.events.GLOBAL_MOUSE_DOWN, 'listens for clicks while open')
    click(f.menu); assert(not m:IsShown() and not m.events.GLOBAL_MOUSE_DOWN, 'second click closes; stops listening')
    -- A click outside closes; inside the menu or on the button it does not (the button toggles itself).
    openMenu(f)
    hover = m; mouseDownAnywhere(m); assert(m:IsShown(), 'inside the menu')
    hover = f.menu; mouseDownAnywhere(m); assert(m:IsShown(), 'on the button: its own click decides')
    click(f.menu); assert(not m:IsShown())
    openMenu(f)
    hover = nil; mouseDownAnywhere(m); assert(not m:IsShown(), 'outside')
    -- Escape: the game hides the frames of UISpecialFrames.
    openMenu(f)
    local listed = false
    for _, name in ipairs(UISpecialFrames) do if name == 'NgcFarmModuleMenu' and _G[name] == m then listed = true; _G[name]:Hide() end end
    assert(listed and not m:IsShown(), 'Escape')
    -- The window closed: the menu goes and is not back when the window comes back.
    openMenu(f)
    HUD:SetVisible(false); assert(not f:IsShown() and not m:IsShown(), 'closed with the window')
    HUD:SetVisible(true); assert(f:IsShown() and not m:IsShown(), 'stays closed')
    -- Hide in combat.
    HUD:SetHideInCombat(true); openMenu(f); combat = true; events('PLAYER_REGEN_DISABLED')
    assert(not f:IsShown() and not m:IsShown())
    combat = false; events('PLAYER_REGEN_ENABLED'); HUD:SetHideInCombat(false)
    -- Show on mouseover: an open menu keeps the window shown; a faded-out window closes it.
    HUD:SetMouseover(true); hover = f; tick(f, 1)
    openMenu(f); hover = m; tick(f, 3)
    assert(alpha(f) == 1 and m:IsShown(), 'the cursor on the menu keeps the window')
    hover = nil; mouseDownAnywhere(m); tick(f, 3)
    assert(alpha(f) == 0 and not m:IsShown() and mouseOff(f), 'faded out: closed, no clicks')
end)

test('placement: beside the button, opening where there is room, never off the screen', function()
    local P = HUD.MenuPlacement
    local w, h, sw, sh = 140, 72, 1920, 1080
    local function b(left, top) return {left = left, right = left + 18, top = top, bottom = top - 18} end
    local l, t, v, hz = P(b(900, 600), w, h, sw, sh, 3)
    assert(v == 'down' and hz == 'left' and t == 579 and l + w == 918, 'normal: below, right edges together')
    l, t, v = P(b(900, 60), w, h, sw, sh, 3)
    assert(v == 'up' and t == 60 + 3 + h and t - h >= 0, 'bottom edge: above')
    l, t, v, hz = P(b(40, 600), w, h, sw, sh, 3)
    assert(hz == 'right' and l == 40 and l + w <= sw, 'left edge: grows to the right')
    l, t = P(b(1910, 1080), w, h, sw, sh, 3)
    assert(l + w <= sw and t <= sh and t - h >= 0, 'top-right corner: inside')
    l, t = P(b(-30, 20), w, h, sw, sh, 3)
    assert(l >= 0 and t - h >= 0 and t <= sh, 'button partly off the screen: menu inside')
    l, t = P(b(500, 50), w, 2000, sw, sh, 3)
    assert(t == sh, 'taller than the screen: from its top')
    -- Every spot of the button on a coarse grid: always inside.
    for x = -18, 1920, 97 do for y = 0, 1100, 61 do
        l, t = P(b(x, y), w, h, sw, sh, 3)
        assert(l >= 0 and l + w <= sw and t <= sh and t - h >= 0, 'inside at ' .. x .. ',' .. y)
    end end
end)

test('placement in the game: follows the button when the window moves, with the window and UI scale', function()
    install('mailer'); install('destroyer'); install('finances')
    local f = vertical(open())
    local m = openMenu(f)
    local function pos() m.scripts.OnUpdate(m, .02); return m.point end
    at(f.menu, 900, 600)
    local p = pos()
    assert(p[1] == 'TOPLEFT' and p[2] == UIParent and p[3] == 'BOTTOMLEFT' and p[4] + m.width == 918 and p[5] == 600 - 18 - 3 and m.vdir == 'down', 'under the button')
    at(f.menu, 900, 40)                      -- moved to the bottom edge
    p = pos(); assert(m.vdir == 'up' and p[5] == 40 + 3 + m.height, 'above the button')
    at(f.menu, 10, 600)                      -- the left edge
    p = pos(); assert(m.hdir == 'right' and p[4] == 10, 'to the right')
    -- Window scale 2 (its own units are halved on the screen): the screen is 960 x 540 of them.
    f.effective = 2
    at(f.menu, 940, 530)
    p = pos()
    assert(p[4] >= 0 and p[4] + m.width <= 960 and p[5] <= 540 and p[5] - m.height >= 0, 'inside at scale 2')
    -- UI scale .64: more units on the screen.
    f.effective = .64; UIParent.GetEffectiveScale = function() return .64 end
    at(f.menu, 1900, 1060)
    p = pos(); assert(p[4] + m.width <= 1920 and p[5] <= 1080, 'inside at UI scale .64')
    -- Not placed again while nothing moved.
    local placed = m.point; m.scripts.OnUpdate(m, .02); assert(m.point == placed)
    assert(m.parent == f, 'a child of the window: same scale, fades with it')
end)

test('availability is read on events only: never per frame, refresh or menu open', function()
    install('mailer'); install('finances', {lod = true})
    local f = open()
    local n = scans
    assert(n >= 1)
    tick(f, 5); for _ = 1, 20 do HUD:Refresh() end
    openMenu(f); click(f.menu); openMenu(f); menu().scripts.OnUpdate(menu(), .1)
    HUD:SetCollapsed(true); HUD:SetCollapsed(false)
    assert(scans == n, 'no scan while shown: ' .. (scans - n))
    f:Hide(); f:Show()
    assert(scans == n + 1, 'read again when the window opens')
    events('ADDON_LOADED', 'SomeOtherAddon'); HUD:Refresh()
    assert(scans == n + 1, 'another addon changes nothing')
    events('ADDON_LOADED', 'NgcFinances'); HUD:Refresh()
    assert(scans == n + 2, 'a module addon loading: read again')
end)

test('a module registered later appears in the open menu; shortcut = false has none', function()
    install('mailer', {shortcut = false})
    local f = open()
    openMenu(f)
    assert(ids() == 'farms')
    NgcFarmAPI.RegisterModule({id = 'buff', name = 'Buff', icon = 'Interface\\AddOns\\NgcFarm_Buff\\Media\\buff', description = 'Buffs before a pull.', Build = function() end})
    assert(ids() == 'farms,buff', 'appears while open: ' .. ids())
    local e = icons()[2].entry
    assert(e.label == 'Buff' and e.action == 'Open buff' and e.description == 'Buffs before a pull.')
end)

test('font sizes and window scale: icons grow with the font; scale changes no layout', function()
    install('mailer'); install('destroyer'); install('finances')
    local f = open()
    local last
    for _, size in ipairs({8, 11, 16, 20}) do
        HUD:SetFontSize(size)
        local m = openMenu(f)
        local s = HUD.MenuIconSize()
        assert(icons()[1].width == s and m.width == HUD.MENU_PAD * 2 + 4 * s + 3 * HUD.MENU_GAP)
        assert(not last or s >= last); last = s
        click(f.menu)
    end
    for _, layout in ipairs({'full', 'horizontal', 'vertical'}) do
        if layout == 'full' then HUD:SetCollapsed(false); HUD:Refresh() elseif layout == 'horizontal' then horizontal(f) else vertical(f) end
        local w, h = f.width, f.height
        for _, scale in ipairs({.6, 1.5, 2}) do HUD:SetScale(scale, true); HUD:Refresh(); assert(f.width == w and f.height == h, layout) end
        HUD:SetScale(1, true)
    end
end)

local failed = 0
test('3.12: modules are listed by their short name (Buff, not NgcFarm Buff) and sorted by it', function()
    MODULES.buff = {addon = 'NgcFarm_Buff', name = 'NgcFarm Buff', label = 'Buff', action = 'Open buff options', icon = 'Interface\\AddOns\\NgcFarm_Buff\\Media\\buff'}
    install('mailer'); install('buff'); install('destroyer')
    local M = ns.Modules
    local names = {}
    for _, m in ipairs(M.List()) do names[#names + 1] = M.Label(m) end
    assert(table.concat(names, ',') == 'Buff,Destroyer,Mailer', table.concat(names, ','))
    MODULES.buff = nil
end)

test('3.13: Micro has the module menu button on the right: menu, R, X; it opens the menu; none without icons', function()
    install('mailer'); install('destroyer')
    local f = open()
    HUD:SetCollapsedLayout('micro'); HUD:SetCollapsed(true); HUD:Refresh()
    local b = f.menu
    assert(b:IsShown() and b.point[1] == 'TOPLEFT', 'shown in Micro')
    local mx = b.point[2]
    assert(f.microTime.point[2] + f.microTimeWidth <= mx and mx + HUD.MENU_SIZE < f.microReset.point[2] and f.microReset.point[2] < f.close.point[2], 'menu, R, X after the time')
    assert(f.barHit.point[2] + f.barHit.width < mx, 'the hover area ends before the menu button')
    assert(f.close.point[2] + 20 <= f.width - HUD.GRIP_COLLAPSED[1] - 1, 'inside the window')
    local w = f.width
    local m = openMenu(f)
    assert(m and m:IsShown() and ids() == 'farms,destroyer,mailer', 'the same menu: ' .. ids())
    click(f.menu)
    for _, id in ipairs({'farms', 'mailer', 'destroyer'}) do HUD:SetShortcutShown(id, false) end
    assert(not f.menu:IsShown() and f.width == w - HUD.MENU_SIZE - 3, 'no icons: no button and no room kept')
    HUD:SetShortcutShown('mailer', true)
    assert(f.menu:IsShown() and f.width == w)
    -- Back to the full window: the menu button in the header row again, hanging on Rec.
    HUD:SetCollapsed(false); HUD:Refresh()
    assert(f.menu.point[1] == 'RIGHT' and f.menu.point[2] == f.rec, 'full window: first of the header buttons')
end)

for _, name in ipairs(order) do
    fresh({}, {})
    serial = 0
    local ok, err = pcall(tests[name])
    if ok then print('ok   ' .. name) else failed = failed + 1; print('FAIL ' .. name .. '\n     ' .. tostring(err)) end
end
print(string.format('%d tests, %d failed', #order, failed))
TEST_FAILURES = failed
if failed > 0 and os.exit and not NO_EXIT then os.exit(1) end
