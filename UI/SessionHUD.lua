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
-- Resume pictogram beside Rec (circular arrow of the game's own UI, present in this client).
HUD.RESUME_ICON = 'Interface\\Buttons\\UI-RefreshButton'
-- Show on mouseover switch in the header (2.22).
HUD.EYE_ICON = 'Interface\\AddOns\\NgcFarm\\Media\\eye.tga'
-- Module menu button in the header (3.7): NgcFarm's own icon.
HUD.MENU_ICON = 'Interface\\AddOns\\NgcFarm\\Media\\icon'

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

-- Time to level from the session report (Core S.GetReport: secondsToLevel from the session XP/h).
-- The one filter for every place that shows it: nil when there is no believable estimate.
HUD.ETA_MAX = 360000            -- 100 h and more: no estimate
function HUD.LevelETA(r)
    local s = r and r.leveling and r.secondsToLevel
    if type(s) == 'number' and s == s and s >= 0 and s < HUD.ETA_MAX then return s end
end
-- 3.9: every XP / XP/h / time-to-level display asks this (ns.Leveling.ShowXPStats): false at max
-- level, and the element goes away with its room (never 0, — or "max level").
function HUD.XPShown()
    local L = ns.Leveling
    return not (L and L.ShowXPStats and not L.ShowXPStats())
end
-- Short form for the collapsed bar: 1h 24m, 24m, <1m.
function HUD.ShortTime(seconds)
    if seconds < 60 then return '<1m' end
    local minutes = math.floor(seconds / 60)
    if minutes < 60 then return minutes .. 'm' end
    return math.floor(minutes / 60) .. 'h ' .. (minutes % 60) .. 'm'
end
-- Time to level as H:MM, no seconds ("level in 1:24" on the XP line and the bar's hover card).
function HUD.ClockTime(seconds)
    if seconds < 60 then return '<0:01' end
    local minutes = math.floor(seconds / 60)
    return string.format('%d:%02d', math.floor(minutes / 60), minutes % 60)
end

HUD.MIN_SCALE, HUD.MAX_SCALE = .6, 2

local function savePosition(f)
    local point, _, relativePoint, x, y = f:GetPoint()
    local saved = settings()
    saved.point, saved.relativePoint, saved.x, saved.y = point, relativePoint, x, y
end
-- Moving the window from any of its drag areas. 2.22: f.moving is known, so Show on mouseover
-- keeps the window while it moves and a fight can end the move cleanly (HUD:EndDrag).
local function startMove(f) f.moving = true; f:StartMoving() end
local function stopMove(f) f.moving = false; f:StopMovingOrSizing(); savePosition(f) end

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
    -- A continued farm: its saved kills and time plus this session (the grade after saving).
    -- An active farm: its grade with this session included (the same sums as a recording).
    local grade = ns.Recorder and (ns.Recorder.IsRecording() or (ns.Recorder.IsTracking and ns.Recorder.IsTracking())) and ns.Recorder.LiveGrade() or nil
    local tag = HUD.Collapsed() and HUD.ModeTag(r) or ''
    set(f.brand, 'NgcFarm' .. (grade and ('  ' .. ns.Recorder.GradeIcon(grade, 15)) or '') .. tag)
    f.brand.grade = grade
    local current = ns.Session.Current()
    -- 3.6.1: a passive session is only marked idle (never paused); a farm session is auto-paused.
    local autoPaused = HUD.Idle(r, current)
    -- What the session counts for: Passive / Recording / Active farm: name (one fixed line).
    set(f.context, HUD.ModeText(r))
    -- 2.24: kills have a row of their own in the statistics below.
    set(f.state, HUD.StatusWord(r, autoPaused) .. '  |  ' .. elapsed(r.elapsed)
        .. (ns.Recorder and ns.Recorder.IsRecording() and ('  ' .. REC_ICON .. ' |cffff5c5cREC ' .. elapsed(ns.Recorder.Current().seconds) .. '|r') or ''))
    -- Statistics rows (2.24): new texts only; rows coming or going is a layout.
    if f.statRows and not HUD.Collapsed() and self:SetStatTexts(r) then dirty = true end
    -- 3.9: the XP/h line takes its room only below max level (showing or hiding it is a layout).
    local xpOn = HUD.ShowXP() and HUD.XPShown()
    if xpOn ~= f.xpOn then dirty = true end
    if not xpOn then
        set(f.xp, '')
    elseif r.leveling then
        local seconds = HUD.LevelETA(r)
        local eta = seconds and ('  |  level in ' .. HUD.ClockTime(seconds)) or ''
        set(f.xp, 'XP/h: ' .. thousands(r.xpPerHour) .. eta)
    else
        set(f.xp, r.xp > 0 and ('XP/h: ' .. thousands(r.xpPerHour)) or 'XP/h: — (XP disabled)')
    end
    local Rec = ns.Recorder
    local recButton = Rec and Rec.Enabled() and true or false
    local recording = Rec and Rec.IsRecording()
    -- Bags, crowding and auto-pause (Watch.lua) while a session is on.
    local W = ns.Watch
    local watch, barWarn, barWarnShort = {}, '', ''
    if W and (r.running or r.paused) then
        local b, c = W.Bags(), W.Crowd()
        if b then
            watch[#watch + 1] = (b.warn and '|cffff8a7a' or '|cff9a9aa0') .. 'Bags: ' .. b.free .. ' free'
                .. (b.minutes and string.format(' (full in ~%d min)', math.floor(b.minutes + .5)) or '') .. '|r'
            if b.warn then
                barWarn = barWarn .. '  |cffff8a7a• bags ' .. (b.minutes and (math.floor(b.minutes + .5) .. ' min') or b.free .. ' free') .. '|r'
                barWarnShort = barWarnShort .. '  |cffff8a7a• bags|r'
            end
        end
        if c.players > 0 or c.tapped > 0 then
            watch[#watch + 1] = (c.crowded and '|cffffc470' or '|cff9a9aa0') .. c.players .. ' player' .. (c.players == 1 and '' or 's') .. ' nearby'
                .. (c.tapped > 0 and (', ' .. c.tapped .. ' mobs tapped by others') or '') .. '|r'
        end
        if c.crowded then
            watch[#watch + 1] = '|cffffc470Crowded - consider another farm|r'
            barWarn = barWarn .. '  |cffffc470• crowded|r'
            barWarnShort = barWarnShort .. '  |cffffc470• crowded|r'
        end
        if autoPaused and r.passive then watch[#watch + 1] = '|cff9a9aa0Idle: the time still counts.|r'
        elseif autoPaused then watch[#watch + 1] = '|cff9a9aa0Auto-paused: fight to go on.|r' end
    end
    f.watchRows = watch
    set(f.watch, table.concat(watch, '\n'))
    -- Collapsed bar: the full text, then shorter forms for a narrow slot (FitBar picks one in Layout):
    -- without the "Total" label, then with short warnings.
    local prefix = recording and not recButton and (REC_ICON .. ' ') or ''
    local amount = money(r.total) .. (warning and ' *' or '')
    local kills = '  |cff6f6f74•|r  ' .. (r.kills or 0) .. ' kills'
    local variants = {prefix .. '|cffd9a06bTotal|r  ' .. amount .. kills .. barWarn, prefix .. amount .. kills .. barWarn}
    if barWarnShort ~= barWarn then variants[3] = prefix .. amount .. kills .. barWarnShort end
    local barKey = table.concat(variants, '\n')
    if f.barKey ~= barKey then
        f.barKey, f.barVariants = barKey, variants; dirty = true
        f.bar:SetText(variants[1]); f.bar.shownText = variants[1]
    end
    -- Vertical collapsed layout (2.23): Total and Kills on lines of their own, the same values in a
    -- compact form; the window's size never follows them (exact values in the hover card).
    -- 3.6: GP/H above Total, from the same Total and the session clock; this runs every second, so
    -- it also follows the time going by (paused: the clock stands, and so does GP/H).
    if HUD.Vertical() then
        local vg = '|cffd9a06bGP/H:|r ' .. HUD.GPHValue(r, warning)
        if f.vgph.shownText ~= vg then f.vgph:SetText(vg); f.vgph.shownText = vg end
        local vt = '|cffd9a06bTotal:|r ' .. HUD.CompactMoney(r.total) .. (warning and ' *' or '')
        local vk = HUD.KillsRow(r, f.sizes and f.sizes.vkills)
        if f.vtotal.shownText ~= vt then f.vtotal:SetText(vt); f.vtotal.shownText = vt end
        if f.vkills.shownText ~= vk then f.vkills:SetText(vk); f.vkills.shownText = vk end
    end
    -- Time to level on the collapsed bar: its text alone changes nothing else; showing or hiding it is a layout.
    local ttl = HUD.Collapsed() and not HUD.Micro() and HUD.TTLValue(r) or nil
    if (ttl ~= nil) ~= (f.ttlOn == true) then dirty = true elseif ttl then self:SetTTLText(ttl) end
    -- 3.11: Micro's one line: GP/H (Session.GoldPerHour, like every GP/H) and the session time
    -- (r.elapsed, the clock of the full window's status line). Fixed widths: no layout.
    if HUD.Micro() and f.microGPH then
        local mg = HUD.MICRO_GPH_LABEL .. HUD.MicroGPH(r, warning)
        local mt = elapsed(r.elapsed)
        if f.microGPH.shownText ~= mg then f.microGPH:SetText(mg); f.microGPH.shownText = mg end
        if f.microTime.shownText ~= mt then f.microTime:SetText(mt); f.microTime.shownText = mt end
    end
    -- Passive tracking is not paused or stopped by hand: Start begins a session of its own.
    f.startStop:SetText(r.passive and 'Start' or r.running and 'Pause' or r.paused and 'Resume' or 'Start')
    if f.rec then
        if recButton then
            f.rec:Show()
            -- 3.12: the pictogram only, in every layout (the tooltip says Rec / Stop).
            f.rec:SetText(recording and STOP_ICON or REC_ICON); f.rec:SetSize(HUD.REC_W, 18)
        else f.rec:Hide() end
    end
    -- Resume pictogram beside Rec: a saved farm can be continued here (Rec then asks).
    -- Its own fixed spot left of Rec: showing or hiding it moves nothing.
    if f.resume then
        local ctx = recButton and not recording and self:RecContext() or nil
        if ctx and ctx.available then f.resume:Show() else f.resume:Hide() end
    end
    -- Rec stopped being a start (recording began elsewhere, recording turned off): no choice left open.
    if self.choice and self.choice:IsShown() and (recording or not recButton) then self:HideStartChoice() end
    -- R (2.19): passive mode only; blocked while a recent location's summary is open.
    if f.passiveReset then
        if r.context == 'passive' then
            f.passiveReset:Show()
            f.passiveReset:SetEnabled(not ns.Session.SnapshotPending())
        else f.passiveReset:Hide() end
    end
    -- The reset confirmation belongs to one passive session: another mode closes it.
    local confirm = self.confirm
    if confirm and confirm:IsShown() and not (r.context == 'passive' and r.id == confirm.sessionID) then self:HideResetConfirm() end
    f.stop:SetEnabled((r.running or r.paused) and not r.passive and true or false)
    -- 3.11: Micro shows none of the header buttons but the arrow (R / Rec / resume follow the mode above).
    if HUD.Micro() then
        for _, key in ipairs({'rec', 'resume', 'passiveReset'}) do if f[key] then f[key]:Hide() end end
    end
    -- Recording status (new farm / continued farm) or an unsaved recording: two fixed lines (no wrapping).
    if f.farm1 then
        local okRow, fr = pcall(HUD.FarmRow)
        if not okRow then fr = nil end
        f.farmRow = fr
        local shown = fr ~= nil
        if f.farmShown ~= shown then f.farmShown = shown; dirty = true end
        set(f.farm1, fr and fr[1] or ''); set(f.farm2, fr and fr[2] or '')
    end
    if dirty or not f.laidOut then self:Layout(); f.laidOut = true end
    if f.barHit and f.barHit.hovered then self:ShowDetails(f.barHit, r) end   -- keep the hover card live
    if f.killsHit and f.killsHit.hovered and f.killsHit:IsShown() then self:KillsTooltip(f.killsHit, r) end
    if f.ttlHit and f.ttlHit.hovered and f.ttlHit:IsShown() then self:TTLTooltip(f.ttlHit, r) end
end

-- ---------------------------------------------------------------- time to level (collapsed bar)
-- Options -> Session window, on by default; independent of Show XP/h (the full window's line).
function HUD.ShowTTL() return settings().showTTL ~= false end
function HUD:SetShowTTL(on)
    settings().showTTL = on and true or false
    if self.frame then self:Layout(); self:Refresh() end
end
-- The value after "TTL:" (1h 24m, 24m, <1m, or — without a believable estimate), nil when hidden:
-- switched off, max level or XP turned off.
function HUD.TTLValue(r)
    if not HUD.ShowTTL() or not HUD.XPShown() then return nil end
    local leveling = r and r.leveling
    if leveling == nil then leveling = ns.Leveling and ns.Leveling.PlayerState() ~= nil or false end    -- no session yet
    if not leveling then return nil end
    local seconds = HUD.LevelETA(r)
    return seconds and HUD.ShortTime(seconds) or '—'
end
function HUD:SetTTLText(value)
    local f = self.frame
    local text = '|cff9ed1ffTTL:|r ' .. value
    if f.ttl.shownText ~= text then f.ttl:SetText(text); f.ttl.shownText = text end
end
-- Hover over TTL only: the XP/h it comes from.
function HUD:TTLTooltip(owner, r)
    r = r or ns.Session.GetReport()
    HUD.Tip(owner, 'Time to next level', {(r.xpPerHour or 0) > 0 and ('XP/h: ' .. thousands(r.xpPerHour)) or 'Not enough XP data.'})
end

-- Hover card of the collapsed bar. 3.10: what you read while farming first (status, GP/H, Total,
-- kills, XP, bags, warnings, the recording); the breakdowns and history under Shift.
function HUD:ShowDetails(owner, r)
    r = r or ns.Session.GetReport()
    local tip = GameTooltip
    tip:SetOwner(owner, 'ANCHOR_BOTTOMLEFT')
    tip:SetText('NgcFarm session')
    local shift, hidden = HUD.ShiftDown(), false
    local function row(left, right, red, green, blue)
        if type(tip.AddDoubleLine) == 'function' then tip:AddDoubleLine(left, right, .7, .7, .72, red or 1, green or 1, blue or 1)
        else tip:AddLine(left .. ': ' .. right) end
    end
    local function detail(...) if shift then row(...) else hidden = true end end
    local function plain(text) return (text:gsub('|T.-|t%s*', ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
    local recording = ns.Recorder and ns.Recorder.IsRecording()
    local current = ns.Session.Current()
    row('Mode', plain(HUD.ModeText(r)), .85, .63, .42)
    row('Status', HUD.StatusWord(r, HUD.Idle(r, current)) .. '  ' .. elapsed(r.elapsed))
    -- 3.6.1: GP/H from the same function and report as the panel's row, with the time it uses.
    local _, gphSeconds = ns.Session.GoldPerHour(r)
    row('GP/H', HUD.GPHValue(r, r.unknown > 0 or r.stale > 0, money), 1, .86, .53)
    row('Total', money(r.total), 1, .86, .53)
    -- The same meanings as the full window's rows: Loot is every looted item (3.0: one Loot).
    detail('   Coins', money(r.coins))
    detail('   Loot', money(r.itemValue or r.items))
    row('Kills', thousands(r.kills or 0) .. '  (' .. HUD.KPHValue(r) .. ' k/h)', .8, .9, .8)     -- 3.8: Session.KillsPerHour
    if HUD.XPShown() and r.xp and r.xp > 0 then
        local seconds = HUD.LevelETA(r)
        local eta = seconds and ('  (level in ' .. HUD.ClockTime(seconds) .. ')') or ''
        row('XP/h', thousands(r.xpPerHour) .. eta, .62, .82, 1)
    end
    if r.unknown > 0 or r.stale > 0 then row('* Prices', r.unknown .. ' unpriced, ' .. r.stale .. ' stale', 1, .8, .5) end
    local W = ns.Watch
    if W and (r.running or r.paused) then
        local b, c = W.Bags(), W.Crowd()
        if b then
            row('Bags', b.free .. ' free' .. (b.minutes and string.format(', full in ~%d min', math.floor(b.minutes + .5)) or ''),
                b.warn and 1 or .8, b.warn and .54 or .8, b.warn and .48 or .8)
            -- 3.6.1: the split (ordinary bags + Reagent Bag) under the one Bags row.
            local p = b.regular
            detail('   Regular', p.free .. ' free' .. (p.slots and (' of ' .. p.slots) or ''), .75, .75, .77)
            p = b.reagent
            detail('   Reagent Bag', p.equipped and (p.free .. ' free' .. (p.slots and (' of ' .. p.slots) or '') .. ', reagents only') or 'none',
                .75, .75, .77)
        end
        if c.players > 0 or c.tapped > 0 then
            local put = c.crowded and row or detail
            put('Nearby', c.players .. ' players, ' .. c.tapped .. ' tapped by others',
                c.crowded and 1 or .8, c.crowded and .77 or .8, c.crowded and .44 or .8)
        end
    end
    if recording then
        local rec = ns.Recorder.Current()
        row('Recording', elapsed(rec.seconds), 1, .36, .36)
        local g, kills, seconds = ns.Recorder.LiveGrade()
        row('Sample', ns.Recorder.GradeIcon(g, 14) .. ' ' .. g.name .. string.format('  %d kills, %d min', kills, math.floor(seconds / 60)))
        local nextGrade = ns.Recorder.NextGrade(g)
        if nextGrade then detail('   Next', string.format('%s: %d kills and %d min', nextGrade.name, nextGrade.kills, nextGrade.minutes)) end
    end
    local okRow, fr = pcall(HUD.FarmRow)
    if okRow and fr and fr[4] == 'farm' then
        local a, b = plain(fr[1]):match('^(.-):%s*(.*)$')
        local c, d = plain(fr[2]):match('^(.-):%s*(.*)$')
        row(a or '', b or plain(fr[1]), .85, .63, .42)
        detail(c or '', d or plain(fr[2]), 1, .86, .53)
    elseif okRow and fr then
        row(fr[4] == 'draft' and 'Unsaved' or 'Farm', (fr[1]:gsub('|T.-|t%s*', '')), .85, .63, .42)
        detail('', (fr[2]:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')))
    else
        local okCtx, ctx = pcall(HUD.RecContext, HUD)
        if okCtx and ctx and ctx.available then detail('Rec', HUD.ContextText(ctx), .85, .63, .42) end
    end
    -- Under Shift: what GP/H is measured over, where you are, lifetime and the last session.
    detail('GP/H time', elapsed(gphSeconds) .. (r.passive and '  (idle included)' or ''), .8, .8, .82)
    if r.passive and r.segment and ns.Passive then detail('Location', ns.Passive.Label(r.segment), .62, .83, .66) end
    local last = (r.passive or not r.active) and ns.Session.LastFinished and ns.Session.LastFinished()
    local lifetime = ns.Kills and ns.Kills.Summary and ns.Kills.Summary()
    if r.passive and lifetime and lifetime > 0 then detail('Lifetime kills', thousands(lifetime), .75, .75, .77) end
    if last and last.report then
        detail('Last session', elapsed(last.report.elapsed) .. '  ' .. money(last.report.total) .. '  (' .. money(last.report.perHour) .. '/h)', .75, .75, .77)
    end
    if shift then tip:AddLine(HUD.GPHNote(), .62, .62, .66, true)
    else tip:AddLine(HUD.SHIFT_HINT, .62, .62, .66) end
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
    f.sizes = {brand = base + 1, context = base, state = base, xp = base, bar = base + 1, watch = math.max(8, base - 1),
        farm1 = base, farm2 = math.max(8, base - 1), ttl = base + 1, measure = base + 1, vgph = base + 1, vtotal = base + 1, vkills = base + 1,
        stat = base, statTotal = base + 1, microGPH = base + 1, microTime = base + 1}
    for key, size in pairs(f.sizes) do try(f[key], 'SetFont', font, size) end
    try(f.context, 'SetWordWrap', false); try(f.brand, 'SetWordWrap', false)
    try(f.farm1, 'SetWordWrap', false); try(f.farm2, 'SetWordWrap', false); try(f.ttl, 'SetWordWrap', false)
    try(f.vgph, 'SetWordWrap', false); try(f.vtotal, 'SetWordWrap', false); try(f.vkills, 'SetWordWrap', false)
    try(f.microGPH, 'SetWordWrap', false); try(f.microTime, 'SetWordWrap', false)
    for _, row in pairs(f.statRows or {}) do self:StyleStatRow(row) end
    self:MeasureBar()
    self:MeasureStats()
    self:Layout()
end

-- Width of a text as the client draws it (nil where the client cannot tell).
local function textWidth(line)
    local w = try(line, 'GetUnboundedStringWidth')
    if type(w) == 'number' and w == w and w > 0 then return w end
end
-- Collapsed bar with TTL, measured once per font size (never from the live values, so a changing
-- time or total moves nothing): the room TTL takes at its widest and a typical total + kills.
HUD.TTL_GAP = 10                -- between the total and TTL
function HUD:MeasureBar()
    local f = self.frame
    if not f or not f.sizes or not f.measure then return end
    local size, m = f.sizes.bar, f.measure
    local function width(text) m:SetText(text); return textWidth(m) end
    local reserve = math.max(width('TTL: 88h 88m') or 0, width('TTL: 00h 00m') or 0)
    f.ttlReserve = math.ceil((reserve > 0 and reserve or size * 6) + 2)
    f.barLeftMin = math.ceil(width('|cffd9a06bTotal|r  ' .. money(123456) .. '  |cff6f6f74•|r  123 kills') or size * 15.5)
    -- Vertical layout (2.23): the widest of a typical total (999g 99s 99c, the widest before the
    -- compact form), a six-digit kill count, TTL's widest text and the title with a grade and the
    -- mode tag; never narrower than the row of buttons.
    local widest = math.max(width('|cffd9a06bTotal:|r ' .. money(9999999) .. ' *') or size * 11.5,
        width('|cffd9a06bGP/H:|r ' .. money(9999999) .. ' *') or 0, width('|cffd9a06bGP/H:|r ' .. HUD.GPH_COLLECTING) or 0,
        HUD.KillsRowWidth(width, f.sizes.vkills or size), f.ttlReserve, (width('NgcFarm  Passive') or size * 8) + 22 + HUD.BRAND_X - 10)
    f.vWidth = math.max(HUD.V_MIN_WIDTH, math.ceil(widest + 20))
    -- 3.11 Micro: GP/H at its widest (999 g 99 s with the * of missing prices: from 1,000 g it is
    -- gold only, never wider) and a clock of 88:88:88; measured here only, so a changing value
    -- never moves the line. A client that leaves the coin textures out of the width gets their
    -- room added (two icons as tall as the font, plus a pixel each).
    local gph = width(HUD.MICRO_GPH_LABEL .. HUD.MicroMoney(9999999) .. ' *')
    local bare = width(HUD.MICRO_GPH_LABEL .. '999 99 *')
    if gph and bare and gph - bare < size then gph = gph + 2 * (size + 1) end
    f.microGPHWidth = math.ceil(math.max(gph or size * 8, width(HUD.MICRO_GPH_LABEL .. '—') or 0) + 2)
    f.microTimeWidth = math.ceil((width('88:88:88') or size * 4) + 2)
    m:SetText('')
end
-- The longest bar text that fits the slot; the shortest one (clipped) when none does.
function HUD:FitBar(slot)
    local f = self.frame
    local list = f.barVariants
    if not list then return end
    local chosen = list[1]
    if type(f.bar.GetUnboundedStringWidth) == 'function' then
        for _, text in ipairs(list) do
            chosen = text
            f.bar:SetText(text)
            local w = textWidth(f.bar)
            if not w or w <= slot then break end
        end
    end
    f.bar:SetText(chosen); f.bar.shownText = chosen
end

-- Stack the lines by their real height (a long line wraps instead of overlapping
-- the next one) and size the window to fit. Runs after every text update.
local FULL_ONLY = {'watch', 'rule', 'context', 'state', 'xp', 'startStop', 'stop', 'reset', 'farm1', 'farm2'}
-- 3.10: the resize grip stays in every layout; collapsed it is smaller and sits in the corner
-- padding, clear of the last line (TTL on the bar ends 10 px from the edge).
HUD.GRIP_FULL, HUD.GRIP_COLLAPSED = {16, 3}, {10, 1}
function HUD:Layout()
    local f = self.frame
    if not f or not f.sizes then return end
    local collapsed = HUD.Collapsed()
    local vertical = collapsed and HUD.Vertical()
    local micro = collapsed and HUD.Micro()
    for _, key in ipairs(FULL_ONLY) do
        if f[key] then if collapsed then f[key]:Hide() else f[key]:Show() end end
    end
    if collapsed then self:HideStats() end
    if f.grip then
        local g = collapsed and HUD.GRIP_COLLAPSED or HUD.GRIP_FULL
        f.grip:SetSize(g[1], g[1]); try(f.grip, 'ClearAllPoints'); f.grip:SetPoint('BOTTOMRIGHT', -g[2], g[2]); f.grip:Show()
    end
    if f.bar then
        if collapsed and not vertical and not micro then f.bar:Show() else f.bar:Hide() end
        if collapsed then f.barHit:Show() else f.barHit:Hide() end
    end
    -- GP/H, Total and Kills lines of the vertical layout (2.23, GP/H 3.6); every other layout hides them.
    if f.vtotal then
        for _, key in ipairs({'vgph', 'vtotal', 'vkills'}) do if vertical then f[key]:Show() else f[key]:Hide() end end
        if f.killsHit then
            if vertical then f.killsHit:Show()
            else
                if f.killsHit.hovered then f.killsHit.hovered = false; GameTooltip:Hide() end
                f.killsHit:Hide()
            end
        end
    end
    -- One set of header buttons for every layout: in their row at the top (the vertical layout
    -- moves them to a row of their own, LayoutVertical), the header's drag area beside them.
    if not vertical then
        self:AnchorHeader(6)
        self:AnchorArrow()
        if f.head then try(f.head, 'ClearAllPoints'); f.head:SetPoint('TOPLEFT', HUD.BRAND_X - 4, -1); f.head:SetSize(HUD.HEAD_WIDTH, 24) end
        if f.barHit and f.bar then try(f.barHit, 'ClearAllPoints'); f.barHit:SetPoint('LEFT', f.bar, 'LEFT', -4, 0) end
        if f.ttl then try(f.ttl, 'SetJustifyH', 'RIGHT') end
    end
    if collapsed then for _, h in ipairs(f.hovers or {}) do h:Hide() end end
    -- 3.11: what Micro hides comes back in every other layout (R, Rec and the pictogram: Refresh).
    if not micro then self:LeaveMicro() end
    if f.collapse and f.collapse.icon then
        try(f.collapse.icon, 'SetTexture', 'Interface\\AddOns\\NgcFarm\\Media\\' .. (collapsed and 'expand' or 'collapse') .. '.tga')
    end
    -- TTL (collapsed only): right end of the total's line, under the header buttons.
    local ttl = collapsed and not micro and f.bar and f.ttl and HUD.TTLValue(f.report) or nil
    f.ttlOn = ttl ~= nil
    if f.ttl and not f.ttlOn then
        if f.ttlHit.hovered then f.ttlHit.hovered = false; GameTooltip:Hide() end
        f.ttl:Hide(); f.ttlHit:Hide()
    end
    if vertical and f.vtotal then return self:LayoutVertical(ttl) end
    if micro and f.microGPH then return self:LayoutMicro() end
    if collapsed and f.bar then
        -- Two lines: the title (with the live sample grade) beside the buttons, then total gold and kills.
        try(f.brand, 'ClearAllPoints'); f.brand:SetPoint('TOPLEFT', HUD.BRAND_X, -9); f.brand:SetWidth(HUD.BrandWidth(true))
        local top = 9 + math.max(f.sizes.brand, 14) + 7
        -- With TTL the bar is wide enough for a typical total beside TTL's widest text (font size
        -- only); a longer total uses a shorter text (FitBar), never a smaller font.
        local width, slot = HUD.BAR_WIDTH, HUD.BAR_WIDTH - 20
        if f.ttlOn then
            local reserve = f.ttlReserve or 72
            width = math.max(HUD.BAR_WIDTH, math.ceil(10 + (f.barLeftMin or 186) + HUD.TTL_GAP + reserve + 10))
            slot = width - 20 - HUD.TTL_GAP - reserve
        end
        try(f.bar, 'ClearAllPoints'); f.bar:SetPoint('TOPLEFT', 10, -top)
        local h = math.floor(top + f.sizes.bar + 10 + .5)
        if f.ttlOn then
            try(f.ttl, 'ClearAllPoints'); f.ttl:SetPoint('TOPRIGHT', -10, -top)
            self:SetTTLText(ttl)
            f.ttl:Show(); f.ttlHit:Show()
            -- The header buttons move right with the wider bar: the title may use that room.
            f.brand:SetWidth(HUD.BrandWidth(true) + width - HUD.BAR_WIDTH)
        end
        f.bar:SetWidth(slot)
        self:FitBar(slot)
        local w = try(f.bar, 'GetUnboundedStringWidth') or try(f.bar, 'GetStringWidth')
        f.barHit:SetSize(math.max(40, math.min(slot + 4, type(w) == 'number' and (w + 4) or width)), f.sizes.bar + 8)
        f:SetSize(width, h)
        if f.accent then f.accent:SetSize(width - 2, 2) end
        return
    end
    -- 2.24: the full window is as wide as its statistics columns need at this font size
    -- (HUD:MeasureStats, never from the live values), at least HUD.WIDTH.
    local width = math.max(HUD.WIDTH, f.fullWidth or HUD.WIDTH)
    if f.accent then f.accent:SetSize(width - 2, 2) end
    f.brand:SetWidth(HUD.BrandWidth(false))
    local y = 8
    local function put(key, gap)
        local line, size = f[key], f.sizes[key]
        try(line, 'ClearAllPoints'); line:SetPoint('TOPLEFT', 10, -y)
        local h = try(line, 'GetStringHeight')
        if type(h) ~= 'number' or h < size then h = size end
        y = y + h + (gap or 4)
    end
    put('brand', 6)
    try(f.brand, 'ClearAllPoints'); f.brand:SetPoint('TOPLEFT', HUD.BRAND_X, -8)
    if f.rule then try(f.rule, 'ClearAllPoints'); f.rule:SetPoint('TOPLEFT', 0, -y); f.rule:SetSize(width, 1); y = y + 7 end
    put('context', 4); put('state', 7)
    y = self:LayoutStats(y, width) + 3
    f.xpOn = HUD.ShowXP() and HUD.XPShown()
    if f.xpOn then f.xp:Show(); put('xp') else f.xp:Hide() end
    if f.watch and (f.watch.shownText or '') ~= '' then f.watch:Show(); put('watch') elseif f.watch then f.watch:Hide() end
    if f.farm1 then
        if f.farmShown then
            y = y + 2
            f.farm1:Show(); f.farm2:Show(); put('farm1', 2); put('farm2', 4)
        else f.farm1:Hide(); f.farm2:Hide() end
    end
    -- Hover areas follow their lines (a hidden line takes its area away).
    for _, h in ipairs(f.hovers or {}) do
        if h.line:IsShown() then h:Show() else h:Hide() end
    end
    f:SetSize(width, math.floor(y + 42 + .5))
end

-- Header buttons from the right: X, main window, Rec (the eye, the resume pictogram, R and the
-- module menu hang on Rec). y: their row's distance from the top. Old anchors are cleared first.
-- 3.12: one order in every layout: menu, R, eye, Rec, main window, X; the arrow (collapse) is
-- not in this row but at the left edge of the title row (HUD:AnchorArrow).
HUD.REC_RIGHT, HUD.REC_W = 54, 22
function HUD:AnchorHeader(y)
    local f = self.frame
    for _, b in ipairs({{f.close, 6}, {f.main, 30}, {f.rec, HUD.REC_RIGHT}}) do
        if b[1] then try(b[1], 'ClearAllPoints'); b[1]:SetPoint('TOPRIGHT', -b[2], -y) end
    end
    if f.menu and f.rec then
        try(f.menu, 'ClearAllPoints'); f.menu:SetPoint('RIGHT', f.rec, 'LEFT', -HUD.MENU_OFFSET, 0)
    end
end
-- 3.12: the arrow at the left edge of the title row in every layout (Micro: of its one line); the
-- title starts right of it (HUD.BRAND_X).
HUD.ARROW_X, HUD.ARROW_Y, HUD.ARROW_W = 6, 6, 20
HUD.BRAND_X = HUD.ARROW_X + HUD.ARROW_W + 6
function HUD:AnchorArrow(y)
    local f = self.frame
    if not f.collapse then return end
    try(f.collapse, 'ClearAllPoints'); f.collapse:SetPoint('TOPLEFT', HUD.ARROW_X, -(y or HUD.ARROW_Y))
    f.collapse:SetSize(HUD.ARROW_W, 18)
end

-- ---------------------------------------------------------------- module menu (3.7; shortcuts 3.4)
-- 3.7: the module shortcuts are no longer a row in the window. One small button with the NgcFarm
-- icon (the right end of the title row in the vertical layout; the first header button elsewhere)
-- opens a small menu beside it: a grid of the same icons (at most HUD.MENU_COLUMNS per row, as tall
-- as the icons need), NgcFarm's own Farms first, then every module that can be used now (loaded, or
-- load on demand: the click loads it), from the module registry (ns.Modules.Shortcuts): a new module
-- brings its own icon, nothing here knows one by name. Disabled or uninstalled: no icon and no hole.
-- Each icon can be hidden in Options -> Session (NgcFarmDB.hud.shortcuts[id] = false); the choice is
-- kept by id, also while the module is disabled or uninstalled, and hiding one never turns a module
-- off. With no icon left the button goes too.
-- The menu closes on a second click on the button, a click anywhere else, Escape, choosing a module,
-- and with the window (hidden, faded out, a fight). It opens towards the side with room and never
-- leaves the screen; it follows the window when the window moves or is scaled.
HUD.MENU_COLUMNS, HUD.MENU_GAP, HUD.MENU_PAD, HUD.MENU_OFFSET_Y = 4, 4, 6, 3
function HUD.MenuIconSize() return math.max(24, math.min(36, HUD.FontSize() + 17)) end
-- Kept for Options and older callers: the icon size of the menu.
function HUD.ShortcutSize() return HUD.MenuIconSize() end
function HUD.ShortcutShown(id)
    local list = settings().shortcuts
    return not (type(list) == 'table' and list[id] == false)
end
function HUD:SetShortcutShown(id, on)
    local saved = settings()
    if type(saved.shortcuts) ~= 'table' then saved.shortcuts = {} end
    if on then saved.shortcuts[id] = nil else saved.shortcuts[id] = false end
    self:ShortcutsChanged()
end
-- The icons the menu shows now, in the registry's order.
function HUD.VisibleShortcuts()
    local out = {}
    local M = ns.Modules
    if not (M and M.Shortcuts) then return out end
    for _, e in ipairs(M.Shortcuts()) do
        if (e.state == 'ready' or e.state == 'loadable') and HUD.ShortcutShown(e.id) then out[#out + 1] = e end
    end
    return out
end
-- The registry or a preference changed: the button (shown or not) and an open menu follow.
function HUD:ShortcutsChanged()
    local f = self.frame
    if not f then return end
    self:PaintMenuButton()
    self:Layout()
    local m = self.menu
    if m and m:IsShown() then
        if #HUD.VisibleShortcuts() == 0 then m:Hide() else self:RenderMenu() end
    end
end

-- Columns, rows and the menu's size for n icons: at most HUD.MENU_COLUMNS per row.
function HUD.MenuGrid(n, size)
    size = size or HUD.MenuIconSize()
    local cols = math.max(1, math.min(HUD.MENU_COLUMNS, n))
    local rows = math.max(1, math.ceil(n / cols))
    local pad, gap = HUD.MENU_PAD, HUD.MENU_GAP
    return cols, rows, pad * 2 + cols * size + (cols - 1) * gap, pad * 2 + rows * size + (rows - 1) * gap
end

-- Where the menu goes (pure: tests call it). b: the button's left / right / top / bottom, w / h:
-- the menu's size, sw / sh: the screen's, all in the same units (bottom-left origin). Below the
-- button when it fits, else above; its right edge under the button's right edge (it grows to the
-- left, into the window) when that fits, else its left edge under the button's left edge. Then held
-- inside the screen. Returns the menu's left and top, and 'down' / 'up', 'left' / 'right'.
function HUD.MenuPlacement(b, w, h, sw, sh, gap)
    gap = gap or HUD.MENU_OFFSET_Y
    local vdir
    if b.bottom - gap - h >= 0 then vdir = 'down'
    elseif b.top + gap + h <= sh then vdir = 'up'
    else vdir = (b.bottom >= sh - b.top) and 'down' or 'up' end
    local hdir
    if b.right - w >= 0 then hdir = 'left'
    elseif b.left + w <= sw then hdir = 'right'
    else hdir = (b.right >= sw - b.left) and 'left' or 'right' end
    local left = hdir == 'left' and (b.right - w) or b.left
    local top = vdir == 'down' and (b.bottom - gap) or (b.top + gap + h)
    left = math.max(0, math.min(left, sw - w))
    top = math.max(math.min(h, sh), math.min(top, sh))
    return left, top, vdir, hdir
end

-- The header button (NgcFarm icon). Gold border while the menu is open or under the cursor.
function HUD:CreateMenuButton()
    local f = self.frame
    local b = flatButton(f, nil, HUD.MENU_SIZE)
    b:SetSize(HUD.MENU_SIZE, HUD.MENU_SIZE)
    try(b, 'SetFrameLevel', (f:GetFrameLevel() or 1) + 6)    -- above the title row's drag area
    try(b, 'RegisterForClicks', 'LeftButtonUp')
    if type(b.CreateTexture) == 'function' then
        local pic = b:CreateTexture(nil, 'ARTWORK'); pic:SetPoint('TOPLEFT', 2, -2); pic:SetPoint('BOTTOMRIGHT', -2, 2)
        try(pic, 'SetTexture', HUD.MENU_ICON); try(pic, 'SetTexCoord', .06, .94, .06, .94)
        b.icon = pic
    end
    local hl = try(b, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', .85, .63, .42, .18) end
    -- A click only opens or closes the menu: no drag is registered, so it never moves the window.
    b:SetScript('OnClick', function() HUD:ToggleMenu() end)
    b:SetScript('OnEnter', function(self)
        self.hovered = true; HUD:PaintMenuButton()
        local m = HUD.menu
        if m and m:IsShown() then return end              -- the open menu has its own tooltips
        HUD.Tip(self, 'Modules', {'Open the menu of NgcFarm modules.'})
    end)
    b:SetScript('OnLeave', function(self) self.hovered = false; HUD:PaintMenuButton(); GameTooltip:Hide() end)
    f.menu = b
    return b
end
function HUD:PaintMenuButton()
    local f = self.frame
    local b = f and f.menu
    if not b then return end
    local any = #HUD.VisibleShortcuts() > 0
    if any then b:Show() else b:Hide() end
    local open = self.menu and self.menu:IsShown()
    if open or b.hovered then try(b, 'SetBackdropBorderColor', .85, .63, .42, 1)
    else try(b, 'SetBackdropBorderColor', .27, .27, .29, 1) end
    if open then try(b, 'SetBackdropColor', .16, .11, .08, 1) else try(b, 'SetBackdropColor', .13, .13, .14, 1) end
end

-- The menu frame: a child of the session window (its scale and fading), above it.
function HUD:CreateMenu()
    if self.menu then return self.menu end
    local f = self.frame
    local m = CreateFrame('Frame', 'NgcFarmModuleMenu', f, 'BackdropTemplate')
    try(m, 'SetFrameStrata', 'DIALOG'); try(m, 'SetFrameLevel', (f:GetFrameLevel() or 1) + 20); try(m, 'SetToplevel', true)
    try(m, 'SetClampedToScreen', true)
    try(m, 'EnableMouse', true)                -- a click between the icons stays in the menu
    skin(m, {.055, .055, .06, .97}, {.85, .63, .42, 1})
    m.buttons = {}
    m:Hide()
    m:SetScript('OnShow', function(self)
        pcall(self.RegisterEvent, self, 'GLOBAL_MOUSE_DOWN')
        HUD:PaintMenuButton()
    end)
    m:SetScript('OnHide', function(self)
        pcall(self.UnregisterEvent, self, 'GLOBAL_MOUSE_DOWN')
        for _, b in ipairs(self.buttons) do if b.hovered then b.hovered = false; GameTooltip:Hide() end end
        self.placed = nil
        HUD:PaintMenuButton()
    end)
    -- A click anywhere else closes it (the button's own click toggles it).
    m:SetScript('OnEvent', function(self, event)
        if event ~= 'GLOBAL_MOUSE_DOWN' then return end
        if HUD.Over(self) or HUD.Over(f.menu) then return end
        self:Hide()
    end)
    -- Follows the button: the window moved, was scaled or laid out again.
    m:SetScript('OnUpdate', function() HUD:PlaceMenu() end)
    -- Escape closes it (the game closes the frames of this list first).
    UISpecialFrames = UISpecialFrames or {}
    table.insert(UISpecialFrames, 'NgcFarmModuleMenu')
    self.menu = m
    return m
end
function HUD.Over(frame)
    if not frame then return false end
    local over = try(frame, 'IsMouseOver')
    if over == nil and type(MouseIsOver) == 'function' then over = MouseIsOver(frame) end
    return over and true or false
end

function HUD:MenuIcon(i)
    local m = self.menu
    local b = m.buttons[i]
    if b then return b end
    b = CreateFrame('Button', nil, m, 'BackdropTemplate')
    skin(b, {.1, .1, .11, 1}, {.27, .27, .29, 1})
    try(b, 'RegisterForClicks', 'LeftButtonUp')
    if type(b.CreateTexture) == 'function' then
        local pic = b:CreateTexture(nil, 'ARTWORK'); pic:SetPoint('TOPLEFT', 2, -2); pic:SetPoint('BOTTOMRIGHT', -2, 2)
        try(pic, 'SetTexCoord', .07, .93, .07, .93)
        b.icon = pic
        try(b, 'SetHighlightTexture', WHITE)
        local hl = try(b, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', .85, .63, .42, .16) end
    end
    b:SetScript('OnClick', function(self) if self.entry then HUD:ShortcutClick(self.entry.id) end end)
    b:SetScript('OnEnter', function(self)
        self.hovered = true
        try(self, 'SetBackdropBorderColor', .85, .63, .42, 1)
        if self.entry then HUD:ShortcutTooltip(self, self.entry) end
    end)
    b:SetScript('OnLeave', function(self)
        self.hovered = false
        try(self, 'SetBackdropBorderColor', .27, .27, .29, 1)
        GameTooltip:Hide()
    end)
    m.buttons[i] = b
    return b
end

-- Fills the grid from the registry and sizes the menu to it (no empty cells: the last row is shorter).
function HUD:RenderMenu()
    local m = self.menu
    if not m then return end
    local list = HUD.VisibleShortcuts()
    for i = #list + 1, #m.buttons do
        local b = m.buttons[i]
        if b.hovered then b.hovered = false; GameTooltip:Hide() end
        b.entry = nil; b:Hide()
    end
    local size, gap, pad = HUD.MenuIconSize(), HUD.MENU_GAP, HUD.MENU_PAD
    local cols, rows, w, h = HUD.MenuGrid(#list, size)
    for i, e in ipairs(list) do
        local b = self:MenuIcon(i)
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        b.entry = e
        b:SetSize(size, size)
        try(b, 'ClearAllPoints'); b:SetPoint('TOPLEFT', pad + col * (size + gap), -(pad + row * (size + gap)))
        if b.icon then
            try(b.icon, 'SetTexture', e.icon or 'Interface\\Icons\\INV_Misc_QuestionMark')
            try(b.icon, 'SetDesaturated', e.state == 'loadable')
            try(b.icon, 'SetAlpha', e.state == 'loadable' and .8 or 1)
        end
        b:Show()
        if b.hovered then self:ShortcutTooltip(b, e) end
    end
    m.cols, m.rows = cols, rows
    m:SetSize(w, h)
    m.placed = nil
    self:PlaceMenu()
end

-- Places the menu beside the button (HUD.MenuPlacement) in the window's units; again only when the
-- button, the window's scale or the menu's size changed.
function HUD:PlaceMenu()
    local m, f = self.menu, self.frame
    if not (m and f and f.menu) then return end
    local b = f.menu
    local l, r, t, bo = try(b, 'GetLeft'), try(b, 'GetRight'), try(b, 'GetTop'), try(b, 'GetBottom')
    local own = try(f, 'GetEffectiveScale') or 1
    local ui = try(UIParent, 'GetEffectiveScale') or 1
    local sw = (try(UIParent, 'GetWidth') or 0) * ui / own
    local sh = (try(UIParent, 'GetHeight') or 0) * ui / own
    local w, h = m:GetWidth(), m:GetHeight()
    if not (l and r and t and bo) or sw <= 0 or sh <= 0 then
        -- No coordinates yet (the first frame): under the button, the clamp keeps it on the screen.
        try(m, 'ClearAllPoints'); m:SetPoint('TOPRIGHT', b, 'BOTTOMRIGHT', 0, -HUD.MENU_OFFSET_Y)
        return
    end
    local key = table.concat({l, r, t, bo, sw, sh, w, h}, ',')
    if m.placed == key then return end
    m.placed = key
    local left, top, vdir, hdir = HUD.MenuPlacement({left = l, right = r, top = t, bottom = bo}, w, h, sw, sh)
    m.vdir, m.hdir = vdir, hdir
    try(m, 'ClearAllPoints'); m:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', left, top)
end

function HUD:OpenMenu()
    local f = self.frame
    if not (f and f.menu and f:IsShown()) then return end
    if #HUD.VisibleShortcuts() == 0 then return end
    local m = self:CreateMenu()
    GameTooltip:Hide()
    m:Show()
    self:RenderMenu()
    try(m, 'Raise')
    self:PaintMenuButton()
end
function HUD:CloseMenu()
    local m = self.menu
    if m and m:IsShown() then m:Hide() end
end
function HUD:ToggleMenu()
    if self.menu and self.menu:IsShown() then self:CloseMenu() else self:OpenMenu() end
end

-- Name, then its short description, what a click does and the module's own line (its context).
function HUD:ShortcutTooltip(owner, e)
    local lines = {}
    if type(e.description) == 'string' and e.description ~= '' then lines[#lines + 1] = e.description end
    lines[#lines + 1] = {'Click: ' .. e.action .. '.', note = true}
    if e.state == 'loadable' then lines[#lines + 1] = {'Loads the module on the first click.', note = true} end
    if e.Hint then
        local ok, text = pcall(e.Hint)
        if ok and type(text) == 'string' and text ~= '' then lines[#lines + 1] = text end
    end
    HUD.Tip(owner, e.label, lines)
end
-- Closes the menu, then opens the module's window through its public interface (loading it first
-- when it loads on demand). Nothing else: no mail is sent, no item deleted. A module that cannot
-- open now says why in one short chat line instead of an error.
function HUD:ShortcutClick(id)
    GameTooltip:Hide()
    self:CloseMenu()
    local M = ns.Modules
    if not (M and M.OpenShortcut) then return end
    local ok, msg = M.OpenShortcut(id)
    if not ok and msg and M.Say then M.Say(msg) end
    self:ShortcutsChanged()
end

-- ---------------------------------------------------------------- vertical collapsed layout (2.23)
-- Options -> Session -> Collapsed layout: Horizontal (the bar above) or Vertical (default since 3.10), six
-- rows: the title (the drag handle), the header buttons, GP/H (3.6), Total, Kills, TTL (only when TTL is
-- shown: the row and its room go away otherwise). Narrower and taller than the bar; its width
-- is measured once per font size (MeasureBar), so a kill or a new TTL never resizes it. Large
-- amounts use a compact form (gold only from 1,000 g, kills as 1.2M from a million); the hover
-- card over Total / Kills has the exact values. The full window is not touched.
HUD.V_MIN_WIDTH = 165       -- 3.12: the menu, R, the pictogram, the eye, Rec, main window and X in one row
HUD.COMPACT_GOLD = 10000000 -- copper: 1,000 g
-- 3.10: Vertical is the default; only an explicit 'horizontal' (chosen in Options) keeps the bar.
-- 3.11: or Micro (one line: arrow, GP/H, session time, R), only when chosen in Options.
function HUD.CollapsedLayout()
    local kind = settings().collapsedLayout
    return (kind == 'horizontal' or kind == 'micro') and kind or 'vertical'
end
function HUD.Vertical() return HUD.Collapsed() and HUD.CollapsedLayout() == 'vertical' end
function HUD.CompactMoney(copper)
    local text = money(copper)
    if type(copper) == 'number' and math.abs(copper) >= HUD.COMPACT_GOLD then text = text:match('^(%S+)') or text end
    return text
end
-- GP/H text (3.6; 3.6.1: one calculation, Session.GoldPerHour, for the panel's GP/H row, the full
-- window's Gold / h row and the hover card). The first minute of a session: 'collecting data…'
-- instead of an extrapolation; no session: '—'. format: CompactMoney (panel), StatMoney (full
-- window) or money (hover card, exact). warning: ' *' as on Total.
HUD.GPH_COLLECTING = 'collecting data…'
function HUD.GPHValue(r, warning, format)
    if not (r and r.active) then return '—' end
    local perHour = ns.Session.GoldPerHour(r)
    if not perHour then return HUD.GPH_COLLECTING end
    perHour = perHour < 0 and -math.floor(-perHour) or math.floor(perHour)
    return (format or HUD.CompactMoney)(perHour) .. (warning and ' *' or '')
end
-- The hover card's note under GP/H: what the number is.
function HUD.GPHNote()
    local P = ns.Prices
    local source = P and P.Source and P.SOURCE_NAMES and P.SOURCE_NAMES[P.Source()] or 'the chosen price source'
    return 'GP/H = Total / session time. Loot at ' .. source .. ' prices: an estimate, not necessarily gold earned.'
end
-- Idle / auto-paused for the status word: a passive session is only marked idle (3.6.1), any
-- other session is auto-paused.
function HUD.Idle(r, current)
    if not (r and current) then return false end
    if r.passive then return (current.idle or (r.paused and current.autoPaused)) and true or false end
    return (r.paused and current.autoPaused) and true or false
end
function HUD.CompactCount(n)
    n = math.floor(tonumber(n) or 0)
    if n >= 1000000 then return string.format('%.1fM', math.floor(n / 100000) / 10) end
    return thousands(n)
end
-- 3.8: the kills row of the vertical panel: Kills: [skull] 125 · 340 k/h (3.8.1: label back). The skull is the game's own raid
-- target marker (cell 8 of the 4x4 sheet Interface\TargetingFrame\UI-RaidTargetingIcons, 256 px,
-- 64 px cells), as tall as the row's font. k/h from Session.KillsPerHour (the same session time as
-- GP/H): '—' for the first minute and without a session, then a whole number.
HUD.SKULL_TEXTURE = 'Interface\\TargetingFrame\\UI-RaidTargetingIcons'
HUD.SKULL_COORDS = '256:256:192:256:64:128'
HUD.SKULL_Y = 0             -- vertical offset of the icon against the text
function HUD.SkullIcon(size)
    size = math.max(8, math.floor(tonumber(size) or 12))
    return string.format('|T%s:%d:%d:0:%d:%s|t', HUD.SKULL_TEXTURE, size, size, HUD.SKULL_Y, HUD.SKULL_COORDS)
end
function HUD.KPHValue(r)
    if not (r and r.active) then return '—' end
    local kph = ns.Session.KillsPerHour(r)
    if not kph then return '—' end
    return thousands(math.floor(math.max(0, kph) + .5))
end
HUD.KILLS_SEP = '  |cff6f6f74·|r  '
HUD.KILLS_LABEL = '|cffd9a06bKills:|r '      -- 3.8.1: the label is back, before the skull
function HUD.KillsRow(r, size)
    return HUD.KILLS_LABEL .. HUD.SkullIcon(size) .. ' ' .. HUD.CompactCount(r and r.kills) .. HUD.KILLS_SEP .. HUD.KPHValue(r) .. ' |cffd9a06bk/h|r'
end
-- Widest kills row for MeasureBar: a six-digit kill count and a five-digit k/h (the icon is
-- measured as its own width plus a gap, where the client leaves textures out of the width).
function HUD.KillsRowWidth(width, size)
    local text = width(HUD.KILLS_LABEL .. ' 888,888' .. HUD.KILLS_SEP .. '88,888 |cffd9a06bk/h|r') or 0
    return text + math.floor(tonumber(size) or 12) + 6
end
-- Tooltip of the kills row only (the hover card stays over GP/H and Total).
HUD.KILLS_TIP = 'Kills'
function HUD:KillsTooltip(owner, r)
    r = r or ns.Session.GetReport()
    local kph, seconds = ns.Session.KillsPerHour(r)
    local lines = {thousands(r.kills or 0) .. ' this session  ·  ' .. HUD.KPHValue(r) .. ' k/h'}
    if r.active then
        if not kph then lines[#lines + 1] = {'k/h after the first minute.', note = true} end
        lines[#lines + 1] = {'Session time: ' .. elapsed(seconds) .. (r.passive and ' (idle included)' or ''), note = true, more = true}
    end
    HUD.Tip(owner, HUD.KILLS_TIP, lines)
end

function HUD:LayoutVertical(ttl)
    local f = self.frame
    local s = f.sizes
    local width = math.max(HUD.V_MIN_WIDTH, f.vWidth or HUD.V_MIN_WIDTH)
    -- Row 1: the title with the live grade and the mode tag; the whole row drags the window.
    -- 3.12: the arrow at the left of this row (as in every layout); the module menu button is the
    -- first of the header buttons in row 2.
    self:AnchorArrow()
    try(f.brand, 'ClearAllPoints'); f.brand:SetPoint('TOPLEFT', HUD.BRAND_X, -9); f.brand:SetWidth(width - HUD.BRAND_X - 10)
    local y = 9 + math.max(s.brand, 14) + 6
    if f.head then try(f.head, 'ClearAllPoints'); f.head:SetPoint('TOPLEFT', HUD.BRAND_X - 4, -1); f.head:SetSize(width - HUD.BRAND_X + 2, y - 2) end
    -- Row 2: the header buttons, same order and conditions as ever.
    self:AnchorHeader(y)
    y = y + 18 + 8
    local top = y
    local function row(line)
        try(line, 'ClearAllPoints'); line:SetPoint('TOPLEFT', 10, -y); line:SetWidth(width - 20)
        y = y + s.bar + HUD.V_GAP
    end
    -- Rows 3 to 5: GP/H (3.6), Total and Kills; their hover card (exact values, Gold/h) and drag area.
    -- 3.8: the hover card over GP/H and Total; the kills row has its own tooltip (killsHit).
    row(f.vgph); row(f.vtotal)
    try(f.barHit, 'ClearAllPoints'); f.barHit:SetPoint('TOPLEFT', 6, -(top - 3))
    f.barHit:SetSize(width - 12, y - top)
    local killsTop = y
    row(f.vkills)
    if f.killsHit then
        try(f.killsHit, 'ClearAllPoints'); f.killsHit:SetPoint('TOPLEFT', 6, -(killsTop - 3))
        f.killsHit:SetSize(width - 12, y - killsTop)
    end
    -- Row 6: TTL with its own tooltip (XP/h), or nothing at all.
    if f.ttlOn then
        try(f.ttl, 'ClearAllPoints'); f.ttl:SetPoint('TOPLEFT', 10, -y); try(f.ttl, 'SetJustifyH', 'LEFT')
        self:SetTTLText(ttl)
        f.ttl:Show(); f.ttlHit:Show()
        y = y + s.bar + HUD.V_GAP
    end
    f:SetSize(width, math.floor(y - HUD.V_GAP + 10 + .5))
    if f.accent then f.accent:SetSize(width - 2, 2) end
end
HUD.V_GAP = 5               -- between the value rows

-- ---------------------------------------------------------------- Micro (3.11)
-- Options -> Session -> Collapsed layout: Micro. The collapsed window is one line:
--   [arrow]  GP/H 1,234g 56s   1:23:45  [R]
-- the arrow (the collapse button: full window <-> Micro, the session is not touched), GP/H
-- (Session.GoldPerHour, the same number as the GP/H row and Gold / h; gold and silver, copper
-- only under 1 g, gold only from 1,000 g; '—' without a session and for the first minute), the session time (r.elapsed,
-- as on the full window's status line) and R (the full window's Reset: a passive session asks
-- first). The title, the other header buttons, every other statistic and the warnings are hidden;
-- the full window and the other layouts are not touched. Widths are measured once per font size
-- (MeasureBar), so nothing moves or overlaps when a value changes. Hovering GP/H or the time shows
-- the session hover card; the whole line drags the window; the small grip scales it.
HUD.MICRO_GPH_LABEL = '|cffd9a06bGP/H|r '
HUD.MICRO_PAD, HUD.MICRO_GAP, HUD.MICRO_RIGHT, HUD.MICRO_BUTTON = 6, 10, 12, 18
HUD.MICRO_HIDDEN = {'brand', 'head', 'main', 'eye', 'rec', 'resume', 'passiveReset', 'bar', 'ttl', 'ttlHit',
    'vgph', 'vtotal', 'vkills', 'killsHit'}
function HUD.Micro() return HUD.Collapsed() and HUD.CollapsedLayout() == 'micro' end
-- Gold and silver from 1 g (no copper), gold only from 1,000 g (as CompactMoney), the usual form below 1 g.
function HUD.MicroMoney(copper)
    if type(copper) == 'number' and copper == copper and math.abs(copper) >= HUD.COMPACT_GOLD then return HUD.CompactMoney(copper) end
    if type(copper) == 'number' and copper == copper and math.abs(copper) >= 10000 then
        local text = money(copper < 0 and -math.floor(-copper / 100) * 100 or math.floor(copper / 100) * 100)
        return text:match('^(%S+ %S+)') or text
    end
    return money(copper)
end
function HUD.MicroGPH(r, warning)
    local perHour = r and r.active and ns.Session.GoldPerHour(r)
    if not perHour then return '—' end
    return HUD.MicroMoney(perHour) .. (warning and ' *' or '')
end
function HUD:LayoutMicro()
    local f = self.frame
    local s = f.sizes
    f.microActive = true
    for _, key in ipairs(HUD.MICRO_HIDDEN) do
        local o = f[key]
        if o then
            if o.hovered then o.hovered = false; GameTooltip:Hide() end
            o:Hide()
        end
    end
    local b = HUD.MICRO_BUTTON
    local size = math.max(s.microGPH, s.microTime)
    local h = math.max(b, size) + 10
    local bt = -math.floor((h - b) / 2 + .5)
    local tt = -math.floor((h - size) / 2 + .5)
    local x = HUD.ARROW_X
    self:AnchorArrow(-bt); f.collapse:Show()
    x = HUD.BRAND_X + 2
    local gphX, gphW, timeW = x, f.microGPHWidth or 110, f.microTimeWidth or 50
    try(f.microGPH, 'ClearAllPoints'); f.microGPH:SetPoint('TOPLEFT', x, tt); f.microGPH:SetWidth(gphW); f.microGPH:Show()
    x = x + gphW + HUD.MICRO_GAP
    try(f.microTime, 'ClearAllPoints'); f.microTime:SetPoint('TOPLEFT', x, tt); f.microTime:SetWidth(timeW); f.microTime:Show()
    x = x + timeW + HUD.MICRO_GAP
    local resetX = x
    -- 3.13: the module menu button (the NgcFarm icon) first of the buttons on the right, as in every
    -- layout: menu, R, X. No icon to show: no button and no room kept.
    if f.menu then
        self:PaintMenuButton()
        if f.menu:IsShown() then
            try(f.menu, 'ClearAllPoints'); f.menu:SetPoint('TOPLEFT', x, -math.floor((h - HUD.MENU_SIZE) / 2 + .5))
            x = x + HUD.MENU_SIZE + 3
        end
    end
    try(f.microReset, 'ClearAllPoints'); f.microReset:SetPoint('TOPLEFT', x, bt); f.microReset:SetSize(b, b); f.microReset:Show()
    -- 3.12: X (hide the window, as everywhere) right of R.
    x = x + b + 3
    try(f.close, 'ClearAllPoints'); f.close:SetPoint('TOPLEFT', x, bt); f.close:SetSize(20, b); f.close:Show()
    local width = x + 20 + HUD.MICRO_RIGHT
    -- The hover card over GP/H and the time (dragging there moves the window too). 3.12.1: it ends
    -- before the buttons - it covered R and X in 3.12.0, so a click on R never reached the button.
    try(f.barHit, 'ClearAllPoints'); f.barHit:SetPoint('TOPLEFT', gphX - 4, -3)
    f.barHit:SetSize(resetX - HUD.MICRO_GAP + 4 - (gphX - 4), h - 6); f.barHit:Show()
    f:SetSize(width, h)
    if f.accent then f.accent:SetSize(width - 2, 2) end
end
-- Back from Micro (any other layout): its own elements go, the hidden ones come back.
function HUD:LeaveMicro()
    local f = self.frame
    if not f.microActive then return end
    f.microActive = nil
    for _, key in ipairs({'microGPH', 'microTime', 'microReset'}) do
        local o = f[key]
        if o then
            if o.hovered then o.hovered = false; GameTooltip:Hide() end
            o:Hide()
        end
    end
    for _, key in ipairs({'brand', 'head', 'close', 'main', 'eye'}) do if f[key] then f[key]:Show() end end
    if f.collapse then f.collapse:Show() end
    if f.close then f.close:SetSize(20, 18) end
    if f.menu then self:PaintMenuButton() end
end

-- Switching keeps the top-left corner (within the screen: the window is clamped to it), the
-- buttons and their handlers, the session and its statistics. Changes nothing else: a window
-- closed or hidden by a fight stays as it is.
function HUD:SetCollapsedLayout(kind)
    kind = (kind == 'vertical' or kind == 'micro') and kind or 'horizontal'
    local saved = settings()
    local changed = HUD.CollapsedLayout() ~= kind
    saved.collapsedLayout = kind
    local f = self.frame
    if not f or not changed then return end
    local left, top = try(f, 'GetLeft'), try(f, 'GetTop')
    if f.barHit then f.barHit.hovered = false end
    if f.ttlHit then f.ttlHit.hovered = false end
    if f.killsHit then f.killsHit.hovered = false end
    if f.microReset then f.microReset.hovered = false end
    GameTooltip:Hide()
    self:Layout(); self:Refresh()
    if HUD.Collapsed() and left and top then
        try(f, 'ClearAllPoints'); f:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', left, top)
        savePosition(f)
    end
end

-- Collapsed: the window shrinks to one bar with the total; hover it for the details.
-- 2.22: 19 px wider than before for the eye (3 + 16 px), so R, the pictogram and the title keep
-- their places from the left edge.
HUD.EYE_WIDTH = 16
-- 3.7: 21 px wider again for the module menu button (3 + 18 px), left of R's spot.
HUD.MENU_SIZE = 18
HUD.MENU_ROOM = HUD.MENU_SIZE + 3
HUD.WIDTH = 250 + 3 + HUD.EYE_WIDTH + HUD.MENU_ROOM     -- the full window
HUD.BAR_WIDTH = HUD.WIDTH   -- collapsed: title + buttons, then total and kills
-- The title never runs under the header buttons. 3.7: the module menu button starts at 86 px
-- (collapsed at 114 px), where R used to start; it is always there, so R shown or not changes nothing.
function HUD.BrandWidth(collapsed)
    if collapsed then return 100 end
    return 74
end
function HUD.Collapsed() return settings().collapsed == true end

-- ---------------------------------------------------------------- the arrow's cycle (3.12)
-- The arrow steps through the window's sizes: Full window -> Vertical -> Horizontal -> Micro ->
-- Full window (click), right-click goes one step back. Options -> Session -> "Arrow cycles through"
-- leaves layouts out (NgcFarmDB.hud.cycle[kind] = false; all in by default, at least one stays).
-- A step keeps the window's top-left corner and touches neither the session nor its statistics.
HUD.CYCLE_ORDER = {'vertical', 'horizontal', 'micro'}
HUD.VIEW_NAMES = {full = 'Full window', vertical = 'Vertical', horizontal = 'Horizontal', micro = 'Micro'}
function HUD.CycleOn(kind)
    local c = settings().cycle
    return not (type(c) == 'table' and c[kind] == false)
end
function HUD.CycleList()
    local out = {'full'}
    for _, kind in ipairs(HUD.CYCLE_ORDER) do if HUD.CycleOn(kind) then out[#out + 1] = kind end end
    return out
end
-- Leaving out the last layout is refused (the arrow would have nowhere to go). Returns ok.
function HUD:SetCycleOn(kind, on)
    local known = false
    for _, k in ipairs(HUD.CYCLE_ORDER) do if k == kind then known = true end end
    if not known then return false end
    local saved = settings()
    if not on and #HUD.CycleList() <= 2 and HUD.CycleOn(kind) then return false end
    if type(saved.cycle) ~= 'table' then saved.cycle = {} end
    if on then saved.cycle[kind] = nil else saved.cycle[kind] = false end
    if not next(saved.cycle) then saved.cycle = nil end
    return true
end
function HUD.View() return HUD.Collapsed() and HUD.CollapsedLayout() or 'full' end
-- The next (dir 1) or previous (dir -1) view from the current one, by the fixed order; a current
-- layout that was left out still steps to its neighbours.
function HUD.NextView(dir)
    dir = dir == -1 and -1 or 1
    local all = {'full', 'vertical', 'horizontal', 'micro'}
    local at = 1
    for i, v in ipairs(all) do if v == HUD.View() then at = i end end
    for step = 1, #all do
        local v = all[((at - 1 + dir * step) % #all) + 1]
        if v == 'full' or HUD.CycleOn(v) then return v end
    end
    return 'full'
end
function HUD:StepView(dir)
    local view = HUD.NextView(dir)
    local saved = settings()
    local f = self.frame
    local left, top = f and try(f, 'GetLeft'), f and try(f, 'GetTop')
    if view == 'full' then saved.collapsed = false else saved.collapsedLayout = view; saved.collapsed = true end
    if f then
        for _, key in ipairs({'barHit', 'ttlHit', 'killsHit', 'microReset'}) do if f[key] then f[key].hovered = false end end
        GameTooltip:Hide()
        self:Layout(); self:Refresh()
        if left and top then
            try(f, 'ClearAllPoints'); f:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', left, top)
            savePosition(f)
        end
    end
    return view
end
function HUD:ArrowTooltip(owner)
    HUD.Tip(owner, HUD.VIEW_NAMES[HUD.View()], {'Click: ' .. HUD.VIEW_NAMES[HUD.NextView(1)] .. '.',
        'Right-click: ' .. HUD.VIEW_NAMES[HUD.NextView(-1)] .. '.'})
end
function HUD:SetCollapsed(on)
    settings().collapsed = on and true or false
    GameTooltip:Hide()
    self:Layout(); self:Refresh()
end

-- Total only (Settings -> Session window): no Items / Coins / Loot breakdown.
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

-- ---------------------------------------------------------------- statistics (full window, 2.24)
-- The full window's statistics as rows: the name on the left, then two right-aligned columns,
-- pieces and value (each its own font string with a fixed width, so nothing is lined up with
-- spaces and a changing number moves nothing). A narrow last column holds the * of an
-- incomplete value, so a value never shifts when it appears.
--   Kills         qualifying kills (Tracker.SessionKills)
--   Items         pieces looted, stack quantities included (report.itemCount)
--   Coins         coins looted this session (report.coins, not the purse)
--   Loot          estimated value of every looted item (report.itemValue)
--     Poor .. Legendary   pieces and value by the game's item quality (report.qualities);
--                         another quality gets a row of its own once it is looted
--   Gold / h      report.perHour       (after a thin line)
--   Total         coins + loot (report.total), a size larger
-- Options: Total only (Kills, Gold / h and Total only; it wins) and Show loot quality breakdown
-- (on by default; off hides only the quality rows). The collapsed window is not touched.
HUD.QUALITY_NAMES = {[0] = 'Poor', [1] = 'Common', [2] = 'Uncommon', [3] = 'Rare', [4] = 'Epic', [5] = 'Legendary'}
-- The game's colours (ITEM_QUALITY_COLORS) where the client has them, these otherwise.
HUD.QUALITY_HEX = {[0] = '9d9d9d', [1] = 'ffffff', [2] = '1eff00', [3] = '0070dd', [4] = 'a335ee', [5] = 'ff8000',
    [6] = 'e6cc80', [7] = '00ccff', [8] = '00ccff'}
HUD.BASIC_QUALITIES = {0, 1, 2, 3, 4, 5}           -- always shown (zero too): the rows never jump
HUD.STAT_GAP, HUD.STAT_INDENT, HUD.STAT_ROW_GAP = 8, 10, 2
HUD.STAT_MARK = ' |cffffc470*|r'
HUD.STAT_ZERO = '|cff6f6f74'
HUD.STAT_GOLD_ONLY = 100000000      -- copper: from 10,000 g a value shows gold only (narrower)
HUD.STAT_TIPS = {
    kills = {'Kills', 'Kills counted for this session.'},
    items = {'Items', 'Total items looted, including stack quantities.'},
    coins = {'Coins', 'Gold collected during this session.'},
    loot = {'Loot', 'Estimated value of every looted item, Skinning included.'},
    perHour = {'Gold / hour', 'Total / session time, from the second minute. Loot value is an estimate.'},
    total = {'Total', 'Coins + estimated loot value.'},
}
HUD.STAT_BASE = {
    {key = 'kills', name = 'Kills'}, {key = 'items', name = 'Items'}, {key = 'coins', name = 'Coins'}, {key = 'loot', name = 'Loot'},
    {key = 'perHour', name = 'Gold / h', rule = true}, {key = 'total', name = 'Total', big = true},
}

function HUD.ShowQuality() return settings().showQuality ~= false end
function HUD:SetShowQuality(on)
    settings().showQuality = on and true or false
    if self.frame then self:Layout(); self:Refresh() end
end

function HUD.QualityName(q)
    local global = type(q) == 'number' and _G['ITEM_QUALITY' .. q .. '_DESC']
    return HUD.QUALITY_NAMES[q] or (type(global) == 'string' and global ~= '' and global) or ('Quality ' .. tostring(q))
end
function HUD.QualityHex(q)
    local c = type(ITEM_QUALITY_COLORS) == 'table' and ITEM_QUALITY_COLORS[q]
    if type(c) == 'table' and type(c.r) == 'number' and type(c.g) == 'number' and type(c.b) == 'number' then
        local function byte(v) return math.max(0, math.min(255, math.floor(v * 255 + .5))) end
        return string.format('%02x%02x%02x', byte(c.r), byte(c.g), byte(c.b))
    end
    return HUD.QUALITY_HEX[q] or 'c8c8c8'
end
-- A value in the NgcFarm money format; gold only from 10,000 g so it keeps to its column.
function HUD.StatMoney(copper)
    copper = tonumber(copper) or 0
    if math.abs(copper) >= HUD.STAT_GOLD_ONLY then return HUD.CompactMoney(copper) end
    return money(copper)
end

function HUD:StyleStatRow(row)
    local f = self.frame
    local font = STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF'
    local size = f.sizes and (row.big and f.sizes.statTotal or f.sizes.stat) or 11
    for _, key in ipairs({'name', 'count', 'value', 'mark'}) do
        try(row[key], 'SetFont', font, size); try(row[key], 'SetWordWrap', false)
    end
end

local function statRow(f, spec)
    local row = {key = spec.key, indent = spec.indent, rule = spec.rule, big = spec.big, quality = spec.quality, counted = spec.quality ~= nil}
    for _, key in ipairs({'name', 'count', 'value', 'mark'}) do
        local fs = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
        try(fs, 'SetJustifyH', key == 'name' and 'LEFT' or 'RIGHT'); try(fs, 'SetWordWrap', false)
        fs:Hide()
        row[key] = fs
    end
    if spec.quality ~= nil then
        row.name:SetText('|cff' .. HUD.QualityHex(spec.quality) .. HUD.QualityName(spec.quality) .. '|r')
    else
        row.name:SetText(spec.name)
    end
    row.name:SetTextColor(.75, .75, .77)
    row.count:SetTextColor(.85, .85, .87); row.value:SetTextColor(.96, .96, .96)
    if spec.big then row.name:SetTextColor(.85, .63, .42); row.value:SetTextColor(1, .86, .53) end
    if spec.key == 'perHour' then row.value:SetTextColor(1, .86, .53) end
    -- Its tooltip and drag area: the whole row.
    local hit = CreateFrame('Frame', nil, f)
    hit.line, hit.key = row.name, 'stat_' .. spec.key
    HUD.Draggable(hit, f)
    hit:SetScript('OnEnter', function(self) HUD:StatTooltip(self, row) end)
    hit:SetScript('OnLeave', function() GameTooltip:Hide() end)
    hit:Hide()
    row.hit = hit
    return row
end

function HUD:CreateStats()
    local f = self.frame
    f.statRows, f.statOrderKeys = {}, {}
    local function add(spec)
        f.statRows[spec.key] = statRow(f, spec)
        f.statOrderKeys[#f.statOrderKeys + 1] = spec.key
    end
    for _, spec in ipairs(HUD.STAT_BASE) do add(spec) end
    for _, q in ipairs(HUD.BASIC_QUALITIES) do add({key = 'q' .. q, quality = q, indent = true}) end
    -- The thin line above Gold / h.
    if type(f.CreateTexture) == 'function' then
        f.statRule = f:CreateTexture(nil, 'ARTWORK'); f.statRule:SetColorTexture(.2, .2, .22, 1); f.statRule:Hide()
    end
    f.statMeasure = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormal'); try(f.statMeasure, 'SetWordWrap', false); f.statMeasure:Hide()
end

-- The row of another quality (Artifact, Heirloom, ...), made the first time one is looted.
function HUD:QualityRow(q)
    local f = self.frame
    local key = 'q' .. q
    if f.statRows[key] then return f.statRows[key] end
    local row = statRow(f, {key = key, quality = q, indent = true})
    f.statRows[key] = row
    f.statOrderKeys[#f.statOrderKeys + 1] = key
    self:StyleStatRow(row)
    if f.hovers then f.hovers[#f.hovers + 1] = row.hit end
    if f.mouseRegions then f.mouseRegions[#f.mouseRegions + 1] = row.hit end
    if f.mouseTaken == false then try(row.hit, 'EnableMouse', false) end     -- faded out (Show on mouseover)
    return row
end

-- The rows shown now, in order (Total only and the quality switch decide; other qualities only
-- once looted).
function HUD:StatOrder(r)
    local f = self.frame
    local rows = f.statRows
    local list = {rows.kills}
    if not HUD.TotalOnly() then
        list[#list + 1] = rows.items; list[#list + 1] = rows.coins; list[#list + 1] = rows.loot
        if HUD.ShowQuality() then
            for _, q in ipairs(HUD.BASIC_QUALITIES) do list[#list + 1] = rows['q' .. q] end
            local other = {}
            for q, entry in pairs(type(r.qualities) == 'table' and r.qualities or {}) do
                if type(q) == 'number' and not HUD.QUALITY_NAMES[q] and type(entry) == 'table' and (entry.count or 0) > 0 then other[#other + 1] = q end
            end
            table.sort(other)
            for _, q in ipairs(other) do list[#list + 1] = self:QualityRow(q) end
        end
    end
    list[#list + 1] = rows.perHour; list[#list + 1] = rows.total
    return list
end
local function orderKey(list)
    local keys = {}
    for i, row in ipairs(list) do keys[i] = row.key end
    return table.concat(keys, ',')
end

-- New texts for the rows shown; true when the rows themselves changed (a layout is needed).
function HUD:SetStatTexts(r)
    local f = self.frame
    local list = self:StatOrder(r)
    local function put(fs, text) if fs.shownText ~= text then fs:SetText(text); fs.shownText = text end end
    local incomplete = (r.unknown or 0) > 0 or (r.stale or 0) > 0
    local plain = {
        kills = {thousands(r.kills)}, items = {thousands(r.itemCount)}, coins = {HUD.StatMoney(r.coins)},
        loot = {HUD.StatMoney(r.itemValue), incomplete},
        perHour = {HUD.GPHValue(r, false, HUD.StatMoney), incomplete and r.perHourReady}, total = {HUD.StatMoney(r.total), incomplete},
    }
    for _, row in ipairs(list) do
        if row.quality ~= nil then
            local q = type(r.qualities) == 'table' and r.qualities[row.quality] or nil
            local n, value, unknown = q and q.count or 0, q and q.value or 0, q and q.unknown or 0
            local dim = n == 0 and HUD.STAT_ZERO or ''
            put(row.count, dim .. thousands(n) .. (dim ~= '' and '|r' or ''))
            put(row.value, dim .. HUD.StatMoney(value) .. (dim ~= '' and '|r' or ''))
            put(row.mark, unknown > 0 and HUD.STAT_MARK or '')
        else
            local t = plain[row.key] or {''}
            put(row.value, t[1]); put(row.mark, t[2] and HUD.STAT_MARK or '')
        end
    end
    return orderKey(list) ~= f.statKey
end

function HUD:HideStats()
    local f = self.frame
    for _, row in pairs(f.statRows or {}) do
        row.name:Hide(); row.count:Hide(); row.value:Hide(); row.mark:Hide(); row.hit:Hide()
    end
    if f.statRule then f.statRule:Hide() end
    f.statKey = nil
end

-- Column widths for this font size, from typical widest texts (never the live values): the
-- longest name with its indent, 888,888 pieces, 9,999g 99s 99c (wider values show gold only)
-- and the *. The full window widens only when a large font needs it.
function HUD:MeasureStats()
    local f = self.frame
    if not f or not f.sizes or not f.statMeasure then return end
    local m, font = f.statMeasure, STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF'
    local s, big = f.sizes.stat, f.sizes.statTotal
    local function width(text, size, fallback)
        try(m, 'SetFont', font, size); m:SetText(text)
        return textWidth(m) or fallback
    end
    local indented = 0
    for _, name in ipairs({'Legendary', 'Uncommon', 'Heirloom', 'Artifact'}) do
        indented = math.max(indented, width(name, s, s * 5.2))
    end
    local name = math.max(HUD.STAT_INDENT + indented, width('Gold / h', s, s * 4.5), width('Total', big, big * 3))
    local count = width('888,888', s, s * 4)
    -- The value column of the quality rows; Total's larger value may also use the pieces column
    -- (no pieces on that row).
    local value = math.max(width(money(99999999), s, s * 9), width(money(99999999), big, big * 9) - count - HUD.STAT_GAP)
    local mark = width('*', big, big * .6) + 3
    f.statGeom = {name = math.ceil(name), count = math.ceil(count), value = math.ceil(value), mark = math.ceil(mark)}
    local g = f.statGeom
    f.fullWidth = math.max(HUD.WIDTH, math.ceil(10 + g.name + HUD.STAT_GAP + g.count + HUD.STAT_GAP + g.value + g.mark + 10))
    m:SetText('')
    try(m, 'SetFont', font, s)
end

-- Places the rows from y (the distance from the top); returns the y below them.
function HUD:LayoutStats(y, width)
    local f = self.frame
    if not f.statRows then return y end
    if not f.statGeom then self:MeasureStats() end
    local g, s = f.statGeom or {name = 70, count = 44, value = 108, mark = 10}, f.sizes
    local r = f.report or ns.Session.GetReport()
    local list = self:StatOrder(r)
    local shown = {}
    for _, row in ipairs(list) do shown[row] = true end
    for _, row in pairs(f.statRows) do
        if not shown[row] then row.name:Hide(); row.count:Hide(); row.value:Hide(); row.mark:Hide(); row.hit:Hide() end
    end
    if f.statRule then f.statRule:Hide() end
    for _, row in ipairs(list) do
        if row.rule then
            y = y + 3
            if f.statRule then
                try(f.statRule, 'ClearAllPoints'); f.statRule:SetPoint('TOPLEFT', 10, -y); f.statRule:SetSize(width - 20, 1); f.statRule:Show()
            end
            y = y + 5
        end
        local size = row.big and s.statTotal or s.stat
        local indent = row.indent and HUD.STAT_INDENT or 0
        local function place(fs, point, x, w)
            try(fs, 'ClearAllPoints'); fs:SetPoint(point, x, -y); fs:SetWidth(w); fs:Show()
        end
        place(row.name, 'TOPLEFT', 10 + indent, g.name - indent)
        place(row.mark, 'TOPRIGHT', -10, g.mark)
        if row.counted then
            place(row.value, 'TOPRIGHT', -(10 + g.mark), g.value)
            place(row.count, 'TOPRIGHT', -(10 + g.mark + g.value + HUD.STAT_GAP), g.count)
        else
            -- No pieces: the value may use that column too (same right edge).
            place(row.value, 'TOPRIGHT', -(10 + g.mark), g.value + HUD.STAT_GAP + g.count)
            row.count:Hide()
        end
        try(row.hit, 'ClearAllPoints'); row.hit:SetPoint('TOPLEFT', 6, -(y - 1)); row.hit:SetSize(width - 12, size + HUD.STAT_ROW_GAP)
        y = y + size + HUD.STAT_ROW_GAP
    end
    f.statKey = orderKey(list)
    return y
end

-- One short tooltip per row; missing prices only when there are some.
function HUD:StatTooltip(owner, row)
    local r = ns.Session.GetReport()
    if row.quality ~= nil then
        local q = type(r.qualities) == 'table' and r.qualities[row.quality] or nil
        local n, value, unknown = q and q.count or 0, q and q.value or 0, q and q.unknown or 0
        local lines = {thousands(n) .. ' ' .. (n == 1 and 'item' or 'items') .. ' • ' .. money(value)}
        if unknown > 0 then lines[2] = {'* ' .. unknown .. ' without a price ' .. (unknown == 1 and 'adds' or 'add') .. ' nothing.', warn = true} end
        return HUD.Tip(owner, '|cff' .. HUD.QualityHex(row.quality) .. HUD.QualityName(row.quality) .. '|r', lines)
    end
    local t = HUD.STAT_TIPS[row.key]
    if not t then return end
    local lines = {t[2]}
    if row.key == 'loot' or row.key == 'perHour' or row.key == 'total' then HUD.PriceWarnings(r, lines) end
    HUD.Tip(owner, t[1], lines)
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

-- ---------------------------------------------------------------- tooltips
-- Title + one or two short sentences. Colours: the title, plain text, a warning.
HUD.TIP_TEXT, HUD.TIP_WARN, HUD.TIP_NOTE = {1, 1, 1}, {1, .77, .44}, {.7, .7, .72}
HUD.HEAD_WIDTH = 82             -- the header's hover area: left of the R / eye / resume / Rec buttons
-- Header from the right: X, main window, collapse, Rec, then (2.22) the eye 3 px left of Rec,
-- the resume pictogram's spot left of the eye and R left of that. Each is anchored to Rec.
HUD.RESUME_OFFSET = 3 + HUD.EYE_WIDTH + 3                     -- 22: the pictogram, left of the eye
HUD.R_OFFSET = HUD.RESUME_OFFSET + 14 + 3                      -- 39: R, left of the pictogram's spot
HUD.MENU_OFFSET = HUD.R_OFFSET + 16 + 3                        -- 58: the module menu (3.7), left of R's spot
-- 3.10: a line {text, more = true} is a detail: shown while Shift is held, otherwise one grey
-- "Shift: details" line stands for all of them. Pressing / releasing Shift redraws the tooltip.
HUD.SHIFT_HINT = 'Shift: details'
function HUD.ShiftDown() return type(IsShiftKeyDown) == 'function' and IsShiftKeyDown() and true or false end
function HUD.Tip(owner, title, lines)
    GameTooltip:SetOwner(owner, 'ANCHOR_RIGHT')
    GameTooltip:SetText(title)
    local shift, hidden = HUD.ShiftDown(), false
    for _, line in ipairs(lines or {}) do
        local text, color = line, HUD.TIP_TEXT
        if type(line) == 'table' then text, color = line[1], line.warn and HUD.TIP_WARN or line.note and HUD.TIP_NOTE or HUD.TIP_TEXT end
        if type(line) == 'table' and line.more and not shift then hidden = true
        else GameTooltip:AddLine(text, color[1], color[2], color[3], true) end
    end
    if hidden then GameTooltip:AddLine(HUD.SHIFT_HINT, HUD.TIP_NOTE[1], HUD.TIP_NOTE[2], HUD.TIP_NOTE[3]) end
    ns.lastTip = hidden and {owner, function() HUD.Tip(owner, title, lines) end} or nil
    GameTooltip:Show()
end
-- Shift pressed or released over a tooltip with details: the same tooltip again.
function HUD:ModifierChanged()
    local f = self.frame
    if f and f.barHit and f.barHit.hovered then return self:ShowDetails(f.barHit) end
    local t = ns.lastTip
    if t and type(GameTooltip.IsOwned) == 'function' and GameTooltip:IsOwned(t[1]) then
        if t[1] == (f and f.killsHit) then return self:KillsTooltip(t[1]) end
        t[2]()
    end
end
local function plural(n, word) return n .. ' ' .. word .. (n == 1 and '' or 's') end
-- Missing / outdated prices: only when there are some. 2.24: items whose item data is still
-- loading are named apart from items that have no price.
function HUD.PriceWarnings(r, lines)
    local pending = math.min(r.pending or 0, r.unknown or 0)
    local unpriced = (r.unknown or 0) - pending
    if pending > 0 then lines[#lines + 1] = {'* ' .. plural(pending, 'item') .. ' still loading item data.', warn = true} end
    if unpriced > 0 then lines[#lines + 1] = {'* ' .. plural(unpriced, 'item') .. ' without a price ' .. (unpriced == 1 and 'adds' or 'add') .. ' nothing.', warn = true} end
    if (r.stale or 0) > 0 then lines[#lines + 1] = {'* ' .. plural(r.stale, 'item') .. ' with an outdated AH price.', warn = true} end
    return lines
end
-- Mouse-enabled children block the window's own drag: they move it too.
function HUD.Draggable(area, f)
    area:EnableMouse(true); area:RegisterForDrag('LeftButton')
    area:SetScript('OnDragStart', function() startMove(f) end)
    area:SetScript('OnDragStop', function() stopMove(f) end)
end
-- A hover area over one text line (same size as the line, follows it in Layout).
function HUD.HoverArea(f, line, onEnter)
    local h = CreateFrame('Frame', nil, f)
    h.line = line
    h:SetPoint('TOPLEFT', line, 'TOPLEFT', 0, 0); h:SetPoint('BOTTOMRIGHT', line, 'BOTTOMRIGHT', 0, 0)
    HUD.Draggable(h, f)
    h:SetScript('OnEnter', onEnter)
    h:SetScript('OnLeave', function() GameTooltip:Hide() end)
    return h
end
local MODE_TIPS = {
    passive = {'Passive', 'Tracks everywhere while no farm or recording is active.'},
    session = {'Session', 'Statistics of this session only. No farm is changed.'},
    farm = {'Active farm', 'Kills and loot of this farm\'s mobs are added to the farm.'},
    recording = {'Recording', 'Your kills, loot and time go into the recording until you stop it.'},
}
HUD.LINE_TIPS = {
    context = function(self, r)
        local t = MODE_TIPS[r.context]
        if t and r.context == 'passive' then
            local lines = {t[2]}
            if r.segment and ns.Passive then lines[#lines + 1] = 'Here: ' .. ns.Passive.Label(r.segment) end
            local lifetime = ns.Kills and ns.Kills.Summary and ns.Kills.Summary()
            if lifetime and lifetime > 0 then lines[#lines + 1] = {'Lifetime kills: ' .. thousands(lifetime) .. ' (kept by R).', note = true, more = true} end
            return HUD.Tip(self, t[1], lines)
        end
        if t then return HUD.Tip(self, t[1], {t[2]}) end
        local S = ns.Session
        if S and S.PassiveEnabled and not S.PassiveEnabled() then
            return HUD.Tip(self, 'Passive tracking off', {'Start begins a session.', {'Turn it on: Settings -> Session.', note = true}})
        end
    end,
    -- 3.6.1: "Bags: X free" counts the ordinary bags and the Reagent Bag; the split is here.
    watch = function(self, r)
        local W = ns.Watch
        local b = W and (r.running or r.paused) and W.Bags()
        if not b then return end
        local title = 'Bags: ' .. b.free .. ' free' .. (b.minutes and string.format(' (full in ~%d min)', math.floor(b.minutes + .5)) or '')
        HUD.Tip(self, title, W.BagLines(b))
    end,
    xp = function(self, r)
        local lines = {'Experience gained per hour.'}
        if HUD.LevelETA(r) then lines[2] = {'Time to level at this rate.', note = true} end
        HUD.Tip(self, 'XP / hour', lines)
    end,
}
-- Start / Pause / Resume is one button: its tooltip follows its label.
HUD.BUTTON_TIPS = {
    startStop = function(self, r)
        if not r.passive and r.running then HUD.Tip(self, 'Pause', {'Pause this session.'})
        elseif not r.passive and r.paused then HUD.Tip(self, 'Resume', {'Resume this session.'})
        else HUD.Tip(self, 'Start', {'Start a new session.'}) end
    end,
    stop = function(self, r)
        if ns.Recorder and ns.Recorder.IsRecording() then HUD.Tip(self, 'Stop', {'End the recording and open its save window.'})
        elseif (r.running or r.paused) and not r.passive then HUD.Tip(self, 'Stop', {'End the session and print its summary in chat.'})
        else HUD.Tip(self, 'Stop', {{'No session to end: passive tracking runs on its own.', warn = true}}) end
    end,
    reset = function(self, r)
        if r.passive then return HUD:PassiveResetTooltip(self) end
        HUD.Tip(self, 'Reset', {'Clear current session statistics.'})
    end,
}

-- Reset in the full window and R in Micro (3.11): a passive session asks first.
function HUD.ResetClick()
    if ns.Session.IsPassive() then HUD:PassiveResetClick() else ns.Session.Reset() end
    HUD:Refresh()
end

function HUD:Create()
    if self.frame then return self.frame end
    local f = CreateFrame('Frame', 'NgcFarmSessionHUD', UIParent, 'BackdropTemplate')
    -- Above the main window (DIALOG strata, 1290 px wide and centred): with MEDIUM
    -- strata the session window opened behind it and looked missing.
    f:SetSize(HUD.WIDTH, 190); f:SetFrameStrata('DIALOG'); try(f, 'SetToplevel', true); f:SetClampedToScreen(true)
    skin(f, {.055, .055, .06, .95}, {.22, .22, .24, 1})
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag('LeftButton')
    f.fade = {alpha = 1, target = 1}            -- Show on mouseover (2.22): see HUD:ApplyVisibility
    if type(f.CreateTexture) == 'function' then
        local bar = f:CreateTexture(nil, 'ARTWORK'); bar:SetPoint('TOPLEFT', 1, -1); bar:SetSize(HUD.WIDTH - 2, 2)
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
    if f.rule then f.rule:SetColorTexture(.2, .2, .22, 1); f.rule:SetSize(HUD.WIDTH, 1) end
    -- Mode line (2.17): Passive / Recording / Active farm: name. Always shown, one line.
    f.context = label(f, '', -10, 11); f.context:SetTextColor(.92, .92, .92)
    f.state = label(f, '', -52, 11)
    -- 2.24: the statistics rows (Kills ... Total) in name / pieces / value columns.
    self:CreateStats()
    f.xp = label(f, '', -97, 11); f.xp:SetTextColor(.62, .82, 1)
    f.watch = label(f, '', -105, 10); f.watch:SetTextColor(.75, .75, .77)
    -- What the recording adds to (new farm / continued farm), or the unsaved recording.
    f.farm1 = label(f, '', -120, 11); f.farm1:SetTextColor(.92, .92, .92)
    f.farm2 = label(f, '', -134, 10); f.farm2:SetTextColor(.75, .75, .77)
    f.startStop = flatButton(f, 'Start', 74, true)
    f.startStop:SetPoint('BOTTOMLEFT', 10, 9)
    f.startStop:SetScript('OnClick', function()
        local r = ns.Session.GetReport()
        if r.passive then ns.Session.Start(true)
        elseif r.running then ns.Session.Pause() else ns.Session.Start(not r.paused) end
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
    -- Passive: the same as R (asks first). 3.11: Micro's R does the same (HUD.ResetClick).
    f.reset:SetScript('OnClick', HUD.ResetClick)
    f.close = flatButton(f, 'X', 20)
    f.close:SetPoint('TOPRIGHT', -6, -6); f.close:SetSize(20, 18)
    f.close:SetScript('OnClick', function() HUD:SetVisible(false) end)
    -- Experimental recording: Rec / Stop (shown when Options -> Experimental is on).
    f.rec = flatButton(f, REC_ICON, HUD.REC_W)
    f.rec:SetPoint('TOPRIGHT', -HUD.REC_RIGHT, -6); f.rec:SetSize(HUD.REC_W, 18)
    f.rec:SetScript('OnClick', function() HUD:RecClick() end)
    f.rec:SetScript('OnEnter', function(self) HUD:RecTooltip(self) end)
    f.rec:SetScript('OnLeave', function() GameTooltip:Hide() end)
    -- 2.22: the eye switches Show on mouseover; directly left of Rec, a fixed spot of its own
    -- (anchored to Rec like the pictogram and R), shown in every mode.
    local eye = flatButton(f, nil, HUD.EYE_WIDTH)
    eye:SetSize(HUD.EYE_WIDTH, 18); eye:SetPoint('RIGHT', f.rec, 'LEFT', -3, 0)
    if type(eye.CreateTexture) == 'function' then
        local pic = eye:CreateTexture(nil, 'ARTWORK'); pic:SetSize(12, 12); pic:SetPoint('CENTER')
        try(pic, 'SetTexture', HUD.EYE_ICON)
        eye.icon = pic
    end
    eye:SetScript('OnClick', function() HUD:SetMouseover(not HUD.Mouseover()) end)
    eye:SetScript('OnEnter', function(self) self.hovered = true; HUD:PaintEye(); HUD:EyeTooltip(self) end)
    eye:SetScript('OnLeave', function(self) self.hovered = false; HUD:PaintEye(); GameTooltip:Hide() end)
    f.eye = eye
    -- Resume pictogram (a saved farm can be continued here): left of the eye, outside the
    -- header buttons' anchors. Clicking it is clicking Rec (the choice opens, nothing starts).
    f.resume = CreateFrame('Button', nil, f)
    f.resume:SetSize(14, 14); f.resume:SetPoint('RIGHT', f.rec, 'LEFT', -HUD.RESUME_OFFSET, 0)
    if type(f.resume.CreateTexture) == 'function' then
        local pic = f.resume:CreateTexture(nil, 'ARTWORK'); pic:SetAllPoints(f.resume)
        try(pic, 'SetTexture', HUD.RESUME_ICON); try(pic, 'SetDesaturated', true); try(pic, 'SetVertexColor', .85, .63, .42, 1)
        f.resume.icon = pic
        try(f.resume, 'SetHighlightTexture', HUD.RESUME_ICON, 'ADD')
        local hl = try(f.resume, 'GetHighlightTexture'); if hl then try(hl, 'SetAllPoints', f.resume); try(hl, 'SetAlpha', .35) end
    end
    f.resume:SetScript('OnClick', function() HUD:RecClick() end)
    f.resume:SetScript('OnEnter', function(self) HUD:RecTooltip(self) end)
    f.resume:SetScript('OnLeave', function() GameTooltip:Hide() end)
    f.resume:Hide()
    -- 2.19: R resets the passive session (passive mode only, asks first). A fixed spot of its own
    -- left of the pictogram's, anchored to Rec like it: showing or hiding it moves nothing.
    local r = flatButton(f, 'R', 16)
    r:SetSize(16, 18); r:SetPoint('RIGHT', f.rec, 'LEFT', -HUD.R_OFFSET, 0)
    try(r, 'SetMotionScriptsWhileDisabled', true)
    local rhl = try(r, 'GetHighlightTexture'); if rhl then try(rhl, 'SetVertexColor', .85, .63, .42, .3) end
    r:SetScript('OnClick', function() HUD:PassiveResetClick() end)
    r:SetScript('OnEnter', function(self)
        if self.IsEnabled == nil or self:IsEnabled() then try(self, 'SetBackdropBorderColor', .85, .63, .42, 1) end
        HUD:PassiveResetTooltip(self)
    end)
    r:SetScript('OnLeave', function(self) try(self, 'SetBackdropBorderColor', .27, .27, .29, 1); GameTooltip:Hide() end)
    r:Hide()
    f.passiveReset = r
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
    -- 3.7: the module menu button (NgcFarm icon); its menu is made on the first click.
    self:CreateMenuButton()
    local ok, err = pcall(self.ApplyStyle, self)
    if not ok and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r session window style error: ' .. tostring(err)) end
    f:SetScript('OnDragStart', function(self) startMove(self) end)
    f:SetScript('OnDragStop', function(self) stopMove(self) end)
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
    -- Tooltips belong to the element they explain: the header (move / hide), each statistic
    -- and each button. The panel itself has none.
    f.head = CreateFrame('Frame', nil, f)
    f.head:SetPoint('TOPLEFT', HUD.BRAND_X - 4, -1); f.head:SetSize(HUD.HEAD_WIDTH, 24)
    HUD.Draggable(f.head, f)
    f.head:SetScript('OnEnter', function(self) HUD.Tip(self, 'Session', {'Drag to move. Hiding this window does not stop tracking.'}) end)
    f.head:SetScript('OnLeave', function() GameTooltip:Hide() end)
    f.hovers = {}
    for key, fn in pairs(HUD.LINE_TIPS) do
        local h = HUD.HoverArea(f, f[key], function(self) local r = ns.Session.GetReport(); fn(self, r) end)
        h.key = key
        f.hovers[#f.hovers + 1] = h
    end
    for _, key in ipairs(f.statOrderKeys) do f.hovers[#f.hovers + 1] = f.statRows[key].hit end
    table.sort(f.hovers, function(a, b) return a.key < b.key end)
    for key, fn in pairs(HUD.BUTTON_TIPS) do
        f[key]:SetScript('OnEnter', function(self) fn(self, ns.Session.GetReport()) end)
        f[key]:SetScript('OnLeave', function() GameTooltip:Hide() end)
    end
    -- Collapse / expand (chevron pictogram) and the collapsed bar with its hover card.
    f.collapse = flatButton(f, nil, 20)
    f.collapse:SetPoint('TOPLEFT', HUD.ARROW_X, -HUD.ARROW_Y); f.collapse:SetSize(HUD.ARROW_W, 18)
    if type(f.collapse.CreateTexture) == 'function' then
        local pic = f.collapse:CreateTexture(nil, 'ARTWORK'); pic:SetSize(12, 12); pic:SetPoint('CENTER')
        try(pic, 'SetTexture', 'Interface\\AddOns\\NgcFarm\\Media\\collapse.tga'); try(pic, 'SetVertexColor', .9, .9, .9, 1)
        f.collapse.icon = pic
    end
    -- 3.12: the arrow steps through the sizes (click: next, right-click: back), HUD:StepView.
    try(f.collapse, 'RegisterForClicks', 'LeftButtonUp', 'RightButtonUp')
    f.collapse:SetScript('OnClick', function(self, button)
        HUD:StepView(button == 'RightButton' and -1 or 1)
        if self and self.hovered then HUD:ArrowTooltip(self) end
    end)
    f.collapse:SetScript('OnEnter', function(self) self.hovered = true; HUD:ArrowTooltip(self) end)
    f.collapse:SetScript('OnLeave', function(self) self.hovered = false; GameTooltip:Hide() end)
    f.bar = label(f, '', -8, 12); f.bar:SetWidth(HUD.BAR_WIDTH - 20); try(f.bar, 'SetWordWrap', false)
    f.bar:SetTextColor(.96, .96, .96); f.bar:Hide()
    -- Mouse area over the total: hover card; dragging it still moves the window.
    f.barHit = CreateFrame('Frame', nil, f)
    f.barHit:SetPoint('LEFT', f.bar, 'LEFT', -4, 0); f.barHit:SetSize(HUD.BAR_WIDTH - 16, 20)
    f.barHit:EnableMouse(true); f.barHit:RegisterForDrag('LeftButton')
    f.barHit:SetScript('OnEnter', function(self) self.hovered = true; HUD:ShowDetails(self) end)
    f.barHit:SetScript('OnLeave', function(self) self.hovered = false; GameTooltip:Hide() end)
    f.barHit:SetScript('OnDragStart', function() startMove(f) end)
    f.barHit:SetScript('OnDragStop', function() stopMove(f) end)
    f.barHit:Hide()
    try(f.bar, 'SetFont', STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', f.sizes and f.sizes.bar or 12)
    -- TTL at the right end of the bar's second line: sized by its text, growing to the left into
    -- room kept for it; its own hover area (the tooltip shows only there), which drags the window too.
    f.ttl = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
    f.ttl:SetJustifyH('RIGHT'); try(f.ttl, 'SetWordWrap', false); f.ttl:SetTextColor(.96, .96, .96); f.ttl:Hide()
    f.ttlHit = CreateFrame('Frame', nil, f)
    f.ttlHit:SetPoint('TOPLEFT', f.ttl, 'TOPLEFT', -3, 3); f.ttlHit:SetPoint('BOTTOMRIGHT', f.ttl, 'BOTTOMRIGHT', 3, -3)
    HUD.Draggable(f.ttlHit, f)
    f.ttlHit:SetScript('OnEnter', function(self) self.hovered = true; HUD:TTLTooltip(self) end)
    f.ttlHit:SetScript('OnLeave', function(self) self.hovered = false; GameTooltip:Hide() end)
    f.ttlHit:Hide()
    f.measure = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormal'); try(f.measure, 'SetWordWrap', false); f.measure:Hide()
    -- GP/H, Total and Kills of the vertical collapsed layout (2.23, GP/H 3.6): one line each, never wrapped.
    for _, key in ipairs({'vgph', 'vtotal', 'vkills'}) do
        local line = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
        line:SetJustifyH('LEFT'); try(line, 'SetWordWrap', false); line:SetTextColor(.96, .96, .96); line:Hide()
        f[key] = line
    end
    -- 3.11 Micro: GP/H and the session time (one line each, never wrapped) and R, the full
    -- window's Reset (same handler and tooltip: a passive session asks first).
    for _, key in ipairs({'microGPH', 'microTime'}) do
        local line = f:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
        line:SetJustifyH('LEFT'); try(line, 'SetWordWrap', false); line:SetTextColor(.96, .96, .96); line:Hide()
        f[key] = line
    end
    f.microReset = flatButton(f, 'R', HUD.MICRO_BUTTON)
    f.microReset:SetSize(HUD.MICRO_BUTTON, HUD.MICRO_BUTTON)
    f.microReset:SetScript('OnClick', HUD.ResetClick)
    f.microReset:SetScript('OnEnter', function(self) self.hovered = true; HUD.BUTTON_TIPS.reset(self, ns.Session.GetReport()) end)
    f.microReset:SetScript('OnLeave', function(self) self.hovered = false; GameTooltip:Hide() end)
    f.microReset:Hide()
    for _, key in ipairs({'microGPH', 'microTime'}) do try(f[key], 'SetFont', STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', f.sizes and f.sizes[key] or 12) end
    for _, key in ipairs({'ttl', 'measure', 'vgph', 'vtotal', 'vkills'}) do try(f[key], 'SetFont', STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', f.sizes and f.sizes[key] or 12) end
    -- 3.8: the kills row's own hover area (tooltip: kills and k/h); it drags the window too.
    f.killsHit = CreateFrame('Frame', nil, f)
    f.killsHit:SetPoint('TOPLEFT', f.vkills, 'TOPLEFT', -4, 3); f.killsHit:SetSize(HUD.V_MIN_WIDTH - 12, 20)
    HUD.Draggable(f.killsHit, f)
    f.killsHit:SetScript('OnEnter', function(self) self.hovered = true; HUD:KillsTooltip(self) end)
    f.killsHit:SetScript('OnLeave', function(self) self.hovered = false; GameTooltip:Hide() end)
    f.killsHit:Hide()
    -- Everything in the window that takes the mouse: none of it takes clicks while the window is
    -- faded out (Show on mouseover), so an unseen window never blocks the game under it.
    f.mouseRegions = {f, f.head, f.barHit, f.ttlHit, f.killsHit, f.grip, f.eye, f.resume}
    for _, key in ipairs({'startStop', 'stop', 'reset', 'close', 'rec', 'passiveReset', 'main', 'collapse', 'menu', 'microReset'}) do f.mouseRegions[#f.mouseRegions + 1] = f[key] end
    for _, h in ipairs(f.hovers) do f.mouseRegions[#f.mouseRegions + 1] = h end
    self:PaintEye()
    self:MeasureBar()
    self:Layout()
    -- Visibility is saved only by your own actions (HUD:SetVisible): the game hides
    -- every frame while logging out or reloading, and that must not count.
    f:SetScript('OnShow', function(self)
        self.elapsedUpdate = 0
        -- Installed modules are read again when the window opens (not while it is shown).
        if ns.Modules and ns.Modules.Invalidate then ns.Modules.Invalidate(); HUD:ShortcutsChanged() end
        HUD:MarkRecContext()
        HUD:Refresh()
        self:SetScript('OnUpdate', function(frame, dt)
            HUD:VisibilityTick(dt)
            frame.elapsedUpdate = frame.elapsedUpdate + dt
            if frame.elapsedUpdate >= 1 then frame.elapsedUpdate = 0; HUD:Refresh() end
        end)
    end)
    f:SetScript('OnHide', function(self)
        self:SetScript('OnUpdate', nil)
        HUD:HideStartChoice()           -- like Cancel: nothing changes
        HUD:HideResetConfirm()
        HUD:CloseMenu()                 -- 3.7: the module menu goes with the window
        GameTooltip:Hide()
    end)
    return f
end

-- ---------------------------------------------------------------- recording summary
-- After Stop: what was recorded (mobs, kills, gold, loot with your own drop chances, the
-- addon's grade and estimate) with an editable farm name. A continued farm shows the farm
-- so far, this session and the result after saving. Save farm / Save changes stores it
-- (once: the session id is remembered), Later closes the window and keeps the draft,
-- Discard (click twice) throws the session away. Until then the draft is kept in
-- NgcFarmDB.recordDraft (it survives a /reload and logging out).
-- 2.15 / 3.1: the red X beside an item removes it from the farm's list for good (no Undo, no
-- Restore). Only the draft changes; Save / Save changes stores the list with the session in one
-- step, Discard (or Later, Cancel) leaves the saved farm as it was.
local GOLD = {.85, .63, .42}
HUD.SUMMARY_WIDTH, HUD.SUMMARY_LIST, HUD.LOOT_ROW = 440, 8, 30
HUD.DISCARD_CONFIRM = 5
local RED_X = '|cffff4d4dX|r'

local function listText(lines, more)
    if #lines == 0 then return '|cff8f8f94—|r' end
    return table.concat(lines, '\n') .. (more > 0 and ('\n|cff8f8f94+' .. more .. ' more|r') or '')
end

local function count(n) return (n % 1 == 0) and tostring(n) or string.format('%.1f', n) end

-- The farm a draft continues (nil for a new farm or when that farm is gone).
function HUD.DraftBase(farm)
    return type(farm) == 'table' and farm.continues and ns.Recorder.Get(farm.continues) or nil
end

local function evaluate(farm)
    local probe = {}
    for k, v in pairs(farm) do probe[k] = v end
    probe.excluded = ns.Recorder.Excluded(farm)                -- a draft: the saved list with this window's changes
    probe.id = probe.id or 0                                   -- Evaluate wants an id
    local db = NgcFarmDB or {}
    return ns.Recorder.Evaluate(probe, {fee = db.fee or .05, vendorOnly = db.vendorOnly})
end
-- What a farm really brought in: every item received (also the ones taken off the list) + coins.
local function valueOf(farm, row) return row.total or ((row.lootValue or 0) + (farm.coins or 0)) end

-- Texts of the summary window for a built (not yet stored) farm.
function HUD.SummaryTexts(farm)
    local R = ns.Recorder
    local base = HUD.DraftBase(farm)
    local merged = base and R.Merged(base, farm) or nil
    local row = evaluate(farm)
    local result = merged and evaluate(merged) or row
    local hours = math.max(farm.seconds or 0, 60) / 3600
    local items = row.lootValue or 0                           -- received, whether listed or not
    local total = items + (farm.coins or 0)
    local grade = result.grade
    local nextGrade = R.NextGrade(grade)
    local passive = farm.fromPassive ~= nil
    local t = {continued = base ~= nil, base = base, merged = merged, passive = passive}
    t.brand = 'NgcFarm  |cff8f8f94•|r  |cffececec' .. (base and ('Session finished — continuing "' .. base.name .. '"')
        or passive and 'Save recent location' or 'Recording finished') .. '|r'
    t.grade = R.GradeIcon(grade, 18) .. '  |cffececec' .. grade.name .. ' sample|r' .. (base and ' |cff8f8f94after saving|r' or '')
        .. '   |cff8f8f94gold/h|r  |cffffdb87' .. money(result.perHour) .. '/h|r' .. (result.missing > 0 and ' *' or '')
    t.gradeNote = (nextGrade and string.format('%s needs %d kills and %d min.  ', nextGrade.name, nextGrade.kills, nextGrade.minutes) or '')
        .. 'From what you recorded only.'
        .. (farm.recovered and '\n|cffffc470Recovered after a /reload or logout: not saved yet.|r' or '')
    local totals = R.DropTotals(farm.drop)
    t.stats = string.format('%s  •  %s h  •  %d kills (%.0f/h)  •  %d spawn point%s  •  %d corpses observed', farm.zone or '?', elapsed(farm.seconds),
        farm.killCount or #(farm.kills or {}), row.killsPerHour or 0, row.spawnCount or 0, (row.spawnCount or 0) == 1 and '' or 's', totals.obs)
    if passive then
        -- Where and when: the location, its time range and active time (a recent location).
        local where = farm.subzone and farm.zone and (farm.subzone .. ', ' .. farm.zone) or farm.subzone or farm.zone or '?'
        t.stats = string.format('%s  •  %s–%s  •  %s active\n%d kills (%.0f/h)  •  %d spawn point%s  •  %d corpses observed', where,
            HUD.Clock(farm.started), HUD.Clock(farm.ended), elapsed(farm.seconds), farm.killCount or 0, row.killsPerHour or 0,
            row.spawnCount or 0, (row.spawnCount or 0) == 1 and '' or 's', totals.obs)
    end
    t.money = 'Coins ' .. money(farm.coins) .. '   •   Items ' .. money(items) .. (row.missing > 0 and ' *' or '')
        .. '\n|cffffdb87Total ' .. money(total) .. '|r   •   ' .. money(total / hours) .. '/h'
        .. (HUD.XPShown() and (farm.xp or 0) > 0 and ('   •   XP ' .. thousands(farm.xp)) or '')
    -- Saved / this session / after saving (continued farm only).
    if base then
        local baseRow = evaluate(base)
        local bt, mt = R.DropTotals(base.drop), R.DropTotals(merged.drop)
        local function kills(f) return tostring(f.killCount or #(f.kills or {})) end
        t.cmp = {
            {'', 'SAVED', 'THIS SESSION', 'AFTER SAVE'},
            {'Kills', kills(base), '+' .. kills(farm), kills(merged)},
            {'Time', elapsed(base.seconds), '+' .. elapsed(farm.seconds), elapsed(merged.seconds)},
            {'Loot + coins', money(valueOf(base, baseRow)), '+' .. money(total), money(valueOf(merged, result))},
            {'Corpses observed', base.drop and tostring(bt.obs) or '|cff8f8f94unknown|r', '+' .. totals.obs, tostring(mt.obs)},
        }
        if not base.drop then
            t.scope = string.format('Earlier kills of this farm (%d) have no loot observations: drop chances count only the sessions that have them.', base.killCount or #(base.kills or {}))
        elseif base.drop.since and base.drop.since > (base.started or 0) + 60 then
            t.scope = 'Drop chances count sessions since ' .. (type(date) == 'function' and date('%d.%m.%Y', base.drop.since) or tostring(base.drop.since)) .. ' (older kills have no loot observations).'
        end
    end
    -- Mobs: one row each (with a remove button in the window); kills by NPC id.
    t.mobRows, t.mobMore = {}, 0
    local names = {}
    for _, m in ipairs(row.members or {}) do names[m.name] = (names[m.name] or 0) + 1 end
    for _, m in ipairs(row.members or {}) do
        if #t.mobRows >= HUD.SUMMARY_LIST then t.mobMore = t.mobMore + 1 else
            local key = m.id and m.id ~= 0 and m.id or m.name
            local name = (m.name or '?') .. ((names[m.name] or 0) > 1 and m.id and m.id ~= 0 and (' |cff8f8f94#' .. m.id .. '|r') or '')
            local saved = 0
            if base then for _, n in ipairs(base.npcs or {}) do if (n.id ~= 0 and n.id or n.name) == key then saved = n.count or 0 end end end
            local text
            if (m.kills or 0) > 0 or saved > 0 then
                text = base and string.format('%s  |cff8f8f94my kills|r  %d saved + %d this session = |cffd9a06b%d|r', name, saved, m.kills or 0, saved + (m.kills or 0))
                    or string.format('%s  |cff8f8f94my kills:|r |cffd9a06b%d|r', name, m.kills)
            else text = '|cff8f8f94' .. name .. '  (seen)|r' end
            t.mobRows[#t.mobRows + 1] = {key = key, text = text}
        end
    end
    t.mobs = #t.mobRows == 0 and '|cff8f8f94—|r' or (t.mobMore > 0 and ('|cff8f8f94+' .. t.mobMore .. ' more|r') or '')
    -- Loot: icon, name, pieces received, My drop (after saving for a continued farm: the raw
    -- counts of the farm and this session added, then the percentage).
    local dropFarm = merged or farm
    t.lootRows, t.lootMore = {}, 0
    for _, d in ipairs(row.details or {}) do
        if #t.lootRows >= HUD.SUMMARY_LIST then t.lootMore = t.lootMore + 1 else
            local n = farm.items and farm.items[d.item.id] or 0
            local color = ITEM_QUALITY_COLORS and d.item.quality and ITEM_QUALITY_COLORS[d.item.quality]
            local info = ns.Recorder.MyDrop(dropFarm, d.item.id)
            t.lootRows[#t.lootRows + 1] = {id = d.item.id, name = (color and color.hex or '|cffececec') .. d.item.name .. '|r', title = d.item.name,
                count = '×' .. count(n), drop = info,
                rate = (info.obs and (info.small and '|cff9a9aa0' or '|cff8bd5ab') or '|cff8f8f94') .. info.short .. '|r',
                sub = (d.price == nil and '|cffffa18aNo price|r' or (d.route == 'auction' and 'AH' or 'Vendor') .. '  •  ' .. money(d.price * n))}
        end
    end
    t.loot = #t.lootRows == 0 and ((row.excludedCount or 0) > 0 and '|cff8f8f94No items left on the list.|r' or '|cff8f8f94—|r')
        or (t.lootMore > 0 and ('|cff8f8f94+' .. t.lootMore .. ' more|r') or '')
    t.lootLabel = 'LOOT  |cff8f8f94this session  •  My drop' .. (base and ' after saving' or '') .. '|r'
    t.note = (row.missing > 0 and '* Some items have no price; they count as 0.' or 'Values use your current AH price source.')
        .. '  My drop: your own observed sources, not the official rate.'
        .. (t.scope and ('\n' .. t.scope) or '')
        .. ((function()
            local u = R.UncertainOf and R.UncertainOf(farm)
            if not u or (u.pieces <= 0 and u.coins <= 0 and not HUD.XPShown()) then return '' end
            return string.format('\nNot counted: %s of unknown source (they may be a removed mob\'s).',
                (u.pieces > 0 and (count(u.pieces) .. ' items') or '') .. (u.pieces > 0 and u.coins > 0 and ', ' or '') .. (u.coins > 0 and (money(u.coins) .. ' coins') or '')
                .. ((u.pieces > 0 or u.coins > 0) and '' or (u.xp .. ' XP')))
        end)())
        .. ((row.excludedCount or 0) > 0 and base and '\nRemoved items are stored with Save changes; Discard keeps the saved list.' or '')
    if passive then
        t.note = t.note .. '\nOnly this location: its kills, corpse loot, active time' .. (HUD.XPShown() and ' and XP' or '') .. '. Removing a mob or an item changes only this farm.'
    end
    t.question = base and ('Add this session to "' .. base.name .. '"?') or passive and 'Save this location as a farm?' or 'Save this recording as a farm?'
    t.save = base and 'Save changes' or passive and 'Save' or 'Save farm'
    -- 3.0.3: nothing to save without a qualifying kill (e.g. every mob removed): Save is refused.
    t.saveable = R.Saveable(farm)
    if not t.saveable then t.question = '|cffff7f7f' .. R.NO_KILLS .. '|r' end
    return t, row
end

function HUD:SummaryFrame()
    if self.summary then return self.summary end
    local W = HUD.SUMMARY_WIDTH
    local d = CreateFrame('Frame', 'NgcFarmRecordSummary', UIParent, 'BackdropTemplate')
    d:SetSize(W, 420); d:SetPoint('CENTER', UIParent, 'CENTER', 0, 60)
    d:SetFrameStrata('DIALOG'); try(d, 'SetFrameLevel', 50); try(d, 'SetToplevel', true); d:SetClampedToScreen(true)
    skin(d, {.055, .055, .06, .97}, {.22, .22, .24, 1})
    d:SetMovable(true); d:EnableMouse(true); d:RegisterForDrag('LeftButton')
    d:SetScript('OnDragStart', function(self) self:StartMoving() end)
    d:SetScript('OnDragStop', function(self) self:StopMovingOrSizing() end)
    if type(d.CreateTexture) == 'function' then
        local bar = d:CreateTexture(nil, 'ARTWORK'); bar:SetPoint('TOPLEFT', 1, -1); bar:SetSize(W - 2, 2)
        bar:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        d.rule = d:CreateTexture(nil, 'ARTWORK'); d.rule:SetColorTexture(.2, .2, .22, 1); d.rule:SetSize(W, 1)
    end
    local font = STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF'
    local function text(size, r, g, b, width)
        local fs = d:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
        fs:SetWidth(width or (W - 28)); fs:SetJustifyH('LEFT'); try(fs, 'SetJustifyV', 'TOP')
        fs:SetFont(font, size); fs:SetTextColor(r or .92, g or .92, b or .92)
        return fs
    end
    d.brand = text(13, GOLD[1], GOLD[2], GOLD[3], W - 60); d.brand:SetText('NgcFarm  |cff8f8f94•|r  |cffecececRecording finished|r')
    try(d.brand, 'SetWordWrap', false)
    d.grade = text(13)
    d.gradeNote = text(10, .58, .58, .6)
    d.nameLabel = text(10, .58, .58, .6); d.nameLabel:SetText('FARM NAME')
    local e = CreateFrame('EditBox', nil, d, 'BackdropTemplate')
    skin(e, {.08, .08, .09, 1}, {.27, .27, .29, 1})
    try(e, 'SetFontObject', 'ChatFontNormal'); try(e, 'SetTextInsets', 7, 7, 0, 0)
    e:SetSize(W - 28, 24); try(e, 'SetAutoFocus', false); try(e, 'SetMaxLetters', 48)
    e:SetScript('OnEscapePressed', function(self) self:ClearFocus() end)
    e:SetScript('OnEnterPressed', function(self) self:ClearFocus(); HUD:SummaryChoice(true) end)
    d.name = e
    d.statsLabel = text(10, .58, .58, .6); d.statsLabel:SetText('THIS SESSION')
    d.stats = text(11)
    d.money = text(11)
    -- Saved / this session / after save: four fixed columns (numbers never move the layout).
    d.cmpLabel = text(10, .58, .58, .6); d.cmpLabel:SetText('THE FARM')
    d.cmp = {}
    local cw = {124, 90, 100, 90}
    for i = 1, 4 do
        local fs = text(11, i == 4 and 1 or .92, i == 4 and .86 or .92, i == 4 and .53 or .92, cw[i])
        if i > 1 then fs:SetJustifyH('RIGHT') end
        d.cmp[i] = fs
    end
    d.cmpWidths = cw
    d.mobsLabel = text(10, .58, .58, .6); d.mobsLabel:SetText('MOBS')
    d.mobs = text(11)
    d.lootLabel = text(10, .58, .58, .6); d.lootLabel:SetText('LOOT')
    d.loot = text(11)
    d.note = text(9, .58, .58, .6)
    d.question = text(11); d.question:SetText('Save this recording as a farm?')
    d.save = flatButton(d, 'Save farm', 120, true)
    d.save:SetPoint('BOTTOMRIGHT', -14, 12)
    d.save:SetScript('OnClick', function() HUD:SummaryChoice(true) end)
    d.later = flatButton(d, 'Later', 80)
    d.later:SetPoint('RIGHT', d.save, 'LEFT', -8, 0)
    d.later:SetScript('OnClick', function() HUD:SummaryLater() end)
    d.later:SetScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Decide later')
        GameTooltip:AddLine('Keeps the recording unsaved, also over /reload. Reopen it from the session window.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    d.later:SetScript('OnLeave', function() GameTooltip:Hide() end)
    d.discard = flatButton(d, 'Discard', 130)
    d.discard:SetPoint('BOTTOMLEFT', 14, 12)
    d.discard:SetScript('OnClick', function() HUD:SummaryChoice(false) end)
    d.discard:SetScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
        if d.farm and d.farm.fromPassive then
            GameTooltip:SetText('Cancel'); GameTooltip:AddLine('Closes without saving. Session data stay.', 1, 1, 1, true)
        else
            GameTooltip:SetText('Discard this session')
            GameTooltip:AddLine('Throws away this recording. Saved farms stay. Click twice.', 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    d.discard:SetScript('OnLeave', function() GameTooltip:Hide() end)
    d.close = flatButton(d, 'X', 20)
    d.close:SetPoint('TOPRIGHT', -6, -6); d.close:SetSize(20, 18)
    d.close:SetScript('OnClick', function()
        if d.farm and d.farm.fromPassive then HUD:SummaryChoice(false) else HUD:SummaryLater() end
    end)
    d:Hide()
    self.summary = d
    return d
end

-- Stack the summary by real text heights (wrapped lines never overlap).
function HUD:SummaryLayout()
    local d = self.summary
    local W = HUD.SUMMARY_WIDTH
    local y = 12
    local function height(widget, size)
        local h = try(widget, 'GetStringHeight')
        if type(h) ~= 'number' or h <= 0 then
            local text = try(widget, 'GetText')
            local lines = 1
            if type(text) == 'string' then for _ in text:gmatch('\n') do lines = lines + 1 end end
            h = lines * (size or 13)
        end
        return h
    end
    local function put(widget, gap, size)
        try(widget, 'ClearAllPoints'); widget:SetPoint('TOPLEFT', 14, -y)
        y = y + height(widget, size) + (gap or 6)
    end
    put(d.brand, 8)
    if d.rule then try(d.rule, 'ClearAllPoints'); d.rule:SetPoint('TOPLEFT', 0, -y); y = y + 10 end
    put(d.grade, 4, 18); put(d.gradeNote, 12, 11)
    put(d.nameLabel, 4, 11)
    try(d.name, 'ClearAllPoints'); d.name:SetPoint('TOPLEFT', 14, -y); y = y + 24 + 12
    if d.cmpShown then
        d.cmpLabel:Show(); put(d.cmpLabel, 4, 11)
        local x, h = 14, 0
        for i, fs in ipairs(d.cmp) do
            fs:Show(); try(fs, 'ClearAllPoints'); fs:SetPoint('TOPLEFT', x, -y)
            x = x + d.cmpWidths[i] + 6
            h = math.max(h, height(fs, 13))
        end
        y = y + h + 12
    else
        d.cmpLabel:Hide(); for _, fs in ipairs(d.cmp) do fs:Hide() end
    end
    put(d.statsLabel, 4, 11); put(d.stats, 4); put(d.money, 12)
    put(d.mobsLabel, 4, 11)
    for _, r in ipairs(d.mobRows or {}) do
        if r:IsShown() then
            try(r, 'ClearAllPoints'); r:SetPoint('TOPLEFT', 14, -y); r:SetSize(W - 28, 18)
            y = y + 20
        end
    end
    if (d.mobs:GetText() or '') ~= '' then put(d.mobs, 12) else y = y + 8 end
    put(d.lootLabel, 4, 11)
    for _, r in ipairs(d.lootRows or {}) do
        if r:IsShown() then
            try(r, 'ClearAllPoints'); r:SetPoint('TOPLEFT', 14, -y); r:SetSize(W - 28, HUD.LOOT_ROW)
            y = y + HUD.LOOT_ROW + 2
        end
    end
    if (d.loot:GetText() or '') ~= '' then put(d.loot, 10) else y = y + 8 end
    put(d.note, 10, 10); put(d.question, 0)
    d:SetSize(W, math.floor(y + 48 + .5))
end

function HUD:ShowRecordSummary(farm)
    if type(farm) ~= 'table' then return end
    local db = NgcFarmDB
    local R = ns.Recorder
    -- Already stored (saved before a /reload, or the window opened again): never twice.
    local base = HUD.DraftBase(farm)
    local stored = farm.sessionID and ((base and R.WasMerged(base, farm.sessionID)) or (not farm.continues and (function()
        for _, f in ipairs(R.List()) do if R.WasMerged(f, farm.sessionID) then return true end end
    end)()))
    if stored then
        if type(db) == 'table' and db.recordDraft == farm then db.recordDraft = nil end
        return
    end
    -- A draft still waiting (should not happen: Rec refuses to start while one waits) is kept rather than lost.
    if type(db) == 'table' and type(db.recordDraft) == 'table' and db.recordDraft ~= farm and R then
        R.SaveDraft(db.recordDraft)
    end
    if type(db) == 'table' then db.recordDraft = farm end
    local d = self:SummaryFrame()
    d.farm = farm
    d.confirmDiscard = nil; d.discard:SetText('Discard')
    d.name:SetText((base and base.name) or farm.name or '')
    self:SummaryRender()
    d:Show(); try(d, 'Raise')
    if self.frame and self.frame:IsShown() then self:Refresh() end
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
    try(r.text, 'SetWordWrap', false)
    r.remove = flatButton(r, 'X', 18)
    r.remove:SetSize(18, 16); r.remove:SetPoint('RIGHT', r, 'RIGHT', 0, 0)
    r.remove:SetScript('OnClick', function(self) HUD:SummaryRemove(self.key) end)
    r.remove:SetScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Remove this mob')
        GameTooltip:AddLine('Deletes its kills, spawns, loot and coins from this session. The time stays.', 1, 1, 1, true)
        if HUD.ShiftDown() then GameTooltip:AddLine('Loot of unknown source is set aside.', .7, .7, .72, true) end
        GameTooltip:Show()
    end)
    r.remove:SetScript('OnLeave', function() GameTooltip:Hide() end)
    d.mobRows[i] = r
    return r
end

-- One loot row: icon (left-click: Wowhead Forever link), name, pieces this session, My drop; a
-- second, dim line with the price route and value. Fixed widths: longer names or numbers never
-- move anything. Tooltips: the icon (name + link), the name (the game's item tooltip), My drop.
local function lootRow(d, i)
    d.lootRows = d.lootRows or {}
    local r = d.lootRows[i]
    if r then return r end
    local W = HUD.SUMMARY_WIDTH - 28
    r = CreateFrame('Frame', nil, d)
    r:SetSize(W, HUD.LOOT_ROW)
    local font = STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF'
    local function fs(size, x, y, w, justify)
        local f = r:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
        f:SetPoint('TOPLEFT', r, 'TOPLEFT', x, y); f:SetWidth(w); f:SetJustifyH(justify or 'LEFT')
        f:SetFont(font, size); f:SetTextColor(.92, .92, .92); try(f, 'SetWordWrap', false)
        return f
    end
    if ns.Media then r.icon = ns.Media.Button(r, 18); r.icon:SetPoint('TOPLEFT', r, 'TOPLEFT', 0, 0) end
    r.name = fs(11, 24, -2, 158)
    r.count = fs(11, 184, -2, 44, 'RIGHT')
    r.rate = fs(11, 232, -2, W - 232 - 24, 'RIGHT'); r.rate:SetTextColor(.55, .85, .67)
    r.sub = fs(9, 24, -16, W - 24 - 24); r.sub:SetTextColor(.58, .58, .6)
    local function hover(x, w, onEnter)
        local h = CreateFrame('Frame', nil, r)
        h:SetPoint('TOPLEFT', r, 'TOPLEFT', x, 0); h:SetSize(w, 15); try(h, 'EnableMouse', true)
        h:SetScript('OnEnter', function(self) if r.data then onEnter(self, r.data) end end)
        h:SetScript('OnLeave', function() GameTooltip:Hide() end)
        return h
    end
    r.nameHover = hover(24, 158, function(self, data)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
        if not (type(GameTooltip.SetItemByID) == 'function' and pcall(GameTooltip.SetItemByID, GameTooltip, data.id)) then GameTooltip:SetText(data.title or '?') end
        GameTooltip:Show()
    end)
    r.rateHover = hover(232, W - 232 - 24, function(self, data)
        local title, lines = ns.Recorder.MyDropTip(data.drop)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText(title)
        for _, line in ipairs(lines) do
            if type(line) == 'table' then GameTooltip:AddLine(line[1], 1, .77, .44, true) else GameTooltip:AddLine(line, 1, 1, 1, true) end
        end
        GameTooltip:Show()
    end)
    -- Red X: removes the item from this farm's list for good (stored with Save).
    r.remove = flatButton(r, RED_X, 18)
    r.remove:SetSize(18, 16); r.remove:SetPoint('TOPRIGHT', r, 'TOPRIGHT', 0, -1)
    r.remove:SetScript('OnClick', function(self) if self.itemID then HUD:SummaryExclude(self.itemID) end end)
    r.remove:SetScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Remove')
        GameTooltip:AddLine('Removed from this farm when you save.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r.remove:SetScript('OnLeave', function() GameTooltip:Hide() end)
    d.lootRows[i] = r
    return r
end

-- Fill the summary from its farm (after opening it or removing a mob); the name box is kept.
function HUD:SummaryRender()
    local d = self.summary
    local farm = d and d.farm
    if not farm then return end
    local ok, t = pcall(HUD.SummaryTexts, farm)
    if not ok then t = {grade = '?', gradeNote = tostring(t), stats = '', money = '', mobs = '', mobRows = {}, lootRows = {}, loot = '', note = '',
        brand = 'NgcFarm', question = '', save = 'Save farm', lootLabel = 'LOOT'} end
    d.brand:SetText(t.brand); d.grade:SetText(t.grade); d.gradeNote:SetText(t.gradeNote); d.stats:SetText(t.stats); d.money:SetText(t.money)
    d.mobs:SetText(t.mobs); d.loot:SetText(t.loot); d.note:SetText(t.note); d.question:SetText(t.question); d.save:SetText(t.save)
    d.lootLabel:SetText(t.lootLabel)
    d.statsLabel:SetText(t.continued and 'THIS SESSION' or t.passive and 'RECENT LOCATION' or 'RECORDING')
    -- A recent location: Save / Cancel (Cancel and X keep nothing open, the source data stay).
    if t.passive then d.later:Hide(); d.discard:SetText('Cancel')
    else d.later:Show(); if not d.confirmDiscard then d.discard:SetText('Discard') end end
    d.cmpShown = t.cmp ~= nil
    if t.cmp then
        for i = 1, 4 do
            local lines = {}
            for _, rowText in ipairs(t.cmp) do lines[#lines + 1] = rowText[i] end
            d.cmp[i]:SetText(table.concat(lines, '\n'))
        end
    end
    for i, m in ipairs(t.mobRows) do
        local r = mobRow(d, i)
        r.text:SetText(m.text); r.remove.key = m.key; r:Show()
    end
    for i = #t.mobRows + 1, #(d.mobRows or {}) do d.mobRows[i]:Hide(); d.mobRows[i].remove.key = nil end
    for i, l in ipairs(t.lootRows) do
        local r = lootRow(d, i)
        r.data = l
        if r.icon then ns.Media.SetItem(r.icon, l.id, l.title) end
        r.name:SetText(l.name); r.count:SetText(l.count); r.rate:SetText(l.rate); r.sub:SetText(l.sub)
        r:Show()
    end
    for i = #t.lootRows + 1, #(d.lootRows or {}) do
        local r = d.lootRows[i]
        r:Hide(); r.data = nil; r.remove.itemID = nil
        if r.icon then ns.Media.Clear(r.icon) end
    end
    for i, l in ipairs(t.lootRows) do d.lootRows[i].remove.itemID = l.id end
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

-- X: remove an item from the draft's list for good (stored only on Save).
function HUD:SummaryExclude(itemID)
    local d = self.summary
    if not (d and d.farm and itemID) then return false end
    if not ns.Recorder.DraftExclude(d.farm, itemID) then return false end
    if type(NgcFarmDB) == 'table' then NgcFarmDB.recordDraft = d.farm end
    if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
    self:SummaryRender()
    return true
end

-- Later: the window closes, the draft stays (the session window offers to open it again).
function HUD:SummaryLater()
    local d = self.summary
    if not d then return end
    d.confirmDiscard = nil
    d:Hide()
    if self.frame and self.frame:IsShown() then self:Refresh() end
end

-- Save (with the edited name) or discard the recording shown in the summary. Discard needs
-- a second click within DISCARD_CONFIRM seconds. A second Save click finds nothing to save.
function HUD:SummaryChoice(save)
    local d = self.summary
    local farm = d and d.farm
    if not farm then return end
    if not save and not farm.fromPassive then
        local now = GetTime and GetTime() or 0
        if not d.confirmDiscard or now - d.confirmDiscard > HUD.DISCARD_CONFIRM or now < d.confirmDiscard then
            d.confirmDiscard = now
            d.discard:SetText('Click again to discard')
            return
        end
    end
    local out = DEFAULT_CHAT_FRAME
    -- 3.0.3: no qualifying kill in the sample: nothing is stored and the window stays open
    -- (remove fewer mobs, or Discard / Cancel).
    if save and not ns.Recorder.Saveable(farm) then
        if out then out:AddMessage('|cffd9a06bNgcFarm|r: ' .. ns.Recorder.NO_KILLS) end
        d.question:SetText('|cffff7f7f' .. ns.Recorder.NO_KILLS .. '|r')
        return
    end
    d.farm, d.confirmDiscard = nil, nil
    d.discard:SetText('Discard')
    d:Hide()
    if save then
        local before = HUD.DraftBase(farm)
        local beforeKills = before and (before.killCount or #(before.kills or {})) or 0
        local saved, how = ns.Recorder.SaveDraft(farm, d.name:GetText())
        if type(NgcFarmDB) == 'table' and NgcFarmDB.recordDraft == farm then NgcFarmDB.recordDraft = nil end
        if out and saved then
            if how == 'merged' then
                out:AddMessage(string.format('|cffd9a06bNgcFarm|r: saved changes to "%s": %d + %d kills = %d.', saved.name, beforeKills,
                    farm.killCount or #(farm.kills or {}), saved.killCount or 0))
            elseif how == 'already' then
                out:AddMessage('|cffd9a06bNgcFarm|r: this session is already part of "' .. saved.name .. '" - nothing was added twice.')
            elseif farm.continues then
                out:AddMessage('|cffd9a06bNgcFarm|r: the continued farm no longer exists; the session was saved as "' .. saved.name .. '".')
            else out:AddMessage('|cffd9a06bNgcFarm|r: saved farm "' .. saved.name .. '".') end
        end
    elseif farm.fromPassive then
        -- Cancel: nothing saved; the location can be chosen again (its source data never changed).
        if type(NgcFarmDB) == 'table' and NgcFarmDB.recordDraft == farm then NgcFarmDB.recordDraft = nil end
        ns.Session.ReleaseSnapshot(farm.fromPassive, nil)
    else
        if type(NgcFarmDB) == 'table' and NgcFarmDB.recordDraft == farm then NgcFarmDB.recordDraft = nil end
        if out then out:AddMessage('|cffd9a06bNgcFarm|r: recording discarded' .. (farm.continues and ' - the saved farm is unchanged.' or '.')) end
    end
    if self.frame and self.frame:IsShown() then self:Refresh() end
end

-- ---------------------------------------------------------------- Rec: new session or continue
-- Rec is the one place to start recording. Without a saved farm here it starts a new
-- recording at once (as before). With one (Recorder.Nearby: spawn points within 100 yd in the same
-- instance, or only the zone map for a farm without positions) a small window asks: New session
-- (a separate recording, saved as a new farm; the saved farms stay untouched), Continue farm
-- (a new session of the chosen farm, added to it on Save changes) or Cancel (nothing changes).
-- Several farms: you choose one, nothing is picked for you. A resume pictogram beside Rec shows
-- that continuing is possible; clicking it is clicking Rec. While recording, Rec stops as before;
-- while a recording waits to be saved, Rec opens its save window (it is never thrown away here).
-- Availability is worked out on events (zone changes, farms saved / removed, the window opened,
-- a recording or session ended) and, in the session window's existing 1 s refresh, only after
-- you moved CONTEXT_MOVE yards - farm areas have no event of their own.
HUD.CONTEXT_MOVE = 25

local function contextKey()
    local Rec, S = ns.Recorder, ns.Session
    local active = S and S.Current and S.Current() and ((S.IsRunning and S.IsRunning()) or (S.IsPaused and S.IsPaused())) and true or false
    return table.concat({tostring(Rec and Rec.Enabled() or false), tostring(Rec and Rec.IsRecording() or false),
        tostring(Rec and Rec.PendingDraft() ~= nil or false), tostring(active)}, ':')
end

-- Something changed (zone, saved farms, window opened ...): the next look recomputes.
function HUD:MarkRecContext() self.recDirty = true end

-- {list = Recorder.Nearby entries, available = Rec would offer to continue}. Cached until marked,
-- the recording state changes or you moved; force: recompute now (Rec click).
function HUD:RecContext(force)
    local Rec = ns.Recorder
    local c, key = self.recContext, contextKey()
    local x, y, instance
    if ns.MapOverlay and ns.MapOverlay.PlayerWorld then x, y, instance = ns.MapOverlay.PlayerWorld() end
    local moved = c and ((x == nil) ~= (c.x == nil) or (x and (instance ~= c.instance
        or (x - c.x) ^ 2 + (y - c.y) ^ 2 >= HUD.CONTEXT_MOVE ^ 2)))
    if c and not force and not self.recDirty and c.key == key and not moved then return c end
    self.recDirty = nil
    c = {key = key, x = x, y = y, instance = instance, list = {}}
    if Rec and Rec.Enabled() and not Rec.IsRecording() then
        local ok, list = pcall(Rec.Nearby, true)
        if ok and type(list) == 'table' then c.list = list end
    end
    c.areas = 0
    for _, m in ipairs(c.list) do if m.kind == 'area' then c.areas = c.areas + 1 end end
    c.available = #c.list > 0 and not (Rec and Rec.PendingDraft()) and true or false
    self.recContext = c
    return c
end

-- "Saved farm here: Boars" / "3 saved farms in this zone" (a zone match never claims "here").
function HUD.ContextText(ctx)
    local n = #ctx.list
    if n == 1 then
        return (ctx.areas > 0 and 'Saved farm here: ' or 'Saved farm in this zone: ') .. tostring(ctx.list[1].farm.name)
    end
    return n .. ' saved farms ' .. (ctx.areas > 0 and 'here' or 'in this zone')
end

function HUD:RecTooltip(owner)
    local Rec = ns.Recorder
    if Rec and Rec.IsRecording() then return HUD.Tip(owner, 'Stop recording', {'End the recording and open its save window.'}) end
    if Rec and Rec.PendingDraft() then
        local passive = ns.Session.SnapshotPending()
        return HUD.Tip(owner, 'Rec', {{passive and 'A farm summary is open: Rec shows it again.' or 'An unsaved recording is waiting: Rec opens its save window.', warn = true}})
    end
    local ctx = Rec and Rec.Enabled() and self:RecContext() or nil
    local lines = {'Record a new farm or save recent activity.'}
    if ctx and ctx.available then lines[2] = HUD.ContextText(ctx) end
    HUD.Tip(owner, 'Rec', lines)
end

-- Rec (and the resume pictogram): stop, open the waiting recording or summary, or ask. 2.19: in
-- passive mode Rec always asks (Record a farm: start a new recording, save the recent location,
-- continue a saved farm here, cancel); in the other modes it asks only when a saved farm is here.
function HUD:RecClick()
    local Rec = ns.Recorder
    if not Rec then return end
    if Rec.IsRecording() then self:HideStartChoice(); Rec:Stop(false, true)
    elseif Rec.PendingDraft() then self:HideStartChoice(); self:ShowRecordSummary(Rec.PendingDraft())
    elseif Rec.Enabled() then
        local ctx = self:RecContext(true)
        if #ctx.list > 0 or ns.Session.IsPassive() then self:ShowStartChoice(ctx.list)
        else self:HideStartChoice(); Rec:Start() end
    end
    self:Refresh()
end

-- Continue a saved farm directly (a new session added to it on Save changes).
function HUD:ContinueFarm(id)
    local Rec = ns.Recorder
    if not Rec then return false end
    if Rec.PendingDraft() then self:ShowRecordSummary(Rec.PendingDraft()); return false end
    local ok = Rec:Start(id)
    if ok then self:HideStartChoice() end
    self:Refresh()
    return ok
end

local function killsOf(farm) return farm.killCount or #(farm.kills or {}) end
HUD.CHOICE_ROWS, HUD.CHOICE_WIDTH = 8, 320

local function choiceRowSkin(b, selected)
    skin(b, selected and {.16, .11, .08, 1} or {.13, .13, .14, 1}, selected and {GOLD[1], GOLD[2], GOLD[3], 1} or {.27, .27, .29, 1})
    if b.mark then b.mark:SetText(selected and '|cffd9a06b>|r' or '') end
end

local function tip(b, title, line)
    b:SetScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText(title)
        local text = type(line) == 'function' and line() or line
        if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() GameTooltip:Hide() end)
end

function HUD:CreateStartChoice()
    if self.choice then return self.choice end
    local W = HUD.CHOICE_WIDTH
    local p = CreateFrame('Frame', 'NgcFarmStartChoice', UIParent, 'BackdropTemplate')
    p:SetFrameStrata('DIALOG'); try(p, 'SetFrameLevel', 60); try(p, 'SetToplevel', true); p:SetClampedToScreen(true)
    skin(p, {.055, .055, .06, .97}, {.22, .22, .24, 1})
    p:EnableMouse(true); p:SetMovable(true); p:RegisterForDrag('LeftButton')
    p:SetScript('OnDragStart', function(self) self:StartMoving() end)
    p:SetScript('OnDragStop', function(self) self:StopMovingOrSizing() end)
    p:Hide()
    local function text(size, r, g, b)
        local fs = label(p, '', -10, size); fs:SetWidth(W - 20); fs:SetTextColor(r, g, b)
        return fs
    end
    p.title = text(12, GOLD[1], GOLD[2], GOLD[3]); p.title:SetText('Record a farm')
    p.close = flatButton(p, 'X', 20); p.close:SetPoint('TOPRIGHT', -6, -6); p.close:SetSize(20, 18)
    p.close:SetScript('OnClick', function() HUD:HideStartChoice() end)
    -- Start new recording: from now on, nothing from before.
    p.new = flatButton(p, 'Start new recording', W - 20, true)
    p.new:SetScript('OnClick', function() HUD:ChooseNewSession() end)
    tip(p.new, 'Start new recording', 'Records from now on. Earlier activity is not included.')
    p.helpNew = text(9, .58, .58, .6)
    p.helpNew:SetText('Records from now on. Earlier activity is not included.')
    -- Save recent location: the newest place with kills of this passive session.
    p.recent = flatButton(p, 'Save recent location', W - 20)
    p.recent:SetScript('OnClick', function() HUD:ChooseRecent() end)
    try(p.recent, 'SetMotionScriptsWhileDisabled', true)
    tip(p.recent, 'Save recent location', function() return p.recentNote or 'Saves where you just farmed as a farm.' end)
    p.recentInfo = text(10, .92, .92, .92)
    p.recentSub = text(9, .58, .58, .6)
    -- Continue a saved farm here (only when there is one).
    p.sub = text(10, .78, .78, .8)
    p.target = text(10, .92, .92, .92)
    p.helpCont = text(9, .58, .58, .6)
    p.helpCont:SetText('Continue farm: this session is added to the chosen farm when you save it after Stop.')
    p.rows = {}
    p.cont = flatButton(p, 'Continue farm', 112)
    p.cont:SetScript('OnClick', function() HUD:ChooseContinue() end)
    p.cont:SetScript('OnEnter', function(self)
        local farm = p.selected and ns.Recorder.Get(p.selected)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Continue farm')
        GameTooltip:AddLine(farm and ('Continues "' .. tostring(farm.name) .. '".') or 'Choose a farm in the list first.', GOLD[1], GOLD[2], GOLD[3], true)
        GameTooltip:AddLine('A new session of this farm, added to it once when you save after Stop.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    p.cont:SetScript('OnLeave', function() GameTooltip:Hide() end)
    p.cancel = flatButton(p, 'Cancel', 76)
    p.cancel:SetScript('OnClick', function() HUD:HideStartChoice() end)
    UISpecialFrames = UISpecialFrames or {}
    table.insert(UISpecialFrames, 'NgcFarmStartChoice')       -- Escape = Cancel
    self.choice = p
    return p
end

-- Open the choice. list: Recorder.Nearby matches (farms to continue). One farm: it is the one to
-- continue; several: none is chosen until you click one.
function HUD:ShowStartChoice(list)
    local p = self:CreateStartChoice()
    local keep = p:IsShown() and p.selected
    p.list, p.selected = {}, nil
    for i, m in ipairs(list or {}) do
        if i > HUD.CHOICE_ROWS then break end
        p.list[i] = {id = m.farm.id, kind = m.kind, distance = m.distance}
        if keep and m.farm.id == keep then p.selected = keep end
    end
    if #p.list == 1 then p.selected = p.list[1].id end
    p.notice = nil
    self:RenderStartChoice()
    local f = self.frame
    p:SetScale(f and f:GetScale() or 1)
    p:ClearAllPoints()
    if f and f:IsShown() then
        local left = f:GetLeft()
        if left and left * (f:GetScale() or 1) < (HUD.CHOICE_WIDTH + 12) * (p:GetScale() or 1) then
            p:SetPoint('TOPLEFT', f, 'TOPRIGHT', 6, 0)
        else p:SetPoint('TOPRIGHT', f, 'TOPLEFT', -6, 0) end
    else p:SetPoint('CENTER', UIParent, 'CENTER', 0, 80) end
    p:Show(); try(p, 'Raise')
    return p
end

function HUD:HideStartChoice()
    local p = self.choice
    if not p then return end
    p.list, p.selected, p.notice = {}, nil, nil
    if p:IsShown() then p:Hide(); GameTooltip:Hide() end
end

local function clock(t) return type(date) == 'function' and date('%H:%M', t or 0) or tostring(t) end
HUD.Clock = clock
-- Save recent location in the choice: the location, its time, kills and active time; or why not.
function HUD.RecentTexts()
    local S, P = ns.Session, ns.Passive
    local g, s = S.RecentLocation()
    if not g then
        if not (S.PassiveSession() and P) then return nil, 'Passive tracking is off: no recent locations.' end
        return nil, 'No recent kills to save yet.'
    end
    local current = s and s.curSeg == g.id
    local when = current and ('since ' .. clock(g.startedAt)) or (clock(g.startedAt) .. '–' .. clock(g.endedAt))
    local kills = P.Kills(g)
    return P.Label(g), string.format('%s  •  %d kill%s  •  %s active', when, kills, kills == 1 and '' or 's', elapsed(P.Seconds(g))), g
end

-- Lay the choice out: Start new recording, Save recent location (with what it would save),
-- the farms that can be continued here (one removed meanwhile leaves the list, its selection
-- with it) and Continue farm / Cancel.
function HUD:RenderStartChoice()
    local p = self.choice
    if not p then return end
    local Rec = ns.Recorder
    local rows, areas = {}, 0
    for _, e in ipairs(p.list or {}) do
        local farm = Rec and Rec.Get(e.id)
        if farm then
            rows[#rows + 1] = {farm = farm, kind = e.kind, distance = e.distance}
            if e.kind == 'area' then areas = areas + 1 end
        elseif p.selected == e.id then
            p.selected = nil
            p.notice = 'That farm no longer exists. Choose another one or start a new recording.'
        end
    end
    p.shownRows = rows
    local continuing = #(p.list or {}) > 0
    local where = areas > 0 and 'here' or 'in this zone'
    if #rows == 0 then p.sub:SetText('|cffffc470The saved farm is no longer available.|r')
    elseif #rows == 1 then p.sub:SetText('A saved farm is available ' .. where .. '.')
    else p.sub:SetText(#rows .. ' saved farms are available ' .. where .. '.') end
    local selected = p.selected and Rec.Get(p.selected)
    if p.notice and not selected then p.target:SetText('|cffffc470' .. p.notice .. '|r')
    elseif selected then p.target:SetText('Continue farm adds to: |cffffdb87' .. tostring(selected.name) .. '|r')
    else p.target:SetText('Choose the farm to continue, or start a new recording.') end
    local place, detail = HUD.RecentTexts()
    local ready = Rec and Rec.Enabled() and not Rec.IsRecording() and not Rec.PendingDraft()
    p.recentReady = place ~= nil
    p.recentNote = place and 'Saves this location as a farm. You can remove mobs and items first.' or detail
    p.recentInfo:SetText(place and ('|cffececec' .. place .. '|r') or ('|cff8f8f94' .. tostring(detail) .. '|r'))
    p.recentSub:SetText(place and detail or '')
    local W, y = HUD.CHOICE_WIDTH, 10
    local function put(fs, gap)
        try(fs, 'ClearAllPoints'); fs:SetPoint('TOPLEFT', 10, -y)
        local h = try(fs, 'GetStringHeight')
        y = y + ((type(h) == 'number' and h > 0) and h or 12) + (gap or 4)
    end
    local function button(b, gap)
        b:ClearAllPoints(); b:SetPoint('TOPLEFT', 10, -y); y = y + 22 + (gap or 4)
    end
    put(p.title, 10)
    button(p.new, 3); put(p.helpNew, 10)
    button(p.recent, 3); put(p.recentInfo, 1)
    if place then p.recentSub:Show(); put(p.recentSub, 10) else p.recentSub:Hide(); y = y + 8 end
    for _, key in ipairs({'sub', 'target', 'helpCont'}) do if continuing then p[key]:Show() else p[key]:Hide() end end
    if continuing then
        put(p.sub, 6)
        for i, m in ipairs(rows) do
            local b = p.rows[i]
            if not b then
                b = flatButton(p, nil, W - 20)
                b.name = b:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
                b.name:SetPoint('LEFT', b, 'LEFT', 18, 0); b.name:SetWidth(W - 170); b.name:SetJustifyH('LEFT')
                b.name:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', 11); b.name:SetTextColor(.92, .92, .92)
                try(b.name, 'SetWordWrap', false)
                b.mark = b:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
                b.mark:SetPoint('LEFT', b, 'LEFT', 6, 0); b.mark:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', 11)
                b.right = b:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
                b.right:SetPoint('RIGHT', b, 'RIGHT', -8, 0); b.right:SetWidth(118); b.right:SetJustifyH('RIGHT')
                b.right:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', 10); b.right:SetTextColor(.58, .58, .6)
                b:SetScript('OnClick', function(self) HUD:SelectStartFarm(self.farmID) end)
                p.rows[i] = b
            end
            b.farmID = m.farm.id
            b.name:SetText(tostring(m.farm.name))
            b.right:SetText(killsOf(m.farm) .. ' kills  •  ' .. ((m.kind == 'area' and m.distance) and (math.floor(m.distance + .5) .. ' yd') or 'in this zone'))
            choiceRowSkin(b, p.selected == m.farm.id)
            b:ClearAllPoints(); b:SetPoint('TOPLEFT', 10, -y); b:SetSize(W - 20, 22)
            b:Show()
            y = y + 26
        end
        y = y + 2
        put(p.target, 4); put(p.helpCont, 8)
    end
    for i = (continuing and #rows or 0) + 1, #p.rows do p.rows[i]:Hide(); p.rows[i].farmID = nil end
    -- Bottom row: Continue farm (when possible) and Cancel.
    p.cont:ClearAllPoints(); p.cancel:ClearAllPoints()
    if continuing then p.cont:Show(); p.cont:SetPoint('TOPLEFT', 10, -y) else p.cont:Hide() end
    p.cancel:SetPoint('TOPLEFT', W - 86, -y)
    p.new:SetEnabled(ready and true or false)
    p.recent:SetEnabled((ready and place) and true or false)
    p.cont:SetEnabled((ready and selected) and true or false)
    p:SetSize(W, math.floor(y + 22 + 10 + .5))
end

function HUD:SelectStartFarm(id)
    local p = self.choice
    if not (p and p:IsShown()) then return end
    p.notice = nil
    p.selected = (id ~= nil and ns.Recorder.Get(id)) and id or nil
    self:RenderStartChoice()
end

-- Checked again at the click: the farm may be gone, a recording may have started or a
-- recording may wait to be saved meanwhile.
local function choiceReady(self)
    local Rec, p = ns.Recorder, self.choice
    if not (Rec and p and p:IsShown()) then return nil end
    if Rec.IsRecording() or not Rec.Enabled() then self:HideStartChoice(); self:Refresh(); return nil end
    if Rec.PendingDraft() then self:HideStartChoice(); self:ShowRecordSummary(Rec.PendingDraft()); return nil end
    return Rec
end

function HUD:ChooseNewSession()
    local Rec = choiceReady(self)
    if not Rec then return false end
    self:HideStartChoice()
    local ok = Rec:Start()          -- no farm id: a new farm, nothing is added to a saved one
    self:Refresh()
    return ok
end

function HUD:ChooseContinue()
    local Rec = choiceReady(self)
    if not Rec then return false end
    local p = self.choice
    local id = p.selected
    if id == nil or not Rec.Get(id) then
        if id ~= nil then p.notice = 'That farm no longer exists. Choose another one or start a new session.' end
        p.selected = nil
        self:RenderStartChoice()
        return false
    end
    local ok = Rec:Start(id)
    if ok then self:HideStartChoice() else self:RenderStartChoice() end
    self:Refresh()
    return ok
end

-- Save recent location: a stable snapshot of the newest location with kills opens in the summary
-- (Save / Cancel). Its segment waits frozen until then; what happens meanwhile is counted apart.
function HUD:ChooseRecent()
    local Rec = choiceReady(self)
    if not Rec then return false end
    local farm = ns.Session.SnapshotRecent()
    if not farm then self:RenderStartChoice(); return false end
    self:HideStartChoice()
    self:ShowRecordSummary(farm)
    self:Refresh()
    return true
end

-- ---------------------------------------------------------------- R: reset the passive session
-- A short confirmation for one passive session (its id): Reset checks again that the same passive
-- session is still on and no summary of a recent location is open; a mode change closes it.
function HUD:PassiveResetTooltip(owner)
    if ns.Session.SnapshotPending() then
        return HUD.Tip(owner, 'Reset passive session.', {{'Finish or close the farm summary first.', warn = true}})
    end
    HUD.Tip(owner, 'Reset passive session.', {'Clear current counters and recent locations. Saved farms and lifetime kills remain.'})
end

local function say(text) if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r: ' .. text) end end

function HUD:PassiveResetClick()
    local S = ns.Session
    if not S.IsPassive() then return false end
    if S.SnapshotPending() then say('Finish or close the farm summary first.'); return false end
    self:ShowResetConfirm(S.Current().id)
    return true
end

function HUD:CreateResetConfirm()
    if self.confirm then return self.confirm end
    local W = 280
    local p = CreateFrame('Frame', 'NgcFarmResetConfirm', UIParent, 'BackdropTemplate')
    p:SetFrameStrata('DIALOG'); try(p, 'SetFrameLevel', 70); try(p, 'SetToplevel', true); p:SetClampedToScreen(true)
    skin(p, {.055, .055, .06, .97}, {.22, .22, .24, 1})
    p:EnableMouse(true); p:SetMovable(true); p:RegisterForDrag('LeftButton')
    p:SetScript('OnDragStart', function(self) self:StartMoving() end)
    p:SetScript('OnDragStop', function(self) self:StopMovingOrSizing() end)
    p:Hide()
    p.title = label(p, 'Reset passive session?', -12, 12); p.title:SetWidth(W - 20); p.title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    p.text = label(p, 'Current counters and recent-location data will be cleared.', -32, 10); p.text:SetWidth(W - 20)
    p.text:SetTextColor(.85, .85, .87)
    p.reset = flatButton(p, 'Reset', 96, true)
    p.reset:SetPoint('BOTTOMRIGHT', -10, 10)
    p.reset:SetScript('OnClick', function() HUD:ConfirmResetPassive() end)
    p.cancel = flatButton(p, 'Cancel', 76)
    p.cancel:SetPoint('RIGHT', p.reset, 'LEFT', -8, 0)
    p.cancel:SetScript('OnClick', function() HUD:HideResetConfirm() end)
    p:SetSize(W, 92)
    UISpecialFrames = UISpecialFrames or {}
    table.insert(UISpecialFrames, 'NgcFarmResetConfirm')      -- Escape = Cancel
    self.confirm = p
    return p
end

function HUD:ShowResetConfirm(sessionID)
    local p = self:CreateResetConfirm()
    p.sessionID = sessionID
    local f = self.frame
    p:SetScale(f and f:GetScale() or 1)
    p:ClearAllPoints()
    if f and f:IsShown() then p:SetPoint('TOP', f, 'BOTTOM', 0, -6) else p:SetPoint('CENTER', UIParent, 'CENTER', 0, 80) end
    p:Show(); try(p, 'Raise')
    return p
end

function HUD:HideResetConfirm()
    local p = self.confirm
    if not p then return end
    p.sessionID = nil
    if p:IsShown() then p:Hide(); GameTooltip:Hide() end
end

-- Reset: only the passive session the confirmation was opened for (a second click finds none).
function HUD:ConfirmResetPassive()
    local p = self.confirm
    if not (p and p:IsShown() and p.sessionID) then return false end
    local id = p.sessionID
    self:HideResetConfirm()
    local ok, why = ns.Session.ResetPassive(id)
    if ok then say('passive session reset.')
    elseif why == 'summary' then say('Finish or close the farm summary first.')
    else say('passive session not reset: the mode changed meanwhile.') end
    self:MarkRecContext()
    self:Refresh()
    return ok
end

-- The farm lines of the session window: {line1, line2, nil, action} or nil: what the recording
-- adds to (new farm / continued farm with saved + session kills), the active farm ("This
-- session" and "Farm total"), or the unsaved recording ('draft': Rec opens its save window).
function HUD.FarmRow()
    local Rec = ns.Recorder
    local status = Rec and Rec.KillStatus and Rec.KillStatus()
    if status and status.auto and status.farm then
        local g = Rec.Grade(status.saved + status.session, (status.savedSeconds or 0) + (status.seconds or 0))
        return {string.format('This session: |cffececec%d kill%s|r  |cff6f6f74•|r  %s', status.session, status.session == 1 and '' or 's', elapsed(status.seconds)),
            string.format('Farm total: |cffffdb87%d kills|r  |cff6f6f74•|r  %s %s', status.saved + status.session, Rec.GradeIcon(g, 12), g.name), nil, 'farm'}
    end
    if status and not status.auto and Rec.Enabled() then
        if status.continues and status.farm then
            return {REC_ICON .. ' |cffd9a06bContinuing|r  ' .. status.farm.name,
                string.format('%d saved + %d this session = |cffffdb87%d kills|r', status.saved, status.session, status.saved + status.session)}
        end
        return {REC_ICON .. ' |cffd9a06bNew farm|r  (recording)', string.format('%d kills this session', status.session)}
    end
    local draft = Rec and Rec.Enabled() and Rec.PendingDraft()
    if draft then
        local base = HUD.DraftBase(draft)
        return {'|cffffc470Unsaved recording|r  ' .. ((base and base.name) or draft.name or ''), 'Not saved yet: Rec opens the save window.', nil, 'draft'}
    end
    return nil
end

-- The mode line: what the current session counts for.
function HUD.ModeText(r)
    local S = ns.Session
    local context = r and r.context or (S and S.Context and S.Context()) or 'idle'
    if context == 'recording' then
        local status = ns.Recorder and ns.Recorder.KillStatus and ns.Recorder.KillStatus()
        return REC_ICON .. ' |cffff5c5cRecording|r' .. (status and status.continues and status.farm and ('  |cff8f8f94' .. status.farm.name .. '|r') or '  |cff8f8f94new farm|r')
    elseif context == 'farm' then
        local farm = r and r.farm or (S and S.ActiveFarm and S.ActiveFarm())
        return '|cffd9a06bActive farm:|r ' .. tostring(farm and farm.name or '?')
    elseif context == 'passive' then
        local g = r and r.segment
        return '|cff9fd3a8Passive|r  |cff8f8f94' .. (g and ns.Passive and ns.Passive.Label(g) or 'no farm or recording active') .. '|r'
    elseif context == 'session' then
        return '|cffecececSession|r  |cff8f8f94no farm active|r'
    end
    if S and S.PassiveEnabled and not S.PassiveEnabled() then return '|cff8f8f94Passive tracking off|r' end
    return '|cff8f8f94Ready|r'
end

-- Short tag beside the title of the collapsed bar.
function HUD.ModeTag(r)
    local context = r and r.context
    if context == 'passive' then return '  |cff9fd3a8Passive|r' end
    if context == 'farm' then return '  |cffd9a06bFarm|r' end
    return ''
end

-- Status word of the state line.
function HUD.StatusWord(r, autoPaused)
    if r.passive then return autoPaused and 'Passive (idle)' or 'Passive' end
    return r.running and 'Running' or autoPaused and 'Auto-paused' or r.paused and 'Paused' or r.active and 'Stopped' or 'Ready'
end

-- ---------------------------------------------------------------- visibility (2.22)
-- One place decides whether the window is seen (HUD:ApplyVisibility), first match wins:
-- 1. closed with X (or /ngc hud): stays closed, nothing reopens it but opening it again;
-- 2. Hide in combat and in combat: hidden with Hide(), so no mouse area and nothing to click;
-- 3. Show on mouseover: shown, faded out until the cursor is over the window's own rectangle;
-- 4. otherwise shown as usual.
-- Only the alpha / shown state changes: size, position and collapsed state stay, and sessions,
-- recording, passive tracking and their timers run in Core whatever the window shows.
HUD.FADE_IN, HUD.FADE_OUT, HUD.HIDE_DELAY = .15, .2, .3
function HUD.IsOpen() return settings().visible == true end
function HUD.Mouseover() return settings().mouseover == true end
function HUD.HideInCombat() return settings().hideInCombat == true end
-- Combat from the game itself (login, /reload during a fight); kept by the REGEN events after that.
function HUD.CombatNow()
    if type(InCombatLockdown) == 'function' and InCombatLockdown() then return true end
    if type(UnitAffectingCombat) == 'function' and UnitAffectingCombat('player') then return true end
    return false
end
function HUD.InCombat()
    if HUD.combat == nil then HUD.combat = HUD.CombatNow() end
    return HUD.combat
end

-- The cursor over the window's rectangle: the header, texts and buttons are all inside it, so
-- moving between them changes nothing (no flicker). Tooltips are not part of it.
function HUD:CursorOver()
    local f = self.frame
    if not f then return false end
    local over = try(f, 'IsMouseOver')
    if over == nil and type(MouseIsOver) == 'function' then over = MouseIsOver(f) end
    return over and true or false
end
-- Its own pop-ups (Rec's choice, R's confirmation) keep it shown while open.
function HUD:MenuOpen()
    local p, c, m = self.choice, self.confirm, self.menu
    return (p and p:IsShown() or c and c:IsShown() or m and m:IsShown()) and true or false
end
local function mouseDown()
    if type(IsMouseButtonDown) ~= 'function' then return false end
    return (IsMouseButtonDown('LeftButton') or IsMouseButtonDown('RightButton')) and true or false
end

-- A faded-out window takes no clicks; it takes them again as soon as it starts to fade in.
function HUD:SetMouseTaken(on)
    local f = self.frame
    if not f or f.mouseTaken == on then return end
    f.mouseTaken = on
    for _, region in ipairs(f.mouseRegions or {f}) do try(region, 'EnableMouse', on) end
end
function HUD:SetFadeAlpha(a)
    local f = self.frame
    f.fade.alpha = a
    try(f, 'SetAlpha', a)
    self:SetMouseTaken(a > 0)
    if a == 0 then
        -- Nothing hovered is left behind on an unseen window.
        if f.barHit then f.barHit.hovered = false end
        if f.ttlHit then f.ttlHit.hovered = false end
        if f.killsHit then f.killsHit.hovered = false end
        self:CloseMenu()                -- 3.7: an unseen window keeps no menu open
    end
end

-- Every frame while the window is shown (its OnUpdate). Only Show on mouseover does anything:
-- after the cursor leaves, a short delay, then a fade-out; coming back cancels the delay and fades in.
-- Held shown while moving, while a mouse button pressed on it is down, and while its pop-up is open.
function HUD:VisibilityTick(dt)
    local f = self.frame
    local v = f and f.fade
    if not v then return end
    if not HUD.Mouseover() then
        if v.alpha ~= 1 or v.wait then v.wait, v.target = nil, 1; self:SetFadeAlpha(1) end
        return
    end
    local over = self:CursorOver()
    local down = mouseDown()
    if down and not v.down then v.press = over end      -- a press that began on the window
    if not down then v.press = false end
    v.down = down
    local grip = f.grip and f.grip.start
    if over or v.press or f.moving or grip or self:MenuOpen() then
        v.wait, v.target = nil, 1
    elseif v.target == 1 and not v.wait then
        v.wait = HUD.HIDE_DELAY
    end
    if v.wait then
        v.wait = v.wait - (dt or 0)
        if v.wait <= 0 then v.wait, v.target = nil, 0 end
    end
    if v.alpha ~= v.target then
        local a
        if v.target > v.alpha then a = math.min(v.target, v.alpha + (dt or 0) / HUD.FADE_IN)
        else a = math.max(v.target, v.alpha - (dt or 0) / HUD.FADE_OUT) end
        self:SetFadeAlpha(a)
    end
end

-- A move or a resize by the grip in progress ends where it is (a fight hiding the window).
function HUD:EndDrag()
    local f = self.frame
    if not f then return end
    if f.moving then stopMove(f) end
    local g = f.grip
    if g and g.start then
        g:SetScript('OnUpdate', nil); g.start = nil
        HUD:SetScale(f:GetScale() or 1, true)
    end
end

-- reveal: opened or switched on by hand, so the window is seen at first (with Show on mouseover it
-- fades out after the delay unless the cursor is on it). Otherwise (login, /reload, a fight's end)
-- it is seen with Show on mouseover only when the cursor is over it.
function HUD:ApplyVisibility(reveal)
    local f = self.frame
    if not f then return end
    local v = f.fade
    v.wait, v.press = nil, false
    if not HUD.IsOpen() or (HUD.HideInCombat() and HUD.InCombat()) then
        self:EndDrag()
        v.target = HUD.Mouseover() and 0 or 1
        self:SetFadeAlpha(v.target)
        if f:IsShown() then f:Hide() end
        return
    end
    if not HUD.Mouseover() then
        v.target = 1; self:SetFadeAlpha(1)
    elseif reveal then
        v.target = 1; self:SetFadeAlpha(1)
    elseif f:IsShown() and v.alpha > 0 then
        v.target = 1                            -- already seen: the tick decides when it fades
    else
        -- Seen only with the cursor on it, faded in from nothing.
        self:SetFadeAlpha(0)
        v.target = self:CursorOver() and 1 or 0
        if v.target == 1 then self:SetMouseTaken(true) end
    end
    if not f:IsShown() then f:Show() end
end

-- The eye in the header and Options -> Session window: one setting (NgcFarmDB.hud.mouseover).
-- Off at once restores the window and cancels a pending fade.
function HUD:SetMouseover(on)
    settings().mouseover = on and true or false
    self:ApplyVisibility(true)
    self:PaintEye()
    if self.frame and self.frame.eye and self.frame.eye.hovered then self:EyeTooltip(self.frame.eye) end
    if ns.UI and ns.UI.RefreshOptions then ns.UI:RefreshOptions() end
end
-- Options -> Session window. During a fight it applies at once.
function HUD:SetHideInCombat(on)
    settings().hideInCombat = on and true or false
    self:ApplyVisibility()
end
-- Gold border and a gold eye while Show on mouseover is on.
function HUD:PaintEye()
    local eye = self.frame and self.frame.eye
    if not eye then return end
    local on = HUD.Mouseover()
    if on then try(eye, 'SetBackdropBorderColor', .85, .63, .42, 1)
    elseif eye.hovered then try(eye, 'SetBackdropBorderColor', .55, .55, .58, 1)
    else try(eye, 'SetBackdropBorderColor', .27, .27, .29, 1) end
    if eye.icon then
        if on then try(eye.icon, 'SetVertexColor', .85, .63, .42, 1) else try(eye.icon, 'SetVertexColor', .9, .9, .9, 1) end
    end
    eye.active = on
end
function HUD:EyeTooltip(owner)
    HUD.Tip(owner, HUD.Mouseover() and 'Show on mouseover: On' or 'Show on mouseover: Off')
end

-- Show or hide the window and remember it for the next login / reload.
function HUD:SetVisible(on)
    local f = self:Create()
    settings().visible = on and true or false
    self:ApplyVisibility(on)
    if on and f:IsShown() then try(f, 'Raise') end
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

-- Opened / closed by hand: hidden by a fight or faded out still counts as open.
function HUD:Toggle()
    self:Create()
    self:SetVisible(not HUD.IsOpen())
end

-- A saved farm changed (its item list in the main window, a mob removed ...): an open save
-- window that continues it shows the new state at once.
-- The same for the Rec choice (a farm removed meanwhile leaves it) and the resume pictogram.
if ns.Recorder and ns.Recorder.OnChange then
    ns.Recorder.OnChange(function()
        local d = HUD.summary
        if d and d.farm and d:IsShown() then HUD:SummaryRender() end
        HUD:MarkRecContext()
        local p = HUD.choice
        if p and p:IsShown() then
            if ns.Recorder.IsRecording() then HUD:HideStartChoice() else HUD:RenderStartChoice() end
        end
        HUD:Refresh()
    end)
end

local events = CreateFrame('Frame')
events:RegisterEvent('PLAYER_LOGIN')
events:RegisterEvent('PLAYER_ENTERING_WORLD')
-- Zone / subzone changes: saved farms that Rec can continue may differ (no scanning in between).
events:RegisterEvent('ZONE_CHANGED')
events:RegisterEvent('ZONE_CHANGED_INDOORS')
events:RegisterEvent('ZONE_CHANGED_NEW_AREA')
-- Entering / leaving combat (2.22, Hide in combat).
events:RegisterEvent('PLAYER_REGEN_DISABLED')
events:RegisterEvent('PLAYER_REGEN_ENABLED')
pcall(events.RegisterEvent, events, 'MODIFIER_STATE_CHANGED')     -- 3.10: Shift details in tooltips
events:SetScript('OnEvent', function(_, event, key)
    if event == 'MODIFIER_STATE_CHANGED' then
        if type(key) ~= 'string' or key:find('SHIFT') then HUD:ModifierChanged() end
        return
    end
    if event == 'PLAYER_REGEN_DISABLED' or event == 'PLAYER_REGEN_ENABLED' then
        HUD.combat = event == 'PLAYER_REGEN_DISABLED'
        if HUD.HideInCombat() then HUD:ApplyVisibility() end
        return
    end
    HUD:MarkRecContext()
    if event ~= 'PLAYER_LOGIN' and event ~= 'PLAYER_ENTERING_WORLD' then HUD:Refresh(); return end
    HUD.combat = HUD.CombatNow()            -- a /reload during a fight starts in combat
    -- The very first start of the addon shows the session window once; after that
    -- it opens as you left it.
    if settings().visible == nil then settings().visible = true end
    -- A recording not yet saved or discarded before a /reload: ask again.
    if type(NgcFarmDB.recordDraft) == 'table' and not (HUD.summary and HUD.summary:IsShown()) then
        HUD:ShowRecordSummary(NgcFarmDB.recordDraft)
    end
    if settings().visible == true then
        HUD:Create()
        HUD:ApplyVisibility()
    end
end)
