local _, ns = ...
local P = {}
ns.Prices = P
_G.NgcFarm = ns

local function number(v, zero)
    return type(v) == 'number' and v == v and v >= (zero and 0 or 1) and v <= 2147483647
end

function P.ItemID(item)
    local id = type(item) == 'number' and item or type(item) == 'string' and tonumber(item:match('item:(%d+)') or item:match('^%s*(%d+)%s*$'))
    if number(id) and id < 10000000 and id == math.floor(id) then return id end
end

local function safe(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c, d, e, f, g, h, i, j, k = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h, i, j, k end
end

function P.RealmKey()
    -- Blackthornes knows the remembered realm when the client returns blank.
    local bts = _G.BlackthornesTS
    local config = bts and bts.Config
    local key = config and safe(config.GetRealmKey, config)
    if type(key) == 'string' and not key:find('^UnknownRealm%-') then return key end
    local realm, faction = safe(GetRealmName), safe(UnitFactionGroup, 'player')
    if type(realm) == 'string' and realm ~= '' and type(faction) == 'string' and faction ~= '' then
        return realm .. '-' .. faction
    end
    return nil -- Never silently pick another realm or faction.
end

local function database()
    local bts = _G.BlackthornesTS
    return bts and bts.db or _G.BlackthornesTSDB
end

local function record(db, section, key, id)
    local t = type(db) == 'table' and db[section]
    if key then t = type(t) == 'table' and t[key] end
    local row = type(t) == 'table' and t[id]
    return type(row) == 'table' and row or nil
end

local function choose(live, imported, field, stamp, zero)
    local a = live and number(live[field], zero)
    local b = imported and number(imported[field], zero)
    local at = live and type(live[stamp]) == 'number' and live[stamp] or 0
    local bt = imported and type(imported[stamp]) == 'number' and imported[stamp] or 0
    if a and (not b or at >= bt) then return live, 'Blackthornes: live DB' end
    if b then return imported, 'Blackthornes: imported file' end
end

-- Price source chosen in Options: Blackthornes TS (live DB + imported snapshot),
-- Auctionator (its last scanned price; age only in whole days) or
-- TradeSkillMaster (AuctionDB from the TSM app, through TSM_API).
P.SOURCES = {'blackthornes', 'auctionator', 'tsm'}
P.SOURCE_NAMES = {blackthornes = 'Blackthornes TS', auctionator = 'Auctionator', tsm = 'TradeSkillMaster'}
-- TSM price sources offered in Options (AuctionDB keys).
P.TSM_PRICES = {'dbmarket', 'dbminbuyout', 'dbrecent', 'dbregionmarketavg'}
P.TSM_PRICE_NAMES = {dbmarket = 'DBMarket', dbminbuyout = 'DBMinBuyout', dbrecent = 'DBRecent', dbregionmarketavg = 'DBRegionMarketAvg'}
local CALLER = 'NgcFarm'

function P.Source()
    local s = type(NgcFarmDB) == 'table' and NgcFarmDB.priceSource
    return (s == 'auctionator' or s == 'tsm') and s or 'blackthornes'
end

function P.TSMPrice()
    local key = type(NgcFarmDB) == 'table' and NgcFarmDB.tsmPrice
    return P.TSM_PRICE_NAMES[key] and key or 'dbmarket'
end

local function tsm()
    local api = _G.TSM_API
    if type(api) == 'table' and type(api.GetCustomPriceValue) == 'function' then return api end
end

-- When the TSM app data was downloaded: TSM_AppHelper hands it to TSM through
-- TSM_APPHELPER_LOAD_DATA while the addons load (NgcFarm loads after TSM and
-- before TSM_AppHelper). Only the download time is read; TSM gets every call.
P.tsmDownloads = {realm = nil, region = nil}
do
    local original = _G.TSM_APPHELPER_LOAD_DATA
    if type(original) == 'function' then
        _G.TSM_APPHELPER_LOAD_DATA = function(tag, realmOrRegion, data, ...)
            pcall(function()
                if type(tag) ~= 'string' or type(data) ~= 'string' or not tag:find('^AUCTIONDB_') then return end
                local at = tonumber(data:sub(1, 80):match('downloadTime=(%d+)'))
                if not at then return end
                local kind = tag:find('REGION') and 'region' or 'realm'
                P.tsmDownloads[kind] = math.max(P.tsmDownloads[kind] or 0, at)
            end)
            return original(tag, realmOrRegion, data, ...)
        end
    end
end

local function auctionator()
    local a = _G.Auctionator
    local api = type(a) == 'table' and type(a.API) == 'table' and a.API.v1
    if type(api) == 'table' and type(api.GetAuctionPriceByItemID) == 'function' then return api end
end

function P.SourceAvailable(name)
    if name == 'auctionator' then return auctionator() ~= nil end
    if name == 'tsm' then return tsm() ~= nil end
    return database() ~= nil or ns.ImportedPrices ~= nil
end

local function auctionatorMarket(id)
    local api = auctionator()
    if not api then return nil, 'auctionator-unavailable' end
    local price = safe(api.GetAuctionPriceByItemID, CALLER, id)
    if not number(price) then return nil, 'no-market-price' end
    local days = type(api.GetAuctionAgeByItemID) == 'function' and safe(api.GetAuctionAgeByItemID, CALLER, id) or nil
    if not number(days, true) then days = nil end
    return price, {source = 'Auctionator', provider = 'auctionator', realm = P.RealmKey(), field = 'last scan', days = days,
        age = days and days * 86400 or nil, stale = days == nil or days >= 2}
end

local function tsmAge(priceKey)
    local at = P.tsmDownloads[priceKey:find('region') and 'region' or 'realm']
    local now = safe(time)
    return at and now and math.max(0, now - at) or nil
end

local function tsmMarket(id)
    local api = tsm()
    if not api then return nil, 'tsm-unavailable' end
    local key = P.TSMPrice()
    local price = safe(api.GetCustomPriceValue, key, 'i:' .. id)
    if not number(price) then return nil, 'no-market-price' end
    local age = tsmAge(key)
    return price, {provider = 'tsm', source = 'TradeSkillMaster (' .. P.TSM_PRICE_NAMES[key] .. ')', realm = P.RealmKey(), field = key,
        age = age, stale = age == nil or age > 172800}
end

local function blackthornesMarket(id)
    local key = P.RealmKey()
    if not key then return nil, 'realm-unavailable' end
    local a = record(database(), 'prices', key, id)
    local b = record(ns.ImportedPrices, 'prices', key, id)
    -- Prefer the newest usable observation; market falls back to min as in GetScanValue.
    local function usable(r)
        if not r then return nil end
        local field = number(r.market) and 'market' or number(r.min) and 'min'
        if field then return {value = r[field], seen = r.seen, field = field, quantity = r.quantity, scans = r.scans} end
    end
    local row, source = choose(usable(a), usable(b), 'value', 'seen')
    if not row then return nil, 'no-market-price' end
    local now = safe(time)
    local age = now and type(row.seen) == 'number' and math.max(0, now - row.seen) or nil
    return row.value, {source = source, provider = 'blackthornes', realm = key, field = row.field, seen = row.seen,
        age = age, stale = not age or age > 172800, quantity = row.quantity, scans = row.scans}
end

local MARKETS = {tsm = tsmMarket, auctionator = auctionatorMarket, blackthornes = blackthornesMarket}
P.FALLBACK_ORDER = {'tsm', 'auctionator', 'blackthornes'}
-- Options -> Price fallback (on by default): an item the chosen source has no price
-- for takes the next source that has one (TSM, Auctionator, Blackthornes); then vendor.
function P.FallbackEnabled() return not (type(NgcFarmDB) == 'table' and NgcFarmDB.priceFallback == false) end

function P.Market(item)
    local id = P.ItemID(item)
    if not id then return nil, 'invalid-item' end
    local primary = P.Source()
    local price, meta = (MARKETS[primary] or blackthornesMarket)(id)
    if price or not P.FallbackEnabled() then return price, meta end
    for _, name in ipairs(P.FALLBACK_ORDER) do
        if name ~= primary then
            local p2, m2 = MARKETS[name](id)
            if p2 then
                if type(m2) == 'table' then m2.fallback = true; m2.source = tostring(m2.source) .. ' (fallback)' end
                return p2, m2
            end
        end
    end
    return nil, meta
end

-- Building tooltip data is expensive: remember each item's sell price (misses
-- are retried after a minute, e.g. when item data was not loaded yet).
local sellCache, sellMiss = {}, {}
local function tooltipSellPrice(id)
    if sellCache[id] ~= nil then return sellCache[id] end
    local clock = safe(GetTime) or 0
    if sellMiss[id] and clock >= sellMiss[id] and clock - sellMiss[id] < 60 then return nil end
    local price = P.TooltipSellPrice(id)
    if price ~= nil then sellCache[id] = price else sellMiss[id] = clock end
    return price
end

function P.TooltipSellPrice(id)
    local data = C_TooltipInfo and safe(C_TooltipInfo.GetItemByID, id)
    if type(data) ~= 'table' or type(data.lines) ~= 'table' then return nil end
    local lineTypes = _G.Enum and _G.Enum.TooltipDataLineType
    local sellType = type(lineTypes) == 'table' and lineTypes.SellPrice or 11
    for _, line in ipairs(data.lines) do
        if type(line) == 'table' then
            local kind, price = line.type, line.price
            -- Earlier client builds expose tooltip fields through args.
            if type(line.args) == 'table' then
                for _, arg in ipairs(line.args) do
                    if type(arg) == 'table' then
                        if arg.field == 'type' and kind == nil then kind = arg.intVal end
                        if arg.field == 'price' and price == nil then price = arg.intVal end
                    end
                end
            end
            if kind == sellType and number(price, true) then return price end
        end
    end
end

function P.Vendor(item)
    local id = P.ItemID(item)
    if not id then return nil, 'invalid-item' end
    local row, source = choose(record(database(), 'vendorPaid', nil, id),
        record(ns.ImportedPrices, 'vendorPaid', nil, id), 'pay', 'at', true)
    if row then return row.pay, {source = source, field = 'vendorPaid.pay', seen = row.at} end
    -- Forever may override the Classic sellPrice returned by item info.
    local tooltip = tooltipSellPrice(id)
    if tooltip ~= nil then return tooltip, {source = 'WoW item tooltip', field = 'tooltipSellPrice'} end
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    local name, _, _, _, _, _, _, _, _, _, sell = safe(info, id)
    if name and number(sell, true) then return sell, {source = 'WoW item info (fallback)', field = 'sellPrice'} end
    if C_Item then safe(C_Item.RequestLoadItemDataByID, id) end
    P.waiting[id] = true
    return nil, 'no-vendor-price'
end

-- Items quoted before their item data had loaded (no quality or vendor price yet):
-- only their arrival (GET_ITEM_INFO_RECEIVED) is worth recalculating for.
P.waiting = {}

-- Quotes are reused for 5 s (one ranking asks for the same items thousands of
-- times); new AH scans, item data, fee or source changes still show up quickly.
-- quoteCache[id][count][quality][fee] = {quote, error}, for one price context
-- (source, TSM price, realm); the realm is looked up once per 5 s window.
local quoteCache, quoteAt, quoteRealm, quoteSource, quoteTSM = {}, -math.huge, nil, nil, nil
function P.InvalidateQuotes() quoteCache, quoteAt = {}, -math.huge end

-- Item data arrived: forget that item's quotes and vendor-price miss. true when
-- the item had been quoted without its data (values may change now).
function P.ItemInfoReceived(id)
    id = P.ItemID(id)
    if not id then return false end
    quoteCache[id] = nil
    sellMiss[id] = nil
    if not P.waiting[id] then return false end
    P.waiting[id] = nil
    return true
end

local NIL = {}
local function child(t, key)
    local c = t[key]
    if not c then c = {}; t[key] = c end
    return c
end

function P.Quote(item, count, quality, fee)
    local id = P.ItemID(item)
    -- NaN cannot be a table key (QuoteNow rejects it anyway).
    if not id or count ~= count or fee ~= fee then return P.QuoteNow(item, count, quality, fee) end
    local clock = safe(GetTime) or 0
    local realm = quoteRealm
    if clock < quoteAt or clock - quoteAt >= 5 then realm = tostring(P.RealmKey()); quoteAt = clock; quoteCache = {} end
    local source = P.Source()
    local tsmPrice = source == 'tsm' and P.TSMPrice() or ''
    if realm ~= quoteRealm or source ~= quoteSource or tsmPrice ~= quoteTSM then
        quoteCache, quoteRealm, quoteSource, quoteTSM = {}, realm, source, tsmPrice
    end
    local slot = child(child(child(quoteCache, id), count or 1), quality == nil and NIL or quality)
    local key = fee or .05
    local hit = slot[key]
    if hit then return hit[1], hit[2] end
    local q, err = P.QuoteNow(item, count, quality, fee)
    slot[key] = {q, err}
    return q, err
end

-- No missing price is treated as zero. AH is an estimate before deposit losses.
function P.QuoteNow(item, count, quality, fee)
    if not P.ItemID(item) then return nil, 'invalid-item' end
    count, fee = count or 1, fee or 0.05
    if not number(count, true) or count ~= math.floor(count) or type(fee) ~= 'number' or fee ~= fee or fee < 0 or fee > 1 then
        return nil, 'invalid-quantity-or-fee'
    end
    local vendor, vm = P.Vendor(item)
    local market, am = P.Market(item)
    if quality == nil then
        local info = C_Item and C_Item.GetItemInfo or GetItemInfo
        local _, _, q = safe(info, P.ItemID(item))
        quality = q
        if quality == nil then P.waiting[P.ItemID(item)] = true end
    end
    local net = market and math.floor(market * count * (1 - fee))
    local sell = vendor and vendor * count
    local route, total
    if quality == 0 then
        route, total = 'vendor', sell
    elseif quality == nil then
        route = 'quality-unknown'
    elseif net and (not sell or net > sell) then
        route, total = 'auction', net
    else
        route, total = 'vendor', sell
    end
    return {itemID = P.ItemID(item), count = count, vendorUnit = vendor, marketUnit = market, quality = quality,
        vendorTotal = sell, auctionNet = net, route = route, total = total, vendorMeta = vm, marketMeta = am}
end

-- Age of the AH data for this realm/faction: newest live Blackthornes scan and
-- the imported snapshot. The live table is scanned at most every 30 seconds.
local liveCache, auctionatorCache

-- Items the addon values (3.0): the items of your saved farms and of the current session - what
-- you really looted, never a drop table.
local function trackedItems()
    local ids, seen = {}, {}
    local function add(items)
        for id in pairs(type(items) == 'table' and items or {}) do
            id = P.ItemID(id)
            if id and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
        end
    end
    local db = type(NgcFarmDB) == 'table' and NgcFarmDB or {}
    for _, farm in ipairs(type(db.customFarms) == 'table' and db.customFarms or {}) do
        if type(farm) == 'table' then add(farm.items) end
    end
    local s = ns.Session and ns.Session.Current and ns.Session.Current()
    if type(s) == 'table' then add(s.items) end
    table.sort(ids)
    return ids
end
P.TrackedItems = trackedItems

-- Auctionator has no global scan time: report the freshest age (days) among your looted items.
local function auctionatorStatus(clock)
    local api = auctionator()
    if not api then return {source = 'auctionator', unavailable = true} end
    if auctionatorCache and clock >= auctionatorCache.at and clock - auctionatorCache.at < 30 then return auctionatorCache.value end
    local ids, priced, days = trackedItems(), 0, nil
    for _, id in ipairs(ids) do
        if number(safe(api.GetAuctionPriceByItemID, CALLER, id)) then
            priced = priced + 1
            local d = type(api.GetAuctionAgeByItemID) == 'function' and safe(api.GetAuctionAgeByItemID, CALLER, id)
            if number(d, true) and (not days or d < days) then days = d end
        end
    end
    local value = {source = 'auctionator', priced = priced, tracked = #ids, days = days}
    auctionatorCache = {at = clock, value = value}
    return value
end

-- TSM: how many of your looted items have a price, and the age of the app data.
local tsmCache
local function tsmStatus(clock)
    local api = tsm()
    if not api then return {source = 'tsm', unavailable = true} end
    local key = P.TSMPrice()
    if tsmCache and tsmCache.key == key and clock >= tsmCache.at and clock - tsmCache.at < 30 then return tsmCache.value end
    local ids, priced = trackedItems(), 0
    for _, id in ipairs(ids) do
        if number(safe(api.GetCustomPriceValue, key, 'i:' .. id)) then priced = priced + 1 end
    end
    local value = {source = 'tsm', priced = priced, tracked = #ids, key = key, age = tsmAge(key)}
    tsmCache = {at = clock, key = key, value = value}
    return value
end

function P.InvalidateStatus() liveCache, auctionatorCache, tsmCache = nil, nil, nil; P.InvalidateQuotes() end

function P.DataStatus()
    local key, now, clock = P.RealmKey(), safe(time), safe(GetTime) or 0
    if P.Source() == 'auctionator' then return auctionatorStatus(clock) end
    if P.Source() == 'tsm' then return tsmStatus(clock) end
    local live
    if liveCache and liveCache.key == key and clock >= liveCache.at and clock - liveCache.at < 30 then
        live = liveCache.value
    else
        local db = database()
        local rows = key and type(db) == 'table' and type(db.prices) == 'table' and db.prices[key]
        if type(rows) == 'table' then
            for _, row in pairs(rows) do
                local seen = type(row) == 'table' and row.seen
                if type(seen) == 'number' and seen == seen and (not live or seen > live) then live = seen end
            end
        end
        liveCache = {key = key, at = clock, value = live}
    end
    local scanned = ns.ImportedPrices and ns.ImportedPrices.scanned
    local imported = key and type(scanned) == 'table' and tonumber(scanned[key]) or nil
    local newest = math.max(live or 0, imported or 0)
    if newest <= 0 then newest = nil end
    local age = newest and now and math.max(0, now - newest) or nil
    return {realm = key, live = live, imported = imported, newest = newest, age = age,
        source = newest and live == newest and 'live' or newest and 'imported' or nil, provider = 'blackthornes'}
end

function P.Basket(items, minutes, fee)
    if type(minutes) ~= 'number' or minutes ~= minutes or minutes <= 0 or minutes == math.huge then return nil end
    local result = {total = 0, vendor = 0, auction = 0, unknown = 0, stale = 0}
    for id, count in pairs(items) do
        local q = P.Quote(id, count, nil, fee)
        if q and q.total then
            result.total = result.total + q.total
            result[q.route] = result[q.route] + q.total
            if q.route == 'auction' and q.marketMeta.stale then result.stale = result.stale + count end
        else result.unknown = result.unknown + count end
    end
    result.perHour = result.total * 60 / minutes
    return result
end

-- 2.24: the same items by the game's item quality, for the session window. The very quotes
-- P.Basket adds up (P.Quote, cached), so the quality values always sum to the basket's total.
-- Returns {count = all pieces, pending = pieces whose item data (quality) has not loaded yet,
-- qualities = {[quality] = {count = pieces, value = copper, unknown = pieces without a price}}}.
-- A pending item keeps its pieces and joins its quality once the data arrives (the session
-- recalculates on GET_ITEM_INFO_RECEIVED): never lost, never counted twice. A missing price is
-- never taken as zero: those pieces are counted in unknown, their value left out.
function P.Breakdown(items, fee)
    local out = {count = 0, pending = 0, qualities = {}}
    for id, count in pairs(type(items) == 'table' and items or {}) do
        if type(count) == 'number' and count > 0 then
            out.count = out.count + count
            local q = P.Quote(id, count, nil, fee)
            local quality = q and q.quality
            if type(quality) ~= 'number' then
                out.pending = out.pending + count
            else
                local row = out.qualities[quality]
                if not row then row = {count = 0, value = 0, unknown = 0}; out.qualities[quality] = row end
                row.count = row.count + count
                if q.total then row.value = row.value + q.total else row.unknown = row.unknown + count end
            end
        end
    end
    return out
end

-- Pick up new Auctionator scans as they are stored.
local function registerAuctionator()
    local api = auctionator()
    if not api or P.auctionatorRegistered or type(api.RegisterForDBUpdate) ~= 'function' then return end
    P.auctionatorRegistered = safe(api.RegisterForDBUpdate, CALLER, function()
        P.InvalidateStatus()
        if ns.Session then ns.Session.Invalidate() end
        if ns.UI then ns.UI.dirty = true end
    end) ~= false
end
local sourceEvents = CreateFrame('Frame')
sourceEvents:RegisterEvent('PLAYER_LOGIN')
sourceEvents:SetScript('OnEvent', registerAuctionator)
