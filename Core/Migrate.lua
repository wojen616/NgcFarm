local _, ns = ...
-- 3.0: one kind of farm (your own, made by recording or from passive activity). This file moves the
-- saved data of 2.x to that model: versioned (NgcFarmDB.dataVersion), idempotent, never wiping.
--
--   1. snapshot   - NgcFarmDB.backup30 gets a copy of every part this migration changes or removes,
--                   once (a later run never overwrites it, and there is never a second copy). The
--                   game only writes SavedVariables files, so the snapshot lives in the same file
--                   (WTF\Account\...\SavedVariables\NgcFarm.lua), not in a file of its own.
--   2. archive    - a farm of the removed generator that was saved as the chosen / active farm
--                   (NgcFarmDB.mapSpot / activeFarm with an NPC id) becomes an entry of
--                   NgcFarmDB.archivedFarms: its mobs and zone, nothing modelled.
--   3. your farms - customFarms stay as they are (ids, names, locations, NPCs, items, kills, time,
--                   exclusions). A farm imported from someone else's code keeps its numbers in
--                   farm.legacy (not yours: never a sample or a drop chance) and starts its own
--                   sample at zero. A record that cannot be read goes to NgcFarmDB.brokenFarms with
--                   the reason (kept for recovery) instead of breaking the list.
--   4. history    - every entry gets itemValue = total - coins (Skins and Cloth were parts of the
--                   item value, never added on top); skinValue / clothValue stay as they were.
--   5. settings   - only the keys of removed features are taken out (they are in the snapshot).
-- Global K counts (NgcFarmCharDB.kills), the passive session, drop observations per NPC
-- (NgcFarmDB.observed, kept untouched as legacy data) and every other setting are not changed.
-- /ngc backup shows the snapshot; /ngc backup restore puts the 2.x data back (for a downgrade).
local M = {VERSION = 3, BACKUP = 'backup30', FARM_SCHEMA = 4}
ns.Migrate = M

-- Settings of removed features: the modes and lists of the generator, the Skinning / Tailoring
-- switches, the kill-rate and drop-rate models, the Record custom farms switch (recording is now
-- the way farms are made, always available).
M.REMOVED_KEYS = {'mode', 'listTab', 'killsPerHour', 'useMeasuredKPH', 'useObserved', 'useSkinning', 'useCloth',
    'showLocked', 'farmType', 'noSkinning', 'calibration', 'recording'}

local function stamp() local ok, t = pcall(time); return ok and type(t) == 'number' and t or 0 end
local function number(v) return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge end
local function deep(v, depth)
    if type(v) ~= 'table' then return v end
    depth = depth or 0
    if depth > 20 then return nil end
    local out = {}
    for k, x in pairs(v) do out[k] = deep(x, depth + 1) end
    return out
end
M.Copy = deep
local function customKey(key) return type(key) == 'string' and key:match('^c%d+$') ~= nil end
local function npcName(id)
    local names = ns.NpcNames
    return type(names) == 'table' and type(names[id]) == 'string' and names[id] or ('NPC ' .. tostring(id))
end

-- A fresh install: nothing of an older version in the table (the fee default is set before this).
local function fresh(db)
    for k in pairs(db) do if k ~= 'fee' and k ~= 'dataVersion' then return false end end
    return true
end

-- ------------------------------------------------------------------ archived (generator) farms
function M.Archive(db)
    if type(db.archivedFarms) ~= 'table' then db.archivedFarms = {} end
    return db.archivedFarms
end
local function archived(db, key)
    for _, e in ipairs(M.Archive(db)) do if type(e) == 'table' and e.key == key then return e end end
end
local function addArchive(db, key, name, ids, kind, at)
    if key == nil or archived(db, key) then return nil end
    local npcs, seen = {}, {}
    for _, id in ipairs(ids) do
        if type(id) == 'number' and id > 0 and not seen[id] then
            seen[id] = true
            npcs[#npcs + 1] = {id = id, name = npcName(id)}
        end
    end
    local nextID = (tonumber(db.archivedNextID) or 0) + 1
    db.archivedNextID = nextID
    local zones = ns.NpcZones
    local entry = {id = nextID, source = 'generator', key = key, kind = kind or (#npcs > 1 and 'area' or 'single'), name = type(name) == 'string' and name ~= '' and name
        or (type(key) == 'number' and npcName(key)) or tostring(key), zone = type(key) == 'number' and type(zones) == 'table' and zones[key] or nil,
        npcs = npcs, archivedAt = at, migrated = true}
    local list = M.Archive(db)
    list[#list + 1] = entry
    return entry
end

-- ------------------------------------------------------------------ your farms
-- Counters that are a farm's statistics (moved to farm.legacy for an imported farm).
M.LEGACY_FIELDS = {'killCount', 'seconds', 'coins', 'xp', 'items', 'drop', 'mobLoot', 'sessions', 'mergedSessions', 'walked', 'sightingCount'}

-- Problems that make a farm unusable (it is set aside); nil when it can be read.
local function broken(f)
    if type(f) ~= 'table' then return 'not a table' end
    if f.id ~= nil and not number(f.id) then return 'id is not a number' end
    for _, key in ipairs({'items', 'npcs', 'kills', 'spawns', 'seen', 'excluded', 'mobLoot', 'drop'}) do
        if f[key] ~= nil and type(f[key]) ~= 'table' then return key .. ' is not a table' end
    end
    for _, key in ipairs({'killCount', 'seconds', 'coins', 'xp'}) do
        if f[key] ~= nil and not number(f[key]) then return key .. ' is not a number' end
    end
    return nil
end
M.Broken = broken

-- Item counts that are not numbers are kept apart in the farm (farm.quarantine), not deleted.
local function cleanCounts(f, key)
    local t = f[key]
    if type(t) ~= 'table' then return 0 end
    local bad = 0
    for id, n in pairs(t) do
        if not number(tonumber(id)) or not number(n) then
            f.quarantine = f.quarantine or {}
            f.quarantine[key] = f.quarantine[key] or {}
            f.quarantine[key][id] = n
            t[id] = nil
            bad = bad + 1
        end
    end
    return bad
end

-- An imported farm: its numbers came with someone else's code. They stay in farm.legacy (shown,
-- never a sample or a drop chance); the farm's own counters start at zero. Kill positions, spawn
-- points, NPCs and the map stay: they define where the farm is.
function M.SetAsideImported(f, at)
    if type(f) ~= 'table' or f.imported ~= true or type(f.legacy) == 'table' then return false end
    local legacy = {source = 'import', at = at or stamp(), npcCounts = {}}
    for _, key in ipairs(M.LEGACY_FIELDS) do legacy[key] = f[key] end
    for _, n in ipairs(type(f.npcs) == 'table' and f.npcs or {}) do
        if type(n) == 'table' then
            legacy.npcCounts[#legacy.npcCounts + 1] = {id = n.id, name = n.name, count = n.count}
            n.count = 0
        end
    end
    f.legacy = legacy
    f.killCount, f.seconds, f.coins, f.xp, f.items = 0, 0, 0, 0, {}
    f.drop, f.mobLoot, f.sessions, f.mergedSessions = nil, nil, nil, nil
    f.walked, f.sightingCount = 0, 0
    return true
end

-- ------------------------------------------------------------------ history
function M.ItemValue(e)
    if type(e) ~= 'table' then return nil end
    if number(e.itemValue) then return e.itemValue end
    if number(e.total) and number(e.coins) and e.coins >= 0 and e.coins <= e.total then return e.total - e.coins end
    if number(e.lootValue) or number(e.skinValue) or number(e.clothValue) then
        return (number(e.lootValue) and e.lootValue or 0) + (number(e.skinValue) and e.skinValue or 0) + (number(e.clothValue) and e.clothValue or 0)
    end
    return number(e.total) and e.total or 0
end

-- ------------------------------------------------------------------ run
-- Returns a report {status = 'fresh' | 'current' | 'migrated', from, archived, imported, broken, history}.
function M.Run(db)
    if type(db) ~= 'table' then return nil end
    local version = tonumber(db.dataVersion)
    if version and version >= M.VERSION then return {status = 'current', from = version} end
    if fresh(db) then db.dataVersion = M.VERSION; return {status = 'fresh'} end
    local from = version or 2
    local at = stamp()
    local report = {status = 'migrated', from = from, archived = 0, imported = 0, broken = 0, history = 0}
    -- 1. snapshot, once.
    if type(db[M.BACKUP]) ~= 'table' then
        local keep = {}
        for _, key in ipairs(M.REMOVED_KEYS) do keep[key] = deep(db[key]) end
        keep.mapSpot, keep.activeFarm, keep.routeNPCs = deep(db.mapSpot), deep(db.activeFarm), deep(db.routeNPCs)
        local farms = {}
        for i, f in ipairs(type(db.customFarms) == 'table' and db.customFarms or {}) do
            if broken(f) or (type(f) == 'table' and f.imported == true and type(f.legacy) ~= 'table') then farms[#farms + 1] = {index = i, farm = deep(f)} end
        end
        keep.farms = farms
        db[M.BACKUP] = {v = 1, at = at, from = from, to = M.VERSION, data = keep}
    end
    -- 2. generator farms that were chosen or active.
    local active = db.activeFarm
    if type(active) == 'table' and active.key ~= nil and not customKey(active.key) then
        local ids = {}
        if type(active.key) == 'number' then ids[1] = active.key end
        for _, id in ipairs(type(active.npcs) == 'table' and active.npcs or {}) do ids[#ids + 1] = id end
        if addArchive(db, active.key, active.name, ids, nil, at) then report.archived = report.archived + 1 end
        db.activeFarm = nil
    elseif active ~= nil and type(active) ~= 'table' then db.activeFarm = nil end
    if db.mapSpot ~= nil and not customKey(db.mapSpot) then
        local key = db.mapSpot
        local ids = {}
        if type(key) == 'number' then ids[1] = key end
        if db.mode == 'ultimate' or db.mode == 'full' then
            for _, id in ipairs(type(db.routeNPCs) == 'table' and db.routeNPCs or {}) do ids[#ids + 1] = id end
        end
        if type(key) == 'number' and addArchive(db, key, nil, ids, nil, at) then report.archived = report.archived + 1 end
        db.mapSpot, db.routeNPCs = nil, nil
    end
    -- 3. your farms.
    if type(db.customFarms) == 'table' then
        -- In place (the same table): an unreadable record is moved out, everything else stays.
        local list = db.customFarms
        local count = 0
        for k in pairs(list) do if type(k) == 'number' and k >= 1 and k == math.floor(k) and k > count then count = k end end
        local keep = {}
        for i = 1, count do
            local f = list[i]
            local why = broken(f)
            if why then
                db.brokenFarms = type(db.brokenFarms) == 'table' and db.brokenFarms or {}
                db.brokenFarms[#db.brokenFarms + 1] = {at = at, reason = why, index = i, farm = f}
                report.broken = report.broken + 1
            else
                if cleanCounts(f, 'items') > 0 then f.issues = (f.issues or 0) + 1 end
                if type(f.name) ~= 'string' or f.name == '' then f.name = 'Farm ' .. tostring(f.id or i) end
                if M.SetAsideImported(f, at) then report.imported = report.imported + 1 end
                keep[#keep + 1] = f
            end
        end
        for i = 1, count do list[i] = keep[i] end
    elseif db.customFarms ~= nil then
        db.brokenFarms = type(db.brokenFarms) == 'table' and db.brokenFarms or {}
        db.brokenFarms[#db.brokenFarms + 1] = {at = at, reason = 'farm list is not a table', farm = db.customFarms}
        db.customFarms = nil
        report.broken = report.broken + 1
    end
    if type(db.recordDraft) == 'table' and broken(db.recordDraft) then
        db.brokenFarms = type(db.brokenFarms) == 'table' and db.brokenFarms or {}
        db.brokenFarms[#db.brokenFarms + 1] = {at = at, reason = 'unsaved recording: ' .. broken(db.recordDraft), farm = db.recordDraft}
        db.recordDraft = nil
        report.broken = report.broken + 1
    end
    -- 4. history: one item value (Skins and Cloth included once).
    for _, e in ipairs(type(db.history) == 'table' and db.history or {}) do
        if type(e) == 'table' and e.itemValue == nil then e.itemValue = M.ItemValue(e); report.history = report.history + 1 end
    end
    -- 5. settings of removed features.
    for _, key in ipairs(M.REMOVED_KEYS) do db[key] = nil end
    db.dataVersion, db.migratedAt = M.VERSION, at
    return report
end

-- /ngc backup restore: the 2.x data back from the snapshot (for going back to 2.24). The removed
-- settings and the chosen / active generator farm return, imported farms get their numbers back,
-- archive entries made by the migration (and not converted) go, and the data version is set back
-- so that 3.0 migrates again on the next load (the snapshot is kept, never written twice).
function M.Restore(db)
    if type(db) ~= 'table' or type(db[M.BACKUP]) ~= 'table' or type(db[M.BACKUP].data) ~= 'table' then return false, 'no snapshot' end
    local data = db[M.BACKUP].data
    for _, key in ipairs(M.REMOVED_KEYS) do if data[key] ~= nil then db[key] = deep(data[key]) end end
    if data.mapSpot ~= nil then db.mapSpot = deep(data.mapSpot) end
    if data.activeFarm ~= nil then db.activeFarm = deep(data.activeFarm) end
    if data.routeNPCs ~= nil then db.routeNPCs = deep(data.routeNPCs) end
    for _, f in ipairs(type(db.customFarms) == 'table' and db.customFarms or {}) do
        if type(f) == 'table' and type(f.legacy) == 'table' and f.legacy.source == 'import' then
            -- Added to what the farm collected since (nothing collected in 3.0 is lost either).
            local L, R = f.legacy, ns.Recorder
            for _, key in ipairs({'killCount', 'seconds', 'coins', 'xp', 'walked', 'sightingCount'}) do
                if number(L[key]) then f[key] = (number(f[key]) and f[key] or 0) + L[key] end
            end
            if type(L.items) == 'table' then
                f.items = type(f.items) == 'table' and f.items or {}
                for id, n in pairs(L.items) do if number(n) then f.items[id] = (f.items[id] or 0) + n end end
            end
            if L.drop ~= nil then f.drop = (f.drop and R and R.MergeDrop) and R.MergeDrop(L.drop, f.drop) or f.drop or deep(L.drop) end
            if L.mobLoot ~= nil and f.mobLoot == nil then f.mobLoot = deep(L.mobLoot) end
            if f.sessions == nil then f.sessions = L.sessions end
            if L.mergedSessions ~= nil then
                local merged = {}
                for _, id in ipairs(L.mergedSessions) do merged[#merged + 1] = id end
                for _, id in ipairs(f.mergedSessions or {}) do merged[#merged + 1] = id end
                f.mergedSessions = merged
            end
            local counts = {}
            for _, n in ipairs(f.legacy.npcCounts or {}) do counts[n.id ~= 0 and n.id or n.name] = n.count end
            for _, n in ipairs(f.npcs or {}) do
                local c = counts[n.id ~= 0 and n.id or n.name]
                if c then n.count = (n.count or 0) + c end
            end
            f.legacy = nil
        end
    end
    local list = M.Archive(db)
    for i = #list, 1, -1 do if type(list[i]) == 'table' and list[i].migrated then table.remove(list, i) end end
    db.dataVersion = 2
    return true
end

-- One line for /ngc backup.
function M.Describe(db)
    local b = type(db) == 'table' and db[M.BACKUP]
    if type(b) ~= 'table' then
        return 'No migration snapshot: this data was created by 3.0 or has nothing from 2.x to change.'
    end
    local farms = type(b.data) == 'table' and type(b.data.farms) == 'table' and #b.data.farms or 0
    local when = type(date) == 'function' and date('%d.%m.%Y %H:%M', b.at or 0) or tostring(b.at)
    return string.format('Migration snapshot from %s (data version %s -> %s): removed settings, the chosen farm and %d farm record%s. '
        .. 'Saved in NgcFarm.lua (NgcFarmDB.backup30). /ngc backup restore puts the 2.x data back for a downgrade.',
        when, tostring(b.from), tostring(b.to), farms, farms == 1 and '' or 's')
end
