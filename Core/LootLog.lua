local addonName, ns = ...
-- 3.3: the loot log - one account-wide history of what your own kills had in their loot windows,
-- per NPC id and zone. It is what the Top loot page ranks (TopLoot.lua). It is not a farm and no
-- farm writes to it or reads from it: saving, continuing, merging or deleting farms, or taking a
-- mob out of a farm, never changes it, and a corpse is counted here once whatever farms its kill
-- also went to.
--
-- One observation = one corpse of an NPC whose loot you saw whole:
--   * its loot window opened while you were not in a group (area loot names the corpse of every
--     slot and its quantity: GetLootSourceInfo), read at LOOT_READY (before auto loot empties it)
--     or LOOT_OPENED, each corpse once by its GUID (opening it again adds nothing);
--   * or a kill of yours seen dying (Kills.lua, solo) that the client says has nothing to loot,
--     checked EMPTY_CHECK seconds later (the same check as the recordings and passive locations):
--     an observation with no items. Looting it later after all turns it into a normal one.
-- Not observations: corpses opened in a group (part of the loot may have gone to others), loot
-- without a readable corpse GUID (no NPC can be named), a living source (Pick Pocket), corpses of
-- another kind (chests, objects). Coins are not kept: the log is about items.
-- Skinning windows (right after a Skinning cast) are kept apart (skin): skinned corpses and what
-- they gave, never mixed with corpse loot.
--
-- Pieces and observations come from the same corpses, so pieces / observations is the number of
-- pieces per kill and sources with the item / observations its drop chance - never a kill count
-- of another statistic (K counts, farm kills) under loot counted here. Nothing from before this
-- version is added: older kills have no per-corpse record, so the log starts empty (since).
--
-- NgcFarmDB.lootLog = {v, since, rev,
--   npc = {[npcID] = {name, zones = {[zoneKey] = Z}}},
--   zones = {[zoneKey] = zone name},
--   recent = {[guid .. ':l' / ':s'] = time}         corpses observed lately (dedup over /reload)
--   empty = {[guid] = {t, npc, zone}}}                kills confirmed empty lately (looted later: undone)
-- Z = {obs, empty, items = {[itemID] = {sources, pieces}}, skin = {obs, items}, sub = {[subzone] = obs}}
-- zoneKey: the zone map id (a cave or building map goes up to its zone), else 'z:' .. zone name.
local L = {SCHEMA = 1, RECENT_SECONDS = 1800, RECENT_MAX = 400, EMPTY_CHECK = 1.5, MAX_SUBZONES = 8}
ns.LootLog = L

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h end
end
local function public(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
local function readable(guid) return type(guid) == 'string' and public(guid) end
local function stamp() return call(time) or 0 end
local function text(v) return public(v) and type(v) == 'string' and v ~= '' and v or nil end

local listeners = {}
function L.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed(s)
    s.rev = (tonumber(s.rev) or 0) + 1
    for _, fn in ipairs(listeners) do pcall(fn) end
end

-- ------------------------------------------------------------------ storage
function L.Store(create)
    if type(NgcFarmDB) ~= 'table' then return nil end
    local s = NgcFarmDB.lootLog
    if type(s) ~= 'table' then
        if create == false then return nil end
        s = {v = L.SCHEMA, since = stamp(), rev = 0, npc = {}, zones = {}, recent = {}, empty = {}}
        NgcFarmDB.lootLog = s
    end
    for _, k in ipairs({'npc', 'zones', 'recent', 'empty'}) do if type(s[k]) ~= 'table' then s[k] = {} end end
    if type(s.since) ~= 'number' then s.since = stamp() end
    s.v = L.SCHEMA
    return s
end

function L.Rev()
    local s = L.Store(false)
    return s and tonumber(s.rev) or 0
end

-- Drop GUIDs older than RECENT_SECONDS (and keep at most RECENT_MAX, the newest).
function L.Prune(s, t)
    s = s or L.Store(false)
    if not s then return end
    t = t or stamp()
    local list = {}
    for key, at in pairs(s.recent) do
        if type(at) ~= 'number' or t - at > L.RECENT_SECONDS or at > t + 60 then s.recent[key] = nil
        else list[#list + 1] = {key, at} end
    end
    if #list > L.RECENT_MAX then
        table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[1] < b[1] end)
        for i = 1, #list - L.RECENT_MAX do s.recent[list[i][1]] = nil end
    end
    for guid, e in pairs(s.empty) do
        if type(e) ~= 'table' or type(e.t) ~= 'number' or t - e.t > L.RECENT_SECONDS then s.empty[guid] = nil end
    end
end

-- ------------------------------------------------------------------ where you are
-- The zone of the player: {key, name, sub}. The map id goes up from a cave, building or dungeon
-- level map to its zone (Enum.UIMapType.Zone = 3), so one zone is one key.
function L.Zone()
    local api = C_Map
    local map = api and call(api.GetBestMapForUnit, 'player')
    local name = text(call(GetRealZoneText)) or text(call(GetZoneText))
    local sub = text(call(GetSubZoneText))
    if sub and sub == name then sub = nil end
    if public(map) and type(map) == 'number' and map > 0 then
        local id, info = map, api and call(api.GetMapInfo, map)
        for _ = 1, 5 do
            if type(info) ~= 'table' or type(info.mapType) ~= 'number' or info.mapType <= 3 then break end
            local parent = tonumber(info.parentMapID)
            local up = parent and parent > 0 and call(api.GetMapInfo, parent)
            if type(up) ~= 'table' then break end
            id, info = parent, up
        end
        local mapName = type(info) == 'table' and text(info.name)
        return {key = id, name = mapName or name or ('Map ' .. id), sub = sub}
    end
    if name then return {key = 'z:' .. name, name = name, sub = sub} end
    return nil
end

local function zoneEntry(s, npc, zone, name)
    local n = s.npc[npc]
    if type(n) ~= 'table' then n = {zones = {}}; s.npc[npc] = n end
    if type(n.zones) ~= 'table' then n.zones = {} end
    if name and n.name ~= name then n.name = name end
    local key = zone and zone.key or '?'
    if zone and zone.name then s.zones[key] = zone.name end
    local z = n.zones[key]
    if type(z) ~= 'table' then z = {obs = 0, empty = 0, items = {}, skin = {obs = 0, items = {}}}; n.zones[key] = z end
    if type(z.items) ~= 'table' then z.items = {} end
    if type(z.skin) ~= 'table' then z.skin = {obs = 0, items = {}} end
    if type(z.skin.items) ~= 'table' then z.skin.items = {} end
    return z
end

local function addItems(t, items)
    for id, n in pairs(items or {}) do
        if type(id) == 'number' and type(n) == 'number' and n > 0 then
            local h = t[id]
            if type(h) ~= 'table' then h = {0, 0}; t[id] = h end
            h[1], h[2] = (h[1] or 0) + 1, (h[2] or 0) + n
        end
    end
end

local function addSub(z, sub)
    if not sub then return end
    z.sub = type(z.sub) == 'table' and z.sub or {}
    if z.sub[sub] == nil then
        local count = 0
        for _ in pairs(z.sub) do count = count + 1 end
        if count >= L.MAX_SUBZONES then return end
    end
    z.sub[sub] = (z.sub[sub] or 0) + 1
end

local function npcName(npc)
    local R = ns.Recorder
    return R and R.NPCName and R.NPCName(npc) or nil
end

-- ------------------------------------------------------------------ observations
-- One corpse window: items = {[itemID] = pieces}; skin: a Skinning window. Returns true when the
-- corpse was new to the log. zone: where it happened (default: where you are now).
function L.Observe(guid, npc, items, skin, zone, name)
    local s = L.Store()
    if not s or not readable(guid) or type(npc) ~= 'number' then return false end
    local key = guid .. (skin and ':s' or ':l')
    if s.recent[key] then return false end
    local t = stamp()
    s.recent[key] = t
    if skin then
        local z = zoneEntry(s, npc, zone or L.Zone(), name or npcName(npc))
        z.skin.obs = (z.skin.obs or 0) + 1
        addItems(z.skin.items, items)
    else
        local e = s.empty[guid]
        s.empty[guid] = nil
        if type(e) == 'table' and e.npc == npc then
            -- Counted as an empty corpse a moment ago: it had loot after all (same corpse, same zone).
            local n = s.npc[npc]
            local z = type(n) == 'table' and type(n.zones) == 'table' and n.zones[e.zone]
            if type(z) == 'table' then
                z.empty = math.max(0, (z.empty or 0) - 1)
                addItems(z.items, items)
            else
                local z2 = zoneEntry(s, npc, zone or L.Zone(), name or npcName(npc))
                z2.obs = (z2.obs or 0) + 1
                addItems(z2.items, items)
            end
        else
            zone = zone or L.Zone()
            local z = zoneEntry(s, npc, zone, name or npcName(npc))
            z.obs = (z.obs or 0) + 1
            addItems(z.items, items)
            addSub(z, zone and zone.sub)
        end
    end
    L.recentCount = (L.recentCount or 0) + 1
    if L.recentCount > L.RECENT_MAX then L.recentCount = 0; L.Prune(s, t) end
    changed(s)
    return true
end

-- A kill of yours confirmed empty (nothing to loot): an observation without items.
function L.Empty(guid, npc, zone, name)
    local s = L.Store()
    if not s or not readable(guid) or type(npc) ~= 'number' then return false end
    if s.recent[guid .. ':l'] or s.empty[guid] then return false end
    zone = zone or L.Zone()
    local z = zoneEntry(s, npc, zone, name or npcName(npc))
    z.obs = (z.obs or 0) + 1
    z.empty = (z.empty or 0) + 1
    addSub(z, zone and zone.sub)
    s.empty[guid] = {t = stamp(), npc = npc, zone = zone and zone.key or '?'}
    changed(s)
    return true
end

local function grouped()
    local R = ns.Recorder
    if R and R.InGroup then return R.InGroup() end
    local g = call(IsInGroup)
    return public(g) and g == true
end
L.Grouped = grouped

-- Kills.lua: a kill of yours was counted from a nameplate death. Alone, the corpse is checked a
-- moment later: nothing to loot = an empty observation (in the zone of the kill).
function L.Died(guid, npc)
    if not readable(guid) or type(npc) ~= 'number' or grouped() then return false end
    if type(CanLootUnit) ~= 'function' or not (C_Timer and type(C_Timer.After) == 'function') then return false end
    local zone = L.Zone()
    pcall(C_Timer.After, L.EMPTY_CHECK, function() L.CheckEmpty(guid, npc, zone) end)
    return true
end
function L.CheckEmpty(guid, npc, zone)
    local s = L.Store()
    if not s or s.recent[guid .. ':l'] or grouped() then return false end
    local ok, loot = pcall(CanLootUnit, guid)
    if not ok or not public(loot) or loot ~= false then return false end
    return L.Empty(guid, npc, zone)
end

-- A living unit you see (Pick Pocket on your target) is not a corpse.
local function alive(guid)
    for _, unit in ipairs({'target', 'mouseover', 'focus'}) do
        local g = call(UnitGUID, unit)
        if readable(g) and g == guid then
            local dead = call(UnitIsDead, unit)
            return public(dead) and dead == false
        end
    end
    return false
end

local function npcOf(guid)
    local K = ns.Kills
    return K and K.NPCID and K.NPCID(guid) or nil
end

-- The open loot window: each corpse in it once (by GUID), its items by source. Returns the number
-- of corpses new to the log.
function L.ReadWindow()
    local count = call(GetNumLootItems) or 0
    count = public(count) and tonumber(count) or 0
    if count <= 0 then return 0 end
    local T = ns.Tracker
    local skin = T and T.SkinCastRecent and T.SkinCastRecent() or false
    local group = grouped()
    local corpses, order = {}, {}
    for slot = 1, count do
        local link = call(GetLootSlotLink, slot)
        local id = public(link) and ns.Prices and ns.Prices.ItemID(link) or nil
        local sources = {call(GetLootSourceInfo, slot)}
        for i = 1, #sources, 2 do
            local guid = sources[i]
            local npc = readable(guid) and npcOf(guid)
            if npc then
                local c = corpses[guid]
                if not c then c = {npc = npc, items = {}}; corpses[guid] = c; order[#order + 1] = guid end
                if id then
                    local q = sources[i + 1]
                    q = public(q) and tonumber(q) or 1
                    c.items[id] = (c.items[id] or 0) + math.max(1, q)
                end
            end
        end
    end
    if #order == 0 then return 0 end
    local s = L.Store()
    if not s then return 0 end
    local zone = L.Zone()
    local new = 0
    for _, guid in ipairs(order) do
        local c = corpses[guid]
        if group then
            -- In a group: not an observation (others may loot part of it); the corpse is marked so
            -- a later solo window does not count a partial loot.
            s.recent[guid .. (skin and ':s' or ':l')] = s.recent[guid .. (skin and ':s' or ':l')] or stamp()
            if not skin then s.empty[guid] = nil end
        elseif skin or not alive(guid) then
            if L.Observe(guid, c.npc, c.items, skin, zone) then new = new + 1 end
        end
    end
    return new
end

-- ------------------------------------------------------------------ reading
-- Data of one NPC in one zone, or summed over its zones (zoneKey nil): {obs, empty, items, skin}.
-- items = {[itemID] = {sources, pieces}} (new tables: the log itself is never handed out).
function L.Sample(npc, zoneKey)
    local s = L.Store(false)
    local n = s and s.npc[npc]
    local out = {obs = 0, empty = 0, items = {}, skin = {obs = 0, items = {}}}
    if type(n) ~= 'table' or type(n.zones) ~= 'table' then return out end
    local function add(dst, src)
        for id, h in pairs(type(src) == 'table' and src or {}) do
            if type(h) == 'table' then
                local d = dst[id]
                if not d then d = {0, 0}; dst[id] = d end
                d[1], d[2] = d[1] + (tonumber(h[1]) or 0), d[2] + (tonumber(h[2]) or 0)
            end
        end
    end
    for key, z in pairs(n.zones) do
        if type(z) == 'table' and (zoneKey == nil or key == zoneKey) then
            out.obs = out.obs + (tonumber(z.obs) or 0)
            out.empty = out.empty + (tonumber(z.empty) or 0)
            add(out.items, z.items)
            if type(z.skin) == 'table' then
                out.skin.obs = out.skin.obs + (tonumber(z.skin.obs) or 0)
                add(out.skin.items, z.skin.items)
            end
        end
    end
    return out
end

-- Where the NPC was observed: {{key, name, obs, sub}} most observations first (sub: the subzone
-- seen most there, or nil).
function L.Places(npc)
    local s = L.Store(false)
    local n = s and s.npc[npc]
    local out = {}
    for key, z in pairs(type(n) == 'table' and type(n.zones) == 'table' and n.zones or {}) do
        if type(z) == 'table' then
            local obs = (tonumber(z.obs) or 0) + (type(z.skin) == 'table' and tonumber(z.skin.obs) or 0)
            local sub, best
            for name, c in pairs(type(z.sub) == 'table' and z.sub or {}) do
                if type(c) == 'number' and (not best or c > best or (c == best and name < sub)) then sub, best = name, c end
            end
            out[#out + 1] = {key = key, name = L.ZoneName(key), obs = obs, sub = sub}
        end
    end
    table.sort(out, function(a, b) if a.obs ~= b.obs then return a.obs > b.obs end return tostring(a.key) < tostring(b.key) end)
    return out
end

function L.ZoneName(key)
    local s = L.Store(false)
    local name = s and s.zones[key]
    if type(name) == 'string' and name ~= '' then return name end
    if type(key) == 'string' and key:find('^z:') then return key:sub(3) end
    return type(key) == 'number' and ('Map ' .. key) or 'Unknown zone'
end

-- Zones in the log: {{key, name, obs}} most observations first.
function L.Zones()
    local s = L.Store(false)
    local by, out = {}, {}
    for _, n in pairs(s and s.npc or {}) do
        for key, z in pairs(type(n) == 'table' and type(n.zones) == 'table' and n.zones or {}) do
            if type(z) == 'table' then
                local e = by[key]
                if not e then e = {key = key, name = L.ZoneName(key), obs = 0}; by[key] = e; out[#out + 1] = e end
                e.obs = e.obs + (tonumber(z.obs) or 0) + (type(z.skin) == 'table' and tonumber(z.skin.obs) or 0)
            end
        end
    end
    table.sort(out, function(a, b) if a.obs ~= b.obs then return a.obs > b.obs end return tostring(a.name) < tostring(b.name) end)
    return out
end

function L.NPCs()
    local s = L.Store(false)
    local out = {}
    for npc in pairs(s and s.npc or {}) do if type(npc) == 'number' then out[#out + 1] = npc end end
    table.sort(out)
    return out
end

function L.Name(npc)
    local s = L.Store(false)
    local n = s and s.npc[npc]
    local name = type(n) == 'table' and n.name
    if type(name) == 'string' and name ~= '' and name ~= '?' then return name end
    return npcName(npc) or ('NPC ' .. tostring(npc))
end

function L.Since()
    local s = L.Store(false)
    return s and s.since or nil
end

-- ------------------------------------------------------------------ events
-- LOOT_READY comes first (auto loot can empty the window before LOOT_OPENED); both are read and
-- each corpse counts once, so the second read adds nothing.
local events = CreateFrame('Frame')
events:RegisterEvent('ADDON_LOADED')
pcall(events.RegisterEvent, events, 'LOOT_READY')
events:RegisterEvent('LOOT_OPENED')
events:SetScript('OnEvent', function(_, event, arg)
    if event == 'ADDON_LOADED' then
        if arg == addonName then L.Prune(L.Store()) end
    else
        L.ReadWindow()
    end
end)
L.events = events

-- Test hook.
function L._Reset() L.recentCount = 0 end
