local _, ns = ...
-- What really happens while you farm (needs a running session):
--  * coins looted (chat money messages);
--  * kills (each corpse once) and "busy" time (in combat, casting Skinning or looting);
--  * loot windows: which corpse each slot came from and whether the window was Skinning (right
--    after a Skinning cast), so drop statistics never count a Skinning window as a corpse.
-- 3.0: no kill-rate calibration and no drop data per NPC are written any more (they fed the removed
-- farm rankings); NgcFarmDB.calibration went to the migration snapshot, NgcFarmDB.observed stays as
-- it was (legacy data, read by nothing that values a farm).
local T = {SKIN_WINDOW = 2.5}
ns.Tracker = T

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h end
end
local function public(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
local function now() return call(GetTime) or 0 end
local function session() return ns.Session and ns.Session.Current and ns.Session.Current() end
local function running() return ns.Session and ns.Session.IsRunning and ns.Session.IsRunning() end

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

-- Kills -----------------------------------------------------------------------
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
-- The one rule for "this nameplate death is a kill of yours", used by the K counts, the sessions
-- (here) and the recordings / active farms (Recorder) alike (3.0.3):
--   'yours'    - dead, not tap-denied (tagged by you or your group: the game gives you the kill),
--                not a player, and you fought it (T.WasEngaged: you or your pet on its threat
--                table, it targeted you or your pet, or it was your target);
--   'denied'   - tagged by someone outside your group: their kill, never yours;
--   'player'   - a player character;
--   'unfought' - tagged by nobody else but you never fought it (a guard's or a group member's
--                fight you took no part in);
--   nil        - not dead (or the client hides it).
-- Who dealt the last blow is not asked: the client gives addons no combat log, so taking part
-- (threat) and the tag are what can be read.
function T.Verdict(unit)
    if type(unit) ~= 'string' then return nil end
    local dead = call(UnitIsDead, unit)
    if not public(dead) or dead ~= true then return nil end
    local denied = call(UnitIsTapDenied, unit)
    if public(denied) and denied == true then return 'denied' end
    if call(UnitIsPlayer, unit) == true then return 'player' end
    if not T.WasEngaged(unit) then return 'unfought' end
    return 'yours'
end

function T:CheckDeath(unit)
    local s = session()
    if not s or not running() or type(unit) ~= 'string' or deadUnits[unit] then return false end
    local verdict = T.Verdict(unit)                             -- the same rule as the K counts
    if verdict == nil then return false end
    deadUnits[unit] = true
    if verdict == 'denied' then
        if ns.Watch and ns.Watch.TappedByOthers then ns.Watch.TappedByOthers() end   -- someone else farms here
        return false
    end
    if verdict ~= 'yours' then return false end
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

-- Loot window ----------------------------------------------------------------
local seen = {}          -- corpse GUID -> true once opened
local lastSkinCast = -math.huge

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
    local old = {}
    for guid, npc in pairs(corpses) do
        local hidden = guid:find('^t:') ~= nil
        local skin = skinCast or (not hidden and seen[guid] ~= nil)
        -- 3.0.3: a Skinning window is never a kill by itself (anyone may skin a corpse once it is
        -- looted), the same rule as the K counts (Kills.OnLoot).
        local newKill = not skin
        -- A corpse of an earlier session (see T.OldCorpse): no kill, no drop observation here.
        old[guid] = not hidden and T.OldCorpse(guid, s.startedMark) or nil
        if newKill and not old[guid] then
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
        if skin then s.skins = (s.skins or 0) + 1 end
        if not hidden then remember(seen, guid) end
    end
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
-- 3.2: the window is read at LOOT_READY too (auto loot can empty it before LOOT_OPENED); once per
-- window, the same rule as Recorder.LootEvent.
pcall(events.RegisterEvent, events, 'LOOT_READY')
local lootReadAt
T.LOOT_READ_SECONDS = 2
function T.LootEvent(event)
    if event == 'LOOT_OPENED' then T.SetBusy('loot', true) end
    if event == 'LOOT_CLOSED' then lootReadAt = nil; T.SetBusy('loot', false); return false end
    local t = now()
    if lootReadAt and t - lootReadAt < T.LOOT_READ_SECONDS then
        if event == 'LOOT_OPENED' then lootReadAt = nil end
        return false
    end
    if event == 'LOOT_READY' then
        local n = call(GetNumLootItems)
        if not (public(n) and (tonumber(n) or 0) > 0) then return false end
        lootReadAt = t
    else lootReadAt = nil end
    T:OnLoot()
    return true
end
events:SetScript('OnEvent', function(_, event, unit, _, spellID)
    if event == 'LOOT_OPENED' or event == 'LOOT_READY' or event == 'LOOT_CLOSED' then T.LootEvent(event)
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
function T._Reset() seen, lastSkinCast, killed, deadUnits, engaged, engageCheckedAt, combatEndedAt = {}, -math.huge, {}, {}, {}, {}, nil; busy = {combat = false, cast = false, loot = false} end
function T._seen() return seen end
function T._SkinCast(t) lastSkinCast = t or now() end
-- A loot window opened right now follows a Skinning cast (it is Skinning, not corpse loot).
function T.SkinCastRecent() return now() - lastSkinCast <= T.SKIN_WINDOW end
