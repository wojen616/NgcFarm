local addon, ns = ...
-- 3.3: the Top loot page (sidebar -> Top loot). Data and numbers: TopLoot.lua (from the loot log,
-- LootLog.lua). This file only draws them.
--   * toolbar: Top 10 / Favorites, sort (Value / 100 kills, AH price), the kill threshold (20 or
--     more), the zone (all, current, one zone of the log) and a search by item name;
--   * item rows: place, icon (item tooltip, click: Wowhead Forever link), name, AH price of one
--     piece, change against the previous price, value / 100 kills, best source, a star (Favorites)
--     and a quiet +/- . A click anywhere else on the row opens its sources below it (at most 5),
--     pushing the next rows down. The icon and the star have their own clicks;
--   * source rows: portrait (click: Wowhead Forever link), NPC, where you looted it, kills,
--     pieces, pieces per kill, value / 100 kills and Open farm (a menu when several farms have it).
-- Redrawn by UI:Refresh (tab opened, filters changed, the log or prices changed: UI.dirty, at most
-- every 3 s, and once a minute for new AH data) - never per frame.
local V = {ROW_H = 44, SRC_H = 36, SRC_HEAD_H = 22, NOTE_H = 22, ICON = 30, PORTRAIT = 26, W = 980, MENU_ZONES = 14}
ns.TopLootUI = V
local WHITE = 'Interface\\Buttons\\WHITE8X8'
local MEDIA = 'Interface\\AddOns\\' .. (addon or 'NgcFarm') .. '\\Media\\'
local UP, DOWN = {.45, .85, .55}, {1, .45, .4}

local function try(obj, method, ...)
    local fn = obj and obj[method]
    if type(fn) == 'function' then return fn(obj, ...) end
end
local function api() return _G.NgcFarmAPI and _G.NgcFarmAPI.UI end
local function theme() return ns.UI.THEME end
local function money(v) if v == nil then return '—' end return ns.Coins(v) or '—' end
local function hex(c) return string.format('|cff%02x%02x%02x', c[1] * 255, c[2] * 255, c[3] * 255) end
local function dim(fs) local d = theme().dim; fs:SetTextColor(d[1], d[2], d[3]) end
local function tip(owner, title, lines) ns.UI.Tooltip(owner, title, lines) end
local function hideTip() if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end end

local function label(parent, text, x, y, width, size, right)
    local fs = api().label(parent, text, x, y, width, size)
    try(fs, 'SetWordWrap', false); try(fs, 'SetMaxLines', 1)
    if right then fs:SetJustifyH('RIGHT') end
    return fs
end
local function place(w, x, y) w:ClearAllPoints(); w:SetPoint('TOPLEFT', x, -y) end

local function number(n)
    if n == nil then return '—' end
    if n >= 100 or n == math.floor(n) then return string.format('%.0f', n) end
    if n >= 10 then return string.format('%.1f', n) end
    return string.format('%.2f', n)
end
V.Number = number
local function percent(r) return ns.Recorder and ns.Recorder.DropPercent and ns.Recorder.DropPercent(r) or string.format('%.1f%%', r * 100) end
local function when(t) return type(date) == 'function' and type(t) == 'number' and date('%d.%m.%Y %H:%M', t) or tostring(t) end
local function day(t) return type(date) == 'function' and type(t) == 'number' and date('%d.%m.%Y', t) or tostring(t) end
local function age(seconds)
    if type(seconds) ~= 'number' then return nil end
    if seconds < 3600 then return math.floor(seconds / 60) .. ' min' end
    if seconds < 172800 then return string.format('%.0f h', seconds / 3600) end
    return string.format('%.0f days', seconds / 86400)
end

-- ------------------------------------------------------------------ texts (tested without frames)
function V.ChangeText(c)
    if not c then return '|cff8f8f94—|r' end
    local pct = c.pct * 100
    if math.abs(pct) < .05 then return '0.0%' end
    local up = pct > 0
    return string.format('%s|T%s%s:11:11:0:0|t %s%.1f%%|r', hex(up and UP or DOWN), MEDIA, up and 'arrow_up' or 'arrow_down', hex(up and UP or DOWN), math.abs(pct))
end
function V.ChangeTip(e)
    local c = e.change
    if not e.price then return 'Price change', {'No AH price for this item.'} end
    if not c then return 'Price change', {'No earlier price from this source yet.', 'Compared only with prices of the same source and realm.'} end
    return 'Price change', {string.format('Previous price: %s', money(c.prev)), string.format('Since %s', when(c.at)),
        'Same source and realm only.'}
end
function V.ValueTip(e)
    local b = e.best
    if not b then return 'Value / 100 kills', {'No mob with enough looted kills has this item.'} end
    if not e.price then return 'Value / 100 kills', {string.format('%s items / 100 %s. No AH price.', number(b.perKill * 100), b.method == 'skin' and 'skinned' or 'kills')} end
    local lines = {string.format('%s items / 100 %s × current AH price. Estimated item value.', number(b.perKill * 100), b.method == 'skin' and 'skinned' or 'kills'),
        'Best source only: not the mob\'s whole loot, not gold you are sure to make.'}
    return 'Value / 100 kills', lines
end
function V.PriceTip(e)
    if not e.price then return 'AH price', {'No AH price: "—". A vendor price is never used here.'} end
    local m = e.meta or {}
    local lines = {tostring(m.source or 'AH price'), 'One piece, before the AH cut.'}
    if m.days then lines[#lines + 1] = string.format('%d day%s old', m.days, m.days == 1 and '' or 's')
    elseif m.age then lines[#lines + 1] = 'Updated ' .. age(m.age) .. ' ago' end
    if m.stale then lines[#lines + 1] = {'Outdated price.', warn = true} end
    return 'AH price', lines
end
function V.SourceTip(s, zone)
    local name = ns.LootLog.Name(s.npc)
    local loot = s.method == 'skin'
    local lines = {
        string.format('%d %s  •  %s pieces', s.kills, loot and 'skinned corpses' or 'looted kills', number(s.pieces)),
        string.format('%s per %s  •  drop chance %s (%d/%d)', number(s.perKill), loot and 'skinned corpse' or 'kill', percent(s.chance), s.hits, s.kills),
        'Seen: ' .. ns.TopLoot.PlaceText(s.npc, zone),
    }
    if s.value then lines[#lines + 1] = 'Value / 100: ' .. money(s.value) end
    if loot then lines[#lines + 1] = 'Skinning, kept apart from corpse loot.' end
    lines[#lines + 1] = 'Your own loot log, not a drop table.'
    return name, lines
end
function V.KillsTip(s)
    if s.method == 'skin' then return 'Skinned', {'Corpses you skinned in this scope.'} end
    return 'Looted kills', {'Kills of yours whose loot you saw alone (empty corpses too), since your loot log started.'}
end
function V.PerKillTip(s)
    return 'Pieces per kill', {string.format('%s pieces / %d %s. A stack counts whole.', number(s.pieces), s.kills, s.method == 'skin' and 'skinned' or 'kills'),
        string.format('Drop chance: %s (%d of %d had it).', percent(s.chance), s.hits, s.kills)}
end

-- ------------------------------------------------------------------ the zone filter
-- The zone key of the filter: nil = all zones; 'current' -> the zone you are in (nil when unknown:
-- then nothing is filtered and the header says so).
function V.ZoneScope(set)
    local z = set.zone
    if z == 'current' then
        local here = ns.LootLog.Zone()
        return here and here.key or false, here and here.name or 'Current zone (unknown)'
    end
    if z == nil or z == 'all' then return nil, 'All zones' end
    return z, ns.LootLog.ZoneName(z)
end

-- ------------------------------------------------------------------ building the page
local panel, page
function V.Page() return page end

local function hover(parent, row)
    -- A tooltip place inside a clickable row: the click still opens the row.
    local h = CreateFrame('Frame', nil, parent); try(h, 'EnableMouse', true)
    h:SetScript('OnLeave', hideTip)
    h:SetScript('OnMouseUp', function(_, mouse) if (mouse == nil or mouse == 'LeftButton') and row and row.data then V.Toggle(row.data.id) end end)
    return h
end

local function segment(parent, x, y, items, onPick)
    local out = {}
    for i, it in ipairs(items) do
        local b = api().button(parent, it[2], x, y, it[3], function() onPick(it[1]) end)
        b:SetHeight(24); b.key = it[1]
        out[#out + 1] = b
        x = x + it[3] + 4
    end
    return out
end
local function paintSegment(list, active)
    local t, g = theme(), ns.UI.THEME.accent
    for _, b in ipairs(list) do
        if b.key == active then api().skin(b, {.16, .11, .08, 1}, {g[1], g[2], g[3], 1})
        else api().skin(b, t.control, t.controlEdge) end
    end
end

local function menu(parent, width)
    local m = CreateFrame('Frame', nil, parent, 'BackdropTemplate'); m:SetSize(width, 10)
    api().skin(m, theme().side, theme().controlEdge)
    try(m, 'SetFrameLevel', (try(parent, 'GetFrameLevel') or 1) + 40); try(m, 'EnableMouse', true)
    m.buttons = {}
    m:Hide()
    return m
end
-- Fill a menu: entries {text, fn}; shown under the anchor.
local function openMenu(m, anchor, entries)
    for i, e in ipairs(entries) do
        local b = m.buttons[i]
        if not b then
            b = api().button(m, '', 2, -2 - (i - 1) * 24, m:GetWidth() - 4, function(self) m:Hide(); if self.fn then self.fn() end end)
            b:SetHeight(24); api().skin(b, theme().side, theme().side)
            local fs = try(b, 'GetFontString'); if fs then try(fs, 'SetWordWrap', false); try(fs, 'SetWidth', m:GetWidth() - 16) end
            m.buttons[i] = b
        end
        b:SetText(e[1]); b.fn = e[2]; b:Show()
    end
    for i = #entries + 1, #m.buttons do m.buttons[i]:Hide(); m.buttons[i].fn = nil end
    m:SetHeight(4 + #entries * 24)
    m:ClearAllPoints(); m:SetPoint('TOPLEFT', anchor, 'BOTTOMLEFT', 0, -2)
    m:Show(); try(m, 'Raise')
end
V.OpenMenu = openMenu

function V.Create(p)
    if page then return page end
    panel = p
    local A = api()
    page = CreateFrame('Frame', nil, panel.body); page:SetPoint('TOPLEFT', 8, -76); page:SetSize(1024, 656)
    page:SetFrameLevel(panel:GetFrameLevel() + 50); page:EnableMouse(true)
    local cover = page:CreateTexture(nil, 'BACKGROUND'); cover:SetAllPoints(); local bg = theme().bg; cover:SetColorTexture(bg[1], bg[2], bg[3], 1)
    page.expanded = {}

    -- Toolbar.
    page.views = segment(page, 14, -6, {{'top', 'Top 10', 80}, {'favorites', 'Favorites', 96}}, function(k) V.Set('view', k) end)
    page.sorts = segment(page, 210, -6, {{'value', 'Value / 100 kills', 150}, {'price', 'AH price', 96}}, function(k) V.Set('sort', k) end)
    for _, b in ipairs(page.views) do
        b:SetScript('OnEnter', function(self) tip(self, self.key == 'top' and 'Top 10' or 'Favorites', {self.key == 'top' and 'The 10 best items you looted.' or 'Your starred items, in or out of the ranking.'}) end)
        b:SetScript('OnLeave', hideTip)
    end
    page.sorts[1]:SetScript('OnEnter', function(self) tip(self, 'Value / 100 kills', {'Pieces per kill × 100 × AH price, best mob only.'}) end)
    page.sorts[2]:SetScript('OnEnter', function(self) tip(self, 'AH price', {'Current AH price of one piece, highest first.'}) end)
    for _, b in ipairs(page.sorts) do b:SetScript('OnLeave', hideTip) end
    page.killsLabel = label(page, 'Min. kills', 472, -11, 70, 12); dim(page.killsLabel)
    page.minus = A.button(page, '-', 540, -6, 24, function() V.Set('minKills', ns.TopLoot.Settings().minKills - 5) end); page.minus:SetHeight(24)
    page.kills = A.edit(page, 568, -6, 48); try(page.kills, 'SetNumeric', true); try(page.kills, 'SetMaxLetters', 6); try(page.kills, 'SetJustifyH', 'CENTER')
    page.kills:SetScript('OnEnterPressed', function(self) self:ClearFocus() end)
    page.kills:SetScript('OnEditFocusLost', function(self) V.Set('minKills', self:GetText()) end)
    page.plus = A.button(page, '+', 620, -6, 24, function() V.Set('minKills', ns.TopLoot.Settings().minKills + 5) end); page.plus:SetHeight(24)
    for _, w in ipairs({page.minus, page.kills, page.plus}) do
        w:SetScript('OnEnter', function(self) tip(self, 'Min. kills', {'Looted kills a mob needs before its items count. 20 or more.'}) end)
        w:SetScript('OnLeave', hideTip)
    end
    page.zoneButton = A.button(page, 'Zone: All zones', 654, -6, 190, function(self)
        if page.zoneMenu:IsShown() then page.zoneMenu:Hide() else V.ZoneMenu(self) end
    end)
    page.zoneButton:SetHeight(24)
    page.zoneButton:SetScript('OnEnter', function(self) tip(self, 'Zone', {'Only kills and loot you saw in that zone.'}) end)
    page.zoneButton:SetScript('OnLeave', hideTip)
    page.zoneMenu = menu(page, 230)
    page.search = A.edit(page, 852, -6, 158)
    try(page.search, 'SetMaxLetters', 40)
    page.search:SetScript('OnTextChanged', function(_, user) if user then V.Refresh() end end)
    page.searchHint = label(page, 'Search items', 860, -11, 140, 12); dim(page.searchHint)

    page.priceLine = label(page, '', 14, -40, 996, 12); dim(page.priceLine)
    page.scopeLine = label(page, '', 14, -58, 996, 12); dim(page.scopeLine)

    -- Column titles.
    local cols = CreateFrame('Frame', nil, page); cols:SetPoint('TOPLEFT', 14, -80); cols:SetSize(V.W, 24)
    local cbg = cols:CreateTexture(nil, 'BACKGROUND'); cbg:SetAllPoints(); cbg:SetColorTexture(.12, .12, .13, .95)
    for _, c in ipairs({{'#', 8, 22}, {'ITEM', 40, 200}, {'AH PRICE', 370, 120, true}, {'CHANGE', 500, 80, true}, {'VALUE / 100 KILLS', 586, 140, true},
        {'BEST SOURCE', 744, 180}}) do
        local l = label(cols, c[1], c[2], -6, c[3], 11, c[4]); dim(l)
    end
    page.columns = cols

    page.scroll = CreateFrame('ScrollFrame', nil, page, 'UIPanelScrollFrameTemplate')
    page.scroll:SetPoint('TOPLEFT', 14, -106); page.scroll:SetSize(V.W, 500)
    page.content = CreateFrame('Frame', nil, page.scroll); page.content:SetSize(V.W, 500)
    page.scroll:SetScrollChild(page.content)
    page.rows, page.srcRows, page.notes = {}, {}, {}
    page.empty = label(page.content, '', 8, -12, 960, 13); try(page.empty, 'SetWordWrap', true); try(page.empty, 'SetMaxLines', 6); page.empty:Hide()
    page.footer = label(page, 'Value / 100 kills = pieces per kill × 100 × AH price of one piece: that item only, an estimate, not the mob\'s whole loot. Your own loot only.', 14, -620, 996, 12)
    dim(page.footer)
    page.farmMenu = menu(page, 240)
    page:Hide()

    if ns.LootLog then ns.LootLog.OnChange(function() ns.UI.dirty = true end) end
    if ns.Media then ns.Media.OnItemLoaded(function() if page and page:IsShown() then ns.UI.dirty = true end end) end
    return page
end

-- ------------------------------------------------------------------ rows
local function itemRow(i)
    local r = page.rows[i]
    if r then return r end
    r = CreateFrame('Button', nil, page.content); r:SetSize(V.W - 4, V.ROW_H)
    r.bg = r:CreateTexture(nil, 'BACKGROUND'); r.bg:SetAllPoints()
    r:SetHighlightTexture(WHITE); local hl = try(r, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .05) end
    r.rank = label(r, '', 8, -14, 24, 13); dim(r.rank)
    r.icon = ns.Media.Button(r, V.ICON); place(r.icon, 36, (V.ROW_H - V.ICON) / 2)
    -- The icon: the game's item tooltip (plus the link hint); its click opens the link window only.
    r.icon:SetScript('OnEnter', function(self)
        try(self.hover, 'Show')
        if not (GameTooltip and GameTooltip.SetOwner) then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
        local ok = self.id and type(GameTooltip.SetItemByID) == 'function' and pcall(GameTooltip.SetItemByID, GameTooltip, self.id)
        if not ok then GameTooltip:SetText(self.name or 'Item') end
        GameTooltip:AddLine(ns.Media.TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r.name = label(r, '', 74, -8, 290, 14)
    r.sub = label(r, '', 74, -26, 290, 11); dim(r.sub)
    r.price = label(r, '', 370, -14, 120, 13, true)
    r.change = label(r, '', 500, -14, 80, 13, true)
    r.value = label(r, '', 586, -14, 140, 13, true); r.value:SetTextColor(.55, .85, .67)
    r.source = label(r, '', 744, -8, 186, 13)
    r.sourceSub = label(r, '', 744, -26, 186, 11); dim(r.sourceSub)
    r.priceHover = hover(r, r); place(r.priceHover, 380, 8); r.priceHover:SetSize(112, 26)
    r.priceHover:SetScript('OnEnter', function(self) if r.data then tip(self, V.PriceTip(r.data)) end end)
    r.changeHover = hover(r, r); place(r.changeHover, 500, 8); r.changeHover:SetSize(82, 26)
    r.changeHover:SetScript('OnEnter', function(self) if r.data then tip(self, V.ChangeTip(r.data)) end end)
    r.valueHover = hover(r, r); place(r.valueHover, 600, 8); r.valueHover:SetSize(128, 26)
    r.valueHover:SetScript('OnEnter', function(self) if r.data then tip(self, V.ValueTip(r.data)) end end)
    r.sourceHover = hover(r, r); place(r.sourceHover, 744, 6); r.sourceHover:SetSize(186, 32)
    r.sourceHover:SetScript('OnEnter', function(self)
        if r.data and r.data.best then tip(self, V.SourceTip(r.data.best, page.zone))
        elseif r.data then tip(self, 'Best source', {string.format('No mob with %d+ looted kills has this item here.', page.minKills or 20)}) end
    end)
    -- The star: Favorites (its own click; the row does not open).
    r.star = CreateFrame('Button', nil, r); r.star:SetSize(20, 20); place(r.star, 936, 12)
    r.star.tex = r.star:CreateTexture(nil, 'ARTWORK'); r.star.tex:SetAllPoints(); try(r.star.tex, 'SetTexture', MEDIA .. 'star.tga')
    try(r.star, 'RegisterForClicks', 'LeftButtonUp')
    r.star:SetScript('OnClick', function() if r.data then ns.TopLoot.ToggleFavorite(r.data.id); hideTip(); V.Refresh() end end)
    r.star:SetScript('OnEnter', function(self)
        if r.data then tip(self, r.data.favorite and 'Remove from Favorites' or 'Add to Favorites', {'Favorites keep the item in view, ranked or not.'}) end
    end)
    r.star:SetScript('OnLeave', hideTip)
    r.toggle = r:CreateTexture(nil, 'ARTWORK'); r.toggle:SetSize(14, 14); r.toggle:SetPoint('TOPLEFT', 962, -15)
    try(r, 'RegisterForClicks', 'LeftButtonUp')
    r:SetScript('OnClick', function(self) if self.data then V.Toggle(self.data.id) end end)
    page.rows[i] = r
    return r
end

local function farmButton(s)
    local b = api().button(s, 'Open farm', 834, -6, 120, function(self)
        local farms = self.farms or {}
        if #farms == 1 then page.farmMenu:Hide(); V.OpenFarm(farms[1].id); return end
        if page.farmMenu:IsShown() and page.farmMenu.owner == self then page.farmMenu:Hide(); return end
        local entries = {}
        for _, f in ipairs(farms) do entries[#entries + 1] = {f.name, function() V.OpenFarm(f.id) end} end
        page.farmMenu.owner = self
        openMenu(page.farmMenu, self, entries)
    end)
    b:SetHeight(22)
    b:SetScript('OnEnter', function(self)
        local farms = self.farms or {}
        tip(self, 'Open farm', {#farms > 1 and string.format('%d saved farms have this mob. Pick one.', #farms) or 'Your saved farm with this mob.'})
    end)
    b:SetScript('OnLeave', hideTip)
    return b
end

local function sourceRow(i)
    local s = page.srcRows[i]
    if s then return s end
    s = CreateFrame('Frame', nil, page.content); s:SetSize(V.W - 40, V.SRC_H)
    s.bg = s:CreateTexture(nil, 'BACKGROUND'); s.bg:SetAllPoints(); s.bg:SetColorTexture(.085, .085, .09, .95)
    s.portrait = ns.Media.Button(s, V.PORTRAIT); place(s.portrait, 6, (V.SRC_H - V.PORTRAIT) / 2)
    s.name = label(s, '', 40, -11, 196, 13)
    s.place = label(s, '', 240, -11, 210, 12); dim(s.place)
    s.kills = label(s, '', 450, -11, 70, 13, true)
    s.pieces = label(s, '', 524, -11, 64, 13, true)
    s.per = label(s, '', 592, -11, 70, 13, true)
    s.value = label(s, '', 666, -11, 130, 13, true); s.value:SetTextColor(.55, .85, .67)
    local function hov(x, w, fn)
        local h = CreateFrame('Frame', nil, s); try(h, 'EnableMouse', true); place(h, x, 6); h:SetSize(w, 24)
        h:SetScript('OnEnter', function(self) if s.data then tip(self, fn(s.data)) end end)
        h:SetScript('OnLeave', hideTip)
        return h
    end
    s.nameHover = hov(40, 196, function(d) return V.SourceTip(d, page.zone) end)
    s.killsHover = hov(450, 72, V.KillsTip)
    s.perHover = hov(592, 72, V.PerKillTip)
    s.farm = farmButton(s)
    page.srcRows[i] = s
    return s
end

-- A line under an item: its column titles (head = true) or a short note.
V.SRC_COLUMNS = {{'WHERE YOU LOOTED IT', 40, 196}, {'LOCATION', 240, 210}, {'KILLS', 450, 70, true}, {'ITEMS', 524, 64, true},
    {'PER KILL', 592, 70, true}, {'VALUE / 100', 666, 130, true}}
local function note(i)
    local n = page.notes[i]
    if n then return n end
    n = CreateFrame('Frame', nil, page.content); n:SetSize(V.W - 40, V.NOTE_H)
    n.text = label(n, '', 6, -5, V.W - 60, 11); dim(n.text)
    n.cols = {}
    for k, c in ipairs(V.SRC_COLUMNS) do n.cols[k] = label(n, c[1], c[2], -6, c[3], 10, c[4]); dim(n.cols[k]) end
    page.notes[i] = n
    return n
end
local function setNote(n, text)
    if text then n.text:SetText(text); n.text:Show() else n.text:SetText(''); n.text:Hide() end
    for _, c in ipairs(n.cols) do if text then c:Hide() else c:Show() end end
end

-- ------------------------------------------------------------------ actions
function V.Set(key, value)
    local set = ns.TopLoot.Settings()
    if key == 'minKills' then value = ns.TopLoot.ClampKills(value) end
    if set[key] == value and key ~= 'minKills' then return end
    set[key] = value
    if page then page.scroll:SetVerticalScroll(0); page.zoneMenu:Hide(); page.farmMenu:Hide() end
    V.Refresh()
end
function V.Toggle(id)
    if not page then return end
    page.expanded[id] = not page.expanded[id] or nil
    page.farmMenu:Hide()
    V.Refresh()
end
function V.OpenFarm(id)
    if page then page.farmMenu:Hide() end
    if ns.UI and ns.UI.OpenFarm then ns.UI:OpenFarm(id) end
end
function V.ZoneMenu(anchor)
    local entries = {{'All zones', function() V.Set('zone', 'all') end}}
    local here = ns.LootLog.Zone()
    entries[2] = {'Current zone' .. (here and (' (' .. here.name .. ')') or ''), function() V.Set('zone', 'current') end}
    for i, z in ipairs(ns.LootLog.Zones()) do
        if i > V.MENU_ZONES then break end
        entries[#entries + 1] = {z.name, function() V.Set('zone', z.key) end}
    end
    openMenu(page.zoneMenu, anchor, entries)
end
function V.HasFocus()
    return page and page:IsShown() and ((page.search and try(page.search, 'HasFocus')) or (page.kills and try(page.kills, 'HasFocus'))) and true or false
end
function V.Show() if page then page:Show() end end
function V.Hide()
    if not page then return end
    page:Hide(); page.zoneMenu:Hide(); page.farmMenu:Hide()
end

-- The price line of the header: source, data age, what the numbers are.
function V.PriceLine()
    local P = ns.Prices
    local name = P.SOURCE_NAMES[P.Source()] or '?'
    local st = P.DataStatus and P.DataStatus() or {}
    local ageText
    if st.age then ageText = 'data ' .. age(st.age) .. ' old'
    elseif st.days then ageText = string.format('data %d day%s old', st.days, st.days == 1 and '' or 's')
    elseif st.unavailable then ageText = '|cffffc470not loaded|r'
    else ageText = 'data age unknown' end
    return string.format('Prices: %s  •  %s  •  Estimated from AH prices (one piece, before the AH cut), not guaranteed gold.', name, ageText)
end

-- ------------------------------------------------------------------ drawing
function V.Refresh()
    if not page or not page:IsShown() then return end
    local TL, L = ns.TopLoot, ns.LootLog
    local set = TL.Settings()
    local zone, zoneName = V.ZoneScope(set)
    local search = page.search:GetText() or ''
    if search == '' then page.searchHint:Show() else page.searchHint:Hide() end
    paintSegment(page.views, set.view); paintSegment(page.sorts, set.sort)
    if not try(page.kills, 'HasFocus') then page.kills:SetText(tostring(set.minKills)) end
    page.minus:SetEnabled(set.minKills > TL.MIN_KILLS)
    page.zoneButton:SetText('Zone: ' .. zoneName)
    page.priceLine:SetText(V.PriceLine())
    -- zone false: "current zone" with no zone known now - nothing is filtered, and it says so.
    local scope = zone
    if scope == false then scope = nil end
    page.zone, page.minKills = scope, set.minKills
    local since = L.Since()
    page.scopeLine:SetText(string.format('Your loot log%s  •  kills you looted alone  •  %s%s', since and (' since ' .. day(since)) or '',
        zone == false and '|cffffc470current zone unknown: all zones|r' or (scope ~= nil and (zoneName .. ' only') or 'all zones'),
        '  •  ' .. set.minKills .. '+ kills per mob'))
    local result = TL.Build({view = set.view, sort = set.sort, minKills = set.minKills, zone = scope, search = search})
    page.result = result
    local y, ri, si, ni = 0, 0, 0, 0
    for _, e in ipairs(result.items) do
        ri = ri + 1
        local r = itemRow(ri)
        r.data = e; r:Show(); place(r, 0, y)
        r.bg:SetColorTexture(.11, .11, .12, ri % 2 == 1 and .9 or .55)
        r.rank:SetText(set.view == 'top' and tostring(ri) or '')
        ns.Media.SetItem(r.icon, e.id, e.name)
        r.name:SetText(e.name or ('Item ' .. e.id))
        local color = ITEM_QUALITY_COLORS and e.quality and e.quality >= 1 and ITEM_QUALITY_COLORS[e.quality]
        if color then r.name:SetTextColor(color.r, color.g, color.b) else local t = theme().text; r.name:SetTextColor(t[1], t[2], t[3]) end
        local b = e.best
        r.sub:SetText(b and string.format('%s per %s  •  drop %s', number(b.perKill), b.method == 'skin' and 'skin' or 'kill', percent(b.chance))
            or string.format('No mob with %d+ kills', set.minKills))
        r.price:SetText(e.price and money(e.price) or '|cff8f8f94—|r')
        r.change:SetText(V.ChangeText(e.change))
        r.value:SetText(e.value and money(e.value) or '|cff8f8f94—|r')
        r.source:SetText(b and (L.Name(b.npc) .. (b.method == 'skin' and ' |cff8f8f94(Skinning)|r' or '')) or '|cff8f8f94—|r')
        r.sourceSub:SetText(b and string.format('%d %s', b.kills, b.method == 'skin' and 'skinned' or 'kills') or '')
        try(r.star.tex, 'SetVertexColor', unpack(e.favorite and {1, .82, .3, 1} or {.4, .4, .43, 1}))
        local open = page.expanded[e.id] and true or false
        try(r.toggle, 'SetTexture', MEDIA .. (open and 'collapse.tga' or 'expand.tga')); try(r.toggle, 'SetVertexColor', 1, 1, 1, .45)
        y = y + V.ROW_H
        if open then
            ni = ni + 1
            local head = note(ni); head:Show(); place(head, 36, y)
            setNote(head, #e.sources == 0 and string.format('No mob with %d+ looted kills has this item%s. Nothing from the internet is added.',
                set.minKills, scope ~= nil and ' in this zone' or '') or nil)
            y = y + V.NOTE_H
            for _, src in ipairs(e.sources) do
                si = si + 1
                local s = sourceRow(si)
                s.data = src; s:Show(); place(s, 36, y)
                local name = L.Name(src.npc)
                ns.Media.SetNPC(s.portrait, src.npc, name)
                s.name:SetText(name .. (src.method == 'skin' and ' |cff8f8f94(Skinning)|r' or ''))
                s.place:SetText(TL.PlaceText(src.npc, scope))
                s.kills:SetText(tostring(src.kills))
                s.pieces:SetText(number(src.pieces))
                s.per:SetText(number(src.perKill))
                s.value:SetText(src.value and money(src.value) or '|cff8f8f94—|r')
                local farms = TL.FarmsOf(src.npc)
                s.farm.farms = farms
                if #farms > 0 then s.farm:Show(); s.farm:SetText(#farms > 1 and string.format('Open farm (%d)', #farms) or 'Open farm') else s.farm:Hide() end
                y = y + V.SRC_H + 2
            end
            if e.more > 0 then
                ni = ni + 1
                local more = note(ni); more:Show(); place(more, 36, y)
                setNote(more, string.format('+%d more source%s (top %d shown).', e.more, e.more == 1 and '' or 's', TL.MAX_SOURCES))
                y = y + V.NOTE_H
            end
            y = y + 6
        end
    end
    for i = ri + 1, #page.rows do local r = page.rows[i]; r:Hide(); r.data = nil; ns.Media.Clear(r.icon) end
    for i = si + 1, #page.srcRows do local s = page.srcRows[i]; s:Hide(); s.data = nil; s.farm.farms = nil; ns.Media.Clear(s.portrait) end
    for i = ni + 1, #page.notes do page.notes[i]:Hide() end
    if ri == 0 then
        page.empty:SetText(V.EmptyText(result, set, search, scope ~= nil)); page.empty:Show()
        y = 12 + (try(page.empty, 'GetStringHeight') or 40) + 12
    else page.empty:Hide() end
    page.content:SetHeight(math.max(y, 10))
    local max = math.max(0, y - (page.scroll:GetHeight() or 0))
    if page.scroll:GetVerticalScroll() > max then page.scroll:SetVerticalScroll(max) end
end

function V.EmptyText(result, set, search, zoned)
    if search ~= '' then return string.format('No item matches "%s".', search) end
    if set.view == 'favorites' then return 'No favorites yet. Click the star of an item to keep it here.' end
    local L = ns.LootLog
    local lines = {string.format('No item yet: a mob needs %d looted kills%s before its items count.', set.minKills, zoned and ' in this zone' or '')}
    local close = {}
    for i, u in ipairs(result.under or {}) do
        if i > 3 then break end
        close[#close + 1] = string.format('%s %d/%d', L.Name(u.npc), u.kills, set.minKills)
    end
    if #close > 0 then lines[#lines + 1] = 'Closest: ' .. table.concat(close, ', ') .. '.' end
    if (result.unpriced or 0) > 0 then
        lines[#lines + 1] = string.format('%d item%s with enough kills %s no AH price yet (a star keeps one in Favorites).', result.unpriced, result.unpriced == 1 and '' or 's', result.unpriced == 1 and 'has' or 'have')
    end
    local since = L.Since()
    lines[#lines + 1] = '|cff8f8f94Your loot log started ' .. (since and when(since) or 'now') .. '. Older kills had no per-corpse loot record, so they are not used.|r'
    return table.concat(lines, '\n')
end
