local _, ns = ...
-- Modules: separate addons that add a page to NgcFarm (sidebar -> Modules).
-- A module addon lists "## Dependencies: NgcFarm" and calls the global API:
--
--   NgcFarmAPI.RegisterModule({
--       id = 'mailer', name = 'Mailer', description = 'one line for the tooltip',
--       icon = 'Interface\\Icons\\...',             -- optional
--       Build = function(page, api) ... end,          -- once, when the page is first opened
--       OnShow = function(page) ... end,              -- optional, every time the page opens
--   })
--   NgcFarmAPI.DB('mailer')     -> the module's saved table (NgcFarmDB.modules.mailer)
--   NgcFarmAPI.Open('mailer')   -> opens the main window at that page
--   NgcFarmAPI.UI               -> the NgcFarm look: THEME, label, button, toggle, edit, skin, tooltip, Money
--   NgcFarmAPI.ItemValue(item, count) -> copper as NgcFarm values it (AH after the cut or vendor), or nil
--
-- 3.4: shortcut icons in the session window (3.7: in its module menu, the NgcFarm icon in the
-- header). Every registered module gets one that opens its page; a module may describe it instead
-- (or pass shortcut = false for none):
--   shortcut = {
--       label = 'Mailer',              -- short name (default: the module's name)
--       action = 'Open mailer',        -- what a click does, for the tooltip (default: 'Open <name>')
--       description = 'one line',      -- tooltip text (default: the module's description, else the
--                                      -- TOC's X-NgcFarm-Description or Notes)
--       icon = 'Interface\\AddOns\\...',  -- default: the module's icon
--       Open = function() return true end,  -- opens the module's window only; false, 'short reason'
--                                           -- when it cannot now (default: NgcFarmAPI.Open(id))
--       Hint = function() return 'one line' end,   -- optional extra tooltip line (its context)
--   }
-- A module addon that is installed but not loaded (load on demand, or disabled) is found from its
-- TOC without loading it:
--   ## X-NgcFarm-Module: mailer          (the id it registers with)
--   ## X-NgcFarm-Name: Mailer            (optional short name)
--   ## X-NgcFarm-Action: Open mailer     (optional tooltip action)
--   ## IconTexture: ...                   (the icon)
-- A load-on-demand module is loaded by the first click on its icon, then opened.
local M = {list = {}, byId = {}, rev = 0}
ns.Modules = M

local API = type(_G.NgcFarmAPI) == 'table' and _G.NgcFarmAPI or {}
_G.NgcFarmAPI = API
API.VERSION = 3

-- 3.12: the short name a module is shown by everywhere (sidebar, menu, Options): its shortcut
-- label, else X-NgcFarm-Name from its TOC, else its registered name ("Buff", not "NgcFarm Buff").
function M.Label(m)
    if type(m) ~= 'table' then return '' end
    local function str(v) return type(v) == 'string' and v ~= '' and v or nil end
    local sc = type(m.shortcut) == 'table' and m.shortcut or {}
    if not M.scanned then pcall(M.Scan) end
    local e = M.installed and M.installed[m.id] or {}
    return str(sc.label) or e.label or str(m.name) or tostring(m.id)
end
function M.List()
    local out = {}
    for _, m in ipairs(M.list) do out[#out + 1] = m end
    table.sort(out, function(a, b)
        local x, y = M.Label(a):lower(), M.Label(b):lower()
        if x ~= y then return x < y end
        return tostring(a.id) < tostring(b.id)
    end)
    return out
end
function M.Get(id) return M.byId[id] end

function API.RegisterModule(info)
    if type(info) ~= 'table' or type(info.id) ~= 'string' or info.id == '' or info.id:find('[^%w_%-]') then
        error('NgcFarmAPI.RegisterModule: needs an id (letters, digits, _ or -)', 2)
    end
    if M.byId[info.id] then return M.byId[info.id] end          -- loaded twice: keep the first
    local m = {id = info.id, name = type(info.name) == 'string' and info.name or info.id,
        description = info.description, icon = info.icon, Build = info.Build, OnShow = info.OnShow, OnHide = info.OnHide}
    if info.shortcut == false then m.shortcut = false
    elseif type(info.shortcut) == 'table' then m.shortcut = info.shortcut end
    M.list[#M.list + 1] = m
    M.byId[m.id] = m
    M.Changed()
    if ns.UI and ns.UI.ModulesChanged then ns.UI:ModulesChanged() end
    return m
end

function API.DB(id)
    if type(NgcFarmDB) ~= 'table' then NgcFarmDB = {} end
    if type(NgcFarmDB.modules) ~= 'table' then NgcFarmDB.modules = {} end
    if type(NgcFarmDB.modules[id]) ~= 'table' then NgcFarmDB.modules[id] = {} end
    return NgcFarmDB.modules[id]
end

function API.Open(id)
    local UI = ns.UI
    if not (UI and M.byId[id]) then return false end
    UI:CreatePanel()
    if not UI.panel:IsShown() then UI.panel:Show() end
    UI:SelectTab('module:' .. id)
    return true
end

function API.Money(copper) return ns.Money and ns.Money(copper or 0) or tostring(copper) end

-- The value NgcFarm gives item x count: the price source chosen in Options (with its fallback),
-- AH after the auction cut or vendor, whichever the quote picks. nil when there is no price.
function API.ItemValue(item, count)
    local P = ns.Prices
    if not (P and P.Quote) then return nil end
    local fee = type(NgcFarmDB) == 'table' and type(NgcFarmDB.fee) == 'number' and NgcFarmDB.fee or .05
    local q = P.Quote(item, count or 1, nil, fee)
    return q and q.total or nil
end

-- ---------------------------------------------------------------- shortcuts (3.4)
-- Installed module addons, read from the client's addon list (C_AddOns in WoW Forever; the old
-- globals elsewhere). Never every frame: the list is read again only after M.Invalidate (the session
-- window opening, the Session options page, an addon of the list loading) and cached in between.
local function addons()
    local A = type(C_AddOns) == 'table' and C_AddOns or {}
    local function pick(name) return A[name] or _G[name] end
    return A, pick
end
local function str(v) return type(v) == 'string' and v ~= '' and v or nil end
local function metadata(addon, field)
    local A, pick = addons()
    local get = pick('GetAddOnMetadata')
    if type(get) ~= 'function' then return nil end
    local ok, v = pcall(get, addon, field)
    return ok and str(v) or nil
end
-- Enabled for this character (Forever: C_AddOns.GetAddOnEnableState(name, character) -> 0 / 1 / 2;
-- older clients: GetAddOnEnableState(character, name)). Unknown counts as enabled.
local function enabled(addon)
    local A = addons()
    local who = type(UnitName) == 'function' and UnitName('player') or nil
    local ok, state
    if type(A.GetAddOnEnableState) == 'function' then ok, state = pcall(A.GetAddOnEnableState, addon, who)
    elseif type(_G.GetAddOnEnableState) == 'function' then ok, state = pcall(_G.GetAddOnEnableState, who, addon) end
    if not ok or state == nil then return true end
    if type(state) == 'boolean' then return state end
    return tonumber(state) ~= 0
end
local function flag(fnName, addon)
    local _, pick = addons()
    local fn = pick(fnName)
    if type(fn) ~= 'function' then return nil end
    local ok, v = pcall(fn, addon)
    if ok then return v and true or false end
end

-- id -> {addon, title, label, action, icon, state}; state: 'loaded', 'loadable' (load on demand,
-- enabled) or 'disabled' (turned off, or enabled only after the next /reload).
function M.Scan()
    local _, pick = addons()
    local found = {}
    local count, info = pick('GetNumAddOns'), pick('GetAddOnInfo')
    local n = type(count) == 'function' and tonumber((count())) or 0
    for i = 1, n do
        local ok, name, title, _, loadable, reason = false, nil, nil, nil, nil, nil
        if type(info) == 'function' then ok, name, title, _, loadable, reason = pcall(info, i) end
        local id = ok and str(name) and metadata(name, 'X-NgcFarm-Module')
        if id and not id:find('[^%w_%-]') and not found[id] and reason ~= 'MISSING' then
            local e = {addon = name, title = str(title), label = metadata(name, 'X-NgcFarm-Name'),
                action = metadata(name, 'X-NgcFarm-Action'), icon = metadata(name, 'IconTexture'),
                notes = metadata(name, 'X-NgcFarm-Description') or metadata(name, 'Notes')}
            if flag('IsAddOnLoaded', name) then e.state = 'loaded'
            elseif flag('IsAddOnLoadOnDemand', name) and loadable ~= false and enabled(name) then e.state = 'loadable'
            else e.state = 'disabled' end
            found[id] = e
        end
    end
    M.installed, M.scanned = found, true
    M.shortcuts = nil
    return found
end
function M.Invalidate() M.scanned = false; M.shortcuts = nil end
function M.Changed()
    M.shortcuts = nil; M.rev = M.rev + 1
    if ns.SessionHUD and ns.SessionHUD.ShortcutsChanged then ns.SessionHUD:ShortcutsChanged() end
end

-- Every module with a shortcut, sorted by its short name:
--   {id, label, action, icon, state = 'ready' | 'loadable' | 'disabled', module, addon, Hint}
-- 'ready': registered (loaded); 'loadable': load on demand, loaded by the click; 'disabled':
-- installed but off (shown in Options only). Not installed: not listed.
-- 3.4.1: NgcFarm's own Farms icon comes first, whatever modules are installed (id 'farms'; a module
-- may not take that id). Its click opens the main window on the farm list.
M.FARMS = {id = 'farms', label = 'Farms', action = 'Open farm list', icon = 'Interface\\AddOns\\NgcFarm\\Media\\icon',
    description = 'Your saved farms: mobs, loot, gold per hour and routes.',
    state = 'ready', builtin = true,
    Open = function()
        if not (ns.UI and ns.UI.OpenFarmList) then return false, 'The main window is not ready.' end
        ns.UI:OpenFarmList()
        return true
    end}
function M.Shortcuts()
    if M.shortcuts and M.scanned then return M.shortcuts end
    if not M.scanned then M.Scan() end
    local out, seen = {}, {farms = true}
    for _, m in ipairs(M.list) do
        local own = m.id == M.FARMS.id
        seen[m.id] = true
        if m.shortcut ~= false and not own then
            local sc = type(m.shortcut) == 'table' and m.shortcut or {}
            local e = M.installed[m.id] or {}
            local label = str(sc.label) or e.label or m.name
            out[#out + 1] = {id = m.id, label = label, action = str(sc.action) or e.action or ('Open ' .. label:lower()),
                icon = sc.icon or m.icon or e.icon, state = 'ready', module = m, addon = e.addon,
                description = str(sc.description) or str(m.description) or e.notes,
                Hint = type(sc.Hint) == 'function' and sc.Hint or nil}
        end
    end
    for id, e in pairs(M.installed) do
        -- Loaded but not registered: an old version without the module API, or it failed to load.
        if not seen[id] and e.state ~= 'loaded' then
            local label = e.label or e.title or id
            out[#out + 1] = {id = id, label = label, action = e.action or ('Open ' .. label:lower()), icon = e.icon,
                state = e.state, addon = e.addon, description = e.notes}
        end
    end
    table.sort(out, function(a, b)
        if a.label:lower() ~= b.label:lower() then return a.label:lower() < b.label:lower() end
        return a.id < b.id
    end)
    table.insert(out, 1, M.FARMS)
    M.shortcuts = out
    return out
end
function M.Shortcut(id)
    for _, e in ipairs(M.Shortcuts()) do if e.id == id then return e end end
end

local function say(text) if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r: ' .. text) end end
M.Say = say
-- The click on a shortcut: loads a load-on-demand module first, then opens its window through its
-- own Open (or its NgcFarm page). Only opens: never starts a module's action. Returns ok, message
-- (a short reason for chat when it cannot open now).
function M.OpenShortcut(id)
    local e = M.Shortcut(id)
    if not e then return false, 'This module is not installed.' end
    if e.builtin then
        local ok, res, msg = pcall(e.Open)
        if not ok then return false, e.label .. ' could not be opened.' end
        if res == false then return false, str(msg) or (e.label .. ' cannot be opened now.') end
        return true
    end
    if e.state == 'disabled' then return false, e.label .. ' is disabled.' end
    local m = M.byId[id]
    if not m and e.state == 'loadable' then
        local _, pick = addons()
        local load = pick('LoadAddOn')
        local ok, loaded, reason = false, nil, nil
        if type(load) == 'function' then ok, loaded, reason = pcall(load, e.addon) end
        M.Invalidate()
        m = M.byId[id]
        if not m then
            local why = ok and str(reason) and (' (' .. tostring(reason):lower():gsub('_', ' ') .. ')') or ''
            return false, e.label .. ' could not be loaded' .. why .. '.'
        end
        e = M.Shortcut(id) or e
    end
    if not m then return false, e.label .. ' is not loaded.' end
    local sc = type(m.shortcut) == 'table' and m.shortcut or {}
    local open = type(sc.Open) == 'function' and sc.Open or function() return API.Open(id) end
    local ok, res, msg = pcall(open)
    if not ok then
        if type(geterrorhandler) == 'function' then pcall(geterrorhandler(), res) end
        return false, e.label .. ' could not be opened.'
    end
    if res == false then return false, str(msg) or (e.label .. ' cannot be opened now.') end
    return true
end

-- An addon of the list loading changes what is available; any other addon changes nothing.
local watch = CreateFrame and CreateFrame('Frame') or nil
if watch then
    watch:RegisterEvent('ADDON_LOADED')
    watch:RegisterEvent('PLAYER_LOGIN')
    watch:SetScript('OnEvent', function(_, event, name)
        if event == 'ADDON_LOADED' then
            if not M.scanned then return end
            local known = false
            for _, e in pairs(M.installed or {}) do if e.addon == name then known = true end end
            if not known then return end
        end
        M.Invalidate()
        if ns.SessionHUD and ns.SessionHUD.ShortcutsChanged then ns.SessionHUD:ShortcutsChanged() end
    end)
end
