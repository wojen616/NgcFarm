-- Session window visibility: Show on mouseover (the eye) and Hide in combat (NgcFarm 2.22).
-- Run with any Lua 5.1-compatible interpreter or via test_visibility.py. Mocked WoW APIs only:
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

test('the eye: between R and Rec, off by default, tooltips, a gold border while on, saved', function()
    NgcFarmDB.recording = true
    local f = open()
    assert(f.eye and f.eye:IsShown() and f.eye.point[2] == f.rec and f.eye.point[3] == 'LEFT', 'beside Rec')
    assert(f.passiveReset:IsShown() and f.passiveReset.point[4] < f.resume.point[4] and f.resume.point[4] < f.eye.point[4], 'R, (pictogram), eye, Rec')
    assert(not HUD.Mouseover() and NgcFarmDB.hud.mouseover == nil and not f.eye.active, 'off by default')
    assert(tipText(f.eye) == 'Show on mouseover: Off' and GameTooltip.lines == nil, tostring(GameTooltip.text))
    f.eye.scripts.OnClick(f.eye)
    assert(HUD.Mouseover() and NgcFarmDB.hud.mouseover == true and f.eye.active, 'on and saved')
    assert(GameTooltip.text == 'Show on mouseover: On', 'the open tooltip follows the click')
    f.eye.scripts.OnLeave(f.eye)
    assert(tipText(f.eye) == 'Show on mouseover: On')
    f.eye.scripts.OnLeave(f.eye)
    -- Every mode shows the eye: a session (no R), collapsed.
    ns.Session.Start(true); HUD:Refresh()
    assert(f.eye:IsShown() and not f.passiveReset:IsShown())
    HUD:SetCollapsedLayout('horizontal'); HUD:SetCollapsed(true); HUD:Refresh()
    assert(f.eye:IsShown() and f.eye.point[2] == f.rec and f.width >= HUD.BAR_WIDTH)
    -- /reload: the choice is kept, the eye painted.
    reload()
    f = ns.SessionHUD.frame
    assert(NgcFarmDB.hud.mouseover == true and ns.SessionHUD.Mouseover() and f.eye.active)
end)

test('mouseover: shown on the cursor, faded out after a delay, size, place and collapse kept', function()
    local f = open()
    HUD:SetMouseover(true)
    assert(alpha(f) == 1, 'switched on by hand: seen at first')
    local before = layoutKey(f)
    tick(f, .25)
    assert(alpha(f) == 1, 'still waiting (0.3 s delay)')
    tick(f, .1)
    assert(alpha(f) < 1 and alpha(f) > 0, 'fading out: ' .. alpha(f))
    tick(f, .2)
    assert(alpha(f) == 0 and f:IsShown(), 'faded out, still a shown frame (its rectangle is the mouse area)')
    assert(mouseOff(f), 'an unseen window takes no clicks')
    assert(layoutKey(f) == before, 'size, position and collapse untouched')
    -- The cursor over its rectangle: fade-in within 0.15 s, clicks again at once.
    hover = f; tick(f, .05)
    assert(alpha(f) > 0 and alpha(f) < 1 and mouseOn(f), 'fading in')
    tick(f, .1)
    assert(alpha(f) == 1)
    -- Header, texts and buttons are inside the rectangle: no flicker while moving between them.
    for _ = 1, 40 do f.scripts.OnUpdate(f, .05); assert(alpha(f) == 1) end
    -- Leaving and coming back within the delay cancels the hide.
    hover = nil; tick(f, .2)
    hover = f; tick(f, .05)
    hover = nil; tick(f, .2)
    assert(alpha(f) == 1 and f.fade.wait and f.fade.wait > .05, 'the delay started again')
    hover = f; tick(f, .5)
    assert(alpha(f) == 1 and f.fade.wait == nil)
    -- Collapsed: the same, with the collapsed window's own size.
    HUD:SetCollapsed(true); HUD:Refresh()
    local bar = layoutKey(f)
    hover = nil; tick(f, 1)
    assert(alpha(f) == 0 and layoutKey(f) == bar and HUD.Collapsed())
    hover = f; tick(f, .2)
    assert(alpha(f) == 1 and layoutKey(f) == bar)
end)

test('mouseover: kept while moving, while a button pressed on it is down and while its pop-up is open; tooltips do not keep it', function()
    NgcFarmDB.recording = true
    local f = open()
    HUD:SetMouseover(true)
    -- Moving by the header, the cursor running ahead of the window.
    hover = f; tick(f, .2)
    f.head.scripts.OnDragStart(f.head)
    assert(f.moving and f.dragging)
    hover = nil; tick(f, 1)
    assert(alpha(f) == 1, 'not hidden while moving')
    f.head.scripts.OnDragStop(f.head)
    assert(not f.moving and NgcFarmDB.hud.point ~= nil)
    tick(f, .6)
    assert(alpha(f) == 0, 'hidden once the move ends and the cursor is away')
    -- A press that began on the window (a button held down, the cursor slipping off).
    hover = f; tick(f, .2)
    buttonDown = true; tick(f, .05)
    hover = nil; tick(f, 1)
    assert(alpha(f) == 1, 'kept while the button is held')
    buttonDown = false; tick(f, .6)
    assert(alpha(f) == 0)
    -- A press that began elsewhere does not keep it.
    buttonDown = true; tick(f, .05); hover = f; tick(f, .2); hover = nil; tick(f, .6)
    assert(alpha(f) == 0, 'a drag from outside passing over it: no hold')
    buttonDown = false
    -- Rec's choice open: kept until it closes.
    hover = f; tick(f, .2)
    f.rec.scripts.OnClick()
    local p = HUD.choice
    assert(p and p:IsShown())
    hover = nil; tick(f, 1)
    assert(alpha(f) == 1, 'its own pop-up keeps it')
    p.cancel.scripts.OnClick()
    tick(f, .6)
    assert(alpha(f) == 0)
    -- A tooltip of one of its lines: shown, the cursor leaves, the window goes anyway.
    hover = f; tick(f, .2)
    f.barHit.scripts.OnEnter(f.barHit)
    hover = nil
    f.barHit.scripts.OnLeave(f.barHit)
    tick(f, .6)
    assert(alpha(f) == 0 and not f.barHit.hovered)
    -- The same while GameTooltip stays up (owned by something else).
    GameTooltip:Show(); hover = f; tick(f, .2); hover = nil; tick(f, .6)
    assert(alpha(f) == 0, 'a tooltip on screen changes nothing')
end)

test('mouseover off: back to normal at once, pending fade cancelled; tracking never stops', function()
    local f = open()
    local S = ns.Session
    HUD:SetMouseover(true)
    tick(f, .4)
    assert(alpha(f) > 0 and alpha(f) < 1, 'mid fade-out')
    HUD:SetMouseover(false)
    assert(alpha(f) == 1 and f.fade.wait == nil and f.fade.target == 1 and mouseOn(f))
    tick(f, 2)
    assert(alpha(f) == 1, 'nothing left running')
    -- Hidden: kills, loot, time and the texts go on.
    HUD:SetMouseover(true); tick(f, 1)
    assert(alpha(f) == 0 and S.IsPassive())
    local kills = S.GetReport().kills
    kill(113); kill(113); clock = clock + 120
    tick(f, 1.1)
    assert(S.GetReport().kills == kills + 2 and S.IsRunning(), 'tracking runs while unseen')
    assert(f.statRows.kills.value:GetText() == tostring(kills + 2), f.statRows.kills.value:GetText())
    -- Recording and an active farm go on as well.
    NgcFarmDB.recording = true
    assert(ns.Recorder:Start())
    local k0 = S.GetReport().kills
    kill(113); clock = clock + 60; tick(f, 1.1)
    assert(ns.Recorder.IsRecording() and S.GetReport().kills == k0 + 1 and S.GetReport().context == 'recording' and alpha(f) == 0)
end)

test('X closes for good: the cursor over the old place opens nothing; opening again keeps Show on mouseover', function()
    local f = open()
    HUD:SetMouseover(true); tick(f, 1)
    hover = f; tick(f, .2)
    f.close.scripts.OnClick()
    assert(not f:IsShown() and NgcFarmDB.hud.visible == false)
    hover = f
    events('PLAYER_ENTERING_WORLD'); events('PLAYER_REGEN_DISABLED'); events('PLAYER_REGEN_ENABLED')
    assert(not f:IsShown(), 'a closed window stays closed')
    hover = nil
    SlashCmdList.NGCFARM('hud')
    assert(f:IsShown() and NgcFarmDB.hud.visible == true and alpha(f) == 1 and HUD.Mouseover(), 'opened: seen at first, mouseover still on')
    tick(f, .6)
    assert(alpha(f) == 0, 'then the mouseover mode as set')
    SlashCmdList.NGCFARM('hud')
    assert(not f:IsShown() and NgcFarmDB.hud.visible == false, 'the slash command closes a faded-out window too')
end)

test('Hide in combat: off by default; on hides the whole window for the fight, no mouse area; after it back by the other settings', function()
    local f = open()
    assert(not HUD.HideInCombat() and NgcFarmDB.hud.hideInCombat == nil)
    events('PLAYER_REGEN_DISABLED')
    assert(f:IsShown() and alpha(f) == 1, 'off: a fight changes nothing')
    events('PLAYER_REGEN_ENABLED')
    HUD:SetHideInCombat(true)
    assert(NgcFarmDB.hud.hideInCombat == true and f:IsShown(), 'switched on out of combat: still shown')
    combat = true; events('PLAYER_REGEN_DISABLED')
    assert(not f:IsShown(), 'hidden in combat')
    hover = f
    HUD:SetVisible(true)
    assert(not f:IsShown(), 'opening it during the fight does not show it')
    combat = false; events('PLAYER_REGEN_ENABLED')
    assert(f:IsShown() and alpha(f) == 1, 'mouseover off: shown after the fight')
    -- With Show on mouseover: after the fight seen only with the cursor on it.
    HUD:SetMouseover(true); tick(f, 1); hover = nil
    combat = true; events('PLAYER_REGEN_DISABLED'); assert(not f:IsShown())
    combat = false; events('PLAYER_REGEN_ENABLED')
    assert(f:IsShown() and alpha(f) == 0 and mouseOff(f), 'cursor away: not seen, takes no clicks')
    hover = f; tick(f, .2); assert(alpha(f) == 1)
    combat = true; events('PLAYER_REGEN_DISABLED'); assert(not f:IsShown())
    combat = false; events('PLAYER_REGEN_ENABLED')
    assert(f:IsShown() and f.fade.target == 1, 'cursor on it when the fight ends: fades in')
    tick(f, .2); assert(alpha(f) == 1)
    -- Closed with X before the fight: stays closed after it.
    f.close.scripts.OnClick()
    combat = true; events('PLAYER_REGEN_DISABLED'); combat = false; events('PLAYER_REGEN_ENABLED')
    assert(not f:IsShown() and NgcFarmDB.hud.visible == false)
end)

test('fights during fade-in, fade-out and a move; settings changed mid-fight; tracking goes on', function()
    local f = open()
    local S = ns.Session
    HUD:SetHideInCombat(true); HUD:SetMouseover(true)
    -- During the fade-out.
    tick(f, .4); assert(alpha(f) > 0 and alpha(f) < 1)
    combat = true; events('PLAYER_REGEN_DISABLED')
    assert(not f:IsShown() and f.fade.wait == nil and alpha(f) == 0, 'hidden, nothing pending')
    hover = f
    assert(not f:IsShown(), 'the cursor over the old place shows nothing in combat')
    local kills = S.GetReport().kills
    kill(113); clock = clock + 30
    assert(S.GetReport().kills == kills + 1, 'counting while hidden')
    combat = false; events('PLAYER_REGEN_ENABLED')
    assert(f:IsShown() and f.fade.target == 1)
    -- During the fade-in.
    hover = nil; tick(f, 1); hover = f; tick(f, .05)
    assert(alpha(f) > 0 and alpha(f) < 1, 'mid fade-in')
    combat = true; events('PLAYER_REGEN_DISABLED')
    assert(not f:IsShown() and alpha(f) == 0)
    combat = false; events('PLAYER_REGEN_ENABLED'); tick(f, .2)
    assert(alpha(f) == 1)
    -- During a move: the move ends where it is, the place is saved, then hidden.
    f.head.scripts.OnDragStart(f.head)
    assert(f.dragging)
    NgcFarmDB.hud.point = nil
    combat = true; events('PLAYER_REGEN_DISABLED')
    assert(not f:IsShown() and not f.dragging and not f.moving and NgcFarmDB.hud.point ~= nil, 'move finished and saved')
    combat = false; events('PLAYER_REGEN_ENABLED')
    -- During a resize by the grip.
    hover = f; tick(f, .2)
    f.grip.scripts.OnMouseDown(f.grip, 'LeftButton')
    assert(f.grip.start and f.grip.scripts.OnUpdate)
    combat = true; events('PLAYER_REGEN_DISABLED')
    assert(not f:IsShown() and f.grip.start == nil and f.grip.scripts.OnUpdate == nil and NgcFarmDB.hud.scale == f:GetScale(), 'resize finished')
    -- Hide in combat switched off mid-fight: shown at once by the mouseover rule.
    hover = nil
    HUD:SetHideInCombat(false)
    assert(f:IsShown() and alpha(f) == 0, 'off mid-fight: back to Show on mouseover (cursor away)')
    HUD:SetHideInCombat(true)
    assert(not f:IsShown(), 'on mid-fight: hidden at once')
    HUD:SetMouseover(false)
    assert(not f:IsShown(), 'the mouseover switch does not show it during the fight')
    combat = false; events('PLAYER_REGEN_ENABLED')
    assert(f:IsShown() and alpha(f) == 1)
end)

test('/reload during a fight starts hidden; the end of the fight shows it; settings are saved', function()
    local f = open()
    HUD:SetHideInCombat(true)
    combat = true; events('PLAYER_REGEN_DISABLED')
    events('PLAYER_LOGOUT')
    fresh(NgcFarmDB, NgcFarmCharDB)
    combat = true
    login()
    f = ns.SessionHUD.frame
    assert(f and not f:IsShown() and NgcFarmDB.hud.hideInCombat == true and NgcFarmDB.hud.visible == true, 'created, hidden by the fight')
    combat = false; events('PLAYER_REGEN_ENABLED')
    assert(f:IsShown() and f.fade.alpha == 1)
    -- Show on mouseover after a /reload: seen only with the cursor on it.
    ns.SessionHUD:SetMouseover(true)
    events('PLAYER_LOGOUT'); fresh(NgcFarmDB, NgcFarmCharDB); login()
    f = ns.SessionHUD.frame
    assert(f:IsShown() and f.fade.alpha == 0 and NgcFarmDB.hud.mouseover == true)
end)

test('no invisible frame takes clicks: faded out or hidden by a fight', function()
    local f = open()
    HUD:SetMouseover(true); tick(f, 1)
    assert(alpha(f) == 0 and mouseOff(f) and #f.mouseRegions >= 15, 'every mouse area is off (' .. #f.mouseRegions .. ')')
    HUD:SetHideInCombat(true)
    combat = true; events('PLAYER_REGEN_DISABLED')
    assert(not f:IsShown())
    -- No other frame of the addon shows up in its place.
    for _, fr in ipairs(frames) do
        if fr ~= f and fr.parent == UIParent and fr.shown and fr.kind ~= 'GameTooltip' then
            assert(not (fr.mouse and fr.width == f.width and fr.height == f.height), 'no stand-in overlay')
        end
    end
    combat = false; events('PLAYER_REGEN_ENABLED')
    assert(f:IsShown() and alpha(f) == 0 and mouseOff(f))
end)

-- ---------------------------------------------------------------- 2.23: vertical collapsed layout
local function plain(text) return (tostring(text or ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('|T.-|t', '')) end
local function y(line) return -line.point[3] end
local function vertical(f)
    HUD:SetCollapsed(true)
    HUD:SetCollapsedLayout('vertical')
    HUD:Refresh()
    return f
end

test('vertical layout: six rows in order, the same buttons, narrower and taller, saved; Vertical is the default (3.10)', function()
    NgcFarmDB.recording = true
    local f = open()
    assert(HUD.CollapsedLayout() == 'vertical' and NgcFarmDB.hud.collapsedLayout == nil, '3.10: vertical by default')
    HUD:SetCollapsed(true); HUD:Refresh()
    assert(HUD.Vertical() and f.vtotal:IsShown() and not f.bar:IsShown(), 'collapsing with no saved layout gives the vertical panel')
    HUD:SetCollapsed(false); HUD:SetCollapsedLayout('horizontal')
    assert(HUD.CollapsedLayout() == 'horizontal' and NgcFarmDB.hud.collapsedLayout == 'horizontal', 'a manual choice of Horizontal is kept')
    kill(113); kill(113); xp(400); clock = clock + 600
    HUD:SetCollapsed(true); HUD:Refresh()
    local hw, hh = f.width, f.height
    local rec, recClick, eye, sessionID, kills = f.rec, f.rec.scripts.OnClick, f.eye, ns.Session.Current().id, ns.Session.GetReport().kills
    HUD:SetCollapsedLayout('vertical'); HUD:Refresh()
    assert(NgcFarmDB.hud.collapsedLayout == 'vertical' and HUD.Vertical())
    assert(f.width < hw and f.height > hh, 'narrower and taller: ' .. f.width .. 'x' .. f.height .. ' vs ' .. hw .. 'x' .. hh)
    -- Row 1: NgcFarm  Passive (the passive session is the current mode).
    assert(plain(f.brand:GetText()) == 'NgcFarm  Passive', plain(f.brand:GetText()))
    -- Row 2: the header buttons below the title, same objects and handlers, same order.
    assert(f.rec == rec and f.rec.scripts.OnClick == recClick and f.eye == eye, 'nothing created again')
    local row2 = y(f.rec)
    for _, b in ipairs({f.close, f.main}) do assert(y(b) == row2, 'one row of buttons') end
    assert(f.menu.point[2] == f.rec, 'the menu button in the same row (hangs on Rec)')
    assert(f.collapse.point[1] == 'TOPLEFT' and f.collapse.point[2] == HUD.ARROW_X and y(f.collapse) < row2, '3.12: the arrow at the left of the title row')
    assert(row2 > y(f.brand) + f.sizes.brand, 'below the title')
    assert(f.passiveReset:IsShown() and f.eye:IsShown() and f.passiveReset.point[2] == f.rec and f.eye.point[2] == f.rec)
    assert(-f.close.point[2] < -f.main.point[2] and -f.main.point[2] < -f.rec.point[2], 'menu, R, eye, Rec, main window, X')
    assert(f.width - HUD.REC_RIGHT - f.rec.width - HUD.MENU_OFFSET - HUD.MENU_SIZE >= 10, 'the menu button fits inside the narrow window')
    -- Rows 3 to 6: GP/H (3.6), Total, Kills, TTL, each on its own line below the buttons.
    assert(f.vgph:IsShown() and f.vtotal:IsShown() and f.vkills:IsShown() and f.ttl:IsShown() and not f.bar:IsShown())
    assert(y(f.vgph) >= row2 + 18 and y(f.vtotal) > y(f.vgph) + f.sizes.bar - 1, 'GP/H right above Total')
    assert(y(f.vtotal) >= row2 + 18 and y(f.vkills) > y(f.vtotal) + f.sizes.bar - 1 and y(f.ttl) > y(f.vkills) + f.sizes.bar - 1, 'rows in order without overlap')
    assert(y(f.ttl) + f.sizes.bar <= f.height, 'inside the window')
    assert(plain(f.vtotal:GetText()) == 'Total: ' .. plain(ns.Money(ns.Session.GetReport().total)), plain(f.vtotal:GetText()))
    assert(plain(f.vkills:GetText()) == 'Kills:  ' .. kills .. '  ·  ' .. HUD.KPHValue(ns.Session.GetReport()) .. ' k/h', plain(f.vkills:GetText()))
    assert(f.vkills:GetText():find('UI-RaidTargetingIcons', 1, true) and f.vkills:GetText():find('Kills:|r |T', 1, true), 'Kills: then the skull')
    assert(plain(f.ttl:GetText()):match('^TTL: '), plain(f.ttl:GetText()))
    assert(not f.xp:IsShown(), 'no XP/h line')
    -- The session goes on as it was.
    assert(ns.Session.Current().id == sessionID and ns.Session.GetReport().kills == kills)
    -- The first row drags the window across its whole width.
    -- The first row (after the arrow, 3.12) drags the window across the rest of its width.
    assert(f.head.width == f.width - HUD.BRAND_X + 2 and f.head.point[2] == HUD.BRAND_X - 4 and f.head.height <= row2)
    f.head.scripts.OnDragStart(f.head); assert(f.dragging); f.head.scripts.OnDragStop(f.head)
    -- Back to Horizontal: exactly as before, buttons back in the title row.
    HUD:SetCollapsedLayout('horizontal'); HUD:Refresh()
    assert(f.width == hw and f.height == hh and y(f.rec) == 6 and f.bar:IsShown() and not f.vtotal:IsShown() and not f.vgph:IsShown(), f.width .. 'x' .. f.height)
    assert(f.barHit.point[2] == f.bar and f.head.width == HUD.HEAD_WIDTH, 'old anchors replaced')
    -- /reload keeps the choice.
    HUD:SetCollapsedLayout('vertical')
    reload()
    f = ns.SessionHUD.frame; HUD = ns.SessionHUD; HUD:Refresh()
    assert(HUD.Vertical() and f.vtotal:IsShown() and not f.bar:IsShown(), 'vertical after /reload')
end)

test('vertical layout: a kill or a new TTL never resizes it; TTL off, max level and no data; tooltips', function()
    local f = vertical(open())
    local w, h = f.width, f.height
    xp(400); clock = clock + 600
    for _ = 1, 30 do kill(113) end
    clock = clock + 1800; tick(f, 1.1)
    assert(f.width == w and f.height == h, 'same size after kills and time')
    assert(plain(f.vkills:GetText()):match('^Kills:  30  ·  %d+ k/h$'), plain(f.vkills:GetText()))
    local ttlText = plain(f.ttl:GetText())
    assert(ttlText:match('^TTL: %d') or ttlText == 'TTL: —', ttlText)
    -- TTL's tooltip: XP/h only.
    GameTooltip.text, GameTooltip.lines = nil, nil
    f.ttlHit.scripts.OnEnter(f.ttlHit)
    assert(GameTooltip.text == 'Time to next level' and #GameTooltip.lines == 1 and GameTooltip.lines[1]:find('XP/h', 1, true), tostring(GameTooltip.text))
    f.ttlHit.scripts.OnLeave(f.ttlHit)
    -- TTL switched off: the fifth row and its room go away.
    HUD:SetShowTTL(false)
    assert(not f.ttl:IsShown() and f.height == h - f.sizes.bar - HUD.V_GAP and f.width == w, 'row gone: ' .. f.height)
    HUD:SetShowTTL(true)
    assert(f.ttl:IsShown() and f.height == h)
    -- Max level: no TTL row.
    player.level = 60; xp(0); HUD:Layout(); HUD:Refresh()
    assert(not f.ttl:IsShown() and f.height == h - f.sizes.bar - HUD.V_GAP, 'max level')
end)

test('vertical layout: no data shows TTL: —; large amounts and counts in a compact form with the exact value in the hover card', function()
    local f = vertical(open())
    assert(plain(f.ttl:GetText()) == 'TTL: —', plain(f.ttl:GetText()))
    local w, h = f.width, f.height
    local S = ns.Session
    local base = S.GetReport
    local total, kills = 123456789, 1234567
    S.GetReport = function(...) local r = base(...); r.total, r.kills = total, kills; return r end
    tick(f, 1.1)
    assert(plain(f.vtotal:GetText()) == 'Total: 12,345', plain(f.vtotal:GetText()))
    assert(f.vtotal:GetText():find('GoldIcon', 1, true) and not f.vtotal:GetText():find('SilverIcon', 1, true), 'gold only')
    assert(plain(f.vkills:GetText()):match('^Kills:  1%.2M  ·  .+ k/h$'), plain(f.vkills:GetText()))
    assert(f.width == w and f.height == h, 'no resize for large values')
    GameTooltip.text, GameTooltip.lines = nil, nil
    f.barHit.scripts.OnEnter(f.barHit)
    local card = table.concat(GameTooltip.lines or {}, '\n') .. '\n' .. table.concat(GameTooltip.rights or {}, '\n')
    f.barHit.scripts.OnLeave(f.barHit)
    assert(card:find('Total: ' .. ns.Money(123456789), 1, true) and card:find('Kills', 1, true), 'the exact total in the hover card: ' .. card)
    -- Under 1,000 g: the usual gold, silver and copper; 999,999 kills with separators.
    total, kills = 9999999, 999999; tick(f, 1.1)
    assert(f.vtotal:GetText():find('SilverIcon', 1, true) and plain(f.vtotal:GetText()) == 'Total: 999 99 99', plain(f.vtotal:GetText()))
    assert(plain(f.vkills:GetText()):match('^Kills:  999,999  ·  .+ k/h$'), plain(f.vkills:GetText()))
    assert(HUD.CompactCount(1999999) == '1.9M' and HUD.CompactMoney(-123456789):find('^%-12,345'))
    S.GetReport = base
end)

test('vertical layout: active farm and recording (no R), expanding gives the full window back, collapsing the vertical one', function()
    NgcFarmDB.recording = true
    local f = vertical(open())
    local vw, vh = f.width, f.height
    assert(ns.Recorder:Start()); HUD:Refresh()
    assert(not f.passiveReset:IsShown() and f.rec:IsShown() and f.eye:IsShown(), 'recording: R hidden, the rest kept')
    assert(not plain(f.brand:GetText()):find('Passive'), 'Passive only in passive mode: ' .. plain(f.brand:GetText()))
    assert(f.width == vw, 'R hidden: same width (fixed spots)')
    ns.Recorder:Stop(true); HUD:Refresh()
    -- Expand: the full window, its own width, buttons in the title row, no vertical rows.
    HUD:SetCollapsed(false); HUD:Refresh()
    assert(f.width == HUD.WIDTH and y(f.rec) == 6 and not f.vtotal:IsShown() and not f.vkills:IsShown() and f.xp:IsShown() and f.head.width == HUD.HEAD_WIDTH)
    -- Collapse again: the chosen vertical layout.
    HUD:SetCollapsed(true); HUD:Refresh()
    assert(HUD.Vertical() and f.vtotal:IsShown() and f.width == vw)
end)

test('vertical layout: switching keeps the top-left corner, never shows a closed or combat-hidden window; mouseover follows its size', function()
    local f = open()
    HUD:SetCollapsedLayout('horizontal'); HUD:SetCollapsed(true); HUD:Refresh()
    f.left, f.top = 300, 700
    HUD:SetCollapsedLayout('vertical'); HUD:Refresh()
    assert(f.point[1] == 'TOPLEFT' and f.point[3] == 'BOTTOMLEFT' and f.point[4] == 300 and f.point[5] == 700, 'top-left kept')
    assert(NgcFarmDB.hud.point == 'TOPLEFT' and NgcFarmDB.hud.x == 300 and NgcFarmDB.hud.y == 700)
    -- A fight with Hide in combat: switching does not show it.
    HUD:SetHideInCombat(true)
    combat = true; events('PLAYER_REGEN_DISABLED'); assert(not f:IsShown())
    HUD:SetCollapsedLayout('horizontal'); assert(not f:IsShown())
    HUD:SetCollapsedLayout('vertical'); assert(not f:IsShown())
    combat = false; events('PLAYER_REGEN_ENABLED'); assert(f:IsShown() and HUD.Vertical())
    -- Closed with X: stays closed.
    f.close.scripts.OnClick(); HUD:SetCollapsedLayout('horizontal'); assert(not f:IsShown())
    HUD:SetVisible(true); HUD:SetCollapsedLayout('vertical'); HUD:Refresh()
    -- Show on mouseover: the window's own (vertical) rectangle; rows and buttons inside it, no flicker.
    HUD:SetMouseover(true); tick(f, 1)
    assert(alpha(f) == 0)
    hover = f; for _ = 1, 20 do f.scripts.OnUpdate(f, .05) end
    assert(alpha(f) == 1 and f.width < HUD.BAR_WIDTH)
end)

test('vertical layout: font sizes and window scale; nothing overlaps, width only from the font', function()
    local F = getmetatable(UIParent)
    local setFont = F.SetFont
    function F:SetFont(_, size) self.fontSize = size end
    function F:GetUnboundedStringWidth() return #plain(self.text) * (self.fontSize or 12) * .55 end
    local f = vertical(open())
    local widths = {}
    for _, size in ipairs({8, 11, 16, 20}) do
        HUD:SetFontSize(size); HUD:Refresh()
        widths[#widths + 1] = f.width
        local s = f.sizes
        assert(y(f.rec) >= 9 + s.brand, 'buttons below the title at ' .. size)
        assert(y(f.vgph) >= y(f.rec) + 18 and y(f.vtotal) >= y(f.vgph) + s.bar, 'GP/H below the buttons, above Total at ' .. size)
        assert(y(f.vtotal) >= y(f.rec) + 18 and y(f.vkills) >= y(f.vtotal) + s.bar and y(f.ttl) >= y(f.vkills) + s.bar, 'no overlap at ' .. size)
        assert(y(f.ttl) + s.bar <= f.height and f.width >= HUD.V_MIN_WIDTH, 'fits at ' .. size)
        local need = math.max(f.vgph:GetUnboundedStringWidth(), f.vtotal:GetUnboundedStringWidth(), f.vkills:GetUnboundedStringWidth(), f.ttl:GetUnboundedStringWidth())
        assert(need <= f.width - 20, 'typical values fit at ' .. size .. ': ' .. need .. ' > ' .. (f.width - 20))
    end
    assert(widths[1] <= widths[2] and widths[2] <= widths[3] and widths[3] <= widths[4] and widths[4] > widths[1], 'grows with the font only')
    local w, h = f.width, f.height
    for _, scale in ipairs({.6, 1.5, 2}) do HUD:SetScale(scale, true); HUD:Refresh(); assert(f.width == w and f.height == h, 'scale changes no layout') end
    F.SetFont = setFont; F.GetUnboundedStringWidth = nil
end)

-- ---------------------------------------------------------------- 3.6 / 3.6.1: GP/H above Total (vertical layout)
local function money(copper) coreFrame.scripts.OnEvent(coreFrame, 'CHAT_MSG_MONEY', 'You loot ' .. copper .. ' Copper') end
local function gphText(f) return plain(f.vgph:GetText()) end
local function gphOf(total, seconds) return 'GP/H: ' .. plain(ns.Money(math.floor(total * 3600 / seconds))) end
local function card(owner, short)
    GameTooltip.text, GameTooltip.lines = nil, nil
    IsShiftKeyDown = not short and function() return true end or nil      -- 3.10: details under Shift
    owner.scripts.OnEnter(owner)
    IsShiftKeyDown = nil
    local text = table.concat(GameTooltip.lines or {}, '\n')
    owner.scripts.OnLeave(owner)
    return text
end

test('GP/H: collecting data for the first minute (no 1,418g/h after 12 s), then the whole-session average, refreshed without loot', function()
    local f = vertical(open())
    local S = ns.Session
    assert(S.IsPassive() and gphText(f) == 'GP/H: collecting data…', gphText(f))
    -- The screenshot: 5g 2s 6c of loot after 12 seconds: no extrapolation.
    money(50206); clock = clock + 12; tick(f, 1.1)
    assert(gphText(f) == 'GP/H: collecting data…', '12 s: ' .. gphText(f))
    assert(plain(f.vtotal:GetText()) == 'Total: ' .. plain(ns.Money(50206)), 'Total as before')
    clock = clock + 47; tick(f, 1.1)
    assert(S.GetReport().elapsed < 60 and gphText(f) == 'GP/H: collecting data…', '59 s')
    clock = clock + 1; tick(f, 1.1)
    local r = S.GetReport()
    assert(r.elapsed >= 60 and gphText(f) == gphOf(50206, r.elapsed), 'one minute: ' .. gphText(f))
    -- No loot, only time: the whole-session average falls by itself.
    clock = clock + 540; tick(f, 1.1)
    r = S.GetReport()
    assert(gphText(f) == gphOf(50206, r.elapsed), gphText(f))
    assert(f.vgph:GetText():find('GoldIcon', 1, true) and f.vgph:GetText():find('SilverIcon', 1, true), 'gold, silver and copper icons like Total')
    -- One calculation everywhere: the hover card (exact value, the time it used, what it is) and the
    -- full window's Gold / h row.
    local c = card(f.barHit)
    assert(find(c, 'GP/H: ' .. ns.Money(math.floor(50206 * 3600 / r.elapsed))), c)
    assert(find(c, 'GP/H time: 10:') and find(c, '(idle included)'), c)
    assert(find(c, 'Loot at Blackthornes TS prices') and find(c, 'not necessarily gold earned'), c)
    local short = card(f.barHit, true)
    assert(find(short, 'GP/H: ') and not find(short, 'GP/H time') and not find(short, 'not necessarily') and find(short, 'Shift: details'), short)
    assert(not find(c, 'Gold/h'), 'one GP/H row')
    HUD:SetCollapsed(false); HUD:Refresh()
    assert(f.statRows.perHour.value:GetText() == HUD.StatMoney(math.floor(50206 * 3600 / r.elapsed)), tostring(f.statRows.perHour.value:GetText()))
    assert(r.perHourReady and r.perHour == S.GoldPerHour(r))
    -- Large amounts: the compact form of Total (gold only from 1,000 g); unpriced loot: ' *' like Total.
    HUD:SetCollapsed(true)
    local base = S.GetReport
    S.GetReport = function(...) local x = base(...); x.total = 123456789; x.unknown = 1; return x end
    tick(f, 1.1)
    assert(not f.vgph:GetText():find('SilverIcon', 1, true) and gphText(f):find(' %*$') and plain(f.vtotal:GetText()):find(' %*$'), gphText(f))
    S.GetReport = base
    assert(HUD.GPHValue({active = false}) == '—' and HUD.GPHValue(nil) == '—', 'no session')
end)

test('GP/H control: 5g over 10 minutes of passive tracking with 8 minutes idle is 30g/h, not 150g/h; loot while idle counts', function()
    local f = vertical(open())
    local S, W = ns.Session, ns.Watch
    assert(W.IdleMinutes() == 3 and W.AutoPauseOn())
    W.OnCombat(clock); money(50000)                            -- 2 active minutes, 5g
    for _ = 1, 24 do clock = clock + 5; W.CheckIdle(clock) end
    W.Activity(clock)
    for _ = 1, 96 do clock = clock + 5; W.CheckIdle(clock) end -- 8 minutes without anything
    tick(f, 1.1)
    local r = S.GetReport()
    assert(r.elapsed == 600 and S.IsRunning() and not S.IsPaused() and S.Current().idle, 'idle counted, never paused: ' .. r.elapsed)
    assert(r.total == 50000 and gphText(f) == 'GP/H: ' .. plain(ns.Money(300000)), gphText(f))
    assert(find(card(f.barHit), 'Status: Passive (idle)  10:00'), 'idle in the status')
    -- Loot while idle (a herb, a chest: no fight): counted, the time goes on.
    money(10000); clock = clock + 60; tick(f, 1.1)
    r = S.GetReport()
    assert(r.total == 60000 and r.elapsed == 660 and gphText(f) == gphOf(60000, 660), gphText(f))
    W.OnCombat(clock); tick(f, 1.1)
    assert(not S.Current().idle and find(card(f.barHit), 'Status: Passive  11:00'), 'active again')
end)

test('GP/H: an explicit pause stops time and loot, Resume goes on; reset clears time, loot and GP/H together (session and passive R)', function()
    local f = vertical(open())
    local S = ns.Session
    S.Start(true); money(50000); clock = clock + 600; tick(f, 1.1)
    assert(not S.IsPassive() and gphText(f) == gphOf(50000, 600), gphText(f))
    S.Pause(); tick(f, 1.1)
    local paused = gphText(f)
    money(90000); clock = clock + 3600; tick(f, 1.1)
    assert(gphText(f) == paused and S.GetReport().total == 50000 and S.GetReport().elapsed == 600, 'paused: no time, no loot')
    S.Start(false); money(10000); clock = clock + 600; tick(f, 1.1)
    assert(S.GetReport().elapsed == 1200 and gphText(f) == gphOf(60000, 1200), 'resumed: ' .. gphText(f))
    S.Reset(); tick(f, 1.1)
    local r = S.GetReport()
    assert(r.total == 0 and r.elapsed == 0 and gphText(f) == 'GP/H: collecting data…', 'reset: ' .. gphText(f))
    -- Passive: R.
    S.Finish(); assert(S.IsPassive())
    money(50000); clock = clock + 600; tick(f, 1.1)
    assert(gphText(f) == gphOf(50000, S.GetReport().elapsed))
    assert(S.ResetPassive()); tick(f, 1.1)
    r = S.GetReport()
    assert(r.total == 0 and r.elapsed == 0 and gphText(f) == 'GP/H: collecting data…', 'R: ' .. gphText(f))
    clock = clock + 60; tick(f, 1.1)
    assert(gphText(f) == 'GP/H: ' .. plain(ns.Money(0)), 'nothing looted since R: ' .. gphText(f))
end)

test('GP/H: a zone change keeps the session (time and loot); /reload brings the same time and loot back; no resize', function()
    local f = vertical(open())
    local S = ns.Session
    local w, h = f.width, f.height
    money(50000); clock = clock + 300; tick(f, 1.1)
    local id = S.Current().id
    zoneName, subZone, mapID = 'Westfall', 'Sentinel Hill', 1436
    events('ZONE_CHANGED_NEW_AREA'); clock = clock + 300; tick(f, 1.1)
    local r = S.GetReport()
    assert(S.Current().id == id and r.total == 50000 and r.elapsed == 600 and gphText(f) == gphOf(50000, 600), 'zone change: ' .. gphText(f))
    assert(#S.Current().segments == 2, 'a new location, the same session')
    assert(f.width == w and f.height == h, 'GP/H never resizes the window')
    reload()
    HUD = ns.SessionHUD; f = HUD.frame; S = ns.Session; HUD:Refresh()
    assert(S ~= nil and S.IsPassive())
    r = S.GetReport()
    assert(S.Current().id == id and r.total == 50000 and math.abs(r.elapsed - 600) < 1, '/reload: the same session ' .. r.elapsed)
    assert(HUD.Vertical() and gphText(f) == gphOf(50000, r.elapsed), '/reload: ' .. gphText(f))
    clock = clock + 600; HUD:Refresh()
    assert(math.abs(S.GetReport().elapsed - 1200) < 1.5 and gphText(f) == gphOf(50000, S.GetReport().elapsed), 'goes on after /reload: ' .. gphText(f))
end)

-- ---------------------------------------------------------------- 3.6.1: Reagent Bag in "Bags: X free"
-- Client bag ids as in the Forever docs (BagIndexConstants): bank tabs and the keyring exist but never count.
local function bagClient(free, slots, family, reagentId)
    Enum = {BagIndex = {Keyring = -1, Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = reagentId,
        CharacterBankTab_1 = 6, AccountBankTab_1 = 15}}
    Constants = {InventoryConstants = {NumBagSlots = 4, NumReagentBagSlots = 1}}
    family = family or {}
    C_Container = {
        GetContainerNumFreeSlots = function(bag) return free[bag] or 0, family[bag] or 0 end,
        GetContainerNumSlots = function(bag) return slots[bag] or 0 end,
    }
end
local function noBagClient() Enum, Constants, C_Container = nil, nil, nil end

test('bags: ordinary bags + Reagent Bag (from Enum.BagIndex), never the bank, keyring or profession bags', function()
    local W = ns.Watch
    -- 9 free in ordinary bags (5 + 4), a full bag, a herb bag (family 32), 2 free in the Reagent Bag, bank / keyring free.
    local free = {[-1] = 10, [0] = 5, 4, 0, 6, 0, [5] = 2, [6] = 20, [15] = 30}
    local slots = {[-1] = 12, [0] = 16, 10, 10, 12, 10, [5] = 4, [6] = 28, [15] = 98}
    bagClient(free, slots, {[3] = 32}, 5)
    local space = W.BagSpace()
    assert(space.free == 11 and W.FreeSlots() == 11, 'user example: 9 + 2 = 11, got ' .. tostring(space.free))
    assert(space.regular.free == 9 and space.regular.slots == 46, 'ordinary: ' .. space.regular.free .. '/' .. tostring(space.regular.slots))
    assert(space.reagent.free == 2 and space.reagent.slots == 4 and space.reagent.equipped)
    -- The Reagent Bag id comes from the client: elsewhere it is counted there, and bag 5 is then an ordinary one.
    free, slots = {[0] = 5, 4, [7] = 3}, {[0] = 16, 10, [7] = 8}
    bagClient(free, slots, nil, 7)
    space = W.BagSpace()
    assert(space.reagent.free == 3 and space.regular.free == 9 and space.free == 12, 'Reagent Bag at id 7: ' .. space.free)
    -- No ReagentBag in Enum.BagIndex: no Reagent Bag (no fixed slot number assumed).
    bagClient({[0] = 5, [5] = 2}, {[0] = 16, [5] = 4}, nil, nil)
    space = W.BagSpace()
    assert(space.free == 5 and not space.reagent.equipped, 'no ReagentBag in the client: ' .. space.free)
    -- No Reagent Bag equipped: 0 slots there, shown as none.
    bagClient({[0] = 5, 4}, {[0] = 16, 10}, nil, 5)
    space = W.BagSpace()
    assert(space.free == 9 and not space.reagent.equipped and space.reagent.slots == 0)
    -- A Reagent Bag that reports a bag family still counts (it is not a profession bag).
    bagClient({[0] = 1, [5] = 6}, {[0] = 16, [5] = 16}, {[5] = 2048}, 5)
    assert(W.FreeSlots() == 7)
    noBagClient()
    assert(W.FreeSlots() == nil and W.Bags() == nil)
end)

test('bags: "full in ~Y min" from the same bags; putting on a bag does not upset it; ordinary bags full warns', function()
    local W, S = ns.Watch, ns.Session
    local free = {[0] = 6, 5, [5] = 9}
    local slots = {[0] = 16, 10, [5] = 12}
    bagClient(free, slots, nil, 5)
    NgcFarmDB.bagCheck = true
    W.ResetBags(); S.Start(true)
    W.SampleBags(1000)
    free[5] = 5; W.SampleBags(1300)                       -- 4 slots filled in the Reagent Bag in 5 min
    local b = W.Bags()
    assert(b.free == 16 and math.abs(b.perMinute - .8) < 1e-9 and math.abs(b.minutes - 20) < 1e-9 and not b.warn,
        'reagent slots count in the forecast: ' .. tostring(b.minutes))
    -- A new 16-slot bag goes on: 16 more free slots but nothing filled -> the same rate, more minutes.
    free[2], slots[2] = 16, 16; W.SampleBags(1400)
    b = W.Bags()
    assert(b.free == 32 and math.abs(b.perMinute - (4 / (400 / 60))) < 1e-9 and math.abs(b.minutes - b.free / b.perMinute) < 1e-9,
        'equipping a bag is not "negative loot": ' .. tostring(b.perMinute))
    -- Free slots only in the Reagent Bag: warned even though the total is not low.
    free[0], free[1], free[2], free[5] = 0, 0, 0, 7
    W.ResetBags()
    b = W.Bags()
    assert(b.free == 7 and b.warn, 'ordinary bags full warns')
    local text = {}
    for _, line in ipairs(W.BagLines(b)) do text[#text + 1] = type(line) == 'table' and line[1] or line end
    text = table.concat(text, '\n')
    assert(find(text, 'Ordinary bags are full'), text)
    NgcFarmDB.bagCheck = nil
    noBagClient()
end)

test('bags: one Bags row in the window, the split in its tooltip and the hover card, refreshed on bag events', function()
    bagClient({[0] = 5, 4, [5] = 2}, {[0] = 16, 10, [5] = 4}, nil, 5)
    NgcFarmDB.bagCheck = true
    local f = open()
    ns.Session.Start(true); HUD:Refresh()
    local watch = plain(f.watch:GetText())
    assert(find(watch, 'Bags: 11 free') and not find(watch, 'Reagent'), 'one Bags row with the sum: ' .. watch)
    -- The full window's Bags line: hover shows the split and the reagent note.
    local hit
    for _, h in ipairs(f.hovers) do if h.line == f.watch then hit = h end end
    assert(hit, 'the Bags line has a hover area')
    GameTooltip.lines = {}; GameTooltip.text = nil
    hit.scripts.OnEnter(hit)
    local tip = table.concat(GameTooltip.lines, '\n')
    assert(find(GameTooltip.text, 'Bags: 11 free'), tostring(GameTooltip.text))
    assert(find(tip, 'Ordinary bags: 9 free of 26') and find(tip, 'Reagent Bag: 2 free of 4 (reagents only)'), tip)
    assert(#GameTooltip.lines <= 3, '3.10: short: ' .. tip)
    -- The collapsed hover card: the Bags row; its split under Shift.
    GameTooltip.lines = {}
    HUD:ShowDetails(f.barHit)
    tip = table.concat(GameTooltip.lines, '\n')
    assert(find(tip, 'Bags: 11 free') and not find(tip, 'Ordinary: '), tip)
    IsShiftKeyDown = function() return true end
    GameTooltip.lines = {}
    HUD:ShowDetails(f.barHit)
    IsShiftKeyDown = nil
    tip = table.concat(GameTooltip.lines, '\n')
    assert(find(tip, 'Bags: 11 free') and find(tip, 'Ordinary: 9 free of 26') and find(tip, 'Reagent Bag: 2 free of 4, reagents only'), tip)
    -- Loot into the Reagent Bag, then a bag event: the line follows at once (no OnUpdate tick).
    local free = {[0] = 5, 4, [5] = 0}
    C_Container.GetContainerNumFreeSlots = function(bag) return free[bag] or 0, 0 end
    events('BAG_UPDATE_DELAYED')
    assert(find(plain(f.watch:GetText()), 'Bags: 9 free'), plain(f.watch:GetText()))
    -- A bag taken off (BAG_CONTAINER_UPDATE) too.
    free[1] = 0; C_Container.GetContainerNumSlots = function(bag) return ({[0] = 16, [5] = 4})[bag] or 0 end
    events('BAG_CONTAINER_UPDATE')
    assert(find(plain(f.watch:GetText()), 'Bags: 5 free'), plain(f.watch:GetText()))
    NgcFarmDB.bagCheck = nil
    noBagClient()
end)

local failed = 0
-- ---------------------------------------------------------------- 3.8: kills per hour in the kills row
local function kphText(f) return plain(f.vkills:GetText()) end
local function kphOf(kills, seconds) return 'Kills:  ' .. kills .. '  ·  ' .. math.floor(kills * 3600 / seconds + .5) .. ' k/h' end

test('k/h: skull icon sized to the font, — k/h for the first minute, then the rounded whole-session average, refreshed by time', function()
    local f = vertical(open())
    local S = ns.Session
    assert(kphText(f) == 'Kills:  0  ·  — k/h', kphText(f))
    local raw = f.vkills:GetText()
    local size = f.sizes.vkills
    assert(raw:find('|TInterface\\TargetingFrame\\UI-RaidTargetingIcons:' .. size .. ':' .. size .. ':0:' .. HUD.SKULL_Y .. ':256:256:192:256:64:128|t', 1, true), raw)
    for _ = 1, 3 do kill(113) end
    clock = clock + 30; tick(f, 1.1)
    assert(kphText(f) == 'Kills:  3  ·  — k/h', '30 s: ' .. kphText(f))
    clock = clock + 30; tick(f, 1.1)
    local r = S.GetReport()
    assert(r.elapsed >= 60 and kphText(f) == kphOf(3, r.elapsed), 'one minute: ' .. kphText(f))
    -- No kill, only time: the average falls by itself (127 s: 85.03 -> 85).
    clock = clock + 67; tick(f, 1.1)
    r = S.GetReport()
    assert(r.elapsed == 127 and kphText(f) == 'Kills:  3  ·  85 k/h', kphText(f))
    -- One function: GetReport, the hover card and the row's own tooltip.
    assert(r.killsPerHourReady and r.killsPerHour == S.KillsPerHour(r))
    assert(find(card(f.barHit), '3  (85 k/h)'), card(f.barHit))
    GameTooltip.text = nil
    local tip = card(f.killsHit)
    assert(GameTooltip.text == 'Kills', tostring(GameTooltip.text))
    assert(find(tip, '3 this session  ·  85 k/h') and find(tip, '(idle included)'), tip)
    tip = card(f.killsHit, true)
    assert(find(tip, '3 this session') and not find(tip, 'idle included') and find(tip, 'Shift: details'), tip)
    assert(f.killsHit:IsShown() and y(f.killsHit) < y(f.vkills) and f.barHit.height <= y(f.vkills) - y(f.vgph) + 3, 'own hover area')
    f.killsHit.scripts.OnDragStart(f.killsHit); assert(f.dragging); f.killsHit.scripts.OnDragStop(f.killsHit)
    -- The horizontal bar and the full window are not touched.
    HUD:SetCollapsedLayout('horizontal'); HUD:Refresh()
    assert(not f.killsHit:IsShown() and plain(f.bar:GetText()):find('3 kills', 1, true), plain(f.bar:GetText()))
    assert(HUD.KPHValue(nil) == '—' and HUD.KPHValue({active = false}) == '—')
end)

test('k/h: idle counts, an explicit pause stands, reset and R clear kills and k/h; /reload keeps them; large numbers fit', function()
    local f = vertical(open())
    local S, W = ns.Session, ns.Watch
    for _ = 1, 10 do kill(113) end
    for _ = 1, 120 do clock = clock + 5; W.CheckIdle(clock) end   -- 10 idle minutes
    tick(f, 1.1)
    assert(S.GetReport().elapsed == 600 and kphText(f) == 'Kills:  10  ·  60 k/h', 'idle included: ' .. kphText(f))
    S.Start(true); for _ = 1, 5 do kill(113) end; clock = clock + 600; tick(f, 1.1)
    local r = S.GetReport()
    assert(r.kills == 5 and kphText(f) == kphOf(5, 600), kphText(f))
    S.Pause(); clock = clock + 3600; tick(f, 1.1)
    assert(kphText(f) == kphOf(5, 600), 'paused: ' .. kphText(f))
    S.Start(false); clock = clock + 600; tick(f, 1.1)
    assert(kphText(f) == kphOf(5, 1200), 'resumed: ' .. kphText(f))
    S.Reset(); tick(f, 1.1)
    assert(kphText(f) == 'Kills:  0  ·  — k/h', 'reset: ' .. kphText(f))
    S.Finish(); assert(S.IsPassive())
    local before = S.GetReport().kills                          -- the passive session goes on
    for _ = 1, 4 do kill(113) end; clock = clock + 600; tick(f, 1.1)
    r = S.GetReport()
    assert(r.kills == before + 4 and kphText(f) == kphOf(r.kills, r.elapsed), kphText(f))
    local id, kills = S.Current().id, r.kills
    reload()
    HUD = ns.SessionHUD; f = HUD.frame; S = ns.Session; HUD:Refresh()
    r = S.GetReport()
    assert(S.Current().id == id and r.kills == kills and kphText(f) == kphOf(kills, r.elapsed), '/reload: ' .. kphText(f))
    assert(S.ResetPassive()); tick(f, 1.1)
    assert(kphText(f) == 'Kills:  0  ·  — k/h', 'R: ' .. kphText(f))
    -- Large numbers: the widest row still fits (width from the font only).
    local F = getmetatable(UIParent)
    local setFont = F.SetFont
    function F:SetFont(_, size) self.fontSize = size end
    function F:GetUnboundedStringWidth() return #plain(self.text) * (self.fontSize or 12) * .55 end
    local base = S.GetReport
    S.GetReport = function(...) local x = base(...); x.kills, x.elapsed = 999999, 3600 * 40; return x end
    for _, size in ipairs({8, 12, 20}) do
        HUD:SetFontSize(size); HUD:Refresh()
        local need = f.vkills:GetUnboundedStringWidth() + f.sizes.vkills + 1
        assert(kphText(f) == 'Kills:  999,999  ·  25,000 k/h' and need <= f.width - 20, size .. ': ' .. need .. ' > ' .. (f.width - 20))
    end
    S.GetReport = base
    F.SetFont = setFont; F.GetUnboundedStringWidth = nil
end)

-- ---------------------------------------------------------------- 3.11: Micro
local function micro(f)
    HUD:SetCollapsedLayout('micro'); HUD:SetCollapsed(true); HUD:Refresh()
    return f
end
local function px(o) return o.point[2] end
local MICRO_HIDDEN = {'brand', 'main', 'eye', 'rec', 'resume', 'passiveReset', 'menu', 'bar', 'vgph', 'vtotal', 'vkills',
    'ttl', 'xp', 'context', 'state', 'watch', 'startStop', 'stop', 'reset', 'farm1', 'farm2'}

test('Micro: one line - arrow, GP/H, session time, R; everything else hidden; saved over /reload', function()
    NgcFarmDB.recording = true
    local f = micro(open())
    assert(HUD.Micro() and HUD.CollapsedLayout() == 'micro' and NgcFarmDB.hud.collapsedLayout == 'micro')
    for _, key in ipairs({'collapse', 'microGPH', 'microTime', 'microReset', 'close'}) do assert(f[key]:IsShown(), key .. ' shown') end
    for _, key in ipairs(MICRO_HIDDEN) do assert(not (f[key] and f[key]:IsShown()), key .. ' hidden') end
    for _, row in pairs(f.statRows or {}) do assert(not (row.name and row.name:IsShown()), 'no statistics') end
    -- One line, left to right, nothing overlapping, inside the window (the grip has its corner).
    assert(px(f.collapse) + 20 <= px(f.microGPH) and px(f.microGPH) + f.microGPHWidth <= px(f.microTime)
        and px(f.microTime) + f.microTimeWidth <= px(f.microReset) and px(f.microReset) + HUD.MICRO_BUTTON < px(f.close) and px(f.close) + 20 <= f.width - HUD.GRIP_COLLAPSED[1] - 1, 'order and gaps')
    -- 3.12.1: the hover area (barHit) ends before R: in 3.12.0 it covered R and X and took their clicks.
    assert(f.barHit.point[2] + f.barHit.width < px(f.microReset), 'barHit clear of R: ' .. (f.barHit.point[2] + f.barHit.width) .. ' >= ' .. px(f.microReset))
    f.close.scripts.OnClick(); assert(not f:IsShown(), '3.12: X hides the window'); HUD:SetVisible(true); HUD:Refresh()
    for _, o in ipairs({f.collapse, f.microReset}) do assert(y(o) >= 0 and y(o) + 18 <= f.height, 'button inside') end
    for _, o in ipairs({f.microGPH, f.microTime}) do assert(y(o) >= 0 and y(o) + f.sizes.microGPH <= f.height, 'text inside') end
    assert(f.height <= 30 and f.width < HUD.WIDTH, 'small: ' .. f.width .. 'x' .. f.height)
    assert(plain(f.microReset:GetText()) == 'R')
    assert(plain(f.microGPH:GetText()) == 'GP/H —' and plain(f.microTime:GetText()):match('^%d+:%d%d$'), plain(f.microGPH:GetText()))
    reload()
    f = ns.SessionHUD.frame; HUD = ns.SessionHUD; HUD:Refresh()
    assert(HUD.Micro() and f.microGPH:IsShown() and not f.brand:IsShown(), 'Micro after /reload')
end)

test('3.12 arrow: Full -> Vertical -> Horizontal -> Micro -> Full, right-click back; session, corner and layouts kept', function()
    NgcFarmDB.recording = true
    local f = open()
    assert(HUD.View() == 'full')
    local fw, fh = f.width, f.height
    kill(113); kill(113); clock = clock + 120; tick(f, 1.1)
    local id, kills = ns.Session.Current().id, ns.Session.GetReport().kills
    f.left, f.top = 300, 700
    local seen, sizes = {}, {}
    for _ = 1, 4 do
        f.collapse.scripts.OnClick(f.collapse, 'LeftButton'); HUD:Refresh()
        seen[#seen + 1] = HUD.View(); sizes[HUD.View()] = f.width .. 'x' .. f.height
        assert(f.point[1] == 'TOPLEFT' and f.point[4] == 300 and f.point[5] == 700, 'top-left corner kept')
        assert(f.collapse:IsShown() and f.collapse.point[1] == 'TOPLEFT' and f.collapse.point[2] == HUD.ARROW_X, 'the arrow at the left edge in ' .. HUD.View())
        if HUD.View() ~= 'micro' then assert(f.brand.point[2] == HUD.BRAND_X and f.close:IsShown() and f.main:IsShown() and f.rec:IsShown() and f.eye:IsShown()) end
    end
    assert(table.concat(seen, ',') == 'vertical,horizontal,micro,full', table.concat(seen, ','))
    assert(f.width == fw and f.height == fh and f.startStop:IsShown() and not f.microGPH:IsShown(), 'full window as before')
    assert(sizes.vertical ~= sizes.horizontal and sizes.horizontal ~= sizes.micro, 'three different sizes')
    -- Right-click: one step back.
    f.collapse.scripts.OnClick(f.collapse, 'RightButton'); assert(HUD.View() == 'micro')
    f.collapse.scripts.OnClick(f.collapse, 'RightButton'); assert(HUD.View() == 'horizontal')
    local r = ns.Session.GetReport()
    assert(ns.Session.Current().id == id and r.kills == kills, 'same session, nothing reset')
    -- Tooltip: where you are, where a click and a right-click go.
    GameTooltip.text, GameTooltip.lines = nil, nil; f.collapse.scripts.OnEnter(f.collapse)
    local tip = table.concat(GameTooltip.lines or {}, ' ')
    assert(GameTooltip.text == 'Horizontal' and tip:find('Click: Micro.', 1, true) and tip:find('Right-click: Vertical.', 1, true), tostring(GameTooltip.text) .. ' ' .. tip)
    f.collapse.scripts.OnLeave(f.collapse)
    -- Options: Horizontal and Vertical left out; at least one layout stays.
    assert(HUD:SetCycleOn('horizontal', false) and HUD:SetCycleOn('vertical', false))
    assert(not HUD:SetCycleOn('micro', false) and HUD.CycleOn('micro'), 'the last one stays')
    assert(NgcFarmDB.hud.cycle.horizontal == false and NgcFarmDB.hud.cycle.vertical == false)
    f.collapse.scripts.OnClick(f.collapse, 'LeftButton'); assert(HUD.View() == 'micro', 'from a left-out layout to the next one in')
    f.collapse.scripts.OnClick(f.collapse, 'LeftButton'); assert(HUD.View() == 'full')
    f.collapse.scripts.OnClick(f.collapse, 'LeftButton'); assert(HUD.View() == 'micro', 'only Micro left: Full <-> Micro')
    HUD:SetCycleOn('horizontal', true); HUD:SetCycleOn('vertical', true)
    assert(NgcFarmDB.hud.cycle == nil, 'all in: nothing saved')
    reload()
    f = ns.SessionHUD.frame; HUD = ns.SessionHUD; HUD:Refresh()
    assert(HUD.View() == 'micro', 'the view survives /reload')
end)

test('Micro: GP/H is Session.GoldPerHour (gold and silver), the time is the session clock; values never resize it', function()
    local f = micro(open())
    local w, h = f.width, f.height
    money(30000); clock = clock + 30; tick(f, 1.1)
    assert(plain(f.microGPH:GetText()) == 'GP/H —', 'first minute: ' .. plain(f.microGPH:GetText()))
    clock = clock + 600; tick(f, 1.1)
    local r = ns.Session.GetReport()
    local perHour = ns.Session.GoldPerHour(r)
    assert(perHour and perHour >= 10000)
    assert(plain(f.microGPH:GetText()) == 'GP/H ' .. plain(HUD.MicroMoney(perHour)), plain(f.microGPH:GetText()))
    assert(f.microGPH:GetText():find('SilverIcon', 1, true) and not f.microGPH:GetText():find('CopperIcon', 1, true), 'gold and silver, no copper')
    local e = math.floor(r.elapsed)
    assert(plain(f.microTime:GetText()) == string.format('%d:%02d', math.floor(e / 60), e % 60), plain(f.microTime:GetText()))
    assert(plain(HUD.MicroMoney(1234567)) == '123 45' and plain(HUD.MicroMoney(4321)) == '43 21', 'copper only under 1 g')
    assert(plain(HUD.MicroMoney(12345678)) == '1,234' and not HUD.MicroMoney(12345678):find('SilverIcon', 1, true), 'gold only from 1,000 g')
    clock = clock + 3 * 3600; tick(f, 1.1)
    assert(plain(f.microTime:GetText()):match('^%d+:%d%d:%d%d$'), plain(f.microTime:GetText()))
    assert(f.width == w and f.height == h, 'no resize')
    -- Hover card over GP/H and the time.
    GameTooltip.text = nil; f.barHit.scripts.OnEnter(f.barHit); assert(GameTooltip.text ~= nil and f.barHit:IsShown()); f.barHit.scripts.OnLeave(f.barHit)
end)

test('Micro: R is the full window Reset - a passive session asks first, another session resets at once', function()
    local f = micro(open())
    kill(113); clock = clock + 120; tick(f, 1.1)
    local id = ns.Session.Current().id
    f.microReset.scripts.OnClick(f.microReset)
    assert(HUD.confirm and HUD.confirm:IsShown() and ns.Session.Current().id == id, 'passive: asks first')
    assert(HUD:ConfirmResetPassive() and ns.Session.Current().id ~= id and ns.Session.GetReport().kills == 0, 'reset after the confirmation')
    assert(HUD.Micro(), 'still Micro')
    ns.Session.Start(true); HUD:Refresh()
    kill(113); clock = clock + 120; tick(f, 1.1)
    id = ns.Session.Current().id
    assert(ns.Session.GetReport().kills == 1)
    f.microReset.scripts.OnClick(f.microReset)
    local r = ns.Session.GetReport()
    assert(ns.Session.Current().id ~= id and r.kills == 0 and not r.passive and HUD.Micro(), 'session reset, same kind')
    GameTooltip.text = nil; f.microReset.scripts.OnEnter(f.microReset); assert(GameTooltip.text == 'Reset'); f.microReset.scripts.OnLeave(f.microReset)
end)

test('Micro: font sizes - nothing overlaps, typical values fit, width only from the font', function()
    local F = getmetatable(UIParent)
    local setFont = F.SetFont
    function F:SetFont(_, size) self.fontSize = size end
    function F:GetUnboundedStringWidth() return #plain(self.text) * (self.fontSize or 12) * .55 end
    local f = micro(open())
    local S = ns.Session
    local base = S.GetReport
    local secs = 3600 * 88 + 59 * 60 + 59
    S.GetReport = function(...) local x = base(...); x.active, x.unknown, x.total, x.elapsed = true, 1, 9999999 * secs / 3600, secs; return x end
    local widths = {}
    for _, size in ipairs({8, 11, 16, 20}) do
        HUD:SetFontSize(size); HUD:Refresh()
        widths[#widths + 1] = f.width
        assert(plain(f.microGPH:GetText()) == 'GP/H 999 99 *', plain(f.microGPH:GetText()))
        assert(f.microGPH:GetUnboundedStringWidth() + 2 * (size + 1) <= f.microGPHWidth, 'GP/H and its coins fit at ' .. size)
        assert(f.microTime:GetUnboundedStringWidth() <= f.microTimeWidth, 'time fits at ' .. size)
        assert(px(f.microGPH) + f.microGPHWidth <= px(f.microTime) and px(f.microTime) + f.microTimeWidth <= px(f.microReset), 'no overlap at ' .. size)
        assert(y(f.microGPH) + f.sizes.microGPH <= f.height, 'inside at ' .. size)
    end
    assert(widths[1] < widths[4], 'grows with the font')
    S.GetReport = base
    F.SetFont = setFont; F.GetUnboundedStringWidth = nil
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
