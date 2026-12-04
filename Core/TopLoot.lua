local _, ns = ...
-- 3.3: Top loot - items worth farming, from your own loot log (LootLog.lua) and current AH prices.
-- A ranking of items (not of mobs, not of wealth); coins are never in it.
--
-- For each pair NPC - item (and how it was obtained: corpse loot, or Skinning kept apart):
--   pieces per kill  = pieces of the item / observed corpses of the NPC         (a stack counts whole)
--   drop chance      = corpses with at least one piece / observed corpses        (never above 100%)
--   value / 100 kills = pieces per kill x 100 x current AH price of one piece
-- Both numbers come from the same observed corpses, in the same zone scope. A pair counts only when
-- its NPC has at least minKills observed corpses (never fewer than MIN_KILLS) in the scope; Skinning:
-- skinned corpses. An item's place in the ranking is its best pair (the NPC shown as its best source),
-- never a sum of mobs. Value / 100 kills is that one item's estimated value, not a mob's whole loot.
-- Prices: the price source of NgcFarm (Prices.Market: the chosen source, its fallback order) for
-- one piece. No price: "—", the item stays out of both rankings (a pinned item stays in Favorites);
-- a vendor price is never used instead.
--
-- Saved in NgcFarmDB.topLoot = {view, sort, minKills, zone, favorites = {[itemID] = time},
--   prices = {[context] = {[itemID] = {{price, at}, ...}}}} - the price history: a new point only when
-- the price of the item in that context differs from its last point (reading the same price again
-- is not a new one), at most HISTORY points. The change shown is the newest point against the one
-- before it, only within one context (price source, its field and realm): prices of different
-- sources or realms are never compared.
local TL = {MIN_KILLS = 20, TOP = 10, MAX_SOURCES = 5, HISTORY = 6, MAX_KILLS = 100000}
ns.TopLoot = TL
TL.SORTS = {value = 'Value / 100 kills', price = 'AH price'}
TL.VIEWS = {top = 'Top 10', favorites = 'Favorites'}

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end
local function public(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
local function stamp() return call(time) or 0 end
local function price(v) return type(v) == 'number' and v == v and v > 0 and v < 1e12 end

-- ------------------------------------------------------------------ settings
function TL.Settings()
    if type(NgcFarmDB) ~= 'table' then return {favorites = {}, prices = {}} end
    local s = NgcFarmDB.topLoot
    if type(s) ~= 'table' then s = {}; NgcFarmDB.topLoot = s end
    if type(s.favorites) ~= 'table' then s.favorites = {} end
    if type(s.prices) ~= 'table' then s.prices = {} end
    if not TL.SORTS[s.sort] then s.sort = 'value' end
    if not TL.VIEWS[s.view] then s.view = 'top' end
    s.minKills = TL.ClampKills(s.minKills)
    if s.zone ~= 'all' and s.zone ~= 'current' and type(s.zone) ~= 'number' and type(s.zone) ~= 'string' then s.zone = 'all' end
    return s
end

-- The kill threshold: a whole number, never below MIN_KILLS.
function TL.ClampKills(n)
    n = tonumber(n)
    if not n or n ~= n then return TL.MIN_KILLS end
    return math.max(TL.MIN_KILLS, math.min(TL.MAX_KILLS, math.floor(n)))
end

function TL.IsFavorite(id) return TL.Settings().favorites[id] ~= nil end
function TL.SetFavorite(id, on)
    id = ns.Prices and ns.Prices.ItemID(id)
    if not id then return false end
    TL.Settings().favorites[id] = on and stamp() or nil
    return true
end
function TL.ToggleFavorite(id)
    local on = not TL.IsFavorite(id)
    TL.SetFavorite(id, on)
    return on
end

-- ------------------------------------------------------------------ prices and their history
-- The current AH price of one piece (NgcFarm's price source and its rules) and its meta, or nil.
function TL.Price(id)
    local P = ns.Prices
    if not (P and P.Market) then return nil end
    local p, meta = P.Market(id)
    if price(p) then return p, type(meta) == 'table' and meta or nil end
end

-- Prices are comparable only within one context: the provider, its field (market / min, the TSM
-- price key) and the realm key.
function TL.Context(meta)
    if type(meta) ~= 'table' then return nil end
    local provider = meta.provider or meta.source
    if provider == nil then return nil end
    return table.concat({tostring(provider), tostring(meta.field or '-'), tostring(meta.realm or '-')}, '|')
end

-- When the quote was made: the scan time when the source has one, else now.
local function quotedAt(meta, t)
    if type(meta) == 'table' then
        if type(meta.seen) == 'number' and meta.seen > 0 then return meta.seen end
        if type(meta.age) == 'number' and meta.age >= 0 then return (t or stamp()) - meta.age end
    end
    return t or stamp()
end

-- Add the price to the item's history (only when it differs from its last point). Returns the list.
function TL.RecordPrice(id, p, meta, t)
    local ctx = TL.Context(meta)
    if not (ctx and price(p) and type(id) == 'number') then return nil end
    local all = TL.Settings().prices
    local byItem = all[ctx]
    if type(byItem) ~= 'table' then byItem = {}; all[ctx] = byItem end
    local list = byItem[id]
    if type(list) ~= 'table' then list = {}; byItem[id] = list end
    local last = list[#list]
    if type(last) == 'table' and last[1] == p then return list end
    list[#list + 1] = {p, quotedAt(meta, t)}
    while #list > TL.HISTORY do table.remove(list, 1) end
    return list
end

-- Change of the current price against the previous distinct price of the same context:
-- {pct, prev, at} or nil (no earlier valid price: shown as "—", never 0%).
function TL.Change(id, p, meta)
    local ctx = TL.Context(meta)
    local byItem = ctx and TL.Settings().prices[ctx]
    local list = type(byItem) == 'table' and byItem[id]
    if not (price(p) and type(list) == 'table') then return nil end
    local n = #list
    if n == 0 then return nil end
    local prev
    if type(list[n]) == 'table' and list[n][1] == p then prev = list[n - 1] else prev = list[n] end
    if type(prev) ~= 'table' or not price(prev[1]) or prev[1] == p then return nil end
    return {pct = (p - prev[1]) / prev[1], prev = prev[1], at = prev[2]}
end

-- ------------------------------------------------------------------ the pairs NPC - item
-- Qualifying pairs of one scope (all zones, or one zone key) and threshold, built from the loot
-- log once per change of the log (its revision): {[itemID] = {source, ...}}, each source
-- {npc, method, kills, pieces, hits, perKill, chance}. Prices are not part of it.
local cache
function TL.Invalidate() cache = nil end
function TL.Pairs(zone, minKills)
    local L = ns.LootLog
    minKills = TL.ClampKills(minKills)
    local key = tostring(L and L.Rev() or 0) .. '|' .. tostring(zone) .. '|' .. minKills
    if cache and cache.key == key then return cache.pairs, cache.under end
    local out, under = {}, {}
    for _, npc in ipairs(L and L.NPCs() or {}) do
        local sample = L.Sample(npc, zone)
        local best = 0
        for _, part in ipairs({{'loot', sample.obs, sample.items}, {'skin', sample.skin.obs, sample.skin.items}}) do
            local method, obs, items = part[1], part[2], part[3]
            if obs >= minKills then
                for id, h in pairs(items) do
                    local pieces, hits = tonumber(h[2]) or 0, math.min(tonumber(h[1]) or 0, obs)
                    if pieces > 0 then
                        local list = out[id]
                        if not list then list = {}; out[id] = list end
                        list[#list + 1] = {npc = npc, method = method, kills = obs, pieces = pieces, hits = hits,
                            perKill = pieces / obs, chance = hits / obs}
                    end
                end
            end
            if obs > best then best = obs end
        end
        if best > 0 and best < minKills then under[#under + 1] = {npc = npc, kills = best} end
    end
    -- The best source first: most pieces per kill (the price of one item is the same for all its
    -- sources), then the bigger sample, corpse loot before Skinning, the lower NPC id.
    for _, list in pairs(out) do
        table.sort(list, function(a, b)
            if a.perKill ~= b.perKill then return a.perKill > b.perKill end
            if a.kills ~= b.kills then return a.kills > b.kills end
            if a.method ~= b.method then return a.method == 'loot' end
            return a.npc < b.npc
        end)
    end
    table.sort(under, function(a, b) if a.kills ~= b.kills then return a.kills > b.kills end return a.npc < b.npc end)
    cache = {key = key, pairs = out, under = under}
    return out, under
end

-- ------------------------------------------------------------------ the list
function TL.ItemName(id)
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    local name, _, quality = call(info, id)
    if public(name) and type(name) == 'string' and name ~= '' then return name, public(quality) and quality or nil end
    if C_Item then call(C_Item.RequestLoadItemDataByID, id) end
    return nil
end

local function matches(name, search)
    if type(search) ~= 'string' or search == '' then return true end
    if not name then return false end
    return name:lower():find(search:lower(), 1, true) ~= nil
end

-- opts: {view = 'top'/'favorites', sort = 'value'/'price', minKills, zone (nil = all zones, or a
-- zone key), search, now}. Returns {items, view, sort, minKills, zone, ranked, priced, under}:
-- items = {{id, name, quality, price, meta, change, best, sources (at most MAX_SOURCES), more,
-- value, favorite}}; ranked = items that could be ranked (a price and a qualifying source).
function TL.Build(opts)
    opts = opts or {}
    local set = TL.Settings()
    local view = TL.VIEWS[opts.view] and opts.view or set.view
    local sort = TL.SORTS[opts.sort] and opts.sort or set.sort
    local minKills = TL.ClampKills(opts.minKills or set.minKills)
    local pairsOf, under = TL.Pairs(opts.zone, minKills)
    local ids, seen = {}, {}
    for id in pairs(pairsOf) do if not seen[id] then seen[id] = true; ids[#ids + 1] = id end end
    for id in pairs(set.favorites) do
        id = tonumber(id)
        if id and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
    end
    table.sort(ids)
    local t = opts.now or stamp()
    local all, ranked, unpriced = {}, 0, 0
    for _, id in ipairs(ids) do
        local favorite = set.favorites[id] ~= nil
        if view == 'favorites' and not favorite then
            -- not shown
        else
            local name, quality = TL.ItemName(id)
            if matches(name, opts.search) then
                local p, meta = TL.Price(id)
                if p then TL.RecordPrice(id, p, meta, t) end
                local list = pairsOf[id] or {}
                local e = {id = id, name = name, quality = quality, price = p, meta = meta, favorite = favorite,
                    change = p and TL.Change(id, p, meta) or nil, best = list[1], sources = {}, more = math.max(0, #list - TL.MAX_SOURCES)}
                for i = 1, math.min(#list, TL.MAX_SOURCES) do
                    local src = {}
                    for k, v in pairs(list[i]) do src[k] = v end
                    src.value = p and src.perKill * 100 * p or nil
                    e.sources[i] = src
                end
                if e.best then e.best = e.sources[1] end
                e.value = e.best and e.best.value or nil
                if p and e.best then ranked = ranked + 1 elseif e.best then unpriced = unpriced + 1 end
                if view == 'favorites' or (p and e.best) then all[#all + 1] = e end
            end
        end
    end
    -- A stable order: equal results go by the other number, then the item id.
    local function key(e) if sort == 'price' then return e.price, e.value end return e.value, e.price end
    table.sort(all, function(a, b)
        local a1, a2 = key(a)
        local b1, b2 = key(b)
        if a1 ~= b1 then
            if a1 == nil then return false end
            if b1 == nil then return true end
            return a1 > b1
        end
        if a2 ~= b2 then
            if a2 == nil then return false end
            if b2 == nil then return true end
            return a2 > b2
        end
        return a.id < b.id
    end)
    if view == 'top' then for i = #all, TL.TOP + 1, -1 do all[i] = nil end end
    return {items = all, view = view, sort = sort, minKills = minKills, zone = opts.zone, ranked = ranked, unpriced = unpriced, under = under}
end

-- Saved farms with this NPC among their mobs (killed in them): {{id, name}} by name. Nothing is made.
function TL.FarmsOf(npc)
    local R = ns.Recorder
    local out = {}
    for _, f in ipairs(R and R.List and R.List() or {}) do
        for _, n in ipairs(type(f.npcs) == 'table' and f.npcs or {}) do
            if type(n) == 'table' and n.id == npc and (type(n.count) ~= 'number' or n.count > 0) then
                out[#out + 1] = {id = f.id, name = tostring(f.name or ('Farm ' .. tostring(f.id)))}
                break
            end
        end
    end
    table.sort(out, function(a, b) if a.name:lower() ~= b.name:lower() then return a.name:lower() < b.name:lower() end return (tonumber(a.id) or 0) < (tonumber(b.id) or 0) end)
    return out
end

-- Where a source was observed: the zone of the scope, or its zone with most observations
-- ("Subzone, Zone", "+n" more zones).
function TL.PlaceText(npc, zone)
    local L = ns.LootLog
    local places = L and L.Places(npc) or {}
    local pick
    if zone ~= nil then
        for _, p in ipairs(places) do if p.key == zone then pick = p end end
    else pick = places[1] end
    if not pick then return '—' end
    local s = pick.sub and (pick.sub .. ', ' .. pick.name) or pick.name
    if zone == nil and #places > 1 then s = s .. string.format(' (+%d)', #places - 1) end
    return s
end
