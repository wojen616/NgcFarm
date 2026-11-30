local addon, ns = ...
-- 3.1: pictures of the farm lists and their links.
--   * Media.Button: a square picture (mob portrait or item icon) with a thin edge, a hover
--     state and a left-click that opens the one link window (Media.ShowLink).
--   * Links: Wowhead Forever pages by id, https://www.wowhead.com/forever/npc=<id> and
--     https://www.wowhead.com/forever/item=<id> (checked on wowhead.com: those pages say
--     "WoW Forever"). Built from the id of the clicked record only, never from a name or the
--     target. No valid id: the window says so instead of showing a wrong link.
--   * Item icons: the client's icon of the item id (C_Item.GetItemIconByID). Not loaded yet: a
--     placeholder, then the buttons showing that id are redrawn when the data arrives.
--   * Mob portraits: the NPC's creature display id, learned from a unit whose GUID gives the
--     right NPC id (target, mouseover, nameplates) through a hidden PlayerModel (SetUnit,
--     GetDisplayInfo), stored as numbers in NgcFarmDB.npcDisplays = {[npcID] = displayID} and
--     drawn with SetPortraitTextureFromCreatureDisplayID (a static picture, no 3D model per row).
--     Until a display id is known: SetPortraitTexture from a unit of that NPC that is around now,
--     otherwise a neutral placeholder (still clickable when the NPC id is valid). An NPC id is
--     never used as a texture or model id; frames, textures and unit tokens are never saved.
-- Mocked WoW APIs in the tests: none of this was run in the game client.
local Media = {URL_BASE = 'https://www.wowhead.com/forever/', MAX_DISPLAYS = 3000, PENDING_SECONDS = 2,
    PLACEHOLDER = 'Interface\\Icons\\INV_Misc_QuestionMark', TIP = 'Click for Wowhead Forever link.',
    COPY_HINT = 'Ctrl+C to copy', NO_ID = 'No Wowhead Forever link: this entry has no valid ID.'}
ns.Media = Media
local WHITE = 'Interface\\Buttons\\WHITE8X8'
local EDGE = {.27, .27, .29, 1}

local function try(obj, method, ...)
    local fn = obj and obj[method]
    if type(fn) == 'function' then return fn(obj, ...) end
end
local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end
local function public(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
local function now() return call(GetTime) or 0 end

-- ------------------------------------------------------------------ links
function Media.ValidID(id)
    id = tonumber(id)
    if id and id > 0 and id < 1e8 and id == math.floor(id) then return id end
end
-- kind: 'npc' or 'item'. nil without a valid id.
function Media.URL(kind, id)
    id = Media.ValidID(id)
    if not id or (kind ~= 'npc' and kind ~= 'item') then return nil end
    return Media.URL_BASE .. kind .. '=' .. id
end

local function text(parent, size, r, g, b, width)
    local fs = parent:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
    try(fs, 'SetFont', STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', size)
    try(fs, 'SetTextColor', r, g, b); try(fs, 'SetJustifyH', 'LEFT'); fs:SetWidth(width)
    return fs
end
local function skin(f, bg, edge)
    try(f, 'SetBackdrop', {bgFile = WHITE, edgeFile = WHITE, edgeSize = 1})
    try(f, 'SetBackdropColor', bg[1], bg[2], bg[3], bg[4] or 1)
    try(f, 'SetBackdropBorderColor', edge[1], edge[2], edge[3], edge[4] or 1)
end

-- The one link window (mob portraits and item icons): name, the full link selected in a text
-- box, "Ctrl+C to copy" and a close button. Escape closes it and frees the keyboard; Ctrl+C only
-- copies (the text stays selected, the window stays). Nothing is copied or opened by itself.
function Media.LinkPopup()
    if Media.popup then return Media.popup end
    local f = CreateFrame('Frame', 'NgcFarmLinkPopup', UIParent, 'BackdropTemplate')
    f:SetSize(520, 122); f:SetPoint('CENTER'); try(f, 'SetFrameStrata', 'FULLSCREEN_DIALOG'); try(f, 'SetClampedToScreen', true)
    try(f, 'EnableMouse', true)
    skin(f, {.055, .055, .06, .97}, {.22, .22, .24, 1})
    f.title = text(f, 15, .85, .63, .42, 440); f.title:SetPoint('TOPLEFT', 18, -16); try(f.title, 'SetWordWrap', false)
    f.box = CreateFrame('EditBox', nil, f, 'BackdropTemplate'); skin(f.box, {.08, .08, .09, 1}, EDGE)
    try(f.box, 'SetFontObject', 'ChatFontNormal'); try(f.box, 'SetTextInsets', 7, 7, 0, 0)
    f.box:SetPoint('TOPLEFT', 18, -46); f.box:SetSize(484, 26); try(f.box, 'SetAutoFocus', false)
    f.hint = text(f, 12, .58, .58, .6, 484); f.hint:SetPoint('TOPLEFT', 18, -84)
    local function selectAll() if f.url then try(f.box, 'HighlightText', 0, -1) end end
    f.box:SetScript('OnEscapePressed', function() f:Hide() end)
    f.box:SetScript('OnEnterPressed', function() f:Hide() end)
    f.box:SetScript('OnEditFocusGained', selectAll)
    f.box:SetScript('OnMouseUp', selectAll)
    -- Read-only: typing puts the link back (selected again).
    f.box:SetScript('OnTextChanged', function(self, user)
        if user and f.url and self:GetText() ~= f.url then self:SetText(f.url); selectAll() end
    end)
    f:SetScript('OnHide', function() try(f.box, 'ClearFocus') end)
    local close = CreateFrame('Button', nil, f, 'BackdropTemplate'); skin(close, {.13, .13, .14, 1}, EDGE)
    close:SetSize(24, 22); close:SetPoint('TOPRIGHT', -8, -8)
    if type(close.CreateFontString) == 'function' and type(close.SetFontString) == 'function' then
        local fs = close:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight'); fs:SetPoint('CENTER'); close:SetFontString(fs)
    end
    try(close, 'SetText', 'X')
    close:SetScript('OnClick', function() f:Hide() end)
    f.close = close
    UISpecialFrames = UISpecialFrames or {}; table.insert(UISpecialFrames, 'NgcFarmLinkPopup')
    f:Hide()
    Media.popup = f
    return f
end

-- Show the link of a record: kind 'npc' / 'item', its id, its name (the window's title).
-- Returns the link, or nil (no valid id: a short message instead of a link).
function Media.ShowLink(kind, id, name)
    local f = Media.LinkPopup()
    local url = Media.URL(kind, id)
    f.url = url
    f.title:SetText(type(name) == 'string' and name ~= '' and name or (kind == 'npc' and 'NPC' or 'Item'))
    f:Show(); try(f, 'Raise')
    if url then
        f.box:Show(); f.box:SetText(url); f.hint:SetText(Media.COPY_HINT)
        f.box:SetFocus(); try(f.box, 'HighlightText', 0, -1)
    else
        try(f.box, 'ClearFocus'); f.box:SetText(''); f.box:Hide(); f.hint:SetText(Media.NO_ID)
    end
    return url
end

-- ------------------------------------------------------------------ the picture button
local buttons = setmetatable({}, {__mode = 'k'})      -- every picture button (redrawn when data arrives)
Media.buttons = buttons

local function edgeColor(b, c)
    c = c or EDGE
    try(b.edge, 'SetColorTexture', c[1] or c.r or EDGE[1], c[2] or c.g or EDGE[2], c[3] or c.b or EDGE[3], 1)
end
local function placeholder(b)
    try(b.image, 'SetTexture', Media.PLACEHOLDER); try(b.image, 'SetTexCoord', .08, .92, .08, .92)
    try(b.image, 'SetDesaturated', true); try(b.image, 'SetVertexColor', .55, .55, .58, 1)
    b.placeholder = true
end

-- A square picture of a fixed size: a 1 px edge, the picture inside, a soft highlight on hover.
-- Left-click: the link window for the record shown. The click stays on the picture (the row
-- under it does nothing). The record is set with Media.SetNPC / Media.SetItem on every refill.
function Media.Button(parent, size)
    local b = CreateFrame('Button', nil, parent)
    b:SetSize(size, size)
    b.edge = try(b, 'CreateTexture', nil, 'BACKGROUND'); try(b.edge, 'SetAllPoints'); edgeColor(b)
    b.image = try(b, 'CreateTexture', nil, 'ARTWORK'); try(b.image, 'SetPoint', 'TOPLEFT', 1, -1); try(b.image, 'SetPoint', 'BOTTOMRIGHT', -1, 1)
    try(b, 'SetHighlightTexture', WHITE)
    local hl = try(b, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .12) end
    try(b, 'RegisterForClicks', 'LeftButtonUp')
    b:SetScript('OnClick', function(self, mouse)
        if mouse ~= nil and mouse ~= 'LeftButton' then return end
        if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
        Media.ShowLink(self.kind, self.id, self.name)
    end)
    b:SetScript('OnEnter', function(self)
        if not (GameTooltip and GameTooltip.SetOwner) then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
        GameTooltip:SetText(self.name or (self.kind == 'npc' and 'NPC' or 'Item'))
        GameTooltip:AddLine(Media.TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end end)
    buttons[b] = true
    placeholder(b)
    return b
end

-- Empty a button (a row without a record): no picture of an earlier record, no id.
function Media.Clear(b)
    if not b then return end
    b.kind, b.id, b.name = nil, nil, nil
    edgeColor(b); placeholder(b)
end

-- ------------------------------------------------------------------ item icons
local waitingItems = {}           -- item ids asked for (their icon or quality was not loaded)
local itemListeners = {}
function Media.OnItemLoaded(fn) itemListeners[#itemListeners + 1] = fn end

function Media.ItemIcon(id)
    local icon = C_Item and call(C_Item.GetItemIconByID, id)
    if icon == nil then icon = call(GetItemIcon, id) end
    if public(icon) and (type(icon) == 'number' or (type(icon) == 'string' and icon ~= '')) then return icon end
end
function Media.ItemQuality(id)
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    local _, _, quality = call(info, id)
    if public(quality) and type(quality) == 'number' then return quality end
end
function Media.RequestItem(id)
    if waitingItems[id] then return end
    waitingItems[id] = true
    if C_Item then call(C_Item.RequestLoadItemDataByID, id) end
end

-- Show an item: its icon (placeholder until loaded) and an edge in its quality colour.
function Media.SetItem(b, itemID, name)
    if not b then return end
    local id = Media.ValidID(itemID)
    b.kind, b.id, b.name = 'item', id, name
    edgeColor(b)
    local icon = id and Media.ItemIcon(id)
    if icon then
        try(b.image, 'SetTexture', icon); try(b.image, 'SetTexCoord', .07, .93, .07, .93)
        try(b.image, 'SetDesaturated', false); try(b.image, 'SetVertexColor', 1, 1, 1, 1)
        b.placeholder = nil
    else
        placeholder(b)
    end
    local quality = id and Media.ItemQuality(id)
    local color = quality and quality >= 2 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if color then edgeColor(b, {color.r, color.g, color.b}) end
    if id and (not icon or not quality) then Media.RequestItem(id) end
end

-- Item data arrived: only the buttons showing that id are drawn again, then the listeners.
function Media.ItemLoaded(id)
    id = Media.ValidID(id)
    if not id or not waitingItems[id] then return false end
    waitingItems[id] = nil
    for b in pairs(buttons) do
        if b.kind == 'item' and b.id == id then Media.SetItem(b, id, b.name) end
    end
    for _, fn in ipairs(itemListeners) do pcall(fn, id) end
    return true
end

-- ------------------------------------------------------------------ mob portraits
local function displays(create)
    if type(NgcFarmDB) ~= 'table' then return nil end
    local t = NgcFarmDB.npcDisplays
    if type(t) ~= 'table' then
        if not create then return nil end
        t = {}; NgcFarmDB.npcDisplays = t
    end
    return t
end
function Media.DisplayOf(npcID)
    local t = displays(false)
    local v = t and npcID and t[npcID]
    return type(v) == 'number' and v > 0 and v or nil
end

-- NPC id of a unit, from a readable GUID only (a name is never enough to give a picture).
function Media.UnitNPC(unit)
    local guid = call(UnitGUID, unit)
    if type(guid) ~= 'string' or not public(guid) then return nil end
    local kind, id = guid:match('^(%a+)%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-')
    if kind == 'Creature' or kind == 'Vehicle' then return tonumber(id) end
end

-- A unit of this NPC around now (its GUID checked), or nil.
Media.UNITS = {'target', 'mouseover', 'focus'}
function Media.FindUnit(npcID)
    if not npcID then return nil end
    for _, unit in ipairs(Media.UNITS) do if Media.UnitNPC(unit) == npcID then return unit end end
    for i = 1, 40 do
        local unit = 'nameplate' .. i
        if call(UnitExists, unit) == true and Media.UnitNPC(unit) == npcID then return unit end
    end
end

local function countDisplays(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function redrawNPC(npcID)
    for b in pairs(buttons) do
        if b.kind == 'npc' and b.id == npcID then Media.SetNPC(b, npcID, b.name, b.dim) end
    end
end
function Media.StoreDisplay(npcID, displayID)
    npcID, displayID = Media.ValidID(npcID), Media.ValidID(displayID)
    local t = displays(true)
    if not (t and npcID and displayID) or t[npcID] == displayID then return false end
    if t[npcID] == nil and countDisplays(t) >= Media.MAX_DISPLAYS then return false end
    t[npcID] = displayID
    redrawNPC(npcID)
    return true
end

-- The hidden model that reads a unit's display id (one unit at a time).
function Media.Model()
    if Media.model ~= nil then return Media.model or nil end
    local ok, m = pcall(CreateFrame, 'PlayerModel', nil, UIParent)
    if not ok or type(m) ~= 'table' or type(m.SetUnit) ~= 'function' or type(m.GetDisplayInfo) ~= 'function' then
        Media.model = false
        return nil
    end
    m:SetSize(1, 1); m:SetPoint('BOTTOMLEFT', UIParent, 'BOTTOMLEFT', 0, 0); try(m, 'SetAlpha', 0)
    try(m, 'EnableMouse', false)
    m:SetScript('OnModelLoaded', function(self)
        local npc = self.pendingNPC
        self.pendingNPC = nil
        if not npc then return end
        local id = call(self.GetDisplayInfo, self)
        if public(id) then Media.StoreDisplay(npc, id) end
        try(self, 'ClearModel')
    end)
    Media.model = m
    return m
end

-- Learn the display id of a unit's NPC (once per NPC; attackable NPCs only).
function Media.Capture(unit)
    local npc = Media.UnitNPC(unit)
    if not npc or Media.DisplayOf(npc) then return false end
    if call(UnitIsPlayer, unit) == true then return false end
    local attack = call(UnitCanAttack, 'player', unit)
    if not public(attack) or attack ~= true then return false end
    local t = displays(true)
    if not t or countDisplays(t) >= Media.MAX_DISPLAYS then return false end
    local m = Media.Model()
    if not m then return false end
    if m.pendingNPC and now() - (m.pendingAt or 0) < Media.PENDING_SECONDS then return false end
    m.pendingNPC = nil
    if call(m.SetUnit, m, unit) == false then return false end
    local id = call(m.GetDisplayInfo, m)
    if public(id) and Media.ValidID(id) then
        try(m, 'ClearModel')
        return Media.StoreDisplay(npc, id)
    end
    m.pendingNPC, m.pendingAt = npc, now()        -- read when the model has loaded
    return false
end

-- Show a mob: its portrait (display id, else a unit of it around now, else a placeholder).
-- dim: a greyed picture (a mob taken out of the farm).
function Media.SetNPC(b, npcID, name, dim)
    if not b then return end
    local id = Media.ValidID(npcID)
    b.kind, b.id, b.name, b.dim = 'npc', id, name, dim
    edgeColor(b)
    local shown = false
    local display = id and Media.DisplayOf(id)
    if display and type(SetPortraitTextureFromCreatureDisplayID) == 'function' then
        shown = pcall(SetPortraitTextureFromCreatureDisplayID, b.image, display)
    end
    if not shown and id and type(SetPortraitTexture) == 'function' then
        local unit = Media.FindUnit(id)
        if unit then
            shown = pcall(SetPortraitTexture, b.image, unit, true)
            Media.Capture(unit)
        end
    end
    if shown then
        -- The client draws a round portrait: its middle square fills the frame.
        try(b.image, 'SetTexCoord', .15, .85, .15, .85)
        try(b.image, 'SetDesaturated', dim and true or false); try(b.image, 'SetVertexColor', 1, 1, 1, dim and .6 or 1)
        b.placeholder = nil
    else
        placeholder(b)
    end
end

-- ------------------------------------------------------------------ events
local events = CreateFrame('Frame')
for _, event in ipairs({'GET_ITEM_INFO_RECEIVED', 'ITEM_DATA_LOAD_RESULT', 'PLAYER_TARGET_CHANGED',
    'UPDATE_MOUSEOVER_UNIT', 'NAME_PLATE_UNIT_ADDED'}) do pcall(events.RegisterEvent, events, event) end
events:SetScript('OnEvent', function(_, event, a, b)
    if event == 'GET_ITEM_INFO_RECEIVED' or event == 'ITEM_DATA_LOAD_RESULT' then
        if b ~= false then Media.ItemLoaded(a) end
    elseif event == 'PLAYER_TARGET_CHANGED' then Media.Capture('target')
    elseif event == 'UPDATE_MOUSEOVER_UNIT' then Media.Capture('mouseover')
    elseif event == 'NAME_PLATE_UNIT_ADDED' then Media.Capture(a) end
end)
Media.events = events
