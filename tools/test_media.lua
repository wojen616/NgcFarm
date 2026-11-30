-- 3.1: pictures and links of the farm lists (UI/Media.lua): Wowhead Forever links, the one link
-- window, item icons (loaded later), mob portraits (display id, a unit around, a model of the NPC id).
-- Run with any Lua 5.1-compatible interpreter or via test_media.py.
-- Mocked WoW APIs only: nothing here was run in the game client.
ROOT = ROOT or (arg and arg[0] and arg[0]:match('^(.*)[/\\]tools[/\\][^/\\]+$')) or '.'
local loadchunk = loadstring or load

local function read(name)
    for _, dir in ipairs({'Core/', 'Data/', 'UI/'}) do
        local f = io.open(ROOT .. '/' .. dir .. name, 'rb')
        if f then local text = f:read('*a'); f:close(); return text end
    end
    error('addon file not found: ' .. name)
end

local guids, exists, icons, displays, portraits, requested, modelUnit, modelDisplay, made, rowDisplay
local function fresh()
    ns = {}; NgcFarmDB = {}; UISpecialFrames = nil; issecretvalue = nil
    guids, exists, icons, displays, portraits, requested, made = {}, {}, {}, {}, {}, {}, {}
    modelUnit, modelDisplay, rowDisplay = nil, nil, {}
    local M = {}; M.__index = M
    local noop = function() end
    function M:SetScript(k, v) self.scripts[k] = v end
    function M:RegisterEvent(k) self.events[k] = true end
    function M:SetText(v) self.text = v end
    function M:GetText() return self.text end
    function M:SetSize(w, h) self.width, self.height = w, h end
    function M:SetWidth(w) self.width = w end
    function M:SetPoint(...) self.point = {...} end
    function M:Show() local was = self.shown; self.shown = true; if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
    function M:Hide() self.shown = false; if self.scripts.OnHide then self.scripts.OnHide(self) end end
    function M:IsShown() return self.shown end
    function M:SetFocus() self.focused = true end
    function M:ClearFocus() self.focused = false end
    function M:HighlightText(a, b) self.highlight = {a, b} end
    function M:SetTexture(t) self.texture = t; self.portrait = nil end
    function M:SetTexCoord(...) self.coords = {...} end
    function M:SetDesaturated(v) self.desaturated = v end
    function M:SetVertexColor(...) self.vertex = {...} end
    function M:SetColorTexture(...) self.color = {...}; self.texture = 'color'; self.portrait = nil end
    function M:CreateTexture() local t = CreateFrame('Texture'); return t end
    function M:CreateFontString() return CreateFrame('FontString') end
    function M:SetOwner(owner) self.owner = owner; self.lines = {} end
    function M:AddLine(t) self.lines = self.lines or {}; self.lines[#self.lines + 1] = t end
    function M:SetUnit(unit) modelUnit = unit; return true end
    function M:GetDisplayInfo() if self.row then return self.creature and rowDisplay[self.creature] or 0 end return modelDisplay end
    function M:ClearModel() if self.row then self.creature = nil else modelUnit = nil end end
    function M:SetCreature(id) self.row = true; self.creature = id; self.asked = (self.asked or 0) + 1 end
    function M:SetPortraitZoom(z) self.zoom = z end
    function M:SetFrameLevel(v) self.level = v end
    function M:GetFrameLevel() return self.level or 1 end
    function M:EnableMouse(v) self.mouse = v end
    function M:SetDesaturation(v) self.desat = v end
    function M:SetModelAlpha(v) self.alpha = v end
    for _, k in ipairs({'SetFont', 'SetTextColor', 'SetJustifyH', 'SetFrameStrata', 'SetClampedToScreen',
        'SetBackdrop', 'SetBackdropColor', 'SetBackdropBorderColor', 'SetFontObject', 'SetTextInsets', 'SetAutoFocus', 'EnableMouseWheel', 'SetCamDistanceScale', 'SetPosition', 'SetRotation',
        'SetAllPoints', 'SetHighlightTexture', 'RegisterForClicks', 'SetWordWrap', 'SetFontString', 'Raise', 'SetAlpha'}) do M[k] = noop end
    function CreateFrame(kind, name)
        local f = setmetatable({scripts = {}, events = {}, shown = true, kind = kind}, M)
        if kind ~= 'PlayerModel' then f.SetUnit, f.GetDisplayInfo, f.SetCreature = nil, nil, nil end
        if name then _G[name] = f end
        made[#made + 1] = f
        return f
    end
    UIParent = CreateFrame('Frame'); GameTooltip = CreateFrame('GameTooltip')
    function GameTooltip:Hide() self.shown = false end
    function UnitGUID(u) return guids[u] end
    function UnitExists(u) return exists[u] or guids[u] ~= nil end
    function UnitIsPlayer() return false end
    function UnitCanAttack() return true end
    function GetTime() return 100 end
    C_Item = {GetItemIconByID = function(id) return icons[id] end, RequestLoadItemDataByID = function(id) requested[id] = (requested[id] or 0) + 1 end,
        GetItemInfo = function(id) if icons[id] then return 'Item ' .. id, nil, 3 end end}
    ITEM_QUALITY_COLORS = {[3] = {r = 0, g = .44, b = .87}}
    function SetPortraitTextureFromCreatureDisplayID(tex, display) tex.portrait = 'display:' .. display; displays[#displays + 1] = display end
    function SetPortraitTexture(tex, unit) tex.portrait = 'unit:' .. unit; portraits[#portraits + 1] = unit end
    assert(loadchunk(read('Media.lua'), '@Media.lua'))('NgcFarm', ns)
end
local function creature(npc, n) return 'Creature-0-1-2-3-' .. npc .. '-' .. string.format('%010d', n or 1) end

local tests, order = {}, {}
local function test(name, fn) tests[name] = fn; order[#order + 1] = name end

test('Wowhead Forever links: npc= and item= by id only; no valid id, no link', function()
    local Media = ns.Media
    assert(Media.URL('npc', 5422) == 'https://www.wowhead.com/forever/npc=5422')
    assert(Media.URL('item', 4304) == 'https://www.wowhead.com/forever/item=4304')
    assert(Media.URL('npc', 0) == nil and Media.URL('npc', 'Scorpid Hunter') == nil and Media.URL('item', 2.5) == nil and Media.URL('spell', 1) == nil)
    assert(not Media.URL('npc', 5422):find('bindonforever', 1, true) and not Media.URL('item', 1):find('classic', 1, true))
end)

test('one link window: name, the whole link selected and focused, Ctrl+C to copy; read-only; Escape closes', function()
    local Media = ns.Media
    local url = Media.ShowLink('item', 4304, 'Thick Leather')
    local f = Media.popup
    assert(url and f:IsShown() and f.title:GetText() == 'Thick Leather' and f.box:GetText() == url)
    assert(f.box.focused and f.box.highlight[1] == 0 and f.box.highlight[2] == -1, 'focused, everything selected')
    assert(f.hint:GetText() == 'Ctrl+C to copy' and not f.hint:GetText():lower():find('copied', 1, true), 'never says it copied')
    -- Typing cannot change the link; nothing closes the window but Escape, Enter or X.
    f.box.text = 'oops'; f.box.scripts.OnTextChanged(f.box, true)
    assert(f.box:GetText() == url and f:IsShown())
    -- The same window for a mob: its own name and link (the earlier item is gone).
    Media.ShowLink('npc', 5422, 'Scorpid Hunter')
    assert(f.title:GetText() == 'Scorpid Hunter' and f.box:GetText() == 'https://www.wowhead.com/forever/npc=5422')
    f.box.scripts.OnEscapePressed(f.box)
    assert(not f:IsShown() and not f.box.focused, 'Escape closes and frees the keyboard')
    local listed = false
    for _, n in ipairs(UISpecialFrames) do if n == 'NgcFarmLinkPopup' then listed = true end end
    assert(listed)
    -- No valid id: a short message, no link.
    assert(Media.ShowLink('npc', nil, 'Unknown mob') == nil)
    assert(f:IsShown() and not f.box:IsShown() and f.box:GetText() == '' and f.hint:GetText() == Media.NO_ID)
    f.close.scripts.OnClick(f.close); assert(not f:IsShown())
end)

test('picture button: tooltip with the name, left-click opens the link of its record; other buttons do nothing', function()
    local Media = ns.Media
    local b = Media.Button(UIParent, 30)
    Media.SetItem(b, 4304, 'Thick Leather')
    b.scripts.OnEnter(b)
    assert(GameTooltip.text == 'Thick Leather' and GameTooltip.lines[1] == 'Click for Wowhead Forever link.' and #GameTooltip.lines == 1)
    assert(not table.concat(GameTooltip.lines):find('http', 1, true), 'no URL in the tooltip')
    b.scripts.OnClick(b, 'RightButton'); assert(not (Media.popup and Media.popup:IsShown()))
    b.scripts.OnClick(b, 'LeftButton')
    assert(Media.popup:IsShown() and Media.popup.box:GetText() == 'https://www.wowhead.com/forever/item=4304')
end)

test('item icons: placeholder until the data arrives, then only that row; reuse never shows an earlier item', function()
    local Media = ns.Media
    icons[2318] = 134251
    local a, b = Media.Button(UIParent, 30), Media.Button(UIParent, 30)
    Media.SetItem(a, 2318, 'Light Leather')
    assert(a.image.texture == 134251 and not a.placeholder and a.edge.color[3] == .87, 'its icon, an edge in its quality colour')
    Media.SetItem(b, 4304, 'Thick Leather')
    assert(b.placeholder and b.image.texture == Media.PLACEHOLDER and requested[4304] == 1, 'placeholder, data asked for')
    local w, h = b.width, b.height
    -- Data for another item: nothing happens to b.
    icons[9999] = 1; Media.events.scripts.OnEvent(Media.events, 'GET_ITEM_INFO_RECEIVED', 9999, true)
    assert(b.placeholder)
    icons[4304] = 134257
    local heard
    Media.OnItemLoaded(function(id) heard = id end)
    Media.events.scripts.OnEvent(Media.events, 'GET_ITEM_INFO_RECEIVED', 4304, true)
    assert(b.image.texture == 134257 and not b.placeholder and heard == 4304 and b.width == w and b.height == h, 'that row only, same size')
    -- Reuse: the button now shows a not-yet-loaded item: never the old icon.
    Media.SetItem(a, 5555, 'New Thing')
    assert(a.placeholder and a.image.texture == Media.PLACEHOLDER and a.id == 5555 and a.name == 'New Thing')
    Media.Clear(a)
    assert(a.id == nil and a.kind == nil and a.placeholder)
    a.scripts.OnClick(a, 'LeftButton')
    assert(Media.popup.hint:GetText() == Media.NO_ID, 'an empty button gives no link')
end)

test('portraits: by stored display id; a unit around only when its GUID is that NPC; target changes swap nothing', function()
    local Media = ns.Media
    NgcFarmDB.npcDisplays = {[5422] = 1234}
    local hunter, paw, boar = Media.Button(UIParent, 38), Media.Button(UIParent, 38), Media.Button(UIParent, 38)
    Media.SetNPC(hunter, 5422, 'Scorpid Hunter')
    assert(hunter.image.portrait == 'display:1234' and not hunter.placeholder and hunter.image.coords[1] == .15)
    -- The target is another NPC: never drawn into a row of a different NPC.
    guids.target = creature(113)
    Media.SetNPC(paw, 5425, 'Starving Blisterpaw')
    assert(paw.placeholder and paw.image.portrait == nil and #portraits == 0, 'placeholder, not the target')
    -- Now the target is that NPC: its live portrait (and its display id is learned).
    guids.target = creature(5425, 7); modelDisplay = 5678
    Media.SetNPC(paw, 5425, 'Starving Blisterpaw')
    assert(paw.image.portrait == 'display:5678' or paw.image.portrait == 'unit:target', tostring(paw.image.portrait))
    assert(NgcFarmDB.npcDisplays[5425] == 5678 and type(NgcFarmDB.npcDisplays[5425]) == 'number')
    -- Changing the target later changes no row.
    guids.target = creature(113, 9)
    Media.events.scripts.OnEvent(Media.events, 'PLAYER_TARGET_CHANGED')
    assert(hunter.image.portrait == 'display:1234' and paw.image.portrait == 'display:5678')
    -- A mob never seen: neutral placeholder, still a link by its id; a mob without an id: no link.
    Media.SetNPC(boar, 99, 'Far Away Mob')
    assert(boar.placeholder and boar.image.texture == Media.PLACEHOLDER and Media.URL('npc', boar.id))
    Media.SetNPC(boar, 'Unknown', 'Unknown')
    assert(boar.id == nil and boar.placeholder)
    -- Nothing but numbers saved.
    for k, v in pairs(NgcFarmDB.npcDisplays) do assert(type(k) == 'number' and type(v) == 'number') end
end)

test('portraits: display ids learned from target, mouseover and nameplates (checked GUID), late model load, secrets ignored', function()
    local Media = ns.Media
    local row = Media.Button(UIParent, 38)
    Media.SetNPC(row, 525, 'Mangy Wolf')
    assert(row.placeholder)
    -- A nameplate of the wolf; the display id is known only once the model has loaded.
    guids.nameplate3 = creature(525, 4); modelDisplay = 0
    Media.events.scripts.OnEvent(Media.events, 'NAME_PLATE_UNIT_ADDED', 'nameplate3')
    assert(modelUnit == 'nameplate3' and NgcFarmDB.npcDisplays[525] == nil and Media.model.pendingNPC == 525)
    modelDisplay = 4321
    Media.model.scripts.OnModelLoaded(Media.model)
    assert(NgcFarmDB.npcDisplays[525] == 4321 and row.image.portrait == 'display:4321' and not row.placeholder, 'the row redraws itself')
    -- Players, friendly units and hidden GUIDs are never used.
    guids.mouseover = 'Player-1-00000001'; modelUnit = nil
    Media.events.scripts.OnEvent(Media.events, 'UPDATE_MOUSEOVER_UNIT')
    assert(modelUnit == nil)
    function issecretvalue(v) return v == 'secret' end
    guids.target = 'secret'
    Media.events.scripts.OnEvent(Media.events, 'PLAYER_TARGET_CHANGED')
    assert(modelUnit == nil and Media.UnitNPC('target') == nil)
    issecretvalue = nil
    -- Once known, an NPC is not read again.
    guids.target = creature(525, 8); modelDisplay = 9999
    Media.events.scripts.OnEvent(Media.events, 'PLAYER_TARGET_CHANGED')
    assert(NgcFarmDB.npcDisplays[525] == 4321 and modelUnit == nil)
    -- No portrait API (older client): the placeholder stays, the link works.
    SetPortraitTextureFromCreatureDisplayID = nil; SetPortraitTexture = nil
    Media.SetNPC(row, 525, 'Mangy Wolf')
    assert(row.placeholder and row.id == 525)
end)

test('3.1.1 portraits without a display id or a unit: a model of the NPC id, placeholder until it loads', function()
    local Media = ns.Media
    local croc = Media.Button(UIParent, 38)
    Media.SetNPC(croc, 1417, 'Freshwater Crocolisk')
    local m = croc.model
    assert(m and m.creature == 1417 and m.shown and m.zoom == 1 and croc.drawn == 'model', 'SetCreature with the NPC id, portrait camera')
    assert(croc.placeholder and croc.image.texture == Media.PLACEHOLDER, 'the placeholder stays under it until loaded')
    -- The model takes no mouse; the hover layer is above it; click and tooltip still work.
    assert(m.mouse == false and croc.top.level > m.level and croc.top.mouse == false)
    croc.scripts.OnEnter(croc)
    assert(croc.hover.shown and GameTooltip.text == 'Freshwater Crocolisk' and GameTooltip.lines[1] == Media.TIP)
    croc.scripts.OnLeave(croc); assert(not croc.hover.shown)
    croc.scripts.OnClick(croc, 'LeftButton')
    assert(Media.popup.box:GetText() == 'https://www.wowhead.com/forever/npc=1417')
    -- Loaded without a readable display id: the model shows, nothing is stored.
    m.scripts.OnModelLoaded(m)
    assert(m.ready and not croc.placeholder and croc.image.texture ~= Media.PLACEHOLDER and NgcFarmDB.npcDisplays == nil)
    -- A refill does not ask for the model again; out of view lets it go, back in view draws it again.
    Media.SetNPC(croc, 1417, 'Freshwater Crocolisk'); assert(m.asked == 1 and not croc.placeholder)
    croc:Hide(); assert(not m.shown and m.creature == nil)
    croc:Show(); assert(m.shown and m.creature == 1417 and m.asked == 2, tostring(m.shown)..tostring(m.creature)..tostring(m.asked)..tostring(croc.drawn))
    -- Loaded with a display id: stored as a number, the row becomes the static portrait.
    rowDisplay[1417] = 4914
    m.scripts.OnModelLoaded(m)
    assert(NgcFarmDB.npcDisplays[1417] == 4914 and croc.image.portrait == 'display:4914' and croc.drawn == 'display' and not m.shown)
    -- After /reload: the stored display id is drawn at once, no model.
    local other = Media.Button(UIParent, 38)
    Media.SetNPC(other, 1417, 'Freshwater Crocolisk')
    assert(other.image.portrait == 'display:4914' and (other.model == nil or not other.model.shown))
    -- A reused row: the model of another NPC, never the old one; a late load of the old one is ignored.
    local crab = Media.Button(UIParent, 38)
    Media.SetNPC(crab, 1418, 'Jumbo Crawfish'); local cm = crab.model
    Media.SetNPC(crab, 2011, 'Other Mob')
    assert(cm.creature == 2011 and crab.id == 2011)
    rowDisplay[2011] = nil; cm.creature = 1418; cm.npc = 1418          -- an old load arriving late
    cm.scripts.OnModelLoaded(cm)
    assert(NgcFarmDB.npcDisplays[1418] == nil, 'a late load for another NPC changes nothing')
    Media.Clear(crab); assert(not cm.shown and crab.drawn == nil and crab.placeholder)
    -- An item in a row that showed a mob: no model left over.
    Media.SetNPC(crab, 1418, 'Jumbo Crawfish'); Media.SetItem(crab, 4304, 'Thick Leather')
    assert(not cm.shown and crab.kind == 'item')
end)

test('3.1.1 a mob turns up: its visible rows switch to its portrait at once, others stay; never downgraded', function()
    local Media = ns.Media
    local croc, crab = Media.Button(UIParent, 38), Media.Button(UIParent, 38)
    Media.SetNPC(croc, 1417, 'Freshwater Crocolisk'); Media.SetNPC(crab, 1418, 'Jumbo Crawfish')
    assert(croc.drawn == 'model' and crab.drawn == 'model')
    -- Target the crocolisk (the hidden model cannot read its display id yet).
    guids.target = creature(1417, 3); modelDisplay = 0
    Media.events.scripts.OnEvent(Media.events, 'PLAYER_TARGET_CHANGED')
    assert(croc.drawn == 'unit' and croc.image.portrait == 'unit:target' and not croc.model.shown, 'no reopening needed')
    assert(crab.drawn == 'model' and crab.image.portrait == nil, 'the target is never drawn into another NPC row')
    -- A crawfish nameplate: that row only.
    guids.nameplate2 = creature(1418, 5); exists.nameplate2 = true
    Media.events.scripts.OnEvent(Media.events, 'NAME_PLATE_UNIT_ADDED', 'nameplate2')
    assert(crab.drawn == 'unit' and crab.image.portrait == 'unit:nameplate2')
    -- Both gone: a refill keeps the live pictures (no fallback over them).
    guids.target, guids.nameplate2, exists.nameplate2 = nil, nil, nil
    Media.SetNPC(croc, 1417, 'Freshwater Crocolisk')
    assert(croc.drawn == 'unit' and croc.image.portrait == 'unit:target' and not croc.model.shown)
    -- The row reused for another mob drops the live picture of the crocolisk.
    Media.SetNPC(croc, 1418, 'Jumbo Crawfish')
    assert(croc.drawn == 'model' and croc.placeholder and croc.model.creature == 1418)
end)

test('3.1.1 a unit token used again before the model loaded: nothing learned; cache cleaned once, farms untouched', function()
    local Media = ns.Media
    guids.nameplate3 = creature(525, 4); exists.nameplate3 = true; modelDisplay = 0
    Media.events.scripts.OnEvent(Media.events, 'NAME_PLATE_UNIT_ADDED', 'nameplate3')
    assert(Media.model.pendingNPC == 525)
    guids.nameplate3 = creature(1417, 9); modelDisplay = 1234         -- the plate now shows another mob
    Media.model.scripts.OnModelLoaded(Media.model)
    assert(NgcFarmDB.npcDisplays[525] == nil and NgcFarmDB.npcDisplays[1417] == nil, 'no display for either NPC')
    -- Broken cache entries: only those go, once; other saved data stays as it is.
    fresh()
    NgcFarmDB = {customFarms = {{id = 'f1', npcs = {{id = 1417, count = 3}}}}, npcDisplays = {[1417] = 4914, ['1418'] = 3, [2] = 'x', [3] = 2.5, [4] = {}, [5] = -1, [6] = 0}}
    local farms = NgcFarmDB.customFarms
    assert(ns.Media.DisplayOf(1417) == 4914)
    local n = 0 for _ in pairs(NgcFarmDB.npcDisplays) do n = n + 1 end
    assert(n == 1 and NgcFarmDB.customFarms == farms and farms[1].npcs[1].count == 3)
    fresh(); NgcFarmDB = {npcDisplays = 'junk', farmSort = 'name_asc'}
    assert(ns.Media.DisplayOf(1417) == nil and NgcFarmDB.npcDisplays == nil and NgcFarmDB.farmSort == 'name_asc')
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
