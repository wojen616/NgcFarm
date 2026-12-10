local name, ns = ...
local P = ns.Prices
local session
local S = {}
ns.Session = S
local cached, cachedQuality, cachedAt, cachedFee, cachedRealm, cachedSource

function S.Invalidate()
    cached = nil
end

local function xpSnapshot()
    local state = ns.Leveling and ns.Leveling.PlayerState()
    return state and {level = state.level, xp = state.xp, max = state.max} or nil
end

local function changed()
    if ns.MobMarkers then ns.MobMarkers:RefreshPlates() end
end

function S.IsRunning()
    return session ~= nil and session.minutes == nil
end

function S.Current() return session end

function S.IsRecording() return ns.Recorder ~= nil and ns.Recorder.IsRecording() end

-- 2.17: session contexts. One session table and one set of event handlers (this file and
-- Tracker.lua) collect everything; the context only decides where the counts may go.
--   passive   - automatic (Options -> Session -> Passive tracking, on by default): runs when no
--               farm is active and nothing is recorded. Session statistics only: never archived
--               to the history, no calibration sample, no drop observations per NPC
--               no farm is created or changed (Rec -> Save recent location makes one).
--   session   - Start / /ngc start without a farm: a session for the history only.
--   farm      - a saved farm made active (Activate on the Farms page, Auto-start in the chosen
--               farm): a session plus that farm's own statistics (Recorder:Track, merged once by
--               session id when the session ends).
--   recording - Rec (Recorder:Start): a new session of its own, saved through the save window.
-- Every session has an id (session.id); a new context always begins a new session, so its
-- current counters start at 0 and nothing from before is carried over.
-- 2.19: the passive session is not dropped by another context any more. It waits (suspended:
-- its clock stopped, its current location closed) while a session, an active farm or a recording
-- runs, and goes on with its counters and recent locations when that ends. Only R (Reset passive
-- session), turning passive tracking off or a long break (Passive.lua, RESTORE_SECONDS) end it.
-- Its locations (segments) are kept in Passive.lua, fed by the same handlers as the totals.
local passiveSession
function S.PassiveSession() return passiveSession end
function S.PassiveEnabled() return type(NgcFarmDB) ~= 'table' or NgcFarmDB.passive ~= false end
function S.IsPassive() return session ~= nil and session.passive == true and not session.finished end
-- The farm chosen for farming ({key, name, npcs, custom}) while its session is on, else nil.
function S.ActiveFarm()
    if not session or session.finished or session.archived or session.passive then return nil end
    return session.farm
end
-- A farming session (not passive) is running: farm marks on nameplates and the like.
function S.IsFarming() return S.IsRunning() and not session.passive end
function S.Context()
    if ns.Recorder and ns.Recorder.IsRecording() then return 'recording' end
    if not session or session.finished or session.archived then return 'idle' end
    if session.passive then return 'passive' end
    if session.farm then return 'farm' end
    return 'session'
end

local idCounter = 0
function S.NewID()
    if type(NgcFarmDB) == 'table' and ns.Recorder and ns.Recorder.NewSessionID then return ns.Recorder.NewSessionID() end
    idCounter = idCounter + 1
    return ('L%d-%d'):format(time and time() or 0, idCounter)
end

-- Count XP gained while running, including a level-up between two updates.
function S.UpdateXP()
    if not S.IsRunning() then return end
    local now, before = xpSnapshot(), session.xpSnap
    if now and before then
        local gained = 0
        if now.level > before.level or (now.level == before.level and now.xp < before.xp) then
            gained = math.max(0, before.max - before.xp) + now.xp -- wrapped into the next level
        elseif now.level == before.level then
            gained = now.xp - before.xp
        end
        session.xp = session.xp + gained
        if session.passive and gained > 0 and ns.Passive then ns.Passive.XP(session, gained) end
    elseif before and not now and ns.Leveling.AtMaxLevel and ns.Leveling.AtMaxLevel() then
        -- 3.9: the last level-up (to max level): the rest of the old level still counts.
        local gained = math.max(0, before.max - before.xp)
        session.xp = session.xp + gained
        if session.passive and gained > 0 and ns.Passive then ns.Passive.XP(session, gained) end
    end
    session.xpSnap = now
end

local function zone()
    local fn = GetRealZoneText or GetZoneText
    local ok, name = pcall(fn or function() end)
    return ok and type(name) == 'string' and name ~= '' and name or nil
end

-- The saved farm id of a key as NgcFarmDB.mapSpot / activeFarm hold it ('c<id>'), or nil.
local function farmID(key) return type(key) == 'string' and tonumber(key:match('^c(%d+)$')) or nil end
S.FarmID = farmID
local function spotName()
    local id = farmID(NgcFarmDB and NgcFarmDB.mapSpot)
    local farm = id and ns.Recorder and ns.Recorder.Get(id)
    return farm and farm.name
end

-- The last finished (non-passive) session: its report and label, kept for the Stop report and
-- the session window while a new passive session runs ({report, context, farm, id, ended}).
local lastFinished
function S.LastFinished() return lastFinished end

-- Save the current session to the history once. Empty samples are skipped.
-- A passive session is only closed: no history entry, no calibration sample, no recording.
function S.Archive()
    if not session or session.archived then return nil end
    if session.passive then session.archived = true; return nil end
    S.UpdateXP()
    local r = S.GetReport()
    lastFinished = {report = r, context = session.farm and 'farm' or (session.mode == 'custom' and 'recording') or 'session',
        farm = session.farm and session.farm.name or session.spot, id = session.id, ended = time and time() or 0}
    if not ns.History then return nil end
    session.archived = true
    if ns.Recorder then ns.Recorder:Finish(session) end
    if r.total <= 0 and (r.xp or 0) <= 0 and r.elapsed < 60 then return nil end
    -- 3.0: itemValue = every looted item (Skinning included, once); lootValue is the same number.
    return ns.History.Add({started = session.startedAt or (time and time()) or 0, seconds = math.floor(r.elapsed + .5),
        total = r.total, vendor = r.vendor, auction = r.auction, unknown = r.unknown, stale = r.stale,
        coins = r.coins, itemValue = r.itemValue, lootValue = r.itemValue, items = r.itemCount, kills = r.kills,
        xp = r.xp or 0, zone = session.zone or zone(), spot = session.spot, mode = session.mode})
end

local function newSession(passive, farm)
    session = {id = S.NewID(), passive = passive and true or nil, farm = farm, items = {},
        npcKills = {}, copper = 0, kills = 0, skins = 0, busy = 0, started = GetTime(), xp = 0,
        startedMark = ns.Tracker and ns.Tracker.Mark and ns.Tracker.Mark() or 0,
        startedAt = time and time() or 0, zone = zone(),
        spot = farm and farm.name or (not passive and spotName() or nil),
        mode = farm and 'custom' or passive and 'passive' or 'session'}
    if passive then
        passiveSession = session
        if ns.Passive then ns.Passive.Update(session) end      -- its first location
    end
    S.Invalidate()
end

-- The passive session waits while another session runs: its clock stops, its location closes.
local function suspendPassive()
    if not (session and session.passive) then return end
    if not session.minutes then S.Stop() end
    if ns.Passive then ns.Passive.Close(session) end
    session.suspended = true
    session = nil
end

-- Closes the current session without starting another: a passive one waits (suspended), any other
-- is stopped and archived (a custom farm's increment is merged then, see Recorder:Finish).
local function closeSession()
    if not session or session.archived then return end
    if session.passive then suspendPassive(); return end
    if not session.minutes then S.Stop() end
    S.Archive()
end

-- Start(false) resumes a paused session; Start(true) starts a new sample.
-- A finished session (Stop/Finish) is never resumed: Start begins a new one.
-- A passive session is replaced by a new session (its counters do not carry over); only an
-- auto-paused passive session is resumed by Start(false) (Watch: fighting again).
function S.Start(reset)
    local fresh = reset or not session or session.finished
    if session and session.passive and not session.finished and not (reset == false and session.minutes) then fresh = true end
    if fresh then
        closeSession()
        newSession(false)
        if type(NgcFarmDB) == 'table' then NgcFarmDB.activeFarm = nil end
    elseif session.minutes then
        session.started = GetTime() - session.minutes * 60
        session.minutes = nil
        if session.passive and ns.Passive then ns.Passive.Resume(session) end
    end
    if ns.Tracker then ns.Tracker.Resync() end
    session.xpSnap = xpSnapshot()
    changed()
end

-- Passive tracking when nothing else is on (option on, no session, no recording): the passive
-- session that waited goes on (its counters and recent locations kept, a new location opened),
-- otherwise a new one begins.
function S.ResumePassive()
    if not S.PassiveEnabled() then return false end
    if session and not session.finished and not session.archived and not session.suspended then return false end
    if ns.Recorder and ns.Recorder.IsRecording() then return false end
    local p = passiveSession
    if p and not p.finished then
        session = p
        p.suspended, p.autoPaused = nil, nil
        if p.minutes then p.started = GetTime() - p.minutes * 60; p.minutes = nil end
        -- Corpses killed meanwhile (by the recording or farm session) are not its kills.
        p.startedMark = ns.Tracker and ns.Tracker.Mark and ns.Tracker.Mark() or p.startedMark
        if ns.Passive then ns.Passive.Update(p) end
        S.Invalidate()
    else
        newSession(true)
    end
    if ns.Tracker then ns.Tracker.Resync() end
    session.xpSnap = xpSnapshot()
    changed()
    return true
end

-- Options -> Session -> Passive tracking. Off ends only the passive session (also one waiting
-- behind a farm session or a recording); those and the kill counts on nameplates go on.
function S.SetPassiveEnabled(on)
    if type(NgcFarmDB) ~= 'table' then return end
    NgcFarmDB.passive = on and true or false
    if on then S.ResumePassive() return end
    if passiveSession then passiveSession.finished, passiveSession.archived = true, true end
    passiveSession = nil
    if type(NgcFarmCharDB) == 'table' then NgcFarmCharDB.passive = nil end
    if session and session.passive then
        session = nil
        S.Invalidate()
        changed()
    end
end

-- Auto-pause took idle minutes off the session: the passive locations lose them too.
function S.TakeIdle(seconds)
    if session and session.passive and ns.Passive then ns.Passive.TakeIdle(session, seconds) end
end

-- A summary of a recent location is open (its farm not saved or cancelled yet).
function S.SnapshotPending()
    local d = ns.Recorder and ns.Recorder.PendingDraft and ns.Recorder.PendingDraft()
    return type(d) == 'table' and d.fromPassive ~= nil
end

-- R (Reset passive session), after its confirmation. expected: the id of the passive session the
-- confirmation was opened for - a different session (another mode, a reset meanwhile) is never
-- reset by an old dialog. Refused while a recent location's summary is open (it would be lost).
-- The passive session ends: its counters and recent locations are cleared and a new one begins
-- here with a new id. Saved farms, K counts, history, drop data, settings and excluded items stay.
-- Returns ok, reason ('mode' | 'changed' | 'summary').
function S.ResetPassive(expected)
    if not S.IsPassive() or (ns.Recorder and ns.Recorder.IsRecording()) then return false, 'mode' end
    if expected ~= nil and session.id ~= expected then return false, 'changed' end
    if S.SnapshotPending() then return false, 'summary' end
    if ns.Passive then ns.Passive.Close(session) end
    session.finished, session.archived = true, true
    passiveSession = nil
    if type(NgcFarmCharDB) == 'table' then NgcFarmCharDB.passive = nil end
    newSession(true)
    if ns.Tracker then ns.Tracker.Resync() end
    session.xpSnap = xpSnapshot()
    changed()
    return true
end

-- Save recent location: the segment to save (Passive.Recent) of the passive session, also while
-- it waits behind another session. Returns segment, passive session (nil when there is none).
function S.RecentLocation()
    local p = passiveSession
    if not (p and not p.finished and ns.Passive) then return nil end
    return ns.Passive.Recent(p), p
end
-- Freeze that segment and return its farm (the summary's stable copy), or nil.
function S.SnapshotRecent()
    local g, p = S.RecentLocation()
    if not g then return nil end
    return ns.Passive.Snapshot(p, g)
end
-- The summary closed: saved as farmID, or cancelled (nil). Another passive session (reset,
-- turned off) has nothing to mark.
function S.ReleaseSnapshot(source, farmID)
    local p = passiveSession
    if type(source) ~= 'table' or not (p and ns.Passive) or p.id ~= source.session then return false end
    return ns.Passive.Release(p, source.segment, farmID)
end

-- Activate (Farms page), Auto-start in the chosen farm, or the farm that was active before a
-- /reload. farm: {key = the saved farm's id as NgcFarmDB.mapSpot holds it ('c<id>'), name,
-- npcs = {NPC ids of the farm}}. The current session ends (passive: waits; a session or another
-- farm: archived, its farm increment merged) and a new one begins with zero counters.
-- The farm already active: nothing happens (no reset). Refused while recording.
-- Returns ok, 'already' | 'started' | 'recording'.
function S.ActivateFarm(farm)
    if type(farm) ~= 'table' or farm.key == nil then return false end
    if ns.Recorder and ns.Recorder.IsRecording() then return false, 'recording' end
    local active = S.ActiveFarm()
    if active and active.key == farm.key then return true, 'already' end
    local custom = farmID(farm.key)
    if not (custom and ns.Recorder and ns.Recorder.Get(custom)) then return false end
    closeSession()
    local npcs = {}
    for _, id in ipairs(type(farm.npcs) == 'table' and farm.npcs or {}) do
        if type(id) == 'number' and id > 0 then npcs[#npcs + 1] = id end
    end
    local entry = {key = farm.key, name = farm.name or spotName() or tostring(farm.key), npcs = npcs, custom = custom}
    newSession(false, entry)
    if type(NgcFarmDB) == 'table' then
        NgcFarmDB.mapSpot = farm.key
        NgcFarmDB.activeFarm = {key = entry.key, name = entry.name, npcs = npcs}
    end
    if custom and ns.Recorder and ns.Recorder.Track then ns.Recorder:Track(custom) end
    if ns.Tracker then ns.Tracker.Resync() end
    session.xpSnap = xpSnapshot()
    changed()
    return true, 'started'
end

-- After login or /reload: the farm that was active (saved in NgcFarmDB.activeFarm, its increment
-- was merged at logout) starts a new session, otherwise passive tracking. Once per login.
local restored = false
function S.Restore()
    if restored then return end
    restored = true
    -- 2.19: the passive session of this character from before a /reload or a short break waits
    -- to go on (an active farm restored below starts in front of it).
    local char = type(NgcFarmCharDB) == 'table' and NgcFarmCharDB or nil
    if char and char.passive ~= nil then
        if S.PassiveEnabled() and ns.Passive and not passiveSession then passiveSession = ns.Passive.Unpack(char.passive) end
        char.passive = nil
    end
    local saved = type(NgcFarmDB) == 'table' and NgcFarmDB.activeFarm
    if type(saved) == 'table' and saved.key ~= nil and not (session and not session.finished) then
        local id = farmID(saved.key)
        local valid = id ~= nil and ns.Recorder ~= nil and ns.Recorder.Get(id) ~= nil
        if valid and S.ActivateFarm(saved) then return end
        NgcFarmDB.activeFarm = nil
    end
    S.ResumePassive()
end

function S.Stop()
    if session and not session.minutes then
        S.UpdateXP()
        if ns.Tracker then ns.Tracker.Busy() end
        if session.passive and ns.Passive then ns.Passive.Pause(session) end
        session.minutes = math.max((GetTime() - session.started) / 60, 1 / 60)
    end
    changed()
end

S.Pause = S.Stop

-- Stop: the session ends (archived; a farm's increment merged) and passive tracking starts again.
-- Returns the finished session's report (nil for a passive one).
function S.Finish()
    S.Stop()
    local r
    if session then
        local wasPassive = session.passive
        session.finished = true
        if not wasPassive then r = S.GetReport() end
        S.Archive()
        if type(NgcFarmDB) == 'table' then NgcFarmDB.activeFarm = nil end
    end
    S.ResumePassive()
    return r
end

function S.IsPaused()
    return session ~= nil and session.minutes ~= nil and not session.finished
end

-- Reset: a new session of the same kind (passive stays passive, the active farm stays active).
-- Passive: S.ResetPassive (the session window asks first, see SessionHUD R).
function S.Reset()
    if S.IsPassive() then return S.ResetPassive(session.id) end
    local farm = S.ActiveFarm()
    if farm and not (ns.Recorder and ns.Recorder.IsRecording()) then
        closeSession()
        session.finished = true
        S.ActivateFarm(farm)
        return
    end
    S.Start(true)
end

-- 3.6.1: GP/H of a report, the one calculation behind the session window (GP/H row, Gold / h row)
-- and its hover card: the report's Total (coins + loot at the chosen price source) over the
-- report's session time (r.elapsed: the same session as the loot; stands while paused, 0 after a
-- reset, kept over a /reload; a passive session counts its idle time too, see Watch.CheckIdle).
-- Under GPH_MIN_SECONDS there is no believable average yet: nil ('collecting data'), never an
-- extrapolation of the first seconds. No cap and no factor. Returns copper per hour or nil, seconds.
S.GPH_MIN_SECONDS = 60
-- 3.8: the one per-hour rule of the session window: value over the report's session time
-- (r.elapsed, see above), nil for the first GPH_MIN_SECONDS. Returns value per hour or nil, seconds.
local function perHour(r, value)
    local seconds = tonumber(r and r.elapsed) or 0
    if seconds ~= seconds or seconds < 0 then seconds = 0 end
    if seconds < S.GPH_MIN_SECONDS then return nil, seconds end
    return (tonumber(value) or 0) * 3600 / seconds, seconds
end
function S.GoldPerHour(r) return perHour(r, r and r.total) end
-- 3.8: kills per hour (k/h) of a report: the session's kills over the same session time as GP/H
-- (idle of a passive session included, stands while paused, 0 after a reset, kept over a /reload);
-- nil for the first minute. Used by the panel's kills row, the hover card and GetReport.
function S.KillsPerHour(r) return perHour(r, r and r.kills) end

function S.GetReport()
    if not session then
        return {active = false, running = false, elapsed = 0, minutes = 0,
            total = 0, vendor = 0, auction = 0, unknown = 0, stale = 0, perHour = 0, xp = 0, xpPerHour = 0, paused = false, finished = false,
            coins = 0, items = 0, lootValue = 0, kills = 0, skins = 0, killsPerHour = 0, killsPerHourReady = false,
            itemCount = 0, itemValue = 0, pending = 0, qualities = {},
            passive = false, context = S.Context(), perHourReady = false}
    end
    local now = GetTime()
    local elapsed = session.minutes and session.minutes * 60 or math.max(0, now - session.started)
    local fee = NgcFarmDB and NgcFarmDB.fee or 0.05
    local realm = P.RealmKey()
    local source = P.Source and P.Source() or 'blackthornes'
    -- Revalue changed loot/data immediately; live AH scans are picked up within 5s.
    if not cached or fee ~= cachedFee or realm ~= cachedRealm or source ~= cachedSource or now < cachedAt or now - cachedAt >= 5 then
        cached = P.Basket(session.items, 1, fee)
        -- 2.24: the same loot by item quality (the session window's breakdown), from the same quotes.
        cachedQuality = P.Breakdown and P.Breakdown(session.items, fee) or nil
        cachedAt, cachedFee, cachedRealm, cachedSource = now, fee, realm, source
    end
    local result = {}
    for key, value in pairs(cached) do result[key] = value end
    result.active, result.running = true, session.minutes == nil
    result.passive, result.context, result.farm, result.id = session.passive == true, S.Context(), session.farm, session.id
    result.segment = session.passive and ns.Passive and ns.Passive.Current(session) or nil     -- where you are (passive)
    result.paused, result.finished = session.minutes ~= nil and not session.finished, session.finished == true
    result.elapsed, result.minutes = elapsed, elapsed / 60
    -- 3.0: one Loot. Every item you receive counts in it once, whatever it came from (corpse,
    -- Skinning, a chest ...): Total = coins looted + the estimated value of the items.
    --   coins      = coins looted (real gold)
    --   itemValue  = the estimated value of all looted items, not gold earned (lootValue: the same)
    --   itemCount  = pieces looted (stack quantities, not item ids)
    --   pending    = pieces whose item data has not loaded yet (no quality, no price so far)
    --   qualities  = {[quality] = {count, value, unknown}} (see Prices.Breakdown)
    local b = cachedQuality
    result.items = cached.total
    result.itemValue = cached.total
    result.lootValue = cached.total
    result.coins = session.copper or 0
    result.total = cached.total + result.coins
    result.itemCount = b and b.count or 0
    result.pending = b and b.pending or 0
    result.qualities = b and b.qualities or {}
    result.kills = ns.Tracker and ns.Tracker.SessionKills and ns.Tracker.SessionKills(session) or session.kills or 0
    result.skins = session.skins or 0
    -- 3.8: from S.KillsPerHour (0 and killsPerHourReady = false for the first minute).
    local kph = S.KillsPerHour(result)
    result.killsPerHour, result.killsPerHourReady = kph or 0, kph ~= nil
    result.busy = ns.Tracker and session.minutes == nil and ns.Tracker.Busy() or session.busy or 0
    -- 3.6.1: from S.GoldPerHour (0 and perHourReady = false for the first minute).
    local gph = S.GoldPerHour(result)
    result.perHour, result.perHourReady = gph or 0, gph ~= nil
    result.xp = session.xp or 0
    result.xpPerHour = result.xp * 3600 / math.max(elapsed, 1)
    local state = ns.Leveling and ns.Leveling.PlayerState()
    -- 3.9: Leveling.ShowXPStats - false at max level: every XP display hides (the numbers stay).
    result.showXP = not (ns.Leveling and ns.Leveling.ShowXPStats and not ns.Leveling.ShowXPStats())
    result.leveling = state ~= nil
    result.xpToLevel = state and state.need or nil
    result.secondsToLevel = state and result.xpPerHour > 0 and state.need * 3600 / result.xpPerHour or nil
    return result
end

local function printLine(message)
    DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r ' .. message)
end

-- Coins as the game shows them: amount followed by the gold/silver/copper icon,
-- from the highest non-zero unit down (1[g] 38[s] 24[c], 38[s] 24[c], 24[c]).
local GOLD = '|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t'
local SILVER = '|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t'
local COPPER = '|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t'
local function coins(copper)
    if type(copper) ~= 'number' or copper ~= copper then return nil end
    copper = math.floor(copper + 0.5)
    local sign = copper < 0 and '-' or ''
    copper = math.abs(copper)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local digits = tostring(g):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
    if g > 0 then return sign .. digits .. GOLD .. ' ' .. s .. SILVER .. ' ' .. c .. COPPER end
    if s > 0 then return sign .. s .. SILVER .. ' ' .. c .. COPPER end
    return sign .. c .. COPPER
end
ns.Coins = coins

local function money(copper)
    if copper == nil then return 'No price' end
    return coins(copper) or 'No price'
end
ns.Money = money

local function quote(item, count)
    local q, err = P.Quote(item, count, nil, NgcFarmDB.fee)
    if not q then printLine(err); return end
    printLine(string.format('Item %d x%d | Vendor: %s | AH after cut: %s',
        q.itemID, q.count, money(q.vendorTotal), money(q.auctionNet)))
    if type(q.vendorMeta) == 'table' then printLine('Vendor: ' .. q.vendorMeta.source) end
    if type(q.marketMeta) == 'table' then
        local m = q.marketMeta
        printLine(string.format('AH: %s / %s / %s%s', m.source, m.realm, m.field,
            m.stale and ' | stale price (>48h) or unknown scan time' or ''))
    end
    printLine('Selected value: ' .. q.route .. ' / ' .. money(q.total))
end

-- r: a finished session's report (Stop); otherwise the current session, or the last finished one
-- while only passive tracking runs.
local function report(r)
    if not r then
        if session and not session.passive then r = S.GetReport()
        elseif lastFinished then r = lastFinished.report end
    end
    if not r then printLine('Use /ngc start to begin a session, or /ngc add ID COUNT to add loot.'); return end
    printLine(string.format('Session %.1f min: %s; estimated %s/h.', r.minutes, money(r.total), money(r.perHour)))
    printLine(string.format('Vendor: %s | AH after cut: %s | Unpriced items: %d | Items with stale AH prices: %d',
        money(r.vendor), money(r.auction), r.unknown, r.stale))
    printLine(string.format('Coins looted: %s | Loot: %s (%d items) | Kills: %d (%.0f/h)',
        money(r.coins), money(r.itemValue or r.lootValue), r.itemCount or 0, r.kills, r.killsPerHour))
    printLine('Coins are real gold; Loot is the estimated value of your items, not sold yet. Repairs, deposits and unsold items are not included.')
end

-- Match only localized SELF loot messages; other players' loot is not ours.
local function lootPattern(format)
    if type(format) ~= 'string' then return nil end
    return '^' .. format:gsub('%%s', '\001'):gsub('%%d', '\002')
        :gsub('([%(%)%.%%%+%-%*%?%[%]%^%$])', '%%%1')
        :gsub('\001', '(.-)'):gsub('\002', '(%%d+)') .. '$'
end

-- 2.14.0: respawn timers were removed (dynamic respawns made their forecasts
-- unreliable). Drops only that feature's leftovers: the Options -> Map toggle
-- (NgcFarmDB.respawnTimers) and the respawn intervals learned from recordings
-- (NgcFarmDB.observed[npc].respawn). Kills, skins, coins and loot counts of each NPC,
-- custom farms and every other setting stay as they are. Safe to run on every login.
-- Returns the number of fields removed.
function S.MigrateSavedVariables(db)
    if type(db) ~= 'table' then return 0 end
    local removed = 0
    if db.respawnTimers ~= nil then db.respawnTimers = nil; removed = removed + 1 end
    if type(db.observed) == 'table' then
        for _, o in pairs(db.observed) do
            if type(o) == 'table' and o.respawn ~= nil then o.respawn = nil; removed = removed + 1 end
        end
    end
    return removed
end

local lootPatterns = {}
local frame = CreateFrame('Frame')
frame:RegisterEvent('ADDON_LOADED')
frame:RegisterEvent('CHAT_MSG_LOOT')
frame:RegisterEvent('CHAT_MSG_MONEY')
frame:RegisterEvent('GET_ITEM_INFO_RECEIVED')
frame:RegisterEvent('PLAYER_XP_UPDATE')
frame:RegisterEvent('PLAYER_LOGOUT')
frame:RegisterEvent('PLAYER_ENTERING_WORLD')
-- 2.19: the passive session's location (subzone stays, Passive.lua). Nothing is counted here.
frame:RegisterEvent('ZONE_CHANGED')
frame:RegisterEvent('ZONE_CHANGED_INDOORS')
frame:RegisterEvent('ZONE_CHANGED_NEW_AREA')
frame:SetScript('OnEvent', function(_, event, arg)
    if event == 'ADDON_LOADED' and arg == name then
        -- 2.0 rename: take over the settings, history and data saved by Skinning Gold
        -- (copy WTF\...\SavedVariables\SkinningGold.lua to NgcFarm.lua to bring them over).
        if type(NgcFarmDB) ~= 'table' and type(SkinningGoldDB) == 'table' then NgcFarmDB = SkinningGoldDB end
        SkinningGoldDB = nil
        NgcFarmDB = type(NgcFarmDB) == 'table' and NgcFarmDB or {}
        local fee = NgcFarmDB.fee
        if type(fee) ~= 'number' or fee ~= fee or fee < 0 or fee > 1 then NgcFarmDB.fee = 0.05 end
        S.MigrateSavedVariables(NgcFarmDB)
        -- 3.0: one kind of farm (Migrate.lua). Versioned: runs once, a /reload finds nothing to do.
        if ns.Migrate then
            local ok, report = pcall(ns.Migrate.Run, NgcFarmDB)
            S.migration = ok and report or {status = 'error', error = tostring(report)}
            if not ok then printLine('data migration failed (' .. tostring(report) .. '). Your data was not changed further; /ngc backup shows the snapshot.') end
        end
        if ns.History then ns.History.Validate() end
    elseif event == 'PLAYER_ENTERING_WORLD' then
        S.Restore()            -- passive tracking, or the farm active before a /reload (once per login)
        if S.IsPassive() and ns.Passive then ns.Passive.Update(session) end
    elseif event == 'ZONE_CHANGED' or event == 'ZONE_CHANGED_INDOORS' or event == 'ZONE_CHANGED_NEW_AREA' then
        if S.IsPassive() and ns.Passive then ns.Passive.Update(session) end
    elseif event == 'PLAYER_LOGOUT' then
        -- The passive session (current or waiting) is kept per character for the next login
        -- (Passive.lua: after a /reload or a short break it goes on).
        if passiveSession and not passiveSession.finished and S.PassiveEnabled() and ns.Passive and type(NgcFarmCharDB) == 'table' then
            NgcFarmCharDB.passive = ns.Passive.Pack(passiveSession)
        end
        -- A session open at logout is saved as it stands (a passive one is only closed). The
        -- active farm stays chosen (NgcFarmDB.activeFarm): after login it starts a new session.
        if session and not session.archived then S.Stop(); S.Archive() end
    elseif event == 'GET_ITEM_INFO_RECEIVED' then
        -- Fires for every item the client loads (AH, bags, chat links): only the arrived
        -- item's quotes go, and the session / main window recalculate only when it matters.
        local id = P.ItemID(arg)
        if not id or not P.ItemInfoReceived then
            if P.InvalidateQuotes then P.InvalidateQuotes() end
            S.Invalidate()
            if ns.UI then ns.UI.dirty = true end
        else
            local waited = P.ItemInfoReceived(id)
            if waited or (session and session.items and session.items[id]) then S.Invalidate() end
            if waited and ns.UI then ns.UI.dirty = true end
        end
    elseif event == 'PLAYER_XP_UPDATE' then
        if arg == nil or arg == 'player' then S.UpdateXP() end
    elseif event == 'CHAT_MSG_LOOT' and session and not session.minutes then
        local link, count
        -- Patterns are built once per localized format string.
        if lootPatterns.multipleFormat ~= LOOT_ITEM_SELF_MULTIPLE or lootPatterns.singleFormat ~= LOOT_ITEM_SELF then
            lootPatterns = {multipleFormat = LOOT_ITEM_SELF_MULTIPLE, singleFormat = LOOT_ITEM_SELF,
                multiple = lootPattern(LOOT_ITEM_SELF_MULTIPLE), single = lootPattern(LOOT_ITEM_SELF)}
        end
        local multiple, single = lootPatterns.multiple, lootPatterns.single
        if multiple then link, count = arg:match(multiple) end
        if not link and single then link = arg:match(single) end
        local id = P.ItemID(link)
        if id then
            -- Every item received counts once in Loot (corpse, Skinning, chests ...). Where it came
            -- from is worked out from the loot windows (Tracker, Recorder, Passive) for the drop
            -- statistics only: a Skinning window is never a corpse observation.
            local n = tonumber(count) or 1
            session.items[id] = (session.items[id] or 0) + n
            if session.passive and ns.Passive then ns.Passive.Received(session, id, n) end
            S.Invalidate()
        end
    elseif event == 'CHAT_MSG_MONEY' and session and not session.minutes then
        local copper = ns.Tracker and ns.Tracker.MoneyFromChat(arg) or 0
        if copper > 0 then
            session.copper = (session.copper or 0) + copper
            if session.passive and ns.Passive then ns.Passive.Money(session, copper) end
        end
    end
end)

SLASH_NGCFARM1 = '/ngc'
SLASH_NGCFARM2 = '/ngcfarm'
SLASH_NGCFARM3 = '/sg'
SlashCmdList.NGCFARM = function(text)
    local command, rest = text:match('^%s*(%S*)%s*(.-)%s*$')
    command = command:lower()
    if command == '' or command == 'show' then
        if ns.UI then ns.UI:Toggle() end
    elseif command == 'plates' then
        if ns.KillPlates then ns.KillPlates:Report(printLine) end
    elseif command == 'debug' then
        NgcFarmDB.debug = not (NgcFarmDB.debug == true) or nil
        printLine('Debug messages ' .. (NgcFarmDB.debug and 'on (kill labels on nameplates: placement and kills). /ngc debug again turns them off.' or 'off.'))
    elseif command == 'map' then
        if ns.MapOverlay then ns.MapOverlay:Diagnose(printLine) end
    elseif command == 'hud' then
        if ns.SessionHUD then
            if rest:lower() == 'reset' then ns.SessionHUD:ResetLayout(); printLine('Session window reset to its default place and look.')
            else ns.SessionHUD:Toggle() end
        end
    elseif command == 'price' then
        local item, quantity = rest:match('^(|c%x+|Hitem:[^|]+|h.-|h|r)%s*(.*)$')
        if not item then item, quantity = rest:match('^(|cn[%w_]+:|Hitem:[^|]+|h.-|h|r)%s*(.*)$') end
        if not item then item, quantity = rest:match('^(|Hitem:[^|]+|h.-|h)%s*(.*)$') end
        if not item then item, quantity = rest:match('^(item:%S+)%s*(.*)$') end
        if not item then item, quantity = rest:match('^(%d+)%s*(.*)$') end
        local id = P.ItemID(item)
        local count = quantity == '' and 1 or quantity and quantity:match('^%d+$') and tonumber(quantity)
        if id and count and count >= 1 and count <= 2147483647 then quote(id, count)
        else printLine('/ngc price ID [COUNT] or an item link (COUNT must be a positive whole number)') end
    elseif command == 'backup' then
        local M = ns.Migrate
        if not M then return end
        if rest:lower() == 'restore' then
            local ok, why = M.Restore(NgcFarmDB)
            printLine(ok and 'the 2.x data is back from the snapshot. Install NgcFarm 2.24 now, or /reload to migrate again.'
                or ('nothing restored: ' .. tostring(why) .. '.'))
        else printLine(M.Describe(NgcFarmDB)) end
    elseif command == 'start' then
        S.Start(true)
        printLine('Session started. Tracking your new loot from chat messages. Use /ngc stop to finish.')
    elseif command == 'stop' then
        if S.IsPassive() then printLine('Passive tracking runs on its own (Settings -> Session). /ngc start begins a session.'); return end
        report(S.Finish())
    elseif command == 'pause' then
        if S.IsPassive() then printLine('Passive tracking runs on its own. /ngc start begins a session.')
        elseif S.IsRunning() then S.Pause(); printLine('Session paused. Use /ngc resume to continue.')
        else printLine('No running session to pause.') end
    elseif command == 'resume' then
        if S.IsPaused() then S.Start(false); printLine('Session resumed.')
        else printLine('No paused session. Use /ngc start to begin a new one.') end
    elseif command == 'add' then
        local id, count = rest:match('^(%d+)%s+(%d+)$')
        id, count = tonumber(id), tonumber(count)
        if not P.ItemID(id) or not count or count < 1 or count > 1000000 then printLine('/ngc add ID COUNT'); return end
        if not session or S.IsPassive() then S.Start(true) end
        session.items[id] = (session.items[id] or 0) + count
        S.Invalidate()
        printLine('Added to session: ' .. id .. ' x' .. count)
    elseif command == 'minutes' then
        local minutes = tonumber(rest)
        if session and not session.passive and minutes and minutes > 0 and minutes < 1000000 then session.minutes = minutes; report()
        else printLine('After adding loot, use /ngc minutes NUMBER to set the session duration.') end
    elseif command == 'report' then report()
    elseif command == 'fee' then
        local percent = tonumber(rest)
        if percent and percent >= 0 and percent <= 100 then
            NgcFarmDB.fee = percent / 100
            printLine('Auction House cut: ' .. percent .. '%')
        else printLine('/ngc fee PERCENT (0-100)') end
    else
        printLine('/ngc hud [reset] | map | plates | debug | price ID [COUNT] | start | pause | resume | stop | report | add ID COUNT | minutes N | fee PERCENT | backup')
        printLine('Market: ' .. (P.RealmKey() or 'realm/faction unavailable') .. '. Auction House cut: ' .. NgcFarmDB.fee * 100 .. '%.')
    end
end
