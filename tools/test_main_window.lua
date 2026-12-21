-- Main window, map, prices, history, settings and modules (3.0: your farms only). Run with any Lua
-- 5.1-compatible interpreter:  texlua tools/test_main_window.lua  (or via tools/test_main_window.py / lupa)
-- Uses mocked WoW APIs; actual client layout still needs visual QA.
ROOT = ROOT or (arg and arg[0] and arg[0]:match('^(.*)[/\\]tools[/\\][^/\\]+$')) or '.'
local unpack = unpack or table.unpack
local loadchunk = loadstring or load

local function read(name)   -- an addon file by name, from Core/, Data/ or UI/
    for _, dir in ipairs({'Core/', 'Data/', 'UI/'}) do
        local f = io.open(ROOT .. '/' .. dir .. name, 'rb')
        if f then local text = f:read('*a'); f:close(); return text end
    end
    error('addon file not found: ' .. name)
end

local function fresh()
    ns = {}; clock = 1000; messages = {}; SlashCmdList = {}
    NgcFarmDB, NgcFarmCharDB, Auctionator, TSM_API = nil, nil, nil, nil   -- every test starts from a fresh install
    C_AddOns = nil
    function time() return 1795284500 end
    function GetTime() return clock end
    function GetRealmName() return 'CAMWOW EU5 Realm 6 PvP' end
    function UnitFactionGroup() return 'Horde' end
    function GetItemInfo(id) return 'Item', nil, 1 end
    LOOT_ITEM_SELF = 'You receive loot: %s.'
    LOOT_ITEM_SELF_MULTIPLE = 'You receive loot: %sx%d.'
    local M = {}; M.__index = M
    function M:SetScript(k, v) self.scripts[k] = v end
    function M:RegisterEvent(k) self.events[k] = true end
    function M:SetText(v) self.text = tostring(v) end
    function M:GetText() return self.text or '' end
    function M:SetSize(w, h) self.width = w; self.height = h end
    function M:SetWidth(w) self.width = w end
    function M:SetHeight(h) self.height = h end
    function M:GetWidth() return self.width or 1400 end
    function M:GetHeight() return self.height or 900 end
    function M:GetStringHeight() local _, n = (self.text or ''):gsub('\n', ''); return (n + 1) * 15 end
    function M:IsShown() return self.shown end
    function M:Hide() self.shown = false end
    function M:Show() self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
    function M:GetChecked() return self.checked end
    function M:SetChecked(v) self.checked = v end
    function M:HasFocus() return false end
    function M:SetFocus() self.focused = true end
    function M:HighlightText(a, b) self.highlight = {a, b} end
    function M:GetFrameLevel() return 1 end
    function M:GetEffectiveScale() return 1 end
    function M:GetCenter() return 0, 0 end
    function M:GetPoint() return 'CENTER', nil, 'CENTER', 0, 0 end
    function M:SetPoint(...) self.point = {...} end
    function M:SetScrollChild(c) self.child = c end
    function M:SetVerticalScroll(v) self.scroll = v end
    function M:GetVerticalScroll() return self.scroll or 0 end
    function M:SetOwner() end
    function M:AddLine(line) self.lines = self.lines or {}; self.lines[#self.lines + 1] = line end
    local noop = function() end
    for _, k in ipairs({'SetJustifyH', 'SetJustifyV', 'SetFont', 'SetFontObject', 'SetTextColor',
        'SetAutoFocus', 'SetNumeric', 'SetMaxLetters', 'ClearFocus', 'SetAllPoints', 'SetColorTexture',
        'SetHighlightTexture', 'SetFrameStrata', 'SetFrameLevel', 'SetClampedToScreen', 'SetMovable',
        'EnableMouse', 'RegisterForDrag', 'RegisterForClicks', 'SetBackdrop', 'SetBackdropColor',
        'SetBackdropBorderColor', 'StartMoving', 'StopMovingOrSizing', 'ClearAllPoints', 'SetScale', 'SetTexture', 'SetNormalTexture', 'SetPushedTexture'}) do M[k] = noop end
    function CreateFrame(kind, name, parent)
        local f = setmetatable({scripts = {}, events = {}, shown = true, parent = parent}, M)
        if name then _G[name] = f end
        frame = f
        return f
    end
    function M:CreateFontString() return CreateFrame() end
    function M:CreateTexture() return CreateFrame() end
    function M:CreateLine() local l = CreateFrame(); l.isLine = true; return l end
    function M:SetStartPoint(_, _, x, y) self.from = {x, y} end
    function M:SetEndPoint(_, _, x, y) self.to = {x, y} end
    function M:GetParent() return self.parent end
    function M:SetParent(p) self.parent = p end
    function M:HookScript(k, v) self.hooks = self.hooks or {}; self.hooks[k] = v end
    function M:SetThickness(v) self.thickness = v end
    function M:SetFrameLevel(v) self.level = v end
    function M:GetChildren() return end
    function M:SetMaxLetters(n) self.maxLetters = n end
    function M:SetEnabled(v) self.enabledState = v end
    function M:GetRegions() return end
    UIParent = CreateFrame(); Minimap = CreateFrame(); Minimap:SetSize(140, 140); GameTooltip = CreateFrame()
    DEFAULT_CHAT_FRAME = {AddMessage = function(_, m) messages[#messages + 1] = m end}
    function UnitLevel() return 60 end
    C_TradeSkillUI = {GetProfessionInfoBySkillLineID = function(id) if id == 393 or id == 2947 then return {skillLevel = 300, maxSkillLevel = 300} end; return {skillLevel = 0, maxSkillLevel = 0} end}
    for _, name in ipairs({'ImportedPrices.lua', 'Prices.lua', 'NpcNames.lua',
        'History.lua', 'Recorder.lua', 'Tracker.lua', 'Migrate.lua', 'Core.lua', 'Watch.lua', 'Media.lua'}) do
        assert(loadchunk(read(name), '@' .. name))('NgcFarm', ns)
        if name == 'Core.lua' then coreFrame = frame end
    end
    coreFrame.scripts.OnEvent(coreFrame, 'ADDON_LOADED', 'NgcFarm')
end

local tests, order = {}, {}
local function test(name, fn) tests[name] = fn; order[#order + 1] = name end
local function close(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) * math.max(1, math.abs(a), math.abs(b)) end

-- A saved farm of yours: spawn points around (x, y) on map instance map (3 x 2 grid, 30 yd apart).
local function savedFarm(opts)
    opts = opts or {}
    local cx, cy, m = opts.x or -7180, opts.y or -3370, opts.map or 1
    local spawns = {}
    for i = 0, (opts.points or 6) - 1 do
        spawns[#spawns + 1] = {id = 5422, name = 'Scorpid Hunter', x = cx + (i % 3) * 30, y = cy + math.floor(i / 3) * 30, kills = 2}
    end
    return ns.Recorder.Commit({name = opts.name or 'Scorpids', zone = opts.zone or 'Tanaris', map = m, seconds = opts.seconds or 1800,
        xp = 9000, coins = opts.coins or 1234, started = 5, killCount = opts.kills or 12,
        kills = {{id = 5422, name = 'Scorpid Hunter', x = cx, y = cy}},
        npcs = {{id = 5422, name = 'Scorpid Hunter', count = opts.kills or 12}},
        items = opts.items or {[8154] = 3, [4306] = 2}, spawns = spawns, seen = {}, sightingCount = 0, walked = 0})
end

test('money is shown as amounts with coin icons', function()
    local G, S, C = '|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t', '|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t', '|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t'
    assert(ns.Coins(13824) == '1' .. G .. ' 38' .. S .. ' 24' .. C)
    assert(ns.Coins(3824) == '38' .. S .. ' 24' .. C and ns.Coins(24) == '24' .. C and ns.Coins(0) == '0' .. C)
    assert(ns.Coins(100000) == '10' .. G .. ' 0' .. S .. ' 0' .. C)
    assert(ns.Coins(123456789) == '12,345' .. G .. ' 67' .. S .. ' 89' .. C)
    assert(ns.Coins(-150) == '-1' .. S .. ' 50' .. C and ns.Coins(99.6) == '1' .. S .. ' 0' .. C)
    assert(ns.Coins(nil) == nil and ns.Money(nil) == 'No price')
end)

test('3.0: the farm generator, its data and the modes are gone', function()
    assert(ns.Routes == nil and ns.Recommendations == nil and ns.Spots == nil and ns.RouteData == nil)
    for _, name in ipairs({'Routes.lua', 'Recommendations.lua', 'SpotsExtra.lua', 'RouteData.lua'}) do
        assert(not pcall(read, name), name .. ' still shipped')
    end
    local toc = assert(io.open(ROOT .. '/NgcFarm.toc', 'rb')):read('*a')
    for _, name in ipairs({'Routes', 'Recommendations', 'SpotsExtra', 'RouteData'}) do assert(not toc:find(name, 1, true), name .. ' in the TOC') end
    assert(toc:find('Core\\Migrate.lua', 1, true) and toc:find('Data\\NpcNames.lua', 1, true))
    -- The kept names: names only (no drop, loot or spawn tables).
    assert(ns.NpcNames[113] == 'Stonetusk Boar' and ns.NpcZones[113] == 'Elwynn Forest')
    for id, n in pairs(ns.NpcNames) do assert(type(id) == 'number' and type(n) == 'string') end
    local T = ns.Tracker
    for _, key in ipairs({'Blend', 'ObservedRate', 'Calibration', 'KillsPerHour', 'AddSample', 'IsSkinItem', 'IsClothItem', 'SourceOf'}) do
        assert(T[key] == nil, 'Tracker.' .. key .. ' still exists')
    end
    local r = ns.Session.GetReport()
    assert(r.skinValue == nil and r.clothValue == nil and r.showSkins == nil)
end)

local function mockWorldMap()
    -- Linear world->map transform for a 20 000-yard square around the farm.
    WorldMapFrame = CreateFrame(); WorldMapFrame.mapID = 1446
    function WorldMapFrame:GetMapID() return self.mapID end
    function WorldMapFrame:OnMapChanged() end
    WorldMapFrame.ScrollContainer = {Child = CreateFrame()}
    WorldMapFrame.ScrollContainer.Child:SetSize(1000, 700)
    function CreateVector2D(x, y) return {x = x, y = y, GetXY = function(v) return v.x, v.y end} end
    function hooksecurefunc(t, k, fn) local o = t[k]; t[k] = function(...) o(...); fn(...) end end
    NgcFarmDB.areaStyle = 'circles'          -- pin-count tests use circles; outline has its own checks
    C_Map = {GetMapPosFromWorldPos = function(instance, v, mapID)
        if instance ~= mapCenter.map then return nil end
        return mapID, CreateVector2D(.5 - (v.y - mapCenter.y) / 20000, .5 - (v.x - mapCenter.x) / 20000)
    end}
end

test('world map draws the chosen farm\'s area around its spawn points (no paths)', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    mockWorldMap()
    local O = ns.MapOverlay
    local farm = savedFarm()
    mapCenter = {map = 1, x = -7180, y = -3370}
    O:Install()
    local row = ns.Recorder.Evaluate(farm, {})
    O:SetRow(row)
    assert(NgcFarmDB.mapSpot == 'c' .. farm.id and O.drawn.pins == 0, 'disabled by default')
    O:SetEnabled(true)
    assert(O.drawn.pins == 6 and O.drawn.lines == 0, O.drawn.pins .. '/' .. O.drawn.lines)
    assert(O.pins[1].width >= 4 and O.pins[1].width == O.pins[1].height, 'round spawn area sized from yards')
    assert(O:SetRadius(100) and NgcFarmDB.areaYards == 100 and O.Radius() == 100)
    O:SetRadius(500); assert(NgcFarmDB.areaYards == 100, 'clamped')
    O:SetRadius(1); assert(NgcFarmDB.areaYards == 5)
    assert(not O:SetRadius('abc') and NgcFarmDB.areaYards == 5)
    NgcFarmDB.areaYards = nil; O:Refresh()
    -- Outline style: one closed outline around the spawn points, no circles.
    O:SetRow(row); O:SetStyle('outline')
    assert(NgcFarmDB.areaStyle == 'outline' and O.drawn.pins == 0 and O.drawn.lines >= 12, 'outline drawn: ' .. O.drawn.lines)
    local polys = O.Outlines(row, (O.Points(row)), O.Radius())
    local edges, members = 0, 0
    for _, poly in ipairs(polys) do edges = edges + #poly; members = members + poly.count end
    assert(#polys == 1 and members == 6 and O.drawn.lines == edges, 'one connected outline, one edge per side')
    for _, p in ipairs((O.Points(row))) do
        local poly, ok = polys[1], true
        for i = 1, #poly do
            local a, b = poly[i], poly[i % #poly + 1]
            if (b[1] - a[1]) * (p.y - a[2]) - (b[2] - a[2]) * (p.x - a[1]) < -1e-6 then ok = false; break end
        end
        assert(ok, 'spawn outside its outline')
    end
    O:SetStyle('circles'); assert(O.drawn.lines == 0 and O.drawn.pins == 6)
    NgcFarmDB.areaStyle = nil; assert(O.Style() == 'outline', 'outline is the default')
    NgcFarmDB.areaStyle = 'circles'
    for i = 1, 6 do
        local p = O.pins[i]
        assert(p.point[4] >= 0 and p.point[4] <= 1000 and p.point[5] <= 0 and p.point[5] >= -700)
    end
    mapCenter = {map = 0, x = 0, y = 0}           -- other continent: nothing drawn
    O:Refresh(); assert(O.drawn.pins == 0)
    mapCenter = {map = 1, x = -7180, y = -3370}
    WorldMapFrame:OnMapChanged(); assert(O.drawn.pins == 6, 'redraws on map change')
    WorldMapFrame:Hide(); O:Refresh(); assert(O.drawn.pins == 0)
    WorldMapFrame:Show()
    -- A 2.x generator farm as the chosen farm (an NPC id) draws nothing: there is no data for it.
    O.row = nil; NgcFarmDB.mapSpot = 113; O:Refresh()
    assert(O:CurrentRow() == nil and O.drawn.pins == 0)
    O:SetEnabled(false); assert(O.drawn.pins == 0 and NgcFarmDB.mapOverlay == false)
end)

test('map drawing survives swapped axes, a missing API and a reload', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    mockWorldMap()
    local O = ns.MapOverlay
    -- Far apart x and y: swapping the axes puts every point off the displayed map.
    local farm = savedFarm({points = 5, x = 5000, y = -9000})
    mapCenter = {map = 1, x = 5000, y = -9000}
    O:SetEnabled(true); O:SetRow(ns.Recorder.Evaluate(farm, {}))
    assert(O.drawn.pins == 5 and O.converter.method == 'api' and not O.converter.swap)
    local reference = {O.pins[1].point[4], O.pins[1].point[5]}
    local api = C_Map.GetMapPosFromWorldPos
    C_Map.GetMapPosFromWorldPos = function(i, v, m) return api(i, CreateVector2D(v.y, v.x), m) end
    O:Refresh()
    assert(O.drawn.pins == 5 and O.converter.swap, 'swapped axes not detected')
    assert(O.pins[1].point[4] == reference[1] and O.pins[1].point[5] == reference[2])
    C_Map.GetMapPosFromWorldPos = nil
    C_Map.GetWorldPosFromMapPos = function(mapID, v)
        return mapCenter.map, CreateVector2D(mapCenter.x + 10000 - 20000 * v.y, mapCenter.y + 10000 - 20000 * v.x)
    end
    O:Refresh()
    assert(O.drawn.pins == 5 and O.converter.method == 'corners', 'corner fallback failed')
    assert(math.abs(O.pins[1].point[4] - reference[1]) < 1e-6 and math.abs(O.pins[1].point[5] - reference[2]) < 1e-6)
    -- After /reload: no row in memory, rebuilt from the saved farm.
    assert(NgcFarmDB.mapSpot == 'c' .. farm.id)
    O.row = nil
    O:Refresh()
    assert(O.row and O.row.custom.id == farm.id and O.drawn.pins == 5, 'nothing drawn after reload')
    local lines = {}
    O:Diagnose(function(text) lines[#lines + 1] = text end)
    assert(#lines >= 8 and lines[1]:find('enabled: yes', 1, true) and lines[2] == 'Farm: Scorpids', lines[2])
    SlashCmdList.NGCFARM('map')
    assert(messages[#messages]:find('Last drawing', 1, true))
end)

test('OpenMap stitched map: canvas positions, art level, view updates and menu toggle', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    mockWorldMap()
    C_Map = nil                                   -- OpenMap path must not need Blizzard's APIs
    local callbacks, toggles, calls = {}, {}, {}
    OpenMapAPI = {
        IsStitched = function() return stitched end,
        ArtTopLevel = function() return 600 end,
        RegisterCallback = function(owner, event, fn) callbacks[event] = fn end,
        RegisterMenuToggle = function(owner, spec) toggles[#toggles + 1] = {owner = owner, spec = spec} end,
        CanvasFromWorldPos = function(continent, x, y)
            calls[#calls + 1] = {continent, x, y}
            return 1.5 - (y - mapCenter.y) / 4000 + shift, .5 - (x - mapCenter.x) / 4000
        end,
    }
    stitched, shift = true, 0
    NgcFarmDB.mapOverlay = false
    local farm = savedFarm()
    mapCenter = {map = 1, x = -7180, y = -3370}
    local O = ns.MapOverlay
    O:Install()
    assert(callbacks.OpenMap_ViewChanged and callbacks.OpenMap_StitchedChanged)
    assert(#toggles == 1 and toggles[1].owner == 'NgcFarm' and toggles[1].spec.id == 'farmArea' and toggles[1].spec.icon:find('NgcFarm', 1, true))
    O:SetRow(ns.Recorder.Evaluate(farm, {}))
    assert(O.drawn.pins == 0)
    toggles[1].spec.set(true)
    assert(toggles[1].spec.get() == true and NgcFarmDB.mapOverlay == true)
    assert(O.drawn.pins == 6 and O.drawn.lines == 0 and O.converter.method == 'openmap')
    assert(O.frame.level == 610, 'drawing must sit above OpenMap art')
    local passed = false
    for _, c in ipairs(calls) do if c[1] == 1 and c[2] == farm.spawns[1].x and c[3] == farm.spawns[1].y then passed = true end end
    assert(passed, 'world x/y passed as in the recording')

    local before = O.pins[1].point[4]
    assert(before > 1000, 'points past the host map are kept on a stitched map')
    shift = .1; callbacks.OpenMap_ViewChanged()
    assert(math.abs(O.pins[1].point[4] - before - 100) < 1e-6, 'view change redraws')
    stitched = false; callbacks.OpenMap_StitchedChanged(false)
    assert(O.drawn.pins == 0, 'Blizzard map without C_Map: nothing to place')
    local lines = {}
    O:Diagnose(function(t) lines[#lines + 1] = t end)
    assert(table.concat(lines, '\n'):find('OpenMap: yes, stitched map: NO', 1, true))
    toggles[1].spec.set(false); assert(NgcFarmDB.mapOverlay == false)
    OpenMapAPI = nil
end)

test('minimap draws the chosen farm\'s points around the player, with rotation', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    local O = ns.MapOverlay
    NgcFarmDB.areaStyle = 'circles'
    Minimap:SetSize(140, 140); Minimap:Show()
    function Minimap:GetZoom() return 0 end
    local cvars = {minimapZoom = '0', rotateMinimap = '0'}
    function GetCVar(k) return cvars[k] end
    facing = 0
    function GetPlayerFacing() return facing end
    local data = {x = -7180, y = -3370, map = 1}
    local px, py = data.x, data.y
    function UnitPosition() return px, py, 0, data.map end
    NgcFarmDB.minimapRoute = false
    local farm = savedFarm()
    O:SetRow(ns.Recorder.Evaluate(farm, {}))
    assert(O.mini.drawn.pins == 0, 'off by default')
    O:SetMinimapEnabled(true)
    local small = O.mini.pins[1] and O.mini.pins[1].width
    O:SetRadius(60)
    assert(small and O.mini.pins[1].width > small and O.mini.rings[1].width == O.mini.pins[1].width, 'bigger radius, bigger circles with a border')
    NgcFarmDB.areaYards = nil; O:UpdateMinimap(true)
    O:SetStyle('outline')
    assert(O.mini.drawn.pins == 0 and O.mini.drawn.lines > 0 and not O.mini.pins[1]:IsShown(), 'minimap outline')
    O:SetStyle('circles'); assert(O.mini.drawn.lines == 0 and O.mini.drawn.pins == 6, 'every point is near: ' .. O.mini.drawn.pins)
    -- One point due north of the player: straight up, or to the right when facing west.
    local radius = (466 + 2 / 3) / 2
    O.row = {spot = {id = 'c0', name = 'x', zone = 'x'}, custom = {map = data.map, spawns = {{x = data.x + 100, y = data.y}}}}
    O:UpdateMinimap(true)
    local pin = O.mini.pins[1]
    assert(O.mini.drawn.pins == 1 and math.abs(pin.point[4]) < 1e-9 and math.abs(pin.point[5] - 100 / radius * 70) < 1e-9)
    cvars.rotateMinimap = '1'; facing = math.pi / 2
    O:UpdateMinimap(true)
    assert(math.abs(pin.point[4] - 100 / radius * 70) < 1e-9 and math.abs(pin.point[5]) < 1e-9, 'rotation')
    px = px + 1000; O:UpdateMinimap(false); assert(O.mini.drawn.pins == 0)
    px = data.x; O:UpdateMinimap(false); assert(O.mini.drawn.pins == 1)
    local last = O.mini.last; O:UpdateMinimap(false); assert(O.mini.last == last)
    function UnitPosition() return px, py, 0, 1 - data.map end
    O:UpdateMinimap(false); assert(O.mini.drawn.pins == 0)
    function issecretvalue(v) return v == 'secret' end
    function UnitPosition() return 'secret', 'secret', 0, data.map end
    O:UpdateMinimap(true); assert(O.mini.drawn.pins == 0)
    issecretvalue = nil
    function UnitPosition() return px, py, 0, data.map end
    O:UpdateMinimap(true); assert(O.mini.drawn.pins == 1)
    O:SetMinimapEnabled(false); assert(O.mini.drawn.pins == 0 and NgcFarmDB.minimapRoute == false)
end)

test('history tab lists sessions with totals, one Loot value, merges and deletes', function()
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmDB.history, NgcFarmDB.historyNextID = {}, 1
    local H = ns.History
    H.Add({started = 1, seconds = 3600, total = 100000, xp = 5000, zone = 'Durotar', spot = 'Dire Mottled Boar', mode = 'custom'})
    H.Add({started = 2, seconds = 1800, total = 20000, xp = 0, zone = 'Tanaris', unknown = 2})
    ns.UI:Toggle()
    local panel = ns.UI.panel
    assert(panel.tab == 'farming' and not panel.history:IsShown())
    panel.tabs.history.scripts.OnClick()
    local h = panel.history
    assert(panel.tab == 'history' and h:IsShown() and panel.tabs.history:GetText():find('History', 1, true))
    assert(h.rows[1]:IsShown() and h.rows[2]:IsShown() and h.empty:IsShown() == false)
    assert(h.rows[1].date:GetText() == 'D2' and h.rows[1].value:GetText():find('*', 1, true), 'newest first')
    assert(h.rows[2].place:GetText() == 'Dire Mottled Boar  •  Durotar' and h.rows[2].xp:GetText() == '5,000 XP', h.rows[2].place:GetText())
    assert(h.rows[2].rate:GetText() == '10|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 0|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 0|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t/h' and h.rows[2].time:GetText() == '1:00')
    local summary = h.summary:GetText()
    assert(summary:find('Sessions: 2', 1, true) and summary:find('Time: 1:30 h', 1, true))
    -- A 2.x entry: Skins were part of the item value; the tooltip shows one Loot (total - coins), never more.
    H.Add({started = 4, seconds = 600, total = 1000, coins = 100, lootValue = 600, skinValue = 300, clothValue = 0, mode = 'custom'})
    ns.UI:RefreshHistory()
    GameTooltip.lines = nil; h.rows[1].scripts.OnEnter(h.rows[1])
    local tip = table.concat(GameTooltip.lines, '\n')
    assert(tip:find('Loot: ' .. ns.Money(900), 1, true) and not tip:find('Skins', 1, true) and not tip:find('Cloth', 1, true), tip)
    H.Remove(H.List()[1].id)
    -- Chart and farm comparison views.
    H.Add({started = 3, seconds = 1800, total = 80000, zone = 'Durotar', spot = 'Dire Mottled Boar', mode = 'custom', kills = 90})
    h.views.chart.scripts.OnClick()
    assert(h.chart:IsShown() and not h.scroll:IsShown() and not h.merge:IsShown())
    assert(h.chart.bars[1]:IsShown() and h.chart.bars[3]:IsShown() and not h.chart.bars[4], 'one bar per session')
    assert(h.chart.bars[3].height > h.chart.bars[1].height)
    local farms = H.ByFarm()
    assert(farms[1].name == 'Dire Mottled Boar' and farms[1].count == 2 and farms[2].name == 'Tanaris' and farms[1].killsPerHour == 60)
    h.views.farms.scripts.OnClick()
    assert(h.farms:IsShown() and h.farms.rows[1].name:GetText():find('Dire Mottled Boar', 1, true) and h.farms.rows[1].kph:GetText() == '60')
    h.views.list.scripts.OnClick()
    H.Remove(H.List()[1].id)
    -- Merge: tick two rows, one merged record remains (values add up).
    h.rows[1].pick:SetChecked(true); h.rows[1].pick.scripts.OnClick(h.rows[1].pick)
    h.rows[2].pick:SetChecked(true); h.rows[2].pick.scripts.OnClick(h.rows[2].pick)
    assert(h.merge:GetText() == 'Merge selected (2)' and h.merge.enabledState == true)
    h.merge.scripts.OnClick()
    assert(#H.List() == 1 and h.rows[1].place:GetText():find('(2 merged)', 1, true) and h.rows[1].time:GetText() == '1:30')
    h.rows[1].delete.scripts.OnClick(h.rows[1].delete)
    assert(#H.List() == 0 and h.empty:IsShown() and h.summary:GetText() == 'No saved sessions yet.')
    -- A session stopped while the tab is open appears without reopening it.
    ns.Session.Start(true); SlashCmdList.NGCFARM('add 8170 1'); clock = clock + 600
    SlashCmdList.NGCFARM('stop')
    assert(h.rows[1]:IsShown() and h.summary:GetText():find('Sessions: 1', 1, true))
    local e = H.List()[1]
    assert(e.itemValue == e.total - e.coins and e.lootValue == e.itemValue and e.mode == 'session')
    panel.tabs.farming.scripts.OnClick()
    assert(panel.tab == 'farming' and not h:IsShown() and panel.listEmpty:IsShown() and panel.listEmpty:GetText():find('No saved farms yet.', 1, true))
end)

test('Auctionator price source: prices, ages, availability and status of your looted items', function()
    local P = ns.Prices
    assert(P.Source() == 'blackthornes')
    savedFarm({items = {[8170] = 1, [2318] = 1, [4304] = 1}})
    local bts = P.Market(8170)
    NgcFarmDB.priceSource = 'auctionator'
    local price, meta = P.Market(8170)
    assert(price == bts and meta.fallback and meta.source:find('(fallback)', 1, true), 'falls back to Blackthornes, marked')
    NgcFarmDB.priceFallback = false
    local err
    price, err = P.Market(8170)
    assert(price == nil and err == 'auctionator-unavailable', 'fallback off: no price')
    assert(P.DataStatus().unavailable and not P.SourceAvailable('auctionator'))
    local ages = {[8170] = 0, [2318] = 3}
    Auctionator = {API = {v1 = {
        GetAuctionPriceByItemID = function(caller, id) assert(caller == 'NgcFarm'); return ({[8170] = 2500, [2318] = 90})[id] end,
        GetAuctionAgeByItemID = function(_, id) return ages[id] end,
    }}}
    P.InvalidateStatus()
    local value, meta2 = P.Market(8170)
    assert(value == 2500 and meta2.source == 'Auctionator' and meta2.days == 0 and not meta2.stale)
    assert(select(2, P.Market(2318)).stale and P.Market(4304) == nil)
    local q = P.Quote(8170, 2, 1, .05)
    assert(q.auctionNet == math.floor(5000 * .95) and q.route == 'auction')
    local d = P.DataStatus()
    assert(d.source == 'auctionator' and d.days == 0 and d.priced == 2 and d.tracked == 3, 'your looted items: ' .. tostring(d.tracked))
    ages[8170] = 5; P.InvalidateStatus()
    assert(P.DataStatus().days == 3)
    NgcFarmDB.priceSource = 'blackthornes'; P.InvalidateStatus()
    assert(P.Market(8170) == bts and P.Source() == 'blackthornes')
    Auctionator = nil
end)

test('settings hold every setting and switch the price source', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmDB.priceSource = nil; NgcFarmDB.fee = .05
    savedFarm({items = {[8170] = 2}})
    ns.UI:Toggle()
    local panel = ns.UI.panel
    panel.tabs.options.scripts.OnClick()
    assert(panel.tab == 'options' and panel.options:IsShown() and not panel.history:IsShown() and panel.header:GetText() == 'Settings')
    for _, key in ipairs({'vendor', 'fallback', 'map', 'minimap', 'fee', 'killPlates', 'passive', 'sampleToast'}) do assert(panel[key], key .. ' missing') end
    for _, key in ipairs({'locked', 'recording', 'measuredKPH', 'observedDrops', 'noSkin', 'calibrationNote'}) do assert(panel[key] == nil, key .. ' still there') end
    assert(panel.sourceButtons.blackthornes:GetText():find('» Blackthornes TS', 1, true))
    assert(panel.sourceNote:GetText():find('Auctionator: |cffff8a7anot loaded', 1, true))
    assert(panel.fee:GetText() == '5' and panel.areaYards:GetText() == '25')
    panel.areaYards:SetText('40'); panel.areaYards.scripts.OnEnterPressed(panel.areaYards)
    assert(NgcFarmDB.areaYards == 40 and panel.areaYards:GetText() == '40')
    NgcFarmDB.areaYards = nil
    panel.styleButtons.outline.scripts.OnClick()
    assert(NgcFarmDB.areaStyle == 'outline' and panel.styleButtons.outline:GetText():find('» Outline', 1, true))
    panel.fee:SetText('10'); panel.fee.scripts.OnEnterPressed(panel.fee)
    assert(NgcFarmDB.fee == .1 and panel.fee:GetText() == '10')
    panel.fee:SetText('250'); panel.fee.scripts.OnEnterPressed(panel.fee)
    assert(NgcFarmDB.fee == .1 and panel.fee:GetText() == '10', 'invalid fee rejected')
    Auctionator = {API = {v1 = {GetAuctionPriceByItemID = function() return 1000 end, GetAuctionAgeByItemID = function() return 1 end}}}
    panel.sourceButtons.auctionator.scripts.OnClick()
    assert(NgcFarmDB.priceSource == 'auctionator' and panel.sourceButtons.auctionator:GetText():find('» Auctionator', 1, true))
    ns.UI:Refresh()
    assert(panel.dataStatus:GetText():find('AH prices (Auctionator): newest 1 day old', 1, true), panel.dataStatus:GetText())
    panel.vendor:SetChecked(true); panel.vendor.scripts.OnClick(panel.vendor)
    panel.tabs.farming.scripts.OnClick()
    assert(panel.tab == 'farming' and not panel.options:IsShown() and NgcFarmDB.vendorOnly == true)
    assert(panel.status:GetText():find('AH cut 10%', 1, true) and panel.status:GetText():find('vendor prices only', 1, true), panel.status:GetText())
    panel.vendor:SetChecked(false); panel.vendor.scripts.OnClick(panel.vendor)
    assert(NgcFarmDB.vendorOnly == false)
    NgcFarmDB.priceSource = 'blackthornes'; NgcFarmDB.fee = .05; Auctionator = nil
    ns.Prices.InvalidateStatus()
end)

test('Farms page: your farms in the list and the sidebar; details, rename, remove a mob (confirmed, no Restore), delete', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('MobMarkers.lua'), '@MobMarkers.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmDB.customFarms, NgcFarmDB.customNextID = {}, 1
    ns.UI:Toggle()
    local panel = ns.UI.panel
    assert(panel.header:GetText() == 'Farms' and panel.listTitle:GetText() == 'YOUR FARMS' and not panel.rows[1]:IsShown())
    assert(panel.listEmpty:IsShown() and panel.listEmpty:GetText():find('No saved farms yet.', 1, true) and panel.recordButton:IsShown() and not panel.archiveButton:IsShown())
    assert(panel.sideFarms == nil and panel.mode == 'list' and not panel.scroll:IsShown())
    NgcFarmDB.customFarms[1] = {id = 7, name = 'Tanaris D1', zone = 'Tanaris', started = 1, map = 1, seconds = 1800, xp = 9000,
        kills = {{id = 5425, name = 'Starving Blisterpaw', x = -7176, y = -3364}, {id = 5422, name = 'Scorpid Hunter', x = -7180, y = -3370}},
        path = {{-7170, -3360}, {-7190, -3380}}, items = {[4304] = 12, [8170] = 2},
        npcs = {{id = 5425, name = 'Starving Blisterpaw', count = 1}, {id = 5422, name = 'Scorpid Hunter', count = 1}}}
    ns.UI:Refresh()
    local b = panel.rows[1]
    assert(b:IsShown() and b.row.custom and b.title:GetText():find('Tanaris D1', 1, true) and b.kph:GetText():find('4 kills/h', 1, true) and not panel.listEmpty:IsShown())
    assert(b.delete == nil, 'no one-click delete on the list')
    assert(panel.status:GetText():find('1 farm', 1, true))
    b.scripts.OnClick(b, 'LeftButton')
    assert(panel.mode == 'detail' and panel.backButton:IsShown() and not panel.listScroll:IsShown())
    assert(panel.routeTitle:GetText():find('Tanaris D1 • farm', 1, true) and not panel.routeTitle:GetText():lower():find('custom', 1, true))
    assert(panel.cards[2].value:GetText() == '4' and panel.cards[3].title:GetText() == 'SAMPLE' and panel.cards[3].value:GetText():find('Poor', 1, true))
    assert(b.title:GetText():find('grade_poor.tga', 1, true))
    assert(panel.groups.loot:IsShown() and panel.groups.skin == nil, 'one Loot table')
    assert(panel.members.rows[1].value:GetText() == '|cff8f8f94my kills:|r 1' and panel.customDelete:IsShown(), panel.members.rows[1].value:GetText())
    local sample = panel.groups.loot.sample
    assert(sample:IsShown() and sample:GetText():find('My drop: no loot observations yet', 1, true), 'old farm: drop chances unknown')
    assert(-panel.members.point[3] - (-panel.stats.point[3]) <= panel.stats.height + 13 + (panel.warnings:IsShown() and 40 or 0), 'MOBS right under the cards')
    assert(panel.mapPoints:IsShown() and panel.mapPoints:GetText():find('on the map', 1, true))
    -- Sample card: the next grade from the grade table; only your own kills and time.
    local nextGrade = ns.Recorder.NextGrade(ns.Recorder.GRADES[#ns.Recorder.GRADES])
    GameTooltip.lines = nil; panel.cards[3].scripts.OnEnter(panel.cards[3])
    assert(GameTooltip.text == 'Sample: Poor' and GameTooltip.lines[1] == 'Next: ' .. nextGrade.name
        and GameTooltip.lines[2] == 'Kills: 2 / ' .. nextGrade.kills and GameTooltip.lines[3] == 'Time: 30 / ' .. nextGrade.minutes .. ' min',
        table.concat(GameTooltip.lines, ' | '))
    assert(nextGrade.key == 'bronze' and nextGrade.kills == 20 and nextGrade.minutes == 5)
    assert(GameTooltip.lines[4] == 'Shift: details' and #GameTooltip.lines == 4, '3.10: the grade rules under Shift')
    IsShiftKeyDown = function() return true end
    GameTooltip.lines = nil; panel.cards[3].scripts.OnEnter(panel.cards[3])
    IsShiftKeyDown = nil
    assert(GameTooltip.lines[4] == 'Only your own recorded kills and time count.')
    assert(GameTooltip.lines[#GameTooltip.lines] == 'Grades (kills and minutes): Bronze 20+ kills & 5+ min, Silver 75 & 15, Gold 200 & 30.')
    GameTooltip.lines = nil; panel.cards[1].scripts.OnEnter(panel.cards[1])
    assert(GameTooltip.text == 'Gold / hour' and table.concat(GameTooltip.lines, '\n'):find('not gold sold', 1, true))
    assert(panel.customContinue:IsShown() and panel.customContinue.farmID == 7)
    assert(NgcFarmDB.mapSpot == 'c7' and #NgcFarmDB.routeNPCs == 2)
    -- The chosen farm marks only its own mobs.
    ns.Session.Start(true)
    assert(ns.MobMarkers:IsMarked(5425) and ns.MobMarkers:IsMarked(5422) and not ns.MobMarkers:IsMarked(113))
    ns.Session.Finish()
    -- Rename (Enter or Rename); an empty name changes nothing.
    assert(panel.customName:IsShown() and panel.customName.edit:GetText() == 'Tanaris D1')
    panel.customName.edit:SetText('  Scorpids  '); panel.customName.save.scripts.OnClick()
    assert(NgcFarmDB.customFarms[1].name == 'Scorpids' and panel.routeTitle:GetText():find('Scorpids', 1, true))
    panel.customName.edit:SetText(''); panel.customName.edit.scripts.OnEnterPressed(panel.customName.edit)
    assert(NgcFarmDB.customFarms[1].name == 'Scorpids')
    -- X on a mob asks first (the two lines of the confirmation), then deletes its data from this
    -- farm. 3.2: no "removed" row and no Restore; Cancel changes nothing.
    local popups = {}
    StaticPopupDialogs = {}
    function StaticPopup_Show(which, text, _, data) popups[#popups + 1] = {which = which, text = text, data = data}; return {} end
    local before = panel.cards[2].value:GetText()
    local hunterRow
    for _, r in ipairs(panel.members.rows) do if r:IsShown() and r.remove:IsShown() and r.remove.key == 5422 then hunterRow = r end end
    assert(hunterRow and hunterRow.restore == nil, 'remove button on members, no Restore button')
    hunterRow.remove.scripts.OnClick(hunterRow.remove)
    local ask = popups[1]
    assert(ask and ask.which == 'NGCFARM_REMOVE_MOB' and ask.data.farmID == 7 and ask.data.key == 5422, 'a confirmation first')
    assert(ask.text:find('Remove this NPC and its recorded loot from this farm?', 1, true) and ask.text:find('Global kill counts will remain unchanged.', 1, true), ask.text)
    assert(#NgcFarmDB.customFarms[1].kills == 2, 'nothing removed before the answer')
    StaticPopupDialogs.NGCFARM_REMOVE_MOB.OnAccept({}, ask.data)
    assert(#NgcFarmDB.customFarms[1].kills == 1 and #NgcFarmDB.routeNPCs == 1 and panel.cards[2].value:GetText() ~= before)
    local shown = 0
    for _, r in ipairs(panel.members.rows) do
        if r:IsShown() then
            shown = shown + 1
            assert(not r.title:GetText():find('removed', 1, true) and not (r.value:GetText() or ''):find('taken out', 1, true), r.title:GetText())
            assert(not (r.info:GetText() or ''):find('Restore', 1, true))
        end
    end
    assert(shown == 1 and NgcFarmDB.customFarms[1].removedMobs == nil, 'one mob left, nothing to restore')
    StaticPopup_Show, StaticPopupDialogs = nil, nil
    -- Delete asks for a second click.
    panel.customDelete.scripts.OnClick(panel.customDelete)
    assert(#NgcFarmDB.customFarms == 1 and panel.customDelete:GetText():find('Click again', 1, true))
    panel.customDelete.scripts.OnClick(panel.customDelete)
    assert(#NgcFarmDB.customFarms == 0 and not panel.rows[1]:IsShown() and panel.mode == 'list' and panel.listEmpty:IsShown(), 'deleted: back to the list')
end)

test('farm details: icons, My drop, short tooltips; red X removes an item for good; Loot and gold/h keep it', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('MobMarkers.lua'), '@MobMarkers.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmDB.customNextID = 10
    NgcFarmDB.customFarms = {
        {id = 7, name = 'Tanaris D1', zone = 'Tanaris', started = 1, map = 1, seconds = 1800, xp = 9000, killCount = 2,
            kills = {{id = 5425, name = 'Starving Blisterpaw', x = -7176, y = -3364}, {id = 5422, name = 'Scorpid Hunter', x = -7180, y = -3370}},
            items = {[4304] = 12, [8170] = 2}, npcs = {{id = 5425, name = 'Starving Blisterpaw', count = 1}, {id = 5422, name = 'Scorpid Hunter', count = 1}},
            drop = {v = 1, since = 1, kills = {[5425] = 1, [5422] = 1}, loot = {obs = {[5425] = 1, [5422] = 1}, empty = {}, hits = {[5425] = {[4304] = {1, 12}}, [5422] = {[8170] = {1, 2}}}},
                skin = {obs = {}, hits = {}}, loose = {}, group = 0, hidden = 0}},
        {id = 8, name = 'Other', zone = 'Tanaris', started = 1, map = 1, seconds = 600, killCount = 1,
            kills = {{id = 5425, name = 'Starving Blisterpaw', x = -7176, y = -3364}}, items = {[4304] = 3},
            npcs = {{id = 5425, name = 'Starving Blisterpaw', count = 1}}}}
    NgcFarmDB.customSchema = nil
    ns.UI:Toggle()
    local panel = ns.UI.panel
    for _, b in ipairs(panel.rows) do if b.row and b.row.custom and b.row.custom.id == 7 then b.scripts.OnClick(b) end end
    assert(panel.selected == 'c7' and panel.mode == 'detail')

    local group = panel.groups.loot
    local function cell(id) for _, c in ipairs(group.rows) do if c:IsShown() and c.data and c.data.item.id == id then return c end end end
    local hide, leather = cell(4304), cell(8170)
    assert(hide and leather and hide.remove:IsShown() and hide.remove.farmID == 7 and hide.remove.itemID == 4304, 'red X per item')
    assert(hide.rate:GetText() == '12' and group.title:GetText():find('2 items', 1, true) and panel.removed == nil, 'no Removed items section')
    -- Icon: the item's id and name; left-click opens the Wowhead Forever link of that item.
    assert(hide.icon.kind == 'item' and hide.icon.id == 4304)
    hide.icon.scripts.OnEnter(hide.icon)
    assert(GameTooltip.text == hide.data.item.name and GameTooltip.lines[#GameTooltip.lines] == 'Click for Wowhead Forever link.')
    hide.icon.scripts.OnClick(hide.icon, 'LeftButton')
    assert(ns.Media.popup:IsShown() and ns.Media.popup.box:GetText() == 'https://www.wowhead.com/forever/item=4304' and ns.Media.popup.box.focused)
    assert(NgcFarmDB.customFarms[1].excluded == nil, 'the icon never removes the item')
    ns.Media.popup:Hide()
    -- My drop in every row, from the farm's observed sources (both mobs: 1 of 2 had it).
    assert(hide.drop:IsShown() and hide.drop:GetText():find('My drop: 50.0% (1/2)', 1, true), hide.drop:GetText())
    assert(leather.drop:GetText():find('My drop: 50.0% (1/2)', 1, true))
    GameTooltip.lines = nil; hide.dropHover.scripts.OnEnter(hide.dropHover)
    assert(GameTooltip.text == 'My drop' and GameTooltip.lines[1] == '1 of 2 observed sources.' and GameTooltip.lines[2] == 'Starving Blisterpaw: 1/1', table.concat(GameTooltip.lines, ' | '))
    local all = table.concat(GameTooltip.lines, '\n')
    assert(all:find('Your sample, not the official drop rate.', 1, true) and not all:find('Item ID', 1, true) and not all:find('http', 1, true))
    -- Remove: one short line.
    GameTooltip.lines = nil; hide.remove.scripts.OnEnter(hide.remove)
    assert(GameTooltip.lines[1] == 'Remove permanently from this farm.' and #GameTooltip.lines == 1)
    local farm = NgcFarmDB.customFarms[1]
    local before = {gold = panel.cards[1].value:GetText(), split = panel.split:GetText(), kills = farm.killCount, obs = farm.drop.loot.obs[5422]}
    panel.scroll.height = 100; panel.scroll:SetVerticalScroll(80)
    hide.remove.scripts.OnClick(hide.remove)
    assert(farm.excluded and farm.excluded[4304] and farm.items[4304] == 12, 'saved by item id in the farm, pieces kept')
    assert(farm.killCount == before.kills and farm.drop.loot.obs[5422] == before.obs, 'statistics kept')
    assert(not cell(4304) and cell(8170) and group.title:GetText():find('1 item', 1, true), group.title:GetText())
    -- The other item's My drop does not change (same denominator).
    assert(cell(8170).drop:GetText():find('My drop: 50.0% (1/2)', 1, true))
    -- 3.0: what you received does not change: gold/h and Loot stay.
    assert(panel.cards[1].value:GetText() == before.gold and panel.split:GetText() == before.split, 'gold/h keeps every item received')
    assert(panel.scroll:GetVerticalScroll() == 80, 'scroll position kept')
    assert(NgcFarmDB.customFarms[2].excluded == nil, 'the other farm keeps the item')
    -- No way back in the UI, and not twice.
    assert(not ns.Recorder.SetExcluded(7, 4304) and not ns.Recorder.SetExcluded(7, 4304, false) and farm.excluded[4304])
    leather = cell(8170); leather.remove.scripts.OnClick(leather.remove)
    assert(not cell(8170) and group.empty:IsShown() and group.empty:GetText() == 'No items left on this farm\'s list.')
    -- Reused rows: nothing of an item shown before stays.
    for _, r in ipairs(group.rows) do assert(not r:IsShown() and r.data == nil and r.icon.id == nil and r.remove.itemID == nil) end
    -- Settings: the notice switch (on by default), off hides the notice at once.
    assert(loadchunk(read('SampleToast.lua'), '@SampleToast.lua'))('NgcFarm', ns)
    panel.tabs.options.scripts.OnClick()
    ns.SampleToast:Show(ns.Recorder.GRADES[3], 20, 300)
    assert(ns.SampleToast:IsShown())
    panel.sampleToast:SetChecked(false); panel.sampleToast.scripts.OnClick(panel.sampleToast)
    assert(NgcFarmDB.sampleToast == false and not ns.SampleToast:IsShown())
    assert(not ns.SampleToast:Show(ns.Recorder.GRADES[2], 75, 900) and not ns.SampleToast:IsShown())
    panel.sampleToast:SetChecked(true); panel.sampleToast.scripts.OnClick(panel.sampleToast)
    GameTooltip.lines = nil; panel.sampleToast.scripts.OnEnter(panel.sampleToast)
    assert(GameTooltip.lines[2] == 'Grades (kills and minutes): ' .. ns.Recorder.GradeThresholds() .. '.', tostring(GameTooltip.lines[2]))
    panel.tabs.farming.scripts.OnClick()
end)

test('recording: farms do not open while recording, the list and its selection stay; a saved recording opens', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('MobMarkers.lua'), '@MobMarkers.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    savedFarm({name = 'First'}); savedFarm({name = 'Second'})
    ns.UI:Toggle()
    local panel = ns.UI.panel
    local b = panel.rows[2]
    b.scripts.OnClick(b)
    local chosen = b.row.spot.id
    assert(panel.selected == chosen and panel.mode == 'detail')
    assert(ns.Recorder:Start(), 'recording starts')
    assert(panel.mode == 'list' and panel.listHint:GetText():find('Recording a farm', 1, true) and not panel.recordButton.enabledState, panel.listHint:GetText())
    assert(panel.selected == chosen and panel.rows[2].selected:IsShown(), 'the list keeps the farm last opened')
    panel.rows[1].scripts.OnClick(panel.rows[1])
    assert(panel.mode == 'list' and panel.selected == chosen, 'a farm cannot be opened while recording')
    ns.Recorder:Stop()
    assert(not ns.Recorder.IsRecording() and panel.mode == 'list' and panel.selected == chosen and panel.rows[2].selected:IsShown(), 'nothing saved: the list as it was')
    NgcFarmDB.customNextID = 5
    assert(ns.Recorder:Start())
    local rec = ns.Recorder.Current()
    rec.map, rec.zone, rec.seconds = 1, 'Tanaris', 600
    rec.kills[1] = {id = 5422, name = 'Scorpid Hunter', x = -7180, y = -3370, t = 1}
    local farm = ns.Recorder:Stop()
    assert(farm and farm.name == 'Scorpid Hunter', tostring(farm and farm.name))
    assert(panel.view == 'farms' and panel.mode == 'detail' and panel.selected == 'c' .. farm.id and NgcFarmDB.mapSpot == 'c' .. farm.id, tostring(panel.selected))
    assert(panel.routeTitle:GetText():find('Scorpid Hunter', 1, true), 'its details are shown')

    if ns.Session.IsRunning() or ns.Session.IsPaused() then SlashCmdList.NGCFARM('stop') end
end)

test('right-click on a farm previews its area on the world map without choosing it', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('MobMarkers.lua'), '@MobMarkers.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    mockWorldMap(); mapCenter = {map = 1, x = -7180, y = -3370}
    function WorldMapFrame:SetMapID(id) self.mapID = id end
    NgcFarmDB.mapOverlay = false
    savedFarm({name = 'Elsewhere', zone = 'Elwynn Forest'}); savedFarm({name = 'Here', zone = 'Tanaris'})
    ns.UI:Toggle()
    local panel = ns.UI.panel
    assert(panel.listHint:GetText():find('right-click: map', 1, true))
    local chosen = panel.selected
    local b = panel.rows[2]
    assert(b:IsShown() and b.row.spot.id ~= chosen)
    local zone = b.row.spot.zone
    C_Map.GetMapChildrenInfo = function(c)
        if c == 1415 then return {{mapID = 1429, name = 'Elwynn Forest', mapType = 3}} end
        if c == 1414 then return {{mapID = 1446, name = 'Tanaris', mapType = 3}} end
        return {}
    end
    WorldMapFrame:Hide(); WorldMapFrame.mapID = 1
    b.scripts.OnClick(b, 'RightButton')
    assert(panel.selected == chosen, 'the chosen farm stays')
    assert(WorldMapFrame:IsShown() and WorldMapFrame.mapID == (zone == 'Tanaris' and 1446 or 1429), 'map opened at the zone: ' .. tostring(WorldMapFrame.mapID))
    assert(ns.MapOverlay.previewRow == b.row and ns.MapOverlay:CurrentRow() == b.row, 'drawn although the map setting is off')
    WorldMapFrame:Hide(); WorldMapFrame.hooks.OnHide(WorldMapFrame)
    assert(ns.MapOverlay.previewRow == nil and ns.MapOverlay:CurrentRow() ~= b.row, 'preview ends with the map')
end)

test('farms export and import as a text code (an imported copy keeps its numbers apart); TomTom waypoint', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('MobMarkers.lua'), '@MobMarkers.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    local R = ns.Recorder
    NgcFarmDB.customFarms, NgcFarmDB.customNextID = {}, 1
    local farm = R.Commit({name = 'Scorpids "east"', zone = 'Tanaris', map = 1, seconds = 1800, xp = 9000, coins = 1234, started = 5,
        kills = {{id = 5422, name = 'Scorpid Hunter', x = -7180, y = -3370}, {id = 5422, name = 'Scorpid Hunter', x = -7181.5, y = -3371}},
        npcs = {{id = 5422, name = 'Scorpid Hunter', count = 2}}, items = {[8154] = 3, [4306] = 1.5},
        spawns = {{id = 5422, name = 'Scorpid Hunter', x = -7180, y = -3370, kills = 2}}, seen = {}, sightingCount = 0, walked = 120,
        mobLoot = {[5422] = {items = {[8154] = 3}, coins = 1234}}})
    -- No limit, nothing deleted: past WARN_FARMS only a chat reminder; the size is shown in Settings.
    local msgs = {}
    local chat = DEFAULT_CHAT_FRAME
    DEFAULT_CHAT_FRAME = {AddMessage = function(_, m) msgs[#msgs + 1] = m end}
    local saved, nextID = NgcFarmDB.customFarms, NgcFarmDB.customNextID
    NgcFarmDB.customFarms = {}
    for i = 1, R.WARN_FARMS + 2 do NgcFarmDB.customFarms[i] = {id = 1000 + i, name = 'F' .. i, kills = {{id = 1, x = i, y = i}}} end
    R.Commit({name = 'One more', kills = {}})
    assert(#NgcFarmDB.customFarms == R.WARN_FARMS + 3 and NgcFarmDB.customFarms[1].name == 'F1', 'oldest kept')
    assert(#msgs == 1 and msgs[1]:find(tostring(R.WARN_FARMS + 3) .. ' farms saved', 1, true) and msgs[1]:find('Farms page', 1, true), tostring(msgs[1]))
    local count, bytes = R.StoreStats()
    assert(count == R.WARN_FARMS + 3 and bytes > 0 and R.SizeText(bytes):find('KB', 1, true))
    NgcFarmDB.customFarms, NgcFarmDB.customNextID, DEFAULT_CHAT_FRAME = saved, nextID, chat
    local code = R.Export(farm)
    assert(code:sub(1, 6) == 'NGCF1:' and not code:find('[^%w%+/=:]'), 'paste-safe text')
    local copy = R.Import('  ' .. code .. '  ')
    assert(copy and copy.id == 2 and copy.name == 'Scorpids "east" 2' and copy.imported, tostring(copy and copy.name))
    -- Someone else's numbers: in legacy, shown, never your sample or drop chance.
    assert(copy.legacy.seconds == 1800 and copy.legacy.coins == 1234 and copy.legacy.items[8154] == 3 and copy.legacy.items[4306] == 1.5)
    assert(copy.legacy.killCount == 2 and copy.legacy.mobLoot[5422].coins == 1234 and copy.legacy.npcCounts[1].count == 2)
    assert(copy.seconds == 0 and copy.coins == 0 and copy.killCount == 0 and next(copy.items) == nil and copy.npcs[1].count == 0)
    assert(#copy.kills == 2 and copy.kills[2].x == -7181.5 and copy.spawns[1].kills == 2, 'where the farm is stays')
    assert(select(2, R.Import('hello')):find('NGCF1', 1, true) and select(2, R.Import('NGCF1:AAAA')))
    assert(R.Import('NGCF1:' .. code:sub(7, 40)) == nil, 'cut code refused')
    -- In the window: Export opens the code, Import adds and selects the farm, its details say what is not yours.
    ns.UI:Toggle()
    local panel = ns.UI.panel
    assert(panel.importButton:IsShown())
    panel.rows[1].scripts.OnClick(panel.rows[1], 'LeftButton')
    assert(panel.customExport:IsShown() and panel.customExport.farmID == panel.rows[1].row.custom.id)
    panel.customExport.scripts.OnClick(panel.customExport)
    local d = panel.textDialog
    assert(d:IsShown() and d.edit:GetText():sub(1, 6) == 'NGCF1:' and not d.accept:IsShown())
    panel.backButton.scripts.OnClick(panel.backButton)
    panel.importButton.scripts.OnClick()
    assert(d:IsShown() and d.accept:IsShown() and d.edit:GetText() == '' and d.note:GetText():find('your own sample starts at zero', 1, true))
    d.edit:SetText('rubbish'); d.accept.scripts.OnClick()
    assert(d:IsShown() and d.note:GetText():find('Not an NgcFarm farm code', 1, true))
    d.edit:SetText(code); d.accept.scripts.OnClick()
    assert(not d:IsShown() and #R.List() == 3 and panel.selected == 'c3' and NgcFarmDB.mapSpot == 'c3', tostring(panel.selected))
    assert(panel.detail:GetText():find('Imported numbers (not yours, not used): 2 kills, 30 min.', 1, true), panel.detail:GetText())
    assert(panel.cards[3].value:GetText():find('Poor', 1, true), 'no sample from imported numbers')
    -- TomTom: the button shows only with TomTom and sets an arrow to the middle of the spawns.
    assert(not panel.waypoint:IsShown())
    local added
    TomTom = {AddWaypoint = function(_, mapID, x, y, opts) added = {mapID, x, y, opts.title} end}
    mockWorldMap(); mapCenter = {map = 1, x = -7180, y = -3370}
    C_Map.GetMapChildrenInfo = function(c) return c == 1414 and {{mapID = 1446, name = 'Tanaris', mapType = 3}} or {} end
    ns.UI:Refresh()
    assert(panel.waypoint:IsShown())
    panel.waypoint.scripts.OnClick(panel.waypoint)
    assert(added and added[1] == 1446 and added[2] > 0 and added[2] < 1 and added[4]:find('Scorpids', 1, true), 'waypoint')
    TomTom = nil
end)

test('3.0.2 Farms page: list, search, details and Back to farms keep search, scroll and selection; no session change', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('MobMarkers.lua'), '@MobMarkers.lua'))('NgcFarm', ns)
    assert(loadchunk(read('Modules.lua'), '@Modules.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmAPI.RegisterModule({id = 'mailer', name = 'Mailer', Build = function() end})
    local S = ns.Session
    S.Start(true)
    local session = S.Current()
    ns.UI:Toggle()
    local panel = ns.UI.panel
    local moduleY = panel.moduleButtons[1].point[3]
    -- No farms: the message and Record a farm; the sidebar has only Farms, History, Settings and Modules.
    assert(panel.mode == 'list' and panel.listEmpty:IsShown() and panel.listEmpty:GetText():find('No saved farms yet.', 1, true) and panel.recordButton:IsShown())
    assert(panel.searchHint:IsShown() and panel.search:IsShown() and not panel.rows[1]:IsShown() and panel.sideFarms == nil)
    -- One farm, then a long list (3.1: sorted by gold/h, equal values by name); the sidebar never changes.
    local first = savedFarm({name = 'Boars of Elwynn', zone = 'Elwynn Forest'})
    ns.UI:Refresh()
    assert(panel.rows[1]:IsShown() and not panel.rows[2]:IsShown() and not panel.listEmpty:IsShown())
    for i = 1, 59 do savedFarm({name = (i % 3 == 0 and 'Scorpid ' or 'Wolf ') .. i, zone = i % 3 == 0 and 'Tanaris' or 'Duskwood'}) end
    ns.UI:Refresh()
    assert(panel.rows[60]:IsShown() and panel.listContent.height == 60 * ns.UI.ROW_STEP and panel.moduleButtons[1].point[3] == moduleY)
    assert(panel.rows[1].row.custom.id == first.id and panel.rows[60].point[3] == -59 * ns.UI.ROW_STEP, 'rows one under the other')
    -- Search: name or zone, any case; nothing found says so.
    panel.search:SetText('tanaris'); panel.search.scripts.OnTextChanged(panel.search, true)
    assert(panel.rows[19]:IsShown() and not panel.rows[20]:IsShown() and not panel.searchHint:IsShown())
    for i = 1, 19 do assert(panel.rows[i].row.spot.zone == 'Tanaris') end
    panel.search:SetText('scorpid 33'); panel.search.scripts.OnTextChanged(panel.search, true)
    assert(panel.rows[1].row.spot.name:find('Scorpid 33', 1, true) and not panel.rows[2]:IsShown())
    panel.search:SetText('nothing like it'); panel.search.scripts.OnTextChanged(panel.search, true)
    assert(not panel.rows[1]:IsShown() and panel.listEmpty:GetText() == 'No farms match "nothing like it".')
    panel.search:SetText('wolf'); panel.search.scripts.OnTextChanged(panel.search, true)
    assert(panel.rows[40]:IsShown() and not panel.rows[41]:IsShown())
    -- Scroll down, open a farm: its details in the same area; nothing activated, the session untouched.
    panel.listScroll:SetVerticalScroll(700)
    local b = panel.rows[20]
    local id = b.row.spot.id
    b.scripts.OnClick(b, 'LeftButton')
    assert(panel.mode == 'detail' and panel.selected == id and panel.scroll:IsShown() and panel.backButton:IsShown())
    assert(not panel.listScroll:IsShown() and not panel.search:IsShown() and not panel.recordButton:IsShown())
    assert(panel.routeTitle:GetText():find(b.row.spot.name, 1, true) and panel.tabs.farming.bar.shown)
    assert(S.Current() == session and S.Context() == 'session' and S.ActiveFarm() == nil and not ns.Recorder.IsRecording())
    -- Other pages and back: the details stay where they were.
    panel.tabs.history.scripts.OnClick(); assert(panel.history:IsShown() and not panel.tabs.farming.bar.shown)
    panel.tabs.options.scripts.OnClick(); assert(panel.options:IsShown())
    panel.moduleButtons[1].scripts.OnClick(panel.moduleButtons[1]); assert(panel.tab == 'module:mailer')
    ns.UI:SelectTab('farming')
    assert(panel.mode == 'detail' and panel.selected == id and S.Current() == session)
    -- Back to farms: the same search, scroll position and the farm opened marked.
    panel.backButton.scripts.OnClick(panel.backButton)
    assert(panel.mode == 'list' and panel.search:GetText() == 'wolf' and panel.listScroll:GetVerticalScroll() == 700)
    assert(panel.rows[20].row.spot.id == id and panel.rows[20].selected:IsShown() and not panel.rows[19].selected:IsShown())
    -- The Farms button also goes back to the list as it was.
    panel.rows[20].scripts.OnClick(panel.rows[20], 'LeftButton')
    panel.tabs.farming.scripts.OnClick()
    assert(panel.mode == 'list' and panel.search:GetText() == 'wolf' and panel.listScroll:GetVerticalScroll() == 700)
    -- Rename in the details: the list follows without a /reload.
    panel.rows[20].scripts.OnClick(panel.rows[20], 'LeftButton')
    panel.customName.edit:SetText('Wolf renamed'); panel.customName.save.scripts.OnClick()
    panel.backButton.scripts.OnClick(panel.backButton)
    local found = false
    for _, r in ipairs(panel.rows) do if r:IsShown() and r.row.spot.id == id and r.title:GetText():find('Wolf renamed', 1, true) then found = true end end
    assert(found, 'renamed in the list')
    -- Deleting the farm shown: back to the list, which no longer has it.
    for _, r in ipairs(panel.rows) do if r:IsShown() and r.row.spot.id == id then r.scripts.OnClick(r, 'LeftButton'); break end end
    panel.customDelete.scripts.OnClick(panel.customDelete); panel.customDelete.scripts.OnClick(panel.customDelete)
    assert(panel.mode == 'list' and #ns.Recorder.List() == 59)
    for _, r in ipairs(panel.rows) do if r:IsShown() then assert(r.row.spot.id ~= id) end end
    -- A farm saved meanwhile appears at once (the best gold/h first) once the search is cleared.
    panel.search:SetText(''); panel.search.scripts.OnTextChanged(panel.search, true)
    local new = savedFarm({name = 'Fresh one', coins = 9000000}); ns.Recorder.OnChange(function() end); ns.UI:Refresh()
    assert(panel.rows[1].row.custom.id == new.id and panel.searchHint:IsShown() and panel.listScroll:GetVerticalScroll() == 0)
    -- Window scale changes no layout of the page.
    local w, h = panel.listScroll.width, panel.listScroll.height
    ns.UI:ApplyScale(1.5, true); ns.UI:ApplyScale(.6, true); ns.UI:Refresh()
    assert(panel.listScroll.width == w and panel.listScroll.height == h and panel.rows[1].width == ns.UI.LIST_W - 24)
    assert(S.Current() == session and S.ActiveFarm() == nil, 'the session never changed while browsing')
    S.Finish()
end)

test('settings pages: short descriptions, no removed options, no empty rows', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    local M, made = getmetatable(UIParent), {}
    local createFrame, fontString, texture = CreateFrame, M.CreateFontString, M.CreateTexture
    CreateFrame = function(kind, name, parent, ...) local f = createFrame(kind, name, parent, ...); made[#made + 1] = f; return f end
    function M:CreateFontString() local f = CreateFrame(); f.parent = self; return f end
    function M:CreateTexture() local f = CreateFrame(); f.parent = self; return f end
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmDB.respawnTimers = true                       -- an old setting must not bring anything back
    ns.UI:Toggle()
    CreateFrame, M.CreateFontString, M.CreateTexture = createFrame, fontString, texture
    local panel = ns.UI.panel
    panel.tabs.options.scripts.OnClick()
    local pages = panel.optionPages
    assert(pages.prices:IsShown() and not pages.map:IsShown() and not pages.session:IsShown() and not pages.data:IsShown())
    assert(panel.optionTabs.prices:GetText():find('Prices', 1, true) and not panel.optionTabs.prices:GetText():find('results', 1, true))
    panel.optionTabs.map.scripts.OnClick()
    assert(pages.map:IsShown() and not pages.prices:IsShown() and NgcFarmDB.optionsPage == 'map')
    local function onPage(w, page) while w do if w == page then return true end; w = w.parent end return false end
    assert(onPage(panel.map, pages.map) and onPage(panel.minimap, pages.map) and onPage(panel.bagCheck, pages.session)
        and onPage(panel.recordingNote, pages.data) and onPage(panel.vendor, pages.prices) and onPage(panel.fallback, pages.prices), 'widgets on their pages')
    assert(panel.respawnTimers == nil, 'no respawn timer toggle')
    local blocks = pages.map.blocks
    local last = blocks[#blocks]
    assert(onPage(panel.areaYards, last) and pages.map.contentHeight == last.y + last.h, 'Map page ends with the radius row, no gap')
    -- No text of a removed feature anywhere in Settings.
    for _, f in ipairs(made) do
        local text = type(f.text) == 'string' and f.text or ''
        if text ~= '' then
            for _, bad in ipairs({'Single Mob', 'Extended Farm', 'Show unavailable', 'Use my kill rate', 'Use my drop rates', 'Experimental',
                    'Record custom farms', 'custom farm', 'Skinning farms', 'Tailoring', 'database spawns', 'respawn'}) do
                assert(not text:find(bad, 1, true), 'removed feature left in the window: ' .. text)
            end
        end
    end
    -- Nameplate kill counts: short description, tooltip on the switch, summary as its own line.
    local hasDesc = false
    for _, f in ipairs(made) do if onPage(f, pages.data) and f.text == 'K: n beside enemy nameplates: your kills of that NPC.' then hasDesc = true end end
    assert(hasDesc, 'short description of the nameplate switch')
    GameTooltip.lines = nil
    panel.killPlates.scripts.OnEnter(panel.killPlates)
    assert(GameTooltip.text == 'Show kill counts on nameplates' and #GameTooltip.lines == 1 and GameTooltip.lines[1] == 'Saved per character. Off only hides the labels: counting goes on.')
    local killRow = panel.killPlates.row
    local noteBlock = panel.killNote.parent
    assert(noteBlock.y == killRow.y + killRow.h, 'summary right under the switch')
    local kills = ns.Kills
    ns.Kills = {Summary = function() return 5, 1, 1795959850 end}
    ns.UI:RefreshOptions()
    assert(panel.killNote:GetText() == 'Recorded: 5 kills • 1 NPC type', panel.killNote:GetText())
    ns.Kills = kills
    ns.UI:RefreshOptions()
    local saved = panel.recordingNote:GetText()
    assert(saved:find('Saved: %d+ farms?') and saved:find('Rec in the session window', 1, true) and not saved:find('Grades:', 1, true), saved)
    assert(panel.migrationNote:GetText() == '', 'no 2.x data: no migration line')
    -- Visible descriptions: one short sentence, no tier lists or defaults.
    for key, page in pairs(pages) do
        for _, b in ipairs(page.blocks) do
            local desc = b.desc and b.desc:GetText() or ''
            assert(#desc <= 70, key .. ': description too long: ' .. desc)
            for _, bad in ipairs({'On by default', 'Off hides', 'last 15 min', 'Bronze, Silver', '(5 min)', 'last minute'}) do
                assert(not desc:find(bad, 1, true), key .. ': ' .. desc)
            end
        end
    end
    -- Layout: rows are stacked by their measured height. Simulate wrapping (7 px per character).
    local plainHeight = M.GetStringHeight
    function M:GetStringHeight()
        local text = (self.text or ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
        local n = 0
        for line in (text .. '\n'):gmatch('(.-)\n') do n = n + math.max(1, math.ceil(#line * 7 / (self.width or 600))) end
        return n * 15
    end
    local function checkPages(what)
        for key, page in pairs(pages) do
            local y = 14
            for i, b in ipairs(page.blocks) do
                assert(b.y == y and b.point[3] == -b.y, what .. ' ' .. key .. ': block ' .. i .. ' not at the end of the previous one')
                if b.desc and b.desc:GetText() ~= '' then
                    local top = -b.desc.point[3]
                    assert(top + b.desc:GetStringHeight() <= b.h, what .. ' ' .. key .. ': description runs into the next row: ' .. b.desc:GetText())
                end
                if b.name then assert(-b.name.point[3] + b.name:GetStringHeight() <= b.h, what .. ': name runs into the next row') end
                y = y + b.h
            end
            assert(page.contentHeight == y and page.height == y + 8, what .. ' ' .. key .. ': page height ' .. tostring(page.height))
        end
    end
    ns.UI:LayoutOptions(); checkPages('wide')
    local toastRow, passiveRow = panel.sampleToast.row, panel.passive.row
    assert(toastRow.y + toastRow.h == passiveRow.y, 'grade-up notice, then Passive tracking')
    toastRow.desc:SetText(string.rep('A much longer translated description of this option. ', 4))
    ns.UI:LayoutOptions(); checkPages('long text')
    assert(toastRow.h > 30 and passiveRow.y == toastRow.y + toastRow.h, 'long description pushes the next row down')
    panel.options.width = 600
    ns.UI:LayoutOptions(); checkPages('narrow')
    panel.options.width = 1024
    M.GetStringHeight = plainHeight
    ns.UI:LayoutOptions()
end)

test('modules: registered addons get a sidebar button below your farms and their own page', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('Modules.lua'), '@Modules.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    local API = NgcFarmAPI
    assert(API and API.VERSION >= 2 and API.UI and API.UI.button and API.UI.THEME, 'global API with the NgcFarm look')
    savedFarm({name = 'One'}); savedFarm({name = 'Two'})
    ns.UI:Toggle()
    local panel = ns.UI.panel
    assert(panel.moduleEmpty:IsShown(), 'no modules yet')
    local built, shown = 0, 0
    API.RegisterModule({id = 'mailer', name = 'Mailer', description = 'Mail to your banker',
        Build = function(page, api) built = built + 1; page.title = api.UI.label(page, 'Mailer page', 22, -20, 300, 14) end,
        OnShow = function() shown = shown + 1 end})
    assert(not pcall(API.RegisterModule, {id = 'bad id!'}), 'ids are checked')
    local b = panel.moduleButtons[1]
    assert(b:IsShown() and b:GetText():find('Mailer', 1, true) and not panel.moduleEmpty:IsShown())
    -- Under Farms / History / Settings, at a fixed place: saved farms never move it.
    assert(panel.moduleTitle.point[3] < panel.tabs.options.point[3] and b.point[3] < panel.moduleTitle.point[3], 'Modules under the navigation')
    local before = b.point[3]
    for i = 1, 20 do savedFarm({name = 'More ' .. i}) end
    ns.UI:Refresh(); ns.UI:ModulesChanged()
    assert(b.point[3] == before and panel.moduleTitle.point[3] == ns.UI.MODULES_Y, 'the sidebar does not grow with the farms')
    b.scripts.OnClick(b)
    assert(panel.tab == 'module:mailer' and panel.header:GetText() == 'Mailer' and built == 1 and shown == 1)
    assert(panel.modulePages.mailer:IsShown() and panel.modulePages.mailer.title:GetText() == 'Mailer page')
    assert(b.bar.shown, 'active in the sidebar')
    panel.tabs.history.scripts.OnClick()
    assert(not panel.modulePages.mailer:IsShown() and panel.tab == 'history' and not b.bar.shown)
    panel.tabs.farming.scripts.OnClick()
    assert(API.Open('mailer') and panel.tab == 'module:mailer' and built == 1 and shown == 2, 'built once, shown again')
    local db = API.DB('mailer'); db.banker = 'Bankalt'
    assert(NgcFarmDB.modules.mailer.banker == 'Bankalt' and API.DB('mailer') == db)
    assert(not API.Open('nothing'))
    API.RegisterModule({id = 'broken', name = 'Broken', Build = function() error('boom') end})
    assert(API.Open('broken') and panel.modulePages.broken.error:GetText():find('boom', 1, true))
    panel.tabs.farming.scripts.OnClick()
    assert(panel.tab == 'farming' and not panel.modulePages.broken:IsShown())
    -- Farms opens its list from any page; Farms is marked.
    panel.tabs.history.scripts.OnClick()
    panel.tabs.farming.scripts.OnClick()
    assert(panel.tab == 'farming' and panel.mode == 'list' and panel.tabs.farming.bar.shown and panel.rows[1]:IsShown())
    -- Item values for modules: NgcFarm's own quote (with the fee from Settings).
    local quote, fees = ns.Prices.Quote, {}
    ns.Prices.Quote = function(item, count, _, fee) fees[#fees + 1] = fee; if item == 2589 then return {total = 30 * count} end; return {route = 'quality-unknown'} end
    NgcFarmDB.fee = .1
    assert(API.ItemValue(2589, 20) == 600 and fees[1] == .1)
    assert(API.ItemValue(1234, 1) == nil, 'no price: nil, not 0')
    ns.Prices.Quote = quote
end)

test('options: Module shortcuts lists installed modules, a switch each; disabled ones dimmed and kept', function()
    local list = {
        {name = 'NgcFarm_Mailer', meta = {['X-NgcFarm-Module'] = 'mailer', ['X-NgcFarm-Name'] = 'Mailer', ['X-NgcFarm-Action'] = 'Open mailer'}, loaded = true},
        {name = 'NgcDestroyer', meta = {['X-NgcFarm-Module'] = 'destroyer', ['X-NgcFarm-Name'] = 'Destroyer', ['X-NgcFarm-Action'] = 'Open bag cleanup'}, enabled = false},
        {name = 'NgcFinances', meta = {['X-NgcFarm-Module'] = 'finances', ['X-NgcFarm-Name'] = 'Finances', ['X-NgcFarm-Action'] = 'Open account finances'}, lod = true},
    }
    local function get(n) for i, a in ipairs(list) do if a.name == n or i == n then return a end end end
    C_AddOns = {GetNumAddOns = function() return #list end,
        GetAddOnInfo = function(i) local a = get(i); return a.name, a.name, '', a.enabled ~= false, a.enabled == false and 'DISABLED' or nil end,
        GetAddOnMetadata = function(n, k) local a = get(n); return a and a.meta[k] end,
        IsAddOnLoaded = function(n) return get(n).loaded or false end,
        IsAddOnLoadOnDemand = function(n) return get(n).lod or false end,
        GetAddOnEnableState = function(n) return get(n).enabled == false and 0 or 2 end}
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('Modules.lua'), '@Modules.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    assert(loadchunk(read('SessionHUD.lua'), '@SessionHUD.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmAPI.RegisterModule({id = 'mailer', name = 'Mailer', Build = function() end, shortcut = {label = 'Mailer', action = 'Open mailer'}})
    ns.UI:Toggle()
    local panel = ns.UI.panel
    panel.tabs.options.scripts.OnClick(); ns.UI:ShowOptionsPage('session'); ns.UI:RefreshOptions()
    local rows = panel.shortcutBlock.rows
    assert(#rows == 4 and not panel.shortcutBlock.empty:IsShown(), 'Farms (3.4.1) and one row per installed module')
    assert(rows[1].entry.id == 'farms', 'Farms first')
    local function row(label) for _, r in ipairs(rows) do if r.shown and r.entry and r.entry.label == label then return r end end end
    local m, d, f = row('Mailer'), row('Destroyer'), row('Finances')
    assert(m and d and f, 'all three')
    assert(m.switch:GetChecked() and m.switch.enabledState == true and m.desc:GetText() == 'Open mailer', 'on by default')
    assert(f.switch:GetChecked() and f.desc:GetText():find('loads on the first click', 1, true), 'load on demand is listed as installed')
    assert(d.switch.enabledState == false and d.name:GetText():find('Disabled', 1, true) and d.desc:GetText() == 'Disabled', 'disabled: dimmed, marked')
    -- Turning one off hides its icon only; the module stays registered.
    m.switch:SetChecked(false); m.switch.scripts.OnClick(m.switch)
    assert(NgcFarmDB.hud.shortcuts.mailer == false and ns.Modules.Get('mailer'))
    ns.UI:RefreshOptions()
    assert(not row('Mailer').switch:GetChecked(), 'kept after a refresh')
    -- The disabled module keeps a choice made before.
    NgcFarmDB.hud.shortcuts.destroyer = false; ns.UI:RefreshOptions()
    assert(not row('Destroyer').switch:GetChecked())
    -- Uninstalled from the list: only what is registered now is listed; nothing at all: one line.
    list = {}; ns.UI:RefreshOptions()
    assert(row('Mailer') and not row('Destroyer') and not row('Finances') and not panel.shortcutBlock.empty:IsShown())
    ns.Modules.list, ns.Modules.byId = {}, {}; ns.Modules.Changed(); ns.UI:RefreshOptions()
    assert(not row('Mailer') and row('Farms') and not panel.shortcutBlock.empty:IsShown(), 'only Farms left')
    C_AddOns = nil
end)

test('main window shows the age of the AH data (no drop or spawn database line) and toggles the map', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    mockWorldMap(); mapCenter = {map = 1, x = -7180, y = -3370}
    function date(_, t) return 'D' .. t end
    savedFarm()
    ns.UI:Toggle()
    local panel = ns.UI.panel
    local text = panel.dataStatus:GetText()
    assert(text:find('AH prices: D1795284491', 1, true) and text:find('imported snapshot', 1, true), text)
    assert(text:find('(0 min ago', 1, true) and not text:find('outdated', 1, true))
    assert(not text:find('wowforeverfriends', 1, true) and not text:find('baseline', 1, true) and not text:find('Downloader', 1, true), text)
    BlackthornesTSDB = {prices = {['CAMWOW EU5 Realm 6 PvP-Horde'] = {[2318] = {market = 1, seen = 1795284498}}}}
    ns.UI:Refresh()
    assert(not panel.dataStatus:GetText():find('live', 1, true), 'live table is re-read at most every 30 s')
    clock = clock + 31; ns.UI:Refresh()
    text = panel.dataStatus:GetText()
    assert(text:find('D1795284498 (0 min ago, live Blackthornes scan)', 1, true) and not text:find('snapshot', 1, true), text)
    function time() return 1795284500 + 3 * 86400 end
    clock = clock + 31; ns.UI:Refresh()
    assert(panel.dataStatus:GetText():find('outdated, scan the AH', 1, true))
    function UnitFactionGroup() return 'Alliance' end
    ns.UI:Refresh()
    assert(panel.dataStatus:GetText():find('none for CAMWOW EU5 Realm 6 PvP-Alliance', 1, true))
    function UnitFactionGroup() return 'Horde' end
    ns.UI:SelectTab('farming'); panel.rows[1].scripts.OnClick(panel.rows[1], 'LeftButton')      -- the farm opened is the one drawn
    panel.map:SetChecked(true); panel.map.scripts.OnClick(panel.map)

    assert(NgcFarmDB.mapOverlay == true and ns.MapOverlay.row ~= nil and ns.MapOverlay.row.custom)
    panel.minimap:SetChecked(true); panel.minimap.scripts.OnClick(panel.minimap)
    assert(NgcFarmDB.minimapRoute == true)
    panel.minimap:SetChecked(false); panel.minimap.scripts.OnClick(panel.minimap)
    assert(NgcFarmDB.minimapRoute == false)
end)

test('real gold: coins from chat, one Loot (Skinning included once), kills and busy time; no drop data per NPC', function()
    local T, S = ns.Tracker, ns.Session
    BlackthornesTSDB = nil; NgcFarmDB.priceSource = nil; NgcFarmDB.fee = .05
    NgcFarmDB.observed = nil
    YOU_LOOT_MONEY, GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = 'You loot %s', '%d Gold', '%d Silver', '%d Copper'
    assert(T.ParseCoins('1 Gold, 2 Silver, 3 Copper') == 10203 and T.ParseCoins('45 Copper') == 45)
    assert(T.MoneyFromChat('You loot 2 Silver, 5 Copper') == 205 and T.MoneyFromChat('Thrall loots 5 Gold') == 0)
    S.Start(true)
    local ev = function(name, a, b, c) T._events.scripts.OnEvent(T._events, name, a, b, c) end
    local window
    function GetNumLootItems() return #window end
    function GetLootSlotLink(i) return window[i].id and ('|cffffffff|Hitem:' .. window[i].id .. '::::::::60:::::|h[x]|h|r') end
    function GetLootSlotType(i) return window[i].money and 2 or 1 end
    function GetLootSlotInfo(i) return nil, window[i].text, window[i].q end
    function GetLootSourceInfo(i) return 'Creature-0-1-2-3-113-00A1', window[i].q end
    -- Corpse: 2 Linen Cloth + 37 copper. Then Skinning: 1 Light Leather.
    window = {{id = 2589, q = 2}, {money = true, q = 37, text = '37 Copper'}}
    clock = 1000; ev('PLAYER_REGEN_DISABLED'); clock = 1010; ev('PLAYER_REGEN_ENABLED')
    ev('LOOT_OPENED')
    clock = 1012; ev('LOOT_CLOSED')
    coreFrame.scripts.OnEvent(coreFrame, 'CHAT_MSG_LOOT', 'You receive loot: |cffffffff|Hitem:2589::::::::60:::::|h[Linen Cloth]|h|rx2.')
    coreFrame.scripts.OnEvent(coreFrame, 'CHAT_MSG_MONEY', 'You loot 37 Copper')
    window = {{id = 2318, q = 1}}
    ev('UNIT_SPELLCAST_START', 'player', 'cast', 8613); clock = 1014
    ev('UNIT_SPELLCAST_SUCCEEDED', 'player', 'cast', 8613)
    ev('LOOT_OPENED'); clock = 1015; ev('LOOT_CLOSED')
    coreFrame.scripts.OnEvent(coreFrame, 'CHAT_MSG_LOOT', 'You receive loot: |cffffffff|Hitem:2318::::::::60:::::|h[Light Leather]|h|r.')
    local s = S.Current()
    assert(s.kills == 1 and s.skins == 1, 'one corpse, skinned once (a Skinning window is no kill): ' .. s.kills .. '/' .. s.skins)
    assert(s.copper == 37 and s.items[2589] == 2 and s.items[2318] == 1 and s.skinItems == nil and s.clothItems == nil)
    assert(math.abs(s.busy - 15) < 1e-6, 'busy = fight 10 + loot 2 + cast 2 + loot 1, got ' .. s.busy)
    local r = S.GetReport()
    assert(r.coins == 37 and r.total == r.itemValue + 37 and r.itemValue == r.items and r.lootValue == r.itemValue and r.itemCount == 3)
    assert(r.kills == 1 and r.killsPerHour == 0 and r.killsPerHourReady == false, '3.8: k/h only after the first minute')
    assert(NgcFarmDB.observed == nil, 'no drop data per NPC is written')
    ev('LOOT_OPENED'); assert(s.kills == 1, 're-opening the same corpse is no new kill')
    -- Nameplate deaths of mobs you fought (as before).
    local saved = {UnitIsDead, UnitIsTapDenied, UnitIsPlayer, UnitGUID, issecretvalue, UnitThreatSituation, UnitIsUnit}
    local plateGUID = {nameplate1 = 'Creature-0-1-2-3-113-00A1', nameplate2 = 'Creature-0-1-2-3-113-00B2',
        nameplate3 = 'Creature-0-1-2-3-113-00C3', nameplate4 = 'secret', nameplate5 = 'Creature-0-1-2-3-113-00E5',
        nameplate6 = 'Creature-0-1-2-3-113-00F6'}
    local dead, threat, target = {nameplate1 = true, nameplate3 = true}, {}, nil
    function UnitIsDead(u) return dead[u] == true end
    function UnitIsTapDenied(u) return u == 'nameplate3' end
    function UnitIsPlayer() return false end
    function UnitGUID(u) return plateGUID[u] end
    function UnitThreatSituation(_, u) return threat[u] end
    function UnitIsUnit(a, b) return a == 'target' and b == target end
    function issecretvalue(v) return v == 'secret' end
    ev('NAME_PLATE_UNIT_REMOVED', 'nameplate1'); assert(s.kills == 1, 'looted corpse counted once')
    threat.nameplate2 = 1; ev('UNIT_HEALTH', 'nameplate2')
    dead.nameplate2 = true; ev('UNIT_HEALTH', 'nameplate2'); ev('UNIT_HEALTH', 'nameplate2')
    assert(s.kills == 2 and S.GetReport().kills == 2)
    ev('NAME_PLATE_UNIT_REMOVED', 'nameplate3'); assert(s.kills == 2, 'tagged by someone else')
    ev('UNIT_HEALTH', 'nameplate5'); dead.nameplate5 = true; ev('UNIT_HEALTH', 'nameplate5')
    assert(s.kills == 2, 'killed next to you by a guard: never fought')
    target = 'nameplate6'; dead.nameplate6 = true; ev('UNIT_HEALTH', 'nameplate6')
    assert(s.kills == 3, 'one-shot target counts')
    threat.nameplate4 = 1; ev('UNIT_HEALTH', 'nameplate4'); dead.nameplate4 = true; ev('UNIT_HEALTH', 'nameplate4')
    assert(S.GetReport().kills == 4 and s.hiddenDeaths == 1, 'hidden GUID death')
    UnitIsDead, UnitIsTapDenied, UnitIsPlayer, UnitGUID, issecretvalue, UnitThreatSituation, UnitIsUnit = unpack(saved)
    s.hiddenDeaths = nil
    -- Paused sessions do not count.
    S.Pause(); coreFrame.scripts.OnEvent(coreFrame, 'CHAT_MSG_MONEY', 'You loot 5 Gold'); assert(s.copper == 37)
    S.Finish()
    local e = ns.History.List()[1]
    assert(e.coins == 37 and e.kills == 3 and e.itemValue == r.itemValue and e.total == r.total and e.skinValue == nil, 'kills ' .. tostring(e.kills))
end)

test('2.0: NgcFarm takes over Skinning Gold saved data; sidebar, header and window scale', function()
    NgcFarmDB = nil
    SkinningGoldDB = {fee = .1, mode = 'ultimate', history = {{id = 1, started = 1, seconds = 60, total = 500}}, historyNextID = 2}
    coreFrame.scripts.OnEvent(coreFrame, 'ADDON_LOADED', 'NgcFarm')
    assert(NgcFarmDB.fee == .1 and #NgcFarmDB.history == 1 and SkinningGoldDB == nil)
    -- 3.0: the old mode is a removed setting: kept in the migration snapshot only.
    assert(NgcFarmDB.mode == nil and NgcFarmDB.backup30.data.mode == 'ultimate' and NgcFarmDB.dataVersion == 3)
    assert(NgcFarmDB.history[1].itemValue == 500, 'no coins known: the whole value is the item value')
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    savedFarm({name = 'Boars'})
    ns.UI:Toggle()
    local panel = ns.UI.panel
    assert(panel.titleLabel:GetText() == 'NgcFarm' and NgcFarmPanel == panel and panel.logo)
    assert(panel.sessionButton:GetText() == 'Session window' and panel.mapButton == nil)
    assert(panel.tabs.farming.bar.shown and not panel.tabs.history.bar.shown, 'active page marked in the sidebar')
    assert(panel.modeButtons == nil and panel.version:GetText() ~= '' and panel.sideFarms == nil)
    -- Farms, History, Settings, then Modules: Farms is one button, no farm in the sidebar.
    local y = function(w) return w.point[3] end
    assert(y(panel.tabs.farming) > y(panel.tabs.history) and y(panel.tabs.history) > y(panel.tabs.options) and y(panel.tabs.options) > y(panel.moduleTitle))

    panel.tabs.history.scripts.OnClick()
    assert(panel.header:GetText() == 'Session History' and panel.tabs.history.bar.shown and not panel.tabs.farming.bar.shown)
    panel.tabs.farming.scripts.OnClick()
    assert(panel.tab == 'farming' and panel.header:GetText() == 'Farms')
    -- Window scale: saved, shown in percent, clamped.
    panel.scaleSlider.scripts.OnValueChanged(panel.scaleSlider, 1.2, true)
    assert(NgcFarmDB.windowScale == 1.2 and panel.scalePct:GetText() == '120%')
    panel.scaleSlider.scripts.OnValueChanged(panel.scaleSlider, 3, true)
    assert(NgcFarmDB.windowScale == 1.5 and panel.scalePct:GetText() == '150%')
    panel.scaleSlider.scripts.OnValueChanged(panel.scaleSlider, .1, true)
    assert(NgcFarmDB.windowScale == .6)
    local applied = 0
    local apply = ns.UI.ApplyScale
    ns.UI.ApplyScale = function(...) applied = applied + 1; return apply(...) end
    panel.scaleSlider.scripts.OnMouseDown(panel.scaleSlider)
    for _, v in ipairs({.7, .9, 1.1, 1.3}) do panel.scaleSlider.scripts.OnValueChanged(panel.scaleSlider, v, true) end
    assert(applied == 0 and panel.scalePct:GetText() == '130%' and NgcFarmDB.windowScale == .6, 'no rescale while dragging')
    panel.scaleSlider.scripts.OnMouseUp(panel.scaleSlider)
    assert(applied == 1 and NgcFarmDB.windowScale == 1.3)
    ns.UI.ApplyScale = apply
    -- Gold/h of the recording beside each farm name, kills/h below.
    ns.UI:Refresh()
    local row1 = panel.rows[1]
    assert(row1.avg:GetText() == ns.Money(row1.row.perHour) .. '/h' and row1.kph:GetText():find('kills/h', 1, true), row1.avg:GetText())

    -- Toggle switches keep the knob in sync.
    panel.tabs.options.scripts.OnClick()
    panel.vendor:SetChecked(true); assert(panel.vendor.knob.point[3] == 'RIGHT')
    panel.vendor:SetChecked(false); assert(panel.vendor.knob.point[3] == 'LEFT')
    -- Session window: font size and opacity from Settings.
    assert(loadchunk(read('SessionHUD.lua'), '@SessionHUD.lua'))('NgcFarm', ns)
    ns.SessionHUD:Create(); ns.UI:RefreshOptions()
    assert(panel.hudFontValue:GetText() == '11 pt' and panel.hudOpacityValue:GetText() == '95%')
    local h0 = ns.SessionHUD.frame.height
    panel.hudFont.scripts.OnValueChanged(panel.hudFont, 16)
    assert(NgcFarmDB.hud.font == 16 and ns.SessionHUD.frame.height > h0 and panel.hudFontValue:GetText() == '16 pt', 'bigger text, taller window')
    panel.hudOpacity.scripts.OnValueChanged(panel.hudOpacity, 41)
    assert(math.abs(NgcFarmDB.hud.opacity - .4) < 1e-9 and panel.hudOpacityValue:GetText() == '40%')
    NgcFarmDB.hud.font, NgcFarmDB.hud.scale, NgcFarmDB.hud.point = 14, 1.7, 'TOPLEFT'
    SlashCmdList.NGCFARM('hud reset')
    assert(NgcFarmDB.hud.font == nil and NgcFarmDB.hud.scale == nil and NgcFarmDB.hud.point == nil and NgcFarmDB.hud.visible == true)
    local mainShown = panel:IsShown()
    ns.SessionHUD.frame.main.scripts.OnClick()
    assert(panel:IsShown() ~= mainShown)
    ns.SessionHUD.frame.main.scripts.OnClick()
    assert(panel:IsShown() == mainShown)
    ns.SessionHUD:SetVisible(false)
    -- Session window options (2.21 - 2.24) stay.
    panel.hudXP:SetChecked(false); panel.hudXP.scripts.OnClick(panel.hudXP)
    assert(NgcFarmDB.hud.showXP == false and not ns.SessionHUD.frame.xp:IsShown())
    panel.hudXP:SetChecked(true); panel.hudXP.scripts.OnClick(panel.hudXP)
    assert(panel.hudTTL:GetChecked() and panel.hudQuality:GetChecked() and not panel.hudMouseover:GetChecked() and not panel.hudCombat:GetChecked())
    local rows = ns.SessionHUD.frame.statRows
    assert(rows.skins == nil and rows.cloth == nil, 'no Skins / Cloth rows')
    panel.hudTotal:SetChecked(true); panel.hudTotal.scripts.OnClick(panel.hudTotal)
    assert(NgcFarmDB.hud.totalOnly == true and not rows.loot.name:IsShown() and rows.total.name:IsShown())
    panel.hudTotal:SetChecked(false); panel.hudTotal.scripts.OnClick(panel.hudTotal)
    local before = ns.MapOverlay:IsEnabled()
    panel.map:SetChecked(not before); panel.map.scripts.OnClick(panel.map)
    assert(ns.MapOverlay:IsEnabled() ~= before)
    panel.map:SetChecked(before); panel.map.scripts.OnClick(panel.map)
    panel.footClose.scripts.OnClick(); assert(not panel:IsShown())
    NgcFarmDB.windowScale = nil
end)

test('TradeSkillMaster price source: TSM_API prices, app data age, price key and window', function()
    local got = {}
    function TSM_APPHELPER_LOAD_DATA(tag, realm, data) got[#got + 1] = tag end
    assert(loadchunk(read('Prices.lua'), '@Prices.lua'))('NgcFarm', ns)
    local P = ns.Prices
    local now = time()
    TSM_APPHELPER_LOAD_DATA('AUCTIONDB_NON_COMMODITY_DATA', 'PvP-Horde', 'return {downloadTime=' .. (now - 7200) .. ',fields={}}')
    TSM_APPHELPER_LOAD_DATA('AUCTIONDB_REGION_STAT', 'Forever-EU', 'return {downloadTime=' .. (now - 200000) .. ',fields={}}')
    TSM_APPHELPER_LOAD_DATA('APP_INFO', 'Global', 'return {}')
    assert(#got == 3 and P.tsmDownloads.realm == now - 7200 and P.tsmDownloads.region == now - 200000)
    savedFarm({items = {[8170] = 4, [2318] = 2}})
    NgcFarmDB.priceSource = 'tsm'; NgcFarmDB.tsmPrice = nil
    P.InvalidateStatus()
    NgcFarmDB.priceFallback = false
    assert(P.Market(8170) == nil and select(2, P.Market(8170)) == 'tsm-unavailable' and P.DataStatus().unavailable)
    NgcFarmDB.priceFallback = nil
    assert(P.Market(8170) and select(2, P.Market(8170)).fallback, 'TSM missing: the next source with a price')
    local asked = {}
    TSM_API = {GetCustomPriceValue = function(key, itemString)
        asked[#asked + 1] = key .. '|' .. itemString
        local prices = {dbmarket = {[8170] = 2400, [2318] = 80}, dbminbuyout = {[8170] = 2100}, dbregionmarketavg = {[8170] = 3000}}
        return (prices[key] or {})[tonumber(itemString:match('^i:(%d+)$'))]
    end}
    P.InvalidateStatus()
    assert(P.SourceAvailable('tsm') and P.TSMPrice() == 'dbmarket')
    local value, meta = P.Market(8170)
    assert(value == 2400 and asked[#asked] == 'dbmarket|i:8170' and meta.source == 'TradeSkillMaster (DBMarket)')
    assert(math.abs(meta.age - 7200) < 2 and not meta.stale)
    local d = P.DataStatus()
    assert(d.source == 'tsm' and d.priced == 2 and d.tracked == 2 and d.key == 'dbmarket', 'your looted items: ' .. tostring(d.tracked))
    NgcFarmDB.tsmPrice = 'dbregionmarketavg'; P.InvalidateStatus()
    value, meta = P.Market(8170)
    assert(value == 3000 and math.abs(meta.age - 200000) < 2 and meta.stale, 'region data uses the region download time')
    assert(P.Quote(8170, 1, 1, .05).auctionNet == math.floor(3000 * .95), 'quote cache follows the TSM price key')
    NgcFarmDB.tsmPrice = nil
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    ns.UI:Toggle()
    local panel = ns.UI.panel
    panel.tabs.options.scripts.OnClick()
    assert(panel.sourceButtons.tsm:GetText():find('» TradeSkillMaster', 1, true) and panel.tsmPriceButton:GetText() == 'TSM price: DBMarket')
    panel.tsmPriceButton.scripts.OnClick()
    assert(NgcFarmDB.tsmPrice == 'dbminbuyout' and panel.tsmPriceButton:GetText() == 'TSM price: DBMinBuyout')
    assert(ns.UI:DataStatusText():find('AH prices (TSM DBMinBuyout): app data', 1, true) and ns.UI:DataStatusText():find('looted items priced', 1, true), ns.UI:DataStatusText())
    for _ = 1, 3 do panel.tsmPriceButton.scripts.OnClick() end
    assert(NgcFarmDB.tsmPrice == 'dbmarket', 'cycles back')
    panel.sourceButtons.blackthornes.scripts.OnClick()
    assert(P.Source() == 'blackthornes' and panel.tsmPriceButton.enabledState == false)
    TSM_API, TSM_APPHELPER_LOAD_DATA, NgcFarmDB.tsmPrice = nil, nil, nil
end)

test('respawn timers removed (2.14) and 3.0 data: old saved data migrates once, kept data stays', function()
    local T, Rec, S = ns.Tracker, ns.Recorder, ns.Session
    local farms = {{name = 'Boars', kills = {{id = 113, x = 1, y = 2, t = 3}}, schema = 2}}
    local old = {fee = .05, respawnTimers = true, useObserved = true, mapOverlay = true, recording = true,
        customFarms = farms, calibration = {samples = {{kills = 30, seconds = 600, busy = 400}}},
        observed = {[113] = {kills = 40, skins = 12, copper = 900, loot = {[769] = {20, 25}}, skin = {[2318] = {10, 14}},
            respawn = {best = 90, samples = 3}},
            [525] = {kills = 5, skins = 0, copper = 0, loot = {}, skin = {}},
            [999] = {respawn = {best = 120, samples = 1}}, bad = 'x'}}
    NgcFarmDB = old
    coreFrame.scripts.OnEvent(coreFrame, 'ADDON_LOADED', 'NgcFarm')
    assert(NgcFarmDB == old, 'the same table, not a reset')
    assert(old.respawnTimers == nil and old.observed[113].respawn == nil and old.observed[999].respawn == nil)
    local o = old.observed[113]
    assert(o.kills == 40 and o.skins == 12 and o.copper == 900 and o.loot[769][1] == 20 and o.skin[2318][2] == 14, 'drop statistics kept (legacy)')
    assert(old.observed[525].kills == 5 and type(old.observed[999]) == 'table' and old.observed.bad == 'x')
    assert(old.customFarms == farms and #farms[1].kills == 1 and farms[1].kills[1].t == 3, 'your farms kept')
    -- 3.0: settings of removed features go to the snapshot, the rest stays.
    assert(old.useObserved == nil and old.recording == nil and old.calibration == nil and old.mapOverlay == true and old.fee == .05)
    local b = old.backup30.data
    assert(b.useObserved == true and b.recording == true and #b.calibration.samples == 1, 'kept in the snapshot')
    assert(S.MigrateSavedVariables(old) == 0)
    coreFrame.scripts.OnEvent(coreFrame, 'ADDON_LOADED', 'NgcFarm')
    assert(old.observed[113].kills == 40 and old.backup30.data == b, 'running again changes nothing, the snapshot is not written twice')
    assert(S.MigrateSavedVariables(nil) == 0 and S.MigrateSavedVariables({observed = 'x'}) == 0)
    for _, key in ipairs({'LearnRespawn', 'ObservedRespawn', 'MIN_RESPAWN', 'MAX_RESPAWN', 'RESPAWN_SAMPLES'}) do
        assert(T[key] == nil, 'Tracker.' .. key .. ' still exists')
    end
    assert(Rec.LearnRespawns == nil and type(Rec.Build) == 'function')
end)

test('watch: bags full estimate, idle auto-pause and resume, auto-start in the chosen farm, crowding', function()
    local W, S = ns.Watch, ns.Session
    W.ResetBags(); W.ResetCrowd()
    local free = {[0] = 10, 6, 0, 0, 4}
    C_Container = {GetContainerNumFreeSlots = function(bag) return free[bag], bag == 4 and 512 or 0 end}
    assert(W.FreeSlots() == 16, 'profession bags do not count')
    assert(W.Bags() == nil, 'bag space check is off by default')
    NgcFarmDB.bagCheck = true
    clock = 1000; S.Start(true); W.Activity(clock)
    W.SampleBags(1000); free[0] = 6; W.SampleBags(1300)
    local b = W.Bags()
    assert(b.free == 12 and math.abs(b.perMinute - .8) < 1e-9 and math.abs(b.minutes - 15) < 1e-9 and not b.warn)
    free[0] = 2; free[1] = 0; W.SampleBags(1600)
    b = W.Bags(); assert(b.warn and b.free == 2, 'warn near full')
    NgcFarmDB.bagCheck = nil
    clock = 1600; W.Activity(1600)
    assert(not W.CheckIdle(1700))
    clock = 1790
    assert(W.CheckIdle(1790) and S.IsPaused() and S.Current().autoPaused)
    assert(math.abs(S.Current().minutes * 60 - 600) < 1e-6, 'idle 190 s taken off: ' .. S.Current().minutes * 60)
    clock = 2000; W.OnCombat(2000)
    assert(S.IsRunning() and not S.Current().autoPaused, 'combat resumes')
    NgcFarmDB.autoPause = false; W.Activity(0); assert(not W.CheckIdle(9999), 'off in Settings')
    NgcFarmDB.autoPause = nil
    S.Finish()
    -- Auto-start: only when on and fighting inside the chosen farm (one of yours).
    local farm = savedFarm()
    NgcFarmDB.mapSpot, NgcFarmDB.autoStart = 'c' .. farm.id, true
    ns.MapOverlay = {PlayerWorld = function() return -7180 + 50, -3370, 1 end}
    W.OnCombat(); assert(S.IsRunning() and S.ActiveFarm() and S.ActiveFarm().key == 'c' .. farm.id, 'started in the farm: it is the active farm')
    S.Finish()
    assert(S.IsPassive(), 'Stop: passive tracking again')
    ns.MapOverlay.PlayerWorld = function() return -7180 + 5000, -3370, 1 end
    W.OnCombat(); assert(S.IsPassive() and not S.ActiveFarm(), 'not outside it (passive goes on)')
    NgcFarmDB.mapSpot = 113; ns.MapOverlay.PlayerWorld = function() return -7180, -3370, 1 end
    W.OnCombat(); assert(S.IsPassive() and not S.ActiveFarm(), 'a 2.x generator farm never starts anything')
    NgcFarmDB.autoStart = nil; ns.MapOverlay = nil
    assert(W.Alternative == nil, 'no "try another farm" from a generated list')
    -- Crowding: off by default; on: other players' nameplates (last minute) and mobs tapped by others (5 min).
    local saved = {UnitIsPlayer, UnitIsUnit, UnitGUID}
    assert(not W.SeePlayer('nameplate1', 3000) and W.Crowd(3000).off and not W.Crowd(3000).crowded, 'off by default')
    W.TappedByOthers(3000); NgcFarmDB.crowdCheck = true; assert(W.Crowd(3000).tapped == 0, 'nothing kept while off')
    function UnitIsPlayer(u) return u:find('^nameplate') ~= nil end
    function UnitIsUnit() return false end
    function UnitGUID(u) return 'Player-' .. u end
    for i = 1, 3 do W.SeePlayer('nameplate' .. i, 3000) end
    local c = W.Crowd(3010)
    assert(c.players == 3 and c.crowded)
    assert(W.Crowd(3100).players == 0, 'players seen over a minute ago drop out')
    for i = 1, 5 do W.TappedByOthers(3100) end
    assert(W.Crowd(3200).crowded and W.Crowd(3500).tapped == 0)
    NgcFarmDB.crowdCheck = nil
    UnitIsPlayer, UnitIsUnit, UnitGUID = unpack(saved)
    C_Container = nil
end)

test('no Blizzard-only actions: the combat log event is never registered', function()
    for _, name in ipairs({'Migrate.lua', 'Core.lua', 'Watch.lua', 'Tracker.lua', 'Recorder.lua', 'Passive.lua', 'Kills.lua', 'MobMarkers.lua',
            'KillPlates.lua', 'Leveling.lua', 'SessionHUD.lua', 'UI.lua', 'MapOverlay.lua', 'Prices.lua'}) do
        assert(not read(name):find('COMBAT_LOG_EVENT', 1, true), name .. ' registers the combat log')
    end
end)

test('3.1 farm list sort: gold/h both ways, names both ways, ties, missing gold/h last, search first, kept over /reload', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('MobMarkers.lua'), '@MobMarkers.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmDB.customFarms, NgcFarmDB.customNextID, NgcFarmDB.farmSort = {}, 1, nil
    local rich = savedFarm({name = 'beta', coins = 900000, items = {}})
    local poor = savedFarm({name = 'Alpha', coins = 1000, items = {}})
    local same1 = savedFarm({name = 'Gamma', coins = 50000, items = {}})
    local same2 = savedFarm({name = 'gamma', coins = 50000, items = {}})        -- same value and name (any case): by farm id
    local none = savedFarm({name = 'Aardvark', coins = 0, seconds = 0, items = {}})   -- no recorded time: no gold/h
    local partial = savedFarm({name = 'Delta', coins = 30000, items = {[999999] = 2}})  -- an item without a price
    ns.UI:Toggle()
    local panel = ns.UI.panel
    local function order()
        local out = {}
        for _, b in ipairs(panel.rows) do if b:IsShown() then out[#out + 1] = b.row.custom.id end end
        return table.concat(out, ',')
    end
    local function ids(...) return table.concat({...}, ',') end
    -- Default: Gold / h high to low; the value each row shows; no gold/h at the end.
    assert(ns.UI.FarmSort() == 'gold_desc' and panel.sortButton:GetText() == 'Sort: Gold / h: High to low')
    assert(order() == ids(rich.id, same1.id, same2.id, partial.id, poor.id, none.id), order())
    local rowOf = {}
    for _, b in ipairs(panel.rows) do if b:IsShown() then rowOf[b.row.custom.id] = b end end
    assert(rowOf[none.id].avg:GetText():find('—', 1, true) and rowOf[partial.id].avg:GetText():find('*', 1, true), 'no data is not 0; partial keeps its mark')
    assert(rowOf[rich.id].row.sortGold == rowOf[rich.id].row.perHour, 'sorted by the shown value')
    -- The menu: four choices; Low to high keeps the missing one last.
    assert(not panel.sortMenu:IsShown()); panel.sortButton.scripts.OnClick(panel.sortButton); assert(panel.sortMenu:IsShown() and #panel.sortMenu.options == 4)
    panel.sortMenu.options[2].scripts.OnClick(panel.sortMenu.options[2])
    assert(NgcFarmDB.farmSort == 'gold_asc' and not panel.sortMenu:IsShown())
    assert(order() == ids(poor.id, partial.id, same1.id, same2.id, rich.id, none.id), order())
    ns.UI.SetFarmSort('name_asc')
    assert(order() == ids(none.id, poor.id, rich.id, partial.id, same1.id, same2.id) and panel.sortButton:GetText() == 'Sort: Name: A–Z', order())
    ns.UI.SetFarmSort('name_desc')
    assert(order() == ids(same1.id, same2.id, partial.id, rich.id, poor.id, none.id), order())
    assert(NgcFarmDB.customFarms[2].name == 'Alpha' and NgcFarmDB.customFarms[1].name == 'beta', 'names are not changed')
    -- Search first, then the order; the farm opened stays marked by id.
    panel.search:SetText('gamma'); panel.search.scripts.OnTextChanged(panel.search, true)
    assert(order() == ids(same1.id, same2.id))
    ns.UI.SetFarmSort('gold_desc')
    assert(order() == ids(same1.id, same2.id), 'equal values: name, then id')
    panel.search:SetText(''); panel.search.scripts.OnTextChanged(panel.search, true)
    panel.rows[1].scripts.OnClick(panel.rows[1], 'LeftButton')
    assert(panel.mode == 'detail' and panel.selected == 'c' .. rich.id and not panel.sortButton:IsShown())
    -- A price change (more coins here) moves a farm; the selection follows its id; no session started.
    panel.backButton.scripts.OnClick(panel.backButton)
    poor.coins = 99000000; ns.UI:Refresh()
    assert(panel.rows[1].row.custom.id == poor.id and panel.rows[2].row.custom.id == rich.id and panel.rows[2].selected:IsShown())
    assert(ns.Session.ActiveFarm() == nil and not ns.Recorder.IsRecording())
    -- Kept over /reload (saved variables); a broken value falls back to the default.
    ns.UI.SetFarmSort('name_desc'); assert(NgcFarmDB.farmSort == 'name_desc')
    NgcFarmDB.farmSort = 'nonsense'; assert(ns.UI.FarmSort() == 'gold_desc')
    assert(not ns.UI.SetFarmSort('nonsense'))
    -- Empty list: no error, the message.
    NgcFarmDB.customFarms = {}; ns.UI:Refresh(); assert(panel.listEmpty:IsShown() and order() == '')
end)

test('3.1 mob rows: a portrait per mob (its own NPC id), name beside it, no [copy link]; pieces are whole or marked ~', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('MobMarkers.lua'), '@MobMarkers.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmDB.npcDisplays = {[5422] = 777}
    local drawn = {}
    function SetPortraitTextureFromCreatureDisplayID(tex, display) drawn[#drawn + 1] = display; tex.portrait = display end
    local farm = savedFarm({name = 'Scorpids', items = {[8154] = 3.4, [4306] = 2}})
    farm.npcs[2] = {id = 5425, name = 'Starving Blisterpaw', count = 1}
    ns.UI:Toggle()
    local panel = ns.UI.panel
    panel.rows[1].scripts.OnClick(panel.rows[1], 'LeftButton')
    local hunter, paw
    for _, r in ipairs(panel.members.rows) do
        if r:IsShown() then
            assert(not r.title:GetText():find('copy link', 1, true))
            if r.portrait.id == 5422 then hunter = r elseif r.portrait.id == 5425 then paw = r end
        end
    end
    assert(hunter and paw and hunter.portrait.kind == 'npc' and hunter.portrait.image.portrait == 777 and paw.portrait.placeholder)
    assert(hunter.title.point[2] == 50 and hunter.portrait.width == ns.UI.PORTRAIT and hunter.height == ns.UI.MOB_ROW_H)
    paw.portrait.scripts.OnClick(paw.portrait, 'LeftButton')
    assert(ns.Media.popup.box:GetText() == 'https://www.wowhead.com/forever/npc=5425' and ns.Media.popup.title:GetText() == 'Starving Blisterpaw')
    ns.Media.popup:Hide()
    -- Pieces received: whole numbers; an estimate (after a mob was removed by its share) is marked.
    local est, whole
    for _, c in ipairs(panel.groups.loot.rows) do
        if c:IsShown() and c.data.item.id == 8154 then est = c elseif c:IsShown() and c.data.item.id == 4306 then whole = c end
    end
    assert(est.rate:GetText() == '~3' and est.piecesHover:IsShown() and whole.rate:GetText() == '2' and not whole.piecesHover:IsShown())
    -- An old farm without loot observations: "My drop: —", never a made-up number.
    assert(whole.drop:GetText():find('My drop: —', 1, true))
    GameTooltip.lines = nil; whole.dropHover.scripts.OnEnter(whole.dropHover)
    assert(GameTooltip.lines[1] == 'Not enough source data.')
    SetPortraitTextureFromCreatureDisplayID = nil
end)

local failed = 0
test('3.12: Settings pages scroll inside the area above the footer; switching pages starts at the top', function()
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    ns.UI:Toggle()
    local panel = ns.UI.panel
    panel.tabs.options.scripts.OnClick()
    local scroll, canvas = panel.optionScroll, panel.optionCanvas
    assert(scroll and canvas and scroll.child == canvas, 'a scroll frame')
    ns.UI:ShowOptionsPage('session')
    local page = panel.optionPages.session
    assert(page:GetParent() == canvas, 'the page is inside the scroll frame')
    assert(canvas.height == page.contentHeight + 8, 'scroll child as tall as the page: ' .. tostring(canvas.height))
    local top = 30 + 76 + ns.UI.OPTIONS_TOP
    assert(top + scroll.height <= 768, 'the view ends above the footer rule: ' .. (top + scroll.height))
    ns.UI:ShowOptionsPage('prices')
    assert(canvas.height == panel.optionPages.prices.contentHeight + 8)
end)

for _, name in ipairs(order) do
    fresh()
    local ok, err = pcall(tests[name])
    if ok then print('ok   ' .. name) else failed = failed + 1; print('FAIL ' .. name .. '\n     ' .. tostring(err)) end
end
print(string.format('%d tests, %d failed', #order, failed))
TEST_FAILURES = failed
if failed > 0 and os.exit and not NO_EXIT then os.exit(1) end
