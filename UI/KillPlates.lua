local _, ns = ...
-- "K: 5" beside a mob's nameplate health bar: your recorded kills of that NPC id (Core/Kills.lua).
-- Options -> Your data -> "Show kill counts on nameplates" (NgcFarmDB.killPlates, on unless
-- set to false). Hiding the labels does not stop the counting.
-- One small label per nameplate frame, made the first time the frame is shown and reused when
-- the game gives the frame to another unit. It is our own frame on the nameplate (never a
-- Blizzard element changed or moved), takes no mouse clicks, and is anchored right of the
-- health bar, past anything already there (e.g. the level box), so it does not cover the name,
-- the health bar, the cast bar or the icons.
-- Updated only by events: a nameplate added or removed, a kill of that NPC id, the option.
--
-- 2.15.2: on this client (12.x engine) the position of a nameplate's pieces can come back as
-- secret values. Measuring the room right of the bar compared them, the comparison raised an
-- error, and the label was never shown. Every read of a position is now checked, a failed or
-- secret measurement falls back to the known room (WoW Forever's level box, or what
-- EllesmereUINameplates reports), and the label is shown whatever the measurement did.
local P = {active = {}, X = 4, SIZE = 10, COLOR = {.95, .78, .52, 1}}
ns.KillPlates = P
local labels = setmetatable({}, {__mode = 'k'})     -- nameplate frame -> label frame

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end
local function public(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
-- A plain number: not secret (a secret number is still of type 'number', but any comparison or
-- arithmetic on it raises an error).
local function number(v) return type(v) == 'number' and public(v) and v == v end
local function forbidden(f)
    if f == nil or type(f.IsForbidden) ~= 'function' then return false end
    local ok, v = pcall(f.IsForbidden, f)
    return ok and (not public(v) or v == true)
end
local function region(f) return type(f) == 'table' and type(f.SetPoint) == 'function' end
local function method(f, name) return type(f) == 'table' and type(f[name]) == 'function' end

function P.Enabled() return not (type(NgcFarmDB) == 'table' and NgcFarmDB.killPlates == false) end

function P.Text(n) return 'K: ' .. tostring(math.floor(tonumber(n) or 0)) end

-- Debug (/ngc debug): one line per label placement and per kill, never per frame.
local function debugOn() return type(NgcFarmDB) == 'table' and NgcFarmDB.debug == true end
local function log(text)
    if not debugOn() then return end
    local chat = DEFAULT_CHAT_FRAME
    if chat and chat.AddMessage then chat:AddMessage('|cffd9a06bNgcFarm|r |cff8f8f94[plates]|r ' .. text) end
end
P.Log = log

-- The Ellesmere plate of a unit (enemy or friendly), when it replaces Blizzard's.
local function ellesmere(unit)
    local eui = _G.EllesmereNameplates_NS
    if type(eui) ~= 'table' then return nil end
    for _, list in ipairs({eui.plates, eui.friendlyPlates}) do
        local custom = type(list) == 'table' and list[unit]
        if type(custom) == 'table' and custom.unit == unit then return custom, eui end
    end
    return nil, eui
end

-- The health bar to sit beside: Ellesmere's own plate when it replaces Blizzard's, otherwise
-- the Blizzard UnitFrame's bar (or the UnitFrame / nameplate itself as the last resort).
-- Second result: the frames whose pieces may already sit right of the bar (searched below);
-- third: Ellesmere's namespace when the bar is one of its plates; fourth: a short name of the
-- anchor for the debug lines.
local function anchorOf(base, unit)
    local custom, eui = ellesmere(unit)
    if custom then
        for _, key in ipairs({'health', 'healthBar', 'HealthBar'}) do
            if region(custom[key]) and not forbidden(custom[key]) then return custom[key], {custom, custom[key]}, eui, 'Ellesmere bar' end
        end
        if region(custom) and not forbidden(custom) then return custom, {}, eui, 'Ellesmere plate' end
    end
    local frame = base.UnitFrame
    if frame and not forbidden(frame) then
        for _, key in ipairs({'healthBar', 'HealthBar', 'healthbar'}) do
            if region(frame[key]) and not forbidden(frame[key]) then return frame[key], {frame, frame[key]}, nil, 'Blizzard bar' end
        end
        local box = frame.HealthBarsContainer
        if type(box) == 'table' and region(box.healthBar) and not forbidden(box.healthBar) then
            return box.healthBar, {frame, box, box.healthBar}, nil, 'Blizzard bar'
        end
        return frame, {}, nil, 'Blizzard frame'
    end
    return base, {}, nil, 'nameplate'
end

-- Room already taken right of the bar, in pixels: WoW Forever's level box (5 + 28 right of the
-- bar on Blizzard's plates), a border, a level text ... Every shown child or region of the plate
-- that starts at the bar's right edge, overlaps it vertically and ends at most MAX_SIDE further
-- is cleared. Measured once per placement (a nameplate shown, or rebuilt by an addon).
-- Positions that are secret, missing or refused count as unknown: nothing is compared then, and
-- the known room is used (Ellesmere's own number, or the level box on Blizzard's plates).
P.MAX_SIDE = 80
P.LEVEL_BOX = 33                                    -- WoW Forever: 5 gap + 28 wide
local function measure(bar, roots)
    if not (method(bar, 'GetRight') and method(bar, 'GetTop') and method(bar, 'GetBottom')) then return nil end
    local ok, right, top, bottom = pcall(function() return bar:GetRight(), bar:GetTop(), bar:GetBottom() end)
    if not (ok and number(right) and number(top) and number(bottom)) then return nil end
    local reserve = 0
    local function check(r)
        if r == bar or forbidden(r) or not method(r, 'IsShown') or not method(r, 'GetLeft') then return end
        local okShown, shown = pcall(r.IsShown, r)
        if not okShown or not public(shown) or shown ~= true then return end
        local okRect, l, rr, t, b = pcall(function() return r:GetLeft(), r:GetRight(), r:GetTop(), r:GetBottom() end)
        if not (okRect and number(l) and number(rr) and number(t) and number(b)) then return end
        if l >= right - 2 and rr > right and rr - right <= P.MAX_SIDE and b < top and t > bottom then
            reserve = math.max(reserve, rr - right)
        end
    end
    for _, root in ipairs(roots) do
        if not forbidden(root) then
            if method(root, 'GetChildren') then
                local list = {pcall(root.GetChildren, root)}
                if list[1] then for i = 2, #list do check(list[i]) end end
            end
            if method(root, 'GetRegions') then
                local list = {pcall(root.GetRegions, root)}
                if list[1] then for i = 2, #list do check(list[i]) end end
            end
        end
    end
    return reserve
end
local function rightClearance(bar, roots, eui)
    local known
    if eui then                                     -- Ellesmere says how much itself
        known = 0
        if type(eui.NP_ClassicBarReserve) == 'function' then
            local ok, _, r = pcall(eui.NP_ClassicBarReserve)
            if ok and number(r) and r > 0 and r < P.MAX_SIDE then known = r end
        end
    end
    local okMeasure, measured = pcall(measure, bar, roots)
    if okMeasure and number(measured) then
        return math.max(known or 0, measured), known and 'reported+measured' or 'measured'
    end
    if known then return known, 'reported' end
    return P.LEVEL_BOX, 'level box (position unreadable)'
end
P.RightClearance = rightClearance

local function labelFor(base)
    local label = labels[base]
    if label then return label end
    label = CreateFrame('Frame', nil, base)
    label:SetSize(1, 1)
    if label.EnableMouse then label:EnableMouse(false) end
    if label.SetMouseClickEnabled then pcall(label.SetMouseClickEnabled, label, false) end
    if label.SetMouseMotionEnabled then pcall(label.SetMouseMotionEnabled, label, false) end
    label.text = label:CreateFontString(nil, 'OVERLAY', 'GameFontNormalSmall')
    label.text:SetPoint('LEFT', label, 'LEFT')
    local font = label.text.GetFont and label.text:GetFont()
    if font then label.text:SetFont(font, P.SIZE, 'OUTLINE') end
    label.text:SetTextColor(P.COLOR[1], P.COLOR[2], P.COLOR[3], P.COLOR[4])
    if label.text.SetJustifyH then label.text:SetJustifyH('LEFT') end
    if label.text.SetShadowOffset then label.text:SetShadowOffset(1, -1) end
    label:Hide()
    labels[base] = label
    return label
end

-- NPC id of the unit on a nameplate, from its GUID only (players, pets and hidden GUIDs: nil).
local function npcOf(unit)
    local player = call(UnitIsPlayer, unit)
    if not public(player) or player == true then return nil end
    local guid = call(UnitGUID, unit)
    return ns.Kills and ns.Kills.NPCID(guid) or nil
end

-- Mobs only: an NPC you can attack (or one you already killed, e.g. a hostile turned friendly).
local function wanted(unit, npc, n)
    if not npc then return false end
    if n > 0 then return true end
    local attack = call(UnitCanAttack, 'player', unit)
    return not (public(attack) and attack == false)
end

-- Anchor the label right of the bar. Never stops the label from showing: a placement that
-- fails keeps the label beside the nameplate itself.
local function place(label, a, unit)
    local anchor, roots, eui, kind = anchorOf(a.base, unit)
    if label.anchor == anchor then return end
    local okClear, x, how = pcall(rightClearance, anchor, roots, eui)
    if not okClear then x, how = P.LEVEL_BOX, 'level box (measurement failed)' end
    x = P.X + x
    local ok = pcall(function()
        label:ClearAllPoints(); label:SetPoint('LEFT', anchor, 'RIGHT', x, 0)
        if method(anchor, 'GetFrameStrata') and method(label, 'SetFrameStrata') then
            local strata = anchor:GetFrameStrata()
            if type(strata) == 'string' and public(strata) then label:SetFrameStrata(strata) end
        end
        local level = (method(anchor, 'GetFrameLevel') and anchor:GetFrameLevel()) or (method(a.base, 'GetFrameLevel') and a.base:GetFrameLevel()) or 0
        if not number(level) then level = 0 end
        label:SetFrameLevel(math.min(level + 5, 9000))
    end)
    if ok then
        label.anchor = anchor
        log(string.format('%s: npc %s, K: %d, on %s +%d px (%s)', unit, tostring(a.npc), a.count or 0, kind, x, how))
    else
        pcall(function() label:ClearAllPoints(); label:SetPoint('LEFT', a.base, 'RIGHT', P.X, 0) end)
        label.anchor = nil
        log(string.format('%s: npc %s, could not anchor to the %s; beside the nameplate instead', unit, tostring(a.npc), kind))
    end
end

function P:Update(unit)
    local a = self.active[unit]
    if not a then return end
    local label = labels[a.base]
    if not P.Enabled() or not a.npc then if label then label:Hide() end; return end
    if forbidden(a.base) then return end
    local n = ns.Kills and ns.Kills.Count(a.npc) or 0
    a.count = n
    if not wanted(unit, a.npc, n) then if label then label:Hide() end; return end
    label = labelFor(a.base)
    local text = P.Text(n)
    if label.shownText ~= text then label.text:SetText(text); label.shownText = text end
    place(label, a, unit)
    label:SetAlpha(1)
    label:Show()
end

-- A nameplate given to a unit (also a frame reused by the game for another unit): the NPC id,
-- the text and the position are always worked out again.
function P:AddUnit(unit)
    if type(unit) ~= 'string' then return end
    local api = C_NamePlate
    local base = api and type(api.GetNamePlateForUnit) == 'function' and call(api.GetNamePlateForUnit, unit)
    if not base then self.active[unit] = nil; return end
    for other, a in pairs(self.active) do                -- a frame belongs to one unit only
        if a.base == base and other ~= unit then self.active[other] = nil end
    end
    local label = labels[base]
    if label then label:Hide(); label.anchor = nil end   -- nothing of the last unit is kept
    local npc = npcOf(unit)
    self.active[unit] = {base = base, npc = npc}
    if not npc then
        local player = call(UnitIsPlayer, unit)
        log(string.format('%s: no label (%s)', unit, (public(player) and player == true) and 'player' or 'NPC id not readable now'))
    end
    self:Update(unit)
    -- Nameplate addons may build their own plate a moment later: place the label again then.
    if C_Timer and type(C_Timer.After) == 'function' then
        C_Timer.After(0, function()
            local a = self.active[unit]
            if a and a.base == base then
                local l = labels[base]
                if l then l.anchor = nil end
                self:Update(unit)
            end
        end)
    end
end

function P:RemoveUnit(unit)
    local a = self.active[unit]
    local label = a and labels[a.base]
    if label then label:Hide(); label.anchor = nil end
    self.active[unit] = nil
end

-- Every visible label of one NPC id (nil: all of them).
function P:Refresh(npc)
    for unit, a in pairs(self.active) do
        if npc == nil or a.npc == npc then self:Update(unit) end
    end
end

-- GUIDs hidden when the nameplate came up: try again (after combat, or the unit changed).
-- Only this unit's own id is used; nothing of an earlier unit of the frame is kept.
function P:Resolve(unit)
    local a = self.active[unit]
    if not a then return end
    a.npc = npcOf(unit)
    self:Update(unit)
end

function P:SetEnabled(on)
    if type(NgcFarmDB) ~= 'table' then return end
    NgcFarmDB.killPlates = on and true or false
    if on then self:Scan() else self:Refresh() end
    log(on and 'labels on' or 'labels off (kills are still counted)')
end

-- Every nameplate on screen (login, /reload, the option turned on). Plates without a unit token
-- are skipped: the NAME_PLATE_UNIT_ADDED that gives them one adds them.
function P:Scan()
    local api = C_NamePlate
    if not api or type(api.GetNamePlates) ~= 'function' then self:Refresh(); return end
    local seen = {}
    for _, base in ipairs(call(api.GetNamePlates) or {}) do
        local unit = type(base) == 'table' and base.namePlateUnitToken
        if type(unit) == 'string' and public(unit) then seen[unit] = true; self:AddUnit(unit) end
    end
    for unit in pairs(self.active) do                   -- plates known from events but not listed
        if not seen[unit] then self:Update(unit) end
    end
end

-- /ngc plates: one look at every nameplate label (for a test in the game).
function P:Report(print)
    print = print or function() end
    local total, types = 0, 0
    if ns.Kills and ns.Kills.Summary then total, types = ns.Kills.Summary() end
    print(string.format('Kill labels: %s. Recorded: %d kills, %d NPC types.', P.Enabled() and 'on' or 'off', total, types))
    local count = 0
    for unit, a in pairs(self.active) do
        count = count + 1
        local label = labels[a.base]
        local state = 'no label'
        if label then
            local okV, visible = pcall(label.IsVisible or label.IsShown, label)
            state = (label:IsShown() and 'shown' or 'hidden') .. ((okV and visible == false and label:IsShown()) and ' (parent hidden)' or '')
                .. ' "' .. tostring(label.shownText) .. '"'
        end
        print(string.format('  %s: npc %s, K: %d, %s', unit, tostring(a.npc), ns.Kills and a.npc and ns.Kills.Count(a.npc) or 0, state))
    end
    if count == 0 then print('  No nameplates known right now.') end
end

if ns.Kills and ns.Kills.OnChange then ns.Kills.OnChange(function(npc) P:Refresh(npc) end) end

local events = CreateFrame('Frame')
for _, event in ipairs({'PLAYER_ENTERING_WORLD', 'NAME_PLATE_UNIT_ADDED', 'NAME_PLATE_UNIT_REMOVED', 'UNIT_FACTION',
    'PLAYER_REGEN_ENABLED'}) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript('OnEvent', function(_, event, unit)
    if event == 'PLAYER_ENTERING_WORLD' then P:Scan()
    elseif event == 'NAME_PLATE_UNIT_ADDED' then P:AddUnit(unit)
    elseif event == 'NAME_PLATE_UNIT_REMOVED' then P:RemoveUnit(unit)
    elseif event == 'UNIT_FACTION' then if P.active[unit] then P:Update(unit) end
    elseif event == 'PLAYER_REGEN_ENABLED' then
        for u, a in pairs(P.active) do if not a.npc then P:Resolve(u) end end
    end
end)
P.events = events
