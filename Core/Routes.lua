local _, ns = ...
-- Route planner for the Ultimate mode (Full and Ultimate merged).
-- Starts with the example NPC's locations in the 300 yd core, then greedily adds
-- any eligible location within 800 yd (more of the example NPC or a nearby NPC)
-- only while modeled gold/hour improves. The result is never worse than simply
-- clearing every eligible location in the core (the former Full mode).
-- Model per loop: cycle = max(travel + kills * secondsPerKill, longest respawn).
-- Travel is a straight-line closed loop at SPEED yd/s. Classic-baseline data;
-- this is an estimate, not navigation or live spawn availability.
local Routes = {}
ns.Routes = Routes
Routes.SPEED = 7
Routes.MAX_NODES = 80
Routes.MAX_2OPT_PASSES = 25

local nodeCache = {}

-- Nodes of a route: every stored spawn within candidateRadius of its centre,
-- relative to the centre, nearest first (built once per route and cached).
-- All stored spawns bucketed into a grid of candidateRadius-sized cells per map
-- (built once), so a route only looks at the 3x3 cells around its centre.
local grid
local function spawnGrid(rd)
    if grid then return grid end
    grid = {size = rd.candidateRadius or 800, cells = {}}
    local size, cells = grid.size, grid.cells
    for npc, list in pairs(rd.spawns) do
        for i = 1, #list, 4 do
            local key = list[i + 3] .. ':' .. math.floor(list[i] / size) .. ':' .. math.floor(list[i + 1] / size)
            local cell = cells[key]
            if not cell then cell = {}; cells[key] = cell end
            cell[#cell + 1] = {npc, list[i], list[i + 1], list[i + 2]}
        end
    end
    return grid
end

local function routeNodes(anchor)
    local rd = ns.RouteData
    local data = rd and rd.routes and rd.routes[anchor]
    if type(data) ~= 'table' or type(rd.spawns) ~= 'table' then return nil end
    if not nodeCache[anchor] then
        local g = spawnGrid(rd)
        local nodes, limit = {}, (rd.candidateRadius or 800) ^ 2
        local cx, cy = math.floor(data.x / g.size), math.floor(data.y / g.size)
        for gx = cx - 1, cx + 1 do
            for gy = cy - 1, cy + 1 do
                for _, p in ipairs(g.cells[data.map .. ':' .. gx .. ':' .. gy] or {}) do
                    local dx, dy = p[2] - data.x, p[3] - data.y
                    local d2 = dx * dx + dy * dy
                    if d2 <= limit then
                        nodes[#nodes + 1] = {npc = p[1], x = dx, y = dy, respawn = p[4], distance = math.sqrt(d2)}
                    end
                end
            end
        end
        table.sort(nodes, function(a, b)
            if a.distance ~= b.distance then return a.distance < b.distance end
            if a.npc ~= b.npc then return a.npc < b.npc end
            if a.x ~= b.x then return a.x < b.x end
            return a.y < b.y
        end)
        for i, n in ipairs(nodes) do n.index = i end
        nodeCache[anchor] = nodes
    end
    return nodeCache[anchor]
end
Routes.Nodes = routeNodes

local function dist(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

-- Closed-loop length of an ordered list.
function Routes.LoopLength(order)
    local n = #order
    if n < 2 then return 0 end
    local total = 0
    for i = 1, n do total = total + dist(order[i], order[i % n + 1]) end
    return total
end

-- 2-opt improvement on an ordered list (in place). Only ever shortens the loop.
-- Coordinates are read into flat arrays and known edge lengths are reused.
local sqrt = math.sqrt
function Routes.TwoOpt(order, passes)
    local n = #order
    if n < 4 then return order end
    local xs, ys = {}, {}
    for k = 1, n do xs[k], ys[k] = order[k].x, order[k].y end
    for _ = 1, passes or Routes.MAX_2OPT_PASSES do
        local improved = false
        for i = 1, n - 2 do
            local ax, ay, bx, by = xs[i], ys[i], xs[i + 1], ys[i + 1]
            local ex, ey = ax - bx, ay - by
            local dab = sqrt(ex * ex + ey * ey)
            local last = (i == 1) and n - 1 or n
            for j = i + 2, last do
                local jn = (j == n) and 1 or j + 1
                local cx, cy, dx, dy = xs[j], ys[j], xs[jn], ys[jn]
                local p1x, p1y, p2x, p2y, p3x, p3y = ax - cx, ay - cy, bx - dx, by - dy, cx - dx, cy - dy
                if sqrt(p1x * p1x + p1y * p1y) + sqrt(p2x * p2x + p2y * p2y) < dab + sqrt(p3x * p3x + p3y * p3y) - 1e-6 then
                    local lo, hi = i + 1, j
                    while lo < hi do
                        order[lo], order[hi] = order[hi], order[lo]
                        xs[lo], xs[hi] = xs[hi], xs[lo]
                        ys[lo], ys[hi] = ys[hi], ys[lo]
                        lo, hi = lo + 1, hi - 1
                    end
                    bx, by = xs[i + 1], ys[i + 1]
                    ex, ey = ax - bx, ay - by
                    dab = sqrt(ex * ex + ey * ey)
                    improved = true
                end
            end
        end
        if not improved then break end
    end
    return order
end

-- Linked-list loop with cheapest insertion.
local function newLoop(first)
    first.nextNode, first.nextLen = first, 0
    return {head = first, count = 1, length = 0, members = {[first] = true}}
end

local function insertionCost(a, c)
    return dist(a, c) + dist(c, a.nextNode) - a.nextLen      -- nextLen: cached length of edge a -> next
end

local function bestInsertion(loop, c)
    local head = loop.head
    local a, bestA, bestCost = head, nil, math.huge
    local cx, cy = c.x, c.y
    local dx, dy = a.x - cx, a.y - cy
    local da = sqrt(dx * dx + dy * dy)                   -- distance a -> c, reused as the next edge's start
    repeat
        local b = a.nextNode
        local ex, ey = b.x - cx, b.y - cy
        local db = sqrt(ex * ex + ey * ey)
        local cost = da + db - a.nextLen
        if cost < bestCost then bestCost, bestA = cost, a end
        a, da = b, db
    until a == head
    return bestA, bestCost
end

local function insert(loop, a, c, cost)
    c.nextNode = a.nextNode
    c.nextLen = dist(c, c.nextNode)
    a.nextNode = c
    a.nextLen = dist(a, c)
    loop.count = loop.count + 1
    loop.length = loop.length + cost
    loop.members[c] = true
end

local function loopOrder(loop)
    local order, a = {}, loop.head
    repeat order[#order + 1] = a; a = a.nextNode until a == loop.head
    return order
end

local function relink(order)
    local loop = {head = order[1], count = #order, members = {}}
    for i, node in ipairs(order) do
        node.nextNode = order[i % #order + 1]
        node.nextLen = dist(node, node.nextNode)
        loop.members[node] = true
    end
    loop.length = Routes.LoopLength(order)
    return loop
end

local function buildLoop(nodes)
    table.sort(nodes, function(a, b)
        if a.distance ~= b.distance then return a.distance < b.distance end
        return a.index < b.index
    end)
    local loop = newLoop(nodes[1])
    for i = 2, #nodes do
        local a, cost = bestInsertion(loop, nodes[i])
        insert(loop, a, nodes[i], cost)
    end
    return loop
end

-- Building a loop is the expensive part (cheapest insertion, then 2-opt). The
-- same node set always gives the same loop, so it is cached per route and
-- reused across rankings (level/skill changes only change which nodes count).
local loopCache, loopCacheSize = {}, 0
local function cachedLoop(anchor, nodes)
    local ids = {}
    for i, node in ipairs(nodes) do ids[i] = node.index end
    local key = anchor .. ':' .. table.concat(ids, ',')
    local order = loopCache[key]
    if not order then
        if loopCacheSize >= 2000 then loopCache, loopCacheSize = {}, 0 end
        order = Routes.TwoOpt(loopOrder(buildLoop(nodes)))
        for _, node in ipairs(order) do node.nextNode = nil end
        loopCache[key], loopCacheSize = order, loopCacheSize + 1
    end
    local copy = {}
    for i, node in ipairs(order) do copy[i] = node end
    return copy
end

local function cycle(length, kills, secondsPerKill, longestRespawn)
    local travel = length / Routes.SPEED
    local busy = travel + kills * secondsPerKill
    local total = math.max(busy, longestRespawn or 0, 1)
    return total, travel, total - busy
end

local function valueItems(list, section, options, npcValue)
    for _, item in ipairs(list or {}) do
        local q = ns.Prices.Quote(item.id, 1, item.quality, options.fee or .05)
        local price = q and q.total
        if options.vendorOnly then price = q and q.vendorUnit end
        local route = options.vendorOnly and 'vendor' or q and q.route
        local perKill = item.chance * item.quantity
        local stale = q and route == 'auction' and type(q.marketMeta) == 'table' and q.marketMeta.stale or false
        if price then
            npcValue[section] = npcValue[section] + price * perKill
            npcValue[route] = (npcValue[route] or 0) + price * perKill
        end
        npcValue.items[#npcValue.items + 1] = {item = item, section = section, price = price,
            route = route, quote = q, stale = stale, perKill = perKill}
    end
end

local function npcInfo(id)
    local data = ns.RouteData and ns.RouteData.npcs and ns.RouteData.npcs[id]
    if data then return data end
    for _, spot in ipairs(ns.Spots or {}) do
        if spot.id == id then
            return {name = spot.name, min = spot.min, max = spot.max, skinnable = #(spot.skin or {}) > 0,
                loot = spot.loot, skin = spot.skin, spot = spot}
        end
    end
end

-- Effective level/skill: an unavailable route is still valued as if its own
-- requirements were met, matching Single mode.
local function npcValue(id, level, skill, options, cache)
    if cache[id] ~= nil then return cache[id] end
    local info = npcInfo(id)
    local result = false
    if info then
        local R = ns.Recommendations
        local needSkill = R.RequiredSkill(info.max)
        local tooHigh = info.max > level + 2
        local skinBlocked = info.skinnable and (not R.CountsSkinning(nil, options) or skill < needSkill)
        result = {id = id, info = info, eligible = not tooHigh, skinBlocked = skinBlocked, requiredSkill = needSkill,
            loot = 0, skin = 0, vendor = 0, auction = 0, items = {}}
        local loot, skin = info.loot, info.skin
        if options.observed and ns.Tracker then
            loot, skin = ns.Tracker.Blend(id, loot, 'loot'), ns.Tracker.Blend(id, skin, 'skin')
        end
        valueItems(loot, 'loot', options, result)
        if not skinBlocked then valueItems(skin, 'skin', options, result) end
        result.total = result.loot + result.skin
    end
    cache[id] = result
    return result
end

-- Expected drops of one kill from the database tables: {[itemID] = quantity}, or nil.
function Routes.NpcDrops(id)
    local info = type(id) == 'number' and npcInfo(id)
    if not info then return nil end
    local out = {}
    for _, list in ipairs({info.loot or {}, info.skin or {}}) do
        for _, item in ipairs(list) do
            out[item.id] = (out[item.id] or 0) + (item.chance or 0) * (item.quantity or 1)
        end
    end
    return out
end

-- Value of one kill of this NPC (loot + Skinning per the farm settings), or nil.
function Routes.NpcValue(id, options)
    local v = npcValue(id, 60, 300, options or {}, {})
    return v and v.total or nil
end

local function summarize(row, selected, values, secondsPerKill)
    local counts, longest = {}, 0
    for _, node in ipairs(selected) do
        counts[node.npc] = (counts[node.npc] or 0) + 1
        longest = math.max(longest, node.respawn)
    end
    local byKey, details = {}, {}
    row.loot, row.skin, row.vendor, row.auction, row.missing, row.stale = 0, 0, 0, 0, 0, 0
    row.members = {}
    for id, count in pairs(counts) do
        local v = values[id]
        row.members[#row.members + 1] = {id = id, name = v.info.name, locationCount = count,
            contribution = v.total * count, skinBlocked = v.skinBlocked, requiredSkill = v.requiredSkill,
            spot = {id = id, name = v.info.name, min = v.info.min, max = v.info.max}}
        for _, d in ipairs(v.items) do
            local key = d.section .. ':' .. d.item.id
            local agg = byKey[key]
            if not agg then
                agg = {item = d.item, section = d.section, price = d.price, route = d.route, quote = d.quote,
                    stale = d.stale, expectedQuantity = 0}
                byKey[key] = agg
                details[#details + 1] = agg
            end
            agg.expectedQuantity = agg.expectedQuantity + d.perKill * count
        end
    end
    for _, agg in ipairs(details) do
        if agg.price then
            agg.expected = agg.price * agg.expectedQuantity
            row[agg.section] = row[agg.section] + agg.expected
            row[agg.route] = (row[agg.route] or 0) + agg.expected
        else row.missing = row.missing + 1 end
        if agg.stale then row.stale = row.stale + 1 end
    end
    table.sort(details, function(a, b)
        local ea, eb = a.expected or -1, b.expected or -1
        if ea ~= eb then return ea > eb end
        return a.item.id < b.item.id
    end)
    table.sort(row.members, function(a, b)
        if a.contribution ~= b.contribution then return a.contribution > b.contribution end
        return a.id < b.id
    end)
    row.details = details
    row.routeValue = row.loot + row.skin
    row.total = row.routeValue
    local order = selected                -- already 2-opt optimised by the caller
    row.distanceYards = Routes.LoopLength(order)
    row.order = order
    row.routeKills = #selected
    row.cycleSeconds, row.travelSeconds, row.waitSeconds = cycle(row.distanceYards, #selected, secondsPerKill, longest)
    row.perHour = row.routeValue * 3600 / row.cycleSeconds
    row.score = row.perHour
end

local function rate(value, length, kills, secondsPerKill, longest)
    return value / (cycle(length, kills, secondsPerKill, longest))
end

-- Greedy Ultimate extension with cached cheapest-insertion positions.
local function extend(loop, value, longest, candidates, values, secondsPerKill)
    -- Hot loop: remaining candidates in a compact array, rate maths inlined.
    local left, n = {}, 0
    for _, c in ipairs(candidates) do
        c.insertAfter, c.insertCost = bestInsertion(loop, c)
        c.gain = values[c.npc].total
        n = n + 1; left[n] = c
    end
    local speed, max = Routes.SPEED, math.max
    local current = rate(value, loop.length, loop.count, secondsPerKill, longest)
    local added = 0
    while loop.count < Routes.MAX_NODES and n > 0 do
        local best, bestRate, bestAt
        local baseBusy = loop.length / speed + (loop.count + 1) * secondsPerKill
        for i = 1, n do
            local c = left[i]
            local total = baseBusy + c.insertCost / speed
            local wait = c.respawn > longest and c.respawn or longest
            if wait > total then total = wait end
            if total < 1 then total = 1 end
            local r = (value + c.gain) / total
            if not bestRate or r > bestRate or (r == bestRate and c.index < best.index) then best, bestRate, bestAt = c, r, i end
        end
        if not best or bestRate <= current * (1 + 1e-9) then break end
        local a = best.insertAfter
        insert(loop, a, best, best.insertCost)
        left[bestAt] = left[n]; left[n] = nil; n = n - 1
        value, longest, current, added = value + best.gain, max(longest, best.respawn), bestRate, added + 1
        for i = 1, n do
            local c = left[i]
            if c.insertAfter == a then
                c.insertAfter, c.insertCost = bestInsertion(loop, c)
            else
                local costA, costB = insertionCost(a, c), insertionCost(best, c)
                if costA < c.insertCost then c.insertAfter, c.insertCost = a, costA end
                if costB < c.insertCost then c.insertAfter, c.insertCost = best, costB end
            end
        end
    end
    return loop, added
end

function Routes.Evaluate(spot, profile, options)
    options = options or {}
    -- coreOnly is internal: the plain 300 yd core, used as a floor for the route.
    local coreOnly = options.coreOnly == true
    local R = ns.Recommendations
    local base = R.Evaluate(spot, profile, options)
    local row = {spot = spot, mode = 'ultimate', required = base.required, noSkinning = base.noSkinning, eligible = base.eligible, reason = base.reason,
        members = {}, details = {}, loot = 0, skin = 0, total = 0, vendor = 0, auction = 0, missing = 0, stale = 0,
        routeValue = 0, perHour = 0, score = 0, routeKills = 0, distanceYards = 0, addedKills = 0, excludedCount = 0}
    local nodes = routeNodes(spot.id)
    if not nodes then
        row.eligible, row.reason = false, 'No route data for this spot'
        return row
    end
    local kph = tonumber(options.killsPerHour) or 60
    local secondsPerKill = 3600 / math.max(1, math.min(1000, kph))
    local level = math.max(profile.level or 0, base.eligible and 0 or spot.max)
    local skill = math.max(profile.skill or 0, base.eligible and 0 or base.required)
    local values, cache = {}, {}
    local core = ns.RouteData.coreRadius or 300
    local anchorCore, coreAll, candidates = {}, {}, {}
    local T = ns.Tracker
    for _, node in ipairs(nodes) do
        -- Respawn: the Classic baseline, or your recorded one when shorter ("Use my drop rates").
        node.baseRespawn = node.baseRespawn or node.respawn
        local seen = options.observed and T and T.ObservedRespawn and T.ObservedRespawn(node.npc)
        node.respawn = seen and seen < node.baseRespawn and seen or node.baseRespawn
        local v = npcValue(node.npc, level, skill, options, cache)
        values[node.npc] = v or nil
        if v and v.eligible then
            if node.distance <= core then coreAll[#coreAll + 1] = node end
            if node.npc == spot.id and node.distance <= core then
                anchorCore[#anchorCore + 1] = node
            elseif v.total > 0 then
                candidates[#candidates + 1] = node
            end
        end
        node.nextNode, node.insertAfter, node.insertCost = nil, nil, nil
    end
    if #anchorCore == 0 then
        row.eligible, row.reason = false, row.reason or 'No eligible locations in the core'
        return row
    end
    local function metrics(order)
        local value, longest = 0, 0
        for _, node in ipairs(order) do value = value + values[node.npc].total; longest = math.max(longest, node.respawn) end
        return value, longest
    end
    local function orderRate(order)
        local value, longest = metrics(order)
        return rate(value, Routes.LoopLength(order), #order, secondsPerKill, longest)
    end
    local selected, added
    local coreOrder = cachedLoop(spot.id, coreAll)
    if coreOnly then
        selected, added = coreOrder, #coreOrder - #anchorCore
    else
        local start = cachedLoop(spot.id, anchorCore)
        local value, longest = metrics(start)
        local startRate = orderRate(start)
        local loop
        loop, added = extend(relink(start), value, longest, candidates, values, secondsPerKill)
        selected = Routes.TwoOpt(loopOrder(loop))
        -- Greedy steps use insertion estimates; never report a result worse than the start.
        if added > 0 and orderRate(selected) < startRate then selected, added = start, 0 end
        -- Never worse than simply clearing everything in the core.
        if orderRate(coreOrder) > orderRate(selected) * (1 + 1e-9) then selected, added = coreOrder, #coreOrder - #anchorCore end
    end
    for _, node in ipairs(nodes) do node.nextNode = nil end
    row.addedKills = added
    row.excludedCount = #nodes - #selected
    summarize(row, selected, values, secondsPerKill)
    row.assumptions = string.format('Base %.0f kills/h = %.0f s per kill (fight, loot, Skinning). Travel %d yd/s on a straight-line loop; waiting covers the longest respawn timer among selected locations.',
        kph, secondsPerKill, Routes.SPEED)
    row.source = 'Route data checked ' .. tostring(ns.RouteData.checked) .. '. ' .. tostring(ns.RouteData.source)
    return row
end

-- Routes are built for the MAX_ROUTES best spots by loot value x availability
-- (Single Mob score) that your character can use; with "Show unavailable" the
-- best unusable ones are added too. Keeps refreshes fast with hundreds of spots.
Routes.MAX_ROUTES, Routes.MAX_LOCKED = 15, 10

-- Ranked routes are reused for 15 s for the same character and settings, so
-- window refreshes and nameplate lookups do not rebuild every route.
local rankCache = {}
function Routes.ClearCache() rankCache = {} end

local function rankKey(profile, options)
    local function flag(v) return v == true and '1' or '0' end
    return table.concat({tostring(profile.level), tostring(profile.skill), tostring(profile.faction), tostring(options.fee),
        tostring(options.killsPerHour), flag(options.vendorOnly), flag(options.noSkinning), flag(options.showLocked),
        tostring(ns.Prices and ns.Prices.Source and ns.Prices.Source()), flag(options.observed),
        ns.Recommendations.FarmType(options), ns.Prices and ns.Prices.TSMPrice and ns.Prices.TSMPrice() or ''}, ':')
end

local function clock() return type(GetTime) == 'function' and GetTime() or 0 end
Routes.RANK_TTL = 120

-- Cached rows for these settings, or nil.
function Routes.Cached(profile, options)
    local hit = rankCache[rankKey(profile, options or {})]
    local now = clock()
    if hit and now >= hit.at and now - hit.at < Routes.RANK_TTL then return hit.rows end
end

function Routes.Rank(profile, options)
    options = options or {}
    local rows = Routes.Cached(profile, options)
    if rows then return rows end
    rows = Routes.RankNow(profile, options)
    rankCache = {[rankKey(profile, options)] = {at = clock(), rows = rows}}
    return rows
end

-- Background ranking for the nameplate markers: the work is spread over
-- frames (a few ms each) so it never stalls the game. Calls done(rows).
-- Without the client's profiler (tests) it runs at once.
Routes.FRAME_BUDGET = 4
local job
local runner = type(CreateFrame) == 'function' and CreateFrame('Frame') or nil
function Routes.ClearCache() rankCache = {}; job = nil end
Routes._runner = runner
local function step()
    if job and job.co == coroutine.running() and debugprofilestop() - job.started > Routes.FRAME_BUDGET then coroutine.yield() end
end
local function resume()
    if not job then runner:SetScript('OnUpdate', nil); return end
    job.started = debugprofilestop()
    local ok, rows = coroutine.resume(job.co)
    if coroutine.status(job.co) ~= 'dead' then return end
    local finished = job
    job = nil
    runner:SetScript('OnUpdate', nil)
    if ok and type(rows) == 'table' then
        rankCache = {[finished.key] = {at = clock(), rows = rows}}
        for _, done in ipairs(finished.callbacks) do pcall(done, rows) end
    end
end

function Routes.RankAsync(profile, options, done)
    options = options or {}
    local rows = Routes.Cached(profile, options)
    if rows then done(rows); return true end
    if not runner or type(debugprofilestop) ~= 'function' or type(coroutine) ~= 'table' then done(Routes.Rank(profile, options)); return true end
    local key = rankKey(profile, options)
    if job and job.key == key then job.callbacks[#job.callbacks + 1] = done; return false end
    job = {key = key, callbacks = {done}, co = coroutine.create(function() return Routes.RankNow(profile, options, step) end)}
    runner:SetScript('OnUpdate', resume)
    return false
end

function Routes.RankNow(profile, options, step)
    options = options or {}
    step = step or function() end
    local R = ns.Recommendations
    local eligible, locked = {}, {}
    local farmType = R.FarmType(options)
    for i, spot in ipairs(ns.Spots or {}) do
        if R.Matches(spot, farmType) then
            local base = R.Evaluate(spot, profile, options)
            if base.eligible then eligible[#eligible + 1] = base
            elseif options.showLocked and R.InReach(base, profile) then locked[#locked + 1] = base end
        end
        if i % 20 == 0 then step() end
    end
    local function byScore(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.spot.id < b.spot.id
    end
    table.sort(eligible, byScore); table.sort(locked, byScore)
    local rows = {}
    for i = 1, math.min(#eligible, Routes.MAX_ROUTES) do
        step()
        local row = Routes.Evaluate(eligible[i].spot, profile, options)
        if row.eligible or options.showLocked then rows[#rows + 1] = row end
    end
    if options.showLocked then
        for i = 1, math.min(#locked, Routes.MAX_LOCKED) do step(); rows[#rows + 1] = Routes.Evaluate(locked[i].spot, profile, options) end
    end
    -- With "Show unavailable" the reachable locked farms are mixed in by gold/h.
    table.sort(rows, function(a, b)
        if not options.showLocked and a.eligible ~= b.eligible then return a.eligible end
        if a.perHour ~= b.perHour then return a.perHour > b.perHour end
        return a.spot.id < b.spot.id
    end)
    return rows
end
