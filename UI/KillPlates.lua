local _, ns = ...
-- "K: 127" beside a mob's nameplate health bar: your kills of that NPC id (Core/Kills.lua).
-- Options -> Your data -> "Show kill counts on nameplates" (NgcFarmDB.killPlates, on unless
-- set to false). Hiding the labels does not stop the counting.
-- One small label per nameplate frame, made the first time the frame is shown and reused when
-- the game gives the frame to another unit. It is our own frame on the nameplate (never a
-- Blizzard element changed or moved), takes no mouse clicks, and is anchored right of the
-- health bar, past anything already there (e.g. the level box), so it does not cover the name,
-- the health bar, the cast bar or the icons.
-- Updated only by events: a nameplate added or removed, a kill of that NPC id, the option.
local P = {active = {}, X = 4, SIZE = 9, COLOR = {.85, .63, .42, .9}}
ns.KillPlates = P
local labels = setmetatable({}, {__mode = 'k'})     -- nameplate frame -> label frame

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end
local function public(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
local function forbidden(f) return f ~= nil and type(f.IsForbidden) == 'function' and f:IsForbidden() == true end
local function region(f) return type(f) == 'table' and type(f.SetPoint) == 'function' end

function P.Enabled() return not (type(NgcFarmDB) == 'table' and NgcFarmDB.killPlates == false) end

function P.Text(n) return 'K: ' .. tostring(math.floor(tonumber(n) or 0)) end

-- The health bar to sit beside: Ellesmere's own plate when it replaces Blizzard's, otherwise
-- the Blizzard UnitFrame's bar (or the UnitFrame / nameplate itself as the last resort).
-- Second result: the frames whose pieces may already sit right of the bar (searched below).
local function anchorOf(base, unit)
    local eui = _G.EllesmereNameplates_NS
    local custom = eui and eui.plates and eui.plates[unit]
    if type(custom) == 'table' and custom.unit == unit then
        for _, key in ipairs({'health', 'healthBar', 'HealthBar'}) do
            if region(custom[key]) and not forbidden(custom[key]) then return custom[key], {custom, custom[key]}, eui end
        end
        if region(custom) and not forbidden(custom) then return custom, {}, eui end
    end
    local frame = base.UnitFrame
    if frame and not forbidden(frame) then
        for _, key in ipairs({'healthBar', 'HealthBar', 'healthbar'}) do
            if region(frame[key]) and not forbidden(frame[key]) then return frame[key], {frame, frame[key]} end
        end
        return frame, {}
    end
    return base, {}
end

-- Room already taken right of the bar, in pixels: WoW Forever's level box (5 + 28 right of the
-- bar on Blizzard's plates), a border, a level text ... Every shown child or region of the plate
-- that starts at the bar's right edge, overlaps it vertically and ends at most MAX_SIDE further
-- is cleared. Measured once per placement (a nameplate shown, or rebuilt by an addon).
P.MAX_SIDE = 80
local function method(f, name) return type(f) == 'table' and type(f[name]) == 'function' end
local function rightClearance(bar, roots, eui)
    local reserve = 0
    if eui and type(eui.NP_ClassicBarReserve) == 'function' then        -- Ellesmere says how much itself
        local ok, _, r = pcall(eui.NP_ClassicBarReserve)
        if ok and type(r) == 'number' and r > 0 and r < P.MAX_SIDE then reserve = r end
    end
    if not (method(bar, 'GetRight') and method(bar, 'GetTop') and method(bar, 'GetBottom')) then return reserve end
    local right, top, bottom = bar:GetRight(), bar:GetTop(), bar:GetBottom()
    if type(right) ~= 'number' or type(top) ~= 'number' or type(bottom) ~= 'number' then return reserve end
    local function check(r)
        if r == bar or forbidden(r) or not method(r, 'IsShown') or not r:IsShown() or not method(r, 'GetLeft') then return end
        local ok, l, rr, t, b = pcall(function() return r:GetLeft(), r:GetRight(), r:GetTop(), r:GetBottom() end)
        if not ok or type(l) ~= 'number' or type(rr) ~= 'number' or type(t) ~= 'number' or type(b) ~= 'number' then return end
        if l >= right - 2 and rr > right and rr - right <= P.MAX_SIDE and b < top and t > bottom then
            reserve = math.max(reserve, rr - right)
        end
    end
    for _, root in ipairs(roots) do
        if not forbidden(root) then
            if method(root, 'GetChildren') then for _, c in ipairs({root:GetChildren()}) do check(c) end end
            if method(root, 'GetRegions') then for _, c in ipairs({root:GetRegions()}) do check(c) end end
        end
    end
    return reserve
end

local function labelFor(base)
    local label = labels[base]
    if label then return label end
    label = CreateFrame('Frame', nil, base)
    label:SetSize(1, 1)
    if label.EnableMouse then label:EnableMouse(false) end
    if label.SetMouseClickEnabled then pcall(label.SetMouseClickEnabled, label, false) end
    label.text = label:CreateFontString(nil, 'OVERLAY', 'GameFontNormalSmall')
    label.text:SetPoint('LEFT', label, 'LEFT')
    local font = label.text.GetFont and label.text:GetFont()
    if font then label.text:SetFont(font, P.SIZE, 'OUTLINE') end
    label.text:SetTextColor(P.COLOR[1], P.COLOR[2], P.COLOR[3], P.COLOR[4])
    if label.text.SetJustifyH then label.text:SetJustifyH('LEFT') end
    label:Hide()
    labels[base] = label
    return label
end

-- NPC id of the unit on a nameplate, from its GUID only (players, pets and hidden GUIDs: nil).
local function npcOf(unit)
    if call(UnitIsPlayer, unit) == true then return nil end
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

function P:Update(unit)
    local a = self.active[unit]
    if not a then return end
    local label = labels[a.base]
    if not P.Enabled() or not a.npc then if label then label:Hide() end; return end
    if forbidden(a.base) then return end
    local n = ns.Kills and ns.Kills.Count(a.npc) or 0
    if not wanted(unit, a.npc, n) then if label then label:Hide() end; return end
    label = labelFor(a.base)
    local text = P.Text(n)
    if label.shownText ~= text then label.text:SetText(text); label.shownText = text end
    local anchor, roots, eui = anchorOf(a.base, unit)
    if label.anchor ~= anchor then
        local x = P.X + rightClearance(anchor, roots, eui)
        label:ClearAllPoints(); label:SetPoint('LEFT', anchor, 'RIGHT', x, 0); label.anchor = anchor
    end
    local level = (anchor.GetFrameLevel and anchor:GetFrameLevel()) or (a.base.GetFrameLevel and a.base:GetFrameLevel()) or 0
    label:SetFrameLevel(level + 2)
    label:Show()
end

-- A nameplate given to a unit (also a frame reused by the game for another unit): the NPC id
-- and the text are always worked out again.
function P:AddUnit(unit)
    if type(unit) ~= 'string' then return end
    local api = C_NamePlate
    local base = api and type(api.GetNamePlateForUnit) == 'function' and call(api.GetNamePlateForUnit, unit)
    if not base then self.active[unit] = nil; return end
    for other, a in pairs(self.active) do                -- a frame belongs to one unit only
        if a.base == base and other ~= unit then self.active[other] = nil end
    end
    self.active[unit] = {base = base, npc = npcOf(unit)}
    self:Update(unit)
    -- Nameplate addons may build their own plate a moment later: place the label again then.
    if C_Timer and type(C_Timer.After) == 'function' then
        C_Timer.After(0, function()
            local a = self.active[unit]
            if a and a.base == base then
                local label = labels[base]
                if label then label.anchor = nil end
                self:Update(unit)
            end
        end)
    end
end

function P:RemoveUnit(unit)
    local a = self.active[unit]
    if a and labels[a.base] then labels[a.base]:Hide() end
    self.active[unit] = nil
end

-- Every visible label of one NPC id (nil: all of them).
function P:Refresh(npc)
    for unit, a in pairs(self.active) do
        if npc == nil or a.npc == npc then self:Update(unit) end
    end
end

-- GUIDs hidden when the nameplate came up: try again (after combat, or the unit changed).
function P:Resolve(unit)
    local a = self.active[unit]
    if not a then return end
    a.npc = npcOf(unit) or a.npc
    self:Update(unit)
end

function P:SetEnabled(on)
    if type(NgcFarmDB) ~= 'table' then return end
    NgcFarmDB.killPlates = on and true or false
    self:Refresh()
end

function P:Scan()
    local api = C_NamePlate
    if not api or type(api.GetNamePlates) ~= 'function' then return end
    for _, base in ipairs(call(api.GetNamePlates) or {}) do
        if base.namePlateUnitToken then self:AddUnit(base.namePlateUnitToken) end
    end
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
