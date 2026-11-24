local _, ns = ...
-- Kills-to-level (KTL) estimates for nameplates and tooltips during a session.
-- Experience per kill is learned from your own kill messages for the current
-- character level. Until a mob has been killed, the Classic formula is used
-- and the label is marked with "~". Forever may tune XP differently.
local L = {learned = {}}
ns.Leveling = L

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end
local function public(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
local function count(v) return type(v) == 'number' and v == v and v >= 0 and v < 2147483647 end

-- Classic "zero difference" values and gray levels by character level.
function L.ZeroDifference(level)
    if level <= 7 then return 5 elseif level <= 9 then return 6 elseif level <= 11 then return 7
    elseif level <= 15 then return 8 elseif level <= 19 then return 9 elseif level <= 29 then return 11
    elseif level <= 39 then return 12 elseif level <= 44 then return 13 elseif level <= 49 then return 14
    elseif level <= 54 then return 15 elseif level <= 59 then return 16 end
    return 17
end

function L.GrayLevel(level)
    if level <= 5 then return 0 elseif level <= 39 then return level - math.floor(level / 10) - 5
    elseif level <= 59 then return level - math.floor(level / 5) - 1 end
    return level - 9
end

function L.EstimateXP(playerLevel, mobLevel, elite)
    if not count(playerLevel) or not count(mobLevel) or playerLevel < 1 or mobLevel < 1 then return nil end
    if mobLevel <= L.GrayLevel(playerLevel) then return 0 end
    local base = playerLevel * 5 + 45
    local xp
    if mobLevel >= playerLevel then
        xp = base * (1 + .05 * math.min(mobLevel - playerLevel, 4))
    else
        xp = base * (1 - (playerLevel - mobLevel) / L.ZeroDifference(playerLevel))
    end
    if elite then xp = xp * 2 end
    return math.max(0, math.floor(xp))
end

-- Rested XP doubles kill XP until the rested pool is spent.
function L.KillsToLevel(need, perKill, rested)
    if not count(need) or not count(perKill) or perKill <= 0 then return nil end
    if need <= 0 then return 0 end
    rested = count(rested) and rested or 0
    local kills = 0
    if rested > 0 then
        local full = math.floor(rested / perKill)
        if 2 * perKill * full >= need then return math.ceil(need / (2 * perKill)) end
        need, kills = need - 2 * perKill * full, full
        local partial = rested - full * perKill
        if partial > 0 then
            need, kills = need - perKill - partial, kills + 1
            if need <= 0 then return kills end
        end
    end
    return kills + math.ceil(need / perKill)
end

function L.PlayerState()
    local level, xp, max = call(UnitLevel, 'player'), call(UnitXP, 'player'), call(UnitXPMax, 'player')
    if not count(level) or not count(xp) or not count(max) or max <= 0 then return nil end
    if call(IsXPUserDisabled) then return nil end
    local cap = call(GetMaxPlayerLevel)
    if count(cap) and cap > 0 and level >= cap then return nil end
    local rested = call(GetXPExhaustion)
    return {level = level, xp = xp, max = max, need = math.max(0, max - xp), rested = count(rested) and rested or 0}
end

local function pattern(format)
    if type(format) ~= 'string' then return nil end
    return '^' .. format:gsub('%%s', '\001'):gsub('%%d', '\002')
        :gsub('([%(%)%.%%%+%-%*%?%[%]%^%$])', '%%%1')
        :gsub('\001', '(.-)'):gsub('\002', '(%%d+)')
end

-- Returns mob name and base XP (rested bonus removed, penalties added back).
function L.ParseXPMessage(message)
    if type(message) ~= 'string' or not public(message) then return nil end
    local bonus = pattern(_G.COMBATLOG_XPGAIN_EXHAUSTION1)
    if bonus then
        local name, total, amount = message:match(bonus .. '$')
        if name then return name, tonumber(total) - (tonumber((amount or ''):match('%d+')) or 0) end
    end
    local penalty = pattern(_G.COMBATLOG_XPGAIN_EXHAUSTION4)
    if penalty then
        local name, total, amount = message:match(penalty .. '$')
        if name then return name, tonumber(total) + (tonumber((amount or ''):match('%d+')) or 0) end
    end
    local plain = pattern(_G.COMBATLOG_XPGAIN_FIRSTPERSON)
    if plain then
        local name, total = message:match(plain)
        if name then return name, tonumber(total) end
    end
end

function L:Learn(message)
    local name, xp = L.ParseXPMessage(message)
    local state = L.PlayerState()
    if not name or not xp or xp <= 0 or not state then return false end
    local mobLevel
    local targetName = call(UnitName, 'target')
    if public(targetName) and targetName == name then
        local level = call(UnitLevel, 'target')
        if public(level) and count(level) and level > 0 then mobLevel = level end
    end
    local entry = self.learned[name]
    if not entry or entry.playerLevel ~= state.level then
        entry = {playerLevel = state.level, byLevel = {}}
        self.learned[name] = entry
    end
    entry.last = xp
    if mobLevel then entry.byLevel[mobLevel] = xp end
    return true
end

-- XP per kill for a mob: learned for this character level, else estimated.
function L:XPPerKill(name, mobLevel, elite, state)
    state = state or L.PlayerState()
    if not state then return nil end
    local entry = name and self.learned[name]
    if entry and entry.playerLevel == state.level then
        local xp = mobLevel and entry.byLevel[mobLevel] or entry.last
        if xp then return xp, false end
    end
    local xp = L.EstimateXP(state.level, mobLevel, elite)
    return xp, true
end

-- Name and level range of an NPC from the addon's own data (spots, route NPCs).
local function known(id)
    if not id then return nil end
    for _, spot in ipairs(ns.Spots or {}) do
        if spot.id == id then return spot.name, spot.min, spot.max end
    end
    local npc = ns.RouteData and ns.RouteData.npcs and ns.RouteData.npcs[id]
    if type(npc) == 'table' then return npc.name, npc.min, npc.max end
end

-- A result the client hides (secret) counts as unknown, never as true or false.
local function flag(fn, ...)
    local v = call(fn, ...)
    if not public(v) then return nil end
    return v
end

-- id: the NPC id when the addon already recognised the mob (database or farm list).
-- Recognised mobs skip the "can I attack it" checks and fall back to the
-- database name and level range when the client hides them.
function L:UnitKTL(unit, id)
    if flag(UnitExists, unit) == false then return nil end
    if flag(UnitIsDead, unit) then return nil end
    if not id then
        if flag(UnitIsPlayer, unit) ~= false then return nil end
        if not flag(UnitCanAttack, 'player', unit) then return nil end
    end
    local state = L.PlayerState()
    if not state then return nil end
    local knownName, minLevel, maxLevel = known(id)
    local name, level, class = call(UnitName, unit), call(UnitLevel, unit), call(UnitClassification, unit)
    if not public(name) or type(name) ~= 'string' then name = knownName end
    if not public(level) or not count(level) or level < 1 then
        level = minLevel and maxLevel and math.floor((minLevel + maxLevel) / 2) or nil
    end
    if not name and not level then return nil end
    local elite = public(class) and (class == 'elite' or class == 'rareelite' or class == 'worldboss')
    local xp, estimated = self:XPPerKill(name, level, elite, state)
    -- Third value explains a missing number: 'gray' (no XP) or 'unknown' (level hidden, e.g. skull).
    if xp == 0 then return nil, nil, 'gray' end
    if not xp then return nil, nil, 'unknown' end
    local kills = L.KillsToLevel(state.need, xp, state.rested)
    if not kills then return nil end
    return kills, estimated
end

-- Label shown beside a mob name; nil unless a farming session is running.
function L:Label(unit, id)
    if not (ns.Session and ns.Session.IsRunning and ns.Session.IsRunning()) then return nil end
    local ok, kills, estimated, why = pcall(self.UnitKTL, self, unit, id)
    if not ok then return nil end
    if why == 'gray' then return 'KTL: no XP' end
    if why == 'unknown' then return 'KTL: ?' end
    if not kills then return nil end
    return 'KTL: ' .. (estimated and '~' or '') .. kills
end

local events = CreateFrame('Frame')
for _, event in ipairs({'CHAT_MSG_COMBAT_XP_GAIN', 'PLAYER_XP_UPDATE', 'PLAYER_LEVEL_UP', 'UPDATE_EXHAUSTION'}) do
    events:RegisterEvent(event)
end
events:SetScript('OnEvent', function(_, event, arg)
    if event == 'CHAT_MSG_COMBAT_XP_GAIN' then L:Learn(arg) end
    if ns.MobMarkers and ns.Session and ns.Session.IsRunning and ns.Session.IsRunning() then ns.MobMarkers:RefreshPlates() end
end)
