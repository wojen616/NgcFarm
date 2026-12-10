local _, ns = ...
-- The character's experience state (session XP/h and time to level).
-- (Kills-to-level labels were removed in 2.3; nameplates only mark farm mobs.)
local L = {}
ns.Leveling = L

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end
local function count(v) return type(v) == 'number' and v == v and v >= 0 and v < 2147483647 end

-- 3.9: max level. WoW Forever runs a modern client, so the limit comes from its own API, in the
-- same order as EllesmereUI (written for Forever): IsPlayerAtEffectiveMaxLevel /
-- IsLevelAtEffectiveMaxLevel, then GetMaxLevelForPlayerExpansion, GetMaxPlayerLevel and
-- MAX_PLAYER_LEVEL. FOREVER_MAX_LEVEL (60) is used only when the client gives no limit at all.
L.FOREVER_MAX_LEVEL = 60
local levelUp                   -- PLAYER_LEVEL_UP's new level: UnitLevel can still give the old one

function L.MaxLevel()
    for _, name in ipairs({'GetMaxLevelForPlayerExpansion', 'GetMaxPlayerLevel'}) do
        local cap = call(_G[name])
        if count(cap) and cap > 0 then return cap end
    end
    if count(MAX_PLAYER_LEVEL) and MAX_PLAYER_LEVEL > 0 then return MAX_PLAYER_LEVEL end
    return L.FOREVER_MAX_LEVEL
end

-- The character's level, a level-up included at once.
function L.Level()
    local level = call(UnitLevel, 'player')
    if not count(level) then level = nil end
    if levelUp and (not level or levelUp > level) then return levelUp end
    return level
end

function L.AtMaxLevel(level)
    level = level or L.Level()
    if not level then return false end
    if level >= L.MaxLevel() then return true end
    if call(IsLevelAtEffectiveMaxLevel, level) then return true end
    return call(IsPlayerAtEffectiveMaxLevel) == true and level == call(UnitLevel, 'player')
end

-- THE one check for every XP / XP/h / time-to-level display (panels, hover cards, summaries,
-- farm cards): false at max level. Saved XP and past sessions are never touched.
function L.ShowXPStats()
    return not L.AtMaxLevel()
end

function L.PlayerState()
    local level, xp, max = call(UnitLevel, 'player'), call(UnitXP, 'player'), call(UnitXPMax, 'player')
    if not count(level) or not count(xp) or not count(max) or max <= 0 then return nil end
    if call(IsXPUserDisabled) then return nil end
    if L.AtMaxLevel(math.max(level, levelUp or 0)) then return nil end
    local rested = call(GetXPExhaustion)
    return {level = level, xp = xp, max = max, need = math.max(0, max - xp), rested = count(rested) and rested or 0}
end

-- PLAYER_LEVEL_UP (arg: the new level) - the XP displays go at once on reaching max level;
-- PLAYER_ENTERING_WORLD covers login and /reload.
function L.OnLevelUp(level)
    if count(level) then levelUp = level end
    if ns.Session then
        if ns.Session.UpdateXP then ns.Session.UpdateXP() end
        if ns.Session.Invalidate then ns.Session.Invalidate() end
    end
    L.Changed()
end
function L.Changed()
    local HUD = ns.SessionHUD
    if HUD and HUD.frame and HUD.Refresh then pcall(HUD.Refresh, HUD) end
    if ns.UI then ns.UI.dirty = true end
end

if type(CreateFrame) == 'function' then
    local events = CreateFrame('Frame')
    events:RegisterEvent('PLAYER_LEVEL_UP')
    events:RegisterEvent('PLAYER_ENTERING_WORLD')
    events:SetScript('OnEvent', function(_, event, arg)
        if event == 'PLAYER_LEVEL_UP' then L.OnLevelUp(arg) else L.Changed() end
    end)
end
