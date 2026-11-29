local _, ns = ...
-- What really happens while you farm (needs a running session):
--  * coins looted (chat money messages) and which items came from Skinning,
--    so the session splits into Coins / Corpse loot / Skins;
--  * kills (each corpse once) and "busy" time (in combat, casting Skinning or
--    looting), giving your own kill rates for the rankings (calibration);
--  * per-NPC drop counts from the loot window, shown next to the Classic
--    baseline and optionally blended into the values (observed drop rates).
-- Saved in NgcFarmDB.calibration and NgcFarmDB.observed.
local T = {K = 10, MIN_KILLS = 5, MIN_CALIBRATION = 20, MAX_SAMPLES = 30, SKIN_WINDOW = 2.5, PENDING_SECONDS = 15,
    MIN_NEW_ITEM = 3, MAX_NPCS = 400}
ns.Tracker = T

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h end
end
local function public(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
local function number(v) return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge end
local function now() return call(GetTime) or 0 end
local function session() return ns.Session and ns.Session.Current and ns.Session.Current() end
local function running() return ns.Session and ns.Session.IsRunning and ns.Session.IsRunning() end
local function db() return type(NgcFarmDB) == 'table' and NgcFarmDB or nil end

-- Money ---------------------------------------------------------------------
local function amount(text, format, fallback)
    local pattern = (type(format) == 'string' and format or fallback):gsub('%%d', '(%%d+)')
    local n = text:match(pattern)
    return tonumber(n) or 0
end

-- "1 Gold, 2 Silver, 3 Copper" (any order or subset) -> copper.
function T.ParseCoins(text)
    if type(text) ~= 'string' or not public(text) then return 0 end
    text = text:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
    return amount(text, GOLD_AMOUNT, '%d Gold') * 10000 + amount(text, SILVER_AMOUNT, '%d Silver') * 100
        + amount(text, COPPER_AMOUNT, '%d Copper')
end

local function selfMoneyPattern(format)
    if type(format) ~= 'string' then return nil end
    return '^' .. format:gsub('([%(%)%.%%%+%-%*%?%[%]%^%$])', '%%%1'):gsub('%%%%s', '(.+)') .. '$'
end

-- Your own coin loot (alone or your share in a group); others' loot is ignored.
function T.MoneyFromChat(message)
    if type(message) ~= 'string' or not public(message) then return 0 end
    for _, format in ipairs({YOU_LOOT_MONEY or 'You loot %s', LOOT_MONEY_SPLIT or 'Your share of the loot is %s.',
        YOU_LOOT_MONEY_GUILD, LOOT_MONEY_SPLIT_GUILD}) do
        local pattern = selfMoneyPattern(format)
        local coins = pattern and message:match(pattern)
        if coins then return T.ParseCoins(coins) end
    end
    return 0
end

-- Skinning items ------------------------------------------------------------
-- Cloth for the Cloth farm type: Linen, Wool, Silk, Mageweave, Runecloth, Felcloth.
T.CLOTH = {[2589] = true, [2592] = true, [4306] = true, [4338] = true, [14047] = true, [14256] = true}
function T.IsClothItem(id) return T.CLOTH[id] == true end

local skinItems
function T.IsSkinItem(id)
    if not skinItems then
        skinItems = {[2934] = true}
        for _, spot in ipairs(ns.Spots or {}) do for _, item in ipairs(spot.skin or {}) do skinItems[item.id] = true end end
        for _, npc in pairs(ns.RouteData and ns.RouteData.npcs or {}) do
            for _, item in ipairs(npc.skin or {}) do skinItems[item.id] = true end
        end
    end
    return skinItems[id] == true
end

local skinningName
local function isSkinning(spellID)
    if not public(spellID) then return false end
    skinningName = skinningName or (C_Spell and call(C_Spell.GetSpellName, 8613)) or call(GetSpellInfo, 8613) or 'Skinning'
    local name = (C_Spell and call(C_Spell.GetSpellName, spellID)) or call(GetSpellInfo, spellID)
    return spellID == 8613 or (public(name) and name == skinningName)
end

-- Busy time: in combat, casting Skinning or with the loot window open ---------
local busy = {combat = false, cast = false, loot = false, since = nil}
local function busyTick()
    local s = session()
    local t = now()
    if busy.since and s and running() then s.busy = (s.busy or 0) + math.max(0, t - busy.since) end
    busy.since = (busy.combat or busy.cast or busy.loot) and t or nil
end
function T.SetBusy(key, value)
    busyTick()
    busy[key] = value and true or false
    busy.since = (busy.combat or busy.cast or busy.loot) and now() or nil
end
function T.Resync() busy.since = (busy.combat or busy.cast or busy.loot) and now() or nil end
function T.Busy() busyTick(); local s = session(); return s and s.busy or 0 end

-- Observed drops ------------------------------------------------------------
local function observedStore()
    local d = db()
    if not d then return nil end
    if type(d.observed) ~= 'table' then d.observed = {} end
    return d.observed
end

function T.Observed(npc)
    local store = type(NgcFarmDB) == 'table' and type(NgcFarmDB.observed) == 'table' and NgcFarmDB.observed
    local o = store and store[npc]
    return type(o) == 'table' and o or nil
end

local function observedEntry(npc)
    local store = observedStore()
    if not store or not npc then return nil end
    local o = store[npc]
    if type(o) ~= 'table' then
        local count = 0
        for _ in pairs(store) do count = count + 1 end
        if count >= T.MAX_NPCS then return nil end
        o = {kills = 0, skins = 0, copper = 0, loot = {}, skin = {}}
        store[npc] = o
    end
    return o
end

function T.Reset(npc)
    local store = observedStore()
    if not store then return end
    if npc then store[npc] = nil else NgcFarmDB.observed = {} end
    if ns.Routes and ns.Routes.ClearCache then ns.Routes.ClearCache() end
end

-- "you 38% (34)": your own chance for this item from this NPC, or nil.
function T.ObservedRate(npc, itemID, section)
    local o = T.Observed(npc)
    if not o then return nil end
    local trials = section == 'skin' and o.skins or o.kills
    if not number(trials) or trials <= 0 then return nil end
    local hit = (section == 'skin' and o.skin or o.loot)[itemID]
    local n, q = hit and hit[1] or 0, hit and hit[2] or 0
    return n / trials, trials, n > 0 and q / n or nil
end

-- A copy of an NPC's loot/skin table blended with your own drops (needs
-- MIN_KILLS kills or skins). chance' = (baseline * K + drops) / (K + kills);
-- items the baseline lacks join after MIN_NEW_ITEM drops.
function T.Blend(npc, list, section)
    local o = T.Observed(npc)
    local trials = o and (section == 'skin' and o.skins or o.kills)
    if not number(trials) or trials < T.MIN_KILLS then return list end
    local hits, K, out, known = (section == 'skin' and o.skin or o.loot) or {}, T.K, {}, {}
    for _, item in ipairs(list or {}) do
        local hit = hits[item.id]
        local n, q = hit and hit[1] or 0, hit and hit[2] or 0
        local copy = {}
        for k, v in pairs(item) do copy[k] = v end
        copy.baseChance, copy.baseQuantity = item.chance, item.quantity
        copy.chance = (item.chance * K + n) / (K + trials)
        copy.quantity = (item.quantity * K + q) / (K + n)
        copy.observed = {drops = n, trials = trials}
        out[#out + 1] = copy
        known[item.id] = true
    end
    for id, hit in pairs(hits) do
        if not known[id] and number(hit[1]) and hit[1] >= T.MIN_NEW_ITEM then
            local info = C_Item and C_Item.GetItemInfo or GetItemInfo
            local name, _, quality = call(info, id)
            out[#out + 1] = {id = id, name = public(name) and name or ('Item ' .. id), quality = public(quality) and quality or nil,
                chance = hit[1] / (K + trials), quantity = hit[2] / hit[1], baseChance = 0, baseQuantity = 0,
                observed = {drops = hit[1], trials = trials}, observedOnly = true}
        end
    end
    table.sort(out, function(a, b) return a.chance * a.quantity > b.chance * b.quantity end)
    return out
end

-- Calibration ----------------------------------------------------------------
local function samples()
    local d = db()
    if not d then return {} end
    if type(d.calibration) ~= 'table' then d.calibration = {} end
    if type(d.calibration.samples) ~= 'table' then d.calibration.samples = {} end
    return d.calibration.samples
end

local killed = {}        -- GUID -> GetTime once counted as a kill (loot window or nameplate death)
local combatEndedAt      -- GetTime when you last left combat (see T.Fighting)

-- GUID memory is bounded (2.17): corpses older than RECENT_GUID_SECONDS are forgotten, and at
-- most MAX_GUIDS of each list are kept (the oldest go first). Only what deduplication and the
-- session boundary need: no combat log, no per-GUID history.
T.MAX_GUIDS, T.RECENT_GUID_SECONDS = 600, 1800
local function remember(set, guid, t)
    set[guid] = t or now()
    set.n = (set.n or 0) + 1
    if set.n <= T.MAX_GUIDS then return end
    local list, cut = {}, (t or now()) - T.RECENT_GUID_SECONDS
    for key, at in pairs(set) do
        if key ~= 'n' then
            if type(at) ~= 'number' or at < cut then set[key] = nil else list[#list + 1] = {key, at} end
        end
    end
    table.sort(list, function(a, b) return a[2] < b[2] end)
    for i = 1, #list - math.floor(T.MAX_GUIDS / 2) do set[list[i][1]] = nil end
    set.n = math.min(#list, math.floor(T.MAX_GUIDS / 2))
end
T.Remember = remember
function T.GUIDCount(which)
    local n = 0
    for key in pairs(which == 'seen' and T._seen() or killed) do if key ~= 'n' then n = n + 1 end end
    return n
end

-- Session boundary (2.17): a corpse whose kill was counted before this session began (by the
-- kill counts per NPC, Kills.lua, which see every kill of yours with or without a session) belongs
-- to the earlier session: opening it now adds no kill and no drop observation to this one. Its
-- items still reach this session's earnings when you receive them (they are received now), never
-- a farm's statistics. Unknown (hidden GUID, never seen dying): counted as before.
-- mark: Kills.Mark() when the session (or collector) began.
function T.OldCorpse(guid, mark)
    local K = ns.Kills
    if not (K and K.KilledAt) or type(mark) ~= 'number' then return false end
    local at = K.KilledAt(guid)
    return at ~= nil and at <= mark
end
function T.Mark() return ns.Kills and ns.Kills.Mark and ns.Kills.Mark() or 0 end

-- Kills of the session per NPC id (readable GUIDs only; hidden ones are counted in the total).
local function creditNPC(s, npc)
    if not npc then return end
    s.npcKills = s.npcKills or {}
    s.npcKills[npc] = (s.npcKills[npc] or 0) + 1
end
-- Kills of this session of the given NPC ids (all NPCs when ids is nil).
function T.SessionNPCKills(s, ids)
    local n = 0
    if type(s) ~= 'table' then return 0 end
    if ids == nil then for _, k in pairs(s.npcKills or {}) do n = n + k end return n end
    for _, id in ipairs(ids) do n = n + ((s.npcKills or {})[id] or 0) end
    return n
end
-- Kills of a session: corpses looted and nameplate deaths, each GUID once. With
-- hidden GUIDs the two cannot be matched, so the larger of the two counts is used.
function T.SessionKills(s)
    if type(s) ~= 'table' then return 0 end
    local hiddenLoot, hiddenDeaths = s.hiddenLoot or 0, s.hiddenDeaths or 0
    return (s.kills or 0) - hiddenLoot + math.max(hiddenLoot, hiddenDeaths)
end

-- Kills from nameplates: a mob whose nameplate turns dead while tagged by you (not
-- tap-denied) counts even if you never loot it. (The combat log is off limits to
-- addons on this client.) Each GUID once; with hidden GUIDs each nameplate death once.
-- Only mobs you fought count: a nameplate unit is "engaged" once it is in combat with
-- you (on your threat table or targeting you) or is your target. A mob killed next to
-- you by a guard or another player never gets there.
local deadUnits = {}
local engaged = {}        -- GUID or nameplate token -> true
function T.Engage(unit)
    if type(unit) ~= 'string' or call(UnitIsDead, unit) == true or call(UnitIsPlayer, unit) == true then return false end
    local fought = call(UnitIsUnit, 'target', unit) == true
    if not fought then
        local threat = call(UnitThreatSituation, 'player', unit)
        fought = public(threat) and threat ~= nil
    end
    if not fought then fought = call(UnitIsUnit, unit .. 'target', 'player') == true end
    -- Your pet's fights are yours (the kill is tagged by you).
    if not fought and call(UnitExists, 'pet') == true then
        local threat = call(UnitThreatSituation, 'pet', unit)
        fought = (public(threat) and threat ~= nil) or call(UnitIsUnit, unit .. 'target', 'pet') == true
    end
    if not fought then return false end
    engaged[unit] = true
    local guid = call(UnitGUID, unit)
    if type(guid) == 'string' and public(guid) then engaged[guid] = true end
    return true
end
-- From UNIT_HEALTH (every health change of every nameplate): a unit that is not
-- engaged yet is checked again at most every ENGAGE_RECHECK seconds;
-- UNIT_THREAT_LIST_UPDATE and target changes catch the moment in between.
T.ENGAGE_RECHECK = .5
local engageCheckedAt = {}  -- nameplate token -> GetTime of the last failed check
function T.EngageThrottled(unit, t)
    t = t or now()
    local last = engageCheckedAt[unit]
    if last and t >= last and t - last < T.ENGAGE_RECHECK then return false end
    if T.Engage(unit) then engageCheckedAt[unit] = nil; return true end
    engageCheckedAt[unit] = t
    return false
end
function T.ForgetEngaged()
    for key in pairs(engaged) do
        if type(key) == 'string' and not key:find('^nameplate') then engaged[key] = nil end
    end
end
function T.WasEngaged(unit)
    if engaged[unit] then return true end
    local guid = call(UnitGUID, unit)
    if type(guid) == 'string' and public(guid) and engaged[guid] then return true end
    -- One-shot kills: no health update before death, but it is your target.
    return call(UnitIsUnit, 'target', unit) == true
end
function T:CheckDeath(unit)
    local s = session()
    if not s or not running() or type(unit) ~= 'string' or deadUnits[unit] then return false end
    local dead = call(UnitIsDead, unit)
    if not public(dead) or dead ~= true then return false end
    deadUnits[unit] = true
    local denied = call(UnitIsTapDenied, unit)
    if public(denied) and denied == true then
        if ns.Watch and ns.Watch.TappedByOthers then ns.Watch.TappedByOthers() end   -- someone else farms here
        return false
    end
    if call(UnitIsPlayer, unit) == true then return false end
    if not T.WasEngaged(unit) then return false end
    local guid = call(UnitGUID, unit)
    if type(guid) == 'string' and public(guid) then
        if killed[guid] or T.OldCorpse(guid, s.startedMark) then return false end   -- (a kill of an earlier session)
        remember(killed, guid)
        s.kills = (s.kills or 0) + 1
        local npc = T.NPCOf(guid)
        creditNPC(s, npc)
        if s.passive then T.PassiveKill(s, guid, npc, call(UnitName, unit)) end
    else
        s.hiddenDeaths = (s.hiddenDeaths or 0) + 1
    end
    return true
end
function T.ResetPlate(unit) deadUnits[unit] = nil; engaged[unit] = nil; engageCheckedAt[unit] = nil end

-- 2.19: a passive kill also counts in its location (Passive.lua). Alone, a corpse the client says
-- has nothing to loot is an observation without items, checked EMPTY_CHECK seconds later for the
-- same session and location only (a reset or an open summary in between leaves it out).
local function grouped()
    local R = ns.Recorder
    if R and R.InGroup then return R.InGroup() end
    local g = call(IsInGroup)
    return public(g) and g == true
end
function T.PassiveKill(s, guid, npc, name)
    local P = ns.Passive
    if not (P and npc) then return end
    local seg = P.Kill(s, guid, npc, public(name) and name or nil)
    if seg and not grouped() and type(CanLootUnit) == 'function' and C_Timer and type(C_Timer.After) == 'function' then
        local id = seg.id
        pcall(C_Timer.After, P.EMPTY_CHECK, function() P.Empty(s, guid, npc, id) end)
    end
end

function T.AddSample(s, report)
    local kills = report and number(report.kills) and report.kills or T.SessionKills(s)
    if type(s) ~= 'table' or not number(kills) or kills < T.MIN_KILLS then return nil end
    local list = samples()
    local sample = {mode = s.mode, kills = kills, seconds = math.floor((report and report.elapsed or 0) + .5),
        busy = math.floor((s.busy or 0) + .5), at = call(time) or 0}
    if sample.seconds < 60 then return nil end
    list[#list + 1] = sample
    while #list > T.MAX_SAMPLES do table.remove(list, 1) end
    if ns.Routes and ns.Routes.ClearCache then ns.Routes.ClearCache() end
    return sample
end

-- base: kills per hour of busy time (the route model adds travel itself);
-- single: kills per hour of Single Mob sessions (includes looking for mobs).
function T.Calibration()
    local kills, busyTime, singleKills, singleTime, count = 0, 0, 0, 0, 0
    for _, s in ipairs(samples()) do
        if type(s) == 'table' and number(s.kills) and number(s.seconds) and s.seconds > 0 then
            count = count + 1
            if number(s.busy) and s.busy > 0 then kills = kills + s.kills; busyTime = busyTime + s.busy end
            if s.mode == 'single' then singleKills = singleKills + s.kills; singleTime = singleTime + s.seconds end
        end
    end
    local clamp = function(v) return math.max(1, math.min(1000, v)) end
    return {sessions = count, kills = kills,
        base = kills >= T.MIN_CALIBRATION and busyTime > 0 and clamp(kills * 3600 / busyTime) or nil,
        single = singleKills >= T.MIN_CALIBRATION and clamp(singleKills * 3600 / singleTime) or nil}
end

-- Kill rate the rankings use: your measured one when "Use my kill rate" is on
-- and enough data exists, otherwise the number typed in the window.
function T.KillsPerHour(mode)
    local d = db() or {}
    local typed = tonumber(d.killsPerHour) or 60
    if d.useMeasuredKPH ~= true then return typed, false end
    local c = T.Calibration()
    local measured = mode == 'single' and (c.single or c.base) or c.base
    if measured then return math.floor(measured + .5), true end
    return typed, false
end

-- Loot window ----------------------------------------------------------------
local seen = {}          -- corpse GUID -> true once opened
local lastSkinCast = -math.huge
local pending = {}       -- itemID -> {skin = n, loot = n, t = time}

function T.SourceOf(itemID, count)
    local p = pending[itemID]
    if p and now() - p.t <= T.PENDING_SECONDS then
        count = count or 1
        if p.skin > 0 then p.skin = math.max(0, p.skin - count); return 'skin' end
        if p.loot > 0 then p.loot = math.max(0, p.loot - count); return 'loot' end
    end
    return T.IsSkinItem(itemID) and 'skin' or 'loot'
end

local function itemID(slot)
    local link = call(GetLootSlotLink, slot)
    return public(link) and ns.Prices and ns.Prices.ItemID(link) or nil
end

local function npcOf(guid)
    if type(guid) ~= 'string' or not public(guid) or not guid:find('^Creature') and not guid:find('^Vehicle') then return nil end
    local M = ns.MobMarkers
    return M and M.NPCID and M:NPCID(guid) or tonumber(guid:match('^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)'))
end
T.NPCOf = npcOf

-- Called on LOOT_OPENED. Each corpse counts as a kill once; a loot window right
-- after a Skinning cast (or a second window on the same corpse) is Skinning.
function T:OnLoot()
    local s = session()
    if not (s and running()) then return end
    local skinCast = now() - lastSkinCast <= T.SKIN_WINDOW
    local count = call(GetNumLootItems) or 0
    count = public(count) and tonumber(count) or 0
    local corpses, slots = {}, {}
    for slot = 1, count do
        local _, _, quantity = call(GetLootSlotInfo, slot)
        local kind = call(GetLootSlotType, slot)
        local isMoney = kind == 2 or (LOOT_SLOT_MONEY and kind == LOOT_SLOT_MONEY)
        local id = not isMoney and itemID(slot) or nil
        local sources = {call(GetLootSourceInfo, slot)}
        local any = false
        for i = 1, #sources, 2 do
            local guid, q = sources[i], sources[i + 1]
            local npc = npcOf(guid)
            if npc then
                any = true
                corpses[guid] = npc
                slots[#slots + 1] = {guid = guid, id = id, money = isMoney, quantity = public(q) and tonumber(q) or 1}
            end
        end
        if not any then
            local text = select(2, call(GetLootSlotInfo, slot))
            slots[#slots + 1] = {id = id, money = isMoney,
                quantity = isMoney and T.ParseCoins(text) or (public(quantity) and tonumber(quantity) or 1)}
        end
    end
    -- Hidden GUIDs: fall back to the dead target.
    local hiddenWindow = count > 0 and not next(corpses)
    if not next(corpses) then
        local name = call(UnitName, 'target')
        if public(name) and type(name) == 'string' and call(UnitIsDead, 'target') == true then
            local guid = call(UnitGUID, 'target')
            local M = ns.MobMarkers
            local npc = (public(guid) and npcOf(guid)) or (M and M.IDByName and M:IDByName(name))
            if npc then
                local key = public(guid) and type(guid) == 'string' and guid or ('t:' .. name)
                corpses[key] = npc
                for _, slot in ipairs(slots) do slot.guid = key end
            end
        end
    end
    local skinned, old = {}, {}
    for guid, npc in pairs(corpses) do
        local hidden = guid:find('^t:') ~= nil
        local skin = skinCast or (not hidden and seen[guid] ~= nil)
        local newKill = (hidden and not skin) or (not hidden and not seen[guid])
        skinned[guid] = skin
        -- A corpse of an earlier session (see T.OldCorpse): no kill, no drop observation here.
        old[guid] = not hidden and T.OldCorpse(guid, s.startedMark) or nil
        -- Drop observations per NPC (NgcFarmDB.observed) come from farming sessions only, never
        -- from passive tracking.
        local o = not s.passive and not old[guid] and observedEntry(npc) or nil
        if newKill and not old[guid] then
            if o then o.kills = o.kills + 1 end
            if hidden then
                s.kills = (s.kills or 0) + 1
                s.hiddenLoot = (s.hiddenLoot or 0) + 1
            elseif not killed[guid] then
                remember(killed, guid)
                s.kills = (s.kills or 0) + 1
                creditNPC(s, npc)
                if s.passive and ns.Passive then ns.Passive.Kill(s, guid, npc) end
            end
        end
        if skin then
            s.skins = (s.skins or 0) + 1
            if o then o.skins = o.skins + 1 end
        end
        if not hidden then remember(seen, guid) end
    end
    local t = now()
    local counted = {}
    -- Passive locations (2.19): each corpse's window once - loot (alone), group, or Skinning (only
    -- right after a Skinning cast; opening a corpse again adds nothing). Corpses of an earlier
    -- session and hidden sources are not observations (their items stay without a source).
    if s.passive and ns.Passive then
        local P, by, group = ns.Passive, {}, grouped()
        for _, slot in ipairs(slots) do
            local guid = slot.guid
            if guid and corpses[guid] and not guid:find('^t:') and not old[guid] then
                local c = by[guid] or {items = {}, coins = 0}
                by[guid] = c
                if slot.money then c.coins = c.coins + (slot.quantity or 0)
                elseif slot.id then c.items[slot.id] = (c.items[slot.id] or 0) + (slot.quantity or 1) end
            end
        end
        for guid, c in pairs(by) do P.Observe(s, guid, corpses[guid], c.items, c.coins, skinCast and 'skin' or (group and 'group' or 'loot')) end
        if hiddenWindow then P.Hidden(s) end
    end
    for _, slot in ipairs(slots) do
        local npc = slot.guid and corpses[slot.guid]
        local skin = slot.guid and skinned[slot.guid] or skinCast
        if slot.id then
            local p = pending[slot.id]
            if not p or t - p.t > T.PENDING_SECONDS then p = {skin = 0, loot = 0}; pending[slot.id] = p end
            p.t = t
            p[skin and 'skin' or 'loot'] = p[skin and 'skin' or 'loot'] + slot.quantity
        end
        local o = npc and not s.passive and not old[slot.guid] and T.Observed(npc)
        if o then
            if slot.money then
                if not skin then o.copper = (o.copper or 0) + slot.quantity end
            elseif slot.id then
                local hits = skin and o.skin or o.loot
                local key = slot.guid .. ':' .. slot.id
                local h = hits[slot.id] or {0, 0}
                if not counted[key] then h[1] = h[1] + 1; counted[key] = true end -- one drop per corpse
                h[2] = h[2] + slot.quantity
                hits[slot.id] = h
            end
        end
    end
end

-- Events ---------------------------------------------------------------------
local events = CreateFrame('Frame')
for _, event in ipairs({'LOOT_OPENED', 'LOOT_CLOSED', 'PLAYER_REGEN_DISABLED', 'PLAYER_REGEN_ENABLED',
    'NAME_PLATE_UNIT_ADDED', 'NAME_PLATE_UNIT_REMOVED', 'PLAYER_TARGET_CHANGED'}) do
    pcall(events.RegisterEvent, events, event)
end
-- Spell casts of the player only (all units' casts would fire constantly).
for _, event in ipairs({'UNIT_SPELLCAST_START', 'UNIT_SPELLCAST_SUCCEEDED', 'UNIT_SPELLCAST_STOP', 'UNIT_SPELLCAST_FAILED',
    'UNIT_SPELLCAST_INTERRUPTED'}) do
    if type(events.RegisterUnitEvent) == 'function' then pcall(events.RegisterUnitEvent, events, event, 'player')
    else pcall(events.RegisterEvent, events, event) end
end
events:SetScript('OnEvent', function(_, event, unit, _, spellID)
    if event == 'LOOT_OPENED' then
        T.SetBusy('loot', true)
        T:OnLoot()
    elseif event == 'LOOT_CLOSED' then T.SetBusy('loot', false)
    elseif event == 'PLAYER_REGEN_DISABLED' then T.SetBusy('combat', true); T.UpdateHealthEvents()
    elseif event == 'PLAYER_REGEN_ENABLED' then T.SetBusy('combat', false); combatEndedAt = now()
    elseif event == 'NAME_PLATE_UNIT_ADDED' then T.ResetPlate(unit); if ns.Kills then ns.Kills.ResetPlate(unit) end
    elseif event == 'NAME_PLATE_UNIT_REMOVED' then
        T:CheckDeath(unit)
        if ns.Kills then ns.Kills.CheckDeath(unit); ns.Kills.ResetPlate(unit) end   -- kill counts (with or without a session)
        T.ResetPlate(unit)
    elseif event == 'UNIT_HEALTH' then
        if type(unit) == 'string' and unit:find('^nameplate') then
            if not engaged[unit] then T.EngageThrottled(unit) end
            T:CheckDeath(unit)
            if ns.Kills then ns.Kills.CheckDeath(unit) end
        end
    elseif event == 'UNIT_THREAT_LIST_UPDATE' then
        -- You got on (or off) its threat table: the moment a mob becomes "fought".
        if type(unit) == 'string' and not engaged[unit] and unit:find('^nameplate') then T.Engage(unit) end
    elseif event == 'PLAYER_TARGET_CHANGED' then T.Engage('target')
    elseif unit == 'player' and isSkinning(spellID) then
        if event == 'UNIT_SPELLCAST_START' then T.SetBusy('cast', true)
        else
            T.SetBusy('cast', false)
            if event == 'UNIT_SPELLCAST_SUCCEEDED' then lastSkinCast = now() end
        end
    end
end)

-- UNIT_HEALTH fires constantly: listened to only while a session runs or you fight (and
-- FIGHT_GRACE seconds after combat, for the last death), checked each second and when combat
-- starts, together with UNIT_THREAT_LIST_UPDATE (engagement). Fights outside a session feed
-- only the kill counts per NPC (Kills.lua); the session's own checks need a running session.
T.FIGHT_GRACE = 5
function T.Fighting(t)
    if busy.combat then return true end
    t = t or now()
    return combatEndedAt ~= nil and t >= combatEndedAt and t - combatEndedAt < T.FIGHT_GRACE
end
local healthOn, sinceCheck = false, 0
-- Passive tracking listens like no session at all: only while fighting (kills happen in fights;
-- FIGHT_GRACE and NAME_PLATE_UNIT_REMOVED catch the last death).
function T.UpdateHealthEvents()
    local s = session()
    local want = ((running() and not (s and s.passive)) or T.Fighting()) and true or false
    if want == healthOn then return end
    healthOn = want
    for _, event in ipairs({'UNIT_HEALTH', 'UNIT_THREAT_LIST_UPDATE'}) do
        if want then pcall(events.RegisterEvent, events, event)
        elseif type(events.UnregisterEvent) == 'function' then pcall(events.UnregisterEvent, events, event) end
    end
    -- Session stopped and no fight: engagements by GUID are not needed any more (they would pile up).
    if not want then T.ForgetEngaged() end
end
events:SetScript('OnUpdate', function(_, dt)
    sinceCheck = sinceCheck + (dt or 0)
    if sinceCheck < 1 then return end
    sinceCheck = 0
    T.UpdateHealthEvents()
end)

-- Test hooks.
T._events = events
function T._Reset() seen, pending, lastSkinCast, killed, deadUnits, engaged, engageCheckedAt, combatEndedAt = {}, {}, -math.huge, {}, {}, {}, {}, nil; busy = {combat = false, cast = false, loot = false} end
function T._seen() return seen end
function T._SkinCast(t) lastSkinCast = t or now() end
-- A loot window opened right now follows a Skinning cast (it is Skinning, not corpse loot).
function T.SkinCastRecent() return now() - lastSkinCast <= T.SKIN_WINDOW end
