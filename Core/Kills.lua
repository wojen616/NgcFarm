local addonName, ns = ...
-- Kill counts per character and NPC id (2.13), shown on nameplates ("K: 5", UI/KillPlates.lua).
-- Counted always, with or without a session or a recording, with the same definition of a kill
-- of yours as the session and the custom farms (Tracker / Recorder):
--   * a nameplate turns dead while the mob is tagged by you or your group (not tap-denied), it is
--     not a player and you fought it (you or your pet on its threat table, it targeted you or
--     your pet, or it was your target: Tracker.WasEngaged);
--   * or you open its corpse (a loot window lists it as a source). A Skinning window, or a
--     window of a living mob (Pick Pocket), is not a kill.
-- Each corpse counts once by its GUID, whichever way it was seen first and however often it is
-- opened again; recent GUIDs are saved too, so a /reload between the death and the loot window
-- does not count it twice. Without a readable GUID nothing is counted (the NPC id and the
-- duplicate check both need it).
-- This is a statistic of its own: farm kill counts, session kills and the denominators of the
-- drop chances (NgcFarmDB.observed, custom farm drop stats) are not read or changed here.
-- Saved per character in NgcFarmCharDB.kills = {v, since, npc = {[npcID] = kills},
-- recent = {[guid] = time}}. Kills from before this version were never recorded per character,
-- and the farms' own counts overlap, so nothing old is added: the counts start at 0.
local K = {SCHEMA = 1, RECENT_SECONDS = 1800, RECENT_MAX = 300}
ns.Kills = K

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h end
end
local function public(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
local function readable(guid) return type(guid) == 'string' and public(guid) end
local function stamp() return call(time) or 0 end

-- NPC id of a creature GUID (Creature-0-server-instance-zone-npcID-spawnUID); nil for
-- players, pets, objects, items and hidden GUIDs. The name is never used: two mobs with the
-- same name and different NPC ids are counted apart.
function K.NPCID(guid)
    if not readable(guid) then return nil end
    local kind, id = guid:match('^(%a+)%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-')
    if kind == 'Creature' or kind == 'Vehicle' then return tonumber(id) end
end

-- Storage ------------------------------------------------------------------------
-- Per-character saved variables are only there from ADDON_LOADED on: before that, nothing
-- is written (a table made earlier would be replaced by the saved one).
local loaded = false
local function store()
    if not loaded then return nil end
    if type(NgcFarmCharDB) ~= 'table' then NgcFarmCharDB = {} end
    local s = NgcFarmCharDB.kills
    if type(s) ~= 'table' then s = {v = K.SCHEMA, since = stamp(), npc = {}, recent = {}}; NgcFarmCharDB.kills = s end
    if type(s.npc) ~= 'table' then s.npc = {} end
    if type(s.recent) ~= 'table' then s.recent = {} end
    s.v = K.SCHEMA
    return s
end
K.Store = store

-- Corpses counted lately (GUID -> time()): older than RECENT_SECONDS are dropped, and at most
-- RECENT_MAX are kept (the oldest go first).
function K.Prune(s, t)
    s = s or store()
    if not s then return end
    t = t or stamp()
    local list = {}
    for guid, at in pairs(s.recent) do
        if type(at) ~= 'number' or t - at > K.RECENT_SECONDS or at > t + 60 then s.recent[guid] = nil
        else list[#list + 1] = {guid, at} end
    end
    if #list > K.RECENT_MAX then
        table.sort(list, function(a, b) return a[2] < b[2] end)
        for i = 1, #list - K.RECENT_MAX do s.recent[list[i][1]] = nil end
    end
end

local counted = {}        -- GUID -> order number of the kill in this login; true: counted before this login
local order = 0           -- kills counted in this login, in order (session boundaries compare with it)
local recentCount = 0

local listeners = {}
function K.OnChange(fn) listeners[#listeners + 1] = fn end

-- Kills of one NPC id by this character (0 when none were recorded).
function K.Count(npc)
    local s = store()
    if not s or type(npc) ~= 'number' then return 0 end
    -- Saved as a number key; a string key (an edited or older file) is read too.
    local n = tonumber(s.npc[npc]) or tonumber(s.npc[tostring(npc)])
    return n or 0
end

-- All counts: total kills, NPC types and the time counting started.
function K.Summary()
    local s = store()
    if not s then return 0, 0, nil end
    local total, types = 0, 0
    for _, n in pairs(s.npc) do if type(n) == 'number' and n > 0 then total, types = total + n, types + 1 end end
    return total, types, s.since
end

-- Mark of "now" in the order of kills: a session keeps the mark of its start, and a corpse whose
-- kill has a mark up to it was counted before the session began (Tracker.OldCorpse).
function K.Mark() return order end
-- When a corpse was counted as a kill of yours: its order number in this login, -math.huge for a
-- kill counted before this login (saved recent list), nil when it never was. Read by the sessions;
-- nothing here changes.
function K.KilledAt(guid)
    if not readable(guid) then return nil end
    local t = counted[guid]
    if t == nil then
        local s = loaded and NgcFarmCharDB and NgcFarmCharDB.kills
        if type(s) == 'table' and type(s.recent) == 'table' and s.recent[guid] then return -math.huge end
        return nil
    end
    return type(t) == 'number' and t or -math.huge
end

-- One kill of yours: counted once per GUID. Returns true when it was new.
function K.Credit(guid, npc)
    if not readable(guid) then return false end
    npc = npc or K.NPCID(guid)
    if type(npc) ~= 'number' then return false end
    local s = store()
    if not s or counted[guid] or s.recent[guid] then return false end
    order = order + 1
    counted[guid] = order
    s.recent[guid] = stamp()
    recentCount = recentCount + 1
    if recentCount > K.RECENT_MAX then
        recentCount = 0; K.Prune(s)
        for g in pairs(counted) do if not s.recent[g] then counted[g] = nil end end   -- bounded like the saved list
    end
    local key = tostring(npc)
    if s.npc[key] ~= nil then                     -- a string key from an edited file: merged into the number key
        s.npc[npc] = (tonumber(s.npc[npc]) or 0) + (tonumber(s.npc[key]) or 0); s.npc[key] = nil
    end
    s.npc[npc] = (tonumber(s.npc[npc]) or 0) + 1
    if ns.KillPlates and ns.KillPlates.Log then ns.KillPlates.Log(string.format('kill counted: npc %d, K: %d', npc, s.npc[npc])) end
    for _, fn in ipairs(listeners) do pcall(fn, npc, s.npc[npc]) end
    return true
end

-- Nameplate deaths -------------------------------------------------------------------
-- The rule for "this nameplate death is a kill of yours" is Tracker.Verdict (3.0.3): the same
-- one for these counts, the sessions and the recordings / active farms.
function K.Verdict(unit)
    local T = ns.Tracker
    if not (T and T.Verdict) then return nil end
    return T.Verdict(unit)
end

-- Called by the Tracker's event frame (UNIT_HEALTH and NAME_PLATE_UNIT_REMOVED) after its own
-- engagement check and before it forgets the nameplate, so "fought" is the same as for sessions.
local deadPlates = {}
function K.CheckDeath(unit)
    if type(unit) ~= 'string' or deadPlates[unit] then return false end
    local verdict = K.Verdict(unit)
    if verdict == nil then return false end
    deadPlates[unit] = true
    if verdict ~= 'yours' then return false end
    local guid = call(UnitGUID, unit)
    local npc = K.NPCID(guid)
    local new = K.Credit(guid, npc)
    -- 3.3: the loot log checks a moment later whether this corpse has nothing to loot (LootLog.lua).
    if new and ns.LootLog and ns.LootLog.Died then ns.LootLog.Died(guid, npc) end
    return new
end
function K.ResetPlate(unit) deadPlates[unit] = nil end

-- Loot windows --------------------------------------------------------------------
-- A source that is a living unit you see (Pick Pocket on your target) is not a corpse.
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

function K.OnLoot()
    local T = ns.Tracker
    if T and T.SkinCastRecent and T.SkinCastRecent() then return 0 end    -- Skinning: anyone may skin a looted corpse
    local count = call(GetNumLootItems) or 0
    count = public(count) and tonumber(count) or 0
    local new, checked = 0, {}
    for slot = 1, count do
        local sources = {call(GetLootSourceInfo, slot)}
        for i = 1, #sources, 2 do
            local guid = sources[i]
            if readable(guid) and not checked[guid] then
                checked[guid] = true
                local npc = K.NPCID(guid)
                if npc and not alive(guid) and K.Credit(guid, npc) then new = new + 1 end
            end
        end
    end
    return new
end

-- Events --------------------------------------------------------------------------
local events = CreateFrame('Frame')
events:RegisterEvent('ADDON_LOADED')
events:RegisterEvent('LOOT_OPENED')
events:SetScript('OnEvent', function(_, event, arg)
    if event == 'ADDON_LOADED' then
        if arg ~= addonName then return end
        loaded = true
        local s = store()
        K.Prune(s)
        for guid in pairs(s.recent) do counted[guid] = true end
        for _, fn in ipairs(listeners) do pcall(fn, nil) end
    elseif event == 'LOOT_OPENED' then
        K.OnLoot()
    end
end)
K.events = events

-- Test hooks.
function K._Reset() counted, deadPlates, recentCount, loaded, order = {}, {}, 0, true, 0 end
