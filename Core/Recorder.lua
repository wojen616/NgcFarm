local _, ns = ...
-- EXPERIMENTAL: record your own farm (Options -> Experimental shows a Rec button
-- in the session window). While recording (and the session runs): every looted
-- mob (NPC id/name and where you stood, each corpse once - Skinning the same
-- corpse is not a second kill), your path, and the loot, coins and XP gained.
-- Stop saves a custom farm: spawn points (kills merged within SPAWN_MERGE yards),
-- kill rate, recorded gold/h and the gold/h the database loot tables predict
-- for the same mobs. The sample is graded gold / silver / bronze / poor by kills
-- and recorded time; the better the sample, the more the estimate trusts it.
local R = {MAX_KILLS = 1500, MAX_PATH = 600, PATH_STEP = 15, SAMPLE = 2, WARN_FARMS = 100, DUP_SECONDS = 60, DUP_YARDS = 8,
    SPAWN_MERGE = 15}
ns.Recorder = R
-- Sample grades: kills and recorded minutes both needed; weight = trust in the recording.
R.GRADES = {
    {key = 'gold', name = 'Gold', kills = 150, minutes = 45, weight = .85},
    {key = 'silver', name = 'Silver', kills = 75, minutes = 20, weight = .65},
    {key = 'bronze', name = 'Bronze', kills = 30, minutes = 10, weight = .45},
    {key = 'poor', name = 'Poor', kills = 0, minutes = 0, weight = .25},
}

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

-- New name for a stored farm (trimmed, at most 48 characters; empty: unchanged).
function R.Rename(id, name)
    if type(name) ~= 'string' then return nil end
    name = name:gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 48)
    for _, f in ipairs(store() or {}) do
        if f.id == id then
            if name ~= '' and name ~= f.name then f.name = name; changed() end
            return f
        end
    end
end

function R.Remove(id)
    local farms = store()
    for i, f in ipairs(farms or {}) do
        if f.id == id then table.remove(farms, i); changed(); return true end
    end
    return false
end

local function session() return ns.Session and ns.Session.Current and ns.Session.Current() end
-- The recording in progress (independent of the session table).
local current
function R.Current() return current end
function R.IsRecording() return current ~= nil end
local function running() return ns.Session and ns.Session.IsRunning and ns.Session.IsRunning() end
local function position() if ns.MapOverlay then return ns.MapOverlay.PlayerWorld() end end
local function zone()
    local fn = GetRealZoneText or GetZoneText
    local z = call(fn)
    return public(z) and type(z) == 'string' and z ~= '' and z or nil
end

function R:Begin() end   -- 2.3: recording starts with the Rec button, not with the session

local function copy(t) local out = {} for k, v in pairs(t or {}) do out[k] = v end return out end

-- Rec button: starts the session too when nothing is running.
function R:Start()
    if current or not R.Enabled() or not ns.Session then return false end
    local S = ns.Session
    if not S.IsRunning() then S.Start(not S.IsPaused()) end
    local s = session()
    if not s then return false end
    current = {kills = {}, path = {}, seen = {}, sightings = {}, sighted = {}, zone = zone(), seconds = 0, startedAt = call(time) or 0,
        itemsStart = copy(s.items), xpStart = s.xp or 0, copperStart = s.copper or 0, session = s}
    -- The session is now a custom farm: no chosen farm is attached to it.
    s.spot, s.mode = nil, 'custom'
    self:Sample()
    self:ScanPlates()
    if R.events then pcall(R.events.RegisterEvent, R.events, 'UNIT_HEALTH') end
    changed()
    R.RefreshViews()
    return true
end

function R.RefreshViews()
    if ns.MobMarkers then ns.MobMarkers:RefreshPlates() end
    if ns.UI and ns.UI.Refresh then ns.UI:Refresh() end   -- deselect / reselect the chosen farm
    if ns.MapOverlay then
        ns.MapOverlay:Refresh()
        if ns.MapOverlay.mini then ns.MapOverlay.mini.last = nil end
        ns.MapOverlay:UpdateMinimap(true)
    end
end

-- Stop saves the farm and ends the farming session as well (the recording is the
-- farm; History gets it as a custom session). keepSession: only the recording stops.
-- ask (your own Stop): the farm is not stored yet; a summary window asks to save it
-- (with an editable name) or discard it. Returns the farm (stored or draft).
function R:Stop(keepSession, ask)
    if not current then return nil end
    local s = current.session
    if ns.Session and ns.Session.UpdateXP then ns.Session.UpdateXP() end
    local summary = ask and ns.SessionHUD and ns.SessionHUD.ShowRecordSummary
    R.LearnRespawns(current.kills)        -- respawn timers are learned whether or not the farm is saved
    local farm
    if summary then farm = R.Build(current, s) else farm = self:Save(current, s) end
    current = nil
    if summary and farm then
        if R.events and type(R.events.UnregisterEvent) == 'function' then pcall(R.events.UnregisterEvent, R.events, 'UNIT_HEALTH') end
        changed()
        R.RefreshViews()
        local S = ns.Session
        if not keepSession and S and s == S.Current() and (S.IsRunning() or S.IsPaused()) then
            if SlashCmdList and SlashCmdList.NGCFARM then SlashCmdList.NGCFARM('stop') else S.Finish() end
        end
        ns.SessionHUD:ShowRecordSummary(farm)
        return farm
    end
    if summary and DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r: nothing was recorded (no kills, mobs nearby or loot) - no farm saved.')
    end
    if R.events and type(R.events.UnregisterEvent) == 'function' then pcall(R.events.UnregisterEvent, R.events, 'UNIT_HEALTH') end
    -- The saved farm becomes the chosen one (nothing saved: the previous choice returns).
    if farm and ns.UI and ns.UI.ShowRecorded then pcall(ns.UI.ShowRecorded, ns.UI, farm) end
    changed()
    R.RefreshViews()
    local S = ns.Session
    if not keepSession and S and s == S.Current() and (S.IsRunning() or S.IsPaused()) then
        if SlashCmdList and SlashCmdList.NGCFARM then SlashCmdList.NGCFARM('stop') else S.Finish() end
    end
    return farm
end

-- Map row of the recording in progress: rebuilt only when kills, sightings or the
-- map changed, and then at most every 2 seconds (spawn points and the map outline
-- are recomputed with it, which is costly on long recordings).
local live, liveAt
function R.LiveRow()
    if not current then return nil end
    local now = call(GetTime) or 0
    if live and live.rec == current then
        local same = live.killCount == #current.kills and live.sightingCount == #current.sightings and live.custom.map == current.map
        if same or (liveAt and now >= liveAt and now - liveAt < 2) then return live end
    end
    local first = current.kills[1] and current.kills[1].name
    live = {rec = current, mode = 'custom', spot = {id = 'rec', name = (type(first) == 'string' and first ~= '?' and first) or 'Recording', zone = current.zone or '?'},
        custom = {map = current.map, spawns = R.SpawnPoints(current.kills, current.sightings)},
        killCount = #current.kills, sightingCount = #current.sightings}
    liveAt = now
    return live
end

-- Recorded time only while the session runs.
function R:Tick(dt)
    if current and running() and session() == current.session then current.seconds = current.seconds + dt end
    if current and session() ~= current.session then self:Stop(true) end
end

function R:Sample()
    local rec = current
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

-- Spot names by NPC id (built once, again when the spot list changes size).
local spotNames, spotNamesCount
local function npcName(id)
    local spots = ns.Spots or {}
    if not spotNames or spotNamesCount ~= #spots then
        spotNames, spotNamesCount = {}, #spots
        for _, spot in ipairs(spots) do if spot.id ~= nil and spotNames[spot.id] == nil then spotNames[spot.id] = spot.name end end
    end
    local name = spotNames[id]
    if name ~= nil then return name end
    local npc = ns.RouteData and ns.RouteData.npcs and ns.RouteData.npcs[id]
    return npc and npc.name
end

-- Same corpse twice? With a readable GUID the GUID decides (each corpse once,
-- so Skinning it later is not a new kill). Without one (hidden by the client), a
-- kill of the same NPC within DUP_SECONDS and DUP_YARDS of the last one is the
-- same corpse.
function R:RecordKill(key, id, name, byGUID)
    local rec = current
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

-- Loot per mob (readable GUIDs only): what each corpse offered, each item of a corpse
-- counted once (re-opening it adds nothing), so removing a mob later takes exactly its loot.
function R:LootFrom(guid, npc, itemID, quantity, isCoins)
    local rec = current
    if not rec or not npc or not (itemID or isCoins) then return end
    rec.mobLoot = rec.mobLoot or {}
    rec.lootNpc = rec.lootNpc or {}
    rec.lootNpc[guid] = npc
    local key = guid .. ':' .. (isCoins and 'coins' or itemID)
    rec.mobLoot[key] = math.max(rec.mobLoot[key] or 0, quantity or 1)
end

-- {[npc] = {items = {[itemID] = n}, coins = copper}} from a recording's per-corpse loot.
function R.MobLoot(rec)
    local out = {}
    for key, n in pairs(rec.mobLoot or {}) do
        local guid, what = key:match('^(.*):([^:]+)$')
        local npc = guid and rec.lootNpc and rec.lootNpc[guid]
        if npc then
            local e = out[npc] or {items = {}, coins = 0}
            out[npc] = e
            if what == 'coins' then e.coins = e.coins + n
            else local id = tonumber(what); if id then e.items[id] = (e.items[id] or 0) + n end end
        end
    end
    return next(out) and out or nil
end

-- Corpses in the open loot window, by GUID; target as the fallback when GUIDs are hidden.
function R:OnLoot()
    if not (current and running()) then return end
    local M = ns.MobMarkers
    local found = false
    local count = call(GetNumLootItems) or 0
    for slot = 1, (public(count) and tonumber(count) or 0) do
        local sources = {call(GetLootSourceInfo, slot)}
        local link = call(GetLootSlotLink, slot)
        local itemID = public(link) and tonumber(tostring(link or ''):match('item:(%d+)')) or nil
        local coins = nil
        if not itemID and call(GetLootSlotType, slot) == 2 and ns.Tracker and ns.Tracker.ParseCoins then
            local text = select(2, call(GetLootSlotInfo, slot))
            coins = public(text) and type(text) == 'string' and ns.Tracker.ParseCoins(text) or nil
        end
        for i = 1, #sources, 2 do
            local guid = sources[i]
            if type(guid) == 'string' and public(guid) then
                found = true
                local id = M and M:NPCID(guid)
                if id then
                    local quantity = sources[i + 1]
                    self:LootFrom(guid, id, itemID, coins or (public(quantity) and tonumber(quantity)) or 1, coins ~= nil)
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
    if found or current.deathTracking then return end
    local name = call(UnitName, 'target')
    if not (public(name) and type(name) == 'string') or call(UnitIsDead, 'target') ~= true then return end
    local guid = call(UnitGUID, 'target')
    local readable = type(guid) == 'string' and public(guid)
    local id = M and ((readable and M:NPCID(guid)) or M:IDByName(name))
    local key = readable and guid or (name .. '@' .. tostring(call(GetTime) or 0))
    self:RecordKill(key, id, name, readable)
end

-- Every hostile mob whose nameplate shows up while recording is a sighting: it
-- marks a spawn near where you stood (nameplates reach about 40 yards), even if
-- you never kill it. Each GUID once; without a GUID, the same mob within 30 yd.
R.SIGHT_YARDS = 30
function R:Sight(unit)
    local rec = current
    if not rec or not running() or #rec.sightings >= R.MAX_KILLS then return false end
    if call(UnitIsPlayer, unit) == true then return false end
    local attack = call(UnitCanAttack, 'player', unit)
    if public(attack) and attack == false then return false end
    local M = ns.MobMarkers
    local id = M and M.UnitNPCID and M:UnitNPCID(unit)
    local name = call(UnitName, unit)
    if not public(name) or type(name) ~= 'string' then name = id and npcName(id) end
    if not id and not name then return false end
    local guid = call(UnitGUID, unit)
    local readable = type(guid) == 'string' and public(guid)
    if readable and rec.sighted[guid] then return false end
    local x, y, instance = position()
    if not x then return false end
    rec.map = rec.map or instance
    if instance ~= rec.map then return false end
    if not readable then
        for _, s in ipairs(rec.sightings) do
            if s.name == name and (s.x - x) ^ 2 + (s.y - y) ^ 2 <= R.SIGHT_YARDS ^ 2 then return false end
        end
    else rec.sighted[guid] = true end
    rec.sightings[#rec.sightings + 1] = {id = id or 0, name = name or '?', x = round(x), y = round(y)}
    return true
end

function R:ScanPlates()
    local api = C_NamePlate
    if not current or not api or type(api.GetNamePlates) ~= 'function' then return end
    for _, base in ipairs(call(api.GetNamePlates) or {}) do
        if base.namePlateUnitToken then self:Sight(base.namePlateUnitToken) end
    end
end

-- Kills from nameplates: a mob whose nameplate turns dead while it is tagged by
-- you (not tap-denied) is a kill, even without looting. (The combat log is off
-- limits to addons on this client: registering it is blocked.) Each GUID once;
-- with hidden GUIDs each nameplate death once. When this works, the hidden-GUID
-- loot fallback (which can merge two mobs killed close together) is skipped.
local deadPlates = {}
function R:CheckDeath(unit)
    local rec = current
    if not rec or not running() or deadPlates[unit] then return false end
    local dead = call(UnitIsDead, unit)
    if not public(dead) or dead ~= true then return false end
    deadPlates[unit] = true
    local denied = call(UnitIsTapDenied, unit)
    if public(denied) and denied == true then return false end
    if call(UnitIsPlayer, unit) == true then return false end
    if ns.Tracker and ns.Tracker.WasEngaged and not ns.Tracker.WasEngaged(unit) then return false end   -- only mobs you fought
    local M = ns.MobMarkers
    local id = M and M.UnitNPCID and M:UnitNPCID(unit)
    if not id then return false end
    local name = call(UnitName, unit)
    local guid = call(UnitGUID, unit)
    local readable = type(guid) == 'string' and public(guid)
    rec.deathTracking = true
    return self:RecordKill(readable and guid or ('dead:' .. unit .. ':' .. tostring(call(GetTime) or 0)), id,
        public(name) and type(name) == 'string' and name or npcName(id), true)
end
function R.ResetPlate(unit) deadPlates[unit] = nil end

-- Called when the session is archived (Stop, new session, reset, logout).
function R:Finish(s)
    if current and current.session == s then return self:Stop(true) end
end

function R.PathLength(path)
    local distance = 0
    for i = 2, #(path or {}) do
        local a, b = path[i - 1], path[i]
        distance = distance + math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
    end
    return math.floor(distance + .5)
end

function R.CompactKills(kills)
    local out = {}
    for i, k in ipairs(kills or {}) do out[i] = {id = k.id, name = k.name, x = k.x, y = k.y} end
    return out
end

-- Sightings per NPC: {id, name, count}.
function R.SeenNPCs(sightings)
    local byKey, list = {}, {}
    for _, s in ipairs(sightings or {}) do
        local key = s.id ~= 0 and s.id or s.name
        local n = byKey[key]
        if not n then n = {id = s.id, name = s.name, count = 0}; byKey[key] = n; list[#list + 1] = n end
        n.count = n.count + 1
    end
    table.sort(list, function(a, b) if a.count ~= b.count then return a.count > b.count end return tostring(a.name) < tostring(b.name) end)
    return list
end

-- Kills (and sightings) of the same NPC within SPAWN_MERGE yards are one spawn point.
function R.SpawnPoints(kills, sightings)
    local points = {}
    -- Points grouped per NPC (id and name): a kill or sighting is only compared with
    -- the points of its own NPC (same result and order as comparing with all of them).
    local byNpc = {}
    local merge = R.SPAWN_MERGE ^ 2
    local function add(k, sighting)
        if not k.x then return end
        local key = tostring(k.id) .. '' .. tostring(k.name)
        local group = byNpc[key]
        if not group then group = {}; byNpc[key] = group end
        local hit
        for _, p in ipairs(group) do
            if (p.x - k.x) ^ 2 + (p.y - k.y) ^ 2 <= merge then hit = p; break end
        end
        if hit then
            if sighting then hit.seen = (hit.seen or 0) + 1 else
                hit.kills = hit.kills + 1
                hit.x, hit.y = round((hit.x * (hit.kills - 1) + k.x) / hit.kills), round((hit.y * (hit.kills - 1) + k.y) / hit.kills)
            end
        else
            local p = {id = k.id, name = k.name, x = k.x, y = k.y, kills = sighting and 0 or 1, seen = sighting and 1 or nil}
            points[#points + 1] = p
            group[#group + 1] = p
        end
    end
    for _, k in ipairs(kills or {}) do add(k, false) end
    for _, k in ipairs(sightings or {}) do add(k, true) end
    return points
end

-- A custom farm is named after the first mob killed while recording ("Scorpid Hunter",
-- then "Scorpid Hunter 2" ...); without kills: zone and start time.
function R.FarmName(rec, farms, stamp)
    local first = rec.kills[1] and rec.kills[1].name
    if type(first) ~= 'string' or first == '' or first == '?' then
        return (rec.zone or 'Custom farm') .. ' ' .. tostring(stamp)
    end
    local taken = {}
    for _, f in ipairs(farms or {}) do taken[f.name] = true end
    local name, n = first, 1
    while taken[name] do n = n + 1; name = first .. ' ' .. n end
    return name
end

-- Respawns from a recording: consecutive kills of one NPC at the same spot (within
-- SPAWN_MERGE yards) give the time it took to come back. Returns the intervals learned.
function R.LearnRespawns(kills)
    local T = ns.Tracker
    if not (T and T.LearnRespawn) then return 0 end
    local byNpc = {}
    for _, k in ipairs(kills or {}) do
        if k.id and k.id ~= 0 and k.x and k.t then
            local list = byNpc[k.id] or {}; byNpc[k.id] = list; list[#list + 1] = k
        end
    end
    local learned = 0
    for npc, list in pairs(byNpc) do
        table.sort(list, function(a, b) return a.t < b.t end)
        for i = 2, #list do
            local b = list[i]
            for j = i - 1, 1, -1 do                                    -- the last earlier kill at this spot
                local a = list[j]
                if (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 <= R.SPAWN_MERGE ^ 2 then
                    if T.LearnRespawn(npc, b.t - a.t) then learned = learned + 1 end
                    break
                end
            end
        end
    end
    if learned > 0 and ns.Routes and ns.Routes.ClearCache then ns.Routes.ClearCache() end
    return learned
end

-- The farm a recording makes (not stored yet; R.Commit stores it). nil: nothing recorded.
function R.Build(rec, s)
    local hasItems = false
    local items = {}
    for id, n in pairs(s and s.items or {}) do
        local gained = n - (rec.itemsStart[id] or 0)
        if gained > 0 then items[id] = gained; hasItems = true end
    end
    if #rec.kills == 0 and #rec.sightings == 0 and not hasItems then return nil end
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
    local started = rec.startedAt or call(time) or 0
    local stamp = type(date) == 'function' and date('%d.%m %H:%M', started) or tostring(started)
    local farm = {name = R.FarmName(rec, farms, stamp), created = call(time) or 0, started = started,
        zone = rec.zone, map = rec.map, seconds = math.max(1, math.floor(rec.seconds + .5)),
        xp = math.max(0, (s and s.xp or 0) - rec.xpStart), coins = math.max(0, (s and s.copper or 0) - rec.copperStart),
        -- Kept compact for SavedVariables: kills (id, name, x, y) and spawn points; the
        -- path and the raw sightings are summarised (walked yards, sighting count).
        kills = R.CompactKills(rec.kills), walked = R.PathLength(rec.path), npcs = npcList, items = items, sightingCount = #rec.sightings,
        spawns = R.SpawnPoints(rec.kills, rec.sightings), seen = R.SeenNPCs(rec.sightings), mobLoot = R.MobLoot(rec)}
    return farm
end

-- Store a built farm under a new id (name: trimmed, at most 48 characters, never empty).
function R.Commit(farm, name)
    local farms = store()
    if type(farm) ~= 'table' or not farms then return nil end
    if type(name) == 'string' then
        name = name:gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 48)
        if name ~= '' then farm.name = name end
    end
    local id = (tonumber(NgcFarmDB.customNextID) or 1)
    NgcFarmDB.customNextID = id + 1
    farm.id = id
    farms[#farms + 1] = farm
    -- No limit and nothing deleted automatically: past WARN_FARMS only a reminder that every farm
    -- is loaded at login and /reload (delete the ones you do not need on the Custom tab).
    if #farms > R.WARN_FARMS and DEFAULT_CHAT_FRAME then
        local _, bytes = R.StoreStats()
        DEFAULT_CHAT_FRAME:AddMessage(('|cffd9a06bNgcFarm|r: %d custom farms saved (about %s). Many farms make login and /reload slower; delete the ones you do not need on the Custom tab.')
            :format(#farms, R.SizeText(bytes)))
    end
    return farm
end

-- Rough size of a value as SavedVariables writes it (keys, values, punctuation): an estimate for
-- the Options page, not an exact file size.
local function approxSize(v, depth)
    local t = type(v)
    if t == 'string' then return #v + 4 end
    if t ~= 'table' then return 8 end
    if depth > 10 then return 0 end
    local n = 4
    for k, x in pairs(v) do n = n + approxSize(k, depth + 1) + approxSize(x, depth + 1) + 6 end
    return n
end
function R.StoreStats()
    local farms = store() or {}
    local bytes = 0
    for _, farm in ipairs(farms) do bytes = bytes + approxSize(farm, 0) end
    return #farms, bytes
end
function R.SizeText(bytes)
    if bytes >= 1024 * 1024 then return ('%.1f MB'):format(bytes / (1024 * 1024)) end
    return ('%d KB'):format(math.max(1, math.floor(bytes / 1024 + .5)))
end

function R:Save(rec, s)
    return R.Commit(R.Build(rec, s))
end

-- Saving a farm from the summary window: store it, select it, redraw.
function R.SaveDraft(farm, name)
    local saved = R.Commit(farm, name)
    -- The recorded session is already in the history: give it the farm's name.
    local last = saved and ns.History and ns.History.List()[1]
    if last and last.mode == 'custom' and not last.spot then last.spot = saved.name end
    if saved and ns.UI and ns.UI.ShowRecorded then pcall(ns.UI.ShowRecorded, ns.UI, saved) end
    changed()
    R.RefreshViews()
    return saved
end

-- Take one mob out of a recorded farm (from the summary before saving or from the
-- Custom tab later): its kills, spawn points and sightings go, and its share of the
-- loot, coins and XP. Loot is shared by the database drop tables (an item goes to the
-- mobs that can drop it, in proportion to kills x expected drops); items no table
-- knows, coins and XP by kills. key: NPC id, or the name for unknown mobs.
local function npcKey(n) return n.id and n.id ~= 0 and n.id or n.name end
function R.RemoveNPC(farm, key)
    if type(farm) ~= 'table' or key == nil then return false end
    local kills = farm.kills or {}
    local total, removed = #kills, 0
    for _, k in ipairs(kills) do if npcKey(k) == key then removed = removed + 1 end end
    local listed = false
    for _, n in ipairs(farm.npcs or {}) do if npcKey(n) == key then listed = true end end
    for _, n in ipairs(farm.seen or {}) do if npcKey(n) == key then listed = true end end
    if removed == 0 and not listed then return false end
    local exact = type(farm.mobLoot) == 'table' and farm.mobLoot[key]
    if exact then
        -- Loot recorded per corpse: take exactly what this mob dropped.
        for itemID, n in pairs(exact.items or {}) do
            local left = (farm.items and farm.items[itemID] or 0) - n
            if farm.items then farm.items[itemID] = left >= .05 and left or nil end
        end
        farm.coins = math.max(0, (farm.coins or 0) - (exact.coins or 0))
        if total > 0 then farm.xp = math.floor((farm.xp or 0) * (1 - removed / total) + .5) end
        farm.mobLoot[key] = nil
    elseif removed > 0 and total > 0 then
        local counts = {}
        for _, k in ipairs(kills) do local kk = npcKey(k); counts[kk] = (counts[kk] or 0) + 1 end
        local drops = {}
        for kk in pairs(counts) do drops[kk] = ns.Routes and ns.Routes.NpcDrops and ns.Routes.NpcDrops(kk) or nil end
        for itemID, count in pairs(farm.items or {}) do
            local all, mine = 0, 0
            for kk, n in pairs(counts) do
                local w = n * (drops[kk] and drops[kk][itemID] or 0)
                all = all + w
                if kk == key then mine = w end
            end
            local share = all > 0 and mine / all or removed / total
            local left = math.floor(count * (1 - share) * 100 + .5) / 100
            farm.items[itemID] = left >= .05 and left or nil
        end
        local keep = 1 - removed / total
        farm.coins = math.floor((farm.coins or 0) * keep + .5)
        farm.xp = math.floor((farm.xp or 0) * keep + .5)
    end
    local function without(list)
        local out = {}
        for _, n in ipairs(list or {}) do if npcKey(n) ~= key then out[#out + 1] = n end end
        return out
    end
    for _, n in ipairs(farm.seen or {}) do
        if npcKey(n) == key then farm.sightingCount = math.max(0, (farm.sightingCount or 0) - (n.count or 0)) end
    end
    local name
    for _, list in ipairs({kills, farm.npcs or {}, farm.seen or {}}) do
        for _, n in ipairs(list) do if not name and npcKey(n) == key then name = n.name end end
    end
    farm.kills, farm.npcs, farm.seen, farm.spawns = without(farm.kills), without(farm.npcs), without(farm.seen), without(farm.spawns)
    farm.removedNPCs = farm.removedNPCs or {}
    farm.removedNPCs[#farm.removedNPCs + 1] = name or tostring(key)
    if farm.id then changed() end                              -- a stored farm: lists and map redraw
    return true
end

-- Export / import of custom farms as a text code to paste (guild, friends).
-- Format: "NGCF1:" + base64 of a small typed serialization; import rebuilds a clean
-- farm from known fields only (no code is ever run).
local B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local function b64encode(data)
    local out = {}
    for i = 1, #data, 3 do
        local a, b, c = data:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        local c1, c2, c3, c4 = math.floor(n / 262144) % 64, math.floor(n / 4096) % 64, math.floor(n / 64) % 64, n % 64
        out[#out + 1] = B64:sub(c1 + 1, c1 + 1) .. B64:sub(c2 + 1, c2 + 1) .. (b and B64:sub(c3 + 1, c3 + 1) or '=') .. (c and B64:sub(c4 + 1, c4 + 1) or '=')
    end
    return table.concat(out)
end
local function b64decode(text)
    text = text:gsub('[^%w%+/=]', '')
    local out = {}
    for i = 1, #text - 3, 4 do
        local n, pad = 0, 0
        for j = 0, 3 do
            local ch = text:sub(i + j, i + j)
            local v = ch == '=' and 0 or B64:find(ch, 1, true)
            if not v then return nil end
            if ch == '=' then pad = pad + 1 else v = v - 1 end
            n = n * 64 + v
        end
        local a, b, c = math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256
        out[#out + 1] = string.char(a) .. (pad < 2 and string.char(b) or '') .. (pad < 1 and string.char(c) or '')
    end
    return table.concat(out)
end
local function serialize(v, out)
    local t = type(v)
    if t == 'number' then out[#out + 1] = 'n' .. (v == math.floor(v) and string.format('%d', v) or string.format('%.6g', v)) .. ';'
    elseif t == 'string' then out[#out + 1] = 's' .. #v .. ':' .. v
    elseif t == 'boolean' then out[#out + 1] = v and 'T' or 'F'
    elseif t == 'table' then
        out[#out + 1] = '{'
        for k, x in pairs(v) do
            if (type(k) == 'number' or type(k) == 'string') and type(x) ~= 'function' then serialize(k, out); serialize(x, out) end
        end
        out[#out + 1] = '}'
    end
end
local function parse(text, pos, depth)
    if depth > 12 then return nil end
    local tag = text:sub(pos, pos)
    if tag == 'n' then
        local num, nextPos = text:match('^n([%-%d%.eE%+]+);()', pos)
        return tonumber(num), nextPos
    elseif tag == 's' then
        local len, start = text:match('^s(%d+):()', pos)
        len = tonumber(len)
        if not len or len > 200 then return nil end
        return text:sub(start, start + len - 1), start + len
    elseif tag == 'T' then return true, pos + 1
    elseif tag == 'F' then return false, pos + 1
    elseif tag == '{' then
        local tbl, count = {}, 0
        pos = pos + 1
        while text:sub(pos, pos) ~= '}' do
            if pos > #text then return nil end
            local k, v
            k, pos = parse(text, pos, depth + 1); if k == nil or not pos then return nil end
            v, pos = parse(text, pos, depth + 1); if v == nil or not pos then return nil end
            count = count + 1
            if count > 5000 then return nil end
            tbl[k] = v
        end
        return tbl, pos + 1
    end
    return nil
end

local EXPORT_FIELDS = {'name', 'zone', 'map', 'seconds', 'xp', 'coins', 'started', 'walked', 'sightingCount',
    'kills', 'npcs', 'items', 'spawns', 'seen', 'mobLoot', 'removedNPCs'}
function R.Export(farm)
    if type(farm) ~= 'table' then return nil end
    local copy = {}
    for _, k in ipairs(EXPORT_FIELDS) do copy[k] = farm[k] end
    local out = {}
    serialize(copy, out)
    return 'NGCF1:' .. b64encode(table.concat(out))
end

-- A clean farm from an imported table: only known fields with the right types.
local function num(v, lo, hi) return type(v) == 'number' and v == v and v >= lo and v <= hi and v or nil end
local function str(v) return type(v) == 'string' and v:sub(1, 48) or nil end
local function list(v, max, fn)
    local out = {}
    for i = 1, math.min(type(v) == 'table' and #v or 0, max) do
        local x = fn(v[i]); if x then out[#out + 1] = x end
    end
    return out
end
local function npcEntry(n)
    if type(n) ~= 'table' then return nil end
    return {id = num(n.id, 0, 1e7) or 0, name = str(n.name) or '?', count = num(n.count, 0, 1e5), x = num(n.x, -1e6, 1e6), y = num(n.y, -1e6, 1e6),
        kills = num(n.kills, 0, 1e5), seen = num(n.seen, 0, 1e5), sighting = n.sighting == true or nil}
end
function R.Import(text)
    if type(text) ~= 'string' then return nil, 'Paste a farm code.' end
    local body = text:match('NGCF1:([%w%+/=%s]+)')
    if not body then return nil, 'Not an NgcFarm farm code (it starts with NGCF1:).' end
    local raw = b64decode(body)
    local data = raw and parse(raw, 1, 0)
    if type(data) ~= 'table' or type(data.kills) ~= 'table' then return nil, 'The code is damaged or incomplete.' end
    local items = {}
    for id, n in pairs(type(data.items) == 'table' and data.items or {}) do
        if num(id, 1, 1e7) and num(n, 0, 1e6) then items[id] = n end
    end
    local mobLoot
    for key, e in pairs(type(data.mobLoot) == 'table' and data.mobLoot or {}) do
        if (num(key, 1, 1e7) or str(key)) and type(e) == 'table' then
            local its = {}
            for id, n in pairs(type(e.items) == 'table' and e.items or {}) do if num(id, 1, 1e7) and num(n, 0, 1e6) then its[id] = n end end
            mobLoot = mobLoot or {}
            mobLoot[key] = {items = its, coins = num(e.coins, 0, 1e9) or 0}
        end
    end
    local farm = {name = str(data.name) or 'Imported farm', zone = str(data.zone), map = num(data.map, 0, 1e5),
        seconds = num(data.seconds, 1, 1e7) or 60, xp = num(data.xp, 0, 1e9) or 0, coins = num(data.coins, 0, 1e10) or 0,
        started = num(data.started, 0, 4e9) or 0, created = call(time) or 0, walked = num(data.walked, 0, 1e8) or 0,
        sightingCount = num(data.sightingCount, 0, 1e6) or 0, imported = true,
        kills = list(data.kills, R.MAX_KILLS, npcEntry), npcs = list(data.npcs, 200, npcEntry), spawns = list(data.spawns, R.MAX_KILLS, npcEntry),
        seen = list(data.seen, 200, npcEntry), items = items, mobLoot = mobLoot,
        removedNPCs = list(data.removedNPCs, 50, str)}
    if #farm.kills == 0 and #farm.spawns == 0 then return nil, 'The code has no kills or spawn points.' end
    local taken = {}
    for _, f in ipairs(store() or {}) do taken[f.name] = true end
    local base, n = farm.name, 1
    while taken[farm.name] do n = n + 1; farm.name = base .. ' ' .. n end
    local saved = R.Commit(farm)
    if saved then changed() end
    return saved
end

-- Grade of a recording from its kills and recorded minutes.
function R.Grade(kills, seconds)
    local minutes = (seconds or 0) / 60
    for _, g in ipairs(R.GRADES) do
        if (kills or 0) >= g.kills and minutes >= g.minutes then return g end
    end
    return R.GRADES[#R.GRADES]
end
function R.GradeIcon(grade, size)
    return '|TInterface\\AddOns\\NgcFarm\\Media\\grade_' .. grade.key .. '.tga:' .. (size or 14) .. ':' .. (size or 14) .. '|t'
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
    local seenBy = {}
    for _, n in ipairs(farm.seen or {}) do seenBy[n.id ~= 0 and n.id or n.name] = n.count end
    local listed = {}
    for _, n in ipairs(farm.npcs or {}) do
        local key = n.id ~= 0 and n.id or n.name
        listed[key] = true
        row.members[#row.members + 1] = {id = n.id, name = n.name, locationCount = n.count, kills = n.count,
            seen = seenBy[key], spot = {id = n.id, name = n.name}}
    end
    -- Mobs that were around but not killed.
    for _, n in ipairs(farm.seen or {}) do
        local key = n.id ~= 0 and n.id or n.name
        if not listed[key] then
            row.members[#row.members + 1] = {id = n.id, name = n.name, locationCount = 0, kills = 0, seen = n.count,
                spot = {id = n.id, name = n.name}}
        end
    end
    row.seenCount = farm.sightingCount or #(farm.sightings or {})
    local distance = farm.walked or R.PathLength(farm.path)
    row.routeKills = #(farm.kills or {})
    row.killsPerHour = row.routeKills / hours
    row.xpPerHour = (farm.xp or 0) / hours
    row.distanceYards = distance
    row.cycleSeconds = farm.seconds
    row.coinsPerHour = (farm.coins or 0) / hours
    -- Recorded: loot at current prices (+ coins) per recorded hour.
    row.recordedPerHour = row.loot
    -- Model: the database loot tables of the same mobs, in the recorded kill mix,
    -- at the recorded kill rate (fills in for luck on short recordings).
    local valued, weighted = 0, 0
    for _, n in ipairs(farm.npcs or {}) do
        local v = n.id and n.id ~= 0 and ns.Routes and ns.Routes.NpcValue and ns.Routes.NpcValue(n.id, options)
        if v then valued = valued + n.count; weighted = weighted + v * n.count end
    end
    row.modelPerKill = valued > 0 and weighted / valued or nil
    row.modelPerHour = row.modelPerKill and row.modelPerKill * row.killsPerHour or nil
    -- Grade of the sample and the estimate that trusts it accordingly.
    row.grade = R.Grade(row.routeKills, farm.seconds)
    local w = row.grade.weight
    if valued < row.routeKills * .5 then w = 1 end            -- mostly unknown mobs: the recording only
    row.perHour = row.modelPerHour and (w * row.recordedPerHour + (1 - w) * row.modelPerHour) or row.recordedPerHour
    row.total, row.score = row.perHour, row.perHour
    row.spawnCount = #(farm.spawns or R.SpawnPoints(farm.kills))
    return row
end

local events = CreateFrame('Frame')
events:RegisterEvent('LOOT_OPENED')
events:RegisterEvent('NAME_PLATE_UNIT_ADDED')
events:RegisterEvent('NAME_PLATE_UNIT_REMOVED')
-- UNIT_HEALTH fires constantly: listened to only while recording (Start/Stop).
R.events = events
events:SetScript('OnEvent', function(_, event, unit)
    if event == 'LOOT_OPENED' then R:OnLoot()
    elseif event == 'NAME_PLATE_UNIT_ADDED' then R.ResetPlate(unit); if current then R:Sight(unit) end
    elseif event == 'NAME_PLATE_UNIT_REMOVED' then if current then R:CheckDeath(unit) end; R.ResetPlate(unit)
    elseif event == 'UNIT_HEALTH' then
        if current and type(unit) == 'string' and unit:find('^nameplate') then R:CheckDeath(unit) end
    end
end)
local elapsed = 0
events:SetScript('OnUpdate', function(_, dt)
    R:Tick(dt)
    elapsed = elapsed + dt
    if elapsed < R.SAMPLE then return end
    elapsed = 0
    R:Sample()
end)
