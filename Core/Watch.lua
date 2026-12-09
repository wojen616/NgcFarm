local _, ns = ...
-- While you farm: how long until the bags are full, pausing the session when you
-- stop farming (and starting it when you fight in the chosen farm), and how crowded
-- the farm is (other players' nameplates, mobs tapped by others).
local W = {SAMPLE = 30, WINDOW = 900, CROWD_SECONDS = 60, TAPPED_SECONDS = 300, CROWD_PLAYERS = 3, CROWD_TAPPED = 5,
    BAG_WARN_MINUTES = 10, BAG_WARN_FREE = 2}
ns.Watch = W

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end
local function public(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
local function now() return call(GetTime) or 0 end
local function db() return type(NgcFarmDB) == 'table' and NgcFarmDB or {} end
local function say(text) if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r: ' .. text) end end
local function S() return ns.Session end

-- Bags ----------------------------------------------------------------------
-- 3.6.1: the bags NgcFarm counts are the backpack, the ordinary bags and the Reagent Bag; never
-- the bank (character / account bank tabs) or the keyring. Bag ids come from the client
-- (Enum.BagIndex, Constants.InventoryConstants), not from fixed numbers: no ReagentBag in
-- Enum.BagIndex means no Reagent Bag. Profession bags among the ordinary bags still do not count
-- (they do not take ordinary loot); the Reagent Bag counts whatever family it reports.
local function constant(key, global)
    local c = type(Constants) == 'table' and type(Constants.InventoryConstants) == 'table' and Constants.InventoryConstants[key]
    if type(c) == 'number' then return c end
    local g = _G[global]
    return type(g) == 'number' and g or nil
end
local function bagIndex(key)
    local e = type(Enum) == 'table' and type(Enum.BagIndex) == 'table' and Enum.BagIndex[key]
    return type(e) == 'number' and e or nil
end

-- {regular = {ids}, reagent = {ids}}
function W.BagIds()
    local reagent, isReagent = {}, {}
    local first = bagIndex('ReagentBag')
    if first then
        local n = constant('NumReagentBagSlots', 'NUM_REAGENTBAG_SLOTS') or 1
        for i = 0, n - 1 do reagent[#reagent + 1] = first + i; isReagent[first + i] = true end
    end
    local backpack = bagIndex('Backpack') or (type(BACKPACK_CONTAINER) == 'number' and BACKPACK_CONTAINER) or 0
    local bags = constant('NumBagSlots', 'NUM_BAG_SLOTS') or 4
    local regular = {}
    for id = backpack, backpack + bags do
        if not isReagent[id] then regular[#regular + 1] = id end
    end
    return {regular = regular, reagent = reagent}
end

local function containerFn(name)
    local container = C_Container
    local fn = container and container[name] or _G[name]
    return type(fn) == 'function' and fn or nil
end
local function number(v) return type(v) == 'number' and public(v) and v or nil end

-- {free, slots, regular = {free, slots}, reagent = {free, slots, equipped}} or nil (no bag API).
-- slots is nil when the client cannot tell bag sizes.
function W.BagSpace()
    local getFree = containerFn('GetContainerNumFreeSlots')
    if not getFree then return nil end
    local getSlots = containerFn('GetContainerNumSlots')
    local ids = W.BagIds()
    local function part(list, reagent)
        local p, any, sized = {free = 0, slots = 0, equipped = false}, false, getSlots ~= nil
        for _, bag in ipairs(list) do
            local n, kind = call(getFree, bag)
            n = number(n)
            if n and (reagent or kind == nil or kind == 0) then
                local size = getSlots and number(call(getSlots, bag))
                if size == nil then sized = false end
                p.free, any = p.free + n, true
                p.slots = p.slots + (size or 0)
                if (size or n) > 0 then p.equipped = true end
            end
        end
        if not sized then p.slots = nil end
        return p, any
    end
    local regular, anyRegular = part(ids.regular, false)
    local reagent, anyReagent = part(ids.reagent, true)
    if not (anyRegular or anyReagent) then return nil end
    reagent.equipped = anyReagent and reagent.equipped or false
    regular.equipped = nil
    local slots = regular.slots and reagent.slots and (regular.slots + reagent.slots) or nil
    return {free = regular.free + reagent.free, slots = slots, regular = regular, reagent = reagent}
end

-- Free slots in all the counted bags (ordinary bags + Reagent Bag), or nil.
function W.FreeSlots()
    local space = W.BagSpace()
    return space and space.free or nil
end

local samples = {}
-- Options -> "Bag space" (off by default): no sampling and nothing shown while off.
function W.BagsOn() return db().bagCheck == true end
function W.SampleBags(t)
    if not W.BagsOn() then return end
    local space = W.BagSpace()
    if not space then return end
    t = t or now()
    samples[#samples + 1] = {t = t, free = space.free, slots = space.slots}
    while #samples > 1 and t - samples[1].t > W.WINDOW do table.remove(samples, 1) end
end
function W.ResetBags() samples = {} end

-- Slots filled between two samples: free slots lost, corrected by bags put on or taken off in
-- between (a new bag adds free slots but fills nothing), when the bag sizes are known.
local function filled(first, last)
    local n = first.free - last.free
    if first.slots and last.slots then n = n + (last.slots - first.slots) end
    return n
end

-- {free, perMinute (slots filled per minute), minutes (until full), warn,
--  regular = {free, slots}, reagent = {free, slots, equipped}}
-- free and the forecast use the same bags (ordinary + Reagent Bag). warn also when the ordinary
-- bags are full: most loot cannot go into the Reagent Bag.
function W.Bags()
    if not W.BagsOn() then return nil end
    local space = W.BagSpace()
    if not space then return nil end
    local free = space.free
    local first, last = samples[1], samples[#samples]
    local perMinute, minutes
    if first and last and last.t - first.t >= 120 then
        local n = filled(first, last)
        if n > 0 then
            perMinute = n / ((last.t - first.t) / 60)
            minutes = free / perMinute
        end
    end
    return {free = free, perMinute = perMinute, minutes = minutes, regular = space.regular, reagent = space.reagent,
        warn = free <= W.BAG_WARN_FREE or (minutes ~= nil and minutes < W.BAG_WARN_MINUTES)
            or (space.reagent.equipped and space.regular.free == 0) or false}
end

-- Tooltip lines: the split between the ordinary bags and the Reagent Bag.
function W.BagLines(b)
    if not b then return {} end
    local function count(p) return p.free .. ' free' .. (p.slots and (' of ' .. p.slots) or '') end
    local lines = {'Ordinary bags: ' .. count(b.regular)}
    if b.reagent.equipped then
        lines[#lines + 1] = 'Reagent Bag: ' .. count(b.reagent)
        lines[#lines + 1] = {'Reagent Bag slots take only reagents (crafting materials).', note = true}
    else
        lines[#lines + 1] = 'Reagent Bag: none equipped'
    end
    if b.minutes then
        lines[#lines + 1] = string.format('Full in ~%d min at %.1f slots/min (both kinds of bags).', math.floor(b.minutes + .5), b.perMinute)
    end
    if b.reagent.equipped and b.regular.free == 0 then
        lines[#lines + 1] = {'Ordinary bags are full: most loot cannot be picked up.', warn = true}
    end
    lines[#lines + 1] = {'Bank is not counted.', note = true}
    return lines
end

-- Idle pause / auto start ------------------------------------------------------
function W.IdleMinutes()
    local m = tonumber(db().autoPauseMinutes)
    return m and math.max(1, math.min(30, math.floor(m))) or 3
end
function W.AutoPauseOn() return db().autoPause ~= false end

local lastActivity, lastKills = now(), 0

-- 3.6.1: a passive session is never paused for idling: its clock (and so GP/H) keeps the idle
-- time while tracking is on, and loot received meanwhile (gathering, chests) still counts. It is
-- only marked idle (s.idle: "Passive (idle)"), and its current location stops counting active
-- seconds (the recent-location farms keep their active time, as before) until the next activity.
local function passiveIdle(s, idle)
    local P = ns.Passive
    if not s.idle then
        s.idle = true
        if P and P.TakeIdle then P.TakeIdle(s, idle) end
    end
    if P and P.Pause then P.Pause(s) end       -- a location opened while idle (zone change) stops too
end
local function passiveWake(s)
    if not (s and s.passive and s.idle) then return end
    s.idle = nil
    if ns.Passive and ns.Passive.Resume then ns.Passive.Resume(s) end
end
W.PassiveWake = passiveWake
function W.Activity(t)
    lastActivity = t or now()
    local Session = S()
    passiveWake(Session and Session.Current())
end

-- Pause after IdleMinutes without kills, loot or combat; the idle time is taken off.
-- A passive session only goes idle (passiveIdle): nothing is paused or taken off.
function W.CheckIdle(t)
    t = t or now()
    local Session = S()
    local s = Session and Session.Current()
    if not (s and Session.IsRunning()) then lastKills = 0; return false end
    local kills = ns.Tracker and ns.Tracker.SessionKills and ns.Tracker.SessionKills(s) or s.kills or 0
    if kills ~= lastKills then lastKills = kills; lastActivity = t; passiveWake(s) end
    if lastActivity < s.started then lastActivity = s.started end
    if not W.AutoPauseOn() or t - lastActivity < W.IdleMinutes() * 60 then return false end
    local idle = t - lastActivity
    if s.passive then
        local was = s.idle
        passiveIdle(s, idle)
        if not was and ns.SessionHUD then ns.SessionHUD:Refresh() end
        return not was
    end
    Session.Pause()
    s.minutes = math.max(1 / 60, (s.minutes or 0) - idle / 60)
    s.autoPaused = true
    -- The farm / recording time follows the session's: the idle minutes are not counted there either.
    if ns.Recorder and ns.Recorder.TakeIdle then ns.Recorder.TakeIdle(idle) end
    if Session.TakeIdle then Session.TakeIdle(idle) end          -- passive locations (2.19)
    if Session.Invalidate then Session.Invalidate() end
    -- Passive tracking pauses quietly (no chat line every time you stand in town).
    if not s.passive then
        say(string.format('session paused after %d min without kills or loot (that time is not counted). Fight to go on.', W.IdleMinutes()))
    end
    if ns.SessionHUD then ns.SessionHUD:Refresh() end
    return true
end

-- The saved farm chosen on the Farms page (NgcFarmDB.mapSpot = 'c<id>'), or nil.
local function chosen()
    local id = db().mapSpot
    id = type(id) == 'string' and tonumber(id:match('^c(%d+)$'))
    return id and ns.Recorder and ns.Recorder.Get(id) or nil
end

-- Inside the chosen farm? Within 300 yd of one of its spawn points (same map instance).
function W.InChosenFarm()
    local O = ns.MapOverlay
    if not (O and O.PlayerWorld) then return false end
    local x, y, instance = O.PlayerWorld()          -- (an and/or chain would keep only x)
    if not x then return false end
    local farm = chosen()
    if not farm or farm.map ~= instance then return false end
    for _, p in ipairs(farm.spawns or {}) do
        if p.x and (p.x - x) ^ 2 + (p.y - y) ^ 2 <= 300 ^ 2 then return true end
    end
    return false
end

-- The chosen farm as Session.ActivateFarm takes it: {key, name, npcs = its recorded mobs}.
function W.ChosenFarm()
    local farm = chosen()
    if not farm then return nil end
    local npcs = {}
    for _, n in ipairs(farm.npcs or {}) do if type(n.id) == 'number' and n.id > 0 then npcs[#npcs + 1] = n.id end end
    return {key = 'c' .. farm.id, name = farm.name, npcs = npcs}
end

-- Entering combat: resume an auto-paused session, or start one in the chosen farm.
function W.OnCombat(t)
    W.Activity(t)
    local Session = S()
    if not Session then return end
    local s = Session.Current()
    local passive = Session.IsPassive and Session.IsPassive()
    if s and s.autoPaused and Session.IsPaused() and not (passive and db().autoStart == true and W.InChosenFarm()) then
        s.autoPaused = nil
        Session.Start(false)
        if not passive then say('session resumed.') end
    elseif db().autoStart == true and (passive or (not Session.IsRunning() and not Session.IsPaused())) and W.InChosenFarm() then
        -- Fighting in the chosen farm makes it the active farm (a new session; the passive one ends).
        local ok = Session.ActivateFarm and W.ChosenFarm and Session.ActivateFarm(W.ChosenFarm())
        if not ok then Session.Start(true) end
        say('session started (you are fighting in the chosen farm).')
    else return end
    if ns.SessionHUD then ns.SessionHUD:Refresh() end
end

-- Crowding --------------------------------------------------------------------
local players, tapped = {}, {}
-- Options -> "Players nearby" (off by default): nothing is tracked or shown while off.
function W.CrowdOn() return db().crowdCheck == true end
function W.SeePlayer(unit, t)
    if not W.CrowdOn() then return false end
    if call(UnitIsPlayer, unit) ~= true or call(UnitIsUnit, unit, 'player') == true then return false end
    local guid = call(UnitGUID, unit)
    local key = public(guid) and guid or call(UnitName, unit)
    if not public(key) or not key then return false end
    players[key] = t or now()
    return true
end
function W.TappedByOthers(t) if W.CrowdOn() then tapped[#tapped + 1] = t or now() end end
-- {players, tapped, crowded}
function W.Crowd(t)
    if not W.CrowdOn() then return {players = 0, tapped = 0, crowded = false, off = true} end
    t = t or now()
    local n = 0
    for key, seen in pairs(players) do
        if t - seen <= W.CROWD_SECONDS then n = n + 1 else players[key] = nil end
    end
    while tapped[1] and t - tapped[1] > W.TAPPED_SECONDS do table.remove(tapped, 1) end
    return {players = n, tapped = #tapped, crowded = n >= W.CROWD_PLAYERS or #tapped >= W.CROWD_TAPPED}
end
function W.ResetCrowd() players, tapped = {}, {} end

-- Events ------------------------------------------------------------------------
local events = CreateFrame('Frame')
-- 3.6.1: bag contents (BAG_UPDATE_DELAYED) and bags put on / taken off (BAG_CONTAINER_UPDATE)
-- show in "Bags: X free" at once, not only at the window's next second.
for _, e in ipairs({'PLAYER_REGEN_DISABLED', 'LOOT_OPENED', 'NAME_PLATE_UNIT_ADDED', 'BAG_UPDATE_DELAYED', 'BAG_CONTAINER_UPDATE'}) do
    pcall(events.RegisterEvent, events, e)
end
function W.BagsChanged()
    if not W.BagsOn() then return false end
    local HUD = ns.SessionHUD
    if not (HUD and HUD.frame and HUD.frame:IsShown()) then return false end
    HUD:Refresh()
    return true
end
events:SetScript('OnEvent', function(_, event, unit)
    if event == 'BAG_UPDATE_DELAYED' or event == 'BAG_CONTAINER_UPDATE' then W.BagsChanged()
    elseif event == 'PLAYER_REGEN_DISABLED' then W.OnCombat()
    elseif event == 'LOOT_OPENED' then W.Activity()
    elseif event == 'NAME_PLATE_UNIT_ADDED' then W.SeePlayer(unit) end
end)
local sinceBag, sinceIdle = 0, 0
events:SetScript('OnUpdate', function(_, dt)
    dt = dt or 0
    sinceBag, sinceIdle = sinceBag + dt, sinceIdle + dt
    if sinceIdle >= 5 then sinceIdle = 0; W.CheckIdle() end
    if sinceBag >= W.SAMPLE then
        sinceBag = 0
        local Session = S()
        if Session and Session.IsRunning() then W.SampleBags() else W.ResetBags() end
    end
end)
W._events = events
