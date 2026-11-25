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
local M = {list = {}, byId = {}}
ns.Modules = M

local API = type(_G.NgcFarmAPI) == 'table' and _G.NgcFarmAPI or {}
_G.NgcFarmAPI = API
API.VERSION = 2

function M.List()
    local out = {}
    for _, m in ipairs(M.list) do out[#out + 1] = m end
    table.sort(out, function(a, b) return a.name < b.name end)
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
    M.list[#M.list + 1] = m
    M.byId[m.id] = m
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
