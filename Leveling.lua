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

function L.PlayerState()
    local level, xp, max = call(UnitLevel, 'player'), call(UnitXP, 'player'), call(UnitXPMax, 'player')
    if not count(level) or not count(xp) or not count(max) or max <= 0 then return nil end
    if call(IsXPUserDisabled) then return nil end
    local cap = call(GetMaxPlayerLevel)
    if count(cap) and cap > 0 and level >= cap then return nil end
    local rested = call(GetXPExhaustion)
    return {level = level, xp = xp, max = max, need = math.max(0, max - xp), rested = count(rested) and rested or 0}
end
