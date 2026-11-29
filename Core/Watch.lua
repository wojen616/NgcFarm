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
-- Free slots in ordinary bags (profession bags do not take loot).
function W.FreeSlots()
    local container = C_Container
    local getFree = container and container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
    if type(getFree) ~= 'function' then return nil end
    local free, any = 0, false
    for bag = 0, 4 do
        local n, kind = call(getFree, bag)
        if type(n) == 'number' and (kind == nil or kind == 0) then free = free + n; any = true end
    end
    return any and free or nil
end

local samples = {}
-- Options -> "Bag space" (off by default): no sampling and nothing shown while off.
function W.BagsOn() return db().bagCheck == true end
function W.SampleBags(t)
    if not W.BagsOn() then return end
    local free = W.FreeSlots()
    if not free then return end
    t = t or now()
    samples[#samples + 1] = {t = t, free = free}
    while #samples > 1 and t - samples[1].t > W.WINDOW do table.remove(samples, 1) end
end
function W.ResetBags() samples = {} end

-- {free, perMinute (slots filled per minute), minutes (until full), warn}
function W.Bags()
    if not W.BagsOn() then return nil end
    local free = W.FreeSlots()
    if not free then return nil end
    local first, last = samples[1], samples[#samples]
    local perMinute, minutes
    if first and last and last.t - first.t >= 120 and first.free > last.free then
        perMinute = (first.free - last.free) / ((last.t - first.t) / 60)
        minutes = free / perMinute
    end
    return {free = free, perMinute = perMinute, minutes = minutes,
        warn = free <= W.BAG_WARN_FREE or (minutes ~= nil and minutes < W.BAG_WARN_MINUTES)}
end

-- Idle pause / auto start ------------------------------------------------------
function W.IdleMinutes()
    local m = tonumber(db().autoPauseMinutes)
    return m and math.max(1, math.min(30, math.floor(m))) or 3
end
function W.AutoPauseOn() return db().autoPause ~= false end

local lastActivity, lastKills = now(), 0
function W.Activity(t) lastActivity = t or now() end

-- Pause after IdleMinutes without kills, loot or combat; the idle time is taken off.
function W.CheckIdle(t)
    t = t or now()
    local Session = S()
    local s = Session and Session.Current()
    if not (s and Session.IsRunning()) then lastKills = 0; return false end
    local kills = ns.Tracker and ns.Tracker.SessionKills and ns.Tracker.SessionKills(s) or s.kills or 0
    if kills ~= lastKills then lastKills = kills; lastActivity = t end
    if lastActivity < s.started then lastActivity = s.started end
    if not W.AutoPauseOn() or t - lastActivity < W.IdleMinutes() * 60 then return false end
    local idle = t - lastActivity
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

-- Inside the chosen farm? (Database farm: within the farm radius of its centre;
-- custom farm: within 300 yd of one of its spawn points.)
function W.InChosenFarm()
    local O = ns.MapOverlay
    if not (O and O.PlayerWorld) then return false end
    local x, y, instance = O.PlayerWorld()          -- (an and/or chain would keep only x)
    if not x then return false end
    local id = db().mapSpot
    if type(id) == 'string' and ns.Recorder then
        local farm = ns.Recorder.Get(tonumber(id:match('^c(%d+)$')))
        if not farm or farm.map ~= instance then return false end
        for _, p in ipairs(farm.spawns or {}) do
            if p.x and (p.x - x) ^ 2 + (p.y - y) ^ 2 <= 300 ^ 2 then return true end
        end
        return false
    end
    local r = ns.RouteData and ns.RouteData.routes and ns.RouteData.routes[id]
    local radius = ns.RouteData and ns.RouteData.candidateRadius or 800
    return r ~= nil and r.map == instance and (r.x - x) ^ 2 + (r.y - y) ^ 2 <= radius ^ 2
end

-- The chosen farm (NgcFarmDB.mapSpot) as Session.ActivateFarm takes it: {key, name, npcs}.
-- NPC ids: a custom farm's recorded mobs, a database farm's own NPC (Single Mob) or the
-- members of its route (NgcFarmDB.routeNPCs, set when the farm was shown).
function W.ChosenFarm()
    local id = db().mapSpot
    if id == nil then return nil end
    local name, npcs = nil, {}
    if type(id) == 'string' and ns.Recorder then
        local farm = ns.Recorder.Get(tonumber(id:match('^c(%d+)$')))
        if not farm then return nil end
        name = farm.name
        for _, n in ipairs(farm.npcs or {}) do if type(n.id) == 'number' and n.id > 0 then npcs[#npcs + 1] = n.id end end
    else
        for _, spot in ipairs(ns.Spots or {}) do if spot.id == id then name = spot.name; break end end
        if type(id) == 'number' then npcs[1] = id end
        if db().mode == 'ultimate' then
            for _, n in ipairs(type(db().routeNPCs) == 'table' and db().routeNPCs or {}) do
                if type(n) == 'number' and n ~= id then npcs[#npcs + 1] = n end
            end
        end
    end
    return {key = id, name = name, npcs = npcs}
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

-- A better-ranked farm to suggest when this one is crowded (from the main window list).
function W.Alternative()
    local panel = ns.UI and ns.UI.panel
    local current = db().mapSpot
    for _, b in ipairs(panel and panel.rows or {}) do
        local row = b.row
        if row and row.eligible ~= false and row.spot and row.spot.id ~= current and not row.custom then return row.spot end
    end
end

-- Events ------------------------------------------------------------------------
local events = CreateFrame('Frame')
for _, e in ipairs({'PLAYER_REGEN_DISABLED', 'LOOT_OPENED', 'NAME_PLATE_UNIT_ADDED'}) do pcall(events.RegisterEvent, events, e) end
events:SetScript('OnEvent', function(_, event, unit)
    if event == 'PLAYER_REGEN_DISABLED' then W.OnCombat()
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
