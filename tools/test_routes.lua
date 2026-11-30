-- Route planner tests. Run with any Lua 5.1-compatible interpreter:
--   texlua tools/test_routes.lua      (or via tools/test_routes.py / lupa)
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
    for _, name in ipairs({'ImportedPrices.lua', 'Prices.lua', 'SpotsExtra.lua', 'Recommendations.lua',
        'RouteData.lua', 'Routes.lua', 'History.lua', 'Recorder.lua', 'Tracker.lua', 'Core.lua', 'Watch.lua'}) do
        assert(loadchunk(read(name), '@' .. name))('NgcFarm', ns)
        if name == 'Core.lua' then coreFrame = frame end
    end
    coreFrame.scripts.OnEvent(coreFrame, 'ADDON_LOADED', 'NgcFarm')
end

local tests, order = {}, {}
local function test(name, fn) tests[name] = fn; order[#order + 1] = name end
local function close(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) * math.max(1, math.abs(a), math.abs(b)) end
local P60H = {level = 60, skill = 300, faction = 'Horde'}

local function spot(id)
    for _, s in ipairs(ns.Spots) do if s.id == id then return s end end
end

local function nodeSet(row)
    local set, n = {}, 0
    for _, node in ipairs(row.order) do assert(not set[node], 'duplicate node'); set[node] = true; n = n + 1 end
    return set, n
end

test('route data covers every spot with sane nodes', function()
    local RD = ns.RouteData
    assert(type(RD.checked) == 'string' and RD.coreRadius == 300 and RD.candidateRadius == 800)
    for _, s in ipairs(ns.Spots) do
        local r = assert(RD.routes[s.id], 'missing route ' .. s.id)
        assert(r.map == 0 or r.map == 1)
        local core = 0
        local isSpot = {}
        for _, other in ipairs(ns.Spots) do isSpot[other.id] = true end
        for _, n in ipairs(ns.Routes.Nodes(s.id)) do
            local id, x, y = n.npc, n.x, n.y
            assert(x == x and y == y and math.sqrt(x * x + y * y) <= 800.1, 'node outside candidate radius')
            assert(n.respawn == nil, 'route nodes carry no respawn time')
            assert(isSpot[id] or RD.npcs[id], 'unknown NPC ' .. id)
            if id == s.id and math.sqrt(x * x + y * y) <= 300 then core = core + 1 end
        end
        assert(core == r.coreCount and core > 0, 'core count mismatch for ' .. s.id)
    end
    for id, npc in pairs(RD.npcs) do
        assert(npc.name ~= '' and npc.min <= npc.max)
        local sum = 0
        for _, item in ipairs(npc.skin) do sum = sum + item.chance end
        assert(sum <= 1.0001, 'skinning group > 1 for ' .. id)
        assert(npc.skinnable == (#npc.skin > 0))
        for _, section in ipairs({'loot', 'skin'}) do
            for _, item in ipairs(npc[section]) do
                assert(item.chance > 0 and item.chance <= 1 and item.quantity >= 1 and item.name ~= '')
            end
        end
    end
end)

test('money is shown as amounts with coin icons', function()
    local G, S, C = '|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t', '|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t', '|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t'
    assert(ns.Coins(13824) == '1' .. G .. ' 38' .. S .. ' 24' .. C)
    assert(ns.Coins(3824) == '38' .. S .. ' 24' .. C and ns.Coins(24) == '24' .. C and ns.Coins(0) == '0' .. C)
    assert(ns.Coins(100000) == '10' .. G .. ' 0' .. S .. ' 0' .. C)
    assert(ns.Coins(123456789) == '12,345' .. G .. ' 67' .. S .. ' 89' .. C)
    assert(ns.Coins(-150) == '-1' .. S .. ' 50' .. C and ns.Coins(99.6) == '1' .. S .. ' 0' .. C)
    assert(ns.Coins(nil) == nil and ns.Money(nil) == 'No price')
end)

test('two-opt untangles a crossed loop', function()
    local pts = {{x = 0, y = 0}, {x = 10, y = 10}, {x = 10, y = 0}, {x = 0, y = 10}}
    assert(close(ns.Routes.LoopLength(pts), 20 + 2 * math.sqrt(200)))
    ns.Routes.TwoOpt(pts)
    assert(close(ns.Routes.LoopLength(pts), 40))
    assert(ns.Routes.LoopLength({{x = 1, y = 1}}) == 0)
    assert(close(ns.Routes.LoopLength({{x = 0, y = 0}, {x = 3, y = 4}}), 10))
end)

test('route cycle, value and members are consistent', function()
    for _, s in ipairs(ns.Spots) do
        for _, coreOnly in ipairs({true, false}) do
        local row = ns.Routes.Evaluate(s, P60H, {mode = 'ultimate', killsPerHour = 60, coreOnly = coreOnly})
        assert(row.mode == 'ultimate' and row.routeKills > 0)
        local set, n = nodeSet(row)
        assert(n == row.routeKills)
        for node in pairs(set) do assert(node.distance <= (coreOnly and 300 or 800)) end
        assert(close(row.distanceYards, ns.Routes.LoopLength(row.order)))
        assert(close(row.travelSeconds, row.distanceYards / ns.Routes.SPEED))
        assert(close(row.cycleSeconds, math.max(row.travelSeconds + n * 60, 1)), 'walking + kills only')
        assert(row.waitSeconds == nil, 'no respawn waiting')
        assert(close(row.perHour, row.routeValue * 3600 / row.cycleSeconds))
        assert(close(row.routeValue, row.loot + row.skin))
        local sum = 0
        for _, m in ipairs(row.members) do sum = sum + m.contribution end
        assert(close(sum, row.routeValue, 1e-4), 'member contributions do not add up for ' .. s.id)
        local count = 0
        for _, m in ipairs(row.members) do count = count + m.locationCount end
        assert(count == n)
        assert(row.excludedCount + n == #ns.Routes.Nodes(s.id))
        end
    end
end)

test('the core floor includes every eligible NPC location inside the core', function()
    local row = ns.Routes.Evaluate(spot(113), {level = 6, skill = 1, faction = 'Alliance'}, {coreOnly = true, killsPerHour = 60})
    local expected = 0
    local maxLevel = {}
    for _, sp in ipairs(ns.Spots) do maxLevel[sp.id] = sp.max end
    for id, npc in pairs(ns.RouteData.npcs) do maxLevel[id] = npc.max end
    for _, n in ipairs(ns.Routes.Nodes(113)) do
        if n.distance <= 300 and (maxLevel[n.npc] or 99) <= 8 then expected = expected + 1 end   -- level 6: up to level 8
    end
    assert(row.eligible and row.routeKills == expected, row.routeKills .. ' vs ' .. expected)
    local names = {}
    for _, m in ipairs(row.members) do names[m.id] = true end
    assert(names[113] and names[30] and names[525], 'core neighbours missing')
end)

test('ultimate only adds locations that improve gold per hour', function()
    for _, s in ipairs(ns.Spots) do
        local options = {mode = 'ultimate', killsPerHour = 60}
        local saved = ns.Routes.MAX_NODES
        ns.Routes.MAX_NODES = 0
        local start = ns.Routes.Evaluate(s, P60H, options)
        ns.Routes.MAX_NODES = saved
        local row = ns.Routes.Evaluate(s, P60H, options)
        assert(row.perHour >= start.perHour - 1e-6, 'ultimate got worse for ' .. s.id)
        local full = ns.Routes.Evaluate(s, P60H, {coreOnly = true, killsPerHour = 60})
        assert(row.perHour >= full.perHour * (1 - 1e-9), 'ultimate below the core floor for ' .. s.id)
        assert(row.routeKills == ns.RouteData.routes[s.id].coreCount + row.addedKills)
        local set = nodeSet(row)
        for node in pairs(set) do
            assert(node.distance <= 800)
            assert((node.distance <= 300 and node.npc == s.id) or row.addedKills > 0)
        end
        assert(row.excludedCount + row.routeKills == #ns.Routes.Nodes(s.id))
    end
end)

test('Extended Farm ignores respawn times: the same farm whatever the respawn data says', function()
    local function run()
        local rows = {}
        for _, id in ipairs({5425, 113, 3256}) do
            for _, kph in ipairs({60, 1000}) do
                rows[#rows + 1] = ns.Routes.Evaluate(spot(id), P60H, {mode = 'ultimate', killsPerHour = kph})
            end
        end
        return rows
    end
    local base = run()
    -- Fresh addon, every stored respawn set to a full day before any route is built.
    fresh()
    for _, flat in pairs(ns.RouteData.spawns) do
        for i = 3, #flat, 4 do flat[i] = 86400 end
    end
    local slow = run()
    for i, row in ipairs(base) do
        local other = slow[i]
        assert(close(row.perHour, other.perHour) and row.routeKills == other.routeKills and close(row.cycleSeconds, other.cycleSeconds),
            'respawn data changed the farm of ' .. row.spot.id)
        assert(row.cycleSeconds < 86400 and not row.assumptions:find('waiting covers', 1, true))
        assert(row.assumptions:find('Respawn times are not modeled', 1, true))
    end
    -- A faster kill rate still shortens the loop (nothing waits for respawns any more).
    assert(base[2].cycleSeconds < base[1].cycleSeconds)
end)

test('neighbours above the level limit are excluded and low skill means loot only', function()
    local row = ns.Routes.Evaluate(spot(3099), {level = 7, skill = 30, faction = 'Horde'}, {mode = 'ultimate', killsPerHour = 1000})
    for _, m in ipairs(row.members) do assert(m.id ~= 3245, 'level 16 Plainstrider used by a level 7') end
    local barrens = ns.Routes.Evaluate(spot(3256), {level = 18, skill = 80, faction = 'Horde'}, {mode = 'ultimate', killsPerHour = 1000})
    assert(barrens.eligible)
    for _, m in ipairs(barrens.members) do
        if m.id == 3426 or m.id == 3245 then assert(not m.skinBlocked) end
        if m.id == 3240 then assert(m.skinBlocked and m.requiredSkill == 90) end
    end
    local full = ns.Routes.Evaluate(spot(3256), {level = 18, skill = 80, faction = 'Horde'}, {coreOnly = true, killsPerHour = 60})
    for _, m in ipairs(full.members) do assert(m.id ~= 3240 or m.skinBlocked) end
end)

test('unavailable routes are listed only on request and still valued', function()
    local profile = {level = 10, skill = 50, faction = 'Horde'}
    local rows = ns.Routes.Rank(profile, {mode = 'ultimate', killsPerHour = 60})
    for _, r in ipairs(rows) do assert(r.eligible) end
    local all = ns.Routes.Rank(profile, {mode = 'ultimate', killsPerHour = 60, showLocked = true})
    assert(#all > #rows and #all <= ns.Routes.MAX_ROUTES + ns.Routes.MAX_LOCKED and #rows <= ns.Routes.MAX_ROUTES)
    -- Reachable locked farms are mixed in by gold/h so they are visible, each with its reason.
    local locked = 0
    for i, r in ipairs(all) do
        if not r.eligible then
            locked = locked + 1
            assert(r.reason and r.reason ~= '' and r.perHour > 0 and r.spot.max <= profile.level + 12)
        end
        if i > 1 then assert(all[i - 1].perHour >= r.perHour, 'sorted by gold/h') end
    end
    assert(locked > 0)
end)

test('missing prices and vendor-only mode are handled without zeros', function()
    local real = ns.Prices.Quote
    ns.Prices.Quote = function(id, ...)
        if id == 2318 then return nil end
        return real(id, ...)
    end
    local row = ns.Routes.Evaluate(spot(547), P60H, {coreOnly = true, killsPerHour = 60})
    ns.Prices.Quote = real
    assert(row.missing > 0)
    for _, d in ipairs(row.details) do
        if d.item.id == 2318 then assert(d.price == nil and d.expected == nil and d.expectedQuantity > 0) end
    end
    local vendor = ns.Routes.Evaluate(spot(547), P60H, {mode = 'ultimate', killsPerHour = 60, vendorOnly = true})
    assert(vendor.auction == 0 and close(vendor.vendor, vendor.routeValue))
    for _, d in ipairs(vendor.details) do assert(d.route == 'vendor') end
end)

test('results are deterministic', function()
    local a = ns.Routes.Rank(P60H, {mode = 'ultimate', killsPerHour = 90, showLocked = true})
    local b = ns.Routes.Rank(P60H, {mode = 'ultimate', killsPerHour = 90, showLocked = true})
    for i = 1, #a do
        assert(a[i].spot.id == b[i].spot.id and a[i].perHour == b[i].perHour and a[i].routeKills == b[i].routeKills)
        for j = 1, #a[i].order do assert(a[i].order[j].index == b[i].order[j].index) end
    end
end)

test('ranking every route stays fast enough for UI refreshes', function()
    local started = os.clock()
    for _ = 1, 3 do
        ns.Routes.ClearCache()
        ns.Routes.Rank(P60H, {mode = 'ultimate', killsPerHour = 20, showLocked = true})
        ns.Routes.Rank(P60H, {mode = 'ultimate', killsPerHour = 60, showLocked = true})
        ns.Routes.Rank(P60H, {mode = 'ultimate', killsPerHour = 1000, showLocked = true})
    end
    local each = (os.clock() - started) / 9
    print(string.format('    average Rank() over all spots: %.1f ms', each * 1000))
    assert(each < 0.25, 'Rank() too slow: ' .. each)
end)

test('UI renders full and ultimate modes without errors', function()
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    assert(loadchunk(read('SessionHUD.lua'), '@SessionHUD.lua'))('NgcFarm', ns)
    assert(loadchunk(read('MobMarkers.lua'), '@MobMarkers.lua'))('NgcFarm', ns)
    ns.UI:CreateMinimap()
    NgcFarmMinimapButton.scripts.OnClick()
    local panel = ns.UI.panel
    assert(panel:IsShown())
    NgcFarmDB.mode = 'full' -- saved value from before the merge
    ns.UI:Refresh()
    assert(NgcFarmDB.mode == 'ultimate' and panel.listTitle:GetText() == 'FARM AREAS')
    assert(panel.modeButtons.single:GetText():find('Single Mob', 1, true) and panel.modeButtons.ultimate:GetText():find('Extended Farm', 1, true))
    assert(panel.status:GetText():find('| Extended Farm • Skinning |', 1, true), panel.status:GetText())
    assert(panel.modeButtons.full == nil)
    for _, mode in ipairs({'single', 'ultimate', 'single', 'ultimate'}) do
        panel.modeButtons[mode].scripts.OnClick()
        assert(NgcFarmDB.mode == mode)
        assert(panel.rows[1]:IsShown() and panel.stats:IsShown(), mode .. ' produced no rows')
        if mode ~= 'single' then
            assert(panel.listTitle:GetText() == 'FARM AREAS')
            assert(panel.rows[1].avg:GetText():find('/h', 1, true) and panel.rows[1].value:GetText():find('/kill', 1, true))
            assert(panel.members:IsShown() and panel.members.rows[1]:IsShown())
            assert(panel.cards[3].value:GetText():find('spawns', 1, true) and not panel.rows[1].value:GetText():find(' yd', 1, true))
            panel.notesButton.scripts.OnClick()
            assert(panel.notes:GetText():find('Extended Farm starts', 1, true))
            local chosen
            for _, b in ipairs(panel.rows) do if b.row and b.row.spot.id == panel.selected then chosen = b.row end end
            assert(chosen and #NgcFarmDB.routeNPCs == #chosen.members, 'route NPCs not published to markers')
            panel.notesButton.scripts.OnClick()
            panel.rows[2].scripts.OnClick(panel.rows[2])
            assert(panel.selected == panel.rows[2].row.spot.id)
        end
    end
    panel.manual = true; panel.skill:SetText('0'); ns.UI:Refresh()
    assert(panel.detail:GetText():find('No available farm areas', 1, true))
    panel.locked:SetChecked(true); ns.UI:Refresh()
    assert(panel.warnings:IsShown() and panel.warnings:GetText():find('Unavailable', 1, true))
    panel.sessionButton.scripts.OnClick()
    assert(NgcFarmSessionHUD and NgcFarmSessionHUD:IsShown())
end)

local function mockWorldMap()
    -- Linear world->map transform for a 20 000-yard square around the route.
    WorldMapFrame = CreateFrame(); WorldMapFrame.mapID = 1429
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

test('world map draws the farm area around spawns (no paths) and the example NPC area', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    mockWorldMap()
    local O = ns.MapOverlay
    mapCenter = ns.RouteData.routes[5425]
    O:Install()
    local route = ns.Routes.Evaluate(spot(5425), P60H, {mode = 'ultimate', killsPerHour = 1000})
    O:SetRow(route)
    assert(O.drawn.pins == 0, 'disabled by default')
    O:SetEnabled(true)
    assert(O.drawn.pins == #route.order and O.drawn.lines == 0, O.drawn.pins .. '/' .. O.drawn.lines)
    assert(O.pins[1].width >= 4 and O.pins[1].width == O.pins[1].height, 'round spawn area sized from yards')
    assert(O:SetRadius(100) and NgcFarmDB.areaYards == 100 and O.Radius() == 100)
    O:SetRadius(500); assert(NgcFarmDB.areaYards == 100, 'clamped')
    O:SetRadius(1); assert(NgcFarmDB.areaYards == 5)
    assert(not O:SetRadius('abc') and NgcFarmDB.areaYards == 5)
    NgcFarmDB.areaYards = nil; O:Refresh()
    -- Outline style: one closed outline per group of spawns, no circles.
    O:SetRow(route); O:SetStyle('outline')
    assert(NgcFarmDB.areaStyle == 'outline' and O.drawn.pins == 0 and O.drawn.lines >= 12, 'outline drawn: ' .. O.drawn.lines)
    local polys = O.Outlines(route, (O.Points(route)), O.Radius())
    local edges, members = 0, 0
    for _, poly in ipairs(polys) do edges = edges + #poly; members = members + poly.count end
    assert(#polys == 1 and members == #route.order and O.drawn.lines == edges, 'one connected outline, one edge per side')
    for _, p in ipairs((O.Points(route))) do      -- every spawn lies inside some outline
        local inside = false
        for _, poly in ipairs(polys) do
            local ok = true
            for i = 1, #poly do
                local a, b = poly[i], poly[i % #poly + 1]
                if (b[1] - a[1]) * (p.y - a[2]) - (b[2] - a[2]) * (p.x - a[1]) < -1e-6 then ok = false; break end
            end
            if ok then inside = true; break end
        end
        assert(inside, 'spawn outside its outline')
    end
    O:SetStyle('circles'); assert(O.drawn.lines == 0 and O.drawn.pins == #route.order)
    NgcFarmDB.areaStyle = nil; assert(O.Style() == 'outline', 'outline is the default')
    NgcFarmDB.areaStyle = 'circles'
    for i = 1, #route.order do
        local p = O.pins[i]
        assert(p.point[4] >= 0 and p.point[4] <= 1000 and p.point[5] <= 0 and p.point[5] >= -700)
    end
    local single = ns.Recommendations.Evaluate(spot(5425), P60H, {})
    O:SetRow(single)
    local anchors = 0
    for _, n in ipairs(ns.Routes.Nodes(5425)) do if n.npc == 5425 then anchors = anchors + 1 end end
    assert(O.drawn.pins == anchors and O.drawn.lines == 0)
    mapCenter = {map = 0, x = 0, y = 0}           -- other continent: nothing drawn
    O:Refresh(); assert(O.drawn.pins == 0)
    mapCenter = ns.RouteData.routes[5425]
    WorldMapFrame:OnMapChanged(); assert(O.drawn.pins == anchors, 'redraws on map change')
    WorldMapFrame:Hide(); O:Refresh(); assert(O.drawn.pins == 0)
    WorldMapFrame:Show(); O:SetEnabled(false); assert(O.drawn.pins == 0 and NgcFarmDB.mapOverlay == false)
end)

test('map drawing survives swapped axes, a missing API and a reload', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    mockWorldMap()
    local O = ns.MapOverlay
    mapCenter = ns.RouteData.routes[7458]
    local route = ns.Routes.Evaluate(spot(7458), P60H, {mode = 'ultimate', killsPerHour = 60})
    local expected = #route.order
    O:SetEnabled(true); O:SetRow(route)
    assert(O.drawn.pins == expected and O.converter.method == 'api' and not O.converter.swap)
    local reference = {O.pins[1].point[4], O.pins[1].point[5]}
    -- A client whose API expects the axes the other way round.
    local api = C_Map.GetMapPosFromWorldPos
    C_Map.GetMapPosFromWorldPos = function(i, v, m) return api(i, CreateVector2D(v.y, v.x), m) end
    O:Refresh()
    assert(O.drawn.pins == expected and O.converter.swap, 'swapped axes not detected')
    assert(O.pins[1].point[4] == reference[1] and O.pins[1].point[5] == reference[2])
    -- No GetMapPosFromWorldPos: use the map corners from GetWorldPosFromMapPos.
    C_Map.GetMapPosFromWorldPos = nil
    C_Map.GetWorldPosFromMapPos = function(mapID, v)
        return mapCenter.map, CreateVector2D(mapCenter.x + 10000 - 20000 * v.y, mapCenter.y + 10000 - 20000 * v.x)
    end
    O:Refresh()
    assert(O.drawn.pins == expected and O.converter.method == 'corners', 'corner fallback failed')
    assert(math.abs(O.pins[1].point[4] - reference[1]) < 1e-6 and math.abs(O.pins[1].point[5] - reference[2]) < 1e-6)
    -- After /reload: no row in memory, rebuilt from the saved spot.
    assert(NgcFarmDB.mapSpot == 7458)
    NgcFarmDB.mode = 'ultimate'; NgcFarmDB.killsPerHour = 60
    O.row = nil
    function UnitLevel() return 60 end
    O:Refresh()
    assert(O.row and O.row.spot.id == 7458 and O.drawn.pins > 1, 'nothing drawn after reload')
    local lines = {}
    O:Diagnose(function(text) lines[#lines + 1] = text end)
    assert(#lines >= 8 and lines[1]:find('enabled: yes', 1, true) and lines[2]:find('Ice Thistle Yeti', 1, true))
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
    mapCenter = ns.RouteData.routes[767]
    local O = ns.MapOverlay
    O:Install()
    assert(callbacks.OpenMap_ViewChanged and callbacks.OpenMap_StitchedChanged)
    assert(#toggles == 1 and toggles[1].owner == 'NgcFarm' and toggles[1].spec.id == 'farmArea')
    local route = ns.Routes.Evaluate(spot(767), P60H, {mode = 'ultimate', killsPerHour = 60})
    O:SetRow(route)
    assert(O.drawn.pins == 0)
    toggles[1].spec.set(true)
    assert(toggles[1].spec.get() == true and NgcFarmDB.mapOverlay == true)
    assert(O.drawn.pins == #route.order and O.drawn.lines == 0 and O.converter.method == 'openmap')
    assert(O.frame.level == 610, 'drawing must sit above OpenMap art')
    assert(calls[1][1] == mapCenter.map and calls[1][2] == mapCenter.x + route.order[1].x, 'world x/y passed as in spawn data')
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

test('minimap draws nearby route points around the player, with rotation', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    local O = ns.MapOverlay
    NgcFarmDB.areaStyle = 'circles'
    Minimap:SetSize(140, 140); Minimap:Show()
    function Minimap:GetZoom() return 0 end
    local cvars = {minimapZoom = '0', rotateMinimap = '0'}
    function GetCVar(k) return cvars[k] end
    facing = 0
    function GetPlayerFacing() return facing end
    local data = ns.RouteData.routes[113]
    local px, py = data.x, data.y
    function UnitPosition() return px, py, 0, data.map end
    NgcFarmDB.minimapRoute = false
    local route = ns.Routes.Evaluate(spot(113), P60H, {mode = 'ultimate', killsPerHour = 60})
    O:SetRow(route)
    assert(O.mini.drawn.pins == 0, 'off by default')
    O:SetMinimapEnabled(true)
    local small = O.mini.pins[1] and O.mini.pins[1].width
    O:SetRadius(60)
    assert(small and O.mini.pins[1].width > small and O.mini.rings[1].width == O.mini.pins[1].width, 'bigger radius, bigger circles with a border')
    NgcFarmDB.areaYards = nil; O:UpdateMinimap(true)
    O:SetStyle('outline')
    assert(O.mini.drawn.pins == 0 and O.mini.drawn.lines > 0 and not O.mini.pins[1]:IsShown(), 'minimap outline')
    O:SetStyle('circles'); assert(O.mini.drawn.lines == 0 and O.mini.drawn.pins > 0)
    local radius = (466 + 2 / 3) / 2
    local expected = 0
    for _, n in ipairs(route.order) do if (n.x * n.x + n.y * n.y) <= .9 * radius * radius then expected = expected + 1 end end
    assert(expected > 0 and O.mini.drawn.pins == expected, O.mini.drawn.pins .. ' vs ' .. expected)
    -- One synthetic point due north of the player: straight up, or to the right when facing west.
    O.row = {spot = spot(113), mode = 'ultimate', order = {{x = 100, y = 0, npc = 113}}}
    O:UpdateMinimap(true)
    local pin = O.mini.pins[1]
    assert(O.mini.drawn.pins == 1 and math.abs(pin.point[4]) < 1e-9 and math.abs(pin.point[5] - 100 / radius * 70) < 1e-9)
    cvars.rotateMinimap = '1'; facing = math.pi / 2
    O:UpdateMinimap(true)
    assert(math.abs(pin.point[4] - 100 / radius * 70) < 1e-9 and math.abs(pin.point[5]) < 1e-9, 'rotation')
    -- Moving away hides it; unchanged position skips work; other continent or secret position hides all.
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

test('no-Skinning mode values loot only and drops the Skinning requirement', function()
    local noSkillProfile = {level = 60, faction = 'Horde'}           -- skill nil: profession not learned
    local single = ns.Recommendations.Evaluate(spot(2505), noSkillProfile, {noSkinning = true})
    assert(single.eligible and single.noSkinning and single.skin == 0 and single.total == single.loot)
    for _, d in ipairs(single.details) do assert(d.section == 'loot') end
    local normal = ns.Recommendations.Evaluate(spot(2505), noSkillProfile, {})
    assert(not normal.eligible and normal.reason == 'Skinning skill unavailable')
    local withSkin = ns.Recommendations.Evaluate(spot(2505), P60H, {})
    assert(withSkin.loot == single.loot and withSkin.total > single.total)
    local route = ns.Routes.Evaluate(spot(2505), noSkillProfile, {mode = 'ultimate', killsPerHour = 60, noSkinning = true})
    assert(route.eligible and route.noSkinning and route.skin == 0 and route.routeValue == route.loot and route.perHour > 0)
    for _, d in ipairs(route.details) do assert(d.section == 'loot') end
    local rows = ns.Routes.Rank({level = 60, faction = 'Alliance'}, {mode = 'ultimate', killsPerHour = 60, noSkinning = true})
    assert(#rows > 0, 'no Skinning skill still gives routes')
end)

test('history tab lists sessions with totals and deletes a record', function()
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmDB.history, NgcFarmDB.historyNextID = {}, 1
    local H = ns.History
    H.Add({started = 1, seconds = 3600, total = 100000, xp = 5000, zone = 'Durotar', spot = 'Dire Mottled Boar', mode = 'ultimate'})
    H.Add({started = 2, seconds = 1800, total = 20000, xp = 0, zone = 'Tanaris', unknown = 2})
    ns.UI:Toggle()
    local panel = ns.UI.panel
    assert(panel.tab == 'farming' and not panel.history:IsShown())
    panel.tabs.history.scripts.OnClick()
    local h = panel.history
    assert(panel.tab == 'history' and h:IsShown() and panel.tabs.history:GetText():find('History', 1, true))
    assert(h.rows[1]:IsShown() and h.rows[2]:IsShown() and h.empty:IsShown() == false)
    assert(h.rows[1].date:GetText() == 'D2' and h.rows[1].value:GetText():find('*', 1, true), 'newest first')
    assert(h.rows[2].place:GetText() == 'Dire Mottled Boar (area)  •  Durotar' and h.rows[2].xp:GetText() == '5,000 XP')
    assert(h.rows[2].rate:GetText() == '10|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 0|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 0|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t/h' and h.rows[2].time:GetText() == '1:00')
    local summary = h.summary:GetText()
    assert(summary:find('Sessions: 2', 1, true) and summary:find('Time: 1:30 h', 1, true) and summary:find('Value: 12|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 0|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 0|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t', 1, true), summary)
    assert(summary:find('Average: 8|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 0|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 0|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t/h', 1, true) and summary:find('Best: 10|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 0|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 0|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t/h', 1, true))
    -- Chart and farm comparison views.
    H.Add({started = 3, seconds = 1800, total = 80000, zone = 'Durotar', spot = 'Dire Mottled Boar', mode = 'ultimate', kills = 90})
    h.views.chart.scripts.OnClick()
    assert(h.chart:IsShown() and not h.scroll:IsShown() and not h.merge:IsShown() and h.views.chart:GetText():find('d9a06b', 1, true))
    assert(h.chart.bars[1]:IsShown() and h.chart.bars[3]:IsShown() and not h.chart.bars[4], 'one bar per session')
    assert(h.chart.bars[3].height > h.chart.bars[1].height, '16g/h is taller than 10g/h')
    assert(h.chart.avgLabel:GetText():find('average', 1, true))
    h.chart.bars[3].scripts.OnEnter(h.chart.bars[3])
    local farms = H.ByFarm()
    assert(farms[1].name == 'Dire Mottled Boar' and farms[1].count == 2 and math.floor(farms[1].perHour) == math.floor(180000 / 1.5))
    assert(farms[2].name == 'Tanaris' and farms[1].killsPerHour == 60)
    h.views.farms.scripts.OnClick()
    assert(h.farms:IsShown() and not h.chart:IsShown() and h.farms.rows[1].name:GetText():find('Dire Mottled Boar', 1, true))
    assert(h.farms.rows[1].count:GetText() == '2' and h.farms.rows[2].name:GetText() == 'Tanaris' and h.farms.rows[1].kph:GetText() == '60')
    h.views.list.scripts.OnClick()
    assert(h.scroll:IsShown() and not h.farms:IsShown())
    H.Remove(H.List()[1].id)
    -- Merge: tick two rows, the button enables, one merged record remains.
    assert(not h.merge.enabledState and h.merge:GetText() == 'Merge selected (0)')
    h.rows[1].pick:SetChecked(true); h.rows[1].pick.scripts.OnClick(h.rows[1].pick)
    assert(h.merge:GetText() == 'Merge selected (1)' and h.merge.enabledState == false)
    h.rows[2].pick:SetChecked(true); h.rows[2].pick.scripts.OnClick(h.rows[2].pick)
    assert(h.merge:GetText() == 'Merge selected (2)' and h.merge.enabledState == true)
    h.merge.scripts.OnClick()
    assert(#H.List() == 1 and h.rows[1]:IsShown() and not h.rows[2]:IsShown())
    assert(h.rows[1].place:GetText():find('(2 merged)', 1, true) and h.rows[1].time:GetText() == '1:30')
    assert(h.summary:GetText():find('Sessions: 1', 1, true) and h.merge:GetText() == 'Merge selected (0)')
    assert(not h.rows[1].pick:GetChecked())
    H.Add({started = 3, seconds = 60, total = 1})
    ns.UI:RefreshHistory()
    h.rows[1].delete.scripts.OnClick(h.rows[1].delete)
    assert(#H.List() == 1 and not h.rows[2]:IsShown() and h.summary:GetText():find('Sessions: 1', 1, true))
    h.rows[1].delete.scripts.OnClick(h.rows[1].delete)
    assert(#H.List() == 0 and h.empty:IsShown() and h.summary:GetText() == 'No saved sessions yet.')
    -- A session stopped while the tab is open appears without reopening it.
    ns.Session.Start(true); SlashCmdList.NGCFARM('add 8170 1'); clock = clock + 600
    SlashCmdList.NGCFARM('stop')
    assert(h.rows[1]:IsShown() and h.summary:GetText():find('Sessions: 1', 1, true))
    panel.tabs.farming.scripts.OnClick()
    assert(panel.tab == 'farming' and not h:IsShown() and panel.rows[1]:IsShown())
    -- Skinning switch above the list (grey = off): every farm valued as loot only, no Skinning table.
    panel.modeButtons.single.scripts.OnClick()
    local skinButton = panel.matButtons.skin
    assert(skinButton:IsShown() and skinButton.on and not panel.matButtons.cloth.on, 'auto: Skinning learned, no Tailoring')
    skinButton.scripts.OnClick(skinButton, 'LeftButton')
    assert(NgcFarmDB.useSkinning == false and not skinButton.on and panel.status:GetText():find('All farms, loot only', 1, true))
    assert(not panel.groups.skin:IsShown() and panel.groups.loot:IsShown())
    assert(panel.detail:GetText():find('Loot only (no Skinning)', 1, true) and panel.rows[1].subtitle:GetText():find('Loot only', 1, true))
    panel.manual = true; panel.skill:SetText(''); ns.UI:Refresh()
    assert(panel.rows[1]:IsShown() and not panel.status:GetText():find('Skinning skill unavailable', 1, true))
    skinButton.scripts.OnClick(skinButton, 'RightButton')              -- back to automatic
    assert(NgcFarmDB.useSkinning == nil and skinButton.on and panel.status:GetText():find('Skinning skill unavailable', 1, true))
    panel.skill:SetText('300'); NgcFarmDB.useSkinning = false; panel.modeButtons.ultimate.scripts.OnClick()
    assert(panel.detail:GetText():find('Loot only (no Skinning)', 1, true) and not panel.groups.skin:IsShown())
    NgcFarmDB.useSkinning = nil; ns.UI:Refresh()
end)

test('Auctionator price source: prices, ages, availability and status', function()
    local P = ns.Prices
    assert(P.Source() == 'blackthornes')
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
    local value, meta = P.Market(8170)
    assert(value == 2500 and meta.source == 'Auctionator' and meta.days == 0 and not meta.stale)
    assert(select(2, P.Market(2318)).stale and P.Market(4304) == nil)
    local q = P.Quote(8170, 2, 1, .05)
    assert(q.auctionNet == math.floor(5000 * .95) and q.route == 'auction')
    local d = P.DataStatus()
    assert(d.source == 'auctionator' and d.days == 0 and d.priced == 2 and d.tracked > 10)
    ages[8170] = 5; P.InvalidateStatus()
    assert(P.DataStatus().days == 3)
    NgcFarmDB.priceSource = 'blackthornes'; P.InvalidateStatus()
    assert(P.Market(8170) == bts and P.Source() == 'blackthornes')
    Auctionator = nil
end)

test('options tab holds every setting and switches the price source', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmDB.priceSource = nil; NgcFarmDB.fee = .05
    ns.UI:Toggle()
    local panel = ns.UI.panel
    panel.tabs.options.scripts.OnClick()
    assert(panel.tab == 'options' and panel.options:IsShown() and not panel.history:IsShown())
    for _, key in ipairs({'vendor', 'locked', 'map', 'minimap', 'fee'}) do assert(panel[key], key .. ' missing') end
    assert(panel.noSkin == nil, 'No Skinning option removed (detected / switch above the list)')
    assert(panel.sourceButtons.blackthornes:GetText():find('» Blackthornes TS', 1, true))
    assert(panel.sourceNote:GetText():find('Auctionator: |cffff8a7anot loaded', 1, true))
    assert(panel.fee:GetText() == '5' and panel.areaYards:GetText() == '25')
    panel.areaYards:SetText('40'); panel.areaYards.scripts.OnEnterPressed(panel.areaYards)
    assert(NgcFarmDB.areaYards == 40 and panel.areaYards:GetText() == '40')
    panel.areaYards:SetText('0'); panel.areaYards.scripts.OnEnterPressed(panel.areaYards)
    assert(NgcFarmDB.areaYards == 5 and panel.areaYards:GetText() == '5')
    NgcFarmDB.areaYards = nil
    panel.styleButtons.outline.scripts.OnClick()
    assert(NgcFarmDB.areaStyle == 'outline' and panel.styleButtons.outline:GetText():find('» Outline', 1, true))
    panel.styleButtons.circles.scripts.OnClick()
    assert(NgcFarmDB.areaStyle == 'circles' and panel.styleButtons.circles:GetText():find('» Circle', 1, true))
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
    assert(panel.status:GetText():find('AH cut 10%', 1, true))
    panel.vendor:SetChecked(false); panel.vendor.scripts.OnClick(panel.vendor)
    assert(NgcFarmDB.vendorOnly == false)
    NgcFarmDB.priceSource = 'blackthornes'; NgcFarmDB.fee = .05; Auctionator = nil
    ns.Prices.InvalidateStatus()
end)

test('Extended Farm list has Farm areas and Custom tabs with recorded farms', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('MobMarkers.lua'), '@MobMarkers.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmDB.mode, NgcFarmDB.listTab, NgcFarmDB.customFarms, NgcFarmDB.customNextID = 'single', nil, {}, 1
    ns.UI:Toggle()
    local panel = ns.UI.panel
    assert(not panel.listTabs.routes:IsShown() and panel.listTitle:IsShown(), 'no list tabs in Single Mob')
    panel.modeButtons.ultimate.scripts.OnClick()
    assert(panel.listTabs.routes:IsShown() and panel.listTabs.custom:GetText():find('Custom (0)', 1, true))
    panel.listTabs.custom.scripts.OnClick()
    assert(NgcFarmDB.listTab == 'custom' and not panel.rows[1]:IsShown())
    assert(not panel.matButtons.skin:IsShown() and not panel.matButtons.cloth:IsShown(), 'custom farms count both: no switches')
    assert(panel.detail:GetText():find('No recorded farms yet', 1, true))
    NgcFarmDB.customFarms[1] = {id = 7, name = 'Tanaris D1', zone = 'Tanaris', started = 1, map = 1, seconds = 1800, xp = 9000,
        kills = {{id = 5425, name = 'Starving Blisterpaw', x = -7176, y = -3364}, {id = 5422, name = 'Scorpid Hunter', x = -7180, y = -3370}},
        path = {{-7170, -3360}, {-7190, -3380}}, items = {[4304] = 12, [8170] = 2},
        npcs = {{id = 5425, name = 'Starving Blisterpaw', count = 1}, {id = 5422, name = 'Scorpid Hunter', count = 1}}}
    ns.UI:Refresh()
    local b = panel.rows[1]
    assert(b:IsShown() and b.row.custom and b.title:GetText():find('Tanaris D1', 1, true) and b.value:GetText():find('4 kills/h', 1, true))
    assert(panel.listTabs.custom:GetText():find('Custom (1)', 1, true) and panel.status:GetText():find('1 custom farms', 1, true))
    assert(panel.routeTitle:GetText():find('custom farm (recorded)', 1, true) and panel.cards[2].value:GetText() == '4')
    assert(panel.cards[3].title:GetText() == 'SAMPLE' and panel.cards[3].value:GetText():find('Poor', 1, true))
    assert(b.title:GetText():find('grade_poor.tga', 1, true) and b.delete:IsShown() and b.delete.farmID == 7, 'grade icon and X on the row')
    assert(panel.groups.loot:IsShown())
    assert(panel.members.rows[1].value:GetText() == '|cff8f8f94my kills:|r 1' and panel.customDelete:IsShown(), panel.members.rows[1].value:GetText())
    -- No wall of text under the cards: drop chances over the loot table, details in tooltips.
    assert(panel.detail:GetText() and not panel.availability:IsShown(), 'no block under the cards')
    local sample = panel.groups.loot.sample
    assert(sample:IsShown() and sample:GetText():find('Drop chances: not recorded', 1, true), 'old farm: drop chances unknown')
    GameTooltip.lines = nil; panel.groups.loot.sampleHover.scripts.OnEnter(panel.groups.loot.sampleHover)
    assert(GameTooltip.text == 'Drop chances' and #GameTooltip.lines == 1 and not GameTooltip.lines[1]:find('2.12', 1, true), GameTooltip.lines[1])
    assert(-panel.members.point[3] - (-panel.stats.point[3]) <= panel.stats.height + 13 + (panel.warnings:IsShown() and 40 or 0), 'MOBS IN THIS ROUTE right under the cards')
    assert(panel.mapPoints:IsShown() and panel.mapPoints:GetText():find('on the map', 1, true) and not panel.detail:GetText():find('spawn point', 1, true))
    GameTooltip.lines = nil; panel.mapPointsHover.scripts.OnEnter(panel.mapPointsHover)
    assert(GameTooltip.text == 'Map points' and GameTooltip.lines[1]:find(ns.Recorder.SPAWN_MERGE .. ' yd', 1, true))
    -- Sample card: the next grade from the grade table.
    local nextGrade = ns.Recorder.NextGrade(ns.Recorder.GRADES[#ns.Recorder.GRADES])
    GameTooltip.lines = nil; panel.cards[3].scripts.OnEnter(panel.cards[3])
    assert(GameTooltip.text == 'Sample: Poor' and GameTooltip.lines[1] == 'Next: ' .. nextGrade.name
        and GameTooltip.lines[2] == 'Kills: 2 / ' .. nextGrade.kills and GameTooltip.lines[3] == 'Time: 30 / ' .. nextGrade.minutes .. ' min',
        table.concat(GameTooltip.lines, ' | '))
    -- 2.20: 30 min but 2 kills is still Poor (time alone); the tooltip lists the thresholds from the table.
    assert(nextGrade.key == 'bronze' and nextGrade.kills == 20 and nextGrade.minutes == 5)
    assert(GameTooltip.lines[#GameTooltip.lines] == 'Grades (kills and minutes): Bronze 20+ kills & 5+ min, Silver 75 & 15, Gold 200 & 30.',
        tostring(GameTooltip.lines[#GameTooltip.lines]))
    GameTooltip.lines = nil; panel.cards[1].scripts.OnEnter(panel.cards[1])
    local estTip = table.concat(GameTooltip.lines, '\n')
    assert(GameTooltip.text == 'Est. / hour' and not estTip:find('removed', 1, true), estTip)
    assert(not panel.cards[1].caption:GetText():find('recorded ', 1, true), 'no second, near-identical amount')
    assert(panel.customContinue:IsShown() and panel.customContinue.farmID == 7)
    assert(NgcFarmDB.mapSpot == 'c7' and #NgcFarmDB.routeNPCs == 2)
    -- A chosen custom farm marks only its recorded mobs: not other farm mobs nearby.
    assert(ns.MobMarkers:IsMarked(5425) and ns.MobMarkers:IsMarked(5422) and not ns.MobMarkers:IsMarked(113))
    -- Rename in the Custom tab (Enter or Rename); an empty name changes nothing.
    assert(panel.customName:IsShown() and panel.customName.edit:GetText() == 'Tanaris D1')
    panel.customName.edit:SetText('  Scorpids  '); panel.customName.save.scripts.OnClick()
    assert(NgcFarmDB.customFarms[1].name == 'Scorpids' and panel.rows[1].title:GetText():find('Scorpids', 1, true))
    panel.customName.edit:SetText(''); panel.customName.edit.scripts.OnEnterPressed(panel.customName.edit)
    assert(NgcFarmDB.customFarms[1].name == 'Scorpids')
    -- X on a mob of the farm takes it out and the estimate is recalculated.
    local before = panel.cards[2].value:GetText()
    local wolfRow
    for _, r in ipairs(panel.members.rows) do if r:IsShown() and r.remove.key == 5422 then wolfRow = r end end
    assert(wolfRow and wolfRow.remove:IsShown(), 'remove button on custom members')
    wolfRow.remove.scripts.OnClick(wolfRow.remove)
    assert(#NgcFarmDB.customFarms[1].kills == 1 and #NgcFarmDB.routeNPCs == 1 and not ns.MobMarkers:IsMarked(5422))
    assert(panel.cards[2].value:GetText() ~= before and panel.detail:GetText():find('Removed: Scorpid Hunter', 1, true), panel.cards[2].value:GetText())
    b.delete.scripts.OnClick(b.delete)
    assert(#NgcFarmDB.customFarms == 0 and not panel.rows[1]:IsShown(), 'X removes the farm')
    panel.listTabs.routes.scripts.OnClick()
    assert(NgcFarmDB.listTab == 'routes' and panel.rows[1]:IsShown() and not panel.rows[1].row.custom and not panel.rows[1].delete:IsShown())
    assert(panel.matButtons.skin:IsShown() and panel.matButtons.cloth:IsShown())
    panel.tabs.options.scripts.OnClick()
    panel.recording:SetChecked(true); panel.recording.scripts.OnClick(panel.recording)
    assert(NgcFarmDB.recording == true)
    panel.recording:SetChecked(false); panel.recording.scripts.OnClick(panel.recording)
    panel.tabs.farming.scripts.OnClick()
end)

test('custom farm details: red X takes an item off the list, Removed items restores it, saved at once', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('MobMarkers.lua'), '@MobMarkers.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmDB.mode, NgcFarmDB.listTab, NgcFarmDB.customNextID = 'ultimate', 'custom', 10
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
    assert(panel.selected == 'c7')
    local group = panel.groups.loot
    local function cell(id) for _, c in ipairs(group.rows) do if c:IsShown() and c.data and c.data.item.id == id then return c end end end
    local hide, leather = cell(4304), cell(8170)
    assert(hide and leather and hide.remove:IsShown() and hide.remove.farmID == 7 and hide.remove.itemID == 4304, 'red X per item')
    assert(group.title:GetText():find('2 items listed', 1, true) and not panel.removed:IsShown(), group.title:GetText())
    local farm = NgcFarmDB.customFarms[1]
    local before = {est = panel.cards[1].value:GetText(), kills = farm.killCount, obs = farm.drop.loot.obs[5422], hits = farm.drop.loot.hits[5422][8170][1]}
    -- The X has its own tooltip (the item tooltip stops following that row).
    hide.scripts.OnEnter(hide)
    assert(ns.UI.tooltipCell == hide)
    hide.remove.scripts.OnEnter(hide.remove)
    assert(ns.UI.tooltipCell == nil)
    panel.scroll.height = 100; panel.scroll:SetVerticalScroll(80)
    hide.remove.scripts.OnClick(hide.remove)
    assert(farm.excluded and farm.excluded[4304] and farm.items[4304] == 12, 'saved by item id in the farm, pieces kept')
    assert(farm.killCount == before.kills and farm.drop.loot.obs[5422] == before.obs and farm.drop.loot.hits[5422][8170][1] == before.hits, 'statistics kept')
    assert(not cell(4304) and cell(8170) and group.title:GetText():find('1 item listed  •  1 removed', 1, true), group.title:GetText())
    assert(panel.removed:IsShown() and panel.removed.rows[1]:IsShown() and panel.removed.rows[1].restore.itemID == 4304)
    assert(panel.removed.rows[1].count:GetText() == '×12 received', panel.removed.rows[1].count:GetText())
    GameTooltip.lines = nil; panel.cards[1].scripts.OnEnter(panel.cards[1])
    assert(panel.cards[1].value:GetText() ~= before.est and table.concat(GameTooltip.lines, '\n'):find('1 removed item left out', 1, true), 'estimate of the listed items')
    assert(panel.scroll:GetVerticalScroll() == 80, 'scroll position kept: ' .. panel.scroll:GetVerticalScroll())
    assert(NgcFarmDB.customFarms[2].excluded == nil, 'the other farm keeps the item')
    -- Every item off the list: an empty list that says so.
    leather = cell(8170); leather.remove.scripts.OnClick(leather.remove)
    assert(not cell(8170) and group.empty:IsShown() and group.empty:GetText():find('every item was removed', 1, true))
    assert(panel.removed.rows[2]:IsShown())
    -- Restore both.
    for i = 2, 1, -1 do local r = panel.removed.rows[i]; r.restore.scripts.OnClick(r.restore) end
    assert(farm.excluded == nil and cell(4304) and cell(8170) and not panel.removed:IsShown() and not group.empty:IsShown())
    assert(panel.cards[1].value:GetText() == before.est, 'estimate back')
    -- Built-in farm areas: no X.
    panel.listTabs.routes.scripts.OnClick()
    for _, c in ipairs(group.rows) do if c:IsShown() then assert(not c.remove:IsShown(), 'no X on built-in farms') end end
    assert(group.title:GetText() == 'Loot')
    -- Options: the notice switch (on by default), off hides the notice at once.
    assert(loadchunk(read('SampleToast.lua'), '@SampleToast.lua'))('NgcFarm', ns)
    panel.tabs.options.scripts.OnClick()
    ns.SampleToast:Show(ns.Recorder.GRADES[3], 20, 300)
    assert(ns.SampleToast:IsShown())
    panel.sampleToast:SetChecked(false); panel.sampleToast.scripts.OnClick(panel.sampleToast)
    assert(NgcFarmDB.sampleToast == false and not ns.SampleToast:IsShown())
    assert(not ns.SampleToast:Show(ns.Recorder.GRADES[2], 75, 900) and not ns.SampleToast:IsShown())
    panel.sampleToast:SetChecked(true); panel.sampleToast.scripts.OnClick(panel.sampleToast)
    assert(NgcFarmDB.sampleToast == true and not ns.SampleToast:IsShown())
    GameTooltip.lines = nil; panel.sampleToast.scripts.OnEnter(panel.sampleToast)
    assert(GameTooltip.lines[2] == 'Grades (kills and minutes): ' .. ns.Recorder.GradeThresholds() .. '.', tostring(GameTooltip.lines[2]))
    panel.tabs.farming.scripts.OnClick()
    NgcFarmDB.customFarms, NgcFarmDB.listTab = {}, nil
end)

test('recording deselects the chosen farm and brings it back after Stop', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('MobMarkers.lua'), '@MobMarkers.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmDB.mode, NgcFarmDB.listTab, NgcFarmDB.recording = 'ultimate', 'routes', true
    ns.UI:Toggle()
    local panel = ns.UI.panel
    local b = panel.rows[2]
    b.scripts.OnClick(b)
    local chosen = b.row.spot.id
    assert(panel.selected == chosen and b.selected:IsShown())
    assert(ns.Recorder:Start(), 'recording starts')
    assert(panel.selected == nil and not b.selected:IsShown(), 'no farm selected while recording')
    assert(panel.detail:GetText():find('Recording a custom farm', 1, true), panel.detail:GetText())
    panel.rows[3].scripts.OnClick(panel.rows[3])
    assert(panel.selected == nil, 'a farm cannot be chosen while recording')
    ns.Recorder:Stop()
    assert(not ns.Recorder.IsRecording() and panel.selected == chosen and panel.rows[2].selected:IsShown(), 'nothing saved: choice restored')
    -- A recording with a kill is saved and becomes the chosen farm (Custom tab, on the map).
    NgcFarmDB.customFarms, NgcFarmDB.customNextID = {}, 5
    assert(ns.Recorder:Start())
    local rec = ns.Recorder.Current()
    rec.map, rec.zone, rec.seconds = 1, 'Tanaris', 600
    rec.kills[1] = {id = 5422, name = 'Scorpid Hunter', x = -7180, y = -3370, t = 1}
    local farm = ns.Recorder:Stop()
    assert(farm and farm.name == 'Scorpid Hunter' and farm.id == 5, tostring(farm and farm.name))
    assert(NgcFarmDB.listTab == 'custom' and NgcFarmDB.mode == 'ultimate' and panel.selected == 'c5', tostring(panel.selected))
    assert(panel.rows[1].row.custom == farm and panel.rows[1].selected:IsShown() and NgcFarmDB.mapSpot == 'c5')
    NgcFarmDB.customFarms, NgcFarmDB.listTab = {}, 'routes'
    NgcFarmDB.recording = nil
    if ns.Session.IsRunning() or ns.Session.IsPaused() then SlashCmdList.NGCFARM('stop') end
end)

test('right-click on a farm previews its area on the world map without choosing it', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('MobMarkers.lua'), '@MobMarkers.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    mockWorldMap(); mapCenter = ns.RouteData.routes[113]
    function WorldMapFrame:SetMapID(id) self.mapID = id end
    NgcFarmDB.mode, NgcFarmDB.mapOverlay = 'single', false
    ns.UI:Toggle()
    local panel = ns.UI.panel
    assert(panel.listHint:GetText():find('right-click: map', 1, true))
    local chosen = panel.selected
    local b = panel.rows[2]
    assert(b:IsShown() and b.row.spot.id ~= chosen)
    local zone = b.row.spot.zone
    C_Map.GetMapChildrenInfo = function(c)
        if c == 1415 then return {{mapID = 1429, name = 'Elwynn Forest', mapType = 3}, {mapID = 1411, name = zone, mapType = 3}} end
        return {}
    end
    WorldMapFrame:Hide(); WorldMapFrame.mapID = 1429
    b.scripts.OnClick(b, 'RightButton')
    assert(panel.selected == chosen, 'the chosen farm stays')
    assert(WorldMapFrame:IsShown() and WorldMapFrame.mapID == 1411, 'map opened at the zone: ' .. tostring(WorldMapFrame.mapID))
    assert(ns.MapOverlay.previewRow == b.row and ns.MapOverlay:CurrentRow() == b.row, 'drawn although the map setting is off')
    WorldMapFrame:Hide(); WorldMapFrame.hooks.OnHide(WorldMapFrame)
    assert(ns.MapOverlay.previewRow == nil and ns.MapOverlay:CurrentRow() ~= b.row, 'preview ends with the map')
end)

test('custom farms export and import as a text code; TomTom waypoint', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('MobMarkers.lua'), '@MobMarkers.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    local R = ns.Recorder
    NgcFarmDB.mode, NgcFarmDB.listTab, NgcFarmDB.customFarms, NgcFarmDB.customNextID = 'ultimate', 'custom', {}, 1
    local farm = R.Commit({name = 'Scorpids "east"', zone = 'Tanaris', map = 1, seconds = 1800, xp = 9000, coins = 1234, started = 5,
        kills = {{id = 5422, name = 'Scorpid Hunter', x = -7180, y = -3370}, {id = 5422, name = 'Scorpid Hunter', x = -7181.5, y = -3371}},
        npcs = {{id = 5422, name = 'Scorpid Hunter', count = 2}}, items = {[8154] = 3, [4306] = 1.5},
        spawns = {{id = 5422, name = 'Scorpid Hunter', x = -7180, y = -3370, kills = 2}}, seen = {}, sightingCount = 0, walked = 120,
        mobLoot = {[5422] = {items = {[8154] = 3}, coins = 1234}}})
    -- No limit, nothing deleted: past WARN_FARMS only a chat reminder; the size is shown in Options.
    local messages = {}
    local chat = DEFAULT_CHAT_FRAME
    DEFAULT_CHAT_FRAME = {AddMessage = function(_, m) messages[#messages + 1] = m end}
    local saved, nextID = NgcFarmDB.customFarms, NgcFarmDB.customNextID
    NgcFarmDB.customFarms = {}
    for i = 1, R.WARN_FARMS + 2 do NgcFarmDB.customFarms[i] = {id = 1000 + i, name = 'F' .. i, kills = {{id = 1, x = i, y = i}}} end
    R.Commit({name = 'One more', kills = {}})
    assert(#NgcFarmDB.customFarms == R.WARN_FARMS + 3 and NgcFarmDB.customFarms[1].name == 'F1', 'oldest kept')
    assert(#messages == 1 and messages[1]:find(tostring(R.WARN_FARMS + 3) .. ' custom farms saved', 1, true), tostring(messages[1]))
    local count, bytes = R.StoreStats()
    assert(count == R.WARN_FARMS + 3 and bytes > 0 and R.SizeText(bytes):find('KB', 1, true))
    assert(R.SizeText(3 * 1024 * 1024) == '3.0 MB' and R.SizeText(10) == '1 KB')
    NgcFarmDB.customFarms, NgcFarmDB.customNextID, DEFAULT_CHAT_FRAME = saved, nextID, chat
    local code = R.Export(farm)
    assert(code:sub(1, 6) == 'NGCF1:' and not code:find('[^%w%+/=:]'), 'paste-safe text')
    local copy = R.Import('  ' .. code .. '  ')
    assert(copy and copy.id == 2 and copy.name == 'Scorpids "east" 2' and copy.imported, tostring(copy and copy.name))
    assert(copy.seconds == 1800 and copy.coins == 1234 and copy.items[8154] == 3 and copy.items[4306] == 1.5 and #copy.kills == 2)
    assert(copy.kills[2].x == -7181.5 and copy.mobLoot[5422].coins == 1234 and copy.spawns[1].kills == 2)
    assert(select(2, R.Import('hello')):find('NGCF1', 1, true) and select(2, R.Import('NGCF1:AAAA')))
    assert(R.Import('NGCF1:' .. code:sub(7, 40)) == nil, 'cut code refused')
    -- In the window: Export opens the code, Import on the Custom tab adds and selects it.
    ns.UI:Toggle()
    local panel = ns.UI.panel
    assert(panel.importButton:IsShown() and panel.customExport:IsShown())
    panel.customExport.scripts.OnClick(panel.customExport)
    local d = panel.textDialog
    assert(d:IsShown() and d.edit:GetText():sub(1, 6) == 'NGCF1:' and not d.accept:IsShown())
    panel.importButton.scripts.OnClick()
    assert(d:IsShown() and d.accept:IsShown() and d.edit:GetText() == '')
    d.edit:SetText('rubbish'); d.accept.scripts.OnClick()
    assert(d:IsShown() and d.note:GetText():find('Not an NgcFarm farm code', 1, true))
    d.edit:SetText(code); d.accept.scripts.OnClick()
    assert(not d:IsShown() and #R.List() == 3 and panel.selected == 'c3' and NgcFarmDB.mapSpot == 'c3', tostring(panel.selected))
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

test('options pages; respawn timers are gone and the Map page has no empty row', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    -- Remember every widget and its parent so the Map page layout can be checked.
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
    panel.optionTabs.map.scripts.OnClick()
    assert(pages.map:IsShown() and not pages.prices:IsShown() and NgcFarmDB.optionsPage == 'map')
    local function onPage(w, page) while w do if w == page then return true end; w = w.parent end return false end
    assert(onPage(panel.map, pages.map) and onPage(panel.minimap, pages.map) and onPage(panel.bagCheck, pages.session)
        and onPage(panel.recording, pages.data) and onPage(panel.vendor, pages.prices), 'widgets on their pages')
    assert(panel.respawnTimers == nil, 'no respawn timer toggle')
    -- The Map page ends with the radius / style row: the page is exactly as tall as its blocks.
    local blocks = pages.map.blocks
    local last = blocks[#blocks]
    assert(onPage(panel.areaYards, last) and pages.map.contentHeight == last.y + last.h, 'Map page ends with the radius row, no gap')
    for _, f in ipairs(made) do
        if onPage(f, pages.map) and f.text then assert(not f.text:lower():find('respawn'), 'respawn text left on the Map page: ' .. f.text) end
    end
    -- Nameplate kill counts: short description, tooltip on the switch, summary as its own line.
    local dataTexts = {}
    for _, f in ipairs(made) do
        if onPage(f, pages.data) and f.text then dataTexts[#dataTexts + 1] = f.text end
    end
    local hasDesc = false
    for _, text in ipairs(dataTexts) do
        if text == 'Show your recorded kills beside enemy nameplates.' then hasDesc = true end
        assert(not text:find('K: 127', 1, true) and not text:find('NPC id', 1, true) and not text:find('2.13', 1, true), 'old kill text left: ' .. text)
    end
    assert(hasDesc, 'short description of the nameplate switch')
    GameTooltip.lines = nil
    panel.killPlates.scripts.OnEnter(panel.killPlates)
    assert(GameTooltip.text == 'Show kill counts on nameplates' and #GameTooltip.lines == 2
        and GameTooltip.lines[1] == 'K: your recorded kills of this NPC.', 'tooltip')
    GameTooltip.lines = nil
    panel.killPlatesHover.scripts.OnEnter(panel.killPlatesHover)
    assert(GameTooltip.lines and GameTooltip.lines[2]:find('per character', 1, true), 'tooltip over the name too')
    local killRow = panel.killPlates.row
    local noteBlock = panel.killNote.parent
    assert(noteBlock.y == killRow.y + killRow.h, 'summary right under the switch')
    local kills = ns.Kills
    ns.Kills = {Summary = function() return 5, 1, 1795959850 end}
    ns.UI:RefreshOptions()
    assert(panel.killNote:GetText() == 'Recorded: 5 kills • 1 NPC type', panel.killNote:GetText())
    ns.Kills.Summary = function() return 1, 2 end; ns.UI:RefreshOptions()
    assert(panel.killNote:GetText() == 'Recorded: 1 kill • 2 NPC types', panel.killNote:GetText())
    ns.Kills.Summary = function() return 0, 0 end; ns.UI:RefreshOptions()
    assert(panel.killNote:GetText() == 'Recorded: 0 kills • 0 NPC types', panel.killNote:GetText())
    ns.Kills = kills
    ns.UI:RefreshOptions()
    local saved = panel.recordingNote:GetText()
    assert(saved:find('Saved: %d+ custom farm') and not saved:find('Grades:', 1, true), saved)
    -- Visible descriptions: one short sentence, no technical periods, tier lists or defaults.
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
                    assert(b.desc.point[2] + b.desc.width <= page.blocks[i].width, what .. ': description wider than the page')
                    if b.desc.point[2] > 50 then
                        assert(50 + (b.nameWidth or ns.UI.OPTION_NAME) <= b.desc.point[2], what .. ': name and description columns overlap')
                    end
                end
                if b.name then assert(-b.name.point[3] + b.name:GetStringHeight() <= b.h, what .. ': name runs into the next row') end
                y = y + b.h
            end
            assert(page.contentHeight == y and page.height == y + 8, what .. ' ' .. key .. ': page height ' .. tostring(page.height))
        end
    end
    ns.UI:LayoutOptions(); checkPages('wide')
    local toastRow, passiveRow = panel.sampleToast.row, panel.passive.row
    assert(toastRow.desc.point[2] == ns.UI.OPTION_DESC_X and toastRow.y + toastRow.h == passiveRow.y, 'grade-up notice, then Passive tracking')
    -- A long translation wraps: its row grows and Passive tracking moves down.
    local short = toastRow.desc:GetText()
    toastRow.desc:SetText(string.rep('A much longer translated description of this option. ', 4))
    ns.UI:LayoutOptions(); checkPages('long text')
    assert(toastRow.h > 30 and passiveRow.y == toastRow.y + toastRow.h, 'long description pushes the next row down')
    -- A narrow page: the description moves under the name.
    panel.options.width = 600
    ns.UI:LayoutOptions(); checkPages('narrow')
    assert(toastRow.desc.point[2] == 50 and -toastRow.desc.point[3] >= 22, 'description under the name')
    toastRow.desc:SetText(short); panel.options.width = 1024
    M.GetStringHeight = plainHeight
    ns.UI:LayoutOptions()
    -- No timer code is left on the map overlay.
    local O = ns.MapOverlay
    for _, key in ipairs({'MarkKill', 'DrawTimers', 'DrawMiniTimers', 'ClearTimers', 'ActiveTimers', 'TimerText',
        'TimersOn', 'SpawnNear', 'timers', 'timerLabels', 'miniTimerLabels', '_timerTicker'}) do
        assert(O[key] == nil, 'MapOverlay.' .. key .. ' still exists')
    end
end)

test('modules: registered addons get a sidebar button and their own page', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('Modules.lua'), '@Modules.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    local API = NgcFarmAPI
    assert(API and API.VERSION == 2 and API.UI and API.UI.button and API.UI.THEME, 'global API with the NgcFarm look')
    ns.UI:Toggle()
    local panel = ns.UI.panel
    assert(panel.moduleEmpty:IsShown(), 'no modules yet')
    local built, shown = 0, 0
    API.RegisterModule({id = 'mailer', name = 'Mailer', description = 'Mail to your banker',
        Build = function(page, api) built = built + 1; page.title = api.UI.label(page, 'Mailer page', 22, -20, 300, 14) end,
        OnShow = function() shown = shown + 1 end})
    local ok = pcall(API.RegisterModule, {id = 'bad id!'})
    assert(not ok, 'ids are checked')
    local b = panel.moduleButtons[1]
    assert(b:IsShown() and b:GetText():find('Mailer', 1, true) and not panel.moduleEmpty:IsShown())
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
    -- A module that fails to build shows the error on its page instead of breaking the window.
    API.RegisterModule({id = 'broken', name = 'Broken', Build = function() error('boom') end})
    assert(API.Open('broken') and panel.modulePages.broken.error:GetText():find('boom', 1, true))
    panel.tabs.farming.scripts.OnClick()
    assert(panel.tab == 'farming' and not panel.modulePages.broken:IsShown())
    -- Item values for modules: NgcFarm's own quote (with the fee from Options).
    local quote, fees = ns.Prices.Quote, {}
    ns.Prices.Quote = function(item, count, _, fee) fees[#fees + 1] = fee; if item == 2589 then return {total = 30 * count} end; return {route = 'quality-unknown'} end
    NgcFarmDB.fee = .1
    assert(API.ItemValue(2589, 20) == 600 and fees[1] == .1)
    assert(API.ItemValue(1234, 1) == nil, 'no price: nil, not 0')
    ns.Prices.Quote = quote
end)

test('drop/spawn data line reads the last source check in local time', function()
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    date = os.date
    local now = os.time({year = 2026, month = 11, day = 23, hour = 21, min = 0})
    time = function(t) if t then return os.time(t) end return now end
    local offset = os.time(os.date('*t', now)) - os.time(os.date('!*t', now))
    local function at(h, m) return os.date('%d.%m %H:%M', os.time({year = 2026, month = 11, day = 23, hour = h, min = m}) + offset) end
    ns.RouteData.spawnsChecked, ns.RouteData.lootChecked = '2026-11-23 19:55Z', '2026-11-23 17:45Z'
    local text = ns.UI:DataBaseText()
    assert(text:sub(1, 1) == '\n', 'data line starts on its own header line')
    assert(text:find('spawns ' .. at(19, 55) .. ', loot ' .. at(17, 45), 1, true) and text:find('|cff8f8f94', 1, true), text)
    assert(not text:find('NgcFarm Downloader', 1, true), text)        -- no tool stamp: nothing about it
    ns.RouteData.toolUpdated = '2026-11-23 19:55Z'                       -- the downloader checked spawns just now
    text = ns.UI:DataBaseText()
    assert(text:find('updated ' .. at(19, 55) .. ' by NgcFarm Downloader, loot ' .. at(17, 45), 1, true), text)
    ns.RouteData.lootChecked = '2026-11-23 19:55Z'
    text = ns.UI:DataBaseText()
    assert(text:find('by NgcFarm Downloader|r', 1, true) and #text < 110, text)   -- short: one header line
    ns.RouteData.toolUpdated = nil
    ns.RouteData.spawnsChecked = '2026-09-01 10:00Z'                     -- older than 30 days
    text = ns.UI:DataBaseText()
    assert(text:find('|cffffd27a', 1, true) and text:find('update with NgcFarm Downloader', 1, true), text)
    ns.RouteData.spawnsChecked, ns.RouteData.lootChecked = nil, nil      -- old data without stamps
    assert(ns.UI:DataBaseText():find('Classic baseline): checked ' .. ns.RouteData.checked, 1, true))
end)

test('main window shows the age of the AH data and toggles the map', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    mockWorldMap(); mapCenter = ns.RouteData.routes[113]
    function date(_, t) return 'D' .. t end
    ns.UI:Toggle()
    local panel = ns.UI.panel
    local text = panel.dataStatus:GetText()
    assert(text:find('AH prices: D1795284491', 1, true) and text:find('imported snapshot', 1, true), text)
    assert(text:find('(0 min ago', 1, true) and not text:find('outdated', 1, true))
    assert(text:find('Data (wowforeverfriends.org, Classic baseline): spawns ', 1, true), text)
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
    panel.map:SetChecked(true); panel.map.scripts.OnClick(panel.map)
    assert(NgcFarmDB.mapOverlay == true and ns.MapOverlay.row ~= nil)
    panel.minimap:SetChecked(true); panel.minimap.scripts.OnClick(panel.minimap)
    assert(NgcFarmDB.minimapRoute == true)
    panel.minimap:SetChecked(false); panel.minimap.scripts.OnClick(panel.minimap)
    assert(NgcFarmDB.minimapRoute == false)
end)

test('real gold: coins from chat, corpse loot vs Skinning, kills and busy time', function()
    local T, S = ns.Tracker, ns.Session
    BlackthornesTSDB = nil; NgcFarmDB.priceSource = nil; NgcFarmDB.fee = .05
    NgcFarmDB.observed, NgcFarmDB.calibration, NgcFarmDB.useMeasuredKPH = nil, nil, nil
    YOU_LOOT_MONEY, GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = 'You loot %s', '%d Gold', '%d Silver', '%d Copper'
    assert(T.ParseCoins('1 Gold, 2 Silver, 3 Copper') == 10203 and T.ParseCoins('45 Copper') == 45)
    assert(T.MoneyFromChat('You loot 2 Silver, 5 Copper') == 205 and T.MoneyFromChat('Thrall loots 5 Gold') == 0)
    S.Start(true)
    local ev = function(name, a, b, c) T._events.scripts.OnEvent(T._events, name, a, b, c) end
    -- Corpse: 2 Linen Cloth + 37 copper. Then Skinning: 1 Light Leather.
    local window
    function GetNumLootItems() return #window end
    function GetLootSlotLink(i) return window[i].id and ('|cffffffff|Hitem:' .. window[i].id .. '::::::::60:::::|h[x]|h|r') end
    function GetLootSlotType(i) return window[i].money and 2 or 1 end
    function GetLootSlotInfo(i) return nil, window[i].text, window[i].q end
    function GetLootSourceInfo(i) return 'Creature-0-1-2-3-113-00A1', window[i].q end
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
    assert(s.kills == 1 and s.skins == 1, 'one corpse, skinned once: ' .. s.kills .. '/' .. s.skins)
    assert(s.copper == 37 and s.items[2589] == 2 and s.items[2318] == 1 and s.skinItems[2318] == 1 and not s.skinItems[2589])
    assert(math.abs(s.busy - 15) < 1e-6, 'busy = fight 10 + loot 2 + cast 2 + loot 1, got ' .. s.busy)
    local r = S.GetReport()
    assert(r.coins == 37 and r.total == r.items + 37 and r.skinValue > 0 and close(r.lootValue + r.skinValue, r.items),
        table.concat({r.coins, r.total, r.items, r.skinValue, r.lootValue}, ' '))
    assert(r.kills == 1 and r.killsPerHour > 0)
    -- Per-NPC drops from the loot windows.
    local o = NgcFarmDB.observed[113]
    assert(o.kills == 1 and o.skins == 1 and o.copper == 37 and o.loot[2589][1] == 1 and o.loot[2589][2] == 2 and o.skin[2318][1] == 1)
    local rate, trials, qty = T.ObservedRate(113, 2318, 'skin')
    assert(rate == 1 and trials == 1 and qty == 1)
    -- Re-opening the same corpse after Skinning is not a new kill.
    ev('LOOT_OPENED'); assert(s.kills == 1)
    -- Nameplate deaths of mobs you fought: the corpse already looted is not counted again, a mob
    -- killed but never looted is; tagged by someone else or killed by a guard next to you is not;
    -- a one-shot target counts; hidden GUIDs count each death once.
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
    threat.nameplate2 = 1; ev('UNIT_HEALTH', 'nameplate2')                 -- fighting it
    dead.nameplate2 = true; ev('UNIT_HEALTH', 'nameplate2'); ev('UNIT_HEALTH', 'nameplate2')
    assert(s.kills == 2 and S.GetReport().kills == 2)
    ev('NAME_PLATE_UNIT_REMOVED', 'nameplate3'); assert(s.kills == 2, 'tagged by someone else')
    ev('UNIT_HEALTH', 'nameplate5'); dead.nameplate5 = true; ev('UNIT_HEALTH', 'nameplate5')
    assert(s.kills == 2, 'killed next to you by a guard: never fought')
    target = 'nameplate6'; dead.nameplate6 = true; ev('UNIT_HEALTH', 'nameplate6')
    assert(s.kills == 3, 'one-shot target counts')
    threat.nameplate4 = 1; ev('UNIT_HEALTH', 'nameplate4'); dead.nameplate4 = true; ev('UNIT_HEALTH', 'nameplate4')
    assert(S.GetReport().kills == 4 and s.hiddenDeaths == 1, 'hidden GUID death')
    dead.nameplate4 = nil; ev('NAME_PLATE_UNIT_ADDED', 'nameplate4'); ev('UNIT_HEALTH', 'nameplate4')
    dead.nameplate4 = true; ev('UNIT_HEALTH', 'nameplate4')
    assert(S.GetReport().kills == 5, 'a new mob on the same nameplate slot')
    -- Not engaged yet: health ticks re-check at most every ENGAGE_RECHECK s; the threat event engages at once.
    local engages, engage = 0, T.Engage
    T.Engage = function(u) engages = engages + 1; return engage(u) end
    plateGUID.nameplate7 = 'Creature-0-1-2-3-113-7777'
    ev('UNIT_HEALTH', 'nameplate7'); ev('UNIT_HEALTH', 'nameplate7'); ev('UNIT_HEALTH', 'nameplate7')
    assert(engages == 1, 'health ticks are throttled: ' .. engages)
    threat.nameplate7 = 1; ev('UNIT_THREAT_LIST_UPDATE', 'nameplate7')
    assert(engages == 2 and T.WasEngaged('nameplate7'), 'threat engages')
    dead.nameplate7 = true; ev('UNIT_HEALTH', 'nameplate7')
    assert(S.GetReport().kills == 6, 'fought and killed')
    T.Engage = engage; s.kills = s.kills - 1        -- the History check below counts without this kill
    UnitIsDead, UnitIsTapDenied, UnitIsPlayer, UnitGUID, issecretvalue, UnitThreatSituation, UnitIsUnit = unpack(saved)
    s.hiddenDeaths = nil
    -- Paused sessions do not count.
    S.Pause(); coreFrame.scripts.OnEvent(coreFrame, 'CHAT_MSG_MONEY', 'You loot 5 Gold'); assert(s.copper == 37)
    S.Finish()
    local e = ns.History.List()[1]
    assert(e.coins == 37 and e.kills == 3 and e.skinValue == r.skinValue and e.total == r.total, 'kills ' .. tostring(e.kills))
end)

test('your drop rates blend into the baseline and kill rates calibrate the rankings', function()
    local T = ns.Tracker
    BlackthornesTSDB = nil; NgcFarmDB.priceSource = nil; NgcFarmDB.fee = .05
    NgcFarmDB.observed, NgcFarmDB.calibration, NgcFarmDB.useMeasuredKPH = nil, nil, nil
    local boar = spot(113)
    local leather
    for _, item in ipairs(boar.skin) do if item.id == 2318 then leather = item end end
    NgcFarmDB.observed = {[113] = {kills = 40, skins = 30, copper = 0, loot = {}, skin = {[2318] = {30, 60}}}}
    local blended = T.Blend(113, boar.skin, 'skin')
    local b
    for _, item in ipairs(blended) do if item.id == 2318 then b = item end end
    assert(close(b.chance, (leather.chance * 10 + 30) / 40) and close(b.quantity, (leather.quantity * 10 + 60) / 40))
    assert(b.baseChance == leather.chance and b.observed.drops == 30)
    assert(T.Blend(113, boar.skin, 'skin') ~= boar.skin and T.Blend(3099, spot(3099).skin, 'skin') == spot(3099).skin)
    local plain = ns.Recommendations.Evaluate(boar, P60H, {})
    local mine = ns.Recommendations.Evaluate(boar, P60H, {observed = true})
    local d, p
    for _, x in ipairs(mine.details) do if x.item.id == 2318 then d = x end end
    for _, x in ipairs(plain.details) do if x.item.id == 2318 then p = x end end
    assert(d.npc == 113 and d.item.observed and d.expected > p.expected, 'more leather than the baseline raises its value')
    assert(mine.skin ~= plain.skin)
    -- Below 5 kills nothing changes.
    NgcFarmDB.observed[113].skins = 4
    assert(T.Blend(113, boar.skin, 'skin') == boar.skin)
    -- Calibration.
    NgcFarmDB.killsPerHour = 70
    assert(T.KillsPerHour('ultimate') == 70)
    NgcFarmDB.useMeasuredKPH = true
    assert(select(2, T.KillsPerHour('ultimate')) == false, 'no data: typed rate')
    T.AddSample({mode = 'ultimate', kills = 30, busy = 1200}, {elapsed = 1800})
    T.AddSample({mode = 'single', kills = 3, busy = 100}, {elapsed = 600})       -- too few kills: ignored
    T.AddSample({mode = 'single', kills = 20, busy = 600}, {elapsed = 1200})
    local c = T.Calibration()
    assert(c.sessions == 2 and close(c.base, 50 * 3600 / 1800) and close(c.single, 60))
    assert(T.KillsPerHour('ultimate') == 100 and T.KillsPerHour('single') == 60)
    NgcFarmDB.useMeasuredKPH = false
    assert(T.KillsPerHour('single') == 70)
end)

test('window shows your drops next to the baseline and your measured kill rate', function()
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    BlackthornesTSDB = nil; NgcFarmDB.priceSource = 'blackthornes'; NgcFarmDB.fee = .05
    NgcFarmDB.mode, NgcFarmDB.showLocked, NgcFarmDB.killsPerHour = 'single', true, 60
    NgcFarmDB.observed = {[113] = {kills = 12, skins = 10, copper = 0, loot = {}, skin = {[2318] = {6, 6}}}}
    NgcFarmDB.calibration = {samples = {{mode = 'single', kills = 40, seconds = 1800, busy = 1200}}}
    NgcFarmDB.useMeasuredKPH, NgcFarmDB.useObserved = false, false
    ns.UI:Toggle()
    local panel = ns.UI.panel
    panel.locked:SetChecked(true); panel.selected = 113; ns.UI:Refresh()
    local found
    for _, cell in ipairs(panel.groups.skin.rows) do
        if cell.data and cell.data.item.id == 2318 then found = cell.rate:GetText() end
    end
    assert(found and found:find('39.3%', 1, true) and found:find('you 60% (10)', 1, true), tostring(found))
    assert(panel.kph:GetText() == '60' and panel.kphLabel:GetText() == 'Kills/h (est.)')
    -- Options: measured kill rate and drop blend.
    panel.tabs.options.scripts.OnClick()
    assert(panel.calibrationNote:GetText():find('80 kills/h in Single Mob', 1, true), panel.calibrationNote:GetText())
    panel.measuredKPH:SetChecked(true); panel.measuredKPH.scripts.OnClick(panel.measuredKPH)
    panel.observedDrops:SetChecked(true); panel.observedDrops.scripts.OnClick(panel.observedDrops)
    assert(NgcFarmDB.useMeasuredKPH and NgcFarmDB.useObserved)
    panel.tabs.farming.scripts.OnClick()
    assert(panel.kph:GetText() == '80' and panel.kphLabel:GetText() == 'Kills/h (yours)' and NgcFarmDB.killsPerHour == 60, panel.kph:GetText() .. '|' .. panel.kphLabel:GetText() .. '|' .. tostring(NgcFarmDB.killsPerHour))
    panel.measuredKPH:SetChecked(false); panel.measuredKPH.scripts.OnClick(panel.measuredKPH)
    ns.UI:Refresh()
    assert(panel.kph:GetText() == '60', 'typed rate is back')
    NgcFarmDB.observed, NgcFarmDB.calibration, NgcFarmDB.useObserved, NgcFarmDB.showLocked = nil, nil, false, false
end)

test('background ranking spreads the work over frames and gives the same rows', function()
    local R = ns.Routes
    local ms = 0
    function debugprofilestop() ms = ms + 1; return ms end      -- every check costs 1 ms
    local got
    assert(R.RankAsync(P60H, {killsPerHour = 60}, function(rows) got = rows end) == false and got == nil)
    local frames = 0
    while R._runner.scripts.OnUpdate and frames < 10000 do R._runner.scripts.OnUpdate(R._runner, .016); frames = frames + 1 end
    debugprofilestop = nil
    assert(got and frames > 5, 'expected several frames, got ' .. frames)
    assert(R.Cached(P60H, {killsPerHour = 60}) == got, 'result is cached for the window and markers')
    R.ClearCache()
    local now = R.Rank(P60H, {killsPerHour = 60})
    assert(#now == #got)
    for i = 1, #now do assert(now[i].spot.id == got[i].spot.id and close(now[i].perHour, got[i].perHour)) end
end)

test('2.0: NgcFarm takes over Skinning Gold saved data, sidebar, header and window scale', function()
    -- Saved data of the old addon is taken over once, then the old variable is dropped.
    NgcFarmDB = nil
    SkinningGoldDB = {fee = .1, mode = 'ultimate', history = {{id = 1, started = 1, seconds = 60, total = 500}}, historyNextID = 2}
    coreFrame.scripts.OnEvent(coreFrame, 'ADDON_LOADED', 'NgcFarm')
    assert(NgcFarmDB.fee == .1 and NgcFarmDB.mode == 'ultimate' and #NgcFarmDB.history == 1 and SkinningGoldDB == nil)
    NgcFarmDB.mode = 'single'
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    ns.UI:Toggle()
    local panel = ns.UI.panel
    assert(panel.titleLabel:GetText() == 'NgcFarm' and NgcFarmPanel == panel and panel.logo)
    assert(panel.sessionButton:GetText() == 'Session window' and panel.mapButton == nil, 'only the session button in the header (map switch in Options)')
    assert(panel.tabs.farming.bar.shown and not panel.tabs.history.bar.shown, 'active page marked in the sidebar')
    assert(panel.modeButtons.single.bar.shown and not panel.modeButtons.ultimate.bar.shown)
    panel.tabs.history.scripts.OnClick()
    assert(panel.header:GetText() == 'Session History' and panel.tabs.history.bar.shown and not panel.tabs.farming.bar.shown)
    panel.modeButtons.ultimate.scripts.OnClick()
    assert(panel.tab == 'farming' and NgcFarmDB.mode == 'ultimate' and panel.modeButtons.ultimate.bar.shown, 'mode click opens Farming')
    assert(panel.header:GetText() == 'Farming')
    -- Window scale: saved, shown in percent, clamped.
    panel.scaleSlider.scripts.OnValueChanged(panel.scaleSlider, 1.2, true)
    assert(NgcFarmDB.windowScale == 1.2 and panel.scalePct:GetText() == '120%')
    panel.scaleSlider.scripts.OnValueChanged(panel.scaleSlider, 3, true)
    assert(NgcFarmDB.windowScale == 1.5 and panel.scalePct:GetText() == '150%')
    panel.scaleSlider.scripts.OnValueChanged(panel.scaleSlider, .1, true)
    assert(NgcFarmDB.windowScale == .6)
    -- Dragging the thumb only previews the percentage; the window rescales on release.
    local applied = 0
    local apply = ns.UI.ApplyScale
    ns.UI.ApplyScale = function(...) applied = applied + 1; return apply(...) end
    panel.scaleSlider.scripts.OnMouseDown(panel.scaleSlider)
    for _, v in ipairs({.7, .9, 1.1, 1.3}) do panel.scaleSlider.scripts.OnValueChanged(panel.scaleSlider, v, true) end
    assert(applied == 0 and panel.scalePct:GetText() == '130%' and NgcFarmDB.windowScale == .6, 'no rescale while dragging')
    panel.scaleSlider.scripts.OnMouseUp(panel.scaleSlider)
    assert(applied == 1 and NgcFarmDB.windowScale == 1.3)
    ns.UI.ApplyScale = apply
    -- Estimated gold/h beside each farm name, average per kill below.
    ns.UI:Refresh()
    local row1 = panel.rows[1]
    local r = row1.row
    assert(row1.avg:GetText() == ns.Money(r.perHour) .. '/h', row1.avg:GetText())
    assert(row1.value:GetText():find('avg ' .. ns.Money(r.routeValue / r.routeKills) .. '/kill', 1, true), row1.value:GetText())
    -- Options use toggle switches that keep the knob in sync.
    panel.tabs.options.scripts.OnClick()
    panel.locked:SetChecked(true)
    assert(panel.locked.knob.point[3] == 'RIGHT')
    panel.locked:SetChecked(false)
    assert(panel.locked.knob.point[3] == 'LEFT')
    -- Session window: font size and opacity from Options.
    assert(loadchunk(read('SessionHUD.lua'), '@SessionHUD.lua'))('NgcFarm', ns)
    ns.SessionHUD:Create(); ns.UI:RefreshOptions()
    assert(panel.hudFontValue:GetText() == '11 pt' and panel.hudOpacityValue:GetText() == '95%')
    local h0 = ns.SessionHUD.frame.height
    panel.hudFont.scripts.OnValueChanged(panel.hudFont, 16)
    assert(NgcFarmDB.hud.font == 16 and ns.SessionHUD.frame.height > h0 and panel.hudFontValue:GetText() == '16 pt', 'bigger text, taller window')
    panel.hudFont.scripts.OnValueChanged(panel.hudFont, 99)
    assert(NgcFarmDB.hud.font == 20)
    panel.hudOpacity.scripts.OnValueChanged(panel.hudOpacity, 41)
    assert(math.abs(NgcFarmDB.hud.opacity - .4) < 1e-9 and panel.hudOpacityValue:GetText() == '40%')
    panel.hudOpacity.scripts.OnValueChanged(panel.hudOpacity, 5)
    assert(NgcFarmDB.hud.opacity == .2)
    -- Values set from code (refresh) are not treated as changes.
    panel.hudFont.quiet = true; panel.hudFont.scripts.OnValueChanged(panel.hudFont, 9); panel.hudFont.quiet = false
    assert(NgcFarmDB.hud.font == 20)
    NgcFarmDB.hud.font, NgcFarmDB.hud.scale, NgcFarmDB.hud.point = 14, 1.7, 'TOPLEFT'
    SlashCmdList.NGCFARM('hud reset')
    assert(NgcFarmDB.hud.font == nil and NgcFarmDB.hud.scale == nil and NgcFarmDB.hud.point == nil and NgcFarmDB.hud.visible == true)
    assert(ns.SessionHUD.frame:IsShown() and ns.SessionHUD.frame.point[1] == 'RIGHT')
    -- Session window pictogram button opens and closes the main window.
    local mainShown = panel:IsShown()
    ns.SessionHUD.frame.main.scripts.OnClick()
    assert(panel:IsShown() ~= mainShown)
    ns.SessionHUD.frame.main.scripts.OnClick()
    assert(panel:IsShown() == mainShown)
    ns.SessionHUD:SetVisible(false)
    -- The farm area drawing is switched in Options -> Map.
    local before = ns.MapOverlay:IsEnabled()
    panel.map:SetChecked(not before); panel.map.scripts.OnClick(panel.map)
    assert(ns.MapOverlay:IsEnabled() ~= before)
    panel.map:SetChecked(before); panel.map.scripts.OnClick(panel.map)
    assert(ns.MapOverlay:IsEnabled() == before)
    panel.footClose.scripts.OnClick(); assert(not panel:IsShown())
    NgcFarmDB.windowScale = nil
end)

test('TradeSkillMaster price source: TSM_API prices, app data age, price key and window', function()
    -- TSM_AppHelper data passes through TSM_APPHELPER_LOAD_DATA: the download time is noted, TSM still gets it.
    local got = {}
    function TSM_APPHELPER_LOAD_DATA(tag, realm, data) got[#got + 1] = tag end
    assert(loadchunk(read('Prices.lua'), '@Prices.lua'))('NgcFarm', ns)
    local P = ns.Prices
    local now = time()
    TSM_APPHELPER_LOAD_DATA('AUCTIONDB_NON_COMMODITY_DATA', 'PvP-Horde', 'return {downloadTime=' .. (now - 7200) .. ',fields={}}')
    TSM_APPHELPER_LOAD_DATA('AUCTIONDB_REGION_STAT', 'Forever-EU', 'return {downloadTime=' .. (now - 200000) .. ',fields={}}')
    TSM_APPHELPER_LOAD_DATA('APP_INFO', 'Global', 'return {}')
    assert(#got == 3 and P.tsmDownloads.realm == now - 7200 and P.tsmDownloads.region == now - 200000)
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
    assert(P.Quote(8170, 1, 1, .05).auctionNet == math.floor(2400 * .95))
    local d = P.DataStatus()
    assert(d.source == 'tsm' and d.priced == 2 and d.tracked > 10 and d.key == 'dbmarket')
    NgcFarmDB.tsmPrice = 'dbregionmarketavg'; P.InvalidateStatus()
    value, meta = P.Market(8170)
    assert(value == 3000 and math.abs(meta.age - 200000) < 2 and meta.stale, 'region data uses the region download time')
    assert(P.Quote(8170, 1, 1, .05).auctionNet == math.floor(3000 * .95), 'quote cache follows the TSM price key')
    -- Window: third source button, price key cycling, status line.
    NgcFarmDB.tsmPrice = nil
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    ns.UI:Toggle()
    local panel = ns.UI.panel
    panel.tabs.options.scripts.OnClick()
    assert(panel.sourceButtons.tsm:GetText():find('» TradeSkillMaster', 1, true))
    assert(panel.tsmPriceButton:GetText() == 'TSM price: DBMarket')
    panel.tsmPriceButton.scripts.OnClick()
    assert(NgcFarmDB.tsmPrice == 'dbminbuyout' and panel.tsmPriceButton:GetText() == 'TSM price: DBMinBuyout')
    assert(ns.UI:DataStatusText():find('AH prices (TSM DBMinBuyout): app data', 1, true), ns.UI:DataStatusText())
    for _ = 1, 3 do panel.tsmPriceButton.scripts.OnClick() end
    assert(NgcFarmDB.tsmPrice == 'dbmarket', 'cycles back')
    panel.sourceButtons.blackthornes.scripts.OnClick()
    assert(P.Source() == 'blackthornes' and panel.tsmPriceButton.enabledState == false)
    TSM_API, TSM_APPHELPER_LOAD_DATA, NgcFarmDB.tsmPrice = nil, nil, nil
end)

test('farm type: Skinning, Cloth or both - lists, valuation, markers and session window', function()
    local R = ns.Recommendations
    local P = {level = 60, skill = 300, faction = 'Horde'}
    local skin, cloth = 0, 0
    for _, sp in ipairs(ns.Spots) do
        if R.Skinnable(sp) then skin = skin + 1 end
        if sp.cloth then cloth = cloth + 1 end
    end
    assert(skin >= 200 and cloth >= 200, skin .. '/' .. cloth)
    NgcFarmDB.farmType = nil
    assert(R.FarmType() == 'skin')
    for _, row in ipairs(R.Rank(P, {showLocked = true})) do assert(R.Skinnable(row.spot)) end
    local clothRows = R.Rank(P, {farmType = 'cloth', showLocked = true})
    for _, row in ipairs(clothRows) do
        assert(row.spot.cloth and row.noSkinning and row.skin == 0, 'cloth farms value corpse loot only')
    end
    local both = R.Rank(P, {farmType = 'both', showLocked = true})
    assert(#both > #clothRows)
    -- Cloth farms need no Skinning skill.
    local noSkill = R.Rank({level = 60, skill = 0, faction = 'Horde'}, {farmType = 'cloth'})
    assert(#noSkill > 0 and noSkill[1].eligible)
    local routes = ns.Routes.Rank(P, {farmType = 'cloth', killsPerHour = 60})
    assert(#routes > 0)
    for _, row in ipairs(routes) do assert(row.spot.cloth and row.skin == 0) end
    -- Session window: Skins / Cloth only when that farming is on; otherwise plain loot.
    YOU_LOOT_MONEY = 'You loot %s'
    ns.Session.Start(true)
    SlashCmdList.NGCFARM('add 2318 4'); SlashCmdList.NGCFARM('add 4306 6')
    local s = ns.Session.Current()
    s.skinItems = {[2318] = 4}; s.clothItems = {[4306] = 6}; ns.Session.Invalidate()
    NgcFarmDB.useSkinning, NgcFarmDB.useCloth = true, false
    local r = ns.Session.GetReport()
    assert(r.showSkins and not r.showCloth and r.skinValue > 0 and r.clothValue == 0 and close(r.lootValue + r.skinValue, r.items))
    NgcFarmDB.useSkinning, NgcFarmDB.useCloth = false, true; ns.Session.Invalidate()
    r = ns.Session.GetReport()
    assert(not r.showSkins and r.showCloth and r.skinValue == 0 and r.clothValue > 0 and close(r.lootValue + r.clothValue, r.items))
    s.mode = 'custom'; ns.Session.Invalidate()
    r = ns.Session.GetReport()
    assert(r.showSkins and r.showCloth, 'custom farms count Skinning and cloth both')
    s.mode = nil
    NgcFarmDB.useSkinning, NgcFarmDB.useCloth = false, false; ns.Session.Invalidate()
    r = ns.Session.GetReport()
    assert(not r.showSkins and not r.showCloth, 'both off: leather and cloth are ordinary loot')
    assert(R.FarmType() == 'both' and R.Matches({skin = {}, cloth = false}), 'both off: every farm, loot only')
    NgcFarmDB.useSkinning, NgcFarmDB.useCloth = nil, nil
    ns.Session.Finish()
    -- Window: farm type buttons in the sidebar.
    assert(loadchunk(read('MapOverlay.lua'), '@MapOverlay.lua'))('NgcFarm', ns)
    assert(loadchunk(read('UI.lua'), '@UI.lua'))('NgcFarm', ns)
    assert(loadchunk(read('SessionHUD.lua'), '@SessionHUD.lua'))('NgcFarm', ns)
    function date(_, t) return 'D' .. t end
    NgcFarmDB.mode = 'single'
    ns.UI:Toggle()
    local panel = ns.UI.panel
    assert(panel.typeButtons == nil, 'no Farm type section in the sidebar')
    local mb = panel.matButtons
    assert(mb.skin.on and not mb.cloth.on and panel.status:GetText():find('• Skinning |', 1, true), panel.status:GetText())
    mb.cloth.scripts.OnClick(mb.cloth, 'LeftButton')
    assert(NgcFarmDB.useCloth == true and mb.cloth.on and panel.status:GetText():find('• Skinning + Cloth', 1, true))
    mb.skin.scripts.OnClick(mb.skin, 'LeftButton')
    assert(NgcFarmDB.useSkinning == false and panel.status:GetText():find('• Cloth |', 1, true) and panel.rows[1].row.spot.cloth)
    mb.skin.scripts.OnClick(mb.skin, 'RightButton'); mb.cloth.scripts.OnClick(mb.cloth, 'RightButton')
    assert(NgcFarmDB.useSkinning == nil and NgcFarmDB.useCloth == nil and R.FarmType() == 'skin')
    -- Tailoring learned: cloth farms come on by themselves.
    local trade = C_TradeSkillUI.GetProfessionInfoBySkillLineID
    C_TradeSkillUI.GetProfessionInfoBySkillLineID = function(id) if id == 197 then return {skillLevel = 150, maxSkillLevel = 225} end return trade(id) end
    R.ResetProfessions()
    assert(R.FarmType() == 'both' and R.Professions().tailoring == 150)
    C_TradeSkillUI.GetProfessionInfoBySkillLineID = trade; R.ResetProfessions()
    -- Session window XP/h line can be hidden.
    ns.SessionHUD:Create(); panel.tabs.options.scripts.OnClick()
    assert(panel.hudXP:GetChecked())
    local h = ns.SessionHUD.frame.height
    panel.hudXP:SetChecked(false); panel.hudXP.scripts.OnClick(panel.hudXP)
    assert(NgcFarmDB.hud.showXP == false and not ns.SessionHUD.frame.xp:IsShown() and ns.SessionHUD.frame.height < h)
    panel.hudXP:SetChecked(true); panel.hudXP.scripts.OnClick(panel.hudXP)
    assert(ns.SessionHUD.frame.xp:IsShown())
    -- 2.21: time to level on the collapsed bar, a switch of its own (on by default) with a short tooltip.
    assert(panel.hudTTL:GetChecked() and ns.SessionHUD.ShowTTL())
    GameTooltip.lines = nil; panel.hudTTL.scripts.OnEnter(panel.hudTTL)
    assert(GameTooltip.text == 'Show time to level when collapsed' and #GameTooltip.lines == 1
        and GameTooltip.lines[1] == 'Show TTL on the collapsed session bar.', tostring(GameTooltip.text))
    panel.hudTTL:SetChecked(false); panel.hudTTL.scripts.OnClick(panel.hudTTL)
    assert(NgcFarmDB.hud.showTTL == false and not ns.SessionHUD.ShowTTL() and NgcFarmDB.hud.showXP ~= false, 'independent of Show XP/h')
    ns.UI:RefreshOptions(); assert(not panel.hudTTL:GetChecked())
    panel.hudTTL:SetChecked(true); panel.hudTTL.scripts.OnClick(panel.hudTTL)
    assert(NgcFarmDB.hud.showTTL == true and ns.SessionHUD.ShowTTL())
    -- 2.22: Show on mouseover (the same setting as the eye in the header) and Hide in combat, both off.
    local H = ns.SessionHUD
    assert(not panel.hudMouseover:GetChecked() and not panel.hudCombat:GetChecked() and not H.Mouseover() and not H.HideInCombat())
    GameTooltip.lines = nil; panel.hudCombat.scripts.OnEnter(panel.hudCombat)
    assert(GameTooltip.text == 'Hide in combat' and #GameTooltip.lines == 1 and GameTooltip.lines[1] == 'Hide the session window during combat.')
    panel.hudMouseover:SetChecked(true); panel.hudMouseover.scripts.OnClick(panel.hudMouseover)
    assert(NgcFarmDB.hud.mouseover == true and H.frame.eye.active, 'the eye follows the option')
    H.frame.eye.scripts.OnClick(H.frame.eye)
    assert(NgcFarmDB.hud.mouseover == false and not panel.hudMouseover:GetChecked(), 'the option follows the eye')
    panel.hudCombat:SetChecked(true); panel.hudCombat.scripts.OnClick(panel.hudCombat)
    assert(NgcFarmDB.hud.hideInCombat == true and H.HideInCombat())
    ns.UI:RefreshOptions(); assert(panel.hudCombat:GetChecked() and not panel.hudMouseover:GetChecked())
    panel.hudCombat:SetChecked(false); panel.hudCombat.scripts.OnClick(panel.hudCombat)
    assert(NgcFarmDB.hud.hideInCombat == false)
    -- 2.23: Collapsed layout, Horizontal (default) or Vertical, at once and only when collapsed.
    assert(panel.layoutButtons.horizontal:GetText():find('» Horizontal', 1, true) and H.CollapsedLayout() == 'horizontal')
    local fullWidth = H.frame.width
    panel.layoutButtons.vertical.scripts.OnClick(panel.layoutButtons.vertical)
    assert(NgcFarmDB.hud.collapsedLayout == 'vertical' and panel.layoutButtons.vertical:GetText():find('» Vertical', 1, true)
        and not panel.layoutButtons.horizontal:GetText():find('»', 1, true))
    assert(H.frame.width == fullWidth and not H.Vertical(), 'the full window is not touched')
    H:SetCollapsed(true); assert(H.Vertical() and H.frame.vtotal:IsShown())
    H:SetCollapsed(false)
    panel.layoutButtons.horizontal.scripts.OnClick(panel.layoutButtons.horizontal)
    assert(NgcFarmDB.hud.collapsedLayout == 'horizontal')
    -- Total only: Kills, Gold / h and Total; no Items / Coins / Loot, no quality rows, no Skins / Cloth.
    assert(not panel.hudTotal:GetChecked())
    local rows = ns.SessionHUD.frame.statRows
    local h2 = ns.SessionHUD.frame.height
    panel.hudTotal:SetChecked(true); panel.hudTotal.scripts.OnClick(panel.hudTotal)
    assert(NgcFarmDB.hud.totalOnly == true and not rows.loot.name:IsShown() and not rows.q2.name:IsShown() and ns.SessionHUD.frame.height < h2)
    assert(rows.kills.name:IsShown() and rows.perHour.name:IsShown() and rows.total.name:IsShown() and not rows.coins.name:IsShown())
    panel.hudTotal:SetChecked(false); panel.hudTotal.scripts.OnClick(panel.hudTotal)
    assert(rows.loot.name:IsShown() and rows.q2.name:IsShown())
    -- 2.24: Show loot quality breakdown, on by default; off hides only the quality rows.
    assert(panel.hudQuality:GetChecked() and ns.SessionHUD.ShowQuality())
    GameTooltip.lines = nil; panel.hudQuality.scripts.OnEnter(panel.hudQuality)
    assert(GameTooltip.text == 'Show loot quality breakdown' and #GameTooltip.lines == 1, tostring(GameTooltip.text))
    panel.hudQuality:SetChecked(false); panel.hudQuality.scripts.OnClick(panel.hudQuality)
    assert(NgcFarmDB.hud.showQuality == false and not rows.q0.name:IsShown() and not rows.q5.name:IsShown())
    assert(rows.kills.name:IsShown() and rows.items.name:IsShown() and rows.coins.name:IsShown() and rows.loot.name:IsShown()
        and rows.perHour.name:IsShown() and rows.total.name:IsShown())
    ns.UI:RefreshOptions(); assert(not panel.hudQuality:GetChecked())
    panel.hudQuality:SetChecked(true); panel.hudQuality.scripts.OnClick(panel.hudQuality)
    assert(NgcFarmDB.hud.showQuality == true and rows.q0.name:IsShown())
    -- A wrapped line (two rows) pushes the next line down instead of overlapping it.
    local hf = ns.SessionHUD.frame
    ns.SessionHUD:Layout()
    local xpY, killsY, height = hf.xp.point[3], rows.kills.name.point[3], hf.height
    hf.state.GetStringHeight = function() return 30 end
    ns.SessionHUD:Layout()
    assert(hf.xp.point[3] < xpY and rows.kills.name.point[3] < killsY and hf.height > height, 'no overlap after wrapping')
    hf.state.GetStringHeight = nil
    NgcFarmDB.farmType = nil
end)

test('respawn timers removed: old saved data migrates once, nothing else is touched', function()
    local T, Rec, S = ns.Tracker, ns.Recorder, ns.Session
    for _, key in ipairs({'LearnRespawn', 'ObservedRespawn', 'MIN_RESPAWN', 'MAX_RESPAWN', 'RESPAWN_SAMPLES'}) do
        assert(T[key] == nil, 'Tracker.' .. key .. ' still exists')
    end
    assert(Rec.LearnRespawns == nil, 'Recorder.LearnRespawns still exists')
    -- SavedVariables from 2.12: the toggle, learned respawns next to drop statistics.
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
    assert(o.kills == 40 and o.skins == 12 and o.copper == 900 and o.loot[769][1] == 20 and o.loot[769][2] == 25
        and o.skin[2318][2] == 14, 'drop statistics kept')
    assert(old.observed[525].kills == 5 and type(old.observed[999]) == 'table' and old.observed.bad == 'x')
    assert(old.customFarms == farms and #farms[1].kills == 1 and farms[1].kills[1].t == 3, 'custom farms kept')
    assert(old.useObserved == true and old.mapOverlay == true and old.recording == true and old.fee == .05
        and #old.calibration.samples == 1, 'other settings kept')
    -- Running again (every login) changes nothing.
    assert(S.MigrateSavedVariables(old) == 0)
    coreFrame.scripts.OnEvent(coreFrame, 'ADDON_LOADED', 'NgcFarm')
    assert(old.observed[113].kills == 40 and old.useObserved == true)
    assert(S.MigrateSavedVariables(nil) == 0 and S.MigrateSavedVariables({observed = 'x'}) == 0)
    -- Drop rates still blend in; route nodes carry no respawn time (2.15.1).
    assert(T.Observed(113) and T.Observed(113).kills == 40)
    local base = ns.Routes.Evaluate(spot(113), P60H, {mode = 'ultimate', killsPerHour = 1000})
    ns.Routes.ClearCache()
    local mine = ns.Routes.Evaluate(spot(113), P60H, {mode = 'ultimate', killsPerHour = 1000, observed = true})
    assert(#base.order > 0 and #mine.order > 0)
    local flat = ns.RouteData.spawns[113]
    for _, n in ipairs(mine.order) do
        assert(n.baseRespawn == nil and n.respawn == nil, 'no respawn on route nodes')
    end
    -- A recording still keeps its kills (spawn points, times) for continuing.
    assert(type(Rec.Build) == 'function' and type(flat) == 'table')
    NgcFarmDB.observed = nil
end)

test('watch: bags full estimate, idle auto-pause and resume, auto-start, crowding', function()
    local W, S = ns.Watch, ns.Session
    W.ResetBags(); W.ResetCrowd()
    local free = {[0] = 10, 6, 0, 0, 4}
    C_Container = {GetContainerNumFreeSlots = function(bag) return free[bag], bag == 4 and 512 or 0 end}  -- bag 4: herb bag
    assert(W.FreeSlots() == 16, 'profession bags do not count')
    assert(W.Bags() == nil, 'bag space check is off by default')
    NgcFarmDB.bagCheck = true
    clock = 1000; S.Start(true); W.Activity(clock)
    W.SampleBags(1000); free[0] = 6; W.SampleBags(1300)            -- 4 slots in 5 min
    local b = W.Bags()
    assert(b.free == 12 and math.abs(b.perMinute - .8) < 1e-9 and math.abs(b.minutes - 15) < 1e-9 and not b.warn)
    free[0] = 2; free[1] = 0; W.SampleBags(1600)                    -- 2 left, 8 slots in 10 min
    b = W.Bags(); assert(b.warn and b.free == 2, 'warn near full')
    NgcFarmDB.bagCheck = nil
    -- Idle: 3 min without kills, loot or combat pauses and does not count the idle time.
    clock = 1600; W.Activity(1600)
    assert(not W.CheckIdle(1700))
    clock = 1790
    assert(W.CheckIdle(1790) and S.IsPaused() and S.Current().autoPaused)
    assert(math.abs(S.Current().minutes * 60 - 600) < 1e-6, 'idle 190 s taken off: ' .. S.Current().minutes * 60)
    clock = 2000; W.OnCombat(2000)
    assert(S.IsRunning() and not S.Current().autoPaused, 'combat resumes')
    NgcFarmDB.autoPause = false; W.Activity(0); assert(not W.CheckIdle(9999), 'off in Options')
    NgcFarmDB.autoPause = nil
    S.Finish()
    -- Auto-start: only when on and fighting inside the chosen farm.
    local r = ns.RouteData.routes[113]
    NgcFarmDB.mapSpot, NgcFarmDB.autoStart = 113, true
    ns.MapOverlay = {PlayerWorld = function() return r.x + 50, r.y, r.map end}
    W.OnCombat(); assert(S.IsRunning() and S.ActiveFarm() and S.ActiveFarm().key == 113, 'started in the farm: it is the active farm')
    S.Finish()
    assert(S.IsPassive(), 'Stop: passive tracking again')
    ns.MapOverlay.PlayerWorld = function() return r.x + 5000, r.y, r.map end
    W.OnCombat(); assert(S.IsPassive() and not S.ActiveFarm(), 'not outside it (passive goes on)')
    NgcFarmDB.autoStart = nil; ns.MapOverlay = nil
    -- Crowding: off by default (nothing tracked); on: other players' nameplates (last minute)
    -- and mobs tapped by others (5 min).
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
    -- Registering COMBAT_LOG_EVENT_UNFILTERED is blocked for addons on this client
    -- ("NgcFarm has been blocked from an action only available to the Blizzard UI").
    for _, name in ipairs({'Core.lua', 'Watch.lua', 'Tracker.lua', 'Recorder.lua', 'MobMarkers.lua', 'Leveling.lua', 'SessionHUD.lua', 'UI.lua', 'MapOverlay.lua', 'Routes.lua', 'Prices.lua'}) do
        assert(not read(name):find('COMBAT_LOG_EVENT', 1, true), name .. ' registers the combat log')
    end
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
