local _, ns = ...
-- Your farms (3.0: the one kind of farm; stored in NgcFarmDB.customFarms, shown as "Farm").
-- Rec in the session window records: every looted mob (NPC id/name and where you stood, each
-- corpse once - Skinning the same corpse is not a second kill), your path, and the loot, coins and
-- XP gained. Stop opens the summary; Save stores the farm: spawn points (kills merged within
-- SPAWN_MERGE yards), kill rate and what you really collected. The sample is graded gold / silver /
-- bronze / poor by your own kills and recorded time. Nothing is modelled: no drop table, no
-- expected loot, only what you recorded (and a farm made from passive activity, Passive.lua).
--
-- 2.12: a saved farm can be continued (Continue recording in the session window when you
-- stand in it again, or on its details page). The new session is a separate increment
-- (its own session id); Save changes merges the raw counts into the farm once.
-- Schema 2 (NgcFarmDB.customSchema) adds per farm: killCount (all qualifying kills),
-- drop (raw loot observations per NPC id: corpses opened, item occurrences and pieces,
-- Skinning windows, items without a verified source), mergedSessions (ids already merged,
-- the latest MERGED_SESSIONS), recentGUIDs (corpses of the last RECENT_SECONDS, so a corpse
-- opened again right after continuing is not a second kill) and uiMap (zone map id).
--
-- 2.15: schema 3 adds excluded = {[itemID] = time} per farm: items taken off the farm's item
-- list (the X beside an item). An exclusion hides the item from the list and from the estimate
-- of that one farm only; the raw data stays (items = pieces received, drop = loot observations,
-- mobLoot = loot per mob), so drop chances, kills and the totals you earned do not change and
-- a restored item comes back with every statistic, including what was collected while hidden.
-- A draft (an unsaved recording) keeps its changes apart in excludeAdd and they reach the farm
-- only on Save / Save changes; Discard leaves the saved farm as it was.
-- 3.1: removal is permanent (schema 6). There is no Restore: the X writes the item id into
-- excluded and nothing in the UI takes it out again. An excluded item never comes back on that
-- farm's list (after /reload, a new drop, Continue or a merged session). Its raw counts stay, so
-- kills, the other items' drop chances and the loot you received do not change.
local R = {MAX_KILLS = 1500, MAX_PATH = 600, PATH_STEP = 15, SAMPLE = 2, WARN_FARMS = 100, DUP_SECONDS = 60, DUP_YARDS = 8,
    SPAWN_MERGE = 15, SCHEMA = 7, MAX_STORED_KILLS = 1500, MERGED_SESSIONS = 40, RECENT_GUIDS = 200, RECENT_SECONDS = 1800,
    NEAR_YARDS = 100, SMALL_SAMPLE = 20, EMPTY_CHECK = 1.5}
ns.Recorder = R
-- Sample grades, best first: the one source of the thresholds (grade, HUD, SAMPLE card, next grade,
-- summaries, the notice, tooltips). Kills (qualifying kills) AND recorded minutes are both needed; a
-- value equal to a threshold counts. Only your own recorded kills and time count (an imported farm's
-- numbers are kept apart in farm.legacy). The last one (Poor) is the starting grade below Bronze. The
-- grade is never stored: saved farms are graded from their saved kills and time each time, so
-- changing a threshold regrades them all (2.20: lower thresholds).
R.GRADES = {
    {key = 'gold', name = 'Gold', kills = 200, minutes = 30},
    {key = 'silver', name = 'Silver', kills = 75, minutes = 15},
    {key = 'bronze', name = 'Bronze', kills = 20, minutes = 5},
    {key = 'poor', name = 'Poor', kills = 0, minutes = 0},
}

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h end
end
local function public(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
local function round(v) return math.floor(v * 10 + .5) / 10 end
-- The key of a mob in a farm: its NPC id, or its name when the id is unknown (0).
local function npcKeyOf(id, name) return id and id ~= 0 and id or name end
-- A mob entry ({id, name, count}) with kills: a count above 0. A missing count (older data) is
-- unknown, never read as 0.
local function hasKills(n) return type(n) == 'table' and (type(n.count) ~= 'number' or n.count > 0) end
-- Keys of a list of mob entries; positive: only those with kills.
local function keySet(list, positive)
    local out = {}
    for _, n in ipairs(type(list) == 'table' and list or {}) do
        if type(n) == 'table' and (not positive or hasKills(n)) then
            local key = npcKeyOf(n.id, n.name)
            if key ~= nil then out[key] = true end
        end
    end
    return out
end

-- 3.0: recording is how farms are made, always available (the Experimental switch is gone).
function R.Enabled() return type(NgcFarmDB) == 'table' end

local function nextID()
    local id = tonumber(NgcFarmDB.customNextID) or 1
    NgcFarmDB.customNextID = id + 1
    return id
end

-- Schema 2 for a farm saved by an older version: nothing is removed. Its kills stay its
-- kills (killCount = the recorded kill list); loot observations did not exist, so it gets
-- no drop statistics (unknown) until a continued session collects them.
-- Schema 3: excluded is checked (item ids and times only); farms without it have no exclusions.
-- Schema 4 (3.0): nothing removed; an imported farm keeps its numbers in farm.legacy (Migrate.lua).
-- Schema 5 (3.0.3): mobs only seen, never killed, leave the farm's active lists (R.SetAsideSighted).
-- Schema 6 (3.1): exclusions are permanent; a waiting draft loses excludeDel (items it had brought
-- back stay off the list: R.Excluded no longer reads it).
-- Schema 7 (3.2): loot by source (R.MigrateLedger): the pool, the uncertain set, no Restore data.
local function cleanExcluded(t)
    local out
    for id, v in pairs(type(t) == 'table' and t or {}) do
        id = tonumber(id)
        if id and id > 0 and id < 1e7 and id == math.floor(id) and v then
            out = out or {}
            out[id] = type(v) == 'number' and v or 0
        end
    end
    return out
end
R.CleanExcluded = cleanExcluded

function R.Upgrade(f)
    if type(f) ~= 'table' then return f end
    if f.id == nil then f.id = nextID() end
    if f.killCount == nil then f.killCount = #(type(f.kills) == 'table' and f.kills or {}) end
    f.excluded = cleanExcluded(f.excluded)
    if ns.Migrate and ns.Migrate.SetAsideImported then ns.Migrate.SetAsideImported(f) end
    if (tonumber(f.schema) or 0) < 5 then R.SetAsideSighted(f) end
    if (tonumber(f.schema) or 0) < 7 and R.MigrateLedger then R.MigrateLedger(f) end
    f.schema = R.SCHEMA
    return f
end

-- 3.0.3 (schema 5): records that exist only because a mob was seen, for a mob the farm's data show
-- with certainty was never killed in it, leave the active lists:
--   * entries of farm.seen (they are sightings by definition, never kills),
--   * entries of farm.npcs with a count of exactly 0,
--   * spawn points with kills of exactly 0,
-- of a mob that has no kill anywhere in the farm: not in npcs with a count above 0, not in the kill
-- list, no drop kills and no loot per corpse. A missing count (older data) is never read as 0: such a
-- mob counts as killed and stays. They are moved to farm.sighted (kept, not shown, not used).
-- A farm without an npcs list, an imported farm and a farm converted from the 2.x archive (their mobs
-- define them, their counts start at 0 on purpose) are left as they are. Kills, loot, coins, time,
-- the K counts and other farms do not change.
function R.SetAsideSighted(f)
    if type(f) ~= 'table' or type(f.npcs) ~= 'table' or f.imported or f.converted then return false end
    local killed = {}
    local function mark(key) if key ~= nil then killed[key] = true end end
    for _, n in ipairs(f.npcs) do
        if type(n) == 'table' and not (type(n.count) == 'number' and n.count <= 0) then mark(npcKeyOf(n.id, n.name)) end
    end
    for _, k in ipairs(type(f.kills) == 'table' and f.kills or {}) do if type(k) == 'table' then mark(npcKeyOf(k.id, k.name)) end end
    local d = type(f.drop) == 'table' and f.drop or {}
    for key, n in pairs(type(d.kills) == 'table' and d.kills or {}) do if not (type(n) == 'number' and n <= 0) then mark(key) end end
    for key in pairs(type(f.mobLoot) == 'table' and f.mobLoot or {}) do mark(key) end
    local moved = {seen = {}, npcs = {}, spawns = {}, sightings = 0}
    local function split(list, out, gone)
        if type(list) ~= 'table' then return list end
        local rest = {}
        for _, n in ipairs(list) do
            if type(n) == 'table' and not killed[npcKeyOf(n.id, n.name)] and gone(n) then out[#out + 1] = n else rest[#rest + 1] = n end
        end
        return rest
    end
    f.seen = split(f.seen, moved.seen, function() return true end)
    f.npcs = split(f.npcs, moved.npcs, function(n) return type(n.count) == 'number' and n.count <= 0 end)
    f.spawns = split(f.spawns, moved.spawns, function(p) return type(p.kills) == 'number' and p.kills <= 0 end)
    if #moved.seen + #moved.npcs + #moved.spawns == 0 then return false end
    for _, n in ipairs(moved.seen) do moved.sightings = moved.sightings + (tonumber(n.count) or 0) end
    if type(f.sightingCount) == 'number' then f.sightingCount = math.max(0, f.sightingCount - moved.sightings) end
    moved.at = call(time) or 0
    f.sighted = type(f.sighted) == 'table' and f.sighted or {}
    f.sighted[#f.sighted + 1] = moved
    return true
end

local function store()
    if type(NgcFarmDB) ~= 'table' then return nil end
    if type(NgcFarmDB.customFarms) ~= 'table' then NgcFarmDB.customFarms = {} end
    if NgcFarmDB.customSchema ~= R.SCHEMA then
        for _, f in ipairs(NgcFarmDB.customFarms) do R.Upgrade(f) end
        if type(NgcFarmDB.recordDraft) == 'table' then NgcFarmDB.recordDraft.excludeDel = nil end
        NgcFarmDB.customSchema = R.SCHEMA
    end
    return NgcFarmDB.customFarms
end
R.Store = store

local listeners = {}
function R.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do pcall(fn) end end

function R.List()
    local farms, out = store() or {}, {}
    for i = #farms, 1, -1 do if type(farms[i]) == 'table' then out[#out + 1] = farms[i] end end
    return out
end

function R.Get(id)
    for _, f in ipairs(store() or {}) do if f.id == id then return f end end
end

-- New name for a stored farm (trimmed, at most 48 characters; empty: unchanged).
function R.Rename(id, name)
    if type(name) ~= 'string' then return nil end
    name = name:gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 48)
    for _, f in ipairs(store() or {}) do
        if f.id == id then
            if name ~= '' and name ~= f.name then f.name = name; changed() end
            return f
        end
    end
end

function R.Remove(id)
    local farms = store()
    for i, f in ipairs(farms or {}) do
        if f.id == id then
            table.remove(farms, i)
            -- The active farm deleted: its session ends (nothing is merged anywhere), passive tracking goes on.
            if current and current.auto and current.continues == id then
                current = nil
                if R.events and type(R.events.UnregisterEvent) == 'function' then pcall(R.events.UnregisterEvent, R.events, 'UNIT_HEALTH') end
                local S = ns.Session
                if S and S.ActiveFarm and S.ActiveFarm() and S.Finish then S.Finish() end
            end
            changed()
            return true
        end
    end
    return false
end

-- ------------------------------------------------------------------ items removed from a farm's list
-- Excluded items of a farm: {[itemID] = time}. A stored farm (or the preview of a merge) has
-- them in excluded; a draft (no id yet) has the saved farm's set (continued farm) plus the items
-- removed in the save window (excludeAdd). 3.1: nothing is ever taken out of the set.
function R.Excluded(farm)
    if type(farm) ~= 'table' then return {} end
    if farm.id ~= nil then return type(farm.excluded) == 'table' and farm.excluded or {} end
    local out = {}
    local base = farm.continues and R.Get(farm.continues)
    for id, t in pairs(base and base.excluded or {}) do out[id] = t end
    for id, t in pairs(farm.excludeAdd or {}) do out[id] = t end
    return out
end
function R.IsExcluded(farm, itemID) return R.Excluded(farm)[itemID] ~= nil end

-- Save window: remove an item from a draft's list. Nothing stored changes until Save / Save
-- changes (Discard or Cancel leave the saved farm as it was). Returns true when the list changed.
function R.DraftExclude(draft, itemID)
    itemID = tonumber(itemID)
    if type(draft) ~= 'table' or draft.id ~= nil or not itemID or R.Excluded(draft)[itemID] ~= nil then return false end
    local add = draft.excludeAdd or {}
    add[itemID] = call(time) or 0
    draft.excludeAdd = add
    return true
end

-- Main window: remove an item from a stored farm's list permanently, saved at once. Kills, drop
-- statistics and pieces received are not touched. Returns true when it changed.
function R.SetExcluded(farmID, itemID)
    local farm = R.Get(farmID)
    itemID = tonumber(itemID)
    if not farm or not itemID or itemID <= 0 then return false end
    local ex = type(farm.excluded) == 'table' and farm.excluded or {}
    if ex[itemID] then return false end
    ex[itemID] = call(time) or 0
    farm.excluded = ex
    changed()
    if ns.UI and ns.UI.Refresh then pcall(ns.UI.Refresh, ns.UI) end
    return true
end

-- The exclusions of a saved farm after a draft's removals (Save changes).
local function applyExclusions(base, draft)
    local out = {}
    for id, t in pairs(type(base) == 'table' and base or {}) do out[id] = t end
    for id, t in pairs(type(draft) == 'table' and draft.excludeAdd or {}) do out[id] = t end
    return cleanExcluded(out)
end

local function session() return ns.Session and ns.Session.Current and ns.Session.Current() end
-- The recording in progress (independent of the session table).
local current
function R.Current() return current end
-- 2.17: the same collector also follows an active custom farm (Track: current.auto). Only a
-- real recording is "recording" (Rec / Stop, save window, no chosen farm).
function R.IsRecording() return current ~= nil and not current.auto end
-- An active custom farm is followed (farmID: that one).
function R.IsTracking(farmID)
    return current ~= nil and current.auto == true and (farmID == nil or current.continues == farmID)
end
local function running() return ns.Session and ns.Session.IsRunning and ns.Session.IsRunning() end
local function position() if ns.MapOverlay then return ns.MapOverlay.PlayerWorld() end end
local function zone()
    local fn = GetRealZoneText or GetZoneText
    local z = call(fn)
    return public(z) and type(z) == 'string' and z ~= '' and z or nil
end

function R:Begin() end   -- 2.3: recording starts with the Rec button, not with the session

local function copy(t) local out = {} for k, v in pairs(t or {}) do out[k] = v end return out end

-- Zone map of the player (stable id, not the localized zone name).
local function uiMap()
    local api = C_Map
    local id = api and call(api.GetBestMapForUnit, 'player')
    return public(id) and type(id) == 'number' and id > 0 and id or nil
end
R.PlayerMap = uiMap
function R.InGroup()
    local grouped = call(IsInGroup)
    if public(grouped) and grouped == true then return true end
    local raid = call(IsInRaid)
    return public(raid) and raid == true or false
end

-- A recording not saved or discarded yet (shown in the summary window until you choose).
function R.PendingDraft()
    return type(NgcFarmDB) == 'table' and type(NgcFarmDB.recordDraft) == 'table' and NgcFarmDB.recordDraft or nil
end

function R.NewSessionID()
    local n = (tonumber(NgcFarmDB.customNextSession) or 0) + 1
    NgcFarmDB.customNextSession = n
    return ('S%d-%d'):format(call(time) or 0, n)
end

-- A collector for the session s (recording or, auto, an active custom farm). base: the saved
-- farm it continues. The session id is the session's own (merged once by it).
local function newCollector(s, base, auto)
    local rec = {kills = {}, path = {}, seen = {}, sightings = {}, sighted = {}, zone = zone(), seconds = 0, startedAt = call(time) or 0,
        startedMark = ns.Tracker and ns.Tracker.Mark and ns.Tracker.Mark() or 0, itemsStart = copy(s.items), xpStart = s.xp or 0, copperStart = s.copper or 0, session = s,
        corpses = {}, corpseCount = 0, skins = {}, skinCount = 0, deaths = {}, seenAt = {}, prior = {},
        sessionID = s.id or R.NewSessionID(), uiMap = uiMap(), continues = base and base.id or nil, auto = auto or nil}
    if base then
        -- Corpses of the farm's last sessions (still lying around) are no new kills or observations.
        local now, keep = call(time) or 0, R.RECENT_SECONDS
        for guid, t in pairs(type(base.recentGUIDs) == 'table' and base.recentGUIDs or {}) do
            if type(t) == 'number' and now - t <= keep then rec.prior[guid] = true; rec.seen[guid] = true end
        end
        rec.zone = rec.zone or base.zone
        if base.map ~= nil then rec.map = base.map end
    end
    if auto then
        -- The farm's own mobs: NPC ids of its recorded kills (unknown mobs by name).
        rec.allow, rec.allowNames = {}, {}
        for _, n in ipairs(base and base.npcs or {}) do
            if type(n.id) == 'number' and n.id ~= 0 then rec.allow[n.id] = true
            elseif type(n.name) == 'string' then rec.allowNames[n.name] = true end
        end
        -- 3.2: a mob taken out of the farm is not blocked: killed again, it comes back (new kills only).
        for key in pairs(base and type(base.formerMobs) == 'table' and base.formerMobs or {}) do
            if type(key) == 'number' then rec.allow[key] = true elseif type(key) == 'string' then rec.allowNames[key] = true end
        end
    end
    return rec
end

-- An active custom farm takes only its own mobs (kills, corpses, loot); others are ignored.
local function qualifies(rec, id, name)
    if not rec.auto then return true end
    if type(id) == 'number' and id ~= 0 then return rec.allow[id] == true end
    return type(name) == 'string' and rec.allowNames[name] == true
end
R.Qualifies = qualifies

-- A corpse of an earlier session (killed before this collector began): never a kill or an
-- observation of it (Tracker.OldCorpse reads the kill counts per NPC).
local function oldCorpse(rec, guid)
    if rec.prior[guid] then return true end
    local T = ns.Tracker
    if type(guid) == 'string' and T and T.OldCorpse and T.OldCorpse(guid, rec.startedMark) then rec.prior[guid] = true; return true end
    return false
end

-- Rec button: always a new session (2.17): passive tracking, an active farm (its increment is
-- merged first) or a running session (archived) end, and the recording's counters start at 0.
-- farmID: continue that saved farm (a new session that is merged into it on Save changes).
-- Refused while a recording waits in the summary window (save or discard it first) - two drafts
-- never compete.
function R:Start(farmID)
    if (current and not current.auto) or not R.Enabled() or not ns.Session or R.PendingDraft() then return false end
    local base = farmID ~= nil and R.Get(farmID) or nil
    if farmID ~= nil and not base then return false end
    local S = ns.Session
    S.Start(true)
    if current then self:Stop(true) end                  -- (an active farm not ended by the session)
    local s = session()
    if not s then return false end
    current = newCollector(s, base, false)
    -- The session is now a custom farm: no chosen farm is attached to it.
    s.spot, s.mode, s.farm = nil, 'custom', nil
    -- The grade the farm has now (a continued farm: its saved kills and time): only a higher
    -- one reached while recording shows the sample notice.
    current.gradeRank = R.GradeRank((R.LiveGrade()))
    self:Sample()
    self:ScanPlates()
    if R.events then pcall(R.events.RegisterEvent, R.events, 'UNIT_HEALTH') end
    changed()
    R.RefreshViews()
    return true
end

-- Active custom farm (Session.ActivateFarm): the current session follows the saved farm farmID.
-- The same collector as a recording, but only the farm's own mobs count, no spawn points,
-- sightings or path are added (the farm's definition stays as it is), and when the session ends
-- the increment is merged into the farm at once (no save window, once per session id).
function R:Track(farmID)
    local base = farmID ~= nil and R.Get(farmID) or nil
    local s = session()
    if current or not base or not s then return false end
    current = newCollector(s, base, true)
    current.gradeRank = R.GradeRank((R.LiveGrade()))     -- only a real step up from here shows the notice
    if R.events then pcall(R.events.RegisterEvent, R.events, 'UNIT_HEALTH') end
    return true
end

-- Idle time taken off the session (Watch auto-pause) is taken off the collector's time too.
function R.TakeIdle(seconds)
    if current and type(seconds) == 'number' and seconds > 0 then current.seconds = math.max(0, current.seconds - seconds) end
end

function R.RefreshViews()
    if ns.MobMarkers then ns.MobMarkers:RefreshPlates() end
    if ns.UI and ns.UI.Refresh then ns.UI:Refresh() end   -- deselect / reselect the chosen farm
    if ns.MapOverlay then
        ns.MapOverlay:Refresh()
        if ns.MapOverlay.mini then ns.MapOverlay.mini.last = nil end
        ns.MapOverlay:UpdateMinimap(true)
    end
end

-- Stop ends the recording and the farming session as well (the recording is the farm;
-- History gets it as a custom session). keepSession: only the recording stops.
-- Stopping never stores anything by itself: the recording becomes a draft
-- (NgcFarmDB.recordDraft, kept over /reload and logout) and the summary window asks to
-- save it (a new farm, or Save changes for a continued farm) or to discard it.
-- ask: show the summary now (your own Stop; also a new session or reset while recording).
-- quiet (logout / reload): only keep the draft; the summary comes back after login.
-- Without the session window (headless use) the farm is stored as before.
-- Returns the draft (or the stored farm).
function R:Stop(keepSession, ask, quiet)
    if not current then return nil end
    if current.auto then return R.EndTracking(quiet) end
    local s = current.session
    if ns.Session and ns.Session.UpdateXP then ns.Session.UpdateXP() end
    local hud = ns.SessionHUD and ns.SessionHUD.ShowRecordSummary
    local summary = (ask or quiet or current.continues) and hud
    local farm
    if summary then farm = R.Build(current, s) else farm = self:Save(current, s) end
    local continued = current.continues
    current = nil
    if summary and farm then
        if R.events and type(R.events.UnregisterEvent) == 'function' then pcall(R.events.UnregisterEvent, R.events, 'UNIT_HEALTH') end
        if quiet then
            farm.recovered = true
            if type(NgcFarmDB) == 'table' then NgcFarmDB.recordDraft = farm end
            return farm
        end
        changed()
        R.RefreshViews()
        local S = ns.Session
        if not keepSession and S and s == S.Current() and (S.IsRunning() or S.IsPaused()) then
            if SlashCmdList and SlashCmdList.NGCFARM then SlashCmdList.NGCFARM('stop') else S.Finish() end
        end
        ns.SessionHUD:ShowRecordSummary(farm)
        return farm
    end
    if summary and DEFAULT_CHAT_FRAME and not quiet then
        DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r: ' .. R.NO_KILLS .. ' '
            .. (continued and 'The farm is unchanged.' or 'No farm saved.'))
    end
    if R.events and type(R.events.UnregisterEvent) == 'function' then pcall(R.events.UnregisterEvent, R.events, 'UNIT_HEALTH') end
    -- The saved farm becomes the chosen one (nothing saved: the previous choice returns).
    if farm and ns.UI and ns.UI.ShowRecorded then pcall(ns.UI.ShowRecorded, ns.UI, farm) end
    changed()
    R.RefreshViews()
    local S = ns.Session
    if not keepSession and S and s == S.Current() and (S.IsRunning() or S.IsPaused()) then
        if SlashCmdList and SlashCmdList.NGCFARM then SlashCmdList.NGCFARM('stop') else S.Finish() end
    end
    return farm
end

-- The active custom farm's session ends (session archived, another farm, a recording, logout):
-- its increment is merged into the farm once (R.CommitChanges, by session id). A farm deleted
-- meanwhile gets nothing (no farm is created). Returns the farm and how it was saved.
function R.EndTracking(quiet)
    local rec = current
    if not rec or not rec.auto then return nil end
    current = nil
    if R.events and type(R.events.UnregisterEvent) == 'function' then pcall(R.events.UnregisterEvent, R.events, 'UNIT_HEALTH') end
    if ns.Session and ns.Session.UpdateXP then ns.Session.UpdateXP() end
    local delta = R.BuildTracked(rec, rec.session)
    local base = rec.continues and R.Get(rec.continues)
    if not delta or not base then return nil end
    local before = base.killCount or #(base.kills or {})
    local farm, how = R.CommitChanges(delta)
    if how == 'merged' then
        changed()
        if not quiet and DEFAULT_CHAT_FRAME and (delta.killCount or 0) > 0 then
            DEFAULT_CHAT_FRAME:AddMessage(string.format('|cffd9a06bNgcFarm|r: "%s": %d + %d kills = %d (this session added to the farm).',
                farm.name, before, delta.killCount, farm.killCount or 0))
        end
    end
    return farm, how
end

-- The increment of an active custom farm (R.Track), in the form R.Merged takes: kills of its
-- own mobs (counts per NPC, no positions), loot and coins of their corpses (items received from
-- anything else are not the farm's), raw drop observations, time and XP of the session. No
-- spawn points, sightings or path: the farm's definition stays. nil: nothing to add.
function R.BuildTracked(rec, s)
    if type(rec) ~= 'table' then return nil end
    local items = {}
    for _, list in ipairs({rec.corpses or {}, rec.skins or {}}) do
        for _, c in pairs(list) do for id, n in pairs(c.items or {}) do items[id] = (items[id] or 0) + n end end
    end
    if #rec.kills == 0 then return nil end                 -- 3.0.3: no kill of the farm's mobs, nothing to add
    local npcs, npcList = {}, {}
    for _, k in ipairs(rec.kills) do
        local key = k.id ~= 0 and k.id or k.name
        local n = npcs[key] or {id = k.id, name = k.name, count = 0}
        n.count = n.count + 1
        npcs[key] = n
    end
    for _, n in pairs(npcs) do npcList[#npcList + 1] = n end
    table.sort(npcList, function(a, b) if a.count ~= b.count then return a.count > b.count end return tostring(a.name) < tostring(b.name) end)
    local mobLoot = R.MobLoot(rec)
    local coins = 0
    for _, e in pairs(mobLoot or {}) do coins = coins + (e.coins or 0) end
    local base = rec.continues and R.Get(rec.continues)
    return R.Ledger(R.KeepQualifying({killCount = #rec.kills, kills = {}, npcs = npcList, seen = {}, spawns = {}, walked = 0, sightingCount = 0,
        items = items, coins = coins, xp = math.max(0, (s and s.xp or 0) - (rec.xpStart or 0)),
        seconds = math.max(0, math.floor(rec.seconds + .5)), mobLoot = mobLoot, drop = R.DropStats(rec, items),
        sessionID = rec.sessionID, continues = rec.continues, recentGUIDs = R.RecentGUIDs(rec.seenAt),
        zone = rec.zone, uiMap = rec.uiMap, schema = R.SCHEMA, auto = true}, base and keySet(base.npcs)))
end

-- Map row of the recording in progress: rebuilt only when kills, sightings or the
-- map changed, and then at most every 2 seconds (spawn points and the map outline
-- are recomputed with it, which is costly on long recordings).
local live, liveAt
function R.LiveRow()
    if not current or current.auto then return nil end
    local now = call(GetTime) or 0
    if live and live.rec == current then
        local same = live.killCount == #current.kills and live.sightingCount == #current.sightings and live.custom.map == current.map
        if same or (liveAt and now >= liveAt and now - liveAt < 2) then return live end
    end
    local first = current.kills[1] and current.kills[1].name
    local base = current.continues and R.Get(current.continues)
    -- Sightings only of mobs with kills (in this recording or the farm it continues), like a saved farm.
    local keys = base and keySet(base.npcs) or {}
    for _, k in ipairs(current.kills) do keys[npcKeyOf(k.id, k.name)] = true end
    local sights = {}
    for _, sg in ipairs(current.sightings) do if keys[npcKeyOf(sg.id, sg.name)] then sights[#sights + 1] = sg end end
    local spawns = R.SpawnPoints(current.kills, sights)
    if base then spawns = R.MergeSpawns(base.spawns, spawns) end          -- the farm so far and what is new
    live = {rec = current, mode = 'custom', spot = {id = 'rec', name = (base and base.name) or (type(first) == 'string' and first ~= '?' and first) or 'Recording', zone = current.zone or '?'},
        custom = {map = current.map, spawns = spawns},
        killCount = #current.kills, sightingCount = #current.sightings}
    liveAt = now
    return live
end

-- Recorded time only while the session runs.
function R:Tick(dt)
    if current and running() and session() == current.session then current.seconds = current.seconds + dt end
    if current and session() ~= current.session then self:Stop(true) end
end

function R:Sample()
    local rec = current
    if not rec or rec.auto or not running() then return end
    local x, y, instance = position()
    if not x then return end
    rec.map = rec.map or instance
    if instance ~= rec.map then return end
    local last = rec.path[#rec.path]
    if (not last or (x - last[1]) ^ 2 + (y - last[2]) ^ 2 >= R.PATH_STEP ^ 2) and #rec.path < R.MAX_PATH then
        rec.path[#rec.path + 1] = {round(x), round(y)}
    end
end

-- A mob's name by NPC id when the client does not give it: a name seen this login (MobMarkers),
-- the names kept in Data/NpcNames.lua, or the name a saved farm has for it. nil when unknown.
local function npcName(id)
    if type(id) ~= 'number' then return nil end
    local M = ns.MobMarkers
    local seen = M and M.LearnedName and M:LearnedName(id)
    if seen then return seen end
    local names = ns.NpcNames
    if type(names) == 'table' and type(names[id]) == 'string' then return names[id] end
    for _, f in ipairs(type(NgcFarmDB) == 'table' and type(NgcFarmDB.customFarms) == 'table' and NgcFarmDB.customFarms or {}) do
        for _, n in ipairs(type(f) == 'table' and type(f.npcs) == 'table' and f.npcs or {}) do
            if n.id == id and type(n.name) == 'string' and n.name ~= '?' and n.name ~= '' then return n.name end
        end
    end
end
R.NPCName = npcName

-- Same corpse twice? With a readable GUID the GUID decides (each corpse once,
-- so Skinning it later is not a new kill). Without one (hidden by the client), a
-- kill of the same NPC within DUP_SECONDS and DUP_YARDS of the last one is the
-- same corpse.
function R:RecordKill(key, id, name, byGUID)
    local rec = current
    if not rec or not running() or rec.seen[key] or #rec.kills >= R.MAX_KILLS then return false end
    if byGUID and oldCorpse(rec, key) then rec.seen[key] = true; return false end
    name = name or (id and npcName(id)) or nil
    if not qualifies(rec, id, name) then rec.seen[key] = true; return false end
    local now = call(GetTime) or 0
    local x, y, instance = position()
    if x then rec.map = rec.map or instance end
    local onMap = x and instance == rec.map
    name = name or (id and npcName(id)) or '?'
    if not byGUID then
        for i = #rec.kills, math.max(1, #rec.kills - 30), -1 do
            local k = rec.kills[i]
            local same = (id and id ~= 0 and k.id == id) or k.name == name
            if same and now - (k.t or -math.huge) < R.DUP_SECONDS then
                local near = not (onMap and k.x) or (k.x - x) ^ 2 + (k.y - y) ^ 2 <= R.DUP_YARDS ^ 2
                if near then rec.seen[key] = true; return false end
            end
        end
    end
    rec.seen[key] = true
    if byGUID and rec.seenAt and type(key) == 'string' and (key:find('^Creature%-') or key:find('^Vehicle%-')) then rec.seenAt[key] = call(time) or 0 end
    rec.kills[#rec.kills + 1] = {id = id or 0, name = name, t = now,
        x = onMap and round(x) or nil, y = onMap and round(y) or nil}
    R.CheckGrade()
    return true
end

-- Loot observations (for your own drop chances). A corpse is observed once, at the first
-- loot window that lists it as a source (GetLootSourceInfo: area loot names the corpse of
-- every slot and its quantity, so nothing is guessed from the last kill). Opening it again
-- adds nothing: the first window had its whole contents. Kinds:
--   loot  - opened while not in a group: counts for the drop chances;
--   group - opened in a group (someone else may have looted part of it): items count as
--           received, the corpse does not count as an observation;
--   empty - a kill of yours (nameplate death, solo) with nothing to loot: Skinning it
--           without a corpse window before, or the client said it has no loot. It counts
--           as an observation with no items; looting it later turns it into "loot".
-- Skinning windows are kept apart (skin observations), corpses of a continued farm's last
-- sessions (prior) are ignored.
local function itemsCopy(items) local out = {} for id, n in pairs(items or {}) do out[id] = n end return out end
function R:Observe(guid, npc, items, skin, grouped)
    local rec = current
    if not rec or type(guid) ~= 'string' or not npc or oldCorpse(rec, guid) or not qualifies(rec, npc) then return false end
    if skin then
        if rec.skins[guid] or rec.skinCount >= R.MAX_KILLS then return false end
        rec.skins[guid] = {npc = npc, items = itemsCopy(items)}
        rec.skinCount = rec.skinCount + 1
        if not rec.corpses[guid] and not grouped and rec.deaths[guid] and rec.corpseCount < R.MAX_KILLS then
            rec.corpses[guid] = {npc = npc, kind = 'empty', items = {}}
            rec.corpseCount = rec.corpseCount + 1
        end
        return true
    end
    local c = rec.corpses[guid]
    if c then
        if c.kind == 'empty' then          -- it had loot after all: the first real window decides
            c.kind, c.items = grouped and 'group' or 'loot', itemsCopy(items)
            return true
        end
        return false
    end
    if rec.corpseCount >= R.MAX_KILLS then return false end
    rec.corpses[guid] = {npc = npc, kind = grouped and 'group' or 'loot', items = itemsCopy(items)}
    rec.corpseCount = rec.corpseCount + 1
    return true
end

-- A kill of yours seen dying (solo): if the client says the corpse has nothing to loot, it
-- is an observation without items (checked a moment later, when the loot flag is set).
function R:CheckEmpty(guid, npc, rec)
    rec = rec or current
    if rec ~= current or not rec or rec.corpses[guid] or rec.prior[guid] or type(CanLootUnit) ~= 'function' then return false end
    local ok, hasLoot = pcall(CanLootUnit, guid)
    if not ok or not public(hasLoot) or hasLoot ~= false then return false end
    if rec.corpseCount >= R.MAX_KILLS then return false end
    rec.corpses[guid] = {npc = npc, kind = 'empty', items = {}}
    rec.corpseCount = rec.corpseCount + 1
    return true
end

-- Loot per mob (readable GUIDs only): what each corpse offered, each item of a corpse
-- counted once (re-opening it adds nothing), so removing a mob later takes exactly its loot.
function R:LootFrom(guid, npc, itemID, quantity, isCoins)
    local rec = current
    if not rec or not npc or not (itemID or isCoins) or oldCorpse(rec, guid) or not qualifies(rec, npc) then return end
    rec.mobLoot = rec.mobLoot or {}
    rec.lootNpc = rec.lootNpc or {}
    rec.lootNpc[guid] = npc
    local key = guid .. ':' .. (isCoins and 'coins' or itemID)
    rec.mobLoot[key] = math.max(rec.mobLoot[key] or 0, quantity or 1)
end

-- {[npc] = {items = {[itemID] = n}, coins = copper}} from a recording's per-corpse loot.
function R.MobLoot(rec)
    local out = {}
    for key, n in pairs(rec.mobLoot or {}) do
        local guid, what = key:match('^(.*):([^:]+)$')
        local npc = guid and rec.lootNpc and rec.lootNpc[guid]
        if npc then
            local e = out[npc] or {items = {}, coins = 0}
            out[npc] = e
            if what == 'coins' then e.coins = e.coins + n
            else local id = tonumber(what); if id then e.items[id] = (e.items[id] or 0) + n end end
        end
    end
    return next(out) and out or nil
end

-- Corpses in the open loot window, by GUID; target as the fallback when GUIDs are hidden.
function R:OnLoot()
    if not (current and running()) then return end
    local M = ns.MobMarkers
    local T = ns.Tracker
    -- A window right after a Skinning cast is Skinning, not corpse loot: never a kill by itself
    -- (anyone may skin a looted corpse; 3.0.3: also when no nameplate death was seen).
    local skin = T and T.SkinCastRecent and T.SkinCastRecent() or false
    local grouped = R.InGroup()
    local found = false
    local corpses = {}                       -- guid -> {npc, items} of this window
    local count = call(GetNumLootItems) or 0
    for slot = 1, (public(count) and tonumber(count) or 0) do
        local sources = {call(GetLootSourceInfo, slot)}
        local link = call(GetLootSlotLink, slot)
        local itemID = public(link) and tonumber(tostring(link or ''):match('item:(%d+)')) or nil
        local coins = nil
        if not itemID and call(GetLootSlotType, slot) == 2 and ns.Tracker and ns.Tracker.ParseCoins then
            local text = select(2, call(GetLootSlotInfo, slot))
            coins = public(text) and type(text) == 'string' and ns.Tracker.ParseCoins(text) or nil
        end
        for i = 1, #sources, 2 do
            local guid = sources[i]
            if type(guid) == 'string' and public(guid) then
                found = true
                local id = M and M:NPCID(guid)
                if id then
                    local quantity = public(sources[i + 1]) and tonumber(sources[i + 1]) or 1
                    self:LootFrom(guid, id, itemID, coins or quantity, coins ~= nil)
                    local c = corpses[guid] or {npc = id, items = {}}
                    corpses[guid] = c
                    if itemID then c.items[itemID] = (c.items[itemID] or 0) + quantity end
                    local name = npcName(id)
                    if not name then
                        local targetGUID = call(UnitGUID, 'target')
                        local targetName = call(UnitName, 'target')
                        if public(targetGUID) and targetGUID == guid and public(targetName) then name = targetName end
                    end
                    if not skin then self:RecordKill(guid, id, name, true) end
                end
            end
        end
    end
    for guid, c in pairs(corpses) do self:Observe(guid, c.npc, c.items, skin, grouped) end
    if found then return end
    current.hiddenWindows = (current.hiddenWindows or 0) + 1      -- loot without a readable source
    -- An active farm never guesses a kill from the target: unverified loot stays unattributed.
    if current.deathTracking or skin or current.auto then return end
    local name = call(UnitName, 'target')
    if not (public(name) and type(name) == 'string') or call(UnitIsDead, 'target') ~= true then return end
    local guid = call(UnitGUID, 'target')
    local readable = type(guid) == 'string' and public(guid)
    local id = M and ((readable and M:NPCID(guid)) or M:IDByName(name))
    local key = readable and guid or (name .. '@' .. tostring(call(GetTime) or 0))
    self:RecordKill(key, id, name, readable)
end

-- Every hostile mob whose nameplate shows up while recording is a sighting: it
-- marks a spawn near where you stood (nameplates reach about 40 yards), even if
-- you never kill it. Each GUID once; without a GUID, the same mob within 30 yd.
R.SIGHT_YARDS = 30
function R:Sight(unit)
    local rec = current
    if not rec or rec.auto or not running() or #rec.sightings >= R.MAX_KILLS then return false end
    if call(UnitIsPlayer, unit) == true then return false end
    local attack = call(UnitCanAttack, 'player', unit)
    if public(attack) and attack == false then return false end
    local M = ns.MobMarkers
    local id = M and M.UnitNPCID and M:UnitNPCID(unit)
    local name = call(UnitName, unit)
    if not public(name) or type(name) ~= 'string' then name = id and npcName(id) end
    if not id and not name then return false end
    local guid = call(UnitGUID, unit)
    local readable = type(guid) == 'string' and public(guid)
    if readable and rec.sighted[guid] then return false end
    local x, y, instance = position()
    if not x then return false end
    rec.map = rec.map or instance
    if instance ~= rec.map then return false end
    if not readable then
        for _, s in ipairs(rec.sightings) do
            if s.name == name and (s.x - x) ^ 2 + (s.y - y) ^ 2 <= R.SIGHT_YARDS ^ 2 then return false end
        end
    else rec.sighted[guid] = true end
    rec.sightings[#rec.sightings + 1] = {id = id or 0, name = name or '?', x = round(x), y = round(y)}
    return true
end

function R:ScanPlates()
    local api = C_NamePlate
    if not current or not api or type(api.GetNamePlates) ~= 'function' then return end
    for _, base in ipairs(call(api.GetNamePlates) or {}) do
        if base.namePlateUnitToken then self:Sight(base.namePlateUnitToken) end
    end
end

-- Kills from nameplates: a mob whose nameplate turns dead while it is tagged by
-- you (not tap-denied) is a kill, even without looting. (The combat log is off
-- limits to addons on this client: registering it is blocked.) Each GUID once;
-- with hidden GUIDs each nameplate death once. When this works, the hidden-GUID
-- loot fallback (which can merge two mobs killed close together) is skipped.
local deadPlates = {}
function R:CheckDeath(unit)
    local rec = current
    if not rec or not running() or deadPlates[unit] then return false end
    local verdict = ns.Tracker and ns.Tracker.Verdict and ns.Tracker.Verdict(unit)   -- the same rule as the K counts and the sessions
    if verdict == nil then return false end
    deadPlates[unit] = true
    if verdict ~= 'yours' then return false end
    local M = ns.MobMarkers
    local id = M and M.UnitNPCID and M:UnitNPCID(unit)
    if not id then return false end
    local name = call(UnitName, unit)
    local guid = call(UnitGUID, unit)
    local readable = type(guid) == 'string' and public(guid)
    if rec.auto and (not readable or not qualifies(rec, id, public(name) and name or npcName(id))) then return false end
    rec.deathTracking = true
    if readable and not rec.prior[guid] then
        rec.deaths[guid] = true
        if not R.InGroup() and type(CanLootUnit) == 'function' and C_Timer and type(C_Timer.After) == 'function' then
            pcall(C_Timer.After, R.EMPTY_CHECK, function() R:CheckEmpty(guid, id, rec) end)
        end
    end
    return self:RecordKill(readable and guid or ('dead:' .. unit .. ':' .. tostring(call(GetTime) or 0)), id,
        public(name) and type(name) == 'string' and name or npcName(id), true)
end
function R.ResetPlate(unit) deadPlates[unit] = nil end

-- Called when the session is archived (Stop, new session, reset, logout).
function R:Finish(s)
    if current and current.session == s then return self:Stop(true) end
end

function R.PathLength(path)
    local distance = 0
    for i = 2, #(path or {}) do
        local a, b = path[i - 1], path[i]
        distance = distance + math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
    end
    return math.floor(distance + .5)
end

function R.CompactKills(kills)
    local out = {}
    for i, k in ipairs(kills or {}) do out[i] = {id = k.id, name = k.name, x = k.x, y = k.y} end
    return out
end

-- Sightings per NPC: {id, name, count}.
function R.SeenNPCs(sightings)
    local byKey, list = {}, {}
    for _, s in ipairs(sightings or {}) do
        local key = s.id ~= 0 and s.id or s.name
        local n = byKey[key]
        if not n then n = {id = s.id, name = s.name, count = 0}; byKey[key] = n; list[#list + 1] = n end
        n.count = n.count + 1
    end
    table.sort(list, function(a, b) if a.count ~= b.count then return a.count > b.count end return tostring(a.name) < tostring(b.name) end)
    return list
end

-- Kills (and sightings) of the same NPC within SPAWN_MERGE yards are one spawn point.
function R.SpawnPoints(kills, sightings)
    local points = {}
    -- Points grouped per NPC (id and name): a kill or sighting is only compared with
    -- the points of its own NPC (same result and order as comparing with all of them).
    local byNpc = {}
    local merge = R.SPAWN_MERGE ^ 2
    local function add(k, sighting)
        if not k.x then return end
        local key = tostring(k.id) .. '' .. tostring(k.name)
        local group = byNpc[key]
        if not group then group = {}; byNpc[key] = group end
        local hit
        for _, p in ipairs(group) do
            if (p.x - k.x) ^ 2 + (p.y - k.y) ^ 2 <= merge then hit = p; break end
        end
        if hit then
            if sighting then hit.seen = (hit.seen or 0) + 1 else
                hit.kills = hit.kills + 1
                hit.x, hit.y = round((hit.x * (hit.kills - 1) + k.x) / hit.kills), round((hit.y * (hit.kills - 1) + k.y) / hit.kills)
            end
        else
            local p = {id = k.id, name = k.name, x = k.x, y = k.y, kills = sighting and 0 or 1, seen = sighting and 1 or nil}
            points[#points + 1] = p
            group[#group + 1] = p
        end
    end
    for _, k in ipairs(kills or {}) do add(k, false) end
    for _, k in ipairs(sightings or {}) do add(k, true) end
    return points
end

-- A custom farm is named after the first mob killed while recording ("Scorpid Hunter",
-- then "Scorpid Hunter 2" ...); without kills: zone and start time.
function R.FarmName(rec, farms, stamp)
    local first = rec.kills[1] and rec.kills[1].name
    if type(first) ~= 'string' or first == '' or first == '?' then
        return (rec.zone or 'Farm') .. ' ' .. tostring(stamp)
    end
    local taken = {}
    for _, f in ipairs(farms or {}) do taken[f.name] = true end
    local name, n = first, 1
    while taken[name] do n = n + 1; name = first .. ' ' .. n end
    return name
end

-- The farm a recording makes (not stored yet; R.Commit stores it). nil: nothing recorded.
function R.Build(rec, s)
    local hasItems = false
    local items = {}
    for id, n in pairs(s and s.items or {}) do
        local gained = n - (rec.itemsStart[id] or 0)
        if gained > 0 then items[id] = gained; hasItems = true end
    end
    -- 3.0.3: no qualifying kill, nothing to save (sightings and items alone never make a farm).
    if #rec.kills == 0 then return nil end
    local farms = store()
    if not farms then return nil end
    local npcs = {}
    for _, k in ipairs(rec.kills) do
        local key = k.id ~= 0 and k.id or k.name
        local n = npcs[key] or {id = k.id, name = k.name, count = 0}
        n.count = n.count + 1
        npcs[key] = n
    end
    local npcList = {}
    for _, n in pairs(npcs) do npcList[#npcList + 1] = n end
    table.sort(npcList, function(a, b) if a.count ~= b.count then return a.count > b.count end return tostring(a.name) < tostring(b.name) end)
    local started = rec.startedAt or call(time) or 0
    local stamp = type(date) == 'function' and date('%d.%m %H:%M', started) or tostring(started)
    local farm = {name = R.FarmName(rec, farms, stamp), created = call(time) or 0, started = started,
        zone = rec.zone, map = rec.map, seconds = math.max(1, math.floor(rec.seconds + .5)),
        xp = math.max(0, (s and s.xp or 0) - rec.xpStart), coins = math.max(0, (s and s.copper or 0) - rec.copperStart),
        -- Kept compact for SavedVariables: kills (id, name, x, y) and spawn points; the
        -- path and the raw sightings are summarised (walked yards, sighting count).
        kills = R.CompactKills(rec.kills), walked = R.PathLength(rec.path), npcs = npcList, items = items, sightingCount = #rec.sightings,
        spawns = R.SpawnPoints(rec.kills, rec.sightings), seen = R.SeenNPCs(rec.sightings), mobLoot = R.MobLoot(rec),
        schema = R.SCHEMA, killCount = #rec.kills, sessionID = rec.sessionID, continues = rec.continues,
        uiMap = rec.uiMap, drop = rec.corpses and R.DropStats(rec, items) or nil, recentGUIDs = R.RecentGUIDs(rec.seenAt)}
    local base = rec.continues and R.Get(rec.continues)
    if base then farm.name = base.name or farm.name end
    -- Only mobs with kills in this recording (or in the farm it continues) stay. 3.2: a mob taken out
    -- of that farm earlier is not kept out: killed again here, it comes back with these kills only.
    R.KeepQualifying(farm, base and keySet(base.npcs))
    if not R.Saveable(farm) then return nil end
    return R.Ledger(farm)
end

-- Raw drop counts of one recording (see R:Observe). gained: items received while recording.
--   kills[npc]            qualifying kills (nameplate death of a mob you fought, or its corpse opened)
--   loot.obs[npc]         corpses observed (opened solo, or confirmed empty)
--   loot.empty[npc]       of those, empty ones
--   loot.hits[npc][item]  {corpses with the item, pieces}
--   skin.obs / skin.hits  the same for Skinning windows
--   loose[item]           pieces received with no observed corpse (chests, quests, group loot,
--                         hidden sources, Skinning without a readable corpse ...)
--   group                 corpses opened in a group (not observations)
function R.DropStats(rec, gained)
    local d = {v = 1, since = rec.startedAt or call(time) or 0, kills = {}, loot = {obs = {}, empty = {}, hits = {}},
        skin = {obs = {}, hits = {}}, loose = {}, group = 0, hidden = rec.hiddenWindows or 0}
    for _, k in ipairs(rec.kills or {}) do
        local key = npcKeyOf(k.id, k.name)
        d.kills[key] = (d.kills[key] or 0) + 1
    end
    local offered = {}
    local function add(section, c)
        section.obs[c.npc] = (section.obs[c.npc] or 0) + 1
        local hits = section.hits[c.npc] or {}
        section.hits[c.npc] = hits
        for id, n in pairs(c.items) do
            local h = hits[id] or {0, 0}
            h[1], h[2] = h[1] + 1, h[2] + n
            hits[id] = h
        end
        if not next(hits) then section.hits[c.npc] = nil end
    end
    for _, c in pairs(rec.corpses or {}) do
        for id, n in pairs(c.items) do offered[id] = (offered[id] or 0) + n end
        if c.kind == 'group' then d.group = d.group + 1
        else
            add(d.loot, c)
            if c.kind == 'empty' then d.loot.empty[c.npc] = (d.loot.empty[c.npc] or 0) + 1 end
        end
    end
    for _, c in pairs(rec.skins or {}) do
        for id, n in pairs(c.items) do offered[id] = (offered[id] or 0) + n end
        add(d.skin, c)
    end
    for id, n in pairs(gained or {}) do
        local extra = n - (offered[id] or 0)
        if extra > 0 then d.loose[id] = extra end
    end
    return d
end

-- GUIDs of corpses counted lately (each with the time), the newest RECENT_GUIDS.
function R.RecentGUIDs(seenAt, base)
    local list = {}
    local now = call(time) or 0
    for _, src in ipairs({base or {}, seenAt or {}}) do
        for guid, t in pairs(src) do
            if type(guid) == 'string' and type(t) == 'number' and now - t <= R.RECENT_SECONDS then list[#list + 1] = {guid, t} end
        end
    end
    table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    local out = {}
    for i = 1, math.min(#list, R.RECENT_GUIDS) do out[list[i][1]] = math.max(out[list[i][1]] or 0, list[i][2]) end
    return next(out) and out or nil
end

-- Your observed chance of an item: {rate, hits, obs, pieces} from raw counts (never above 100%).
-- npc: one NPC id; nil: the mix of every observed mob of the farm. section: 'loot' or 'skin'.
function R.DropRate(drop, itemID, npc, section)
    local s = type(drop) == 'table' and drop[section or 'loot']
    if type(s) ~= 'table' then return nil end
    local obs, hits, pieces = 0, 0, 0
    for key, n in pairs(s.obs or {}) do
        if npc == nil or key == npc then
            obs = obs + n
            local h = s.hits and s.hits[key] and s.hits[key][itemID]
            if h then hits, pieces = hits + h[1], pieces + h[2] end
        end
    end
    if obs <= 0 then return nil end
    hits = math.min(hits, obs)
    return {rate = hits / obs, hits = hits, obs = obs, pieces = pieces, small = obs < R.SMALL_SAMPLE}
end

-- NPC ids that dropped the item in your observations (most occurrences first).
function R.DropSources(drop, itemID, section)
    local s = type(drop) == 'table' and drop[section or 'loot']
    local out = {}
    for npc, items in pairs(type(s) == 'table' and s.hits or {}) do
        if items[itemID] then out[#out + 1] = npc end
    end
    table.sort(out, function(a, b)
        local ha, hb = s.hits[a][itemID][1], s.hits[b][itemID][1]
        if ha ~= hb then return ha > hb end
        return tostring(a) < tostring(b)
    end)
    return out
end

function R.DropTotals(drop)
    local t = {obs = 0, empty = 0, skin = 0, group = 0, hidden = 0, kills = 0}
    if type(drop) ~= 'table' then return t end
    for _, n in pairs(drop.loot and drop.loot.obs or {}) do t.obs = t.obs + n end
    for _, n in pairs(drop.loot and drop.loot.empty or {}) do t.empty = t.empty + n end
    for _, n in pairs(drop.skin and drop.skin.obs or {}) do t.skin = t.skin + n end
    for _, n in pairs(drop.kills or {}) do t.kills = t.kills + n end
    t.group, t.hidden = drop.group or 0, drop.hidden or 0
    return t
end

-- 3.1: "My drop" of one item on a farm's list, from your own raw observations only:
--   sources with at least one piece of the item / observed sources (x 100%).
-- A source is a corpse whose loot window you opened alone (area loot names the corpse of each
-- slot, so nothing is given to the last kill), or a kill of yours confirmed empty. Re-opening a
-- corpse adds nothing; several pieces from one corpse are one source. Kills you did not loot,
-- corpses opened in a group, chests and quest rewards are not sources (their pieces are only
-- received). Skinning windows are a population of their own ('skin'), never mixed with corpse loot.
-- The population is every observed source of the farm's mobs (its mob list), not only the mobs
-- that dropped the item. Raw counts are added first (sessions, mobs), the percentage last.
-- Returns {section, label, hits, obs, rate, text, short, reason, small, perNpc}:
--   text  "12.5% (5/40)", "0.0% (0/40)" (sources observed, the item never in them) or "—"
--         (no reliable denominator or no source data for the item).
R.TINY_RATE = .0005
function R.DropPercent(rate)
    rate = math.max(0, math.min(1, tonumber(rate) or 0))
    if rate == 0 then return '0.0%' end
    if rate < R.TINY_RATE then return '<0.1%' end
    return string.format('%.1f%%', rate * 100)
end
local function npcNameOf(farm, key)
    for _, list in ipairs({farm and farm.npcs or {}, farm and farm.seen or {}}) do
        for _, n in ipairs(list) do if (n.id ~= 0 and n.id or n.name) == key then return n.name end end
    end
    return type(key) == 'number' and npcName(key) or tostring(key)
end
R.NPCNameOf = npcNameOf
function R.MyDrop(farm, itemID, drop)
    farm = type(farm) == 'table' and farm or {}
    if drop == nil then drop = farm.drop end
    local out = {section = 'loot', label = 'My drop', text = '—'}
    if type(drop) ~= 'table' then
        out.reason = 'This farm has no loot observations yet.'
        out.short = out.label .. ': ' .. out.text
        return out
    end
    -- The farm's mobs (a farm without a mob list: every observed mob).
    local keys
    if type(farm.npcs) == 'table' and #farm.npcs > 0 then keys = keySet(farm.npcs) end
    local function sum(name)
        local s = type(drop[name]) == 'table' and drop[name] or {}
        local obs, hits, per = 0, 0, {}
        for key, n in pairs(type(s.obs) == 'table' and s.obs or {}) do
            n = tonumber(n) or 0
            if n > 0 and (keys == nil or keys[key]) then
                local h = type(s.hits) == 'table' and type(s.hits[key]) == 'table' and s.hits[key][itemID]
                local k = math.min(math.max(0, tonumber(h and h[1]) or 0), n)
                obs, hits = obs + n, hits + k
                per[#per + 1] = {key = key, obs = n, hits = k}
            end
        end
        return obs, hits, per
    end
    local lootObs, lootHits, lootPer = sum('loot')
    local skinObs, skinHits, skinPer = sum('skin')
    local obs, hits, per = lootObs, lootHits, lootPer
    if skinHits > 0 and lootHits == 0 then
        out.section, out.label, obs, hits, per = 'skin', 'Skinning', skinObs, skinHits, skinPer
    end
    local loose = tonumber(type(drop.loose) == 'table' and drop.loose[itemID]) or 0
    -- Pieces of this item from corpses of the farm's mobs that were not sources (looted in a
    -- group): the item is corpse loot, so the observed sources without it count as "not in it".
    local known = hits > 0
    for key, e in pairs(type(farm.mobLoot) == 'table' and farm.mobLoot or {}) do
        if (keys == nil or keys[key]) and type(e) == 'table' and type(e.items) == 'table' and (tonumber(e.items[itemID]) or 0) > 0 then known = true end
    end
    if obs <= 0 then
        out.reason = (drop.group or 0) > 0 and 'Corpses looted in a group are not counted.' or nil
    elseif not known then
        out.reason = loose > 0 and 'Some loot could not be linked to a source.' or nil
    else
        hits = math.min(hits, obs)
        out.hits, out.obs, out.rate = hits, obs, hits / obs
        out.small = obs < R.SMALL_SAMPLE
        out.text = string.format('%s (%d/%d)', R.DropPercent(out.rate), hits, obs)
        if #per > 1 then
            table.sort(per, function(a, b)
                if a.obs ~= b.obs then return a.obs > b.obs end
                if a.hits ~= b.hits then return a.hits > b.hits end
                return tostring(a.key) < tostring(b.key)
            end)
            for _, p in ipairs(per) do p.name = npcNameOf(farm, p.key) end
            out.perNpc = per
        end
    end
    out.short = out.label .. ': ' .. out.text
    return out
end

-- The short tooltip of a "My drop" value: {title, lines} (lines as UI.Tooltip takes them).
R.MAX_TIP_NPCS = 4
function R.MyDropTip(info)
    info = info or {}
    local lines = {}
    if info.obs then
        lines[1] = string.format('%d of %d %s.', info.hits, info.obs, info.section == 'skin' and 'skinned corpses' or 'observed sources')
        for i, p in ipairs(info.perNpc or {}) do
            if i > R.MAX_TIP_NPCS then lines[#lines + 1] = string.format('+%d more mobs', #info.perNpc - R.MAX_TIP_NPCS); break end
            lines[#lines + 1] = string.format('%s: %d/%d', tostring(p.name or p.key), p.hits, p.obs)
        end
        lines[#lines + 1] = 'Your sample, not the official drop rate.'
        if info.small then lines[#lines + 1] = {'Small sample.', warn = true} end
    else
        lines[1] = 'Not enough source data.'
        if info.reason then lines[2] = info.reason end
    end
    return info.label or 'My drop', lines
end

-- ------------------------------------------------------------------ merging a continued session
local function addCounts(a, b)
    local out = {}
    for k, v in pairs(a or {}) do out[k] = v end
    for k, v in pairs(b or {}) do out[k] = (out[k] or 0) + v end
    return out
end
local function mergeHits(a, b)
    local out = {}
    for _, src in ipairs({a or {}, b or {}}) do
        for npc, items in pairs(src) do
            local dst = out[npc] or {}
            out[npc] = dst
            for id, h in pairs(items) do
                local x = dst[id] or {0, 0}
                dst[id] = {x[1] + (h[1] or 0), x[2] + (h[2] or 0)}
            end
        end
    end
    return out
end
-- Raw counts are added; percentages are always computed again from the sums.
function R.MergeDrop(a, b)
    if type(a) ~= 'table' then
        if type(b) ~= 'table' then return nil end
        a = {v = 1, since = b.since, kills = {}, loot = {obs = {}, empty = {}, hits = {}}, skin = {obs = {}, hits = {}}, loose = {}, group = 0, hidden = 0}
    end
    if type(b) ~= 'table' then return a end
    return {v = 1, since = math.min(a.since or b.since or 0, b.since or a.since or 0),
        kills = addCounts(a.kills, b.kills),
        loot = {obs = addCounts(a.loot and a.loot.obs, b.loot and b.loot.obs), empty = addCounts(a.loot and a.loot.empty, b.loot and b.loot.empty),
            hits = mergeHits(a.loot and a.loot.hits, b.loot and b.loot.hits)},
        skin = {obs = addCounts(a.skin and a.skin.obs, b.skin and b.skin.obs), hits = mergeHits(a.skin and a.skin.hits, b.skin and b.skin.hits)},
        loose = addCounts(a.loose, b.loose), group = (a.group or 0) + (b.group or 0), hidden = (a.hidden or 0) + (b.hidden or 0)}
end

-- Spawn points of two lists: points of one NPC within SPAWN_MERGE yards are one point
-- (position weighted by kills).
function R.MergeSpawns(a, b)
    local out, byNpc, merge = {}, {}, R.SPAWN_MERGE ^ 2
    local function add(p)
        if type(p) ~= 'table' or not p.x then return end
        local key = tostring(p.id) .. '' .. tostring(p.name)
        local group = byNpc[key]
        if not group then group = {}; byNpc[key] = group end
        for _, q in ipairs(group) do
            if (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 <= merge then
                local k1, k2 = q.kills or 0, p.kills or 0
                if k1 + k2 > 0 then q.x, q.y = round((q.x * k1 + p.x * k2) / (k1 + k2)), round((q.y * k1 + p.y * k2) / (k1 + k2)) end
                q.kills = k1 + k2
                local seen = (q.seen or 0) + (p.seen or 0)
                q.seen = seen > 0 and seen or nil
                return
            end
        end
        local q = {id = p.id, name = p.name, x = p.x, y = p.y, kills = p.kills or 0, seen = p.seen}
        out[#out + 1] = q
        group[#group + 1] = q
    end
    for _, p in ipairs(a or {}) do add(p) end
    for _, p in ipairs(b or {}) do add(p) end
    return out
end

local function mergeNpcList(a, b)
    local byKey, list = {}, {}
    for _, src in ipairs({a or {}, b or {}}) do
        for _, n in ipairs(src) do
            local key = npcKeyOf(n.id, n.name)
            local e = byKey[key]
            if not e then e = {id = n.id, name = n.name, count = 0}; byKey[key] = e; list[#list + 1] = e end
            if (e.name == nil or e.name == '?') and n.name then e.name = n.name end
            e.count = e.count + (n.count or 0)
        end
    end
    table.sort(list, function(x, y) if x.count ~= y.count then return x.count > y.count end return tostring(x.name) < tostring(y.name) end)
    return list
end

local function mergeMobLoot(a, b)
    if type(a) ~= 'table' and type(b) ~= 'table' then return nil end
    local out = {}
    for _, src in ipairs({a or {}, b or {}}) do
        for npc, e in pairs(src) do
            local dst = out[npc] or {items = {}, coins = 0}
            out[npc] = dst
            for id, n in pairs(e.items or {}) do dst.items[id] = (dst.items[id] or 0) + n end
            dst.coins = dst.coins + (e.coins or 0)
        end
    end
    return out
end

-- ------------------------------------------------------------------ which mobs a farm keeps (3.0.3)
-- A mob belongs to a farm only with at least one qualifying kill of yours in the farm's own sample:
-- this recording, this location of the passive session, this active-farm session, or (continuing)
-- the saved farm itself. Seeing a nameplate, targeting a mob, walking past it or its position never
-- add a mob: its sightings stay only for mobs that qualify (extra spawn points of a mob you farm)
-- and are never kills or the sample. The K counts per NPC (Kills.lua) are never read here: a kill
-- of the same NPC somewhere else does not qualify it.
-- Kills of a farm or draft that can be saved: killCount and the per-mob counts both above 0.
-- A draft from before killCount existed is counted by its kill list (a missing field is not 0).
function R.Saveable(farm)
    if type(farm) ~= 'table' then return false end
    local kills = tonumber(farm.killCount) or #(type(farm.kills) == 'table' and farm.kills or {})
    if kills <= 0 then return false end
    for _, n in ipairs(type(farm.npcs) == 'table' and farm.npcs or {}) do
        if hasKills(n) then return true end
    end
    return false
end
R.NO_KILLS = 'No recorded kills to save.'
R.NpcKeys = keySet

-- Only qualifying mobs stay in a built farm or a session's increment: npcs with kills; sightings
-- (seen) and spawn points of mobs with no kill go (spawn points with kills of their own always
-- stay); loot observations of a mob with no kill (Skinning someone else's corpse) are not that mob's:
-- their pieces stay received, listed as with no verified corpse (drop.loose). extra: keys that
-- qualify as well (the mobs of the saved farm a session continues). Changed fields get new tables,
-- so a draft passed in by reference is never changed underneath (R.Merged previews with it).
function R.KeepQualifying(farm, extra)
    if type(farm) ~= 'table' then return farm end
    local keep = keySet(farm.npcs, true)
    for key in pairs(extra or {}) do keep[key] = true end
    local npcs = {}
    for _, n in ipairs(type(farm.npcs) == 'table' and farm.npcs or {}) do
        if hasKills(n) then npcs[#npcs + 1] = n end
    end
    farm.npcs = npcs
    local seen, dropped = {}, 0
    for _, n in ipairs(type(farm.seen) == 'table' and farm.seen or {}) do
        if type(n) == 'table' and keep[npcKeyOf(n.id, n.name)] then seen[#seen + 1] = n
        elseif type(n) == 'table' then dropped = dropped + (tonumber(n.count) or 0) end
    end
    farm.seen = seen
    if dropped > 0 then farm.sightingCount = math.max(0, (tonumber(farm.sightingCount) or 0) - dropped) end
    local spawns = {}
    for _, p in ipairs(type(farm.spawns) == 'table' and farm.spawns or {}) do
        if type(p) == 'table' and (keep[npcKeyOf(p.id, p.name)] or (tonumber(p.kills) or 0) > 0) then spawns[#spawns + 1] = p end
    end
    farm.spawns = spawns
    if type(farm.mobLoot) == 'table' then
        local loot, other
        for npc, e in pairs(farm.mobLoot) do
            if keep[npc] then loot = loot or {}; loot[npc] = e
            elseif type(e) == 'table' and type(farm.pool) == 'table' then
                -- (3.2, a farm already by source) received from a corpse that is not the farm's mob:
                -- still received, without a mob of the farm.
                other = other or {npcs = {}, items = {}, coins = 0, xp = 0}
                for id, n in pairs(type(e.items) == 'table' and e.items or {}) do other.items[id] = (other.items[id] or 0) + n end
                other.coins = other.coins + (tonumber(e.coins) or 0)
            end
        end
        farm.mobLoot = loot
        if other then
            local pool = {}
            for _, b in ipairs(farm.pool) do pool[#pool + 1] = b end
            pool[#pool + 1] = other
            farm.pool = R.CompactPool(pool)
        end
    end
    local d = farm.drop
    if type(d) == 'table' then
        local out = {}
        for k, v in pairs(d) do out[k] = v end
        local loose = {}
        for id, n in pairs(type(d.loose) == 'table' and d.loose or {}) do loose[id] = n end
        local function section(sec)
            if type(sec) ~= 'table' then return sec end
            local s2 = {}
            for field, t in pairs(sec) do
                if type(t) == 'table' then
                    local f = {}
                    for npc, v in pairs(t) do
                        if keep[npc] then f[npc] = v
                        elseif field == 'hits' and type(v) == 'table' then
                            for id, h in pairs(v) do
                                local n = type(h) == 'table' and tonumber(h[2]) or 0
                                if n > 0 then loose[id] = (loose[id] or 0) + n end
                            end
                        end
                    end
                    s2[field] = f
                else s2[field] = t end
            end
            return s2
        end
        out.loot, out.skin = section(d.loot), section(d.skin)
        if type(d.kills) == 'table' then
            local kills = {}
            for key, n in pairs(d.kills) do if keep[key] then kills[key] = n end end
            out.kills = kills
        end
        out.loose = loose
        farm.drop = out
    end
    return farm
end

-- The farm after merging a continued session (delta, from R.Build) into it: a new table,
-- the stored farm is not touched (the save window previews it; Save copies it over).
function R.Merged(base, delta)
    local d = {}
    for k, v in pairs(delta) do d[k] = v end
    delta = R.KeepQualifying(d, keySet(base.npcs))          -- (new tables: the draft itself is not changed)
    local out = {}
    for k, v in pairs(base) do out[k] = v end
    local baseKills = base.killCount or #(base.kills or {})
    out.killCount = baseKills + (delta.killCount or #(delta.kills or {}))
    out.seconds = (base.seconds or 0) + (delta.seconds or 0)
    out.walked = (base.walked or 0) + (delta.walked or 0)
    out.sightingCount = (base.sightingCount or 0) + (delta.sightingCount or 0)
    local kills = {}
    for _, k in ipairs(base.kills or {}) do kills[#kills + 1] = k end
    for _, k in ipairs(delta.kills or {}) do kills[#kills + 1] = k end
    while #kills > R.MAX_STORED_KILLS do table.remove(kills, 1) end      -- positions only; the counts stay
    out.kills = kills
    out.npcs = mergeNpcList(base.npcs, delta.npcs)
    out.seen = mergeNpcList(base.seen, delta.seen)
    out.spawns = R.MergeSpawns(base.spawns, delta.spawns)
    -- 3.2: loot by source - the loot per mob and the pools added (items, coins, XP recomputed below).
    out.mobLoot = mergeMobLoot(base.mobLoot, delta.mobLoot)
    out.pool = R.CompactPool(R.PoolOf(base), R.PoolOf(delta))
    local uncertain = R.AddUncertain(R.AddUncertain(nil, base.uncertain), delta.uncertain)
    out.uncertain = R.UncertainOf({uncertain = uncertain}) and uncertain or nil
    if base.formerMobs or delta.formerMobs then
        local former = {}
        for _, src in ipairs({base.formerMobs or {}, delta.formerMobs or {}}) do for k, v in pairs(src) do former[k] = v end end
        out.formerMobs = former
    end
    out.drop = R.MergeDrop(base.drop, delta.drop)
    out.zone = base.zone or delta.zone
    if out.map == nil then out.map = delta.map end
    out.uiMap = base.uiMap or delta.uiMap
    out.sessions = (base.sessions or 1) + 1
    out.updated = call(time) or 0
    local merged = {}
    for _, id in ipairs(base.mergedSessions or {}) do merged[#merged + 1] = id end
    if delta.sessionID then merged[#merged + 1] = delta.sessionID end
    while #merged > R.MERGED_SESSIONS do table.remove(merged, 1) end
    out.mergedSessions = merged
    out.recentGUIDs = R.RecentGUIDs(delta.recentGUIDs, base.recentGUIDs)
    out.excluded = applyExclusions(base.excluded, delta)          -- the save window's changes to the list
    out.removedMobs, out.removedNPCs = nil, nil
    out.excludeAdd, out.excludeDel = nil, nil
    out.schema = R.SCHEMA
    return R.Ledger(out)
end

function R.WasMerged(farm, sessionID)
    if type(farm) ~= 'table' or sessionID == nil then return false end
    for _, id in ipairs(farm.mergedSessions or {}) do if id == sessionID then return true end end
    return false
end

-- Save changes: merge a continued session into its farm once. Returns the farm and
-- 'merged', 'already' (this session was merged before: nothing added twice) or 'new'
-- (the farm was deleted meanwhile: the session is stored as a farm of its own).
function R.CommitChanges(delta, name)
    if type(delta) ~= 'table' or not delta.continues then return nil end
    local base = R.Get(delta.continues)
    if not base then
        local farm = {}
        for k, v in pairs(delta) do farm[k] = v end
        farm.continues, farm.excludeDel = nil, nil              -- no saved list any more
        local saved, why = R.Commit(farm, name)
        return saved, saved and 'new' or why
    end
    if R.WasMerged(base, delta.sessionID) then return base, 'already' end
    if not R.Saveable(delta) then return nil, 'nokills' end   -- 3.0.3: a session with no qualifying kill adds nothing
    local merged = R.Merged(base, delta)
    if type(name) == 'string' then
        name = name:gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 48)
        if name ~= '' then merged.name = name end
    end
    for k in pairs(base) do if merged[k] == nil then base[k] = nil end end
    for k, v in pairs(merged) do base[k] = v end
    return base, 'merged'
end

-- Store a built farm under a new id (name: trimmed, at most 48 characters, never empty).
function R.Commit(farm, name)
    local farms = store()
    if type(farm) ~= 'table' or not farms then return nil end
    -- The same recording is never stored twice (a second click, the window opened again).
    if farm.sessionID then
        for _, f in ipairs(farms) do if R.WasMerged(f, farm.sessionID) then return f end end
        -- 3.0.3: a recording, a location or a session is stored only with qualifying kills, and only
        -- its mobs with kills (checked here as well as in the summary). Imports and converted farms
        -- (no session) keep the mobs that define them.
        R.KeepQualifying(farm)
        if not R.Saveable(farm) then return nil, 'nokills' end
    end
    if type(name) == 'string' then
        name = name:gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 48)
        if name ~= '' then farm.name = name end
    end
    -- A draft's own list changes become the farm's exclusions (an import brings its own, checked).
    local excluded = farm.id == nil and farm.excludeAdd and R.Excluded(farm) or farm.excluded
    farm.excluded, farm.excludeAdd, farm.excludeDel = cleanExcluded(excluded), nil, nil
    farm.id = nextID()
    farm.continues, farm.recovered, farm.fromPassive = nil, nil, nil
    if farm.sessionID then farm.mergedSessions = {farm.sessionID} end
    if farm.killCount == nil then farm.killCount = #(farm.kills or {}) end
    R.Ledger(farm)
    farm.removedMobs = nil
    farm.schema = R.SCHEMA
    farms[#farms + 1] = farm
    -- No limit and nothing deleted automatically: past WARN_FARMS only a reminder that every farm
    -- is loaded at login and /reload (delete the ones you do not need on the Farms page).
    if #farms > R.WARN_FARMS and DEFAULT_CHAT_FRAME then
        local _, bytes = R.StoreStats()
        DEFAULT_CHAT_FRAME:AddMessage(('|cffd9a06bNgcFarm|r: %d farms saved (about %s). Many farms make login and /reload slower; delete the ones you do not need on the Farms page.')
            :format(#farms, R.SizeText(bytes)))
    end
    return farm
end

-- Rough size of a value as SavedVariables writes it (keys, values, punctuation): an estimate for
-- the Options page, not an exact file size.
local function approxSize(v, depth)
    local t = type(v)
    if t == 'string' then return #v + 4 end
    if t ~= 'table' then return 8 end
    if depth > 10 then return 0 end
    local n = 4
    for k, x in pairs(v) do n = n + approxSize(k, depth + 1) + approxSize(x, depth + 1) + 6 end
    return n
end
function R.StoreStats()
    local farms = store() or {}
    local bytes = 0
    for _, farm in ipairs(farms) do bytes = bytes + approxSize(farm, 0) end
    return #farms, bytes
end
function R.SizeText(bytes)
    if bytes >= 1024 * 1024 then return ('%.1f MB'):format(bytes / (1024 * 1024)) end
    return ('%d KB'):format(math.max(1, math.floor(bytes / 1024 + .5)))
end

function R:Save(rec, s)
    local farm = R.Build(rec, s)
    if farm and farm.continues then return (R.CommitChanges(farm)) end
    return R.Commit(farm)
end

-- Saving a recording from the summary window: store it (a new farm, or the changes merged
-- into the continued farm), select it, redraw. Returns the farm and how it was saved.
function R.SaveDraft(farm, name)
    local saved, how
    local passive = type(farm) == 'table' and farm.fromPassive or nil
    if type(farm) == 'table' and farm.continues then saved, how = R.CommitChanges(farm, name)
    else
        local why
        saved, why = R.Commit(farm, name)
        how = saved and 'new' or why
    end
    if not saved then return nil, how end                      -- nothing stored (no qualifying kills)
    -- A recent location (2.19): its segment is marked with the farm, never offered or saved again.
    if passive and saved and ns.Session and ns.Session.ReleaseSnapshot then ns.Session.ReleaseSnapshot(passive, saved.id) end
    -- The recorded session is already in the history: give it the farm's name.
    local last = saved and ns.History and ns.History.List()[1]
    if last and not passive and last.mode == 'custom' and not last.spot then last.spot = saved.name end
    if saved and ns.UI and ns.UI.ShowRecorded then pcall(ns.UI.ShowRecorded, ns.UI, saved) end
    changed()
    R.RefreshViews()
    return saved, how
end

-- ------------------------------------------------------------------ loot by source (3.2, schema 7)
-- Every number of a farm's loot belongs to a source, so taking a mob out subtracts exactly what it
-- brought in and nothing of the others:
--   mobLoot[npc] = {items, coins}  loot of that NPC's corpses (each corpse once, Skinning included):
--                                   attributed, exact.
--   pool = {{npcs = {[npc] = true}, items, coins, xp}, ...}
--                                   what was received while those NPCs were killed but could not be
--                                   linked to one corpse (hidden loot sources, chests, quest items,
--                                   loot windows that were gone before they could be read), and the
--                                   XP (never known per mob). One bucket per set of mobs killed in a
--                                   session (buckets of the same set are added together).
--   uncertain = {items, coins, xp}  buckets that lost a mob of their set: part of them may have been
--                                   that mob's loot, so they are not counted for anyone any more
--                                   (kept apart, shown as a note, never in Coins / Loot / Total).
-- farm.items, farm.coins and farm.xp are always recomputed from these (R.Recompute), so every view
-- (cards, Collected, the loot list, the Farms list, the map) reads the same sums. Drop chances read
-- the raw counts per NPC (drop.loot / drop.skin), time (seconds) is never taken off.
local function npcKey(n) return n.id and n.id ~= 0 and n.id or n.name end
local function positive(v) v = tonumber(v); return v and v == v and v > 0 and v < math.huge and v or nil end
local function addInto(dst, src)
    for id, n in pairs(type(src) == 'table' and src or {}) do
        n = positive(n)
        if n then dst[id] = (dst[id] or 0) + n end
    end
    return dst
end
local function keyList(set)
    local list = {}
    for key in pairs(type(set) == 'table' and set or {}) do list[#list + 1] = key end
    table.sort(list, function(a, b)
        if type(a) ~= type(b) then return type(a) == 'number' end
        return a < b
    end)
    return list
end
local function signature(set)
    local parts = {}
    for _, key in ipairs(keyList(set)) do parts[#parts + 1] = type(key) .. ':' .. tostring(key) end
    return table.concat(parts, '|')
end
local function emptyBucket(b)
    return next(b.items) == nil and (b.coins or 0) <= 0 and (b.xp or 0) <= 0
end
-- Buckets of the same set of mobs added together (new tables; empty ones dropped).
function R.CompactPool(...)
    local out, bySig = {}, {}
    for i = 1, select('#', ...) do
        local list = select(i, ...)
        for _, b in ipairs(type(list) == 'table' and list or {}) do
            if type(b) == 'table' then
                local sig = signature(b.npcs)
                local dst = bySig[sig]
                if not dst then
                    local set = {}
                    for key in pairs(type(b.npcs) == 'table' and b.npcs or {}) do set[key] = true end
                    dst = {npcs = set, items = {}, coins = 0, xp = 0}
                    bySig[sig] = dst
                    out[#out + 1] = dst
                end
                addInto(dst.items, b.items)
                dst.coins = dst.coins + (positive(b.coins) or 0)
                dst.xp = dst.xp + (positive(b.xp) or 0)
            end
        end
    end
    local kept = {}
    for _, b in ipairs(out) do if not emptyBucket(b) then kept[#kept + 1] = b end end
    return kept
end
local function attributed(farm)
    local items, coins = {}, 0
    for _, e in pairs(type(farm.mobLoot) == 'table' and farm.mobLoot or {}) do
        if type(e) == 'table' then
            addInto(items, e.items)
            coins = coins + (positive(e.coins) or 0)
        end
    end
    return items, coins
end
-- The mobs a pool bucket made from a farm's totals belongs to: its mob list and kill positions, and
-- (data of 3.1 and older) the mobs taken out with Restore - their loot may be in those totals.
local function allKeys(farm)
    local set = {}
    for _, list in ipairs({farm.npcs, farm.kills}) do
        for _, n in ipairs(type(list) == 'table' and list or {}) do
            if type(n) == 'table' and npcKey(n) ~= nil then set[npcKey(n)] = true end
        end
    end
    for _, t in ipairs(type(farm.removedMobs) == 'table' and farm.removedMobs or {}) do
        if type(t) == 'table' and t.key ~= nil then set[t.key] = true end
    end
    return set
end
-- The pool of a farm or draft: its own, or (data without one: a farm saved before 3.2, a draft or a
-- session's increment) one bucket made of what its totals have beyond the loot per mob.
-- Does not change the farm.
function R.PoolOf(farm)
    if type(farm) ~= 'table' then return {} end
    if type(farm.pool) == 'table' then return farm.pool end
    local items, coins = attributed(farm)
    local b = {npcs = allKeys(farm), items = {}, coins = 0, xp = positive(farm.xp) or 0}
    for id, n in pairs(type(farm.items) == 'table' and farm.items or {}) do
        local rest = (positive(n) or 0) - (items[id] or 0)
        if rest > 0.005 then b.items[id] = rest end
    end
    b.coins = math.max(0, (positive(farm.coins) or 0) - coins)
    return emptyBucket(b) and {} or {b}
end
-- Set aside buckets: {items, coins, xp} added together.
local function addUncertain(dst, b)
    if type(b) ~= 'table' then return dst end
    dst = type(dst) == 'table' and dst or {items = {}, coins = 0, xp = 0}
    dst.items = addInto(type(dst.items) == 'table' and dst.items or {}, b.items)
    dst.coins = (positive(dst.coins) or 0) + (positive(b.coins) or 0)
    dst.xp = (positive(dst.xp) or 0) + (positive(b.xp) or 0)
    return dst
end
R.AddUncertain = addUncertain
-- A bucket set aside: out of the pool's sums, its items no longer listed as received without a source.
local function setAside(farm, b)
    farm.uncertain = addUncertain(farm.uncertain, b)
    local loose = type(farm.drop) == 'table' and type(farm.drop.loose) == 'table' and farm.drop.loose
    if loose then
        local out = {}
        for id, n in pairs(loose) do out[id] = n end
        for id, n in pairs(type(b.items) == 'table' and b.items or {}) do
            if out[id] then
                local left = (tonumber(out[id]) or 0) - (positive(n) or 0)
                out[id] = left > 0.005 and left or nil
            end
        end
        farm.drop.loose = out
    end
end
-- The shared sums: items, coins and XP from the loot per mob and the pool; drop.loose (items with
-- no verified source) from the pool. Kills (killCount, npcs) and time are kept by their own rules.
function R.Recompute(farm)
    if type(farm) ~= 'table' then return farm end
    local items, coins = attributed(farm)
    local xp = 0
    for _, b in ipairs(type(farm.pool) == 'table' and farm.pool or {}) do
        addInto(items, b.items)
        coins = coins + (positive(b.coins) or 0)
        xp = xp + (positive(b.xp) or 0)
    end
    farm.items, farm.coins, farm.xp = items, coins, xp
    -- Mobs that were on the farm and are not now (taken out): an active farm still follows them,
    -- so a new kill can bring one back. Never used to keep a mob out.
    if type(farm.formerMobs) == 'table' then
        for _, n in ipairs(type(farm.npcs) == 'table' and farm.npcs or {}) do
            if type(n) == 'table' and npcKey(n) ~= nil then farm.formerMobs[npcKey(n)] = nil end
        end
        if next(farm.formerMobs) == nil then farm.formerMobs = nil end
    end
    return farm
end
-- A farm or draft in the ledger form (pool built once from its totals, then the sums recomputed).
-- Buckets with a mob that is no longer on the farm are set aside (uncertain). Returns the farm.
function R.Ledger(farm)
    if type(farm) ~= 'table' then return farm end
    if type(farm.pool) ~= 'table' then
        -- Data from before the loot per corpse was kept: the pieces its observed corpses had are
        -- that mob's (raw drop counts), the rest goes to the pool.
        local d = type(farm.drop) == 'table' and farm.drop or {}
        for _, section in ipairs({'loot', 'skin'}) do
            local s = type(d[section]) == 'table' and d[section] or {}
            for npc, its in pairs(type(s.hits) == 'table' and s.hits or {}) do
                if type(its) == 'table' and not (type(farm.mobLoot) == 'table' and farm.mobLoot[npc]) then
                    local e = {items = {}, coins = 0}
                    for id, h in pairs(its) do
                        local n = type(h) == 'table' and positive(h[2])
                        if n then e.items[id] = n end
                    end
                    if next(e.items) then
                        farm.lootFromHits = farm.lootFromHits or {}
                        farm.lootFromHits[npc] = e
                    end
                end
            end
        end
        if farm.lootFromHits then
            farm.mobLoot = type(farm.mobLoot) == 'table' and farm.mobLoot or {}
            for npc, e in pairs(farm.lootFromHits) do
                local dst = farm.mobLoot[npc] or {items = {}, coins = 0}
                addInto(dst.items, e.items)
                farm.mobLoot[npc] = dst
            end
            farm.lootFromHits = nil
        end
        farm.pool = R.PoolOf(farm)
    end
    local present = keySet(farm.npcs)
    local keep = {}
    for _, b in ipairs(farm.pool) do
        local whole = true
        for key in pairs(type(b.npcs) == 'table' and b.npcs or {}) do if not present[key] then whole = false end end
        if whole then keep[#keep + 1] = b else setAside(farm, b) end
    end
    farm.pool = R.CompactPool(keep)
    return R.Recompute(farm)
end

-- A recording or an active farm of this farm is running, or its unsaved session waits in the save
-- window: a mob is not taken out now (the session would bring back what it collected before the
-- removal when it is saved). Returns false and the reason, or true.
R.REMOVE_BUSY = 'This farm is being recorded. Stop its session (or save the waiting one) first.'
function R.CanRemove(farmID)
    if farmID == nil then return true end
    if current and current.continues == farmID then return false, R.REMOVE_BUSY end
    local draft = R.PendingDraft()
    if draft and draft.continues == farmID then return false, R.REMOVE_BUSY end
    return true
end

-- Take one mob out of a farm (Farms page) or out of an unsaved session (its save window): its
-- contribution is deleted, not hidden, and nothing to bring it back is kept:
--   its kills (count and positions), its spawn points and sightings, its loot observations
--   (corpses, empty corpses, Skinning windows, item occurrences), its loot per corpse (items and
--   coins), and every pool bucket whose set of mobs includes it (that loot or XP may have been its
--   own: it is set aside as uncertain, never given to the others).
-- Items received from other mobs, their observations, the time recorded, the item exclusions, the
-- K counts per NPC (Kills.lua), other farms and the history do not change. The mob is not blocked:
-- a new qualifying kill in a later session adds it again with only the new numbers.
-- key: NPC id, or the name of an unknown mob. Returns true when something was removed.
function R.RemoveNPC(farm, key, quiet)
    if type(farm) ~= 'table' or key == nil then return false end
    if farm.id ~= nil and not R.CanRemove(farm.id) then return false end
    local listed, name, count = false, nil, nil
    for _, list in ipairs({farm.npcs or {}, farm.kills or {}, farm.seen or {}}) do
        for _, n in ipairs(list) do
            if type(n) == 'table' and npcKey(n) == key then
                listed = true
                if not name and type(n.name) == 'string' then name = n.name end
            end
        end
    end
    for _, n in ipairs(farm.npcs or {}) do
        if type(n) == 'table' and npcKey(n) == key and type(n.count) == 'number' then count = (count or 0) + n.count end
    end
    local d = type(farm.drop) == 'table' and farm.drop or nil
    local inDrop = d and type(d.kills) == 'table' and d.kills[key] ~= nil
    local inLoot = type(farm.mobLoot) == 'table' and farm.mobLoot[key] ~= nil
    if not (listed or inDrop or inLoot) then return false end
    R.Ledger(farm)                                         -- (a draft from before 3.2: its pool first)
    -- Kills: the count of its mob entry (the position list is capped, the counts are not).
    local positions = 0
    for _, k in ipairs(farm.kills or {}) do if type(k) == 'table' and npcKey(k) == key then positions = positions + 1 end end
    local removed = count or positions
    if d and type(d.kills) == 'table' and count == nil and type(d.kills[key]) == 'number' then removed = math.max(removed, d.kills[key]) end
    local total = tonumber(farm.killCount)
    if total then farm.killCount = math.max(0, total - removed) end
    local function without(list)
        local rest = {}
        for _, n in ipairs(type(list) == 'table' and list or {}) do
            if not (type(n) == 'table' and npcKey(n) == key) then rest[#rest + 1] = n end
        end
        return rest
    end
    local sightings = 0
    for _, n in ipairs(farm.seen or {}) do if type(n) == 'table' and npcKey(n) == key then sightings = sightings + (tonumber(n.count) or 0) end end
    if sightings > 0 then farm.sightingCount = math.max(0, (tonumber(farm.sightingCount) or 0) - sightings) end
    farm.kills, farm.npcs, farm.seen, farm.spawns = without(farm.kills), without(farm.npcs), without(farm.seen), without(farm.spawns)
    if d then
        if type(d.kills) == 'table' then d.kills[key] = nil end
        for _, section in ipairs({'loot', 'skin'}) do
            local s = d[section]
            if type(s) == 'table' then
                for _, field in ipairs({'obs', 'empty', 'hits'}) do
                    if type(s[field]) == 'table' then s[field][key] = nil end
                end
            end
        end
    end
    if type(farm.mobLoot) == 'table' then
        farm.mobLoot[key] = nil
        if next(farm.mobLoot) == nil then farm.mobLoot = nil end
    end
    -- Loot that cannot be told apart from its own: every bucket its kills were part of.
    local keep = {}
    for _, b in ipairs(farm.pool or {}) do
        if type(b.npcs) == 'table' and b.npcs[key] then setAside(farm, b)
        else keep[#keep + 1] = b end
    end
    farm.pool = keep
    farm.formerMobs = type(farm.formerMobs) == 'table' and farm.formerMobs or {}
    farm.formerMobs[key] = name or tostring(key)
    farm.removedMobs = nil                                 -- (3.1 Restore data: never kept)
    R.Recompute(farm)
    if farm.id then farm.updated = call(time) or 0 end
    if farm.id and not quiet then changed() end           -- a stored farm: lists and map redraw
    return true
end

-- Farms page: X on a mob (after the confirmation). Returns true, or false and why not.
function R.RemoveMob(farmID, key)
    local farm = R.Get(farmID)
    if not farm or key == nil then return false end
    local ok, why = R.CanRemove(farmID)
    if not ok then return false, why end
    local done = R.RemoveNPC(farm, key)
    if done then R.RefreshViews() end
    return done
end

-- Loot of unknown source set aside on a farm: {pieces, coins, xp, kinds} (nil when nothing).
function R.UncertainOf(farm)
    local u = type(farm) == 'table' and farm.uncertain
    if type(u) ~= 'table' then return nil end
    local pieces, kinds = 0, 0
    for _, n in pairs(type(u.items) == 'table' and u.items or {}) do
        n = positive(n)
        if n then pieces, kinds = pieces + n, kinds + 1 end
    end
    local coins, xp = positive(u.coins) or 0, positive(u.xp) or 0
    if pieces <= 0 and coins <= 0 and xp <= 0 then return nil end
    return {pieces = pieces, coins = coins, xp = xp, kinds = kinds}
end

-- Schema 7 (3.2): a saved farm moves to loot by source. Its pool is built once from what its
-- totals have beyond the loot per mob. If the farm ever had a mob taken out (3.1 Restore list, or
-- names taken out by an older version), that pool may hold the removed mobs' loot: it is set aside
-- as uncertain (never subtracted by a share of kills, never given to the mobs left). Pieces an
-- older version took out by a share of kills come back only where they were recorded per corpse
-- for a mob that is still on the farm. The Restore data are deleted; the mobs taken out are not
-- blocked (they come back with new kills only). Idempotent: a farm with a pool is never changed
-- again. Returns a report {pieces, coins, xp set aside} or nil when nothing was done.
function R.MigrateLedger(f)
    if type(f) ~= 'table' or type(f.pool) == 'table' then return nil end
    local before = {items = {}, coins = positive(f.coins) or 0, xp = positive(f.xp) or 0}
    addInto(before.items, f.items)
    local removedKeys = {}
    for _, t in ipairs(type(f.removedMobs) == 'table' and f.removedMobs or {}) do
        if type(t) == 'table' and t.key ~= nil then removedKeys[t.key] = t.name or tostring(t.key) end
    end
    local names = type(f.removedNPCs) == 'table' and #f.removedNPCs > 0
    local pool = R.PoolOf(f)
    if names then
        -- Names taken out by 2.x (no id kept): the pool may hold their loot.
        for _, b in ipairs(pool) do b.npcs['#removed'] = true end
    end
    f.pool = pool
    if next(removedKeys) then
        f.formerMobs = type(f.formerMobs) == 'table' and f.formerMobs or {}
        for key, name in pairs(removedKeys) do f.formerMobs[key] = name end
    end
    f.removedMobs, f.removedNPCs = nil, nil
    R.Ledger(f)
    -- Received without a verified source and still counted: exactly the pool (older counts of
    -- loose pieces were not kept in step with removals).
    if type(f.drop) == 'table' then
        local loose = {}
        for _, b in ipairs(f.pool) do addInto(loose, b.items) end
        f.drop.loose = loose
    end
    local report = {set = R.UncertainOf(f), before = before}
    if report.set then f.uncertain.at, f.uncertain.reason = call(time) or 0, 'migration' end
    return report
end

-- Export / import of custom farms as a text code to paste (guild, friends).
-- Format: "NGCF1:" + base64 of a small typed serialization; import rebuilds a clean
-- farm from known fields only (no code is ever run).
local B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local function b64encode(data)
    local out = {}
    for i = 1, #data, 3 do
        local a, b, c = data:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        local c1, c2, c3, c4 = math.floor(n / 262144) % 64, math.floor(n / 4096) % 64, math.floor(n / 64) % 64, n % 64
        out[#out + 1] = B64:sub(c1 + 1, c1 + 1) .. B64:sub(c2 + 1, c2 + 1) .. (b and B64:sub(c3 + 1, c3 + 1) or '=') .. (c and B64:sub(c4 + 1, c4 + 1) or '=')
    end
    return table.concat(out)
end
local function b64decode(text)
    text = text:gsub('[^%w%+/=]', '')
    local out = {}
    for i = 1, #text - 3, 4 do
        local n, pad = 0, 0
        for j = 0, 3 do
            local ch = text:sub(i + j, i + j)
            local v = ch == '=' and 0 or B64:find(ch, 1, true)
            if not v then return nil end
            if ch == '=' then pad = pad + 1 else v = v - 1 end
            n = n * 64 + v
        end
        local a, b, c = math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256
        out[#out + 1] = string.char(a) .. (pad < 2 and string.char(b) or '') .. (pad < 1 and string.char(c) or '')
    end
    return table.concat(out)
end
local function serialize(v, out)
    local t = type(v)
    if t == 'number' then out[#out + 1] = 'n' .. (v == math.floor(v) and string.format('%d', v) or string.format('%.6g', v)) .. ';'
    elseif t == 'string' then out[#out + 1] = 's' .. #v .. ':' .. v
    elseif t == 'boolean' then out[#out + 1] = v and 'T' or 'F'
    elseif t == 'table' then
        out[#out + 1] = '{'
        for k, x in pairs(v) do
            if (type(k) == 'number' or type(k) == 'string') and type(x) ~= 'function' then serialize(k, out); serialize(x, out) end
        end
        out[#out + 1] = '}'
    end
end
local function parse(text, pos, depth)
    if depth > 12 then return nil end
    local tag = text:sub(pos, pos)
    if tag == 'n' then
        local num, nextPos = text:match('^n([%-%d%.eE%+]+);()', pos)
        return tonumber(num), nextPos
    elseif tag == 's' then
        local len, start = text:match('^s(%d+):()', pos)
        len = tonumber(len)
        if not len or len > 200 then return nil end
        return text:sub(start, start + len - 1), start + len
    elseif tag == 'T' then return true, pos + 1
    elseif tag == 'F' then return false, pos + 1
    elseif tag == '{' then
        local tbl, count = {}, 0
        pos = pos + 1
        while text:sub(pos, pos) ~= '}' do
            if pos > #text then return nil end
            local k, v
            k, pos = parse(text, pos, depth + 1); if k == nil or not pos then return nil end
            v, pos = parse(text, pos, depth + 1); if v == nil or not pos then return nil end
            count = count + 1
            if count > 5000 then return nil end
            tbl[k] = v
        end
        return tbl, pos + 1
    end
    return nil
end

local EXPORT_FIELDS = {'name', 'zone', 'map', 'seconds', 'xp', 'coins', 'started', 'walked', 'sightingCount',
    'kills', 'npcs', 'items', 'spawns', 'seen', 'mobLoot', 'removedNPCs', 'killCount', 'uiMap', 'drop', 'sessions', 'excluded'}
function R.Export(farm)
    if type(farm) ~= 'table' then return nil end
    local copy = {}
    for _, k in ipairs(EXPORT_FIELDS) do copy[k] = farm[k] end
    local out = {}
    serialize(copy, out)
    return 'NGCF1:' .. b64encode(table.concat(out))
end

-- A clean farm from an imported table: only known fields with the right types.
local function num(v, lo, hi) return type(v) == 'number' and v == v and v >= lo and v <= hi and v or nil end
local function str(v) return type(v) == 'string' and v:sub(1, 48) or nil end
local function list(v, max, fn)
    local out = {}
    for i = 1, math.min(type(v) == 'table' and #v or 0, max) do
        local x = fn(v[i]); if x then out[#out + 1] = x end
    end
    return out
end
local function npcEntry(n)
    if type(n) ~= 'table' then return nil end
    return {id = num(n.id, 0, 1e7) or 0, name = str(n.name) or '?', count = num(n.count, 0, 1e5), x = num(n.x, -1e6, 1e6), y = num(n.y, -1e6, 1e6),
        kills = num(n.kills, 0, 1e5), seen = num(n.seen, 0, 1e5), sighting = n.sighting == true or nil}
end
function R.Import(text)
    if type(text) ~= 'string' then return nil, 'Paste a farm code.' end
    local body = text:match('NGCF1:([%w%+/=%s]+)')
    if not body then return nil, 'Not an NgcFarm farm code (it starts with NGCF1:).' end
    local raw = b64decode(body)
    local data = raw and parse(raw, 1, 0)
    if type(data) ~= 'table' or type(data.kills) ~= 'table' then return nil, 'The code is damaged or incomplete.' end
    local items = {}
    for id, n in pairs(type(data.items) == 'table' and data.items or {}) do
        if num(id, 1, 1e7) and num(n, 0, 1e6) then items[id] = n end
    end
    local mobLoot
    for key, e in pairs(type(data.mobLoot) == 'table' and data.mobLoot or {}) do
        if (num(key, 1, 1e7) or str(key)) and type(e) == 'table' then
            local its = {}
            for id, n in pairs(type(e.items) == 'table' and e.items or {}) do if num(id, 1, 1e7) and num(n, 0, 1e6) then its[id] = n end end
            mobLoot = mobLoot or {}
            mobLoot[key] = {items = its, coins = num(e.coins, 0, 1e9) or 0}
        end
    end
    -- Drop statistics: raw counts only, every number checked (a hit never above its corpses).
    local drop
    if type(data.drop) == 'table' then
        local function counts(t)
            local out = {}
            for k, n in pairs(type(t) == 'table' and t or {}) do
                if (num(k, 1, 1e7) or str(k)) and num(n, 0, 1e6) then out[k] = n end
            end
            return out
        end
        local function hits(t, obs)
            local out = {}
            for npc, items in pairs(type(t) == 'table' and t or {}) do
                if obs[npc] and type(items) == 'table' then
                    local its = {}
                    for id, h in pairs(items) do
                        if num(id, 1, 1e7) and type(h) == 'table' and num(h[1], 0, 1e6) and num(h[2], 0, 1e7) then
                            its[id] = {math.min(h[1], obs[npc]), h[2]}
                        end
                    end
                    if next(its) then out[npc] = its end
                end
            end
            return out
        end
        local d, loot, skin = data.drop, type(data.drop.loot) == 'table' and data.drop.loot or {}, type(data.drop.skin) == 'table' and data.drop.skin or {}
        local lootObs, skinObs = counts(loot.obs), counts(skin.obs)
        drop = {v = 1, since = num(d.since, 0, 4e9) or 0, kills = counts(d.kills),
            loot = {obs = lootObs, empty = counts(loot.empty), hits = hits(loot.hits, lootObs)},
            skin = {obs = skinObs, hits = hits(skin.hits, skinObs)}, loose = counts(d.loose),
            group = num(d.group, 0, 1e6) or 0, hidden = num(d.hidden, 0, 1e6) or 0}
    end
    local farm = {name = str(data.name) or 'Imported farm', zone = str(data.zone), map = num(data.map, 0, 1e5),
        uiMap = num(data.uiMap, 1, 1e6), drop = drop, sessions = num(data.sessions, 1, 1e5),
        seconds = num(data.seconds, 1, 1e7) or 60, xp = num(data.xp, 0, 1e9) or 0, coins = num(data.coins, 0, 1e10) or 0,
        started = num(data.started, 0, 4e9) or 0, created = call(time) or 0, walked = num(data.walked, 0, 1e8) or 0,
        sightingCount = num(data.sightingCount, 0, 1e6) or 0, imported = true,
        kills = list(data.kills, R.MAX_KILLS, npcEntry), npcs = list(data.npcs, 200, npcEntry), spawns = list(data.spawns, R.MAX_KILLS, npcEntry),
        seen = list(data.seen, 200, npcEntry), items = items, mobLoot = mobLoot,
        removedNPCs = list(data.removedNPCs, 50, str), excluded = cleanExcluded(data.excluded)}
    if #farm.kills == 0 and #farm.spawns == 0 then return nil, 'The code has no kills or spawn points.' end
    farm.killCount = math.max(#farm.kills, num(data.killCount, 0, 1e7) or 0)
    -- 3.0: the numbers came with someone else's code: kept in farm.legacy (shown, never a sample or
    -- a drop chance). The farm's own sample starts at zero; its mobs and map points define it.
    if ns.Migrate and ns.Migrate.SetAsideImported then ns.Migrate.SetAsideImported(farm, call(time)) end
    local taken = {}
    for _, f in ipairs(store() or {}) do taken[f.name] = true end
    local base, n = farm.name, 1
    while taken[farm.name] do n = n + 1; farm.name = base .. ' ' .. n end
    local saved = R.Commit(farm)
    if saved then changed() end
    return saved
end

-- Grade of a recording from its kills and recorded seconds: the best grade whose kills and
-- minutes are both reached (equal counts).
function R.Grade(kills, seconds)
    kills, seconds = tonumber(kills) or 0, tonumber(seconds) or 0
    for _, g in ipairs(R.GRADES) do
        if kills >= g.kills and seconds >= g.minutes * 60 then return g end
    end
    return R.GRADES[#R.GRADES]
end
-- The thresholds as one short line, lowest grade first, for tooltips:
-- "Bronze 20+ kills & 5+ min, Silver 75 & 15, Gold 200 & 30".
function R.GradeThresholds()
    local parts = {}
    for i = #R.GRADES, 1, -1 do
        local g = R.GRADES[i]
        if g.kills > 0 or g.minutes > 0 then
            parts[#parts + 1] = #parts == 0 and string.format('%s %d+ kills & %d+ min', g.name, g.kills, g.minutes)
                or string.format('%s %d & %d', g.name, g.kills, g.minutes)
        end
    end
    return table.concat(parts, ', ')
end
function R.GradeIcon(grade, size)
    return '|TInterface\\AddOns\\NgcFarm\\Media\\grade_' .. grade.key .. '.tga:' .. (size or 14) .. ':' .. (size or 14) .. '|t'
end
-- Higher is better: poor 1 ... gold 4 (0: not a grade).
function R.GradeRank(grade)
    for i, g in ipairs(R.GRADES) do if g == grade then return #R.GRADES - i + 1 end end
    return 0
end
-- The next grade above this one (nil for the best).
function R.NextGrade(grade)
    for i, g in ipairs(R.GRADES) do if g == grade and i > 1 then return R.GRADES[i - 1] end end
end

-- Grade of the recording in progress as the farm will have it after saving: a continued farm
-- counts its saved kills and time plus this session (the same sums Save changes stores).
-- Returns grade, kills, seconds (nil while not recording).
function R.LiveGrade()
    if not current then return nil end
    local base = current.continues and R.Get(current.continues)
    local kills = (base and (base.killCount or #(base.kills or {})) or 0) + #current.kills
    local seconds = (base and base.seconds or 0) + (current.seconds or 0)
    return R.Grade(kills, seconds), kills, seconds
end

-- Sample notice: called after each new kill and with the 2 s sample of the recording timer
-- (no timer of its own). Only a grade higher than the best one of this recording shows it
-- (several grades at once: the highest); opening windows, saving, a /reload, removing mobs
-- or items never do. The notice option only hides it: the grade is followed either way, so
-- turning it back on replays nothing.
function R.CheckGrade()
    if not current then return nil end
    local grade, kills, seconds = R.LiveGrade()
    local rank = R.GradeRank(grade)
    if current.gradeRank == nil then current.gradeRank = rank; return nil end
    if rank <= current.gradeRank then return nil end
    current.gradeRank = rank
    if ns.SampleToast then pcall(ns.SampleToast.Show, ns.SampleToast, grade, kills, seconds) end
    return grade
end

-- A list/detail row for the UI: what the farm really brought in, valued with current prices.
-- 3.0: no model and no estimate from drop tables - only the recorded items, coins, kills and time.
--   lootValue    every item received (the items list, whether listed or not) at current prices
--   listedValue  the items still on the farm's list (an item taken off the list is only hidden:
--                lootValue, the pieces and the drop statistics keep it)
--   total        coins + lootValue;  perHour = total / recorded hours
--   missing      items without a price (never valued as 0: the totals are marked incomplete)
function R.Evaluate(farm, options)
    options = options or {}
    local seconds = farm.seconds or 0
    local hours = math.max(seconds, 60) / 3600
    local row = {custom = farm, eligible = true, members = {}, details = {}, hidden = {},
        spot = {id = 'c' .. tostring(farm.id), name = farm.name, zone = farm.zone or '?', x = 0, y = 0},
        hours = hours, lootValue = 0, listedValue = 0, hiddenValue = 0, vendor = 0, auction = 0,
        missing = 0, listedMissing = 0, stale = 0, itemCount = 0}
    local excluded = R.Excluded(farm)
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    for itemID, count in pairs(farm.items or {}) do
        local q = ns.Prices.Quote(itemID, 1, nil, options.fee or .05)
        local price = q and q.total
        if options.vendorOnly then price = q and q.vendorUnit end
        local route = options.vendorOnly and 'vendor' or q and q.route
        local name, _, quality = call(info, itemID)
        local value = price and price * count or nil
        local d = {item = {id = itemID, name = public(name) and name or ('Item ' .. itemID), quality = public(quality) and quality or nil},
            section = 'loot', price = price, route = route, quote = q, count = count, value = value,
            perHour = value and value / hours or nil,
            stale = q and route == 'auction' and type(q.marketMeta) == 'table' and q.marketMeta.stale or false}
        row.itemCount = row.itemCount + count
        if value then row.lootValue = row.lootValue + value else row.missing = row.missing + 1 end
        if d.stale then row.stale = row.stale + 1 end
        if excluded[itemID] then
            d.excluded = true
            row.hidden[#row.hidden + 1] = d
            if value then row.hiddenValue = row.hiddenValue + value end
        else
            if value then
                row.listedValue = row.listedValue + value
                row[route] = (row[route] or 0) + value
            else row.listedMissing = row.listedMissing + 1 end
            row.details[#row.details + 1] = d
        end
    end
    local function byValue(a, b)
        local ea, eb = a.value or -1, b.value or -1
        if ea ~= eb then return ea > eb end
        return a.item.id < b.item.id
    end
    table.sort(row.details, byValue)
    table.sort(row.hidden, byValue)
    row.listedCount, row.excludedCount = #row.details, #row.hidden
    local seenBy = {}
    for _, n in ipairs(farm.seen or {}) do seenBy[n.id ~= 0 and n.id or n.name] = n.count end
    for _, n in ipairs(farm.npcs or {}) do
        local key = n.id ~= 0 and n.id or n.name
        row.members[#row.members + 1] = {id = n.id, name = n.name, kills = n.count or 0, seen = seenBy[key], spot = {id = n.id, name = n.name}}
    end
    -- 3.0.3: mobs only seen (never killed) are not the farm's: no row for them (their sightings,
    -- if any are left, only count in the "mobs seen" total).
    row.seenCount = farm.sightingCount or #(farm.sightings or {})
    row.coins = farm.coins or 0
    row.total = row.coins + row.lootValue
    row.perHour = row.total / hours
    -- 3.1: the gold/h the farm list shows and sorts by; nil when it cannot be computed (no recorded
    -- time, or nothing valued at all while items have no price): never read as a sure 0.
    row.goldPerHour = (seconds > 0 and not (row.total <= 0 and row.missing > 0)) and row.perHour or nil
    row.lootPerHour, row.listedPerHour, row.coinsPerHour = row.lootValue / hours, row.listedValue / hours, row.coins / hours
    row.routeKills = farm.killCount or #(farm.kills or {})
    row.killsPerHour = row.routeKills / hours
    row.xpPerHour = (farm.xp or 0) / hours
    row.distanceYards = farm.walked or R.PathLength(farm.path)
    row.cycleSeconds = seconds
    row.grade = R.Grade(row.routeKills, seconds)
    row.score = row.perHour
    row.spawnCount = #(farm.spawns or R.SpawnPoints(farm.kills))
    return row
end

-- ------------------------------------------------------------------ archived farms (3.0)
-- Farms of the removed generator that were chosen or active in 2.x (Migrate.lua). Kept apart from
-- your farms: a preview of their mobs and zone, Convert to farm, or Delete. Nothing is forecast.
local function archive()
    if type(NgcFarmDB) ~= 'table' then return {} end
    if type(NgcFarmDB.archivedFarms) ~= 'table' then NgcFarmDB.archivedFarms = {} end
    return NgcFarmDB.archivedFarms
end
function R.Archived()
    local out = {}
    for _, e in ipairs(archive()) do if type(e) == 'table' and e.id ~= nil then out[#out + 1] = e end end
    return out
end
function R.GetArchived(id)
    for _, e in ipairs(archive()) do if type(e) == 'table' and e.id == id then return e end end
end
function R.RemoveArchived(id)
    local list = archive()
    for i, e in ipairs(list) do
        if type(e) == 'table' and e.id == id then table.remove(list, i); changed(); return true end
    end
    return false
end
-- Legacy drop observations of these mobs (NgcFarmDB.observed, 2.x): shown, never used. Which farm
-- they came from is not known, so they are no sample and no drop chance of the converted farm.
function R.LegacyObserved(npcs)
    local store = type(NgcFarmDB) == 'table' and type(NgcFarmDB.observed) == 'table' and NgcFarmDB.observed or {}
    local out, kills = {}, 0
    for _, n in ipairs(npcs or {}) do
        local o = type(n) == 'table' and store[n.id]
        if type(o) == 'table' then
            local copy = {}
            for k, v in pairs(o) do copy[k] = v end
            out[n.id] = copy
            kills = kills + (tonumber(o.kills) or 0)
        end
    end
    return next(out) and out or nil, kills
end
-- Convert to farm: a farm of yours with the archived mobs and zone; its sample starts at zero
-- (nothing modelled becomes yours). The archive entry goes. Returns the new farm.
function R.ConvertArchived(id)
    local e = R.GetArchived(id)
    if not e or not store() then return nil end
    local now = call(time) or 0
    local npcs = {}
    for _, n in ipairs(e.npcs or {}) do
        if type(n) == 'table' and type(n.id) == 'number' then npcs[#npcs + 1] = {id = n.id, name = npcName(n.id) or n.name or ('NPC ' .. n.id), count = 0} end
    end
    local taken = {}
    for _, f in ipairs(store()) do taken[f.name] = true end
    local name, k = e.name or 'Farm', 1
    while taken[name] do k = k + 1; name = (e.name or 'Farm') .. ' ' .. k end
    local observed = R.LegacyObserved(npcs)
    local uiMap = e.zone and ns.MapOverlay and ns.MapOverlay.ZoneMapID and ns.MapOverlay.ZoneMapID(e.zone) or nil
    local farm = {name = name, created = now, started = now, zone = e.zone, uiMap = uiMap, seconds = 0, xp = 0, coins = 0,
        kills = {}, killCount = 0, npcs = npcs, items = {}, spawns = {}, seen = {}, walked = 0, sightingCount = 0,
        converted = {source = e.source or 'generator', key = e.key, kind = e.kind, archivedAt = e.archivedAt, at = now},
        legacy = observed and {source = 'observed', at = now, observed = observed} or nil}
    local saved = R.Commit(farm)
    if saved then
        local list = archive()
        for i, x in ipairs(list) do if x == e then table.remove(list, i); break end end
        changed()
    end
    return saved
end

-- ------------------------------------------------------------------ saved farms around you
-- Where a farm is: its spawn points in world yards with the instance id (UnitPosition), and
-- (since 2.12) the zone map id (C_Map.GetBestMapForUnit). Recognition:
--   area - you are on the farm's instance within NEAR_YARDS of one of its spawn points;
--   zone - only when the farm has no positions (or yours cannot be read): the same zone map
--          id, or for an old farm without a map id the same zone name. Shown as "in this zone",
--          never as "you are at it"; a farm with positions is offered only in its area.
-- Entering a farm never starts anything; Rec in the session window offers to continue it.
local boundsCache = setmetatable({}, {__mode = 'k'})
local function bounds(farm)
    local spawns = type(farm.spawns) == 'table' and farm.spawns or {}
    local b = boundsCache[farm]
    if b and b.n == #spawns and b.list == spawns then return b end
    b = {n = #spawns, list = spawns}
    for _, p in ipairs(spawns) do
        if type(p.x) == 'number' and type(p.y) == 'number' then
            b.minX, b.maxX = math.min(b.minX or p.x, p.x), math.max(b.maxX or p.x, p.x)
            b.minY, b.maxY = math.min(b.minY or p.y, p.y), math.max(b.maxY or p.y, p.y)
        end
    end
    boundsCache[farm] = b
    return b
end

-- Distance (yards) from a world position to the farm's nearest spawn point, or nil.
function R.Distance(farm, x, y, instance)
    if type(farm) ~= 'table' or not x or farm.map == nil or farm.map ~= instance then return nil end
    local b = bounds(farm)
    if not b.minX then return nil end
    local far = R.NEAR_YARDS * 4
    if x < b.minX - far or x > b.maxX + far or y < b.minY - far or y > b.maxY + far then return math.huge end
    local best
    for _, p in ipairs(b.list) do
        if type(p.x) == 'number' and type(p.y) == 'number' then
            local d = (p.x - x) ^ 2 + (p.y - y) ^ 2
            if not best or d < best then best = d end
        end
    end
    return best and math.sqrt(best) or nil
end

-- Saved farms here: {{farm, kind = 'area'|'zone', distance}, ...}, area matches first
-- (nearest first), then zone matches by name. Cached for 2 s.
local nearbyAt, nearbyList
function R.Nearby(force)
    local now = call(GetTime) or 0
    if not force and nearbyList and nearbyAt and now >= nearbyAt and now - nearbyAt < 2 then return nearbyList end
    local out = {}
    local x, y, instance = position()
    local map, zoneName = uiMap(), zone()
    for _, farm in ipairs(store() or {}) do
        if type(farm) == 'table' and farm.id then
            local precise = bounds(farm).minX ~= nil and farm.map ~= nil
            local d = x and precise and R.Distance(farm, x, y, instance)
            if d and d <= R.NEAR_YARDS then
                out[#out + 1] = {farm = farm, kind = 'area', distance = d}
            elseif not (x and precise) and ((map and farm.uiMap and farm.uiMap == map and (farm.map == nil or instance == nil or farm.map == instance))
                or (not farm.uiMap and zoneName and farm.zone == zoneName)) then
                out[#out + 1] = {farm = farm, kind = 'zone'}
            end
        end
    end
    table.sort(out, function(a, b)
        if a.kind ~= b.kind then return a.kind == 'area' end
        if a.kind == 'area' and a.distance ~= b.distance then return a.distance < b.distance end
        if a.farm.name ~= b.farm.name then return tostring(a.farm.name) < tostring(b.farm.name) end
        return a.farm.id < b.farm.id
    end)
    nearbyAt, nearbyList = now, out
    return out
end
function R.ClearNearby() nearbyAt, nearbyList = nil, nil end
R.OnChange(R.ClearNearby)

-- Kills of the recording in progress: {session = n, saved = n (continued farm), farm = farm}.
function R.KillStatus()
    if not current then return nil end
    local base = current.continues and R.Get(current.continues)
    return {session = #current.kills, saved = base and (base.killCount or #(base.kills or {})) or 0, farm = base,
        continues = current.continues ~= nil, auto = current.auto == true, seconds = current.seconds,
        savedSeconds = base and base.seconds or 0}
end
-- Kills of one NPC (key: NPC id, or the name of an unknown mob) in the recording in progress
-- when it continues farmID; 0 otherwise.
function R.SessionKillsOf(farmID, key)
    if not current or current.continues == nil or current.continues ~= farmID then return 0 end
    local n = 0
    for _, k in ipairs(current.kills) do if npcKeyOf(k.id, k.name) == key then n = n + 1 end end
    return n
end

local events = CreateFrame('Frame')
events:RegisterEvent('LOOT_OPENED')
-- 3.2: the loot window is read at LOOT_READY as well: with auto loot (and quick-loot addons) its
-- slots can be gone by LOOT_OPENED, and that loot was then received without a source. Each window
-- is read once: LOOT_OPENED right after a LOOT_READY that was read adds nothing.
pcall(events.RegisterEvent, events, 'LOOT_READY')
pcall(events.RegisterEvent, events, 'LOOT_CLOSED')
local lootReadAt
R.LOOT_READ_SECONDS = 2
function R.LootEvent(event)
    local now = call(GetTime) or 0
    if event == 'LOOT_CLOSED' then lootReadAt = nil; return false end
    if lootReadAt and now - lootReadAt < R.LOOT_READ_SECONDS then
        if event == 'LOOT_OPENED' then lootReadAt = nil end
        return false
    end
    if event == 'LOOT_READY' then
        local n = call(GetNumLootItems)
        if not (public(n) and (tonumber(n) or 0) > 0) then return false end
        lootReadAt = now
    else lootReadAt = nil end
    R:OnLoot()
    return true
end
-- /reload and logout: a recording in progress becomes a draft (NgcFarmDB.recordDraft is written
-- with the other saved variables); the save window comes back after login. This frame is
-- created before the session's (Core.lua), so it runs first.
events:RegisterEvent('PLAYER_LOGOUT')
events:RegisterEvent('NAME_PLATE_UNIT_ADDED')
events:RegisterEvent('NAME_PLATE_UNIT_REMOVED')
-- UNIT_HEALTH fires constantly: listened to only while recording (Start/Stop).
R.events = events
events:SetScript('OnEvent', function(_, event, unit)
    if event == 'LOOT_OPENED' or event == 'LOOT_READY' or event == 'LOOT_CLOSED' then R.LootEvent(event)
    elseif event == 'PLAYER_LOGOUT' then if current then R:Stop(true, false, true) end
    elseif event == 'NAME_PLATE_UNIT_ADDED' then R.ResetPlate(unit); if current then R:Sight(unit) end
    elseif event == 'NAME_PLATE_UNIT_REMOVED' then if current then R:CheckDeath(unit) end; R.ResetPlate(unit)
    elseif event == 'UNIT_HEALTH' then
        if current and type(unit) == 'string' and unit:find('^nameplate') then R:CheckDeath(unit) end
    end
end)
local elapsed = 0
events:SetScript('OnUpdate', function(_, dt)
    R:Tick(dt)
    elapsed = elapsed + dt
    if elapsed < R.SAMPLE then return end
    elapsed = 0
    R:Sample()
    R.CheckGrade()          -- a grade reached by recorded time alone (no new kill)
end)
