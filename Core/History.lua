local _, ns = ...
-- Saved farming sessions (NgcFarmDB.history) and their totals.
-- A session is archived when it is stopped, replaced by a new one, reset,
-- or still open at logout. total = coins looted + estimated item value.
-- 3.0: itemValue = every looted item once (Skinning and cloth included); entries saved by 2.x got
-- itemValue = total - coins from the migration and keep their old lootValue / skinValue /
-- clothValue fields as they were (those were parts of the item value, never added on top).
local H = {MAX = 500}
ns.History = H

local function db()
    if type(NgcFarmDB) ~= 'table' then return nil end
    local list = NgcFarmDB.history
    if type(list) ~= 'table' then list = {}; NgcFarmDB.history = list end
    return list
end

local function number(v) return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge end

-- Drop malformed rows left by older versions or hand edits.
function H.Validate()
    local list = db()
    if not list then return end
    local clean, maxID = {}, 0
    for _, e in ipairs(list) do
        if type(e) == 'table' and number(e.id) and number(e.started) and number(e.seconds) and number(e.total) then
            clean[#clean + 1] = e
            maxID = math.max(maxID, e.id)
        end
    end
    NgcFarmDB.history = clean
    if not number(NgcFarmDB.historyNextID) or NgcFarmDB.historyNextID <= maxID then
        NgcFarmDB.historyNextID = maxID + 1
    end
end

local listeners = {}
function H.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do pcall(fn) end end

function H.Add(entry)
    local list = db()
    if not list or type(entry) ~= 'table' then return nil end
    local id = number(NgcFarmDB.historyNextID) and NgcFarmDB.historyNextID or 1
    NgcFarmDB.historyNextID = id + 1
    entry.id = id
    list[#list + 1] = entry
    while #list > H.MAX do table.remove(list, 1) end
    changed()
    return entry
end

function H.Remove(id)
    local list = db()
    if not list then return false end
    for i, e in ipairs(list) do
        if e.id == id then table.remove(list, i); changed(); return true end
    end
    return false
end

-- Combine several sessions into one record: times, values and XP add up, the
-- start is the earliest one, spots/zones are joined without repeats. The new
-- record takes the place of the newest merged one. Returns the merged entry.
function H.Merge(ids)
    local list = db()
    if not list or type(ids) ~= 'table' then return nil end
    local wanted, picked, last = {}, {}, nil
    for _, id in ipairs(ids) do wanted[id] = true end
    for i, e in ipairs(list) do
        if wanted[e.id] then picked[#picked + 1] = e; last = i end
    end
    if #picked < 2 then return nil end
    local merged = {started = math.huge, seconds = 0, total = 0, vendor = 0, auction = 0, unknown = 0, stale = 0, xp = 0, merged = 0}
    local extra = {'coins', 'itemValue', 'skinValue', 'clothValue', 'lootValue', 'kills', 'items'}
    local function join(field, sep)
        local seen, out = {}, {}
        for _, e in ipairs(picked) do
            local v = e[field]
            if type(v) == 'string' and v ~= '' and not seen[v] then seen[v] = true; out[#out + 1] = v end
        end
        return #out > 0 and table.concat(out, sep) or nil, #out
    end
    for _, e in ipairs(picked) do
        merged.started = math.min(merged.started, e.started)
        for _, k in ipairs({'seconds', 'total', 'vendor', 'auction', 'unknown', 'stale', 'xp'}) do
            if number(e[k]) then merged[k] = merged[k] + e[k] end
        end
        for _, k in ipairs(extra) do
            if number(e[k]) then merged[k] = (merged[k] or 0) + e[k] end
        end
        merged.merged = merged.merged + (number(e.merged) and e.merged or 1)
    end
    merged.spot = join('spot', ' + ')
    merged.zone = join('zone', ' + ')
    local mode, modes = join('mode', '/')
    merged.mode = modes == 1 and mode or 'mixed'
    local id = number(NgcFarmDB.historyNextID) and NgcFarmDB.historyNextID or 1
    NgcFarmDB.historyNextID = id + 1
    merged.id = id
    list[last] = merged
    for i = #list, 1, -1 do
        if i ~= last and wanted[list[i].id] then table.remove(list, i) end
    end
    changed()
    return merged
end

-- Newest first.
function H.List()
    local list, out = db() or {}, {}
    for i = #list, 1, -1 do out[#out + 1] = list[i] end
    return out
end

-- Label of the farm a session was on: the spot / custom farm, else the zone.
function H.FarmName(e)
    if type(e.spot) == 'string' and e.spot ~= '' then return e.spot end
    if e.mode == 'custom' then return 'Recording' end
    return e.zone or '?'
end

-- The item value of an entry (one Loot, see the top of this file).
function H.ItemValue(e)
    if ns.Migrate and ns.Migrate.ItemValue then return ns.Migrate.ItemValue(e) end
    return number(e.itemValue) and e.itemValue or (number(e.total) and number(e.coins) and e.total - e.coins) or e.total or 0
end

-- Sessions grouped by farm, best average gold/h first: {name, count, seconds, total,
-- perHour, best, kills, killsPerHour}. Sessions under a minute do not count.
function H.ByFarm()
    local groups, out = {}, {}
    for _, e in ipairs(db() or {}) do
        if e.seconds >= 60 then
            local name = H.FarmName(e)
            local g = groups[name]
            if not g then g = {name = name, count = 0, seconds = 0, total = 0, best = 0, kills = 0}; groups[name] = g; out[#out + 1] = g end
            g.count, g.seconds, g.total = g.count + 1, g.seconds + e.seconds, g.total + e.total
            g.kills = g.kills + (number(e.kills) and e.kills or 0)
            g.best = math.max(g.best, e.total * 3600 / e.seconds)
        end
    end
    for _, g in ipairs(out) do
        g.perHour = g.total * 3600 / g.seconds
        g.killsPerHour = g.kills * 3600 / g.seconds
    end
    table.sort(out, function(a, b) if a.perHour ~= b.perHour then return a.perHour > b.perHour end return a.name < b.name end)
    return out
end

-- The last n sessions (a minute or longer), oldest first, for the chart.
function H.Recent(n)
    local list, out = db() or {}, {}
    for i = #list, 1, -1 do
        local e = list[i]
        if e.seconds >= 60 then table.insert(out, 1, e) end
        if #out >= (n or 30) then break end
    end
    return out
end

function H.Summary()
    local s = {count = 0, seconds = 0, total = 0, xp = 0, best = 0, coins = 0}
    for _, e in ipairs(db() or {}) do
        s.count = s.count + 1
        s.seconds = s.seconds + e.seconds
        s.total = s.total + e.total
        s.xp = s.xp + (number(e.xp) and e.xp or 0)
        s.coins = s.coins + (number(e.coins) and e.coins or 0)
        if e.seconds >= 60 then s.best = math.max(s.best, e.total * 3600 / e.seconds) end
    end
    s.perHour = s.seconds > 0 and s.total * 3600 / s.seconds or 0
    s.xpPerHour = s.seconds > 0 and s.xp * 3600 / s.seconds or 0
    return s
end
