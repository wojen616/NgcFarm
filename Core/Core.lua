local name, ns = ...
local P = ns.Prices
local session
local S = {}
ns.Session = S
local cached, cachedSkin, cachedCloth, cachedAt, cachedFee, cachedRealm, cachedSource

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
    end
    session.xpSnap = now
end

local function zone()
    local fn = GetRealZoneText or GetZoneText
    local ok, name = pcall(fn or function() end)
    return ok and type(name) == 'string' and name ~= '' and name or nil
end

local function spotName()
    local id = NgcFarmDB and NgcFarmDB.mapSpot
    if type(id) == 'string' and ns.Recorder then                  -- a custom farm ('c<id>')
        local farm = ns.Recorder.Get(tonumber(id:match('^c(%d+)$')))
        return farm and farm.name
    end
    for _, spot in ipairs(ns.Spots or {}) do if spot.id == id then return spot.name end end
end

-- Save the current session to the history once. Empty samples are skipped.
function S.Archive()
    if not session or session.archived or not ns.History then return nil end
    S.UpdateXP()
    local r = S.GetReport()
    session.archived = true
    if ns.Recorder then ns.Recorder:Finish(session) end
    if ns.Tracker then ns.Tracker.AddSample(session, r) end
    if r.total <= 0 and (r.xp or 0) <= 0 and r.elapsed < 60 then return nil end
    return ns.History.Add({started = session.startedAt or (time and time()) or 0, seconds = math.floor(r.elapsed + .5),
        total = r.total, vendor = r.vendor, auction = r.auction, unknown = r.unknown, stale = r.stale,
        coins = r.coins, skinValue = r.skinValue, clothValue = r.clothValue, lootValue = r.lootValue, kills = r.kills,
        xp = r.xp or 0, zone = session.zone or zone(), spot = session.spot, mode = session.mode})
end

-- Start(false) resumes a paused session; Start(true) starts a new sample.
-- A finished session (Stop/Finish) is never resumed: Start begins a new one.
function S.Start(reset)
    if reset or not session or session.finished then
        if session and not session.archived then
            if not session.minutes then S.Stop() end
            S.Archive()
        end
        session = {items = {}, skinItems = {}, clothItems = {}, copper = 0, kills = 0, skins = 0, busy = 0, started = GetTime(), xp = 0, startedAt = time and time() or 0,
            zone = zone(), spot = spotName(), mode = NgcFarmDB and NgcFarmDB.mode or 'single'}
        S.Invalidate()
    elseif session.minutes then
        session.started = GetTime() - session.minutes * 60
        session.minutes = nil
    end
    if ns.Tracker then ns.Tracker.Resync() end
    session.xpSnap = xpSnapshot()
    changed()
end

function S.Stop()
    if session and not session.minutes then
        S.UpdateXP()
        if ns.Tracker then ns.Tracker.Busy() end
        session.minutes = math.max((GetTime() - session.started) / 60, 1 / 60)
    end
    changed()
end

S.Pause = S.Stop

function S.Finish()
    S.Stop()
    if session then session.finished = true; S.Archive() end
end

function S.IsPaused()
    return session ~= nil and session.minutes ~= nil and not session.finished
end

function S.Reset()
    S.Start(true)
end

function S.GetReport()
    if not session then
        return {active = false, running = false, elapsed = 0, minutes = 0,
            total = 0, vendor = 0, auction = 0, unknown = 0, stale = 0, perHour = 0, xp = 0, xpPerHour = 0, paused = false, finished = false,
            coins = 0, items = 0, skinValue = 0, clothValue = 0, lootValue = 0, kills = 0, skins = 0, killsPerHour = 0}
    end
    local now = GetTime()
    local elapsed = session.minutes and session.minutes * 60 or math.max(0, now - session.started)
    local fee = NgcFarmDB and NgcFarmDB.fee or 0.05
    local realm = P.RealmKey()
    local source = P.Source and P.Source() or 'blackthornes'
    -- Revalue changed loot/data immediately; live AH scans are picked up within 5s.
    if not cached or fee ~= cachedFee or realm ~= cachedRealm or source ~= cachedSource or now < cachedAt or now - cachedAt >= 5 then
        cached = P.Basket(session.items, 1, fee)
        cachedSkin = next(session.skinItems or {}) ~= nil and P.Basket(session.skinItems, 1, fee) or nil
        cachedCloth = next(session.clothItems or {}) ~= nil and P.Basket(session.clothItems, 1, fee) or nil
        cachedAt, cachedFee, cachedRealm, cachedSource = now, fee, realm, source
    end
    local result = {}
    for key, value in pairs(cached) do result[key] = value end
    result.active, result.running = true, session.minutes == nil
    result.paused, result.finished = session.minutes ~= nil and not session.finished, session.finished == true
    result.elapsed, result.minutes = elapsed, elapsed / 60
    -- Total = item value + coins looted; items split into Skinning materials and corpse loot.
    result.items = cached.total
    -- Skins / Cloth are shown separately only when that farming is switched on
    -- (farm type, No Skinning); otherwise they count as ordinary loot (same AH value).
    local db = NgcFarmDB or {}
    local R = ns.Recommendations
    -- Custom farms count Skinning and cloth both; otherwise the Skinning / Tailoring switches decide.
    local custom = session.mode == 'custom'
    result.showSkins = custom or not R or R.CountsSkinning(nil, {})
    result.showCloth = custom or (R and select(2, R.Wants())) or false
    result.skinValue = result.showSkins and math.min(cachedSkin and cachedSkin.total or 0, cached.total) or 0
    result.clothValue = result.showCloth and math.min(cachedCloth and cachedCloth.total or 0, cached.total - result.skinValue) or 0
    result.lootValue = cached.total - result.skinValue - result.clothValue
    result.coins = session.copper or 0
    result.total = cached.total + result.coins
    result.kills = ns.Tracker and ns.Tracker.SessionKills and ns.Tracker.SessionKills(session) or session.kills or 0
    result.skins = session.skins or 0
    result.killsPerHour = result.kills * 3600 / math.max(elapsed, 1)
    result.busy = ns.Tracker and session.minutes == nil and ns.Tracker.Busy() or session.busy or 0
    result.perHour = result.total * 3600 / math.max(elapsed, 1)
    result.xp = session.xp or 0
    result.xpPerHour = result.xp * 3600 / math.max(elapsed, 1)
    local state = ns.Leveling and ns.Leveling.PlayerState()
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

local function report()
    if not session then printLine('Use /ngc start to begin a session, or /ngc add ID COUNT to add loot.'); return end
    local r = S.GetReport()
    printLine(string.format('Session %.1f min: %s; estimated %s/h.', r.minutes, money(r.total), money(r.perHour)))
    printLine(string.format('Vendor: %s | AH after cut: %s | Unpriced items: %d | Items with stale AH prices: %d',
        money(r.vendor), money(r.auction), r.unknown, r.stale))
    printLine(string.format('Coins looted: %s | Loot: %s%s%s | Kills: %d (%.0f/h)',
        money(r.coins), money(r.lootValue), r.showSkins and (' | Skins: ' .. money(r.skinValue)) or '',
        r.showCloth and (' | Cloth: ' .. money(r.clothValue)) or '', r.kills, r.killsPerHour))
    printLine('Coins are real gold; item values are estimates, not gold earned. Does not account for repairs, lost deposits or items failing to sell.')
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
        if ns.History then ns.History.Validate() end
    elseif event == 'PLAYER_LOGOUT' then
        -- A session open at logout is saved as it stands.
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
            local n = tonumber(count) or 1
            session.items[id] = (session.items[id] or 0) + n
            if ns.Tracker and ns.Tracker.SourceOf(id, n) == 'skin' then
                session.skinItems = session.skinItems or {}
                session.skinItems[id] = (session.skinItems[id] or 0) + n
            elseif ns.Tracker and ns.Tracker.IsClothItem(id) then
                session.clothItems = session.clothItems or {}
                session.clothItems[id] = (session.clothItems[id] or 0) + n
            end
            S.Invalidate()
        end
    elseif event == 'CHAT_MSG_MONEY' and session and not session.minutes then
        local copper = ns.Tracker and ns.Tracker.MoneyFromChat(arg) or 0
        if copper > 0 then session.copper = (session.copper or 0) + copper end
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
    elseif command == 'skins' then
        for _, id in ipairs({2318, 2319, 4234, 4304, 8170}) do quote(id, 1) end
    elseif command == 'start' then
        S.Start(true)
        printLine('Session started. Tracking your new loot from chat messages. Use /ngc stop to finish.')
    elseif command == 'stop' then
        S.Finish()
        report()
    elseif command == 'pause' then
        if S.IsRunning() then S.Pause(); printLine('Session paused. Use /ngc resume to continue.')
        else printLine('No running session to pause.') end
    elseif command == 'resume' then
        if S.IsPaused() then S.Start(false); printLine('Session resumed.')
        else printLine('No paused session. Use /ngc start to begin a new one.') end
    elseif command == 'add' then
        local id, count = rest:match('^(%d+)%s+(%d+)$')
        id, count = tonumber(id), tonumber(count)
        if not P.ItemID(id) or not count or count < 1 or count > 1000000 then printLine('/ngc add ID COUNT'); return end
        if not session then S.Start(true) end
        session.items[id] = (session.items[id] or 0) + count
        S.Invalidate()
        printLine('Added to session: ' .. id .. ' x' .. count)
    elseif command == 'minutes' then
        local minutes = tonumber(rest)
        if session and minutes and minutes > 0 and minutes < 1000000 then session.minutes = minutes; report()
        else printLine('After adding loot, use /ngc minutes NUMBER to set the session duration.') end
    elseif command == 'report' then report()
    elseif command == 'fee' then
        local percent = tonumber(rest)
        if percent and percent >= 0 and percent <= 100 then
            NgcFarmDB.fee = percent / 100
            printLine('Auction House cut: ' .. percent .. '%')
        else printLine('/ngc fee PERCENT (0-100)') end
    else
        printLine('/ngc hud [reset] | map | plates | debug | skins | price ID [COUNT] | start | pause | resume | stop | report | add ID COUNT | minutes N | fee PERCENT')
        printLine('Market: ' .. (P.RealmKey() or 'realm/faction unavailable') .. '. Auction House cut: ' .. NgcFarmDB.fee * 100 .. '%.')
    end
end
