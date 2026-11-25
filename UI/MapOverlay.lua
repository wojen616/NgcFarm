local _, ns = ...
-- Approximate farming area on the world map and the minimap (toggles in the
-- main window; the world map one is also in OpenMap's menu): a soft circle of
-- AREA_YARDS around every spawn point - no paths.
-- Extended Farm: every spawn of the mobs selected for the farm.
-- Single Mob:    every known spawn of the example NPC near the farming spot.
-- With OpenMap's stitched map, positions come from OpenMapAPI.CanvasFromWorldPos
-- (and the drawing sits above its art); otherwise from Blizzard's C_Map APIs.
-- Positions are Classic-baseline spawns, so this shows an area, not live mobs.
local O = {pins = {}, rings = {}, lines = {}, drawn = {pins = 0, lines = 0}}
ns.MapOverlay = O

local ANCHOR, OTHER = {1, .78, .25, .22}, {.45, .75, 1, .18}
local ANCHOR_EDGE, OTHER_EDGE = {1, .82, .3, .9}, {.5, .8, 1, .85}
local CIRCLE = 'Interface\\CHARACTERFRAME\\TempPortraitAlphaMask'
local RING = 'Interface\\AddOns\\NgcFarm\\Media\\ring.tga'
O.AREA_YARDS, O.MIN_YARDS, O.MAX_YARDS = 25, 5, 100        -- default radius around each spawn point

-- Circle radius in yards (Options -> Map drawing), saved in NgcFarmDB.areaYards.
function O.Radius()
    local r = type(NgcFarmDB) == 'table' and tonumber(NgcFarmDB.areaYards)
    if not r or r ~= r then return O.AREA_YARDS end
    return math.max(O.MIN_YARDS, math.min(O.MAX_YARDS, r))
end

function O:SetRadius(yards)
    yards = tonumber(yards)
    if type(NgcFarmDB) ~= 'table' or not yards or yards ~= yards then return false end
    NgcFarmDB.areaYards = math.floor(math.max(O.MIN_YARDS, math.min(O.MAX_YARDS, yards)) + .5)
    self:Refresh()
    self.mini.last = nil
    self:UpdateMinimap(true)
    return true
end

-- A filled round spot with a ring border (squares where textures are missing).
-- Texture, colour and size are set only when they change (the minimap redraws
-- up to 10 times a second while you move).
local function area(t, color, size, texture)
    texture = texture or CIRCLE
    if t._areaColor ~= color or t._areaTexture ~= texture then
        if type(t.SetVertexColor) == 'function' then
            t:SetTexture(texture); t:SetVertexColor(color[1], color[2], color[3], color[4])
        else t:SetColorTexture(color[1], color[2], color[3], color[4]) end
        t._areaColor, t._areaTexture = color, texture
    end
    if t._areaSize ~= size then t:SetSize(size, size); t._areaSize = size end
end

-- Style (Options -> Map drawing): 'outline' (default) - one connected outline
-- around all spawns of the farm - or 'circles' around every spawn.
function O.Style()
    return type(NgcFarmDB) == 'table' and NgcFarmDB.areaStyle == 'circles' and 'circles' or 'outline'
end

function O:SetStyle(style)
    if type(NgcFarmDB) ~= 'table' then return end
    NgcFarmDB.areaStyle = style == 'circles' and 'circles' or 'outline'
    self:Refresh()
    self.mini.last = nil
    self:UpdateMinimap(true)
end

local function cross(o, a, b) return (a[1] - o[1]) * (b[2] - o[2]) - (a[2] - o[2]) * (b[1] - o[1]) end

-- Convex hull (monotone chain) of {x, y} pairs.
local function hull(points)
    table.sort(points, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
    if #points < 3 then return points end
    local lower, upper = {}, {}
    for _, p in ipairs(points) do
        while #lower >= 2 and cross(lower[#lower - 1], lower[#lower], p) <= 0 do lower[#lower] = nil end
        lower[#lower + 1] = p
    end
    for i = #points, 1, -1 do
        local p = points[i]
        while #upper >= 2 and cross(upper[#upper - 1], upper[#upper], p) <= 0 do upper[#upper] = nil end
        upper[#upper + 1] = p
    end
    lower[#lower] = nil; upper[#upper] = nil
    for _, p in ipairs(upper) do lower[#lower + 1] = p end
    return lower
end

O.OUTLINE_SIDES = 12
-- The farm's outline (world yards): one connected shape around every spawn,
-- each spawn widened by the circle radius. Cached on the row per radius.
function O.Outlines(row, list, radius)
    local cache = row._outlines
    if cache and cache.radius == radius then return cache.polygons end
    local points, anchor = {}, false
    for _, p in ipairs(list) do
        if p.anchor then anchor = true end
        for k = 0, O.OUTLINE_SIDES - 1 do
            local a = k * 2 * math.pi / O.OUTLINE_SIDES
            points[#points + 1] = {p.x + radius * math.cos(a), p.y + radius * math.sin(a)}
        end
    end
    local poly = hull(points)
    poly.anchor, poly.count = anchor, #list
    local polygons = #list > 0 and {poly} or {}
    row._outlines = {radius = radius, polygons = polygons}
    return polygons
end

local function edge(owner, frame, index, ax, ay, bx, by, anchor, thickness, relative)
    if type(frame.CreateLine) ~= 'function' then return false end
    local l = owner.lines[index]
    if not l then l = frame:CreateLine(nil, 'OVERLAY'); owner.lines[index] = l end
    local c = anchor and ANCHOR_EDGE or OTHER_EDGE
    if l._edgeColor ~= c then l:SetColorTexture(c[1], c[2], c[3], c[4]); l._edgeColor = c end
    if l._edgeThickness ~= thickness then l:SetThickness(thickness); l._edgeThickness = thickness end
    l:SetStartPoint(relative, frame, ax, ay); l:SetEndPoint(relative, frame, bx, by); l:Show()
    return true
end

local function spawnArea(owner, frame, index, size, anchor, ...)
    local fill, ring = owner.pins[index], owner.rings[index]
    if not fill then fill = frame:CreateTexture(nil, 'ARTWORK'); owner.pins[index] = fill end
    if not ring then ring = frame:CreateTexture(nil, 'OVERLAY'); owner.rings[index] = ring end
    area(fill, anchor and ANCHOR or OTHER, size)
    area(ring, anchor and ANCHOR_EDGE or OTHER_EDGE, size, RING)
    fill:ClearAllPoints(); fill:SetPoint('CENTER', frame, ...); fill:Show()
    ring:ClearAllPoints(); ring:SetPoint('CENTER', frame, ...); ring:Show()
end

function O:IsEnabled()
    return type(NgcFarmDB) == 'table' and NgcFarmDB.mapOverlay == true
end

function O:SetEnabled(on)
    if type(NgcFarmDB) ~= 'table' then return end
    NgcFarmDB.mapOverlay = on and true or false
    self:Refresh()
end

function O:SetRow(row)
    self.row = row
    if type(NgcFarmDB) == 'table' then NgcFarmDB.mapSpot = row and row.spot and row.spot.id or nil end
    self:Refresh()
    if self.UpdateMinimap then self:UpdateMinimap(true) end
end

-- After /reload the main window may not have been opened yet: rebuild the last
-- selected spot from saved settings so the map still has something to draw.
function O:CurrentRow()
    -- Right-click preview from the farm list: shown until the world map closes.
    if self.previewRow then return self.previewRow end
    -- While recording: the recording so far (kills and sightings), never the chosen farm.
    local Rec = ns.Recorder
    if Rec and Rec.IsRecording() then
        local live = Rec.LiveRow and Rec.LiveRow()
        if live then return live end
        return nil
    end
    if self.row then return self.row end
    local db = NgcFarmDB
    if type(db) ~= 'table' or not db.mapSpot or not ns.Recommendations then return nil end
    if type(db.mapSpot) == 'string' and ns.Recorder then
        local farm = ns.Recorder.Get(tonumber(db.mapSpot:match('^c(%d+)$')))
        if farm then self.row = ns.Recorder.Evaluate(farm, {fee = db.fee}); return self.row end
        return nil
    end
    for _, spot in ipairs(ns.Spots or {}) do
        if spot.id == db.mapSpot then
            local profile = ns.Recommendations.Profile()
            local options = {fee = db.fee, killsPerHour = db.killsPerHour or 60, mode = db.mode}
            local ok, row
            if db.mode == 'ultimate' and ns.Routes then ok, row = pcall(ns.Routes.Evaluate, spot, profile, options)
            else ok, row = pcall(ns.Recommendations.Evaluate, spot, profile, options) end
            if ok then self.row = row; return row end
        end
    end
end

-- World-yard points for a ranked row; second value is the map instance (0/1).
function O.Points(row)
    if type(row) ~= 'table' then return nil end
    local cached = row._points
    if cached then return cached[1], cached[2], false, cached[3] end
    local list, instance, data = O.BuildPoints(row)
    if list then row._points = {list, instance, data} end
    return list, instance, false, data
end

function O.BuildPoints(row)
    local farm = row and row.custom
    if farm then
        -- Recorded farm: its spawn points (kills merged), or the kill locations of older recordings.
        local list, sx, sy = {}, 0, 0
        for _, k in ipairs(farm.spawns or farm.kills or {}) do
            if k.x then list[#list + 1] = {x = k.x, y = k.y, anchor = true}; sx, sy = sx + k.x, sy + k.y end
        end
        if #list == 0 or farm.map == nil then return nil end
        return list, farm.map, {x = sx / #list, y = sy / #list}
    end
    local spot = row and row.spot
    local data = spot and ns.RouteData and ns.RouteData.routes and ns.RouteData.routes[spot.id]
    if not data then return nil end
    local list = {}
    if row.mode == 'ultimate' and type(row.order) == 'table' then
        for _, n in ipairs(row.order) do list[#list + 1] = {x = data.x + n.x, y = data.y + n.y, anchor = n.npc == spot.id} end
        return list, data.map, data
    end
    for _, n in ipairs(ns.Routes and ns.Routes.Nodes(spot.id) or {}) do
        if n.npc == spot.id then list[#list + 1] = {x = data.x + n.x, y = data.y + n.y, anchor = true} end
    end
    return list, data.map, data
end

local function canvas()
    local map = _G.WorldMapFrame
    return map, map and map.ScrollContainer and map.ScrollContainer.Child
end

local function xy(v)
    if type(v) ~= 'table' then return nil end
    if type(v.GetXY) == 'function' then return v:GetXY() end
    return v.x, v.y
end

local function vector(a, b)
    if type(CreateVector2D) == 'function' then return CreateVector2D(a, b) end
    return {x = a, y = b}
end

-- World rectangle of a UI map from its corners (works without GetMapPosFromWorldPos).
local rects = {}
local function mapRect(mapID)
    if rects[mapID] then return rects[mapID] end
    local rect
    if C_Map and type(C_Map.GetWorldPosFromMapPos) == 'function' then
        local ok1, instance, topLeft = pcall(C_Map.GetWorldPosFromMapPos, mapID, vector(0, 0))
        local ok2, _, bottomRight = pcall(C_Map.GetWorldPosFromMapPos, mapID, vector(1, 1))
        local a1, b1 = xy(ok1 and topLeft); local a2, b2 = xy(ok2 and bottomRight)
        if a1 and a2 and a1 ~= a2 and b1 ~= b2 then rect = {instance = instance, a1 = a1, b1 = b1, a2 = a2, b2 = b2} end
    end
    rects[mapID] = rect -- only successful lookups are cached
    return rect
end

-- Raw normalized position for world (a, b) given as the vector's components.
local function project(instance, a, b, mapID, method)
    if method == 'api' then
        if not (C_Map and type(C_Map.GetMapPosFromWorldPos) == 'function') then return nil end
        local ok, _, pos = pcall(C_Map.GetMapPosFromWorldPos, instance, vector(a, b), mapID)
        if ok then return xy(pos) end
        return nil
    end
    local r = mapRect(mapID)
    if not r or (r.instance ~= nil and r.instance ~= instance) then return nil end
    -- Corners give (top, left) and (bottom, right) in the vector's components.
    return (r.b1 - b) / (r.b1 - r.b2), (r.a1 - a) / (r.a1 - r.a2)
end

local function inside(nx, ny)
    return type(nx) == 'number' and type(ny) == 'number' and nx >= 0 and nx <= 1 and ny >= 0 and ny <= 1
end

-- Spawn data uses (x = north, y = west). Clients differ in what the map API
-- expects, so try both methods and both axis orders and keep the one that puts
-- the most points on the displayed map.
function O.Converter(instance, list, mapID)
    local best, bestCount = nil, 0
    for _, method in ipairs({'api', 'corners'}) do
        for _, swap in ipairs({false, true}) do
            local count = 0
            for _, p in ipairs(list) do
                local a, b = p.x, p.y
                if swap then a, b = b, a end
                if inside(project(instance, a, b, mapID, method)) then count = count + 1 end
            end
            if count > bestCount then best, bestCount = {method = method, swap = swap}, count end
        end
    end
    return best, bestCount
end

local function toMap(instance, x, y, mapID, conv)
    if not conv then return nil end
    if conv.place then return conv.place(x, y) end
    local a, b = x, y
    if conv.swap then a, b = b, a end
    local nx, ny = project(instance, a, b, mapID, conv.method)
    if not inside(nx, ny) then return nil end
    return nx, ny
end

function O:HideAll()
    for _, t in ipairs(self.pins) do t:Hide() end
    for _, t in ipairs(self.rings) do t:Hide() end
    for _, l in ipairs(self.lines) do l:Hide() end
    self.drawn = {pins = 0, lines = 0}
end

local function pin(self, index, x, y, size, anchor)
    spawnArea(self, self.frame, index, size, anchor, 'TOPLEFT', x, -y)
end

local function openMap()
    local api = _G.OpenMapAPI
    if type(api) ~= 'table' or type(api.IsStitched) ~= 'function' or type(api.CanvasFromWorldPos) ~= 'function' then return nil end
    local ok, stitched = pcall(api.IsStitched)
    return ok and stitched and api or nil
end

function O:Refresh()
    self:HideAll()
    if not self:IsEnabled() and not self.previewRow then return end
    if not self.installed then self:Install() end
    local row = self:CurrentRow()
    if not row then return end
    local map, child = canvas()
    if not map or not child or not map:IsShown() or type(map.GetMapID) ~= 'function' then return end
    local mapID = map:GetMapID()
    local list, instance, _, data = O.Points(row)
    if not mapID or not list or #list == 0 then return end
    local om = openMap()
    local conv
    if om then
        -- OpenMap: canvas positions may run past the host map (the stitched view shows beyond it).
        conv = {method = 'openmap', place = function(x, y)
            local ok, cx, cy = pcall(om.CanvasFromWorldPos, instance, x, y)
            if ok and type(cx) == 'number' and type(cy) == 'number' and cx > -20 and cx < 21 and cy > -20 and cy < 21 then return cx, cy end
        end}
    else
        conv = O.Converter(instance, list, mapID)
    end
    self.converter = conv
    if not conv then return end
    if not self.frame then self.frame = CreateFrame('Frame', nil, child) end
    local f = self.frame
    if f:GetParent() ~= child then f:SetParent(child) end
    local level = child:GetFrameLevel() + 50
    if om and type(om.ArtTopLevel) == 'function' then
        local ok, top = pcall(om.ArtTopLevel)
        if ok and type(top) == 'number' then level = math.max(level, top + 10) end
    end
    f:ClearAllPoints(); f:SetAllPoints(child); f:SetFrameLevel(math.min(level, 9000)); f:Show()
    local w, h = child:GetWidth(), child:GetHeight()
    -- Circle size: AREA_YARDS converted to map pixels at the farm centre.
    local size = 5
    local ax, ay = toMap(instance, data.x, data.y, mapID, conv)
    local bx, by = toMap(instance, data.x + 100, data.y, mapID, conv)
    if ax and bx then
        local perYard = math.sqrt(((bx - ax) * w) ^ 2 + ((by - ay) * h) ^ 2) / 100
        size = math.max(8, 2 * O.Radius() * perYard)
    end
    if O.Style() == 'outline' then
        local lines = 0
        local thickness = math.max(1.5, w / 600)
        for _, poly in ipairs(O.Outlines(row, list, O.Radius())) do
            local pts = {}
            for i, p in ipairs(poly) do
                local nx, ny = toMap(instance, p[1], p[2], mapID, conv)
                pts[i] = nx and {nx * w, -ny * h} or false
            end
            for i = 1, #pts do
                local a, b = pts[i], pts[i % #pts + 1]
                if a and b and edge(self, f, lines + 1, a[1], a[2], b[1], b[2], poly.anchor, thickness, 'TOPLEFT') then lines = lines + 1 end
            end
        end
        self.drawn = {pins = 0, lines = lines}
        return
    end
    local pins = 0
    for _, p in ipairs(list) do
        local nx, ny = toMap(instance, p.x, p.y, mapID, conv)
        if nx then pins = pins + 1; pin(self, pins, nx * w, ny * h, size, p.anchor) end
    end
    self.drawn = {pins = pins, lines = 0}
end

-- OpenMap: redraw when its view moves or it switches maps, and offer the toggle in its menu.
function O:InstallOpenMap()
    local api = _G.OpenMapAPI
    if self.openMapInstalled or type(api) ~= 'table' then return end
    self.openMapInstalled = true
    if type(api.RegisterCallback) == 'function' then
        local redraw = function() O:Refresh() end
        pcall(api.RegisterCallback, O, 'OpenMap_ViewChanged', redraw)
        pcall(api.RegisterCallback, O, 'OpenMap_StitchedChanged', redraw)
    end
    if type(api.RegisterMenuToggle) == 'function' then
        pcall(api.RegisterMenuToggle, 'NgcFarm', {id = 'farmArea', label = 'NgcFarm: farm area',
            icon = 'Interface\\Icons\\INV_Misc_Pelt_Wolf_01', section = 'NgcFarm',
            get = function() return O:IsEnabled() end,
            set = function(on) O:SetEnabled(on); if ns.UI and ns.UI.panel and ns.UI.panel.map then ns.UI.panel.map:SetChecked(O:IsEnabled()) end end})
    end
end

function O:Install()
    self:InstallOpenMap()
    local map = _G.WorldMapFrame
    if self.installed or not map then return end
    self.installed = true
    local refresh = function() O:Refresh() end
    if type(hooksecurefunc) == 'function' and type(map.OnMapChanged) == 'function' then hooksecurefunc(map, 'OnMapChanged', refresh) end
    if type(map.HookScript) == 'function' then
        map:HookScript('OnShow', refresh)
        map:HookScript('OnHide', function() O.previewRow = nil; O:HideAll() end)
    end
end

-- UI map id of a zone by its name (zones of Kalimdor and the Eastern Kingdoms).
local zoneIDs
function O.ZoneMapID(name)
    if type(name) ~= 'string' or not (C_Map and type(C_Map.GetMapChildrenInfo) == 'function') then return nil end
    if not zoneIDs then
        zoneIDs = {}
        for _, continent in ipairs({1414, 1415}) do
            local ok, list = pcall(C_Map.GetMapChildrenInfo, continent, nil, true)
            for _, info in ipairs(ok and type(list) == 'table' and list or {}) do
                if type(info) == 'table' and info.name and info.mapID and (not zoneIDs[info.name] or info.mapType == 3) then
                    zoneIDs[info.name] = info.mapID
                end
            end
        end
    end
    return zoneIDs[name]
end

-- TomTom waypoint at the middle of a farm's spawns (zone map coordinates).
function O.WaypointTarget(row)
    local spot = type(row) == 'table' and row.spot
    local mapID = spot and O.ZoneMapID(spot.zone)
    if not mapID then return nil end
    local list, instance = O.Points(row)
    if list and #list > 0 then
        local sx, sy = 0, 0
        for _, p in ipairs(list) do sx, sy = sx + p.x, sy + p.y end
        local conv = O.Converter(instance, list, mapID)
        local nx, ny = toMap(instance, sx / #list, sy / #list, mapID, conv)
        if nx then return mapID, nx, ny end
    end
    if type(spot.x) == 'number' and spot.x > 0 and type(spot.y) == 'number' then return mapID, spot.x / 100, spot.y / 100 end
end
function O.TomTom() local t = _G.TomTom; return type(t) == 'table' and type(t.AddWaypoint) == 'function' and t or nil end
function O:Waypoint(row)
    local tt = O.TomTom()
    if not tt then return false, 'TomTom is not loaded.' end
    local mapID, x, y = O.WaypointTarget(row)
    if not mapID then return false, 'No map position for this farm.' end
    local ok = pcall(tt.AddWaypoint, tt, mapID, x, y, {title = 'NgcFarm: ' .. tostring(row.spot.name), persistent = false,
        minimap = true, world = true, from = 'NgcFarm'})
    return ok, ok and string.format('%.1f, %.1f', x * 100, y * 100) or 'TomTom refused the waypoint.'
end

-- Right-click on a farm in the list: open the world map at its zone and draw its
-- area (spawn circles / outline) without changing the chosen farm or the map setting.
function O:Preview(row)
    if type(row) ~= 'table' then return false end
    self.previewRow = row
    if not self.installed then self:Install() end
    local map = _G.WorldMapFrame
    local mapID = O.ZoneMapID(row.spot and row.spot.zone)
    if map then
        if not map:IsShown() then
            if type(ToggleWorldMap) == 'function' then pcall(ToggleWorldMap)
            elseif type(ShowUIPanel) == 'function' then pcall(ShowUIPanel, map)
            else map:Show() end
        end
        if mapID and type(map.SetMapID) == 'function' then pcall(map.SetMapID, map, mapID) end
    end
    self:Refresh()
    return true
end

--------------------------------------------------------------------------------
-- Minimap: the same points around the player, updated as you move.
-- Scale and rotation follow HereBeDragons-Pins (used by TomTom): minimap
-- diameter in yards per zoom level, C_Minimap.GetViewRadius when available.
--------------------------------------------------------------------------------
local MINIMAP_YARDS = {
    indoor = {[0] = 300, 240, 180, 120, 80, 50},
    outdoor = {[0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 6, 200, 133 + 1 / 3},
}
O.mini = {pins = {}, rings = {}, lines = {}, drawn = {pins = 0, lines = 0}}

function O:IsMinimapEnabled()
    return type(NgcFarmDB) == 'table' and NgcFarmDB.minimapRoute == true
end

function O:SetMinimapEnabled(on)
    if type(NgcFarmDB) ~= 'table' then return end
    NgcFarmDB.minimapRoute = on and true or false
    self.mini.last = nil
    self:UpdateMinimap(true)
end

local function secret(v) return type(issecretvalue) == 'function' and issecretvalue(v) end

-- Player position in spawn-data axes (x north, y west) and the map instance.
function O.PlayerWorld()
    if type(UnitPosition) ~= 'function' then return nil end
    local ok, x, y, _, instance = pcall(UnitPosition, 'player')
    if not ok or secret(x) or secret(y) or secret(instance) then return nil end
    if type(x) ~= 'number' or type(y) ~= 'number' or x ~= x or y ~= y or (x == 0 and y == 0) then return nil end
    return x, y, instance
end

local function minimapRadius(map)
    if C_Minimap and type(C_Minimap.GetViewRadius) == 'function' then
        local ok, r = pcall(C_Minimap.GetViewRadius)
        if ok and type(r) == 'number' and r > 0 then return r end
    end
    local zoom = type(map.GetZoom) == 'function' and map:GetZoom() or 0
    local outdoorZoom = type(GetCVar) == 'function' and tonumber(GetCVar('minimapZoom'))
    local kind = (outdoorZoom == nil or outdoorZoom == zoom) and 'outdoor' or 'indoor'
    return (MINIMAP_YARDS[kind][zoom] or MINIMAP_YARDS.outdoor[0]) / 2
end

local function hideMini(m)
    for _, t in ipairs(m.pins) do t:Hide() end
    for _, t in ipairs(m.rings) do t:Hide() end
    for _, l in ipairs(m.lines) do l:Hide() end
    m.drawn = {pins = 0, lines = 0}
end

function O:UpdateMinimap(force)
    local m = self.mini
    local map = _G.Minimap
    local row = self:IsMinimapEnabled() and map and map:IsShown() and self:CurrentRow()
    local px, py, instance
    if row then px, py, instance = O.PlayerWorld() end
    local list, routeInstance
    if px then list, routeInstance = O.Points(row) end
    if not list or routeInstance ~= instance then
        if m.drawn.pins > 0 or m.drawn.lines > 0 then hideMini(m) end
        m.last = nil
        return
    end
    local rotate = type(GetCVar) == 'function' and GetCVar('rotateMinimap') == '1'
    local facing = rotate and type(GetPlayerFacing) == 'function' and GetPlayerFacing() or 0
    if secret(facing) or type(facing) ~= 'number' then facing = 0 end
    local radius = minimapRadius(map)
    -- Redraw only after moving about a yard or turning a little (compared field by
    -- field: no key string or table is built 10 times a second).
    local kx, ky, kf, kw = math.floor(px + .5), math.floor(py + .5), math.floor(facing * 50 + .5), map:GetWidth()
    local k = m.key
    if not force and m.last and k and k[1] == kx and k[2] == ky and k[3] == kf and k[4] == radius and k[5] == kw and k[6] == row then return end
    if not k then k = {}; m.key = k end
    k[1], k[2], k[3], k[4], k[5], k[6] = kx, ky, kf, radius, kw, row
    m.last = (m.last or 0) + 1
    if not m.frame then m.frame = CreateFrame('Frame', nil, map) end
    local f = m.frame
    f:ClearAllPoints(); f:SetAllPoints(map); f:SetFrameLevel(map:GetFrameLevel() + 5); f:Show()
    local half = map:GetWidth() / 2
    local square = type(GetMinimapShape) == 'function' and GetMinimapShape() == 'SQUARE'
    local sin, cos = math.sin(facing), math.cos(facing)
    local size = math.max(6, 2 * O.Radius() / radius * half)
    local pins = 0
    if O.Style() == 'outline' then
        local lines = 0
        for _, l in ipairs(m.pins) do l:Hide() end
        for _, l in ipairs(m.rings) do l:Hide() end
        -- Reused buffers: minimap position of every outline corner and whether it is on the minimap.
        local xs, ys, on = m.xs or {}, m.ys or {}, m.on or {}
        m.xs, m.ys, m.on = xs, ys, on
        for _, poly in ipairs(O.Outlines(row, list, O.Radius())) do
            local n = #poly
            for i = 1, n do
                local p = poly[i]
                local dx, dy = py - p[2], px - p[1]
                if rotate then dx, dy = dx * cos - dy * sin, dx * sin + dy * cos end
                local nx, ny = dx / radius, dy / radius
                on[i] = (square and math.max(math.abs(nx), math.abs(ny)) <= 1 or (nx * nx + ny * ny) <= 1) and true or false
                xs[i], ys[i] = nx * half, -ny * half
            end
            for i = 1, n do
                local j = i % n + 1
                if on[i] and on[j] and edge(m, f, lines + 1, xs[i], ys[i], xs[j], ys[j], poly.anchor, 2, 'CENTER') then lines = lines + 1 end
            end
        end
        for i = lines + 1, #m.lines do m.lines[i]:Hide() end
        m.drawn = {pins = 0, lines = lines}
        return
    end
    for _, l in ipairs(m.lines) do l:Hide() end
    for _, p in ipairs(list) do
        -- Distances as in HereBeDragons: x along west, y along north, player minus point.
        local dx, dy = py - p.y, px - p.x
        if rotate then dx, dy = dx * cos - dy * sin, dx * sin + dy * cos end
        local nx, ny = dx / radius, dy / radius
        local within = square and math.max(math.abs(nx), math.abs(ny)) <= .95 or (nx * nx + ny * ny) <= .9
        if within then
            pins = pins + 1
            spawnArea(m, f, pins, size, p.anchor, 'CENTER', nx * half, -ny * half)
        end
    end
    for i = pins + 1, #m.pins do m.pins[i]:Hide(); if m.rings[i] then m.rings[i]:Hide() end end
    m.drawn = {pins = pins, lines = 0}
end

local miniTicker = CreateFrame('Frame')
local miniElapsed = 0
miniTicker:SetScript('OnUpdate', function(_, dt)
    miniElapsed = miniElapsed + dt
    if miniElapsed < .1 then return end
    miniElapsed = 0
    if O:IsMinimapEnabled() or O.mini.drawn.pins > 0 or O.mini.drawn.lines > 0 then O:UpdateMinimap(false) end
end)

--------------------------------------------------------------------------------
-- Respawn timers (Options -> Map, off by default): after a kill, the spawn point
-- counts down to the respawn on the world map and the minimap. The spawn is the
-- nearest database spawn of that NPC (within 60 yd of you); the timer is its Classic
-- respawn, or your recorded one when shorter (Tracker.ObservedRespawn).
--------------------------------------------------------------------------------
O.timers, O.TIMER_MAX, O.TIMER_YARDS = {}, 80, 60
function O.TimersOn() return type(NgcFarmDB) == 'table' and NgcFarmDB.respawnTimers == true end
function O:ClearTimers() O.timers = {}; O:DrawTimers(); O:DrawMiniTimers() end

-- Nearest database spawn of the NPC: x, y, respawn seconds.
function O.SpawnNear(npc, instance, x, y, yards)
    local flat = ns.RouteData and ns.RouteData.spawns and ns.RouteData.spawns[npc]
    if type(flat) ~= 'table' then return nil end
    local best, bx, by, br = (yards or O.TIMER_YARDS) ^ 2
    for i = 1, #flat - 3, 4 do
        if flat[i + 3] == instance then
            local d = (flat[i] - x) ^ 2 + (flat[i + 1] - y) ^ 2
            if d <= best then best, bx, by, br = d, flat[i], flat[i + 1], flat[i + 2] end
        end
    end
    return bx, by, br
end

function O:MarkKill(npc, t)
    if not O.TimersOn() or type(npc) ~= 'number' then return false end
    local px, py, instance = O.PlayerWorld()
    if not px then return false end
    local x, y, respawn = O.SpawnNear(npc, instance, px, py)
    local learned = ns.Tracker and ns.Tracker.ObservedRespawn and ns.Tracker.ObservedRespawn(npc)
    if learned and (not respawn or learned < respawn) then respawn = learned end
    if not respawn or respawn <= 0 then return false end
    x, y = x or px, y or py
    t = t or (type(GetTime) == 'function' and GetTime() or 0)
    for i = #O.timers, 1, -1 do                                   -- the same spawn again: restart
        local tm = O.timers[i]
        if tm.npc == npc and tm.map == instance and (tm.x - x) ^ 2 + (tm.y - y) ^ 2 <= 15 ^ 2 then table.remove(O.timers, i) end
    end
    O.timers[#O.timers + 1] = {npc = npc, map = instance, x = x, y = y, killedAt = t, respawn = respawn}
    while #O.timers > O.TIMER_MAX do table.remove(O.timers, 1) end
    O:DrawTimers(); O:DrawMiniTimers()
    return true
end

-- Timers still running: {timer, seconds left}; finished ones are dropped.
function O.ActiveTimers(t)
    t = t or (type(GetTime) == 'function' and GetTime() or 0)
    local out = {}
    for i = #O.timers, 1, -1 do
        local tm = O.timers[i]
        local left = tm.respawn - (t - tm.killedAt)
        if left <= 0 then table.remove(O.timers, i) else table.insert(out, 1, {tm, left}) end
    end
    return out
end
function O.TimerText(left)
    left = math.max(0, math.floor(left + .5))
    return string.format('%d:%02d', math.floor(left / 60), left % 60)
end

local function timerLabel(list, parent, index)
    local l = list[index]
    if not l then
        l = parent:CreateFontString(nil, 'OVERLAY', 'GameFontNormalSmall')
        if type(l.SetFont) == 'function' then l:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', 11, 'OUTLINE') end
        l:SetTextColor(1, .86, .45)
        list[index] = l
    end
    if l:GetParent() ~= parent and type(l.SetParent) == 'function' then l:SetParent(parent) end
    return l
end

O.timerLabels, O.miniTimerLabels = {}, {}
function O:DrawTimers()
    local active = O.TimersOn() and O.ActiveTimers() or {}
    local map, child = canvas()
    local shown = 0
    if #active > 0 and map and child and map:IsShown() and type(map.GetMapID) == 'function' then
        local mapID = map:GetMapID()
        local byMap = {}
        for _, a in ipairs(active) do
            local m = a[1].map
            byMap[m] = byMap[m] or {}
            table.insert(byMap[m], a)
        end
        if not self.timerFrame then self.timerFrame = CreateFrame('Frame', nil, child) end
        local f = self.timerFrame
        if f:GetParent() ~= child then f:SetParent(child) end
        f:ClearAllPoints(); f:SetAllPoints(child); f:SetFrameLevel(math.min(child:GetFrameLevel() + 60, 9000)); f:Show()
        local w, h = child:GetWidth(), child:GetHeight()
        local om = openMap()
        for instance, list in pairs(byMap) do
            local pts = {}
            for i, a in ipairs(list) do pts[i] = {x = a[1].x, y = a[1].y} end
            local conv = om and {place = function(x, y)
                local ok, cx, cy = pcall(om.CanvasFromWorldPos, instance, x, y)
                if ok and type(cx) == 'number' and type(cy) == 'number' then return cx, cy end
            end} or O.Converter(instance, pts, mapID)
            for _, a in ipairs(list) do
                local nx, ny = toMap(instance, a[1].x, a[1].y, mapID, conv)
                if nx then
                    shown = shown + 1
                    local l = timerLabel(O.timerLabels, f, shown)
                    l:ClearAllPoints(); l:SetPoint('CENTER', f, 'TOPLEFT', nx * w, -ny * h)
                    l:SetText(O.TimerText(a[2])); l:Show()
                end
            end
        end
    end
    for i = shown + 1, #O.timerLabels do O.timerLabels[i]:Hide() end
    O.drawnTimers = shown
    return shown
end

function O:DrawMiniTimers()
    local active = O.TimersOn() and O.ActiveTimers() or {}
    local map = _G.Minimap
    local shown = 0
    local px, py, instance
    if #active > 0 and map and map:IsShown() then px, py, instance = O.PlayerWorld() end
    if px then
        if not self.miniTimerFrame then self.miniTimerFrame = CreateFrame('Frame', nil, map) end
        local f = self.miniTimerFrame
        f:ClearAllPoints(); f:SetAllPoints(map); f:SetFrameLevel(map:GetFrameLevel() + 6); f:Show()
        local rotate = type(GetCVar) == 'function' and GetCVar('rotateMinimap') == '1'
        local facing = rotate and type(GetPlayerFacing) == 'function' and GetPlayerFacing() or 0
        if secret(facing) or type(facing) ~= 'number' then facing = 0 end
        local sin, cos = math.sin(facing), math.cos(facing)
        local radius, half = minimapRadius(map), map:GetWidth() / 2
        for _, a in ipairs(active) do
            local tm = a[1]
            if tm.map == instance then
                local dx, dy = py - tm.y, px - tm.x
                if rotate then dx, dy = dx * cos - dy * sin, dx * sin + dy * cos end
                local nx, ny = dx / radius, dy / radius
                if nx * nx + ny * ny <= .85 then
                    shown = shown + 1
                    local l = timerLabel(O.miniTimerLabels, f, shown)
                    l:ClearAllPoints(); l:SetPoint('CENTER', f, 'CENTER', nx * half, -ny * half)
                    l:SetText(O.TimerText(a[2])); l:Show()
                end
            end
        end
    end
    for i = shown + 1, #O.miniTimerLabels do O.miniTimerLabels[i]:Hide() end
    O.drawnMiniTimers = shown
    return shown
end

local timerTicker = CreateFrame('Frame')
local timerElapsed = 0
timerTicker:SetScript('OnUpdate', function(_, dt)
    timerElapsed = timerElapsed + (dt or 0)
    if timerElapsed < .5 then return end
    timerElapsed = 0
    if #O.timers > 0 or (O.drawnTimers or 0) > 0 or (O.drawnMiniTimers or 0) > 0 then O:DrawTimers(); O:DrawMiniTimers() end
end)
O._timerTicker = timerTicker

-- /ngc map: report each step so a missing drawing can be explained.
function O:Diagnose(out)
    local function yes(v) return v and 'yes' or 'NO' end
    local row = self:CurrentRow()
    out('Map overlay enabled: ' .. yes(self:IsEnabled()) .. ' (toggle "Show on world map" in the main window)')
    out('Spot: ' .. (row and (row.spot.name .. ' / ' .. tostring(row.mode or 'single')) or 'NONE - open the main window and pick a spot'))
    local map, child = canvas()
    out('WorldMapFrame: ' .. yes(map) .. ', open: ' .. yes(map and map:IsShown()) .. ', canvas: ' .. yes(child)
        .. ', hooks: ' .. yes(self.installed))
    local mapID = map and type(map.GetMapID) == 'function' and map:GetMapID()
    local info = mapID and C_Map and type(C_Map.GetMapInfo) == 'function' and C_Map.GetMapInfo(mapID)
    out('Displayed map: ' .. tostring(mapID) .. ' ' .. tostring(info and info.name or ''))
    local api = _G.OpenMapAPI
    local stitched = api and type(api.IsStitched) == 'function' and select(2, pcall(api.IsStitched))
    out('OpenMap: ' .. yes(api) .. ', stitched map: ' .. yes(stitched) .. ', art level: '
        .. tostring(api and type(api.ArtTopLevel) == 'function' and select(2, pcall(api.ArtTopLevel)) or '-')
        .. ', our level: ' .. tostring(self.frame and self.frame:GetFrameLevel() or '-'))
    out('APIs: GetMapPosFromWorldPos ' .. yes(C_Map and C_Map.GetMapPosFromWorldPos) .. ', GetWorldPosFromMapPos '
        .. yes(C_Map and C_Map.GetWorldPosFromMapPos) .. ', CreateVector2D ' .. yes(type(CreateVector2D) == 'function')
        .. ', circle texture ' .. yes(child and child.CreateTexture))
    local list, instance = O.Points(row)
    if list and mapID then
        for _, method in ipairs({'api', 'corners'}) do
            for _, swap in ipairs({false, true}) do
                local n = 0
                for _, p in ipairs(list) do
                    local a, b = p.x, p.y
                    if swap then a, b = b, a end
                    if inside(project(instance, a, b, mapID, method)) then n = n + 1 end
                end
                out(string.format('  %s%s: %d/%d points on this map', method, swap and ' (swapped axes)' or '', n, #list))
            end
        end
    end
    local py, px, _, pinst = nil, nil, nil, nil
    if type(UnitPosition) == 'function' then py, px, _, pinst = UnitPosition('player') end
    local best = C_Map and type(C_Map.GetBestMapForUnit) == 'function' and C_Map.GetBestMapForUnit('player')
    local mp = best and type(C_Map.GetPlayerMapPosition) == 'function' and C_Map.GetPlayerMapPosition(best, 'player')
    local mx, my = xy(mp)
    out(string.format('Player: world %s, %s (instance %s), map %s at %s, %s', tostring(py), tostring(px), tostring(pinst),
        tostring(best), mx and string.format('%.3f', mx) or '?', my and string.format('%.3f', my) or '?'))
    if py and best then
        local ax, ay = project(pinst, py, px, best, 'api')
        local bx, by = project(pinst, px, py, best, 'api')
        out(string.format('  api check: as returned %s, %s | swapped %s, %s',
            ax and string.format('%.3f', ax) or '-', ay and string.format('%.3f', ay) or '-',
            bx and string.format('%.3f', bx) or '-', by and string.format('%.3f', by) or '-'))
    end
    local wx, wy, winst = O.PlayerWorld()
    out('Minimap farm area: ' .. yes(self:IsMinimapEnabled()) .. ', player position readable: ' .. yes(wx)
        .. (wx and string.format(' (instance %s, farm on %s)', tostring(winst), tostring(select(2, O.Points(row)))) or ' (hidden in instances/combat on some clients)')
        .. ', drawn ' .. self.mini.drawn.pins .. ' spawn areas')
    if ns.MobMarkers and ns.MobMarkers.Describe then out(ns.MobMarkers:Describe()) end
    local conv = self.converter
    out('Last drawing: ' .. self.drawn.pins .. ' spawn areas, ' .. self.drawn.lines .. ' outline edges (' .. O.Style() .. ', ' .. O.Radius() .. ' yd), method '
        .. (conv and (conv.method .. (conv.swap and ' swapped' or '')) or 'none'))
end

local events = CreateFrame('Frame')
events:RegisterEvent('PLAYER_LOGIN')
events:RegisterEvent('ADDON_LOADED')
events:SetScript('OnEvent', function(_, event, name)
    if event == 'PLAYER_LOGIN' or name == 'Blizzard_WorldMap' or name == 'OpenMap' then O:Install() end
end)
