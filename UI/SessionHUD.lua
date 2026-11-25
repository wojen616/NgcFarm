local _, ns = ...
local HUD = {}
ns.SessionHUD = HUD

local function settings()
    NgcFarmDB = type(NgcFarmDB) == 'table' and NgcFarmDB or {}
    NgcFarmDB.hud = type(NgcFarmDB.hud) == 'table' and NgcFarmDB.hud or {}
    return NgcFarmDB.hud
end

local function money(value) return ns.Money(value or 0) end
-- Inline icons (the game font has no ● / ■ glyphs).
local REC_ICON = '|TInterface\\AddOns\\NgcFarm\\Media\\rec.tga:0|t'
local STOP_ICON = '|TInterface\\AddOns\\NgcFarm\\Media\\stop.tga:0|t'

local function elapsed(seconds)
    seconds = math.floor(seconds or 0)
    if seconds >= 3600 then return string.format('%d:%02d:%02d', math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60) end
    return string.format('%d:%02d', math.floor(seconds / 60), seconds % 60)
end

local function thousands(value)
    local text = tostring(math.floor((value or 0) + 0.5))
    local sign, digits = text:match('^(-?)(%d+)$')
    if not digits then return text end
    return sign .. digits:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
end
HUD.Thousands = thousands

HUD.MIN_SCALE, HUD.MAX_SCALE = .6, 2

local function savePosition(f)
    local point, _, relativePoint, x, y = f:GetPoint()
    local saved = settings()
    saved.point, saved.relativePoint, saved.x, saved.y = point, relativePoint, x, y
end

-- Scale the whole window and its contents, keeping the top-left corner in place.
function HUD:SetScale(scale, save)
    local f = self.frame
    if not f or type(scale) ~= 'number' or scale ~= scale then return end
    scale = math.max(HUD.MIN_SCALE, math.min(HUD.MAX_SCALE, scale))
    local old = f:GetScale() or 1
    local left, top = f:GetLeft(), f:GetTop()
    f:SetScale(scale)
    if left and top then
        f:ClearAllPoints()
        f:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', left * old / scale, top * old / scale)
    end
    if save then settings().scale = scale; savePosition(f) end
end

local function cursor()
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    return x / s, y / s
end

local function label(parent, text, y, size)
    local f = parent:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
    f:SetPoint('TOPLEFT', 10, y); f:SetWidth(230); f:SetJustifyH('LEFT')
    f:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', size)
    f:SetText(text)
    return f
end

function HUD:Refresh()
    local f = self.frame
    if not f or not f:IsShown() then return end
    local r = ns.Session.GetReport()
    f.report = r
    -- Texts are set only when they change; the layout is redone only then (this runs every second).
    local dirty = false
    local function set(line, text)
        if line.shownText ~= text then line:SetText(text); line.shownText = text; dirty = true; return true end
    end
    local warning = r.unknown > 0 or r.stale > 0
    -- Title: the live grade of the recording sample (poor -> bronze -> silver -> gold).
    local recNow = ns.Recorder and ns.Recorder.IsRecording() and ns.Recorder.Current()
    local grade = recNow and ns.Recorder.Grade(#(recNow.kills or {}), recNow.seconds)
    set(f.brand, 'NgcFarm' .. (grade and ('  ' .. ns.Recorder.GradeIcon(grade, 15)) or ''))
    f.brand.grade = grade
    set(f.value, money(r.perHour) .. (warning and ' *' or ''))
    local current = ns.Session.Current()
    local autoPaused = r.paused and current and current.autoPaused
    set(f.state, (r.running and 'Running' or autoPaused and 'Auto-paused' or r.paused and 'Paused' or r.active and 'Stopped' or 'Ready') .. '  |  ' .. elapsed(r.elapsed)
        .. ((r.kills or 0) > 0 and ('  |  ' .. r.kills .. ' kills') or '')
        .. (ns.Recorder and ns.Recorder.IsRecording() and ('  ' .. REC_ICON .. ' |cffff5c5cREC ' .. elapsed(ns.Recorder.Current().seconds) .. '|r') or ''))
    set(f.total, 'Total: ' .. money(r.total) .. (not HUD.TotalOnly() and (r.coins or 0) > 0 and ('  (coins ' .. money(r.coins) .. ')') or ''))
    local splitChanged = set(f.split, 'Loot ' .. money(r.lootValue) .. (r.showSkins and ('  •  Skins ' .. money(r.skinValue)) or '')
        .. (r.showCloth and ('  •  Cloth ' .. money(r.clothValue)) or ''))
    if splitChanged then self:FitSplit() end
    if r.leveling then
        local eta = r.secondsToLevel and r.secondsToLevel < 360000 and ('  |  level in ' .. elapsed(r.secondsToLevel)) or ''
        set(f.xp, 'XP/h: ' .. thousands(r.xpPerHour) .. eta)
    else
        set(f.xp, r.xp > 0 and ('XP/h: ' .. thousands(r.xpPerHour)) or 'XP/h: — (max level or XP disabled)')
    end
    set(f.note, warning and 'Items are estimates. * Hover for missing/stale prices.' or 'Coins are real gold; items are AH/vendor estimates.')
    local Rec = ns.Recorder
    local recButton = Rec and Rec.Enabled() and true or false
    local recording = Rec and Rec.IsRecording()
    -- Bags, crowding and auto-pause (Watch.lua) while a session is on.
    local W = ns.Watch
    local watch, barWarn = {}, ''
    if W and (r.running or r.paused) then
        local b, c = W.Bags(), W.Crowd()
        if b then
            watch[#watch + 1] = (b.warn and '|cffff8a7a' or '|cff9a9aa0') .. 'Bags: ' .. b.free .. ' free'
                .. (b.minutes and string.format(' (full in ~%d min)', math.floor(b.minutes + .5)) or '') .. '|r'
            if b.warn then barWarn = barWarn .. '  |cffff8a7a• bags ' .. (b.minutes and (math.floor(b.minutes + .5) .. ' min') or b.free .. ' free') .. '|r' end
        end
        if c.players > 0 or c.tapped > 0 then
            watch[#watch + 1] = (c.crowded and '|cffffc470' or '|cff9a9aa0') .. c.players .. ' player' .. (c.players == 1 and '' or 's') .. ' nearby'
                .. (c.tapped > 0 and (', ' .. c.tapped .. ' mobs tapped by others') or '') .. '|r'
        end
        if c.crowded then
            local alt = W.Alternative()
            watch[#watch + 1] = '|cffffc470Crowded' .. (alt and (' - try ' .. alt.name) or ' - consider another farm') .. '|r'
            barWarn = barWarn .. '  |cffffc470• crowded|r'
        end
        if autoPaused then watch[#watch + 1] = '|cff9a9aa0Auto-paused: fight or loot to go on.|r' end
    end
    f.watchRows = watch
    set(f.watch, table.concat(watch, '\n'))
    set(f.bar, (recording and not recButton and (REC_ICON .. ' ') or '') .. '|cffd9a06bTotal|r  ' .. money(r.total) .. (warning and ' *' or '')
        .. '  |cff6f6f74•|r  ' .. (r.kills or 0) .. ' kills' .. barWarn)
    f.startStop:SetText(r.running and 'Pause' or r.paused and 'Resume' or 'Start')
    if f.rec then
        if recButton then
            f.rec:Show()
            -- The bar has room only for the pictogram.
            if HUD.Collapsed() then
                f.rec:SetText(recording and STOP_ICON or REC_ICON); f.rec:SetSize(22, 18)
            else
                f.rec:SetText(recording and (STOP_ICON .. ' Stop') or (REC_ICON .. ' Rec')); f.rec:SetSize(50, 18)
            end
        else f.rec:Hide() end
    end
    f.stop:SetEnabled((r.running or r.paused) and true or false)
    if dirty or not f.laidOut then self:Layout(); f.laidOut = true end
    if f.barHit and f.barHit.hovered then self:ShowDetails(f.barHit, r) end   -- keep the hover card live
end

-- Hover card of the collapsed bar: the whole session at a glance.
function HUD:ShowDetails(owner, r)
    r = r or ns.Session.GetReport()
    local tip = GameTooltip
    tip:SetOwner(owner, 'ANCHOR_BOTTOMLEFT')
    tip:SetText('NgcFarm session')
    local function row(left, right, red, green, blue)
        if type(tip.AddDoubleLine) == 'function' then tip:AddDoubleLine(left, right, .7, .7, .72, red or 1, green or 1, blue or 1)
        else tip:AddLine(left .. ': ' .. right) end
    end
    if ns.Recorder and ns.Recorder.IsRecording() then
        row('Farm', 'Custom (recording)', 1, .36, .36)              -- no chosen farm while recording
    else
        local ok, _, spot = pcall(function() return ns.MobMarkers:NearbyRoute() end)
        if ok and type(spot) == 'table' and spot.name then row('Farm', spot.name .. (spot.zone and (' (' .. spot.zone .. ')') or ''), .85, .63, .42) end
    end
    row('Status', (r.running and 'Running' or r.paused and 'Paused' or r.active and 'Stopped' or 'Ready') .. '  ' .. elapsed(r.elapsed))
    row('Gold/h', money(r.perHour) .. ((r.unknown > 0 or r.stale > 0) and ' *' or ''), 1, .86, .53)
    row('Total', money(r.total), 1, .86, .53)
    row('Coins', money(r.coins))
    row('Loot', money(r.lootValue))
    if r.showSkins then row('Skins', money(r.skinValue)) end
    if r.showCloth then row('Cloth', money(r.clothValue)) end
    row('Kills', string.format('%d  (%.0f/h)', r.kills or 0, r.killsPerHour or 0), .8, .9, .8)
    if r.showSkins then row('Skinned', tostring(r.skins or 0), .8, .9, .8) end
    if r.xp and r.xp > 0 then
        local eta = r.leveling and r.secondsToLevel and r.secondsToLevel < 360000 and ('  (level in ' .. elapsed(r.secondsToLevel) .. ')') or ''
        row('XP/h', thousands(r.xpPerHour) .. eta, .62, .82, 1)
    end
    if r.unknown > 0 or r.stale > 0 then row('* Prices', r.unknown .. ' unpriced, ' .. r.stale .. ' stale', 1, .8, .5) end
    local W = ns.Watch
    if W and (r.running or r.paused) then
        local b, c = W.Bags(), W.Crowd()
        if b then row('Bags', b.free .. ' free' .. (b.minutes and string.format(', full in ~%d min', math.floor(b.minutes + .5)) or ''),
            b.warn and 1 or .8, b.warn and .54 or .8, b.warn and .48 or .8) end
        if c.players > 0 or c.tapped > 0 then row('Nearby', c.players .. ' players, ' .. c.tapped .. ' tapped by others',
            c.crowded and 1 or .8, c.crowded and .77 or .8, c.crowded and .44 or .8) end
        if c.crowded then local alt = W.Alternative(); if alt then row('Try', alt.name .. (alt.zone and (' (' .. alt.zone .. ')') or ''), 1, .77, .44) end end
    end
    if ns.Recorder and ns.Recorder.IsRecording() then
        local rec = ns.Recorder.Current()
        row('Recording', elapsed(rec.seconds), 1, .36, .36)
        local g, nextGrade = ns.Recorder.Grade(#(rec.kills or {}), rec.seconds), nil
        for i, x in ipairs(ns.Recorder.GRADES) do if x == g and i > 1 then nextGrade = ns.Recorder.GRADES[i - 1] end end
        row('Sample', ns.Recorder.GradeIcon(g, 14) .. ' ' .. g.name .. (nextGrade and string.format('  (%s: %d kills, %d min)', nextGrade.name, nextGrade.kills, nextGrade.minutes) or ''))
    end
    tip:Show()
end

local WHITE = 'Interface\\Buttons\\WHITE8X8'
local function try(obj, method, ...)
    local fn = obj and obj[method]
    if type(fn) == 'function' then return fn(obj, ...) end
end
local function skin(f, bg, edge)
    try(f, 'SetBackdrop', {bgFile = WHITE, edgeFile = WHITE, edgeSize = 1})
    try(f, 'SetBackdropColor', bg[1], bg[2], bg[3], bg[4] or 1)
    try(f, 'SetBackdropBorderColor', edge[1], edge[2], edge[3], edge[4] or 1)
end
-- Flat button in the NgcFarm (EllesmereUI-like) style.
local function flatButton(parent, text, width, accent)
    local b = CreateFrame('Button', nil, parent, 'BackdropTemplate')
    b:SetSize(width, 22)
    skin(b, accent and {.16, .11, .08, 1} or {.13, .13, .14, 1}, accent and {.85, .63, .42, 1} or {.27, .27, .29, 1})
    if type(b.CreateFontString) == 'function' and type(b.SetFontString) == 'function' then
        local fs = b:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
        fs:SetPoint('CENTER'); b:SetFontString(fs)
    end
    -- Normal font too: otherwise a button that starts disabled stays grey once enabled.
    try(b, 'SetNormalFontObject', 'GameFontHighlightSmall'); try(b, 'SetHighlightFontObject', 'GameFontHighlightSmall')
    try(b, 'SetDisabledFontObject', 'GameFontDisableSmall')
    try(b, 'SetHighlightTexture', WHITE)
    local hl = try(b, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .07) end
    if text then b:SetText(text) end
    return b
end

HUD.MIN_FONT, HUD.MAX_FONT, HUD.MIN_OPACITY = 8, 20, .2
-- Font size (base, default 11) and background opacity (default 95%) from Options.
function HUD.FontSize()
    local v = tonumber(settings().font)
    return v and math.max(HUD.MIN_FONT, math.min(HUD.MAX_FONT, math.floor(v + .5))) or 11
end
function HUD.Opacity()
    local v = tonumber(settings().opacity)
    return v and math.max(HUD.MIN_OPACITY, math.min(1, v)) or .95
end

-- Stack the lines from the font size and size the window to fit.
function HUD:ApplyStyle()
    local f = self.frame
    if not f then return end
    local base, alpha = HUD.FontSize(), HUD.Opacity()
    skin(f, {.055, .055, .06, alpha}, {.22, .22, .24, math.min(1, alpha + .1)})
    local font = STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF'
    f.sizes = {brand = base + 1, title = math.max(8, base - 2), value = math.floor(base * 1.8 + .5), state = base,
        total = base, split = math.max(8, base - 1), xp = base, note = math.max(8, base - 2), bar = base + 1, watch = math.max(8, base - 1)}
    for key, size in pairs(f.sizes) do try(f[key], 'SetFont', font, size) end
    try(f.split, 'SetWordWrap', false)
    self:FitSplit()
    self:Layout()
end

-- The Loot / Skins / Cloth line shrinks its font (down to 7) to stay on one line.
HUD.LINE_WIDTH, HUD.MIN_SPLIT = 230, 7
function HUD:FitSplit()
    local f = self.frame
    if not f or not f.sizes then return end
    local font = STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF'
    local size = f.sizes.splitBase or f.sizes.split
    f.sizes.splitBase = size
    try(f.split, 'SetFont', font, size)
    local width = try(f.split, 'GetUnboundedStringWidth') or try(f.split, 'GetStringWidth')
    while type(width) == 'number' and width > HUD.LINE_WIDTH and size > HUD.MIN_SPLIT do
        size = math.max(HUD.MIN_SPLIT, size - .5)
        try(f.split, 'SetFont', font, size)
        width = try(f.split, 'GetUnboundedStringWidth') or try(f.split, 'GetStringWidth')
    end
    f.sizes.split = size
end

-- Stack the lines by their real height (a long line wraps instead of overlapping
-- the next one) and size the window to fit. Runs after every text update.
local FULL_ONLY = {'watch', 'rule', 'title', 'value', 'state', 'total', 'split', 'xp', 'note', 'startStop', 'stop', 'reset', 'grip'}
function HUD:Layout()
    local f = self.frame
    if not f or not f.sizes then return end
    local collapsed = HUD.Collapsed()
    for _, key in ipairs(FULL_ONLY) do
        if f[key] then if collapsed then f[key]:Hide() else f[key]:Show() end end
    end
    if f.bar then
        if collapsed then f.bar:Show(); f.barHit:Show() else f.bar:Hide(); f.barHit:Hide() end
    end
    if f.collapse and f.collapse.icon then
        try(f.collapse.icon, 'SetTexture', 'Interface\\AddOns\\NgcFarm\\Media\\' .. (collapsed and 'expand' or 'collapse') .. '.tga')
    end
    if collapsed and f.bar then
        -- Two lines: the title (with the live sample grade) beside the buttons, then total gold and kills.
        try(f.brand, 'ClearAllPoints'); f.brand:SetPoint('TOPLEFT', 10, -9)
        local top = 9 + math.max(f.sizes.brand, 14) + 7
        try(f.bar, 'ClearAllPoints'); f.bar:SetPoint('TOPLEFT', 10, -top)
        local h = math.floor(top + f.sizes.bar + 10 + .5)
        local w = try(f.bar, 'GetStringWidth')
        f.barHit:SetSize(math.max(40, math.min(HUD.BAR_WIDTH - 16, type(w) == 'number' and w or HUD.BAR_WIDTH)), f.sizes.bar + 8)
        f:SetSize(HUD.BAR_WIDTH, h)
        if f.accent then f.accent:SetSize(HUD.BAR_WIDTH - 2, 2) end
        return
    end
    if f.accent then f.accent:SetSize(248, 2) end
    local y = 8
    local function put(key, gap)
        local line, size = f[key], f.sizes[key]
        try(line, 'ClearAllPoints'); line:SetPoint('TOPLEFT', 10, -y)
        local h = try(line, 'GetStringHeight')
        if type(h) ~= 'number' or h < size then h = size end
        y = y + h + (gap or 4)
    end
    put('brand', 6)
    if f.rule then try(f.rule, 'ClearAllPoints'); f.rule:SetPoint('TOPLEFT', 0, -y); y = y + 7 end
    put('title', 3); put('value', 7); put('state'); put('total')
    if HUD.TotalOnly() then f.split:Hide() else f.split:Show(); put('split') end
    if HUD.ShowXP() then f.xp:Show(); put('xp') else f.xp:Hide() end
    if f.watch and (f.watch.shownText or '') ~= '' then f.watch:Show(); put('watch') elseif f.watch then f.watch:Hide() end
    put('note', 0)
    f:SetSize(250, math.floor(y + 46 + .5))
end

-- Collapsed: the window shrinks to one bar with the total; hover it for the details.
HUD.BAR_WIDTH = 250         -- collapsed: title + buttons, then total and kills
function HUD.Collapsed() return settings().collapsed == true end
function HUD:SetCollapsed(on)
    settings().collapsed = on and true or false
    GameTooltip:Hide()
    self:Layout(); self:Refresh()
end

-- Total only (Options -> Session window): no Loot / Skins / Cloth breakdown.
function HUD.TotalOnly() return settings().totalOnly == true end
function HUD:SetTotalOnly(on)
    settings().totalOnly = on and true or false
    self:ApplyStyle(); self:Refresh()
end

-- XP/h line (Options -> Session window), shown by default.
function HUD.ShowXP() return settings().showXP ~= false end
function HUD:SetShowXP(on)
    settings().showXP = on and true or false
    self:ApplyStyle(); self:Refresh()
end

function HUD:SetFontSize(size)
    size = tonumber(size)
    if not size or size ~= size then return false end
    settings().font = math.max(HUD.MIN_FONT, math.min(HUD.MAX_FONT, math.floor(size + .5)))
    self:ApplyStyle(); self:Refresh()
    return true
end

function HUD:SetOpacity(value)
    value = tonumber(value)
    if not value or value ~= value then return false end
    settings().opacity = math.max(HUD.MIN_OPACITY, math.min(1, value))
    self:ApplyStyle()
    return true
end

function HUD:Create()
    if self.frame then return self.frame end
    local f = CreateFrame('Frame', 'NgcFarmSessionHUD', UIParent, 'BackdropTemplate')
    -- Above the main window (DIALOG strata, 1290 px wide and centred): with MEDIUM
    -- strata the session window opened behind it and looked missing.
    f:SetSize(250, 190); f:SetFrameStrata('DIALOG'); try(f, 'SetToplevel', true); f:SetClampedToScreen(true)
    skin(f, {.055, .055, .06, .95}, {.22, .22, .24, 1})
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag('LeftButton')
    if type(f.CreateTexture) == 'function' then
        local bar = f:CreateTexture(nil, 'ARTWORK'); bar:SetPoint('TOPLEFT', 1, -1); bar:SetSize(248, 2)
        bar:SetColorTexture(.85, .63, .42, 1)
        f.accent = bar
    end
    local db = settings()
    if type(db.scale) == 'number' and db.scale == db.scale then
        f:SetScale(math.max(HUD.MIN_SCALE, math.min(HUD.MAX_SCALE, db.scale)))
    end
    local anchors = {TOPLEFT=true, TOP=true, TOPRIGHT=true, LEFT=true, CENTER=true, RIGHT=true, BOTTOMLEFT=true, BOTTOM=true, BOTTOMRIGHT=true}
    local function coordinate(n) return type(n) == 'number' and n == n and math.abs(n) <= 10000 end
    if anchors[db.point] and anchors[db.relativePoint] and coordinate(db.x) and coordinate(db.y) then
        f:SetPoint(db.point, UIParent, db.relativePoint, db.x, db.y)
    else f:SetPoint('RIGHT', UIParent, 'RIGHT', -60, 120) end
    f:Hide()
    self.frame = f
    f.brand = label(f, 'NgcFarm', -8, 12); f.brand:SetTextColor(.85, .63, .42)
    f.rule = type(f.CreateTexture) == 'function' and f:CreateTexture(nil, 'ARTWORK') or nil
    if f.rule then f.rule:SetColorTexture(.2, .2, .22, 1); f.rule:SetSize(250, 1) end
    f.title = label(f, 'GOLD / H (COINS + ITEMS)', -10, 11)
    f.title:SetTextColor(.58, .58, .6)
    f.value = label(f, '', -27, 20); f.value:SetTextColor(.96, .96, .96)
    f.state = label(f, '', -52, 11)
    f.total = label(f, '', -67, 11)
    f.split = label(f, '', -82, 10); f.split:SetTextColor(.75, .75, .77)
    f.xp = label(f, '', -97, 11); f.xp:SetTextColor(.62, .82, 1)
    f.watch = label(f, '', -105, 10); f.watch:SetTextColor(.75, .75, .77)
    f.note = label(f, '', -113, 9); f.note:SetTextColor(.58, .58, .6)
    f.startStop = flatButton(f, 'Start', 74, true)
    f.startStop:SetPoint('BOTTOMLEFT', 10, 9)
    f.startStop:SetScript('OnClick', function()
        local r = ns.Session.GetReport()
        if r.running then ns.Session.Pause() else ns.Session.Start(not r.paused) end
        HUD:Refresh()
    end)
    f.stop = flatButton(f, 'Stop', 74)
    f.stop:SetPoint('BOTTOMLEFT', 88, 9)
    f.stop:SetScript('OnClick', function()
        -- Stopping the session while recording ends the recording too: ask to save it.
        if ns.Recorder and ns.Recorder.IsRecording() then ns.Recorder:Stop(false, true)
        elseif ns.Session.IsRunning() or ns.Session.IsPaused() then SlashCmdList.NGCFARM('stop') end
        HUD:Refresh()
    end)
    f.reset = flatButton(f, 'Reset', 74)
    f.reset:SetPoint('BOTTOMLEFT', 166, 9)
    f.reset:SetScript('OnClick', function() ns.Session.Reset(); HUD:Refresh() end)
    f.close = flatButton(f, 'X', 20)
    f.close:SetPoint('TOPRIGHT', -6, -6); f.close:SetSize(20, 18)
    f.close:SetScript('OnClick', function() HUD:SetVisible(false) end)
    -- Experimental recording: Rec / Stop (shown when Options -> Experimental is on).
    f.rec = flatButton(f, REC_ICON .. ' Rec', 50)
    f.rec:SetPoint('TOPRIGHT', -78, -6); f.rec:SetSize(50, 18)
    f.rec:SetScript('OnClick', function()
        local Rec = ns.Recorder
        if not Rec then return end
        if Rec.IsRecording() then Rec:Stop(false, true) else Rec:Start() end   -- Stop asks to save
        HUD:Refresh()
    end)
    f.rec:SetScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Record a custom farm')
        GameTooltip:AddLine('Records the mobs you kill (spawn points), your loot, coins and time. Stop saves it to Extended Farm -> Custom, graded gold / silver / bronze / poor by kills and time.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.rec:SetScript('OnLeave', function() GameTooltip:Hide() end)
    -- Opens the main window (small window pictogram instead of text).
    f.main = flatButton(f, nil, 20)
    f.main:SetPoint('TOPRIGHT', -30, -6); f.main:SetSize(20, 18)
    if type(f.main.CreateTexture) == 'function' then
        local pic = f.main:CreateTexture(nil, 'ARTWORK'); pic:SetSize(12, 12); pic:SetPoint('CENTER')
        try(pic, 'SetTexture', 'Interface\\AddOns\\NgcFarm\\Media\\menu.tga'); try(pic, 'SetVertexColor', .9, .9, .9, 1)
        f.main.icon = pic
    end
    f.main:SetScript('OnClick', function() if ns.UI then ns.UI:Toggle() end end)
    f.main:SetScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('NgcFarm'); GameTooltip:AddLine('Open the main window', 1, 1, 1); GameTooltip:Show()
    end)
    f.main:SetScript('OnLeave', function() GameTooltip:Hide() end)
    local ok, err = pcall(self.ApplyStyle, self)
    if not ok and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r session window style error: ' .. tostring(err)) end
    f:SetScript('OnDragStart', function(self) self:StartMoving() end)
    f:SetScript('OnDragStop', function(self)
        self:StopMovingOrSizing()
        savePosition(self)
    end)
    -- Bottom-right grip: drag to scale the window and its contents, right-click resets.
    local grip = CreateFrame('Button', nil, f)
    grip:SetSize(16, 16); grip:SetPoint('BOTTOMRIGHT', -3, 3); grip:SetFrameLevel(f:GetFrameLevel() + 5)
    grip:SetNormalTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up')
    grip:SetPushedTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down')
    grip:SetHighlightTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight')
    grip:RegisterForClicks('RightButtonUp')
    grip:SetScript('OnMouseDown', function(self, button)
        if button ~= 'LeftButton' then return end
        local x, y = cursor()
        self.start = {x = x, y = y, scale = f:GetScale() or 1, width = f:GetWidth() * (f:GetScale() or 1)}
        self:SetScript('OnUpdate', function(g)
            local cx, cy = cursor()
            -- The stronger of the two movements decides (right/down grows, left/up shrinks).
            local dx, dy = cx - g.start.x, (g.start.y - cy) * f:GetWidth() / f:GetHeight()
            local grow = math.abs(dx) >= math.abs(dy) and dx or dy
            HUD:SetScale(g.start.scale * (g.start.width + grow) / g.start.width)
        end)
    end)
    grip:SetScript('OnMouseUp', function(self, button)
        if button ~= 'LeftButton' or not self.start then return end
        self:SetScript('OnUpdate', nil); self.start = nil
        HUD:SetScale(f:GetScale() or 1, true)
    end)
    grip:SetScript('OnClick', function() HUD:SetScale(1, true) end)
    grip:SetScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Resize')
        GameTooltip:AddLine('Drag to scale this window. Right-click: back to 100%.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    grip:SetScript('OnLeave', function() GameTooltip:Hide() end)
    f.grip = grip
    f:SetScript('OnEnter', function(self)
        local r = ns.Session.GetReport()
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('NgcFarm session')
        GameTooltip:AddLine('Total = coins looted (real gold) + your items at current vendor/AH prices.', 1, 1, 1, true)
        GameTooltip:AddLine('Coins: ' .. money(r.coins) .. ' | Loot: ' .. money(r.lootValue)
            .. (r.showSkins and (' | Skins: ' .. money(r.skinValue)) or '') .. (r.showCloth and (' | Cloth: ' .. money(r.clothValue)) or ''), 1, .86, .53, true)
        GameTooltip:AddLine(string.format('Kills: %d (%.0f/h) | Skinned: %d | Busy (fight, loot, Skinning): %s', r.kills or 0, r.killsPerHour or 0, r.skins or 0, elapsed(r.busy)), .8, .9, .8, true)
        GameTooltip:AddLine('Unpriced items: ' .. r.unknown .. ' | Items with stale AH prices: ' .. r.stale, 1, .8, .5, true)
        GameTooltip:AddLine('XP gained this session: ' .. thousands(r.xp) .. '. Level-up time assumes the current XP/h. Farm mobs get a small X beside their nameplate name while the session runs.', .62, .82, 1, true)
        GameTooltip:AddLine('Pause/Resume keeps the session. Stop ends it and prints a report; Start then begins a new one. Reset clears it and starts tracking again.', 1, 1, 1, true)
        GameTooltip:AddLine('Drag to move. Hiding this window does not stop tracking.', .7, .8, .7, true)
        GameTooltip:Show()
    end)
    f:SetScript('OnLeave', function() GameTooltip:Hide() end)
    -- Collapse / expand (chevron pictogram) and the collapsed bar with its hover card.
    f.collapse = flatButton(f, nil, 20)
    f.collapse:SetPoint('TOPRIGHT', -54, -6); f.collapse:SetSize(20, 18)
    if type(f.collapse.CreateTexture) == 'function' then
        local pic = f.collapse:CreateTexture(nil, 'ARTWORK'); pic:SetSize(12, 12); pic:SetPoint('CENTER')
        try(pic, 'SetTexture', 'Interface\\AddOns\\NgcFarm\\Media\\collapse.tga'); try(pic, 'SetVertexColor', .9, .9, .9, 1)
        f.collapse.icon = pic
    end
    f.collapse:SetScript('OnClick', function() HUD:SetCollapsed(not HUD.Collapsed()) end)
    f.collapse:SetScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
        GameTooltip:SetText(HUD.Collapsed() and 'Expand' or 'Collapse')
        GameTooltip:AddLine(HUD.Collapsed() and 'Show the full session window.' or 'Shrink to a bar with the total and kills; hover it for details.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.collapse:SetScript('OnLeave', function() GameTooltip:Hide() end)
    f.bar = label(f, '', -8, 12); f.bar:SetWidth(HUD.BAR_WIDTH - 20); try(f.bar, 'SetWordWrap', false)
    f.bar:SetTextColor(.96, .96, .96); f.bar:Hide()
    -- Mouse area over the total: hover card; dragging it still moves the window.
    f.barHit = CreateFrame('Frame', nil, f)
    f.barHit:SetPoint('LEFT', f.bar, 'LEFT', -4, 0); f.barHit:SetSize(HUD.BAR_WIDTH - 16, 20)
    f.barHit:EnableMouse(true); f.barHit:RegisterForDrag('LeftButton')
    f.barHit:SetScript('OnEnter', function(self) self.hovered = true; HUD:ShowDetails(self) end)
    f.barHit:SetScript('OnLeave', function(self) self.hovered = false; GameTooltip:Hide() end)
    f.barHit:SetScript('OnDragStart', function() f:StartMoving() end)
    f.barHit:SetScript('OnDragStop', function() f:StopMovingOrSizing(); savePosition(f) end)
    f.barHit:Hide()
    try(f.bar, 'SetFont', STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', f.sizes and f.sizes.bar or 12)
    self:Layout()
    -- Visibility is saved only by your own actions (HUD:SetVisible): the game hides
    -- every frame while logging out or reloading, and that must not count.
    f:SetScript('OnShow', function(self)
        self.elapsedUpdate = 0
        HUD:Refresh()
        self:SetScript('OnUpdate', function(frame, dt)
            frame.elapsedUpdate = frame.elapsedUpdate + dt
            if frame.elapsedUpdate >= 1 then frame.elapsedUpdate = 0; HUD:Refresh() end
        end)
    end)
    f:SetScript('OnHide', function(self)
        self:SetScript('OnUpdate', nil)
        GameTooltip:Hide()
    end)
    return f
end

-- ---------------------------------------------------------------- recording summary
-- After your own Stop: what was recorded (mobs, kills, gold, loot, the addon's grade
-- and estimate) with an editable farm name, and Save / Discard. Until you choose, the
-- draft is kept in NgcFarmDB.recordDraft (it survives a /reload).
local GOLD = {.85, .63, .42}
HUD.SUMMARY_WIDTH, HUD.SUMMARY_LIST = 380, 8

local function listText(lines, more)
    if #lines == 0 then return '|cff8f8f94—|r' end
    return table.concat(lines, '\n') .. (more > 0 and ('\n|cff8f8f94+' .. more .. ' more|r') or '')
end

-- Texts of the summary window for a built (not yet stored) farm.
function HUD.SummaryTexts(farm)
    local R = ns.Recorder
    local probe = {}
    for k, v in pairs(farm) do probe[k] = v end
    probe.id = probe.id or 0                                   -- Evaluate wants an id
    local db = NgcFarmDB or {}
    local row = R.Evaluate(probe, {fee = db.fee or .05, vendorOnly = db.vendorOnly})
    local hours = math.max(farm.seconds or 0, 60) / 3600
    local items = (row.loot or 0) * hours
    local total = items + (farm.coins or 0)
    local grade = row.grade
    local nextGrade
    for i, g in ipairs(R.GRADES) do if g == grade and i > 1 then nextGrade = R.GRADES[i - 1] end end
    local t = {}
    t.grade = R.GradeIcon(grade, 18) .. '  |cffececec' .. grade.name .. ' sample|r   ' .. '|cff8f8f94estimate|r  |cffffdb87'
        .. money(row.perHour) .. '/h|r' .. (row.missing > 0 and ' *' or '')
    t.gradeNote = (nextGrade and string.format('%s needs %d kills and %d min.  ', nextGrade.name, nextGrade.kills, nextGrade.minutes) or '')
        .. (row.modelPerHour and string.format('Recorded %s/h, database loot %s/h.', money(row.recordedPerHour), money(row.modelPerHour))
            or 'Recorded loot only (no database loot for these mobs).')
    t.stats = string.format('%s  •  %s h  •  %d kills (%.0f/h)  •  %d spawn point%s', farm.zone or '?', elapsed(farm.seconds),
        #(farm.kills or {}), row.killsPerHour or 0, row.spawnCount or 0, (row.spawnCount or 0) == 1 and '' or 's')
    t.money = 'Coins ' .. money(farm.coins) .. '   •   Items ' .. money(items) .. (row.missing > 0 and ' *' or '')
        .. '\n|cffffdb87Total ' .. money(total) .. '|r   •   ' .. money(total / hours) .. '/h'
        .. ((farm.xp or 0) > 0 and ('   •   XP ' .. thousands(farm.xp)) or '')
    -- Mobs: one row each (with a remove button in the window).
    t.mobRows, t.mobMore = {}, 0
    for _, m in ipairs(row.members or {}) do
        if #t.mobRows >= HUD.SUMMARY_LIST then t.mobMore = t.mobMore + 1 else
            t.mobRows[#t.mobRows + 1] = {key = m.id and m.id ~= 0 and m.id or m.name,
                text = (m.kills or 0) > 0 and string.format('%s  |cffd9a06b×%d|r', m.name or '?', m.kills)
                    or ('|cff8f8f94' .. (m.name or '?') .. '  (seen)|r')}
        end
    end
    t.mobs = #t.mobRows == 0 and '|cff8f8f94—|r' or (t.mobMore > 0 and ('|cff8f8f94+' .. t.mobMore .. ' more|r') or '')
    local loot, moreLoot = {}, 0
    for _, d in ipairs(row.details or {}) do
        if #loot >= HUD.SUMMARY_LIST then moreLoot = moreLoot + 1 else
            local count = farm.items and farm.items[d.item.id] or 0
            local color = ITEM_QUALITY_COLORS and d.item.quality and ITEM_QUALITY_COLORS[d.item.quality]
            local name = (color and color.hex or '|cffececec') .. d.item.name .. '|r'
            loot[#loot + 1] = string.format('%s  ×%s   %s', name, (count % 1 == 0) and tostring(count) or string.format('%.1f', count),
                d.price and money(d.price * count) or '|cff8f8f94no price|r')
        end
    end
    t.loot = listText(loot, moreLoot)
    t.note = (row.missing > 0 and '* Some items have no price; they count as 0.' or 'Values use your current AH price source.')
        .. (farm.removedNPCs and #farm.removedNPCs > 0 and ('\nRemoved: ' .. table.concat(farm.removedNPCs, ', ') .. ' (their share of loot, coins and XP too).') or '')
    return t, row
end

function HUD:SummaryFrame()
    if self.summary then return self.summary end
    local d = CreateFrame('Frame', 'NgcFarmRecordSummary', UIParent, 'BackdropTemplate')
    d:SetSize(HUD.SUMMARY_WIDTH, 420); d:SetPoint('CENTER', UIParent, 'CENTER', 0, 60)
    d:SetFrameStrata('DIALOG'); try(d, 'SetFrameLevel', 50); try(d, 'SetToplevel', true); d:SetClampedToScreen(true)
    skin(d, {.055, .055, .06, .97}, {.22, .22, .24, 1})
    d:SetMovable(true); d:EnableMouse(true); d:RegisterForDrag('LeftButton')
    d:SetScript('OnDragStart', function(self) self:StartMoving() end)
    d:SetScript('OnDragStop', function(self) self:StopMovingOrSizing() end)
    if type(d.CreateTexture) == 'function' then
        local bar = d:CreateTexture(nil, 'ARTWORK'); bar:SetPoint('TOPLEFT', 1, -1); bar:SetSize(HUD.SUMMARY_WIDTH - 2, 2)
        bar:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        d.rule = d:CreateTexture(nil, 'ARTWORK'); d.rule:SetColorTexture(.2, .2, .22, 1); d.rule:SetSize(HUD.SUMMARY_WIDTH, 1)
    end
    local font = STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF'
    local function text(size, r, g, b)
        local fs = d:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
        fs:SetWidth(HUD.SUMMARY_WIDTH - 28); fs:SetJustifyH('LEFT'); try(fs, 'SetJustifyV', 'TOP')
        fs:SetFont(font, size); fs:SetTextColor(r or .92, g or .92, b or .92)
        return fs
    end
    d.brand = text(13, GOLD[1], GOLD[2], GOLD[3]); d.brand:SetText('NgcFarm  |cff8f8f94•|r  |cffecececRecording finished|r')
    d.grade = text(13)
    d.gradeNote = text(10, .58, .58, .6)
    d.nameLabel = text(10, .58, .58, .6); d.nameLabel:SetText('FARM NAME')
    local e = CreateFrame('EditBox', nil, d, 'BackdropTemplate')
    skin(e, {.08, .08, .09, 1}, {.27, .27, .29, 1})
    try(e, 'SetFontObject', 'ChatFontNormal'); try(e, 'SetTextInsets', 7, 7, 0, 0)
    e:SetSize(HUD.SUMMARY_WIDTH - 28, 24); try(e, 'SetAutoFocus', false); try(e, 'SetMaxLetters', 48)
    e:SetScript('OnEscapePressed', function(self) self:ClearFocus() end)
    e:SetScript('OnEnterPressed', function(self) self:ClearFocus(); HUD:SummaryChoice(true) end)
    d.name = e
    d.statsLabel = text(10, .58, .58, .6); d.statsLabel:SetText('RECORDING')
    d.stats = text(11)
    d.money = text(11)
    d.mobsLabel = text(10, .58, .58, .6); d.mobsLabel:SetText('MOBS')
    d.mobs = text(11)
    d.lootLabel = text(10, .58, .58, .6); d.lootLabel:SetText('LOOT')
    d.loot = text(11)
    d.note = text(9, .58, .58, .6)
    d.question = text(11); d.question:SetText('Save this recording as a custom farm?')
    d.save = flatButton(d, 'Save farm', 120, true)
    d.save:SetPoint('BOTTOMRIGHT', -14, 12)
    d.save:SetScript('OnClick', function() HUD:SummaryChoice(true) end)
    d.discard = flatButton(d, 'Discard', 100)
    d.discard:SetPoint('RIGHT', d.save, 'LEFT', -8, 0)
    d.discard:SetScript('OnClick', function() HUD:SummaryChoice(false) end)
    d:Hide()
    self.summary = d
    return d
end

-- Stack the summary by real text heights (wrapped lines never overlap).
function HUD:SummaryLayout()
    local d = self.summary
    local y = 12
    local function put(widget, gap, size)
        try(widget, 'ClearAllPoints'); widget:SetPoint('TOPLEFT', 14, -y)
        local h = try(widget, 'GetStringHeight')
        if type(h) ~= 'number' or h <= 0 then
            local text = try(widget, 'GetText')
            local lines = 1
            if type(text) == 'string' then for _ in text:gmatch('\n') do lines = lines + 1 end end
            h = lines * (size or 13)
        end
        y = y + h + (gap or 6)
    end
    put(d.brand, 8)
    if d.rule then try(d.rule, 'ClearAllPoints'); d.rule:SetPoint('TOPLEFT', 0, -y); y = y + 10 end
    put(d.grade, 4, 18); put(d.gradeNote, 12, 11)
    put(d.nameLabel, 4, 11)
    try(d.name, 'ClearAllPoints'); d.name:SetPoint('TOPLEFT', 14, -y); y = y + 24 + 12
    put(d.statsLabel, 4, 11); put(d.stats, 4); put(d.money, 12)
    put(d.mobsLabel, 4, 11)
    for _, r in ipairs(d.mobRows or {}) do
        if r:IsShown() then
            try(r, 'ClearAllPoints'); r:SetPoint('TOPLEFT', 14, -y); r:SetSize(HUD.SUMMARY_WIDTH - 28, 18)
            y = y + 20
        end
    end
    if (d.mobs:GetText() or '') ~= '' then put(d.mobs, 12) else y = y + 8 end
    put(d.lootLabel, 4, 11); put(d.loot, 10)
    put(d.note, 10, 10); put(d.question, 0)
    d:SetSize(HUD.SUMMARY_WIDTH, math.floor(y + 48 + .5))
end

function HUD:ShowRecordSummary(farm)
    if type(farm) ~= 'table' then return end
    local db = NgcFarmDB
    -- A draft still waiting (should not happen) is kept rather than lost.
    if type(db) == 'table' and type(db.recordDraft) == 'table' and db.recordDraft ~= farm and ns.Recorder then
        ns.Recorder.SaveDraft(db.recordDraft)
    end
    if type(db) == 'table' then db.recordDraft = farm end
    local d = self:SummaryFrame()
    d.farm = farm
    d.name:SetText(farm.name or '')
    self:SummaryRender()
    d:Show(); try(d, 'Raise')
end

-- One mob row of the summary: name and kills, X takes the mob out of the recording.
local function mobRow(d, i)
    d.mobRows = d.mobRows or {}
    local r = d.mobRows[i]
    if r then return r end
    r = CreateFrame('Frame', nil, d)
    r.text = r:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
    r.text:SetPoint('LEFT', r, 'LEFT', 0, 0); r.text:SetWidth(HUD.SUMMARY_WIDTH - 60); r.text:SetJustifyH('LEFT')
    r.text:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', 11); r.text:SetTextColor(.92, .92, .92)
    r.remove = flatButton(r, 'X', 18)
    r.remove:SetSize(18, 16); r.remove:SetPoint('RIGHT', r, 'RIGHT', 0, 0)
    r.remove:SetScript('OnClick', function(self) HUD:SummaryRemove(self.key) end)
    r.remove:SetScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Remove this mob')
        GameTooltip:AddLine('Takes its kills, spawn points and its share of loot, coins and XP out of this farm.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r.remove:SetScript('OnLeave', function() GameTooltip:Hide() end)
    d.mobRows[i] = r
    return r
end

-- Fill the summary from its farm (after opening it or removing a mob); the name box is kept.
function HUD:SummaryRender()
    local d = self.summary
    local farm = d and d.farm
    if not farm then return end
    local ok, t = pcall(HUD.SummaryTexts, farm)
    if not ok then t = {grade = '?', gradeNote = tostring(t), stats = '', money = '', mobs = '', mobRows = {}, loot = '', note = ''} end
    d.grade:SetText(t.grade); d.gradeNote:SetText(t.gradeNote); d.stats:SetText(t.stats); d.money:SetText(t.money)
    d.mobs:SetText(t.mobs); d.loot:SetText(t.loot); d.note:SetText(t.note)
    for i, m in ipairs(t.mobRows) do
        local r = mobRow(d, i)
        r.text:SetText(m.text); r.remove.key = m.key; r:Show()
    end
    for i = #t.mobRows + 1, #(d.mobRows or {}) do d.mobRows[i]:Hide(); d.mobRows[i].remove.key = nil end
    self:SummaryLayout()
end

function HUD:SummaryRemove(key)
    local d = self.summary
    if not (d and d.farm and key ~= nil) then return end
    if ns.Recorder.RemoveNPC(d.farm, key) then
        if type(NgcFarmDB) == 'table' then NgcFarmDB.recordDraft = d.farm end
        self:SummaryRender()
    end
end

-- Save (with the edited name) or discard the recording shown in the summary.
function HUD:SummaryChoice(save)
    local d = self.summary
    local farm = d and d.farm
    if not farm then return end
    d.farm = nil
    if type(NgcFarmDB) == 'table' then NgcFarmDB.recordDraft = nil end
    d:Hide()
    local out = DEFAULT_CHAT_FRAME
    if save then
        local saved = ns.Recorder.SaveDraft(farm, d.name:GetText())
        if out and saved then out:AddMessage('|cffd9a06bNgcFarm|r: saved custom farm "' .. saved.name .. '".') end
    elseif out then out:AddMessage('|cffd9a06bNgcFarm|r: recording discarded.') end
end

-- Show or hide the window and remember it for the next login / reload.
function HUD:SetVisible(on)
    local f = self:Create()
    settings().visible = on and true or false
    if on then f:Show(); try(f, 'Raise') else f:Hide() end
end

-- /ngc hud reset: default position, size, font and opacity.
function HUD:ResetLayout()
    local db = settings()
    db.point, db.relativePoint, db.x, db.y, db.scale, db.font, db.opacity = nil, nil, nil, nil, nil, nil, nil
    local f = self:Create()
    f:SetScale(1); try(f, 'ClearAllPoints'); f:SetPoint('RIGHT', UIParent, 'RIGHT', -60, 120)
    self:ApplyStyle()
    self:SetVisible(true)
end

function HUD:Toggle()
    self:SetVisible(not self:Create():IsShown())
end

local events = CreateFrame('Frame')
events:RegisterEvent('PLAYER_LOGIN')
events:RegisterEvent('PLAYER_ENTERING_WORLD')
events:SetScript('OnEvent', function()
    -- The very first start of the addon shows the session window once; after that
    -- it opens as you left it.
    if settings().visible == nil then settings().visible = true end
    -- A recording not yet saved or discarded before a /reload: ask again.
    if type(NgcFarmDB.recordDraft) == 'table' and not (HUD.summary and HUD.summary:IsShown()) then
        HUD:ShowRecordSummary(NgcFarmDB.recordDraft)
    end
    if settings().visible == true then
        local f = HUD:Create()
        if not f:IsShown() then f:Show() end
    end
end)
