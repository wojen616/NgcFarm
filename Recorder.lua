local _, ns = ...
-- EXPERIMENTAL: record a custom farm during a session (Options -> Experimental).
-- While a recorded session runs: every looted mob (NPC id/name and where you
-- stood when looting it, each corpse once - Skinning the same corpse is not a
-- second kill) and your path every few seconds. Stop saves the farm with the
-- session's loot and XP to NgcFarmDB.customFarms.
local R = {MAX_KILLS = 600, MAX_PATH = 400, PATH_STEP = 15, SAMPLE = 2, MAX_FARMS = 50, DUP_SECONDS = 60, DUP_YARDS = 8}
ns.Recorder = R

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h end
end
local function public(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
local function round(v) return math.floor(v * 10 + .5) / 10 end

function R.Enabled() return type(NgcFarmDB) == 'table' and NgcFarmDB.recording == true end

local function store()
    if type(NgcFarmDB) ~= 'table' then return nil end
    if type(NgcFarmDB.customFarms) ~= 'table' then NgcFarmDB.customFarms = {} end
    return NgcFarmDB.customFarms
end

local listeners = {}
function R.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do pcall(fn) end end

function R.List()
    local farms, out = store() or {}, {}
    for i = #farms, 1, -1 do if type(farms[i]) == 'table' then out[#out + 1] = farms[i] end end
    return out
end

function R.Get(id)
    for _, f in ipairs(store() or {}) do if f.id == id then return f end end
end

function R.Remove(id)
    local farms = store()
    for i, f in ipairs(farms or {}) do
        if f.id == id then table.remove(farms, i); changed(); return true end
    end
    return false
end

local function session() return ns.Session and ns.Session.Current and ns.Session.Current() end
local function running() return ns.Session and ns.Session.IsRunning and ns.Session.IsRunning() end
local function position() if ns.MapOverlay then return ns.MapOverlay.PlayerWorld() end end
local function zone()
    local fn = GetRealZoneText or GetZoneText
    local z = call(fn)
    return public(z) and type(z) == 'string' and z ~= '' and z or nil
end

function R:Begin(s)
    if not s or not R.Enabled() then return end
    s.rec = {kills = {}, path = {}, seen = {}, zone = zone()}
    self:Sample(true)
end

function R:Sample()
    local s = session()
    local rec = s and s.rec
    if not rec or not running() then return end
    local x, y, instance = position()
    if not x then return end
    rec.map = rec.map or instance
    if instance ~= rec.map then return end
    local last = rec.path[#rec.path]
    if (not last or (x - last[1]) ^ 2 + (y - last[2]) ^ 2 >= R.PATH_STEP ^ 2) and #rec.path < R.MAX_PATH then
        rec.path[#rec.path + 1] = {round(x), round(y)}
    end
end

local function npcName(id)
    for _, spot in ipairs(ns.Spots or {}) do if spot.id == id then return spot.name end end
    local npc = ns.RouteData and ns.RouteData.npcs and ns.RouteData.npcs[id]
    return npc and npc.name
end

-- Same corpse twice? With a readable GUID the GUID decides (each corpse once,
-- so Skinning it later is not a new kill). Without one (hidden by the client), a
-- kill of the same NPC within DUP_SECONDS and DUP_YARDS of the last one is the
-- same corpse.
function R:RecordKill(key, id, name, byGUID)
    local s = session()
    local rec = s and s.rec
    if not rec or not running() or rec.seen[key] or #rec.kills >= R.MAX_KILLS then return false end
    local now = call(GetTime) or 0
    local x, y, instance = position()
    if x then rec.map = rec.map or instance end
    local onMap = x and instance == rec.map
    name = name or (id and npcName(id)) or '?'
    if not byGUID then
        for i = #rec.kills, math.max(1, #rec.kills - 30), -1 do
            local k = rec.kills[i]
            local same = (id and id ~= 0 and k.id == id) or k.name == name
            if same and now - (k.t or -math.huge) < R.DUP_SECONDS then
                local near = not (onMap and k.x) or (k.x - x) ^ 2 + (k.y - y) ^ 2 <= R.DUP_YARDS ^ 2
                if near then rec.seen[key] = true; return false end
            end
        end
    end
    rec.seen[key] = true
    rec.kills[#rec.kills + 1] = {id = id or 0, name = name, t = now,
        x = onMap and round(x) or nil, y = onMap and round(y) or nil}
    return true
end

-- Corpses in the open loot window, by GUID; target as the fallback when GUIDs are hidden.
function R:OnLoot()
    local s = session()
    if not (s and s.rec and running()) then return end
    local M = ns.MobMarkers
    local found = false
    local count = call(GetNumLootItems) or 0
    for slot = 1, (public(count) and tonumber(count) or 0) do
        local sources = {call(GetLootSourceInfo, slot)}
        for i = 1, #sources, 2 do
            local guid = sources[i]
            if type(guid) == 'string' and public(guid) then
                found = true
                local id = M and M:NPCID(guid)
                if id then
                    local name = npcName(id)
                    if not name then
                        local targetGUID = call(UnitGUID, 'target')
                        local targetName = call(UnitName, 'target')
                        if public(targetGUID) and targetGUID == guid and public(targetName) then name = targetName end
                    end
                    self:RecordKill(guid, id, name, true)
                end
            end
        end
    end
    if found then return end
    local name = call(UnitName, 'target')
    if not (public(name) and type(name) == 'string') or call(UnitIsDead, 'target') ~= true then return end
    local guid = call(UnitGUID, 'target')
    local readable = type(guid) == 'string' and public(guid)
    local id = M and ((readable and M:NPCID(guid)) or M:IDByName(name))
    local key = readable and guid or (name .. '@' .. tostring(call(GetTime) or 0))
    self:RecordKill(key, id, name, readable)
end

-- Called when the session is archived (Stop, new session, reset, logout).
function R:Finish(s, report)
    local rec = s and s.rec
    if not rec then return nil end
    s.rec = nil
    local hasItems = type(s.items) == 'table' and next(s.items) ~= nil
    if #rec.kills == 0 and not hasItems then return nil end
    local farms = store()
    if not farms then return nil end
    local npcs = {}
    for _, k in ipairs(rec.kills) do
        local key = k.id ~= 0 and k.id or k.name
        local n = npcs[key] or {id = k.id, name = k.name, count = 0}
        n.count = n.count + 1
        npcs[key] = n
    end
    local npcList = {}
    for _, n in pairs(npcs) do npcList[#npcList + 1] = n end
    table.sort(npcList, function(a, b) if a.count ~= b.count then return a.count > b.count end return tostring(a.name) < tostring(b.name) end)
    local items = {}
    for id, n in pairs(s.items or {}) do items[id] = n end
    local id = (tonumber(NgcFarmDB.customNextID) or 1)
    NgcFarmDB.customNextID = id + 1
    local started = s.startedAt or call(time) or 0
    local stamp = type(date) == 'function' and date('%d.%m %H:%M', started) or tostring(started)
    local farm = {id = id, name = (rec.zone or 'Custom farm') .. ' ' .. stamp, created = call(time) or 0, started = started,
        zone = rec.zone, map = rec.map, seconds = math.max(1, math.floor((report and report.elapsed or 0) + .5)),
        xp = report and report.xp or 0, kills = rec.kills, path = rec.path, npcs = npcList, items = items}
    farms[#farms + 1] = farm
    while #farms > R.MAX_FARMS do table.remove(farms, 1) end
    changed()
    return farm
end

-- A list/detail row for the UI, valued with current prices (loot per hour).
function R.Evaluate(farm, options)
    options = options or {}
    local hours = math.max(farm.seconds or 0, 60) / 3600
    local row = {custom = farm, mode = 'ultimate', eligible = true, members = {}, details = {},
        spot = {id = 'c' .. farm.id, name = farm.name, zone = farm.zone or '?', x = 0, y = 0},
        loot = 0, skin = 0, vendor = 0, auction = 0, missing = 0, stale = 0}
    for itemID, count in pairs(farm.items or {}) do
        local q = ns.Prices.Quote(itemID, 1, nil, options.fee or .05)
        local price = q and q.total
        if options.vendorOnly then price = q and q.vendorUnit end
        local route = options.vendorOnly and 'vendor' or q and q.route
        local perHour = count / hours
        local info = C_Item and C_Item.GetItemInfo or GetItemInfo
        local name, _, quality = call(info, itemID)
        local d = {item = {id = itemID, name = public(name) and name or ('Item ' .. itemID), quality = quality},
            section = 'loot', price = price, route = route, quote = q, expectedQuantity = perHour,
            stale = q and route == 'auction' and type(q.marketMeta) == 'table' and q.marketMeta.stale or false}
        if price then
            d.expected = price * perHour
            row.loot = row.loot + d.expected
            row[route] = (row[route] or 0) + d.expected
        else row.missing = row.missing + 1 end
        if d.stale then row.stale = row.stale + 1 end
        row.details[#row.details + 1] = d
    end
    table.sort(row.details, function(a, b)
        local ea, eb = a.expected or -1, b.expected or -1
        if ea ~= eb then return ea > eb end
        return a.item.id < b.item.id
    end)
    for _, n in ipairs(farm.npcs or {}) do
        row.members[#row.members + 1] = {id = n.id, name = n.name, locationCount = n.count, kills = n.count,
            spot = {id = n.id, name = n.name}}
    end
    local distance = 0
    for i = 2, #(farm.path or {}) do
        local a, b = farm.path[i - 1], farm.path[i]
        distance = distance + math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
    end
    row.total, row.perHour, row.score = row.loot, row.loot, row.loot
    row.routeKills = #(farm.kills or {})
    row.killsPerHour = row.routeKills / hours
    row.xpPerHour = (farm.xp or 0) / hours
    row.distanceYards = distance
    row.cycleSeconds = farm.seconds
    return row
end

local events = CreateFrame('Frame')
events:RegisterEvent('LOOT_OPENED')
events:SetScript('OnEvent', function() R:OnLoot() end)
local elapsed = 0
events:SetScript('OnUpdate', function(_, dt)
    elapsed = elapsed + dt
    if elapsed < R.SAMPLE then return end
    elapsed = 0
    R:Sample()
end)
