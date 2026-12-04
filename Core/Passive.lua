local _, ns = ...
-- 2.19: locations of the passive session (segments) and the farm snapshot made from one.
-- Nothing here listens to the game: the session's own handlers (Core.lua for chat loot, coins and
-- XP, Tracker.lua for kills and loot windows) call these functions while the passive session runs,
-- so every event is counted once, by the same rules as the session totals.
--
-- Kept apart:
--   the passive session        - its totals (session.kills, items, copper, xp ...), never cut by a
--                                location change or by trimming segments;
--   its segments               - one stay in one subzone each (session.segments, the newest
--                                MAX_SEGMENTS): map id + subzone, start / end, active seconds,
--                                kills per NPC, kill positions, loot windows per corpse (drop counts),
--                                items, coins and XP received there;
--   historical counts          - K: n per character (Kills.lua), drop data (NgcFarmDB.observed),
--                                history and calibration: never written here;
--   recording / active farm    - their own sessions; the passive session waits (suspended) meanwhile.
-- A segment is turned into a farm through a snapshot: a deep copy, so editing the summary
-- (mobs, items) or later events never change the other. The segment is frozen while its summary
-- is open and marked with the farm's id once saved, so it is never offered or saved twice.
local PS = {MAX_SEGMENTS = 12, MAX_KILL_POSITIONS = 200, RESTORE_SECONDS = 1800, MAX_LINKS = 600, EMPTY_CHECK = 1.5, SCHEMA = 1}
ns.Passive = PS

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end
local function public(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
local function now() return call(GetTime) or 0 end
local function stamp() return call(time) or 0 end
local function round(v) return math.floor(v * 10 + .5) / 10 end
local function text(v) return public(v) and type(v) == 'string' and v ~= '' and v or nil end
local function position() if ns.MapOverlay and ns.MapOverlay.PlayerWorld then return ns.MapOverlay.PlayerWorld() end end

-- ------------------------------------------------------------------ where you are
-- {uiMap, subzone, zone, instance, key}. The key is the zone map id and the subzone, never the
-- zone name alone; without a subzone name the map itself is the location (explicit fallback).
-- nil while no map id can be read (loading screen): the current segment is kept.
function PS.Location()
    local map = C_Map and call(C_Map.GetBestMapForUnit, 'player')
    if not (public(map) and type(map) == 'number' and map > 0) then return nil end
    local _, _, instance = position()
    local sub = text(call(GetSubZoneText))
    local zone = text(call(GetRealZoneText)) or text(call(GetZoneText))
    if sub and sub == zone then sub = nil end
    return {uiMap = map, subzone = sub, zone = zone, instance = public(instance) and instance or nil, key = map .. ':' .. (sub or '')}
end

-- "Goldshire, Elwynn Forest" / "Elwynn Forest" / "Unknown location".
function PS.Label(g)
    if type(g) ~= 'table' then return 'Unknown location' end
    if g.subzone and g.zone then return g.subzone .. ', ' .. g.zone end
    return g.subzone or g.zone or 'Unknown location'
end

-- ------------------------------------------------------------------ segments
local function list(s) if type(s.segments) ~= 'table' then s.segments = {} end return s.segments end
function PS.Find(s, id)
    if type(s) ~= 'table' or id == nil then return nil end
    for _, g in ipairs(s.segments or {}) do if g.id == id then return g end end
end
function PS.Current(s) return type(s) == 'table' and s.curSeg and PS.Find(s, s.curSeg) or nil end
function PS.Kills(g)
    local n = 0
    for _, k in pairs(type(g) == 'table' and g.npcKills or {}) do n = n + k end
    return n
end
-- Active seconds: counted while the session runs (auto-pause takes its idle time off).
function PS.Seconds(g) return (g.seconds or 0) + (g.runFrom and math.max(0, now() - g.runFrom) or 0) end
local function accrue(g)
    if g and g.runFrom then g.seconds = (g.seconds or 0) + math.max(0, now() - g.runFrom); g.runFrom = nil end
end
local function running(s) return s.minutes == nil and not s.finished and not s.suspended end
local function hasData(g)
    return PS.Kills(g) > 0 or next(g.items or {}) ~= nil or (g.copper or 0) > 0 or (g.xp or 0) > 0
        or g.frozen ~= nil or g.savedAs ~= nil or next(g.mobLoot or {}) ~= nil
end
local function newDrop() return {loot = {obs = {}, empty = {}, hits = {}}, skin = {obs = {}, hits = {}}, group = 0, hidden = 0} end

-- Only the newest MAX_SEGMENTS are kept: the oldest without kills go first, then the oldest.
-- The current one and one with an open summary are never dropped. Session totals stay as they are.
function PS.Trim(s)
    local segs = list(s)
    while #segs > PS.MAX_SEGMENTS do
        local pick
        for i, g in ipairs(segs) do if g.id ~= s.curSeg and not g.frozen and PS.Kills(g) == 0 then pick = i; break end end
        if not pick then for i, g in ipairs(segs) do if g.id ~= s.curSeg and not g.frozen then pick = i; break end end end
        if not pick then break end
        table.remove(segs, pick)
    end
end

function PS.Open(s, loc)
    s.segSeq = (s.segSeq or 0) + 1
    local g = {id = tostring(s.id) .. '/' .. s.segSeq, uiMap = loc.uiMap, instance = loc.instance, zone = loc.zone, subzone = loc.subzone,
        key = loc.key, startedAt = stamp(), seconds = 0, kills = 0, npcKills = {}, names = {}, killList = {}, items = {}, copper = 0, xp = 0,
        mobLoot = {}, drop = newDrop()}
    if running(s) then g.runFrom = now() end
    local segs = list(s)
    segs[#segs + 1] = g
    s.curSeg = g.id
    PS.Trim(s)
    return g
end

-- The current segment ends (its time is counted up to now). One with nothing in it is not kept.
function PS.Close(s)
    local g = PS.Current(s)
    s.curSeg = nil
    if not g then return nil end
    accrue(g)
    g.endedAt = stamp()
    if not hasData(g) then
        for i, x in ipairs(s.segments) do if x == g then table.remove(s.segments, i); break end end
        return nil
    end
    return g
end

-- Called on zone events, when the passive session (re)starts and before counting anything.
-- The same location again, a moment without a subzone name on the same map, or no map at all
-- (loading screen) keep the current segment; anything else closes it and opens the next one.
-- Coming back to a place is a new segment (visits are not merged), except right after a
-- /reload in the same place (s.lastSeg, see Unpack): that stay goes on.
function PS.Update(s, loc)
    if not (type(s) == 'table' and s.passive and not s.finished and not s.suspended) then return nil end
    loc = loc or PS.Location()
    local g = PS.Current(s)
    if not loc then return g end
    if g and g.key == loc.key then return g end
    if g and loc.subzone == nil and g.uiMap == loc.uiMap then return g end
    if not g and s.lastSeg then
        local last = PS.Find(s, s.lastSeg)
        s.lastSeg = nil
        if last and last.key == loc.key and not last.frozen and not last.savedAs then
            last.endedAt = nil
            s.curSeg = last.id
            if running(s) then last.runFrom = now() end
            return last
        end
    end
    PS.Close(s)
    return PS.Open(s, loc)
end

-- A segment to count into: the current one, or a new one (no map id at all: the zone name as the
-- last resort, so nothing is lost).
function PS.Ensure(s)
    if not (type(s) == 'table' and s.passive and not s.finished and not s.suspended) then return nil end
    local g = PS.Update(s) or PS.Current(s)
    if g then return g end
    local zone = text(call(GetRealZoneText)) or text(call(GetZoneText))
    local _, _, instance = position()
    return PS.Open(s, {zone = zone, instance = instance, key = '?:' .. (zone or '?')})
end

function PS.Pause(s) accrue(PS.Current(s)) end
function PS.Resume(s)
    local g = PS.Current(s)
    if g and not g.runFrom and running(s) then g.runFrom = now() end
end
-- Auto-pause: the idle minutes come off the newest segments (they are the end of the running time).
function PS.TakeIdle(s, idle)
    if type(s) ~= 'table' or type(idle) ~= 'number' or idle <= 0 then return end
    local segs = s.segments or {}
    for i = #segs, 1, -1 do
        if idle <= 0 then break end
        local g = segs[i]
        accrue(g)
        local cut = math.min(g.seconds or 0, idle)
        g.seconds, idle = (g.seconds or 0) - cut, idle - cut
    end
end

-- ------------------------------------------------------------------ counting (from the session's handlers)
-- Corpse GUID -> segment id where its kill was counted (bounded): its loot window belongs there.
local links, linkOrder = {}, {}
local function link(guid, id)
    if links[guid] == nil then linkOrder[#linkOrder + 1] = guid end
    links[guid] = id
    if #linkOrder <= PS.MAX_LINKS then return end
    local keep, kept = {}, {}
    for i = #linkOrder - math.floor(PS.MAX_LINKS / 2) + 1, #linkOrder do keep[#keep + 1] = linkOrder[i] end
    for _, g in ipairs(keep) do kept[g] = links[g] end
    links, linkOrder = kept, keep
end
-- Corpses already observed (GUID .. ':l' loot / ':s' Skinning) and those confirmed empty, both
-- bounded like the Tracker's GUID lists (Tracker.Remember).
local observed, empties = {}, {}
local function remember(set, key)
    local T = ns.Tracker
    if T and T.Remember then T.Remember(set, key, now()) else set[key] = now() end
end
local function seen(key)
    if observed[key] then return 'done' end
    if empties[key] then return 'empty' end
end
local function mark(key, value)
    if value == 'empty' then remember(empties, key) else remember(observed, key); empties[key] = nil end
end

-- A kill of yours (by NPC id; hidden GUIDs cannot be placed and only count in the session total).
function PS.Kill(s, guid, npc, name)
    if not (type(s) == 'table' and s.passive) or type(npc) ~= 'number' then return nil end
    local g = PS.Ensure(s)
    if not g then return nil end
    g.kills = (g.kills or 0) + 1
    g.npcKills[npc] = (g.npcKills[npc] or 0) + 1
    name = text(name)
    if name and not g.names[npc] then g.names[npc] = name end
    if #g.killList < PS.MAX_KILL_POSITIONS then
        local x, y, instance = position()
        if x and g.instance == nil then g.instance = instance end
        local on = x and instance == g.instance
        g.killList[#g.killList + 1] = {id = npc, x = on and round(x) or nil, y = on and round(y) or nil}
    end
    if type(guid) == 'string' then link(guid, g.id) end
    return g
end

-- The segment a corpse belongs to: where its kill was counted. A corpse of another session (a
-- reset, a /reload), or of a location whose summary is open or that was saved, belongs nowhere:
-- its items stay received (session, segment items) without a source, nothing is guessed.
local function home(s, guid)
    local id = links[guid]
    if id == nil then return PS.Ensure(s) end
    local g = PS.Find(s, id)
    if not g or g.frozen or g.savedAs then return nil end
    return g
end

-- One loot window of a corpse: kind 'loot' (alone), 'group' (in a group: received, not an
-- observation) or 'skin' (Skinning). Each corpse once per kind; items = {[itemID] = pieces}.
function PS.Observe(s, guid, npc, items, coins, kind)
    if not (type(s) == 'table' and s.passive and not s.finished) or type(guid) ~= 'string' or type(npc) ~= 'number' then return false end
    local key = guid .. (kind == 'skin' and ':s' or ':l')
    local prior = seen(key)
    if prior and prior ~= 'empty' then return false end
    local g = home(s, guid)
    mark(key, true)
    if not g then return false end
    local d = g.drop
    if kind == 'group' then d.group = (d.group or 0) + 1
    else
        local section = kind == 'skin' and d.skin or d.loot
        if prior == 'empty' then
            d.loot.empty[npc] = math.max(0, (d.loot.empty[npc] or 0) - 1)
            if d.loot.empty[npc] == 0 then d.loot.empty[npc] = nil end
        else section.obs[npc] = (section.obs[npc] or 0) + 1 end
        local hits = section.hits[npc] or {}
        for id, n in pairs(items or {}) do
            local h = hits[id] or {0, 0}
            h[1], h[2] = h[1] + 1, h[2] + n
            hits[id] = h
        end
        if next(hits) then section.hits[npc] = hits end
    end
    local e = g.mobLoot[npc] or {items = {}, coins = 0}
    for id, n in pairs(items or {}) do e.items[id] = (e.items[id] or 0) + n end
    if kind ~= 'skin' then e.coins = e.coins + (coins or 0) end
    if next(e.items) or e.coins > 0 then g.mobLoot[npc] = e end
    if not g.names[npc] then g.names[npc] = PS.NPCName(npc) end
    return true
end

-- A kill seen dying (alone) that the client says has nothing to loot: an observation with no
-- items, checked a moment later (Tracker). Only if the same session and location still take it:
-- a reset in between, or an open summary, leaves it out. Looting it later makes it a normal one.
function PS.Empty(s, guid, npc, segID)
    local S = ns.Session
    if not (S and S.Current and S.Current() == s and S.IsPassive and S.IsPassive()) or type(guid) ~= 'string' then return false end
    if seen(guid .. ':l') or type(CanLootUnit) ~= 'function' then return false end
    local g = PS.Find(s, segID)
    if not g or g.frozen or g.savedAs then return false end
    local ok, loot = pcall(CanLootUnit, guid)
    if not ok or not public(loot) or loot ~= false then return false end
    g.drop.loot.obs[npc] = (g.drop.loot.obs[npc] or 0) + 1
    g.drop.loot.empty[npc] = (g.drop.loot.empty[npc] or 0) + 1
    mark(guid .. ':l', 'empty')
    return true
end
function PS.SegmentOf(guid) return links[guid] end

function PS.Hidden(s) local g = PS.Ensure(s); if g then g.drop.hidden = (g.drop.hidden or 0) + 1 end end
function PS.Received(s, id, n) local g = PS.Ensure(s); if g then g.items[id] = (g.items[id] or 0) + n end end
function PS.Money(s, copper) local g = PS.Ensure(s); if g then g.copper = (g.copper or 0) + copper end end
function PS.XP(s, n) local g = PS.Ensure(s); if g then g.xp = (g.xp or 0) + n end end

-- ------------------------------------------------------------------ Save recent location
-- The newest segment with kills of known NPCs that is not saved and has no open summary: the
-- current one when it has kills, otherwise the last finished one with kills.
function PS.Recent(s)
    if type(s) ~= 'table' or s.finished then return nil end
    local segs = s.segments or {}
    for i = #segs, 1, -1 do
        local g = segs[i]
        if PS.Kills(g) > 0 and not g.frozen and not g.savedAs then return g end
    end
end

function PS.NPCName(id)
    local R = ns.Recorder
    return (R and R.NPCName and R.NPCName(id)) or nil
end

local function deep(v)
    if type(v) ~= 'table' then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = deep(x) end
    return out
end
PS.Copy = deep
local function addInto(dst, src)
    for k, v in pairs(src or {}) do
        if type(v) == 'number' then dst[k] = (dst[k] or 0) + v
        elseif type(v) == 'table' then
            if type(dst[k]) ~= 'table' then dst[k] = {} end
            addInto(dst[k], v)
        end
    end
    return dst
end

-- The farm a segment makes (the same fields as a recording's, R.Build): its kills per NPC with
-- their positions, the loot and coins of its corpses, raw drop counts, active time and XP. Items
-- received there from no observed corpse are listed as unverified (drop.loose), never given a source.
function PS.BuildFarm(s, g)
    local R = ns.Recorder
    local names = {}
    for id, n in pairs(g.names or {}) do names[id] = n end
    local function nameOf(id) names[id] = names[id] or PS.NPCName(id) or ('NPC ' .. id); return names[id] end
    local npcs = {}
    for id, n in pairs(g.npcKills) do npcs[#npcs + 1] = {id = id, name = nameOf(id), count = n} end
    table.sort(npcs, function(a, b) if a.count ~= b.count then return a.count > b.count end return a.id < b.id end)
    local kills = {}
    for i, k in ipairs(g.killList or {}) do kills[i] = {id = k.id, name = nameOf(k.id), x = k.x, y = k.y} end
    local items, coins, offered = {}, 0, {}
    for _, e in pairs(g.mobLoot or {}) do
        for id, n in pairs(e.items or {}) do items[id] = (items[id] or 0) + n; offered[id] = (offered[id] or 0) + n end
        coins = coins + (e.coins or 0)
    end
    local loose = {}
    for id, n in pairs(g.items or {}) do if n - (offered[id] or 0) > 0 then loose[id] = n - (offered[id] or 0) end end
    local d = deep(g.drop)
    local drop = {v = 1, since = g.startedAt, kills = deep(g.npcKills), loot = d.loot, skin = d.skin, loose = loose, group = d.group or 0, hidden = d.hidden or 0}
    local stamp0 = type(date) == 'function' and date('%d.%m %H:%M', g.startedAt or 0) or tostring(g.startedAt)
    local farms = R and R.Store and R.Store() or {}
    local name = R and R.FarmName and R.FarmName({kills = {{name = npcs[1] and npcs[1].name}}, zone = g.subzone or g.zone}, farms, stamp0)
        or (npcs[1] and npcs[1].name) or PS.Label(g)
    -- 3.0.3: only mobs killed by you in this location; loot of a corpse you did not kill (Skinning
    -- someone else's) stays received without a source (Recorder.KeepQualifying).
    local farm = {name = name, created = stamp(), started = g.startedAt, ended = g.endedAt or stamp(), zone = g.zone, subzone = g.subzone,
        map = g.instance, uiMap = g.uiMap, seconds = math.max(1, math.floor(PS.Seconds(g) + .5)), xp = g.xp or 0, coins = coins,
        kills = kills, walked = 0, npcs = npcs, items = items, sightingCount = 0, seen = {},
        spawns = R and R.SpawnPoints and R.SpawnPoints(kills) or {}, mobLoot = next(g.mobLoot or {}) and deep(g.mobLoot) or nil,
        schema = R and R.SCHEMA or 3, killCount = PS.Kills(g), sessionID = 'P' .. g.id, drop = drop,
        fromPassive = {session = s.id, segment = g.id}}
    if R and R.KeepQualifying then R.KeepQualifying(farm) end
    if R and R.Ledger then R.Ledger(farm) end              -- 3.2: loot by source (XP in the pool)
    return farm
end

-- Freeze the segment and return its farm (a stable copy). The current segment closes and the stay
-- goes on in a new one: what happens after the snapshot is a later increment, never in this summary.
function PS.Snapshot(s, g)
    if type(s) ~= 'table' or type(g) ~= 'table' or g.frozen or g.savedAs or PS.Kills(g) == 0 then return nil end
    if s.curSeg == g.id then
        local loc = {uiMap = g.uiMap, subzone = g.subzone, zone = g.zone, instance = g.instance, key = g.key}
        PS.Close(s)
        local cont = PS.Open(s, loc)
        cont.cont = g.id
    end
    g.frozen = 'P' .. g.id
    return PS.BuildFarm(s, g)
end

-- The summary is closed: saved (farmID) - the segment is marked and never offered again; or
-- cancelled - it is offered again, and the stay that went on since (same place, not left) is
-- joined back to it.
function PS.Release(s, segID, farmID)
    local g = PS.Find(s, segID)
    if not g then return false end
    g.frozen = nil
    if farmID ~= nil then g.savedAs = farmID; return true end
    local cur = PS.Current(s)
    if cur and cur ~= g and cur.cont == g.id and cur.key == g.key and not cur.frozen and not cur.savedAs then
        accrue(cur)
        g.seconds = (g.seconds or 0) + (cur.seconds or 0)
        g.kills = (g.kills or 0) + (cur.kills or 0)
        g.copper, g.xp = (g.copper or 0) + (cur.copper or 0), (g.xp or 0) + (cur.xp or 0)
        addInto(g.npcKills, cur.npcKills); addInto(g.items, cur.items); addInto(g.mobLoot, cur.mobLoot); addInto(g.drop, cur.drop)
        for id, n in pairs(cur.names or {}) do if not g.names[id] then g.names[id] = n end end
        for _, k in ipairs(cur.killList or {}) do
            if #g.killList >= PS.MAX_KILL_POSITIONS then break end
            g.killList[#g.killList + 1] = k
        end
        for i, x in ipairs(s.segments) do if x == cur then table.remove(s.segments, i); break end end
        for guid, id in pairs(links) do if id == cur.id then links[guid] = g.id end end
        g.endedAt = nil
        s.curSeg = g.id
        if running(s) then g.runFrom = now() end
    end
    return true
end

-- ------------------------------------------------------------------ /reload and logout
-- The passive session is written per character (NgcFarmCharDB.passive) at logout and taken back
-- after a /reload or a short break (RESTORE_SECONDS); a reset writes the new session, so a /reload
-- never brings the cleared one back. Times are kept as seconds (GetTime starts again).
local FIELDS = {'items', 'npcKills'}           -- 3.0: no Skins / Cloth split (old packs: those fields are ignored)
local NUMBERS = {'copper', 'kills', 'skins', 'busy', 'xp', 'hiddenLoot', 'hiddenDeaths', 'startedAt', 'segSeq'}
function PS.Pack(s)
    if type(s) ~= 'table' or not s.passive or s.finished then return nil end
    accrue(PS.Current(s))
    local elapsed = s.minutes and s.minutes * 60 or math.max(0, now() - (s.started or now()))
    local out = {v = PS.SCHEMA, savedAt = stamp(), id = s.id, elapsed = elapsed, zone = s.zone, segments = s.segments, lastSeg = s.curSeg or s.lastSeg}
    for _, k in ipairs(FIELDS) do out[k] = s[k] end
    for _, k in ipairs(NUMBERS) do out[k] = s[k] end
    return out
end

local function counts(t)
    local out = {}
    for k, v in pairs(type(t) == 'table' and t or {}) do
        if type(v) == 'number' and v == v and v >= 0 then out[tonumber(k) or k] = v end
    end
    return out
end
function PS.Unpack(t)
    if type(t) ~= 'table' or t.v ~= PS.SCHEMA or type(t.id) ~= 'string' then return nil end
    local age = stamp() - (tonumber(t.savedAt) or 0)
    if age < 0 or age > PS.RESTORE_SECONDS then return nil end
    local elapsed = tonumber(t.elapsed) or 0
    if elapsed ~= elapsed or elapsed < 0 then elapsed = 0 end
    local s = {id = t.id, passive = true, suspended = true, farm = nil, minutes = math.max(elapsed, 1) / 60, started = now(),
        startedMark = ns.Tracker and ns.Tracker.Mark and ns.Tracker.Mark() or 0, zone = type(t.zone) == 'string' and t.zone or nil,
        mode = 'passive', restored = true}
    for _, k in ipairs(FIELDS) do s[k] = counts(t[k]) end
    for _, k in ipairs(NUMBERS) do local v = tonumber(t[k]); s[k] = (v and v == v) and v or 0 end
    s.segments = {}
    for _, g in ipairs(type(t.segments) == 'table' and t.segments or {}) do
        if type(g) == 'table' and type(g.id) == 'string' and type(g.npcKills) == 'table' then
            g.runFrom = nil
            g.seconds = tonumber(g.seconds) or 0
            g.items, g.mobLoot, g.names, g.killList = type(g.items) == 'table' and g.items or {}, type(g.mobLoot) == 'table' and g.mobLoot or {},
                type(g.names) == 'table' and g.names or {}, type(g.killList) == 'table' and g.killList or {}
            if type(g.drop) ~= 'table' or type(g.drop.loot) ~= 'table' or type(g.drop.skin) ~= 'table' then g.drop = newDrop() end
            s.segments[#s.segments + 1] = g
        end
    end
    s.lastSeg = type(t.lastSeg) == 'string' and t.lastSeg or nil
    return s
end

-- Test hook.
function PS._Reset() links, linkOrder, observed, empties = {}, {}, {}, {} end
