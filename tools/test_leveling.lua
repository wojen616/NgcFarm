-- Session XP/h, pause/resume, session window, farm markers and recording.
-- Run with any Lua 5.1-compatible interpreter (texlua) or via test_leveling.py.
ROOT = ROOT or (arg and arg[0] and arg[0]:match('^(.*)[/\\]tools[/\\][^/\\]+$')) or '.'
local loadchunk = loadstring or load

local function read(name)   -- an addon file by name, from Core/, Data/ or UI/
    for _, dir in ipairs({'Core/', 'Data/', 'UI/'}) do
        local f = io.open(ROOT .. '/' .. dir .. name, 'rb')
        if f then local text = f:read('*a'); f:close(); return text end
    end
    error('addon file not found: ' .. name)
end

local function fresh()
    ns = {}; clock = 1000; messages = {}; SlashCmdList = {}; frames = {}; plates = {}; guids = {}; units = {}
    player = {level = 10, xp = 100, max = 1000, rested = 0}
    NgcFarmDB = nil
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
        'Leveling.lua', 'History.lua', 'Recorder.lua', 'Tracker.lua', 'Migrate.lua', 'Core.lua', 'Watch.lua', 'MobMarkers.lua', 'SessionHUD.lua', 'MapOverlay.lua'}) do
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

test('mobs that are not farm mobs get no marker (KTL is gone from nameplates)', function()
    ns.Session.Start(true)
    units.gray = {name = 'Kobold Vermin', level = 2}
    local gray = plate('nameplate6', 6, 'Kobold Vermin', 2)
    ns.MobMarkers:AddUnit('nameplate6')
    assert(marker(gray) == nil or not marker(gray):IsShown())
end)

test('session XP per hour counts level-ups and ignores paused time', function()
    local S = ns.Session
    S.Start(true)
    xp(400)                        -- +300
    clock = 1000 + 1800
    local r = S.GetReport()
    assert(r.xp == 300 and r.xpPerHour == 600 and r.leveling and r.xpToLevel == 600)
    assert(r.secondsToLevel == 3600)
    xp(50, 11, 1100)               -- +600 to finish level 10, +50 into 11
    r = S.GetReport()
    assert(r.xp == 950, 'level-up gain: ' .. r.xp)
    S.Pause()
    xp(500)                        -- gained while paused: not counted
    clock = clock + 600
    r = S.GetReport()
    assert(r.paused and not r.running and r.xp == 950 and r.elapsed == 1800)
    S.Start(false)
    xp(600)                        -- +100 after resume
    r = S.GetReport()
    assert(r.running and r.xp == 1050)
    xp(20, 11)                     -- XP fell at the same level => wrapped into a level
    assert(S.GetReport().xp == 1050 + (1100 - 600) + 20)
    local before = #messages
    SlashCmdList.NGCFARM('stop')
    local reported = false
    for i = before + 1, #messages do if messages[i]:find('Session 30.0 min', 1, true) then reported = true end end
    assert(reported, 'Stop reports the finished session, not the passive one after it')
    r = S.GetReport()
    assert(r.passive and r.running and r.xp == 0 and r.elapsed == 0, 'Stop: passive tracking again, its counters at 0')
    assert(ns.Session.LastFinished().report.xp == 1050 + (1100 - 600) + 20, 'the finished session is kept apart')
    SlashCmdList.NGCFARM('resume')
    assert(S.IsPassive(), 'a finished session is not resumable')
    S.Start(false)
    r = S.GetReport()
    assert(r.running and not r.passive and r.xp == 0 and r.elapsed == 0, 'Start after Stop begins a new session')
end)

test('pause and resume slash commands', function()
    SlashCmdList.NGCFARM('pause')
    assert(messages[#messages]:find('No running session', 1, true))
    SlashCmdList.NGCFARM('start')
    SlashCmdList.NGCFARM('add 8170 1')
    SlashCmdList.NGCFARM('pause')
    assert(ns.Session.IsPaused() and messages[#messages]:find('paused', 1, true))
    local total = ns.Session.GetReport().total
    SlashCmdList.NGCFARM('resume')
    assert(ns.Session.IsRunning() and ns.Session.GetReport().total == total)
end)

test('session window scales from its corner grip and remembers it', function()
    UIParent.GetEffectiveScale = function() return 1 end
    cursorX, cursorY = 0, 0
    function GetCursorPosition() return cursorX, cursorY end
    SlashCmdList.NGCFARM('hud')
    local f = ns.SessionHUD.frame
    local g = f.grip
    assert(g and g.point[1] == 'BOTTOMRIGHT')
    f.left, f.top = 100, 600
    cursorX, cursorY = 340, 450
    g.scripts.OnMouseDown(g, 'LeftButton')
    cursorX = 340 + ns.SessionHUD.WIDTH / 2              -- drag right by half the width
    g.scripts.OnUpdate(g, .02)
    assert(math.abs(f:GetScale() - 1.5) < 1e-9, tostring(f:GetScale()))
    assert(f.point[1] == 'TOPLEFT' and f.point[3] == 'BOTTOMLEFT' and math.abs(f.point[4] - 100 / 1.5) < 1e-9, 'top-left stays put')
    g.scripts.OnMouseUp(g, 'LeftButton')
    assert(g.scripts.OnUpdate == nil and NgcFarmDB.hud.scale == f:GetScale() and NgcFarmDB.hud.point == 'TOPLEFT')
    f.left, f.top = 100 / 1.5, 600 / 1.5
    g.scripts.OnMouseDown(g, 'LeftButton'); cursorX = -5000; g.scripts.OnUpdate(g, .02); g.scripts.OnMouseUp(g, 'LeftButton')
    assert(NgcFarmDB.hud.scale == ns.SessionHUD.MIN_SCALE, 'clamped')
    g.scripts.OnClick(g, 'RightButton')
    assert(NgcFarmDB.hud.scale == 1 and f:GetScale() == 1)
    -- A saved scale is applied when the window is created again (after /reload).
    NgcFarmDB.hud.scale = 1.25
    ns.SessionHUD.frame = nil
    SlashCmdList.NGCFARM('hud')
    assert(ns.SessionHUD.frame:GetScale() == 1.25)
end)

test('session window visibility survives logout and reload', function()
    SlashCmdList.NGCFARM('hud')
    local f = ns.SessionHUD.frame
    assert(f:IsShown() and NgcFarmDB.hud.visible == true)
    f:Hide()                                             -- the game hiding frames at logout / reload
    assert(NgcFarmDB.hud.visible == true, 'logout must not save the window as hidden')
    -- Next login: the saved visibility brings it back.
    ns.SessionHUD.frame = nil
    for _, fr in ipairs(frames) do
        if fr.events.PLAYER_LOGIN and fr.events.PLAYER_ENTERING_WORLD then fr.scripts.OnEvent(fr, 'PLAYER_LOGIN') end
    end
    assert(ns.SessionHUD.frame and ns.SessionHUD.frame:IsShown())
    -- Closing it yourself is remembered.
    ns.SessionHUD.frame.close.scripts.OnClick()
    assert(NgcFarmDB.hud.visible == false and not ns.SessionHUD.frame:IsShown())
    ns.SessionHUD.frame = nil
    for _, fr in ipairs(frames) do
        if fr.events.PLAYER_LOGIN and fr.events.PLAYER_ENTERING_WORLD then fr.scripts.OnEvent(fr, 'PLAYER_ENTERING_WORLD') end
    end
    assert(ns.SessionHUD.frame == nil, 'a closed window stays closed')
end)

test('session window collapses to a bar with the total and a hover card', function()
    SlashCmdList.NGCFARM('hud')
    local f = ns.SessionHUD.frame
    f.startStop.scripts.OnClick(); f.scripts.OnUpdate(f, 1)
    local fullHeight = f.height
    assert(f.grip:IsShown() and f.grip.width == 16, 'full window: the 16 px grip')
    NgcFarmDB.hud.collapsedLayout = 'horizontal'          -- 3.10: vertical is the default; this is the bar
    ns.SessionHUD:SetCollapsed(not ns.SessionHUD.Collapsed())
    assert(NgcFarmDB.hud.collapsed == true and ns.SessionHUD.Collapsed())
    assert(f.bar:IsShown() and f.barHit:IsShown() and f.bar:GetText():find('Total', 1, true), tostring(f.bar:GetText()))
    for _, key in ipairs({'state', 'xp', 'startStop', 'stop', 'reset'}) do
        assert(not f[key]:IsShown(), key .. ' hidden in the bar')
    end
    -- 3.10: the resize grip stays, smaller, in the corner padding.
    assert(f.grip:IsShown() and f.grip.width == 10 and f.grip.point[1] == 'BOTTOMRIGHT' and f.grip.point[2] == -1, 'collapsed: 10 px grip')
    for key, row in pairs(f.statRows) do assert(not row.name:IsShown() and not row.value:IsShown(), key .. ' row hidden in the bar') end
    for _, h in ipairs(f.hovers) do assert(not h:IsShown(), h.key .. ' hover area hidden in the bar') end
    assert(f.head:IsShown(), 'the header keeps its tooltip in the bar')
    assert(f.brand:IsShown() and f.brand.point[1] == 'TOPLEFT' and f.bar.point[1] == 'TOPLEFT' and f.bar.point[3] < f.brand.point[3],
        'two lines: title, then total and kills')
    assert(f.height <= 60 and f.height < fullHeight, tostring(f.height))
    assert(f.close:IsShown() and f.main:IsShown() and f.collapse:IsShown(), 'title buttons stay')
    assert(f.bar:GetText():find('0 kills', 1, true), f.bar:GetText())
    -- Rec stays on the bar (as a pictogram) when recording is enabled in Options.
    NgcFarmDB.recording = true; f.scripts.OnUpdate(f, 1)
    assert(f.rec:IsShown() and f.rec.width == 22 and not f.rec:GetText():find('Rec', 1, true), tostring(f.rec:GetText()))
    f.rec.scripts.OnClick(); f.scripts.OnUpdate(f, 1)
    assert(ns.Recorder.IsRecording() and f.rec:GetText():find('stop.tga', 1, true), tostring(f.rec:GetText()))
    -- The live sample grade on the title: poor, then up as kills and time grow.
    assert(f.brand:GetText():find('grade_poor.tga', 1, true), f.brand:GetText())
    local rec = ns.Recorder.Current()
    for i = 1, 20 do rec.kills[i] = {id = 113, name = 'Stonetusk Boar', t = i} end
    rec.seconds = 299; f.scripts.OnUpdate(f, 1)
    assert(f.brand:GetText():find('grade_poor.tga', 1, true), '20 kills, 4:59: still Poor')
    rec.seconds = 300; f.scripts.OnUpdate(f, 1)
    assert(f.brand:GetText():find('grade_bronze.tga', 1, true), f.brand:GetText())
    GameTooltip.lines = nil; f.barHit.scripts.OnEnter(f.barHit)
    assert(table.concat(GameTooltip.lines, '\n'):find('Sample: ', 1, true), 'grade in the card')
    f.barHit.scripts.OnLeave(f.barHit)
    rec.kills, rec.seconds = {}, 0
    f.rec.scripts.OnClick(); f.scripts.OnUpdate(f, 1)
    assert(not ns.Recorder.IsRecording())
    NgcFarmDB.recording = nil; f.scripts.OnUpdate(f, 1)
    assert(f.rec:IsShown(), '3.0: Rec is how farms are made, always there')
    f.startStop.scripts.OnClick(); f.scripts.OnUpdate(f, 1)      -- Stop recording ended the session: start again
    GameTooltip.lines = nil
    f.barHit.scripts.OnEnter(f.barHit)
    local card = table.concat(GameTooltip.lines or {}, '\n')
    -- 3.10: the essentials at once, the breakdown under Shift.
    for _, want in ipairs({'Status: Running', 'GP/H: collecting data…', 'Total: ', 'Kills: ', 'Shift: details'}) do
        assert(card:find(want, 1, true), want .. ' in\n' .. card)
    end
    for _, gone in ipairs({'GP/H time', 'not necessarily gold earned', 'Coins: ', 'Loot: '}) do
        assert(not card:find(gone, 1, true), gone .. ' only with Shift:\n' .. card)
    end
    IsShiftKeyDown = function() return true end
    GameTooltip.lines = nil; ns.SessionHUD:ModifierChanged()
    card = table.concat(GameTooltip.lines or {}, '\n')
    for _, want in ipairs({'Status: Running', 'GP/H: collecting data…', 'GP/H time: 0:00', 'not necessarily gold earned', 'Total: ', 'Coins: ', 'Loot: ', 'Kills: '}) do
        assert(card:find(want, 1, true), want .. ' in\n' .. card)
    end
    assert(not card:find('Shift: details', 1, true))
    IsShiftKeyDown = nil
    GameTooltip.lines = nil; f.scripts.OnUpdate(f, 1)
    assert(GameTooltip.lines and #GameTooltip.lines > 0, 'the card stays live while hovered')
    f.barHit.scripts.OnLeave(f.barHit)
    -- Collapsed state survives a reload; expanding brings everything back.
    ns.SessionHUD.frame = nil; SlashCmdList.NGCFARM('hud'); f = ns.SessionHUD.frame
    assert(f.bar:IsShown() and not f.statRows.total.value:IsShown())
    ns.SessionHUD:SetCollapsed(not ns.SessionHUD.Collapsed())
    assert(NgcFarmDB.hud.collapsed == false and not f.bar:IsShown() and f.statRows.total.value:IsShown() and f.startStop:IsShown())
    assert(f.height > 32)
    SlashCmdList.NGCFARM('stop')
end)

test('collapsed bar: time to level, its tooltip, the option and the room kept for it', function()
    local HUD, S = ns.SessionHUD, ns.Session
    local function plain(text) return ((text or ''):gsub('|T.-|t', '@'):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
    local function tip(area)
        GameTooltip.lines, GameTooltip.text = nil, nil
        area.scripts.OnEnter(area)
        return GameTooltip.text, GameTooltip.lines or {}
    end
    -- Formats.
    assert(HUD.ShortTime(5040) == '1h 24m' and HUD.ShortTime(1440) == '24m' and HUD.ShortTime(59) == '<1m' and HUD.ShortTime(0) == '<1m')
    assert(HUD.ShortTime(3600) == '1h 0m' and HUD.ShortTime(359999) == '99h 59m')
    assert(HUD.LevelETA({leveling = true, secondsToLevel = 360000}) == nil and HUD.LevelETA({leveling = false, secondsToLevel = 60}) == nil)
    SlashCmdList.NGCFARM('hud')
    local f = HUD.frame
    f.startStop.scripts.OnClick(); f.scripts.OnUpdate(f, 1)
    assert(not f.ttl:IsShown() and not f.ttlHit:IsShown(), 'the full window has no TTL')
    local fullXP = f.xp:GetText()
    NgcFarmDB.hud.collapsedLayout = 'horizontal'
    ns.SessionHUD:SetCollapsed(not ns.SessionHUD.Collapsed())
    -- No XP yet: a dash, never 0 or infinity; the tooltip says why.
    assert(f.ttl:IsShown() and f.ttlHit:IsShown() and plain(f.ttl:GetText()) == 'TTL: —', plain(f.ttl:GetText()))
    assert(f.ttl.point[1] == 'TOPRIGHT' and f.ttl.point[2] == -10 and f.ttl.point[3] == f.bar.point[3], 'right end of the total line')
    assert(f.ttl.point[3] < f.close.point[3], 'under the header buttons')
    local title, lines = tip(f.ttlHit)
    assert(title == 'Time to next level' and #lines == 1 and lines[1] == 'Not enough XP data.', tostring(lines[1]))
    assert(f.ttlHit.scripts.OnDragStart, 'TTL drags the window like the rest of the bar')
    f.ttlHit.scripts.OnLeave(f.ttlHit)
    local width, height = f.width, f.height
    assert(width >= HUD.BAR_WIDTH and height <= 60, 'room for TTL, not a taller bar: ' .. width .. 'x' .. height)
    local slot = f.bar.width
    assert(slot + HUD.TTL_GAP + f.ttlReserve + 20 == width, 'total slot + gap + TTL fill the bar')
    assert(f.barHit.width <= slot + 4, 'the hover card area stops before TTL')
    assert(f.brand.width == HUD.BrandWidth(true) + width - HUD.BAR_WIDTH, 'the title uses the extra width, still left of the buttons')
    -- XP: the same estimate as the full window (Core secondsToLevel from the session XP/h).
    xp(400); clock = clock + 1800; f.scripts.OnUpdate(f, 1)        -- +300 in 30 min: 600 XP/h, 600 to go
    local r = S.GetReport()
    assert(r.secondsToLevel == 3600 and plain(f.ttl:GetText()) == 'TTL: 1h 0m', plain(f.ttl:GetText()))
    -- The full window and the hover card: H:MM, no seconds.
    assert(HUD.ClockTime(5079) == '1:24' and HUD.ClockTime(1440) == '0:24' and HUD.ClockTime(59) == '<0:01' and HUD.ClockTime(359999) == '99:59')
    assert(f.xp:GetText():find('level in 1:00$'), f.xp:GetText())
    title, lines = tip(f.barHit)
    assert(table.concat(lines, '\n'):find('(level in 1:00)', 1, true), table.concat(lines, '\n'))
    f.barHit.scripts.OnLeave(f.barHit)
    title, lines = tip(f.ttlHit)
    assert(title == 'Time to next level' and #lines == 1 and lines[1] == 'XP/h: 600', tostring(lines[1]))
    GameTooltip.lines = nil; f.scripts.OnUpdate(f, 1)
    assert(GameTooltip.lines and GameTooltip.lines[1] == 'XP/h: 600', 'the TTL tooltip stays live while hovered')
    f.ttlHit.scripts.OnLeave(f.ttlHit)
    assert(f.width == width and f.bar.width == slot, 'a new time moves nothing')
    -- Level-up: the next level's estimate.
    xp(50, 11, 1100); f.scripts.OnUpdate(f, 1)                      -- 950 XP in 30 min: 1,900 XP/h, 1,050 to go
    assert(plain(f.ttl:GetText()) == 'TTL: 33m', plain(f.ttl:GetText()))
    -- Paused: frozen with the session's XP/h; Reset: no data again.
    S.Pause(); clock = clock + 600; f.scripts.OnUpdate(f, 1)
    assert(plain(f.ttl:GetText()) == 'TTL: 33m', 'paused: ' .. plain(f.ttl:GetText()))
    S.Start(false); S.Reset(); f.scripts.OnUpdate(f, 1)
    assert(plain(f.ttl:GetText()) == 'TTL: —' and select(2, tip(f.ttlHit))[1] == 'Not enough XP data.')
    f.ttlHit.scripts.OnLeave(f.ttlHit)
    -- A very slow rate (100 h and more): no believable estimate, the rate is still in the tooltip.
    xp(51); clock = clock + 3600; f.scripts.OnUpdate(f, 1)
    assert(plain(f.ttl:GetText()) == 'TTL: —' and select(2, tip(f.ttlHit))[1] == 'XP/h: 1', select(2, tip(f.ttlHit))[1])
    f.ttlHit.scripts.OnLeave(f.ttlHit)
    xp(1000); f.scripts.OnUpdate(f, 1)
    -- Tooltips stay apart: the total shows the session card, TTL only its own.
    title = tip(f.barHit); assert(title == 'NgcFarm session', tostring(title)); f.barHit.scripts.OnLeave(f.barHit)
    for _, h in ipairs(f.hovers) do assert(h.key ~= 'ttl' and not h:IsShown()) end
    -- The option: off removes TTL and its room at once, on brings both back (no /reload).
    assert(HUD.ShowTTL() and NgcFarmDB.hud.showTTL == nil, 'on by default')
    HUD:SetShowTTL(false)
    assert(NgcFarmDB.hud.showTTL == false and not f.ttl:IsShown() and not f.ttlHit:IsShown())
    assert(f.width == HUD.BAR_WIDTH and f.bar.width == HUD.BAR_WIDTH - 20 and f.height == height, 'no room kept')
    assert(f.brand.width == HUD.BrandWidth(true), 'the title as before')
    HUD:SetShowTTL(true)
    assert(f.ttl:IsShown() and f.width == width and f.bar.width == slot)
    -- Show XP/h (the full window's line) does not turn TTL or its tooltip off.
    HUD:SetShowXP(false); f.scripts.OnUpdate(f, 1)
    assert(f.ttl:IsShown() and plain(f.ttl:GetText()):find('^TTL: %d') and select(2, tip(f.ttlHit))[1]:find('^XP/h: '))
    f.ttlHit.scripts.OnLeave(f.ttlHit)
    HUD:SetShowXP(true)
    -- Long gold and kill counts with client-like widths: the shorter text, never under TTL.
    local FS = getmetatable(f.bar)
    local function px(fs, s) return #plain(s) * (fs.fontSize or 12) * .54 end
    FS.SetFont = function(self, _, size) self.fontSize = size end
    FS.GetUnboundedStringWidth = function(self) return px(self, self.text) end
    HUD:ApplyStyle(); f.scripts.OnUpdate(f, 1)
    width, slot = f.width, f.bar.width
    assert(slot + HUD.TTL_GAP + f.ttlReserve + 20 == width and plain(f.bar:GetText()):find('^Total'), 'a short total keeps its label')
    S.Current().copper, S.Current().kills = 123456789, 12345; f.scripts.OnUpdate(f, 1)
    local text = plain(f.bar:GetText())
    assert(not text:find('Total', 1, true) and text:find('12345 kills', 1, true), text)
    assert(f.width == width and f.bar.width == slot and px(f.bar, f.bar:GetText()) <= slot, 'the bar keeps its size; the text fits: ' .. px(f.bar, f.bar:GetText()) .. ' / ' .. slot)
    assert(10 + slot + HUD.TTL_GAP <= f.width - 10 - f.ttlReserve, 'no overlap')
    -- Font sizes: the room follows the font (measured), the font is never shrunk; window scale changes nothing.
    HUD:SetFontSize(20)
    assert(f.width > width and f.bar.width + HUD.TTL_GAP + f.ttlReserve + 20 == f.width and f.sizes.ttl == 21 and f.sizes.bar == 21)
    HUD:SetFontSize(11); assert(f.width == width)
    HUD:SetScale(1.5, true); f.scripts.OnUpdate(f, 1); assert(f.width == width); HUD:SetScale(1, true)
    S.Current().copper, S.Current().kills = 0, 0
    FS.GetUnboundedStringWidth, FS.SetFont = nil, function() end
    -- Max level: no TTL and no room for it.
    player.level = 60; f.scripts.OnUpdate(f, 1)
    assert(not f.ttl:IsShown() and not f.ttlHit:IsShown() and f.width == HUD.BAR_WIDTH)
    player.level = 11; f.scripts.OnUpdate(f, 1)
    assert(f.ttl:IsShown())
    -- No timer of its own: refreshed by the session window's one-second update.
    assert(f.ttlHit.scripts.OnUpdate == nil and f.ttl.scripts.OnUpdate == nil)
    -- Expanded: no TTL, the full window as before.
    ns.SessionHUD:SetCollapsed(not ns.SessionHUD.Collapsed())
    assert(not f.ttl:IsShown() and not f.ttlHit:IsShown() and f.width == HUD.WIDTH and f.xp:IsShown())
    assert(f.xp:GetText():find('^XP/h: '), f.xp:GetText())
    SlashCmdList.NGCFARM('stop')
    assert(fullXP:find('^XP/h: '))
end)

test('an unsaved recording summary comes back after a reload', function()
    NgcFarmDB.customFarms, NgcFarmDB.customNextID = {}, 3
    NgcFarmDB.recordDraft = {name = 'Kobold Vermin', zone = 'Elwynn Forest', map = 0, seconds = 300, xp = 0, coins = 120,
        kills = {{id = 6, name = 'Kobold Vermin', x = 1, y = 2}, {id = 6, name = 'Kobold Vermin', x = 3, y = 2},
            {id = 525, name = 'Mangy Wolf', x = 50, y = 2}},
        npcs = {{id = 6, name = 'Kobold Vermin', count = 2}, {id = 525, name = 'Mangy Wolf', count = 1}},
        items = {}, spawns = {{id = 6, name = 'Kobold Vermin', x = 2, y = 2, kills = 2}, {id = 525, name = 'Mangy Wolf', x = 50, y = 2, kills = 1}},
        seen = {}, sightingCount = 0, walked = 0}
    for _, fr in ipairs(frames) do
        if fr.events.PLAYER_LOGIN and fr.events.PLAYER_ENTERING_WORLD then fr.scripts.OnEvent(fr, 'PLAYER_LOGIN') end
    end
    local d = ns.SessionHUD.summary
    assert(d and d:IsShown() and d.name:GetText() == 'Kobold Vermin')
    assert(d.loot:GetText():find('—', 1, true), 'no loot: a dash')
    -- X on a mob row deletes it from the draft before saving. 3.2: its kills and spawns go; the coins
    -- have no source (no loot per corpse) and the wolf was killed in this session, so they are set
    -- aside as uncertain - never split by kills, never left to the boar.
    local wolfRow
    for _, r in ipairs(d.mobRows) do if r:IsShown() and r.remove.key == 525 then wolfRow = r end end
    assert(wolfRow, 'the wolf has a row')
    wolfRow.remove.scripts.OnClick(wolfRow.remove)
    local draft = NgcFarmDB.recordDraft
    assert(#draft.kills == 2 and draft.coins == 0 and draft.uncertain.coins == 120, 'coins set aside: ' .. tostring(draft.coins))
    assert(draft.removedMobs == nil and not d.note:GetText():find('Restore', 1, true), d.note:GetText())
    assert(d.note:GetText():find('Not counted:', 1, true), d.note:GetText())
    for _, r in ipairs(d.mobRows) do assert(not (r:IsShown() and r.remove.key == 525), 'wolf row gone') end
    d.name:SetText('')                                    -- an empty name keeps the default
    d.save.scripts.OnClick()
    local farm = ns.Recorder.List()[1]
    assert(farm and farm.id == 3 and farm.name == 'Kobold Vermin' and NgcFarmDB.recordDraft == nil)
    assert(#farm.npcs == 1 and #farm.spawns == 1, 'saved without the wolf')
end)

test('removing a mob: exact loot per corpse, observed pieces of older data, loot of unknown source set aside - never by kills', function()
    local R = ns.Recorder
    assert(ns.Routes == nil and ns.Recommendations == nil and ns.Spots == nil and ns.RouteData == nil, '3.0: no generator, no drop tables')
    assert(R.RestoreNPC == nil and R.RemovedMobs == nil, '3.2: no Restore')
    -- An old farm without loot per corpse or observations: nothing can be told apart, so all of its
    -- loot, coins and XP are set aside (not 3/4 of them kept by a share of kills).
    local farm = {kills = {{id = 113, name = 'Stonetusk Boar'}, {id = 113, name = 'Stonetusk Boar'}, {id = 113, name = 'Stonetusk Boar'},
            {id = 525, name = 'Mangy Wolf'}},
        npcs = {{id = 113, name = 'Stonetusk Boar', count = 3}, {id = 525, name = 'Mangy Wolf', count = 1}},
        seen = {{id = 525, name = 'Mangy Wolf', count = 2}}, sightingCount = 2,
        spawns = {{id = 113, name = 'Stonetusk Boar'}, {id = 525, name = 'Mangy Wolf'}},
        items = {[2318] = 10, [9999] = 4}, coins = 400, xp = 800, seconds = 600}
    assert(R.RemoveNPC(farm, 525))
    assert(next(farm.items) == nil and farm.coins == 0 and farm.xp == 0, 'nothing kept by kills: ' .. tostring(farm.items[2318]))
    assert(farm.uncertain.items[2318] == 10 and farm.uncertain.items[9999] == 4 and farm.uncertain.coins == 400 and farm.uncertain.xp == 800)
    assert(#farm.kills == 3 and #farm.npcs == 1 and #farm.seen == 0 and #farm.spawns == 1 and farm.sightingCount == 0 and farm.seconds == 600)
    assert(farm.removedMobs == nil and farm.formerMobs[525] == 'Mangy Wolf', 'no Restore data, only that it was on the farm')
    assert(not R.RemoveNPC(farm, 525), 'already gone')
    local u = R.UncertainOf(farm)
    assert(u.pieces == 14 and u.coins == 400 and u.xp == 800 and u.kinds == 2)
    -- With loot observations of its corpses (older data, no loot per corpse): exactly the pieces its
    -- observed corpses had are its own.
    local observed = {kills = {{id = 113, name = 'Boar'}, {id = 525, name = 'Wolf'}}, killCount = 2,
        npcs = {{id = 113, name = 'Boar', count = 1}, {id = 525, name = 'Wolf', count = 1}}, items = {[2318] = 5}, coins = 0, xp = 0, seconds = 60,
        drop = {v = 1, kills = {[113] = 1, [525] = 1}, loot = {obs = {[113] = 1, [525] = 1}, empty = {}, hits = {[113] = {[2318] = {1, 1}}, [525] = {[2318] = {1, 4}}}},
            skin = {obs = {}, hits = {}}, loose = {}, group = 0, hidden = 0}}
    assert(R.RemoveNPC(observed, 525) and observed.items[2318] == 1 and observed.killCount == 1 and observed.drop.loot.obs[525] == nil)
    assert(observed.uncertain == nil, 'nothing uncertain: every piece had a source')

    local row = R.Evaluate((function() farm.id = 1; farm.name = 'x'; return farm end)(), {fee = .05})
    assert(row.routeKills == 3 and #row.members == 1 and row.total == 0, 'the estimate is recalculated without it')
    -- Loot recorded per corpse: removing a mob takes exactly what it dropped.
    local rec = {lootNpc = {}, mobLoot = {}}
    local function from(guid, npc, item, n, coins)
        rec.lootNpc[guid] = npc; local k = guid .. ':' .. (coins and 'coins' or item); rec.mobLoot[k] = math.max(rec.mobLoot[k] or 0, n)
    end
    from('G1', 113, 2318, 2); from('G1', 113, 2318, 2)          -- reopened: once
    from('G2', 113, 2318, 1); from('G2', 113, nil, 30, true); from('G3', 525, 2318, 3); from('G3', 525, 5469, 1)
    local mob = R.MobLoot(rec)
    assert(mob[113].items[2318] == 3 and mob[113].coins == 30 and mob[525].items[2318] == 3 and mob[525].items[5469] == 1)
    local exact = {kills = {{id = 113, name = 'Stonetusk Boar'}, {id = 113, name = 'Stonetusk Boar'}, {id = 525, name = 'Mangy Wolf'}},
        npcs = {{id = 113, name = 'Stonetusk Boar', count = 2}, {id = 525, name = 'Mangy Wolf', count = 1}},
        items = {[2318] = 6, [5469] = 1}, coins = 30, xp = 300, seconds = 600, mobLoot = mob}
    assert(R.RemoveNPC(exact, 525))
    assert(exact.items[2318] == 3 and exact.items[5469] == nil and exact.coins == 30, 'exact loot removed, the boar\'s stays')
    assert(exact.xp == 0 and exact.uncertain.xp == 300, 'XP is never per mob: set aside, not split')
    assert(exact.mobLoot[525] == nil and exact.mobLoot[113])
    assert(R.RemoveNPC(exact, 113) and next(exact.items) == nil and exact.coins == 0 and #exact.npcs == 0 and (exact.killCount or 0) == 0)
end)

test('session window shows bags, crowding and auto-pause', function()
    local W = ns.Watch
    W.ResetBags(); W.ResetCrowd()
    local free = {[0] = 2, 0, 0, 0, 0}
    C_Container = {GetContainerNumFreeSlots = function(bag) return free[bag], 0 end}
    SlashCmdList.NGCFARM('hud')
    local f = ns.SessionHUD.frame
    f.startStop.scripts.OnClick(); f.scripts.OnUpdate(f, 1)
    assert(not f.watch:IsShown(), 'bag space check is off by default')
    NgcFarmDB.bagCheck = true; f.scripts.OnUpdate(f, 1)
    assert(f.watch:IsShown() and f.watch:GetText():find('Bags: 2 free', 1, true), tostring(f.watch:GetText()))
    assert(f.watch:GetText():find('ff8a7a', 1, true), 'two free slots: warning colour')
    for i = 1, 6 do W.TappedByOthers() end
    f.scripts.OnUpdate(f, 1)
    assert(not f.watch:GetText():find('Crowded', 1, true), 'players-nearby check is off by default')
    NgcFarmDB.crowdCheck = true
    for i = 1, 6 do W.TappedByOthers() end
    f.scripts.OnUpdate(f, 1)
    assert(f.watch:GetText():find('Crowded', 1, true) and f.bar:GetText():find('crowded', 1, true))
    W.ResetCrowd(); NgcFarmDB.crowdCheck = nil
    clock = clock + 400; assert(W.CheckIdle(clock))
    f.scripts.OnUpdate(f, 1)
    assert(f.state:GetText():find('Auto-paused', 1, true) and f.watch:GetText():find('fight to go on', 1, true))
    SlashCmdList.NGCFARM('stop')
    C_Container = nil; NgcFarmDB.bagCheck = nil
end)

test('HUD pause, resume, stop and XP line', function()
    SlashCmdList.NGCFARM('hud')
    local f = ns.SessionHUD.frame
    assert(f:IsShown() and f.startStop:GetText() == 'Start' and f.stop.enabled == false)
    f.startStop.scripts.OnClick()
    assert(ns.Session.IsRunning() and f.startStop:GetText() == 'Pause' and f.stop.enabled == true)
    xp(1000, 10, 2000)              -- +900
    clock = 1000 + 3600
    f.scripts.OnUpdate(f, 1)
    assert(f.xp:GetText():find('XP/h: 900', 1, true), f.xp:GetText())
    f.startStop.scripts.OnClick()
    assert(ns.Session.IsPaused() and f.startStop:GetText() == 'Resume' and f.state:GetText():find('Paused', 1, true))
    f.startStop.scripts.OnClick()
    assert(ns.Session.IsRunning() and f.startStop:GetText() == 'Pause')
    f.stop.scripts.OnClick()
    -- Stop: passive tracking again (Start begins a session; nothing to stop or pause by hand).
    assert(f.startStop:GetText() == 'Start' and f.state:GetText():find('Passive', 1, true) and f.stop.enabled == false)
    assert(f.context:GetText():find('Passive', 1, true), f.context:GetText())
    assert(messages[#messages]:find('Coins are real gold', 1, true), 'stop prints the report')
    assert(ns.SessionHUD.Thousands(1234567) == '1,234,567' and ns.SessionHUD.Thousands(12) == '12')
    local height = f.height
    player.level = 60
    f.startStop.scripts.OnClick(); f.scripts.OnUpdate(f, 1)
    assert(not f.xp:IsShown() and f.height < height, '3.9: max level - no XP line, no room kept')
end)

-- 3.9: XP displays go at max level (Forever: 60) - one check, Leveling.ShowXPStats.
local function plainText(text) return ((text or ''):gsub('|T.-|t', '@'):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
local function card(f)
    GameTooltip.lines, GameTooltip.text = nil, nil
    IsShiftKeyDown = function() return true end            -- the whole card, details included
    f.barHit.scripts.OnEnter(f.barHit)
    IsShiftKeyDown = nil
    local text = table.concat(GameTooltip.lines or {}, '\n')
    f.barHit.scripts.OnLeave(f.barHit)
    return text
end

test('max level: the limit comes from the Forever client API, 60 only as the last resort', function()
    local L = ns.Leveling
    GetMaxPlayerLevel = nil
    assert(L.MaxLevel() == 60, 'no API at all: Forever 60')
    MAX_PLAYER_LEVEL = 70; assert(L.MaxLevel() == 70); MAX_PLAYER_LEVEL = nil
    function GetMaxPlayerLevel() return 60 end
    function GetMaxLevelForPlayerExpansion() return 60 end
    player.level = 59; assert(L.ShowXPStats() and L.PlayerState() ~= nil)
    player.level = 60; assert(not L.ShowXPStats() and L.PlayerState() == nil)
    function GetMaxLevelForPlayerExpansion() return 70 end                  -- the client decides, not a constant
    assert(L.ShowXPStats())
    player.level = 59; function IsPlayerAtEffectiveMaxLevel() return true end
    assert(not L.ShowXPStats(), 'effective max level counts too')
    IsPlayerAtEffectiveMaxLevel, GetMaxLevelForPlayerExpansion = nil, nil
end)

test('level 59: XP line, TTL and the hover card XP/h as before', function()
    local HUD = ns.SessionHUD
    player.level, player.xp, player.max = 59, 1000, 200000
    SlashCmdList.NGCFARM('hud')
    local f = HUD.frame
    f.startStop.scripts.OnClick()
    xp(31000); clock = clock + 3600; f.scripts.OnUpdate(f, 1)        -- 30,000 XP/h
    assert(f.xp:IsShown() and f.xp:GetText():find('XP/h: 30,000', 1, true), f.xp:GetText())
    assert(card(f):find('XP/h: 30,000', 1, true))
    ns.SessionHUD:SetCollapsed(not ns.SessionHUD.Collapsed()); f.scripts.OnUpdate(f, 1)
    assert(f.ttl:IsShown() and plainText(f.ttl:GetText()):find('^TTL: %d'), plainText(f.ttl:GetText()))
    NgcFarmDB.hud.collapsedLayout = 'vertical'; HUD:Layout(); f.scripts.OnUpdate(f, 1)
    assert(f.ttl:IsShown(), 'vertical panel: TTL row')
end)

test('level-up 59 -> 60: every XP display goes at once, rows close up, gold/loot/kills stay', function()
    local HUD, S = ns.SessionHUD, ns.Session
    player.level, player.xp, player.max = 59, 1000, 200000
    SlashCmdList.NGCFARM('hud')
    local f = HUD.frame
    SlashCmdList.NGCFARM('start'); SlashCmdList.NGCFARM('add 8170 1')
    xp(31000); clock = clock + 3600; f.scripts.OnUpdate(f, 1)
    -- Full window.
    local fullHeight = f.height
    -- The ding: XP to the end of 59 still counts, UnitLevel may lag behind PLAYER_LEVEL_UP.
    player.xp, player.max = 0, 0
    levelEvents.scripts.OnEvent(levelEvents, 'PLAYER_LEVEL_UP', 60)     -- player.level still 59 here
    coreFrame.scripts.OnEvent(coreFrame, 'PLAYER_XP_UPDATE', 'player')
    local r = S.GetReport()
    assert(r.xp == 199000, 'XP up to the ding kept: ' .. tostring(r.xp))
    assert(not ns.Leveling.ShowXPStats() and r.showXP == false and not r.leveling)
    assert(not f.xp:IsShown() and f.height < fullHeight, 'full window: XP line gone with its room')
    local text = card(f)
    assert(not text:find('XP', 1, true) and not text:find('level', 1, true), text)
    for _, want in ipairs({'GP/H', 'Total', 'Coins', 'Loot', 'Kills'}) do assert(text:find(want, 1, true), want) end
    player.level = 60
    -- Collapsed horizontal bar: no TTL, no room kept for it.
    NgcFarmDB.hud.collapsedLayout = 'horizontal'
    ns.SessionHUD:SetCollapsed(not ns.SessionHUD.Collapsed()); f.scripts.OnUpdate(f, 1)
    assert(not f.ttl:IsShown() and not f.ttlHit:IsShown() and f.width == HUD.BAR_WIDTH, tostring(f.width))
    assert(f.bar:IsShown() and f.bar:GetText():find('Total', 1, true))
    -- Vertical panel: rows GP/H, Total, Kills only; height as without a TTL row.
    NgcFarmDB.hud.collapsedLayout = 'vertical'; HUD:Layout(); f.scripts.OnUpdate(f, 1)
    assert(not f.ttl:IsShown() and f.vgph:IsShown() and f.vtotal:IsShown() and f.vkills:IsShown())
    -- Saved XP and history are untouched.
    SlashCmdList.NGCFARM('stop')
    assert(S.LastFinished().report.xp == 199000, 'the finished session keeps its XP')
    local hist = ns.History and ns.History.List and ns.History.List() or NgcFarmDB.history or {}
    local kept = false
    for _, e in pairs(hist) do if type(e) == 'table' and e.xp == 199000 then kept = true end end
    assert(kept, 'history keeps the XP earned before 60')
end)

test('login / reload on a level 60 character: no XP anywhere from the start', function()
    local HUD, S = ns.SessionHUD, ns.Session
    player.level, player.xp, player.max = 60, 0, 0
    levelEvents.scripts.OnEvent(levelEvents, 'PLAYER_ENTERING_WORLD')
    SlashCmdList.NGCFARM('hud')
    local f = HUD.frame
    f.startStop.scripts.OnClick(); clock = clock + 120; f.scripts.OnUpdate(f, 1)
    assert(not f.xp:IsShown(), 'full window')
    assert(not card(f):find('XP', 1, true))
    ns.SessionHUD:SetCollapsed(not ns.SessionHUD.Collapsed()); f.scripts.OnUpdate(f, 1)
    assert(not f.ttl:IsShown() and HUD.TTLValue(S.GetReport()) == nil and HUD.TTLValue(nil) == nil)
    NgcFarmDB.hud.collapsedLayout = 'vertical'; HUD:Layout(); f.scripts.OnUpdate(f, 1)
    assert(not f.ttl:IsShown() and f.vkills:IsShown())
    local h60 = f.height
    -- The same panel for a level 59 character: one TTL row taller (60: that room is closed up).
    player.level, player.max, player.xp = 59, 200000, 0
    f.scripts.OnUpdate(f, 1)
    assert(f.ttl:IsShown() and f.height > h60, 'below 60 the TTL row is back: ' .. f.height .. ' vs ' .. h60)
end)

test('nameplates mark the chosen or active farm\'s mobs with an X during a farm session only', function()
    local M = ns.MobMarkers
    local MARK = M.MARK
    local Rec = ns.Recorder
    local farm = Rec.Commit({name = 'Boars', kills = {}, npcs = {{id = 113, name = 'Stonetusk Boar', count = 3}, {id = 525, name = 'Mangy Wolf', count = 1}},
        items = {}, seconds = 600, killCount = 4})
    local boar = plate('nameplate1', 113, 'Stonetusk Boar', 10)
    local spider = plate('nameplate2', 30, 'Forest Spider', 10)
    M:AddUnit('nameplate1'); M:AddUnit('nameplate2')
    assert(marker(boar) == nil and marker(spider) == nil, 'no markers while no farm session runs')
    -- The farm shown on the Farms page (mapSpot + its mobs) marks its mobs during a session.
    NgcFarmDB.mapSpot = 'c' .. farm.id; M:SetRouteNPCs({113, 525})
    ns.Session.Start(true)
    assert(marker(boar):IsShown() and marker(boar).text:GetText() == MARK)
    assert(marker(spider) == nil, 'not a mob of the farm: nothing')
    ns.Session.Pause()
    assert(not marker(boar):IsShown(), 'paused: hidden')
    ns.Session.Start(false)
    assert(marker(boar):IsShown())
    -- The active farm decides while it runs: its own mobs.
    assert(ns.Session.ActivateFarm({key = 'c' .. farm.id, name = farm.name, npcs = {113}}))
    M:RefreshPlates()
    assert(marker(boar):IsShown() and M:IsMarked(113) and not M:IsMarked(525) and not M:IsMarked(30))
    assert(M:Describe():find('active farm Boars', 1, true) and M:Describe():find('Stonetusk Boar', 1, true), M:Describe())
    -- Passive tracking: no markers.
    ns.Session.Finish(); M:RefreshPlates()
    assert(ns.Session.IsPassive() and not marker(boar):IsShown())
    -- A generator farm (an NPC id as the chosen farm, 2.x) marks nothing.
    NgcFarmDB.mapSpot = 113; ns.Session.Start(true); M:RefreshPlates()
    assert(not M:IsMarked(113) and not marker(boar):IsShown())
    ns.Session.Finish()
end)

test('the X survives hidden GUIDs: a farm mob is known by its name; names seen once are learned', function()
    local M = ns.MobMarkers
    function issecretvalue(v) return v == 'secret' end
    local farm = ns.Recorder.Commit({name = 'Scorpids', kills = {}, npcs = {{id = 5422, name = 'Scorpid Hunter', count = 2}}, items = {}, seconds = 60})
    NgcFarmDB.mapSpot = 'c' .. farm.id; M:SetRouteNPCs({5422})
    local hunter = plate('nameplate4', 5422, 'Scorpid Hunter', 41)
    guids.nameplate4 = 'secret'
    ns.Session.Start(true)
    M:AddUnit('nameplate4')
    assert(marker(hunter):IsShown() and marker(hunter).text:GetText() == M.MARK, 'a farm mob keeps the X when its GUID is hidden')
    GameTooltipTextLeft1:SetText('Scorpid Hunter'); GameTooltip.unit = 'nameplate4'; GameTooltip.lines = nil
    M:UpdateTooltip(GameTooltip, {guid = 'secret'})
    assert(GameTooltipTextLeft1:GetText():find(M.MARK, 1, true))
    -- Readable GUID of another creature with the same name: not marked (the id decides).
    guids.nameplate4 = 'Creature-0-1-2-3-999999-0001'; M:RefreshPlates()
    assert(not marker(hunter):IsShown())
    -- A name seen with a readable GUID is learned (used when the client hides both later).
    local wolf = plate('nameplate5', 777001, 'Learned Wolf', 20)
    M:UnitNPCID('nameplate5')
    assert(M:LearnedName(777001) == 'Learned Wolf' and M:IDByName('Learned Wolf') == 777001)
    assert(ns.Recorder.NPCName(777001) == 'Learned Wolf' and ns.Recorder.NPCName(113) == 'Stonetusk Boar', 'names: learned, then the kept names')
    -- An unknown mob with hidden checks: no label and no error.
    local other = plate('nameplate301', 424242, 'Somebody Else', 50); guids.nameplate301 = 'secret'
    M:AddUnit('nameplate301')
    assert(marker(other) == nil)
    issecretvalue = nil
    ns.Session.Finish()
end)

test('history records merge into one with summed values', function()
    local H = ns.History
    NgcFarmDB.history, NgcFarmDB.historyNextID = {}, 1
    local a = H.Add({started = 300, seconds = 600, total = 1000, vendor = 400, auction = 600, xp = 50, spot = 'Snapjaw', zone = 'Alterac Mountains', mode = 'ultimate'})
    local b = H.Add({started = 100, seconds = 1200, total = 3000, vendor = 1000, auction = 2000, xp = 0, unknown = 2, spot = 'Snapjaw', zone = 'Alterac Mountains', mode = 'ultimate'})
    local c = H.Add({started = 900, seconds = 60, total = 5, zone = 'Durotar', mode = 'single'})
    local keep = H.Add({started = 1000, seconds = 60, total = 7})
    local before = H.Summary()
    assert(H.Merge({a.id}) == nil and H.Merge({999, 998}) == nil, 'needs two existing records')
    local m = H.Merge({a.id, b.id, c.id})
    assert(m and m.id == 5 and m.started == 100 and m.seconds == 1860 and m.total == 4005 and m.xp == 50)
    assert(m.vendor == 1400 and m.auction == 2600 and m.unknown == 2 and m.merged == 3)
    assert(m.spot == 'Snapjaw' and m.zone == 'Alterac Mountains + Durotar' and m.mode == 'mixed')
    local list = H.List()
    assert(#list == 2 and list[1].id == keep.id and list[2].id == m.id, 'merged record replaces the newest merged one')
    local after = H.Summary()
    assert(after.count == 2 and after.seconds == before.seconds and after.total == before.total and after.xp == before.xp)
    local again = H.Merge({m.id, keep.id})
    assert(again.merged == 4 and #H.List() == 1)
end)

test('sessions are saved to the history once, without empty samples', function()
    local S, H = ns.Session, ns.History
    function GetRealZoneText() return 'Elwynn Forest' end
    local chosen = ns.Recorder.Commit({name = 'Stonetusk Boar', kills = {}, npcs = {{id = 113, name = 'Stonetusk Boar', count = 0}}, items = {}, seconds = 0})
    NgcFarmDB.mapSpot = 'c' .. chosen.id
    S.Start(true); S.Finish()
    assert(#H.List() == 0, 'empty sample saved')
    S.Start(true)
    SlashCmdList.NGCFARM('add 8170 10')
    xp(400); clock = clock + 1800
    SlashCmdList.NGCFARM('stop')
    local list = H.List()
    assert(#list == 1)
    local e = list[1]
    assert(e.id == 1 and e.seconds == 1800 and e.total == 18772 and e.xp == 300)
    assert(e.zone == 'Elwynn Forest' and e.spot == 'Stonetusk Boar' and e.mode == 'session' and e.started == 1795284500)
    assert(e.itemValue == e.total - e.coins and e.lootValue == e.itemValue and e.skinValue == nil, 'one item value')

    S.Start(false)                      -- finished: new session, no duplicate of the old one
    assert(#H.List() == 1)
    SlashCmdList.NGCFARM('add 8170 1'); clock = clock + 120
    S.Reset()                           -- running session replaced by Reset: saved
    assert(#H.List() == 2 and H.List()[1].total > 0 and H.List()[1].seconds == 120)
    SlashCmdList.NGCFARM('add 8170 2'); clock = clock + 60
    S.Pause()
    coreFrame.scripts.OnEvent(coreFrame, 'PLAYER_LOGOUT')
    coreFrame.scripts.OnEvent(coreFrame, 'PLAYER_LOGOUT')
    assert(#H.List() == 3, 'logout saves the open session once')
    local sum = H.Summary()
    assert(sum.count == 3 and sum.seconds == 1980 and sum.xp == 300)
    assert(sum.total == list[1].total + H.List()[2].total + H.List()[1].total)
    assert(math.abs(sum.perHour - sum.total * 3600 / 1980) < 1e-6 and sum.best >= sum.perHour)
    assert(H.Remove(H.List()[2].id) and #H.List() == 2 and not H.Remove(999))
    -- Damaged saved data is cleaned on load and ids keep increasing.
    NgcFarmDB.history[#NgcFarmDB.history + 1] = {id = 'x'}
    NgcFarmDB.history[#NgcFarmDB.history + 1] = 'junk'
    NgcFarmDB.historyNextID = 1
    H.Validate()
    assert(#NgcFarmDB.history == 2 and NgcFarmDB.historyNextID == 4)
    H.MAX = 3
    for i = 1, 4 do H.Add({started = i, seconds = 60, total = i}) end
    assert(#NgcFarmDB.history == 3 and NgcFarmDB.history[3].total == 4, 'oldest records are dropped past the cap')
    H.MAX = 500
end)

test('recording: Rec button, kills once, spawn points, loot and a graded sample from what you recorded only', function()
    local Rec, S = ns.Recorder, ns.Session
    local px, py = -9000, 100
    function UnitPosition() return px, py, 0, 0 end
    function GetRealZoneText() return 'Elwynn Forest' end
    local loot = {}
    function GetNumLootItems() return #loot end
    function GetLootSourceInfo(slot) return unpack(loot[slot]) end
    -- 3.0: Rec is always there (recording is how farms are made).
    SlashCmdList.NGCFARM('hud')
    local f = ns.SessionHUD.frame
    assert(f.rec:IsShown() and f.rec:GetText():find('rec.tga', 1, true) and not S.IsRecording())
    S.Start(true); SlashCmdList.NGCFARM('add 2589 3')          -- loot before Rec is not part of the farm
    NgcFarmDB.mapSpot, NgcFarmDB.routeNPCs = 'c99', {113}; S.Current().spot = 'Stonetusk Boar'
    assert(ns.MobMarkers:IsMarked(113), 'the chosen farm marks its mobs')
    f.rec.scripts.OnClick()
    assert(S.IsRecording() and f.rec:GetText():find('stop.tga', 1, true))
    -- While recording no chosen farm applies: no markers, the session is a custom farm,
    -- the map shows the recording itself.
    assert(not ns.MobMarkers:IsMarked(113) and S.Current().spot == nil and S.Current().mode == 'custom')
    assert(ns.MapOverlay:CurrentRow().spot.id == 'rec')
    px = px + 20; Rec:Sample(); px = px + 5; Rec:Sample(); px = px + 30; Rec:Sample()
    assert(#Rec.Current().path == 3, 'path keeps points 15+ yd apart: ' .. #Rec.Current().path)
    -- Two corpses in one loot window (AoE), then Skinning the first: no third kill.
    loot = {{'Creature-0-1-2-3-113-AAAA', 1}, {'Creature-0-1-2-3-525-BBBB', 1}}
    Rec:OnLoot()
    loot = {{'Creature-0-1-2-3-113-AAAA', 1}}
    Rec:OnLoot()
    assert(#Rec.Current().kills == 2, 'same corpse counted twice')
    assert(Rec.Current().kills[1].x == px and Rec.Current().kills[2].name == 'Mangy Wolf')
    -- Hidden GUIDs: the dead target decides, with a 60 s / 8 yd timer against repeats.
    function issecretvalue(v) return v == 'secret' end
    loot = {{'secret', 1}}
    units.target = {name = 'Stonetusk Boar', level = 6, dead = true}; guids.target = 'secret'
    clock = 2000; Rec:OnLoot()
    clock = 2010; Rec:OnLoot()                     -- reopened (Skinning) 10 s later, same spot
    assert(#Rec.Current().kills == 3, 'hidden-GUID repeat within the timer must be skipped')
    px = px + 40; clock = 2020; Rec:OnLoot()       -- another boar 40 yd away
    clock = 2100; px = px - 40; Rec:OnLoot()       -- same spot but 100 s later: a respawn
    assert(#Rec.Current().kills == 5)
    issecretvalue = nil
    -- Every hostile nameplate while recording is a sighting (each GUID once); players and friendlies are not.
    plate('nameplate60', 525, 'Mangy Wolf', 7); plate('nameplate61', 113, 'Stonetusk Boar', 6)
    assert(Rec:Sight('nameplate60') and not Rec:Sight('nameplate60') and Rec:Sight('nameplate61'))
    units.nameplate62 = {name = 'Guard Thomas', level = 30, friendly = true}; guids.nameplate62 = 'Creature-0-1-2-3-261-0062'
    units.nameplate63 = {name = 'Somebody', level = 30, player = true}; guids.nameplate63 = 'Player-1-0063'
    assert(not Rec:Sight('nameplate62') and not Rec:Sight('nameplate63') and #Rec.Current().sightings == 2)
    -- Nameplate deaths: your tagged mobs count without looting, each GUID once (looting later adds nothing);
    -- mobs tagged by someone else (tap-denied) do not.
    plate('nameplate64', 113, 'Stonetusk Boar', 6); guids.nameplate64 = 'Creature-0-1-2-3-113-EEEE'
    function UnitIsDead(u) return units[u] and units[u].dead or false end
    function UnitIsTapDenied(u) return units[u] and units[u].denied or false end
    assert(not Rec:CheckDeath('nameplate64'))
    function UnitThreatSituation(_, u) return (u == 'nameplate64' or u == 'nameplate65') and 1 or nil end
    ns.Tracker.Engage('nameplate64'); ns.Tracker.Engage('nameplate65')     -- you fought them
    units.nameplate64.dead = true
    assert(Rec:CheckDeath('nameplate64') and not Rec:CheckDeath('nameplate64'))
    plate('nameplate65', 113, 'Stonetusk Boar', 6); guids.nameplate65 = 'Creature-0-1-2-3-113-FFFF'
    units.nameplate65.dead, units.nameplate65.denied = true, true
    assert(not Rec:CheckDeath('nameplate65'), 'tagged by someone else')
    loot = {{'Creature-0-1-2-3-113-EEEE', 1}}; Rec:OnLoot()
    assert(#Rec.Current().kills == 6 and Rec.Current().deathTracking)
    -- The recording's map row is rebuilt only when kills or sightings change, and at most every 2 s.
    local liveRow = Rec.LiveRow(); clock = clock + 5
    assert(Rec.LiveRow() == liveRow, 'nothing new: the same map row')
    clock = clock + 5; Rec.Current().kills[#Rec.Current().kills + 1] = {id = 0, name = 'x'}
    liveRow = Rec.LiveRow(); table.remove(Rec.Current().kills)      -- rebuilt now (kills changed)
    clock = clock + 5; liveRow = Rec.LiveRow()                       -- and back: rebuilt again
    plate('nameplate66', 525, 'Mangy Wolf', 7); guids.nameplate66 = 'Creature-0-1-2-3-525-6666'; px = px + 100
    assert(Rec:Sight('nameplate66')); px = px - 100
    clock = clock + 1
    assert(Rec.LiveRow() == liveRow, 'a new sighting waits for the 2 s step')
    clock = clock + 2
    local newer = Rec.LiveRow()
    assert(newer ~= liveRow and newer.sightingCount == 3 and #newer.custom.spawns == #liveRow.custom.spawns + 1, 'rebuilt')
    table.remove(Rec.Current().sightings); Rec.Current().sighted[guids.nameplate66] = nil
    -- Recorded time only while the session runs; paused: no path, no kills.
    Rec:Tick(600)
    S.Pause(); Rec:Tick(900); px = px + 100; Rec:Sample(); loot = {{'Creature-0-1-2-3-113-CCCC', 1}}; Rec:OnLoot()
    assert(#Rec.Current().kills == 6 and #Rec.Current().path == 3 and Rec.Current().seconds == 600)
    S.Start(false)
    SlashCmdList.NGCFARM('add 2318 6'); xp(400)
    f.rec.scripts.OnClick()                        -- Stop: the farming session ends; a summary asks to save
    assert(not S.IsRecording() and S.IsPassive(), 'Stop: passive tracking again')
    assert(ns.History.List()[1].mode == 'custom', 'History gets the recorded session')
    assert(ns.MobMarkers:IsMarked(113), 'markers are back after Stop')
    local d = ns.SessionHUD.summary
    assert(d and d:IsShown() and #Rec.List() == 0 and type(NgcFarmDB.recordDraft) == 'table', 'not stored until Save')
    assert(d.name:GetText() == 'Stonetusk Boar', 'name box starts with the first mob: ' .. tostring(d.name:GetText()))
    assert(d.grade:GetText():find('grade_poor.tga', 1, true) and d.grade:GetText():find('Poor sample', 1, true), d.grade:GetText())
    assert(d.gradeNote:GetText():find('Bronze needs 20 kills and 5 min', 1, true), d.gradeNote:GetText())
    assert(d.stats:GetText():find('Elwynn Forest', 1, true) and d.stats:GetText():find('6 kills', 1, true), d.stats:GetText())
    assert(d.mobRows[1]:IsShown() and d.mobRows[1].text:GetText():find('Stonetusk Boar', 1, true)
        and d.mobRows[1].text:GetText():find('my kills:|r |cffd9a06b5|r', 1, true) and d.mobRows[1].remove.key == 113, d.mobRows[1].text:GetText())
    assert(d.mobRows[2].text:GetText():find('Mangy Wolf', 1, true) and d.mobs:GetText() == '', 'one row per mob')
    assert(d.lootRows[1]:IsShown() and d.lootRows[1].count:GetText() == '×6' and d.loot:GetText() == '' and d.money:GetText():find('Total', 1, true))
    assert(d.save:GetText() == 'Save farm' and not d.cmpShown, 'a new farm: no saved / after-save columns')
    assert(d.height and d.height > 200, 'laid out')
    d.name:SetText('  Boars by the farm  ')
    d.save.scripts.OnClick()
    assert(not d:IsShown() and NgcFarmDB.recordDraft == nil)
    assert(ns.History.List()[1].spot == 'Boars by the farm', 'the recorded session in History takes the farm name')
    local farms = Rec.List()
    assert(#farms == 1)
    local farm = farms[1]
    assert(farm.zone == 'Elwynn Forest' and farm.map == 0 and #farm.kills == 6 and farm.walked == 55 and farm.seconds == 600)
    assert(farm.sightingCount == 2 and farm.seen[1].count == 1 and farm.path == nil and farm.kills[1].t == nil, 'compact save')
    assert(farm.items[2318] == 6 and farm.items[2589] == nil and farm.xp == 300, 'only what was gained while recording')
    assert(farm.npcs[1].name == 'Stonetusk Boar' and farm.npcs[1].count == 5 and farm.npcs[2].count == 1)
    assert(farm.name == 'Boars by the farm', 'edited name, trimmed: ' .. tostring(farm.name))
    assert(Rec.FarmName({kills = {{name = farm.name}}}, farms, 'x') == farm.name .. ' 2', 'a second recording of that mob')
    assert(Rec.FarmName({kills = {}, zone = 'Elwynn Forest'}, farms, '25.11 01:00') == 'Elwynn Forest 25.11 01:00', 'no kills: zone and time')
    -- Spawn points: kills and sightings of one mob at the same spot merge; the boar 40 yd away is its own.
    assert(#farm.spawns == 3, 'spawn points: ' .. #farm.spawns)
    for _, p in ipairs(farm.spawns) do if p.id == 113 and p.x == farm.kills[1].x then assert(p.kills == 4 and p.seen == 1) end end
    local row = Rec.Evaluate(farm, {fee = .05})
    assert(row.custom == farm and row.routeKills == 6 and row.lootPerHour > 0 and row.details[1].item.id == 2318 and row.details[1].count == 6)
    assert(math.abs(row.killsPerHour - 6 * 3600 / 600) < 1e-9 and #row.members == 2 and row.spawnCount == 3 and row.seenCount == 2)
    assert(row.modelPerHour == nil and row.recordedShare == nil, '3.0: no database loot model')
    assert(row.total == row.coins + row.lootValue and math.abs(row.perHour - row.total * 3600 / 600) < 1e-6, 'gold/h = (coins + loot) / recorded time')
    assert(row.grade.key == 'poor')
    local list, instance = ns.MapOverlay.Points(row)
    assert(#list == 3 and instance == 0, 'spawn points drawn')
    -- Grades by kills and time.
    assert(Rec.Grade(200, 3600).key == 'gold' and Rec.Grade(200, 1500).key == 'silver' and Rec.Grade(40, 3600).key == 'bronze')
    assert(Rec.Grade(19, 3600).key == 'poor' and Rec.Grade(80, 900).key == 'silver' and Rec.Grade(199, 3600).key == 'silver')
    assert(Rec.GradeIcon(Rec.Grade(0, 0)):find('grade_poor.tga', 1, true))
    -- A new session while recording saves the recording first; the session Stop also ends it.
    -- 2.16: a saved farm is here now, so Rec asks first; New session records a separate farm.
    local function recNew()
        f.rec.scripts.OnClick()
        local p = ns.SessionHUD.choice
        if p and p:IsShown() then p.new.scripts.OnClick() end
    end
    recNew(); loot = {{'Creature-0-1-2-3-113-DDDD', 1}}; Rec:OnLoot(); Rec:Tick(120)
    S.Start(true)
    assert(not S.IsRecording() and #Rec.List() == 2)
    recNew(); assert(S.IsRecording())
    loot = {{'Creature-0-1-2-3-113-GGGG', 1}}; Rec:OnLoot(); Rec:Tick(60)
    f.stop.scripts.OnClick()                       -- session Stop while recording: the summary asks too
    assert(not S.IsRecording() and S.IsPassive() and #Rec.List() == 2 and ns.SessionHUD.summary:IsShown())
    ns.SessionHUD.summary.discard.scripts.OnClick()
    assert(ns.SessionHUD.summary:IsShown() and type(NgcFarmDB.recordDraft) == 'table', 'the first Discard click only asks')
    assert(ns.SessionHUD.summary.discard:GetText():find('again', 1, true))
    ns.SessionHUD.summary.discard.scripts.OnClick()
    assert(#Rec.List() == 2 and NgcFarmDB.recordDraft == nil and messages[#messages]:find('discarded', 1, true), 'Discard stores nothing')
    assert(Rec.Remove(Rec.List()[1].id) and Rec.Remove(Rec.List()[1].id) and #Rec.List() == 0)
    NgcFarmDB.recording = false; ns.SessionHUD:Refresh()
    assert(f.rec:IsShown(), 'the old switch does nothing any more')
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
