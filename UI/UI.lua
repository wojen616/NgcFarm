local addon, ns = ...
local UI = {}
ns.UI = UI
local panel, launcher
local tooltip
local button      -- defined below (flat button); used by the item rows above it
-- 2.0 look (EllesmereUI-like): dark neutral panels, warm accent, flat controls.
local gold={.85,.63,.42}                                   -- accent (headings, active items)
local THEME={bg={.055,.055,.06,.97},side={.075,.075,.08,1},card={.11,.11,.12,1},line={.2,.2,.22,1},
    control={.13,.13,.14,1},controlEdge={.27,.27,.29,1},text={.92,.92,.92},dim={.58,.58,.6},accent=gold}
local WHITE='Interface\\Buttons\\WHITE8X8'
local MEDIA='Interface\\AddOns\\'..(addon or 'NgcFarm')..'\\Media\\'
UI.THEME=THEME
-- Optional widget methods (missing on some clients and in tests).
local function try(obj,method,...)
    local fn=obj and obj[method]
    if type(fn)=='function' then return fn(obj,...) end
end
local function skin(f,bg,edge)
    try(f,'SetBackdrop',{bgFile=WHITE,edgeFile=WHITE,edgeSize=1})
    try(f,'SetBackdropColor',bg[1],bg[2],bg[3],bg[4] or 1)
    try(f,'SetBackdropBorderColor',edge[1],edge[2],edge[3],edge[4] or 1)
end
UI.Skin=skin
local function money(value)
    if value==nil then return '—' end
    return ns.Coins(value) or '—'
end
local function label(parent,text,x,y,width,size)
    local f=parent:CreateFontString(nil,'OVERLAY','GameFontNormal')
    f:SetPoint('TOPLEFT',x,y);f:SetWidth(width);f:SetJustifyH('LEFT');f:SetJustifyV('TOP')
    f:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF',size or 14)
    f:SetTextColor(THEME.text[1],THEME.text[2],THEME.text[3])
    f:SetText(text);return f
end

local function place(widget,x,y)
    widget:ClearAllPoints();widget:SetPoint('TOPLEFT',x,-y)
end

-- Measure wrapping in the client rather than padding with spaces or fixed lines.
local function flow(font,text,x,y)
    place(font,x,y);font:SetText(text);font:SetHeight(0)
    local height=font:GetStringHeight()
    font:SetHeight(height+2)
    return y+height+2
end

local function strip(parent,width,height)
    local f=CreateFrame('Frame',nil,parent);f:SetSize(width,height)
    local bg=f:CreateTexture(nil,'BACKGROUND');bg:SetAllPoints();bg:SetColorTexture(.12,.12,.13,.95)
    return f
end

-- 3.1: short tooltips, one per place in an item row (no wall of text):
--   icon       the item's name + "Click for Wowhead Forever link." (Media.lua)
--   name       the game's own item tooltip
--   My drop    the sample it comes from (Recorder.MyDropTip)
--   prices     where the price comes from and how old it is
--   pieces     only when the number is an estimate
local function hoverFrame(parent)
    local h=CreateFrame('Frame',nil,parent);try(h,'EnableMouse',true)
    h:SetScript('OnLeave',function() UI.tooltipCell=nil;GameTooltip:Hide() end)
    return h
end
local function sizeOver(h,fs,height,minWidth,maxWidth)
    local w=try(fs,'GetStringWidth')
    if type(w)~='number' or w<=0 then w=#(tostring(fs:GetText() or ''))*7 end
    h:SetSize(math.max(minWidth or 20,math.min(maxWidth or 400,w+4)),height)
end
local function pieceText(n)
    n=n or 0
    if n%1==0 then return tostring(n) end
    return '~'..tostring(math.floor(n+.5))
end
UI.PieceText=pieceText

function UI.ItemNameTip(owner,d)
    if not (d and d.item) then return end
    GameTooltip:SetOwner(owner,'ANCHOR_RIGHT')
    local ok=type(GameTooltip.SetItemByID)=='function' and pcall(GameTooltip.SetItemByID,GameTooltip,d.item.id)
    if not ok then GameTooltip:SetText(d.item.name) end
    GameTooltip:Show()
end
-- Where a price comes from (AH or vendor column); nil without one.
function UI.PriceTip(d,which)
    local q=d and d.quote
    if which=='auction' then
        local m=q and q.marketMeta
        if not (q and q.auctionNet) then return nil end
        local lines={type(m)=='table' and m.source or 'AH price'}
        if type(m)=='table' and m.days then lines[#lines+1]=string.format('%d day%s old',m.days,m.days==1 and '' or 's')
        elseif type(m)=='table' and m.age then lines[#lines+1]=string.format('Updated %.1f h ago',m.age/3600) end
        lines[#lines+1]='Estimated value.'
        if d.stale then lines[#lines+1]={'Outdated price.',warn=true} end
        return 'AH price',lines
    end
    local m=q and q.vendorMeta
    if not (q and q.vendorUnit) then return nil end
    return 'Vendor price',{type(m)=='table' and m.source or 'Vendor'}
end
function UI.DropTip(owner,d)
    local title,lines=ns.Recorder.MyDropTip(d and d.drop)
    tooltip(owner,title,lines)
end

-- 3.5: item categories of the loot list. The class comes from the game (class id to group by, its
-- localized name to show); no lists of item ids. An item whose data has not loaded yet stands in
-- Other until it arrives (Media.OnItemLoaded below redraws the window). Known classes are cached.
UI.OTHER_KEY,UI.OTHER='other','Other'
local itemClass,classNames={},{}
-- 3.9: XP on farm cards only below max level (ns.Leveling.ShowXPStats, the one check).
local function xpShown()
    local L=ns.Leveling
    return not (L and L.ShowXPStats and not L.ShowXPStats())
end
local function pcalled(fn,...)
    if type(fn)~='function' then return nil end
    return {pcall(fn,...)}
end
local function publicValue(v)
    return v~=nil and not (type(issecretvalue)=='function' and issecretvalue(v))
end
local function className(classID,fallback)
    if classNames[classID] then return classNames[classID] end
    local r=pcalled(C_Item and C_Item.GetItemClassInfo,classID)
    local n=r and r[1] and r[2]
    if type(n)~='string' or n=='' or not publicValue(n) then r=pcalled(_G.GetItemClassInfo,classID);n=r and r[1] and r[2] end
    if type(n)~='string' or n=='' or not publicValue(n) then n=type(fallback)=='string' and fallback~='' and publicValue(fallback) and fallback or nil end
    if n then classNames[classID]=n end
    return n
end
-- classKey, name: the item's class id and its name, or UI.OTHER_KEY / 'Other' (data asked for).
function UI.ItemCategory(id)
    id=tonumber(id)
    if not id then return UI.OTHER_KEY,UI.OTHER end
    local cid=itemClass[id]
    if cid then return cid,className(cid) or UI.OTHER end
    local typeName
    local r=pcalled(C_Item and C_Item.GetItemInfoInstant or _G.GetItemInfoInstant,id)   -- id, type, subtype, equipLoc, icon, classID
    if r and r[1] and r[2] and type(r[7])=='number' and publicValue(r[7]) then cid,typeName=r[7],r[3] end
    if not cid then
        r=pcalled(C_Item and C_Item.GetItemInfo or _G.GetItemInfo,id)                    -- ..., [6] type, ..., [12] classID
        if r and r[1] and r[2] and type(r[13])=='number' and publicValue(r[13]) then cid,typeName=r[13],r[7] end
    end
    local name=cid and className(cid,typeName)
    if not name then
        if ns.Media and ns.Media.RequestItem then ns.Media.RequestItem(id) end
        return UI.OTHER_KEY,UI.OTHER
    end
    itemClass[id]=cid
    return cid,name
end
-- Folded groups, per farm: NgcFarmDB.lootGroups[farmID][classKey] = true; open by default. A
-- list without a farm keeps its folds for this login only. Only the view: the farm's values,
-- Total and gold/h still count every item.
local looseFolds={}
local function foldStore(farmID,make)
    if farmID==nil then return looseFolds end
    if type(NgcFarmDB)~='table' then return looseFolds end
    local all=NgcFarmDB.lootGroups
    if type(all)~='table' then if not make then return nil end;all={};NgcFarmDB.lootGroups=all end
    local t=all[tostring(farmID)]
    if type(t)~='table' then if not make then return nil end;t={};all[tostring(farmID)]=t end
    return t
end
function UI.LootFolded(farmID,key)
    local t=foldStore(farmID)
    return t~=nil and t[tostring(key)]==true
end
function UI.ToggleLootGroup(farmID,key)
    local t=foldStore(farmID,true)
    key=tostring(key)
    if t[key] then t[key]=nil else t[key]=true end
    if farmID~=nil and next(t)==nil and type(NgcFarmDB)=='table' and type(NgcFarmDB.lootGroups)=='table' then
        NgcFarmDB.lootGroups[tostring(farmID)]=nil
    end
    return t[key]==true
end
function UI.ForgetLootGroups(farmID)
    if farmID~=nil and type(NgcFarmDB)=='table' and type(NgcFarmDB.lootGroups)=='table' then NgcFarmDB.lootGroups[tostring(farmID)]=nil end
end
-- The groups of a list, stable order (class id, Other last), the list's own order inside each:
-- {key, name, items, count (different items), value (known values), missing (items without one), folded}.
function UI.LootGroups(details,farmID)
    local groups,byKey={},{}
    for _,d in ipairs(details or {}) do
        local key,name=UI.ItemCategory(d.item and d.item.id)
        local g=byKey[key]
        if not g then g={key=key,name=name,items={},value=0,missing=0};byKey[key]=g;groups[#groups+1]=g end
        g.items[#g.items+1]=d
        if d.value then g.value=g.value+d.value else g.missing=g.missing+1 end
    end
    local other=UI.OTHER_KEY
    table.sort(groups,function(a,b)
        if (a.key==other)~=(b.key==other) then return b.key==other end
        if a.key==other then return false end
        return a.key<b.key
    end)
    for _,g in ipairs(groups) do
        g.count=#g.items
        if g.missing==g.count then g.value=nil end
        g.folded=UI.LootFolded(farmID,g.key)
    end
    return groups
end
UI.LOOT_HEADER_H=26
local function paintArrow(h,g)
    try(h.arrow,'SetTexture',MEDIA..(g.folded and 'expand.tga' or 'collapse.tga'))
    try(h.arrow,'SetVertexColor',gold[1],gold[2],gold[3],.9)
end
local function headerTip(h)
    local g=h.info
    if not g then return end
    local lines={g.folded and 'Click to expand.' or 'Click to collapse.'}
    if g.missing>0 then lines[2]={string.format('No price for %d item%s: the value is incomplete (*).',g.missing,g.missing==1 and '' or 's'),warn=true} end
    tooltip(h,string.format('%s (%d)',g.name,g.count),lines)
end
-- 3.5.1: a header click changes the view only. The fold of this farm's category flips (saved), the
-- rows already painted are hidden / shown, the arrow and the tooltip follow, the rows and buttons
-- below move and the scroll range follows. Nothing is priced, evaluated or rebuilt here.
-- (3.5.0 named this handler like the data toggle UI.ToggleLootGroup: the method replaced that
-- function and called itself without end, so a click froze the game and folded nothing.)
function UI.OnLootHeaderClick(h)
    local g,group=h.info,h.group
    if not (g and group and g.key~=nil) then return end
    g.folded=UI.ToggleLootGroup(h.farmID,g.key)
    paintArrow(h,g)
    UI:LayoutLoot(group)
    if try(GameTooltip,'IsOwned',h) then headerTip(h) end
end
-- Positions only, from the groups and rows the last fill painted: headers, the rows of open groups,
-- the empty line, the list's height; then group.onResize (the farm page moves its buttons below
-- and sets the scroll range). Returns the list's height.
function UI:LayoutLoot(group)
    local offset=group.listTop or 59
    for i,g in ipairs(group.groups or {}) do
        local h=group.headers[i]
        if h then place(h,0,offset) end
        offset=offset+UI.LOOT_HEADER_H+2
        for _,cell in ipairs(g.cells or {}) do
            if g.folded then cell:Hide()
            else cell:Show();place(cell,0,offset);offset=offset+UI.LOOT_ROW_H end
        end
        if not g.folded and #(g.cells or {})>0 then offset=offset+2 end
    end
    if group.emptyShown then
        place(group.empty,8,offset+8)
        offset=offset+(group.emptyHeight or 0)+16
    end
    group:SetHeight(offset)
    if group.onResize then group.onResize(group,offset) end
    return offset
end
local function lootHeader(group)
    local h=CreateFrame('Button',nil,group);h:SetSize(638,UI.LOOT_HEADER_H)
    h.bg=h:CreateTexture(nil,'BACKGROUND');h.bg:SetAllPoints();h.bg:SetColorTexture(1,1,1,.06)
    h:SetHighlightTexture(WHITE);do local hl=try(h,'GetHighlightTexture');if hl then try(hl,'SetVertexColor',1,1,1,.05) end end
    h.arrow=h:CreateTexture(nil,'ARTWORK');h.arrow:SetSize(12,12);h.arrow:SetPoint('LEFT',10,0)
    h.name=label(h,'',28,-6,400,14);try(h.name,'SetWordWrap',false);try(h.name,'SetMaxLines',1)
    h.value=label(h,'',510,-6,96,14);h.value:SetJustifyH('RIGHT');try(h.value,'SetWordWrap',false)
    h.group=group
    h:SetScript('OnClick',function(self) UI.tooltipCell=nil;UI.OnLootHeaderClick(self) end)
    h:SetScript('OnEnter',headerTip)
    h:SetScript('OnLeave',function() GameTooltip:Hide() end)
    return h
end
-- Every field is set again: a reused header never keeps another group's state.
local function paintHeader(h,g,farmID)
    h.info,h.groupKey,h.farmID=g,g.key,farmID
    h:Show();paintArrow(h,g)
    h.name:SetText(string.format('%s  |cff8f8f94%d|r',g.name,g.count));h.name:SetTextColor(gold[1],gold[2],gold[3])
    -- the group's value under the Value column (right edge as the items' values)
    h.value:SetWidth(farmID and 96 or 120)
    h.value:SetText(money(g.value)..(g.missing>0 and ' |cffffc470*|r' or ''))
    h.value:SetTextColor(.55,.85,.67)
    local w=try(h.value,'GetStringWidth')
    h.name:SetWidth(math.max(80,(farmID and 606 or 630)-28-((type(w)=='number' and w>0) and w or 96)-12))
end

-- The items a farm received: icon, name, "AH • My drop", pieces, prices and their value (what you
-- really looted). farmID: a red X on each item removes it from that farm's list for good;
-- emptyText: shown when no item is listed. sample: {text=, title=, lines=} a short line under the
-- title with its own tooltip. Rows are reused: every refill sets the picture, texts, ids and
-- callbacks of the row again (nothing of the item shown before stays).
UI.LOOT_ROW_H,UI.ITEM_ICON=52,30
function UI:FillGroup(group,details,total,y,farmID,emptyText,sample)
    group:Show();place(group,0,y)
    local top=0
    if sample and group.sample then
        group.sample:Show();group.sample:SetText(sample.text);place(group.sample,0,25)
        local w=try(group.sample,'GetStringWidth')
        group.sampleHover:SetSize(math.min(638,math.max(40,(type(w)=='number' and w or 300)+4)),16)
        group.sampleHover.title,group.sampleHover.lines=sample.title,sample.lines
        group.sampleHover:Show();top=20
    elseif group.sample then group.sample:Hide();group.sampleHover:Hide() end
    if group.columns then place(group.columns,0,29+top) end
    group.total:SetText(money(total))
    local count=0
    -- 3.5: a header per item category (only those with items) and a painted row for every item,
    -- folded groups too (hidden): a header click then only lays the list out again (LayoutLoot).
    group.onResize=nil                       -- set again by the page that shows this list
    group.y0,group.listTop=y,59+top
    group.headers=group.headers or {}
    group.otherIDs={}
    local heads,stripe=0,0
    local lootGroups=UI.LootGroups(details,farmID)
    group.groups=lootGroups
    for _,g in ipairs(lootGroups) do
      if g.key==UI.OTHER_KEY then for _,d in ipairs(g.items) do group.otherIDs[d.item.id]=true end end
      heads=heads+1
      local h=group.headers[heads]
      if not h then h=lootHeader(group);group.headers[heads]=h end
      paintHeader(h,g,farmID)
      g.cells={}
      stripe=0
      for _,d in ipairs(g.items) do
        count=count+1;stripe=stripe+1
        local cell=group.rows[count]
        if not cell then
            cell=CreateFrame('Button',nil,group);cell:SetWidth(638)
            local bg=cell:CreateTexture(nil,'BACKGROUND');bg:SetAllPoints();cell.bg=bg
            cell:SetHighlightTexture(WHITE);do local hl=try(cell,'GetHighlightTexture');if hl then try(hl,'SetVertexColor',1,1,1,.05) end end
            cell.icon=ns.Media.Button(cell,UI.ITEM_ICON);place(cell.icon,8,(UI.LOOT_ROW_H-UI.ITEM_ICON)/2)
            cell.name=label(cell,'',46,-8,160,14);try(cell.name,'SetWordWrap',false);try(cell.name,'SetMaxLines',1)
            cell.route=label(cell,'',46,-28,120,12);try(cell.route,'SetWordWrap',false)
            cell.drop=label(cell,'',46,-28,420,12);try(cell.drop,'SetWordWrap',false)
            cell.rate=label(cell,'',212,-8,72,14)
            cell.vendor=label(cell,'',290,-8,104,14);cell.vendor:SetJustifyH('RIGHT')
            cell.ah=label(cell,'',400,-8,104,14);cell.ah:SetJustifyH('RIGHT')
            cell.value=label(cell,'',510,-8,120,14);cell.value:SetJustifyH('RIGHT')
            -- Hover places: the name (game tooltip), My drop, the two prices, estimated pieces.
            cell.nameHover=hoverFrame(cell);place(cell.nameHover,46,6);cell.nameHover:SetSize(160,18)
            cell.nameHover:SetScript('OnEnter',function(self) UI.tooltipCell=nil;UI.ItemNameTip(self,cell.data) end)
            cell.dropHover=hoverFrame(cell)
            cell.dropHover:SetScript('OnEnter',function(self) UI.tooltipCell=nil;if cell.data then UI.DropTip(self,cell.data) end end)
            local function priceHover(x,which)
                local h=hoverFrame(cell);place(h,x,4);h:SetSize(108,22)
                h:SetScript('OnEnter',function(self)
                    UI.tooltipCell=nil
                    local title,lines=UI.PriceTip(cell.data,which)
                    if title then tooltip(self,title,lines) end
                end)
                return h
            end
            cell.vendorHover=priceHover(288,'vendor');cell.ahHover=priceHover(398,'auction')
            cell.piecesHover=hoverFrame(cell);place(cell.piecesHover,210,4);cell.piecesHover:SetSize(76,22)
            cell.piecesHover:SetScript('OnEnter',function(self)
                UI.tooltipCell=nil
                tooltip(self,'Pieces',{'Not a whole number: an older version estimated part of this count.'})
            end)
            -- Red X = remove the item from this farm's list for good (own tooltip and click).
            cell.remove=button(cell,'|cffff4d4dX|r',612,-6,20,function(self)
                if self.farmID and self.itemID then UI:ExcludeItem(self.farmID,self.itemID) end
            end)
            cell.remove:SetHeight(20);cell.remove:Hide()
            cell.remove:SetScript('OnEnter',function(self)
                UI.tooltipCell=nil
                tooltip(self,'Remove',{'Remove permanently from this farm.'})
            end)
            cell.remove:SetScript('OnLeave',function() GameTooltip:Hide() end)
            group.rows[count]=cell
        end
        cell.data=d;g.cells[#g.cells+1]=cell
        cell.bg:SetColorTexture(.12,.12,.13,stripe%2==1 and .7 or .3)
        ns.Media.SetItem(cell.icon,d.item.id,d.item.name)
        cell.name:SetText(d.item.name)
        local color=ITEM_QUALITY_COLORS and d.item.quality and d.item.quality>=2 and ITEM_QUALITY_COLORS[d.item.quality]
        if color then cell.name:SetTextColor(color.r,color.g,color.b) else cell.name:SetTextColor(THEME.text[1],THEME.text[2],THEME.text[3]) end
        cell.route:SetText(d.price==nil and '|cffffa18aNo price|r' or
            ((d.route=='auction' and '|cff8bd5abAH|r' or '|cffd9a06bVendor|r')..(d.stale and ' |cffffc470outdated|r' or '')))
        -- My drop: the same place in every row (a result or "—").
        local info=d.drop
        if info then
            local w=try(cell.route,'GetStringWidth')
            if type(w)~='number' or w<=0 then w=#(cell.route:GetText() or '')*6 end
            place(cell.drop,46+math.min(w,118),28)
            cell.drop:SetText('  •  '..(info.obs and (info.small and '|cff9a9aa0' or '|cff8bd5ab') or '|cff8f8f94')..info.short..'|r')
            cell.drop:Show();cell.dropHover:Show()
            place(cell.dropHover,46+math.min(w,118),26);sizeOver(cell.dropHover,cell.drop,18,40,420)
        else cell.drop:Hide();cell.dropHover:Hide() end
        local n=d.count or 0
        cell.rate:SetText(pieceText(n))
        if n%1~=0 then cell.piecesHover:Show() else cell.piecesHover:Hide() end
        cell.vendor:SetText(money(d.quote and d.quote.vendorUnit))
        cell.ah:SetText(d.item.quality==0 and '—' or money(d.quote and d.quote.auctionNet))
        cell.value:SetText(money(d.value))
        cell.value:SetTextColor(.55,.85,.67)
        if farmID then cell.remove:Show();cell.remove.farmID,cell.remove.itemID=farmID,d.item.id;cell.value:SetWidth(96)
        else cell.remove:Hide();cell.remove.farmID,cell.remove.itemID=nil,nil;cell.value:SetWidth(120) end
        cell.vendor:SetTextColor(.6,.6,.62);cell.ah:SetTextColor(.6,.6,.62)
        if d.price~=nil then
            (d.route=='auction' and cell.ah or cell.vendor):SetTextColor(1,.85,.53)
        end
        cell:SetHeight(UI.LOOT_ROW_H)
      end
    end
    for i=heads+1,#group.headers do
        local h=group.headers[i];h:Hide();h.info,h.groupKey,h.farmID=nil,nil,nil
    end
    for i=count+1,#group.rows do
        local r=group.rows[i]
        r:Hide();r.data=nil;ns.Media.Clear(r.icon)
        if r.remove then r.remove.farmID,r.remove.itemID=nil,nil end
    end
    if #details==0 and emptyText then
        group.empty:Show();group.empty:SetText(emptyText)
        group.emptyShown,group.emptyHeight=true,group.empty:GetStringHeight()
    else group.empty:Hide();group.emptyShown=false end
    local offset=self:LayoutLoot(group)
    return y+offset+18
end

-- An item's data arrived: its name in the rows that show it (the icon redraws itself).
function UI.ItemLoaded(id)
    local group=panel and panel.groups and panel.groups.loot
    if not group then return end
    -- An item waiting in Other: its class is known now, the next refresh moves it to its group.
    if group.otherIDs and group.otherIDs[id] and group:IsShown() then
        local key=UI.ItemCategory(id)
        if key~=UI.OTHER_KEY then UI.dirty=true end
    end
    local info=C_Item and C_Item.GetItemInfo or GetItemInfo
    for _,cell in ipairs(group.rows) do
        if cell.data and cell.data.item.id==id then          -- rows of folded groups too
            local ok,name=pcall(info,id)
            if ok and type(name)=='string' and name~='' and not (type(issecretvalue)=='function' and issecretvalue(name)) then
                cell.data.item.name=name;cell.name:SetText(name);cell.icon.name=name
            end
        end
    end
end
if ns.Media then ns.Media.OnItemLoaded(UI.ItemLoaded) end

-- X on a saved farm: removed for good and saved at once, every open view redraws, the scroll
-- position stays (only clamped when the page got shorter).
function UI:ExcludeItem(farmID,itemID)
    local scroll=panel and panel.scroll and panel.scroll:GetVerticalScroll() or 0
    UI.tooltipCell=nil;GameTooltip:Hide()
    local ok=ns.Recorder and ns.Recorder.SetExcluded(farmID,itemID)
    if not ok then return false end
    if panel and panel.scroll then                      -- (SetExcluded has redrawn the window)
        local max=math.max(0,(panel.content:GetHeight() or 0)-(panel.scroll:GetHeight() or 0))
        panel.scroll:SetVerticalScroll(math.min(scroll,max))
    end
    return true
end
-- Flat button: dark fill, thin edge, soft highlight.
function button(parent,text,x,y,w,fn)
    local b=CreateFrame('Button',nil,parent,'BackdropTemplate')
    b:SetPoint('TOPLEFT',x,y);b:SetSize(w,25)
    skin(b,THEME.control,THEME.controlEdge)
    if type(b.CreateFontString)=='function' and type(b.SetFontString)=='function' then
        local fs=b:CreateFontString(nil,'OVERLAY','GameFontHighlight')
        fs:SetPoint('CENTER');try(fs,'SetFont',STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF',12)
        b:SetFontString(fs)
    end
    -- Normal font too: otherwise a button that starts disabled stays grey once enabled.
    try(b,'SetNormalFontObject','GameFontHighlight');try(b,'SetHighlightFontObject','GameFontHighlight')
    try(b,'SetDisabledFontObject','GameFontDisable')
    b:SetHighlightTexture(WHITE)
    local hl=try(b,'GetHighlightTexture');if hl then try(hl,'SetVertexColor',1,1,1,.07) end
    b:SetText(text);b:SetScript('OnClick',fn);return b
end
local function edit(parent,x,y,width)
    local e=CreateFrame('EditBox',nil,parent,'BackdropTemplate')
    skin(e,{.08,.08,.09,1},THEME.controlEdge)
    try(e,'SetFontObject','ChatFontNormal');try(e,'SetTextInsets',7,7,0,0);try(e,'SetJustifyH','CENTER')
    e:SetSize(width,23);e:SetPoint('TOPLEFT',x,y);e:SetAutoFocus(false);e:SetNumeric(true);e:SetMaxLetters(4)
    e:SetScript('OnEscapePressed',function(self) self:ClearFocus() end)
    e:SetScript('OnEnterPressed',function(self) self:ClearFocus();UI:Refresh() end)
    return e
end
-- Toggle switch (EllesmereUI style): a pill track with a round knob.
local function toggle(parent,x,y)
    local c=CreateFrame('CheckButton',nil,parent);c:SetPoint('TOPLEFT',x,y);c:SetSize(38,20)
    local track=c:CreateTexture(nil,'BACKGROUND');track:SetAllPoints();try(track,'SetTexture',MEDIA..'pill.tga')
    local knob=c:CreateTexture(nil,'ARTWORK');knob:SetSize(14,14);try(knob,'SetTexture',MEDIA..'knob.tga')
    c.track,c.knob=track,knob
    local function paint(self)
        local on=self:GetChecked() and true or false
        if on then try(track,'SetVertexColor',gold[1],gold[2],gold[3],1) else try(track,'SetVertexColor',.25,.25,.27,1) end
        try(knob,'SetVertexColor',1,1,1,1)
        knob:ClearAllPoints();knob:SetPoint('CENTER',c,on and 'RIGHT' or 'LEFT',on and -10 or 10,0)
    end
    local base=c.SetChecked
    c.SetChecked=function(self,v) base(self,v);paint(self) end
    c.Paint=paint
    paint(c)
    return c
end
UI.Toggle=toggle

-- Flat slider (same look as Window Scale): thin track, round accent thumb.
local function slider(parent,x,y,width,minValue,maxValue,step)
    local sl=CreateFrame('Slider',nil,parent,'BackdropTemplate')
    sl:SetPoint('TOPLEFT',x,y);sl:SetSize(width,8)
    skin(sl,{.2,.2,.22,1},{.2,.2,.22,1})
    try(sl,'SetOrientation','HORIZONTAL');try(sl,'SetMinMaxValues',minValue,maxValue)
    try(sl,'SetValueStep',step);try(sl,'SetObeyStepOnDrag',true)
    try(sl,'SetThumbTexture',MEDIA..'knob.tga')
    local thumb=try(sl,'GetThumbTexture');if thumb then try(thumb,'SetSize',14,14);try(thumb,'SetVertexColor',gold[1],gold[2],gold[3],1) end
    -- Setting the value from code must not count as a change by the player.
    function sl:SetValueQuiet(v) self.quiet=true;try(self,'SetValue',v);self.quiet=false end
    return sl
end
UI.Slider=slider

-- Title + short lines. A line {text, warn=true} is a warning, {text, note=true} grey; 3.10: a line
-- {text, more=true} only while Shift is held (one grey "Shift: details" line otherwise).
UI.TIP_TEXT,UI.TIP_WARN,UI.TIP_NOTE={1,1,1},{1,.77,.44},{.7,.7,.72}
tooltip = function(self,title,lines)
    GameTooltip:SetOwner(self,'ANCHOR_RIGHT');GameTooltip:SetText(title)
    local shift=type(IsShiftKeyDown)=='function' and IsShiftKeyDown() and true or false
    local hidden=false
    for _,line in ipairs(lines) do
        local text,color=line,UI.TIP_TEXT
        if type(line)=='table' then text,color=line[1],line.warn and UI.TIP_WARN or line.note and UI.TIP_NOTE or UI.TIP_TEXT end
        if type(line)=='table' and line.more and not shift then hidden=true
        else GameTooltip:AddLine(text,color[1],color[2],color[3],true) end
    end
    if hidden then GameTooltip:AddLine('Shift: details',UI.TIP_NOTE[1],UI.TIP_NOTE[2],UI.TIP_NOTE[3]) end
    ns.lastTip=hidden and {self,function() tooltip(self,title,lines) end} or nil
    GameTooltip:Show()
end
UI.Tooltip=function(...) return tooltip(...) end

local function ago(seconds)
    if seconds < 3600 then return math.floor(seconds / 60) .. ' min ago' end
    if seconds < 172800 then return string.format('%.0f h ago', seconds / 3600) end
    return string.format('%.0f days ago', seconds / 86400)
end
local function stamp(t)
    return type(date) == 'function' and date('%d.%m %H:%M', t) or tostring(t)
end

-- One line telling whether the AH prices are fresh enough or a new scan is due.
function UI:DataStatusText()
    local d = ns.Prices.DataStatus()
    if d.source == 'tsm' then
        local name='AH prices (TSM '..(ns.Prices.TSM_PRICE_NAMES[d.key] or d.key or '?')..')'
        if d.unavailable then return '|cffff8a7a'..name..': TradeSkillMaster not loaded — enable it or pick another source in Settings.|r' end
        if (d.tracked or 0)==0 then return '|cff8f8f94'..name..': no looted items to price yet.|r' end
        if (d.priced or 0)==0 then return '|cffff8a7a'..name..': no prices for your looted items — sync the TSM app (TSM_AppHelper).|r' end
        if not d.age then return '|cffffd27a'..name..': '..d.priced..'/'..d.tracked..' looted items priced (data age unknown)|r' end
        local color,advice='|cff8bd5ab',''
        if d.age>=172800 then color,advice='|cffff8a7a',' — outdated, sync the TSM app'
        elseif d.age>=43200 then color,advice='|cffffd27a',' — consider syncing the TSM app' end
        return color..name..': app data '..ago(d.age)..advice..' ('..d.priced..'/'..d.tracked..' looted items priced)|r'
    end
    if d.source == 'auctionator' then
        if d.unavailable then return '|cffff8a7aAH prices (Auctionator): addon not loaded — enable it or pick Blackthornes TS in Settings.|r' end
        if (d.tracked or 0)==0 then return '|cff8f8f94AH prices (Auctionator): no looted items to price yet.|r' end
        if not d.days then return '|cffff8a7aAH prices (Auctionator): none for your looted items — run a scan in Auctionator.|r' end
        local color, when = '|cff8bd5ab', 'scanned today'
        if d.days >= 2 then color, when = '|cffff8a7a', d.days..' days old — outdated, scan the AH'
        elseif d.days >= 1 then color, when = '|cffffd27a', '1 day old — consider a new AH scan' end
        return color..'AH prices (Auctionator): newest '..when..' ('..d.priced..'/'..d.tracked..' looted items priced)|r'
    end
    if not d.realm then return '|cffff8a7aAH prices: realm/faction unavailable.|r' end
    if not d.newest or not d.age then
        return '|cffff8a7aAH prices: none for '..d.realm..' — scan the Auction House with Blackthornes TS.|r'
    end
    local color, advice = '|cff8bd5ab', ''
    if d.age >= 172800 then color, advice = '|cffff8a7a', ' — outdated, scan the AH'
    elseif d.age >= 43200 then color, advice = '|cffffd27a', ' — consider a new AH scan' end
    return color..'AH prices: '..stamp(d.newest)..' ('..ago(d.age)..', '..(d.source == 'live' and 'live Blackthornes scan' or 'imported snapshot')..')'..advice..'|r'
end

local function duration(seconds)
    seconds = math.floor((seconds or 0) + .5)
    return string.format('%d:%02d', math.floor(seconds / 3600), math.floor(seconds / 60) % 60)
end
local function thousands(value)
    local text = tostring(math.floor((value or 0) + .5))
    return (text:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', ''))
end

-- History tab: summary of all saved sessions and one row per session.
function UI:RefreshHistory()
    local h = panel and panel.history
    if not h or not h:IsShown() or not ns.History then return end
    local sum = ns.History.Summary()
    h.summary:SetText(sum.count == 0 and 'No saved sessions yet.'
        or string.format('Sessions: %d   •   Time: %s h   •   Value: %s (coins %s)   •   Average: %s/h   •   Best: %s/h   •   XP: %s (%s/h)',
            sum.count, duration(sum.seconds), money(sum.total), money(sum.coins), money(sum.perHour), money(sum.best), thousands(sum.xp), thousands(sum.xpPerHour)))
    -- View switch (Sessions / Chart / Farms).
    local view = h.view or 'list'
    for key, b in pairs(h.views or {}) do b:SetText((key == view and '|cffd9a06b' or '|cffd0d0d0') .. ({list = 'Sessions', chart = 'Chart', farms = 'Farms'})[key] .. '|r') end
    local listView = view == 'list'
    for _, w in ipairs({h.columns, h.scroll, h.merge, h.clear}) do if w then if listView then w:Show() else w:Hide() end end end
    if h.chart then if view == 'chart' then h.chart:Show(); self:DrawHistoryChart() else h.chart:Hide() end end
    if h.farms then if view == 'farms' then h.farms:Show(); self:FillHistoryFarms() else h.farms:Hide() end end
    if not listView then return end
    local list = ns.History.List()
    for i, e in ipairs(list) do
        local r = h.rows[i]
        if not r then
            r = CreateFrame('Frame', nil, h.content); r:SetSize(960, 30)
            local bg = r:CreateTexture(nil, 'BACKGROUND'); bg:SetAllPoints(); bg:SetColorTexture(.12, .12, .13, i % 2 == 1 and .7 or .3)
            r.pick = CreateFrame('CheckButton', nil, r, 'UICheckButtonTemplate')
            r.pick:SetPoint('TOPLEFT', 4, -3); r.pick:SetSize(24, 24)
            r.pick:SetScript('OnClick', function(self)
                if self.entryID then h.selected[self.entryID] = self:GetChecked() and true or nil end
                UI:RefreshHistory()
            end)
            r.date = label(r, '', 34, -8, 110, 13)
            r.time = label(r, '', 148, -8, 56, 13)
            r.place = label(r, '', 208, -8, 290, 13)
            r.value = label(r, '', 502, -8, 120, 13); r.value:SetJustifyH('RIGHT')
            r.rate = label(r, '', 628, -8, 110, 13); r.rate:SetJustifyH('RIGHT')
            r.xp = label(r, '', 744, -8, 140, 13); r.xp:SetJustifyH('RIGHT')
            r.delete = button(r, 'Delete', 900, -4, 52, nil); r.delete:SetHeight(22)
            r.delete:SetScript('OnClick', function(self)
                if self.entryID and ns.History.Remove(self.entryID) then UI:RefreshHistory() end
            end)
            r.delete:SetScript('OnEnter', function(self) tooltip(self, 'Delete this session', {'Removes this record from the history and the totals.'}) end)
            r.delete:SetScript('OnLeave', function() GameTooltip:Hide() end)
            r:EnableMouse(true)
            r:SetScript('OnEnter', function(self)
                local e = self.entry
                if not e then return end
                local lines = {'Total: ' .. money(e.total) .. ' (coins looted + loot value)'}
                if e.coins then
                    lines[#lines + 1] = 'Coins: ' .. money(e.coins) .. '  •  Loot: ' .. money(ns.History.ItemValue(e))
                else lines[#lines + 1] = 'Saved before 1.1.0: item value only, no coins apart.' end
                if (e.kills or 0) > 0 then
                    lines[#lines + 1] = string.format('Kills: %d (%.0f/h)', e.kills, e.kills * 3600 / math.max(e.seconds, 1))
                end
                lines[#lines + 1] = 'Vendor: ' .. money(e.vendor or 0) .. '  •  AH after cut: ' .. money(e.auction or 0)
                tooltip(self, 'Session', lines)
            end)
            r:SetScript('OnLeave', function() GameTooltip:Hide() end)
            h.rows[i] = r
        end
        r:SetPoint('TOPLEFT', 0, -(i - 1) * 32); r:Show()
        r.date:SetText(type(date) == 'function' and date('%d.%m.%Y %H:%M', e.started) or tostring(e.started))
        r.time:SetText(duration(e.seconds))
        local place = e.spot or e.zone or '—'
        if e.spot and e.zone then place = place .. '  •  ' .. e.zone end
        if (e.merged or 0) > 1 then place = place .. '  |cff8f8f94(' .. e.merged .. ' merged)|r' end
        r.place:SetText(place)
        r.pick.entryID = e.id
        r.pick:SetChecked(h.selected[e.id] == true)
        r.value:SetText(money(e.total) .. ((e.unknown or 0) > 0 and ' *' or ''))
        r.value:SetTextColor(.62, .90, .72)
        r.rate:SetText(e.seconds > 0 and (money(e.total * 3600 / e.seconds) .. '/h') or '—')
        r.xp:SetText((e.xp or 0) > 0 and (thousands(e.xp) .. ' XP') or '—')
        r.delete.entryID = e.id
        r.entry = e
    end
    for i = #list + 1, #h.rows do h.rows[i]:Hide(); h.rows[i].delete.entryID = nil; h.rows[i].pick.entryID = nil end
    -- Drop selections of records that no longer exist, then update the merge controls.
    local present, picked = {}, 0
    for _, e in ipairs(list) do present[e.id] = true end
    for id in pairs(h.selected) do if present[id] then picked = picked + 1 else h.selected[id] = nil end end
    h.merge:SetText('Merge selected (' .. picked .. ')')
    h.merge:SetEnabled(picked >= 2)
    h.clear:SetEnabled(picked > 0)
    h.content:SetHeight(math.max(h.scroll:GetHeight(), #list * 32))
    if #list == 0 then h.empty:Show() else h.empty:Hide() end
end

-- TomTom waypoint button at the top right of the details (only with TomTom loaded), and
-- Activate left of it: the shown farm becomes the active farm.
function UI:ShowWaypoint(row)
    local tt=row~=nil and ns.MapOverlay and ns.MapOverlay.TomTom and ns.MapOverlay.TomTom()
    local farmThis=row~=nil and panel.farmThis~=nil
    local width=638-(tt and 128 or 0)-(farmThis and 128 or 0)
    panel.routeTitle:SetWidth(width)
    if tt then panel.waypoint:Show();place(panel.waypoint,520,0);panel.waypoint.row=row else panel.waypoint:Hide() end
    if farmThis then
        panel.farmThis:Show();place(panel.farmThis,tt and 392 or 520,0);panel.farmThis.row=row
        self:PaintFarmThis()
    elseif panel.farmThis then panel.farmThis:Hide() end
end

-- The farm of a list/detail row as Session.ActivateFarm takes it: {key = 'c<id>', name, npcs}.
function UI.FarmOf(row)
    if not row or not row.custom then return nil end
    local npcs={}
    for _,n in ipairs(row.custom.npcs or {}) do if type(n.id)=='number' and n.id>0 then npcs[#npcs+1]=n.id end end
    return {key='c'..row.custom.id,name=row.custom.name,npcs=npcs}
end

function UI:PaintFarmThis()
    local b=panel and panel.farmThis
    if not b or not b.row then return end
    local farm=UI.FarmOf(b.row)
    local active=ns.Session and ns.Session.ActiveFarm and ns.Session.ActiveFarm()
    local recording=ns.Recorder and ns.Recorder.IsRecording()
    b.active=active~=nil and farm~=nil and active.key==farm.key
    b:SetText(b.active and '|cffd9a06bActive farm|r' or 'Activate')
    if b.SetEnabled then b:SetEnabled(not recording and true or false) end
end

-- Activate: only this button makes a farm active (looking at a farm never does). The farm
-- already active: nothing changes (the session is not reset).
function UI:FarmThis(row)
    local farm=UI.FarmOf(row)
    if not farm or not ns.Session or not ns.Session.ActivateFarm then return false end
    local ok,how=ns.Session.ActivateFarm(farm)
    if how=='recording' and DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r: stop the recording first (Stop in the session window).')
    elseif ok and how=='started' then
        if ns.SessionHUD then ns.SessionHUD:SetVisible(true) end
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r: active farm: '..tostring(farm.name)..' (a new session; its kills and loot are added to this farm).') end
    end
    self:PaintFarmThis()
    if ns.SessionHUD then ns.SessionHUD:Refresh() end
    return ok,how
end

-- A small text window (export code to copy, or a box to paste a code into).
function UI:TextDialog(title,text,note,onAccept,acceptLabel)
    local d=panel.textDialog
    if not d then
        d=CreateFrame('Frame','NgcFarmTextDialog',UIParent,'BackdropTemplate')
        d:SetSize(560,170);d:SetPoint('CENTER',0,80);d:SetFrameStrata('FULLSCREEN_DIALOG');try(d,'SetToplevel',true)
        skin(d,{.055,.055,.06,.98},THEME.line)
        d:EnableMouse(true);d:SetMovable(true);d:RegisterForDrag('LeftButton')
        d:SetScript('OnDragStart',function(self) self:StartMoving() end);d:SetScript('OnDragStop',function(self) self:StopMovingOrSizing() end)
        local bar=d:CreateTexture(nil,'ARTWORK');bar:SetPoint('TOPLEFT',1,-1);bar:SetSize(558,2);bar:SetColorTexture(gold[1],gold[2],gold[3],1)
        d.title=label(d,'',16,-14,520,14);d.title:SetTextColor(unpack(gold))
        d.note=label(d,'',16,-38,528,12);d.note:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])
        local e=CreateFrame('EditBox',nil,d,'BackdropTemplate')
        skin(e,{.08,.08,.09,1},THEME.controlEdge)
        try(e,'SetFontObject','ChatFontNormal');try(e,'SetTextInsets',7,7,0,0)
        e:SetSize(528,26);e:SetPoint('TOPLEFT',16,-78);try(e,'SetAutoFocus',false);try(e,'SetMaxLetters',0)
        e:SetScript('OnEscapePressed',function() d:Hide() end)
        e:SetScript('OnEditFocusGained',function(self) try(self,'HighlightText') end)
        e:SetScript('OnEnterPressed',function() if d.accept:IsShown() then d.accept.scripts_click() end end)
        d.edit=e
        d.close=button(d,'Close',444,-124,100,function() d:Hide() end)
        d.accept=button(d,'Import',336,-124,100,nil)
        d.accept.scripts_click=function() if d.onAccept then d.onAccept(d.edit:GetText()) end end
        d.accept:SetScript('OnClick',function() d.accept.scripts_click() end)
        UISpecialFrames=UISpecialFrames or {};table.insert(UISpecialFrames,'NgcFarmTextDialog')
        panel.textDialog=d
    end
    d.title:SetText(title);d.note:SetText(note or '');d.edit:SetText(text or '')
    d.onAccept=onAccept
    if onAccept then d.accept:SetText(acceptLabel or 'Import');d.accept:Show() else d.accept:Hide() end
    d:Show();try(d,'Raise');try(d.edit,'SetFocus');try(d.edit,'HighlightText')
    return d
end

function UI:ExportFarm(id)
    local farm=ns.Recorder.Get(id)
    local code=farm and ns.Recorder.Export(farm)
    if code then self:TextDialog('Export "'..farm.name..'"',code,'Press Ctrl+C to copy the code, then paste it to a friend. They use Import on the Farms page.') end
end

function UI:ImportFarm()
    self:TextDialog('Import a farm','','Paste a farm code (NGCF1:...) with Ctrl+V and press Import. Its numbers are kept apart: your own sample starts at zero.',function(text)
        local farm,err=ns.Recorder.Import(text)
        if not farm then panel.textDialog.note:SetText('|cffff8a7a'..tostring(err)..'|r');return end
        panel.textDialog:Hide()
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r: imported farm "'..farm.name..'".') end
        UI:ShowRecorded(farm);UI:Refresh()
    end)
end

-- History chart: gold/hour of the last 30 sessions as bars (hover for details), with the average.
UI.CHART_H, UI.CHART_W, UI.CHART_LEFT, UI.CHART_TOP = 420, 880, 70, 40
function UI:DrawHistoryChart()
    local c = panel.history.chart
    local list = ns.History.Recent(30)
    for _, b in ipairs(c.bars) do b:Hide() end
    for _, g in ipairs(c.grid) do g.line:Hide(); g.text:Hide() end
    if #list == 0 then c.empty:Show(); c.avg:Hide(); c.avgLabel:Hide(); return end
    c.empty:Hide()
    local max, sum, seconds = 0, 0, 0
    for _, e in ipairs(list) do
        max = math.max(max, e.total * 3600 / e.seconds); sum = sum + e.total; seconds = seconds + e.seconds
    end
    max = math.max(max, 1)
    local H, W, left, top = UI.CHART_H, UI.CHART_W, UI.CHART_LEFT, UI.CHART_TOP
    local base = top + H
    for i, f in ipairs({.25, .5, .75, 1}) do
        local g = c.grid[i]
        if not g then
            g = {line = c:CreateTexture(nil, 'BACKGROUND'), text = label(c, '', 0, 0, 66, 10)}
            g.line:SetColorTexture(THEME.line[1], THEME.line[2], THEME.line[3], 1); g.line:SetSize(W, 1)
            g.text:SetJustifyH('RIGHT'); g.text:SetTextColor(THEME.dim[1], THEME.dim[2], THEME.dim[3])
            c.grid[i] = g
        end
        place(g.line, left, base - H * f); place(g.text, 0, base - H * f - 6)
        g.text:SetText(money(max * f)); g.line:Show(); g.text:Show()
    end
    local step = W / math.max(#list, 1)
    local width = math.max(4, math.min(24, step - 4))
    for i, e in ipairs(list) do
        local b = c.bars[i]
        if not b then
            b = CreateFrame('Frame', nil, c); b:EnableMouse(true)
            b.fill = b:CreateTexture(nil, 'ARTWORK'); b.fill:SetAllPoints(); b.fill:SetColorTexture(gold[1], gold[2], gold[3], .85)
            b.date = label(c, '', 0, 0, 60, 10); b.date:SetTextColor(THEME.dim[1], THEME.dim[2], THEME.dim[3])
            b:SetScript('OnEnter', function(self)
                local x = self.entry
                if not x then return end
                tooltip(self, (type(date) == 'function' and date('%d.%m.%Y %H:%M', x.started) or tostring(x.started)), {
                    ns.History.FarmName(x) .. (x.zone and x.spot and ('  •  ' .. x.zone) or ''),
                    money(x.total * 3600 / x.seconds) .. '/h  •  ' .. money(x.total) .. ' in ' .. duration(x.seconds) .. ' h',
                    (x.kills or 0) > 0 and string.format('%d kills (%.0f/h)', x.kills, x.kills * 3600 / x.seconds) or nil})
            end)
            b:SetScript('OnLeave', function() GameTooltip:Hide() end)
            c.bars[i] = b
        end
        local v = e.total * 3600 / e.seconds
        local h = math.max(2, H * v / max)
        b.entry = e
        b:SetSize(width, h); place(b, left + (i - 1) * step + (step - width) / 2, base - h); b:Show()
        local every = math.max(1, math.ceil(#list / 10))
        if (i - 1) % every == 0 then
            b.date:SetText(type(date) == 'function' and date('%d.%m', e.started) or ''); place(b.date, left + (i - 1) * step, base + 6); b.date:Show()
        else b.date:Hide() end
    end
    for i = #list + 1, #c.bars do c.bars[i].date:Hide() end
    local avg = sum * 3600 / math.max(seconds, 1)
    place(c.avg, left, base - H * avg / max); c.avg:Show()
    c.avgLabel:SetText('average ' .. money(avg) .. '/h'); place(c.avgLabel, left + W - 200, base - H * avg / max - 14); c.avgLabel:Show()
end

-- History: your farms compared (best average gold/h first).
function UI:FillHistoryFarms()
    local f = panel.history.farms
    local groups = ns.History.ByFarm()
    local shown = math.min(#groups, 15)
    for i = 1, shown do
        local g = groups[i]
        local r = f.rows[i]
        if not r then
            r = CreateFrame('Frame', nil, f); r:SetSize(960, 30)
            local bg = r:CreateTexture(nil, 'BACKGROUND'); bg:SetAllPoints(); bg:SetColorTexture(.12, .12, .13, i % 2 == 1 and .7 or .3)
            r.name = label(r, '', 12, -8, 330, 13)
            r.count = label(r, '', 350, -8, 80, 13); r.count:SetJustifyH('RIGHT')
            r.time = label(r, '', 440, -8, 80, 13); r.time:SetJustifyH('RIGHT')
            r.rate = label(r, '', 530, -8, 140, 13); r.rate:SetJustifyH('RIGHT'); r.rate:SetTextColor(.62, .90, .72)
            r.best = label(r, '', 680, -8, 130, 13); r.best:SetJustifyH('RIGHT')
            r.kph = label(r, '', 820, -8, 120, 13); r.kph:SetJustifyH('RIGHT')
            f.rows[i] = r
        end
        place(r, 0, 30 + (i - 1) * 32); r:Show()
        r.name:SetText((i == 1 and '|cffd9a06b' or '') .. g.name .. (i == 1 and '|r' or ''))
        r.count:SetText(tostring(g.count)); r.time:SetText(duration(g.seconds))
        r.rate:SetText(money(g.perHour) .. '/h'); r.best:SetText(money(g.best) .. '/h')
        r.kph:SetText(g.kills > 0 and string.format('%.0f', g.killsPerHour) or '—')
    end
    for i = shown + 1, #f.rows do f.rows[i]:Hide() end
    if #groups == 0 then f.empty:Show() else f.empty:Hide() end
    f.more:SetText(#groups > shown and ('+' .. (#groups - shown) .. ' more farms') or '')
end

-- Sidebar (3.0.2): Farms / History / Settings, then Modules. Farms is one navigation button: the farm
-- list is a page of its own, so the number of saved farms never changes the sidebar.
UI.MODULES_Y=-260
function UI:LayoutSidebar()
    if not panel or not panel.side then return end
    local side=panel.side
    local y=UI.MODULES_Y
    place(panel.moduleTitle,24,-y);y=y-26
    local list=ns.Modules and ns.Modules.List() or {}
    for i,m in ipairs(list) do
        local b=panel.moduleButtons[i]
        if not b then
            b=UI.NavButton(side,'',y,function(self) if self.moduleID then UI:SelectTab('module:'..self.moduleID) end end)
            b:SetScript('OnEnter',function(self)
                local mod=self.moduleID and ns.Modules.Get(self.moduleID)
                if mod then tooltip(self,ns.Modules.Label(mod),{mod.description or 'NgcFarm module'}) end
            end)
            b:SetScript('OnLeave',function() GameTooltip:Hide() end)
            panel.moduleButtons[i]=b
        end
        b.moduleID=m.id
        b:SetText((m.icon and ('|T'..m.icon..':16:16:0:0|t  ') or '')..ns.Modules.Label(m))
        place(b,0,-y);b:Show()
        y=y-34
    end
    for i=#list+1,#panel.moduleButtons do panel.moduleButtons[i]:Hide();panel.moduleButtons[i].moduleID=nil end
    if #list==0 then panel.moduleEmpty:Show();place(panel.moduleEmpty,28,-y+6) else panel.moduleEmpty:Hide() end
end

-- Open one of your farms' details on the Farms page (after saving a recording, an import, a conversion).
function UI:OpenFarm(id)
    if not panel then return end
    panel.view,panel.mode='farms','detail'
    panel.selected='c'..tostring(id)
    if panel.tab~='farming' then self:SelectTab('farming') else self:Refresh() end
end

-- Back to farms: the list as it was left (search text, scroll position and the farm it was opened from).
function UI:BackToFarms()
    if not panel then return end
    panel.mode='list'
    if panel.tab~='farming' then self:SelectTab('farming') else self:Refresh() end
end

-- Sidebar buttons for the registered modules (rebuilt when one registers later).
function UI:ModulesChanged()
    if not panel or not panel.moduleButtons or not ns.Modules then return end
    self:LayoutSidebar()
    self:PaintSidebar()
end

-- A module's page: an opaque layer over the farming page, built by the module once.
function UI:ShowModulePage(m)
    local page = panel.modulePages[m.id]
    if not page then
        page = CreateFrame('Frame', nil, panel.body); page:SetPoint('TOPLEFT', 8, -76); page:SetSize(1024, 662)
        page:SetFrameLevel(panel:GetFrameLevel() + 50); page:EnableMouse(true)
        local cover = page:CreateTexture(nil, 'BACKGROUND'); cover:SetAllPoints(); cover:SetColorTexture(THEME.bg[1], THEME.bg[2], THEME.bg[3], 1)
        panel.modulePages[m.id] = page
        if m.Build then
            local ok, err = pcall(m.Build, page, _G.NgcFarmAPI)
            if not ok then
                local l = label(page, '|cffff8a7aThis module failed to load:|r ' .. tostring(err), 22, -20, 980, 13)
                if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r module ' .. m.id .. ': ' .. tostring(err)) end
                page.error = l
            end
        end
    end
    page:Show()
    if m.OnShow then pcall(m.OnShow, page) end
    return page
end

-- The page shown is marked: Farms stays marked on its list, a farm's details and the archive.
function UI:PaintSidebar()
    if not panel or not panel.tabs then return end
    for key, b in pairs(panel.tabs) do UI.SetActive(b, key == (panel.tab or 'farming')) end
    for _, b in ipairs(panel.moduleButtons or {}) do UI.SetActive(b, b.moduleID ~= nil and panel.tab == 'module:' .. b.moduleID) end
    if panel.sessionButton then
        -- Open counts, also while a fight or Show on mouseover keeps it out of sight.
        local H = ns.SessionHUD
        local shown = H and H.frame and (H.IsOpen and H.IsOpen() or H.frame:IsShown()) and true or false
        UI.Skin(panel.sessionButton, shown and {.16, .11, .08, 1} or THEME.control, shown and {gold[1], gold[2], gold[3], 1} or THEME.controlEdge)
    end
end

UI.TAB_NAMES={farming='Farms',toploot='Top loot',history='History',options='Settings'}
UI.TAB_TITLES={farming='Farms',toploot='Top loot',history='Session History',options='Settings'}
function UI.TabText(key, active)
    return (active and '|cffd9a06b' or '|cffd0d0d0') .. UI.TAB_NAMES[key] .. '|r'
end
function UI:SelectTab(name)
    if not panel then return end
    local moduleID = type(name) == 'string' and name:match('^module:(.+)$')
    local module = moduleID and ns.Modules and ns.Modules.Get(moduleID)
    panel.tab = module and name or (name == 'history' or name == 'options' or (name == 'toploot' and ns.TopLootUI)) and name or 'farming'
    if panel.tab == 'toploot' then ns.TopLootUI.Create(panel);ns.TopLootUI.Show() elseif ns.TopLootUI then ns.TopLootUI.Hide() end
    if panel.tab == 'history' then panel.history:Show() else panel.history:Hide() end
    if panel.tab == 'options' then panel.options:Show() else panel.options:Hide() end
    for id, page in pairs(panel.modulePages or {}) do
        if not (module and id == module.id) and page:IsShown() then
            page:Hide()
            local m = ns.Modules.Get(id)
            if m and m.OnHide then pcall(m.OnHide, page) end
        end
    end
    if module then
        self:ShowModulePage(module)
        for key, b in pairs(panel.tabs) do b:SetText(UI.TabText(key, false)) end
        if panel.header then panel.header:SetText(module.name) end
        self:PaintSidebar()
        return
    end
    for key, b in pairs(panel.tabs) do
        b:SetText(UI.TabText(key, key == panel.tab))
    end
    if panel.header then panel.header:SetText(UI.TAB_TITLES[panel.tab]) end
    self:PaintSidebar()
    if panel.tab == 'history' then self:RefreshHistory() elseif panel.tab == 'options' then self:RefreshOptions() else self:Refresh() end
end

-- Options tab: every setting in one place (saved in NgcFarmDB).
-- Options layout: every page is a list of blocks (headings, setting rows, notes, rows of
-- controls) stacked by their measured height, so a row that wraps pushes the next one down.
-- A setting row: switch and name on the left, one short description beside it on a wide page
-- (under the name on a narrow one); details are in the row's tooltip. Redone when the texts,
-- the page or the size change - never per frame.
UI.OPTION_WIDE=760                        -- page width from which descriptions get their own column
UI.OPTION_NAME,UI.OPTION_DESC_X=280,338   -- name column width, description column (from the switch)
UI.OPTION_ROW_GAP,UI.OPTION_HEADING_GAP=8,14

-- Height of a font string at a width (wrapped), never less than its font size.
local function textHeight(fs,width)
    if width then fs:SetWidth(width) end
    try(fs,'SetHeight',0)
    local h=try(fs,'GetStringHeight')
    local _,size=try(fs,'GetFont')
    size=type(size)=='number' and size or 12
    if type(h)~='number' or h<size then h=size end
    try(fs,'SetHeight',h+1)
    return h
end
UI.TextHeight=textHeight

-- 3.12: the sub-pages scroll (mouse wheel or the scroll bar) inside the area between the page
-- buttons and the footer, so a long page (Session) never runs under Reload UI / Close.
UI.OPTIONS_TOP,UI.OPTIONS_SCROLL_W=44,996
function UI:LayoutOptions()
    if not panel or not panel.optionPages then return end
    local width=math.max(320,(panel.optionScroll and UI.OPTIONS_SCROLL_W or (try(panel.options,'GetWidth') or 1024))-44)
    for _,page in pairs(panel.optionPages) do
        local y=14
        for i,b in ipairs(page.blocks) do
            b.first=(i==1)
            place(b,22,y)
            local h=math.floor(b.measure(width)+.5)
            b:SetSize(width,h);b.y,b.h=y,h
            y=y+h
        end
        page:SetHeight(y+8)                 -- the page is as tall as its content
        page.contentHeight=y
    end
    -- The scroll child is as tall as the page shown; the position stays within the new range.
    local scroll,canvas=panel.optionScroll,panel.optionCanvas
    if scroll and canvas then
        local page=panel.optionPages[NgcFarmDB and NgcFarmDB.optionsPage or 'prices'] or panel.optionPages.prices
        local h=math.max(1,(page and page.contentHeight or 0)+8)
        canvas:SetHeight(h)
        local view=try(scroll,'GetHeight') or 0
        local max=math.max(0,h-view)
        local at=try(scroll,'GetVerticalScroll') or 0
        if at>max then try(scroll,'SetVerticalScroll',max) end
    end
end

function UI:CreateOptions()
    local o=CreateFrame('Frame',nil,panel.body);o:SetPoint('TOPLEFT',8,-76);o:SetSize(1024,662)
    o:SetFrameLevel(panel:GetFrameLevel()+50);o:EnableMouse(true)
    local cover=o:CreateTexture(nil,'BACKGROUND');cover:SetAllPoints();cover:SetColorTexture(THEME.bg[1],THEME.bg[2],THEME.bg[3],1)
    panel.options=o
    -- Sub-pages: Prices, Map, Session, Your data, right under the page buttons.
    local root=o
    panel.optionPages,panel.optionTabs={},{}
    -- 3.12: the pages live in one scroll frame under the page buttons (to the footer rule).
    local scroll=CreateFrame('ScrollFrame',nil,root,'UIPanelScrollFrameTemplate')
    scroll:SetPoint('TOPLEFT',root,'TOPLEFT',0,-UI.OPTIONS_TOP);scroll:SetSize(UI.OPTIONS_SCROLL_W,662-UI.OPTIONS_TOP-4)
    local canvas=CreateFrame('Frame',nil,scroll);canvas:SetSize(UI.OPTIONS_SCROLL_W,600)
    scroll:SetScrollChild(canvas)
    panel.optionScroll,panel.optionCanvas=scroll,canvas
    for i,entry in ipairs({{'prices','Prices'},{'map','Map'},{'session','Session'},{'data','Your data'}}) do
        local page=CreateFrame('Frame',nil,canvas);page:SetSize(UI.OPTIONS_SCROLL_W,600);page.blocks={}
        page:SetPoint('TOPLEFT',canvas,'TOPLEFT',0,0)
        panel.optionPages[entry[1]]=page
        panel.optionTabs[entry[1]]=button(root,entry[2],22+(i-1)*150,-8,144,function() UI:ShowOptionsPage(entry[1]) end)
    end
    root:SetScript('OnShow',function() UI:LayoutOptions() end)
    root:SetScript('OnSizeChanged',function() UI:LayoutOptions() end)
    try(root,'RegisterEvent','UI_SCALE_CHANGED');try(root,'RegisterEvent','DISPLAY_SIZE_CHANGED')
    root:SetScript('OnEvent',function(self) if self:IsShown() then UI:LayoutOptions() end end)
    local page
    local function block(measure)
        local b=CreateFrame('Frame',nil,page);b:SetSize(980,20);b.measure=measure
        page.blocks[#page.blocks+1]=b
        return b
    end
    -- A row of controls with a fixed height (widgets placed inside it).
    local function controls(height) return block(function() return height end) end
    local function heading(text)
        local b
        b=block(function() local top=b.first and 0 or UI.OPTION_HEADING_GAP;place(b.label,0,top);place(b.rule,0,top+17);return top+26 end)
        b.label=label(b,text,0,0,600,12);b.label:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])
        b.rule=b:CreateTexture(nil,'ARTWORK');b.rule:SetColorTexture(THEME.line[1],THEME.line[2],THEME.line[3],1);b.rule:SetSize(980,1)
        return b
    end
    local function dim(l) l:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3]);return l end
    -- A note line of its own (dynamic text, e.g. the price sources): wraps, pushes what follows.
    local function note(x)
        local b
        b=block(function(width) local text=b.note:GetText() or '';if text=='' then return 0 end;return textHeight(b.note,width-x)+UI.OPTION_ROW_GAP end)
        b.note=dim(label(b,'',x,0,900,12))
        return b.note
    end
    -- key: panel[key] is the switch; desc: one short sentence; tip: {lines} for the tooltip of the
    -- switch and its name; nameWidth: narrower name (controls beside it).
    local function check(key,text,desc,onClick,tip,nameWidth)
        local row
        row=block(function(width)
            local nameW=row.nameWidth or UI.OPTION_NAME
            local nameH=textHeight(row.name,nameW)
            local h=math.max(22,4+nameH)
            if row.desc:GetText()~='' then
                if width>=UI.OPTION_WIDE then
                    place(row.desc,UI.OPTION_DESC_X,5)
                    h=math.max(h,5+textHeight(row.desc,width-UI.OPTION_DESC_X))
                else                                        -- narrow: the description under the name
                    local top=math.max(22,4+nameH)+1
                    place(row.desc,50,top)
                    h=top+textHeight(row.desc,width-50)
                end
            end
            row.hover:SetSize(nameW,math.max(20,nameH+4))
            return h+UI.OPTION_ROW_GAP
        end)
        row.nameWidth=nameWidth
        local c=toggle(row,0,-2)
        row.name=label(row,text,50,-4,nameWidth or UI.OPTION_NAME,14)
        row.desc=dim(label(row,desc or '',UI.OPTION_DESC_X,-5,620,12))
        local handler=onClick or function()
            panel.selected=nil;panel.scroll:SetVerticalScroll(0);panel.listScroll:SetVerticalScroll(0);UI:Refresh()
        end
        c:SetScript('OnClick',function(_,...) c:Paint();return handler(c,...) end)
        -- Tooltip over the switch and its name (the description stays out of it).
        row.hover=CreateFrame('Frame',nil,row);row.hover:SetPoint('TOPLEFT',50,-2);row.hover:SetSize(nameWidth or UI.OPTION_NAME,20)
        if tip then
            local function enter(self) tooltip(self,text,tip) end
            local function leave() GameTooltip:Hide() end
            c:SetScript('OnEnter',enter);c:SetScript('OnLeave',leave)
            row.hover:EnableMouse(true);row.hover:SetScript('OnEnter',enter);row.hover:SetScript('OnLeave',leave)
            if row.hover.SetMouseClickEnabled then pcall(row.hover.SetMouseClickEnabled,row.hover,false) end
        end
        c.row=row
        panel[key]=c;panel[key..'Hover']=row.hover
        return c,row
    end
    local function refreshHUD() if ns.SessionHUD then ns.SessionHUD:Refresh() end end

    page=panel.optionPages.prices
    heading('PRICES')
    local sources=controls(34)
    label(sources,'AH price source',0,-6,200,14)
    panel.sourceButtons={}
    local SOURCE_TIPS={blackthornes='Also uses the imported price snapshot.',auctionator='Price ages are in whole days.',tsm='Uses the TSM desktop app data.'}
    for i,source in ipairs(ns.Prices.SOURCES) do
        local b=button(sources,ns.Prices.SOURCE_NAMES[source],208+(i-1)*164,0,156,function()
            NgcFarmDB.priceSource=source
            ns.Prices.InvalidateStatus();if ns.Session then ns.Session.Invalidate() end
            UI.dirty=true;UI:RefreshOptions()
        end)
        if SOURCE_TIPS[source] then
            b:SetScript('OnEnter',function(self) tooltip(self,ns.Prices.SOURCE_NAMES[source],{SOURCE_TIPS[source]}) end)
            b:SetScript('OnLeave',function() GameTooltip:Hide() end)
        end
        panel.sourceButtons[source]=b
    end
    -- TSM: which AuctionDB price to use (click cycles through the presets).
    panel.tsmPriceButton=button(sources,'TSM price: DBMarket',708,0,200,function()
        local list,key=ns.Prices.TSM_PRICES,ns.Prices.TSMPrice()
        local nextKey=list[1]
        for i,k in ipairs(list) do if k==key then nextKey=list[i%#list+1] end end
        NgcFarmDB.tsmPrice=nextKey
        ns.Prices.InvalidateStatus();if ns.Session then ns.Session.Invalidate() end
        UI.dirty=true;UI:RefreshOptions()
    end)
    panel.tsmPriceButton:SetScript('OnEnter',function(self) tooltip(self,'TSM price source',{'Click for the next one: DBMarket (default), DBMinBuyout, DBRecent, DBRegionMarketAvg.'}) end)
    panel.tsmPriceButton:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.sourceNote=note(0)
    local feeRow=controls(30)
    label(feeRow,'Auction House cut',0,-4,200,14)
    panel.fee=edit(feeRow,208,0,50);panel.fee:SetMaxLetters(3)
    label(feeRow,'%',264,-4,20,14)
    local function applyFee(self)
        local percent=tonumber(self:GetText())
        if percent and percent>=0 and percent<=100 then NgcFarmDB.fee=percent/100;if ns.Session then ns.Session.Invalidate() end;UI.dirty=true end
        self:SetText(tostring(math.floor(NgcFarmDB.fee*100+.5)))
    end
    panel.fee:SetScript('OnEnterPressed',function(self) self:ClearFocus();applyFee(self) end)
    panel.fee:SetScript('OnEditFocusLost',applyFee)
    dim(label(feeRow,'Deducted from AH prices.',288,-5,600,12))
    check('vendor','Vendor prices only','Farm values use vendor sell prices, not AH prices.',
        function(self) NgcFarmDB.vendorOnly=self:GetChecked() and true or false;if ns.MapOverlay then ns.MapOverlay.row=nil end;UI.dirty=true end,
        {'The session window keeps using the AH source, then the vendor price.'})
    check('fallback','Price fallback','No price in the chosen source: try the next one.',
        function(self) NgcFarmDB.priceFallback=self:GetChecked() and true or false;if ns.Prices.InvalidateQuotes then ns.Prices.InvalidateQuotes() end;if ns.Session then ns.Session.Invalidate() end;UI.dirty=true end,
        {'Order: TradeSkillMaster, Auctionator, Blackthornes TS, then the vendor price.'})

    page=panel.optionPages.map
    heading('MAP DRAWING')
    check('map','World map / OpenMap','Shades the chosen farm\'s area on the world map.',
        function(self) if ns.MapOverlay then ns.MapOverlay:SetEnabled(self:GetChecked()) end;UI:PaintSidebar() end,
        {'Chosen farm: the farm you last opened on the Farms page.','The area comes from where you killed or saw its mobs. Also in OpenMap\'s menu.'})
    check('minimap','Minimap','Shades the same area on the minimap.',
        function(self) if ns.MapOverlay then ns.MapOverlay:SetMinimapEnabled(self:GetChecked()) end end)
    local shape=controls(30)
    label(shape,'Circle radius',30,-6,170,14)
    panel.areaYards=edit(shape,208,-2,50);panel.areaYards:SetMaxLetters(3)
    label(shape,'yd',264,-6,30,14)
    local function applyRadius(self)
        if ns.MapOverlay then ns.MapOverlay:SetRadius(self:GetText()) end
        self:SetText(tostring(ns.MapOverlay and ns.MapOverlay.Radius() or 25))
    end
    panel.areaYards:SetScript('OnEnterPressed',function(self) self:ClearFocus();applyRadius(self) end)
    panel.areaYards:SetScript('OnEditFocusLost',applyRadius)
    label(shape,'Style',308,-6,50,14)
    panel.styleButtons={}
    for i,entry in ipairs({{'outline','Outline of the area'},{'circles','Circle per spawn'}}) do
        local b=button(shape,entry[2],360+(i-1)*170,0,162,function()
            if ns.MapOverlay then ns.MapOverlay:SetStyle(entry[1]) end
            UI:RefreshOptions()
        end)
        b:SetScript('OnEnter',function(self) tooltip(self,entry[2],{entry[1]=='circles' and 'A circle of the chosen radius around every spawn point.'
            or 'One outline around all spawns of the farm, widened by the radius (default).'}) end)
        b:SetScript('OnLeave',function() GameTooltip:Hide() end)
        panel.styleButtons[entry[1]]=b
    end

    page=panel.optionPages.data
    heading('YOUR FARMS')
    panel.recordingNote=note(0)
    panel.migrationNote=note(0)

    heading('NAMEPLATES')
    check('killPlates','Show kill counts on nameplates','K: n beside enemy nameplates: your kills of that NPC.',
        function(self) if ns.KillPlates then ns.KillPlates:SetEnabled(self:GetChecked()) else NgcFarmDB.killPlates=self:GetChecked() and true or false end;UI:RefreshOptions() end,
        {'Saved per character. Off only hides the labels: counting goes on.'})
    panel.killNote=note(50)

    page=panel.optionPages.session
    heading('SESSION WINDOW')
    local look=controls(30)
    label(look,'Font size',0,-2,90,14)
    panel.hudFont=slider(look,88,-6,150,8,20,1)
    panel.hudFontValue=label(look,'11 pt',248,-2,50,12)
    label(look,'Opacity',318,-2,80,14)
    panel.hudOpacity=slider(look,398,-6,150,20,100,5)
    panel.hudOpacityValue=label(look,'95%',558,-2,50,12)
    panel.hudFont:SetScript('OnValueChanged',function(self,value)
        value=math.floor((tonumber(value) or 11)+.5)
        panel.hudFontValue:SetText(value..' pt')
        if not self.quiet and ns.SessionHUD then ns.SessionHUD:SetFontSize(value) end
    end)
    panel.hudOpacity:SetScript('OnValueChanged',function(self,value)
        value=math.floor(((tonumber(value) or 95)+2.5)/5)*5
        panel.hudOpacityValue:SetText(value..'%')
        if not self.quiet and ns.SessionHUD then ns.SessionHUD:SetOpacity(value/100) end
    end)
    panel.hudXP=toggle(look,628,0)
    panel.hudXP:SetScript('OnClick',function(self)
        self:Paint();if ns.SessionHUD then ns.SessionHUD:SetShowXP(self:GetChecked() and true or false) end
    end)
    label(look,'Show XP/h',676,-2,110,14)
    panel.hudXP:SetScript('OnEnter',function(self) tooltip(self,'Show XP/h',{'The XP/h line in the full session window. Hidden at max level.'}) end)
    panel.hudXP:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.hudTotal=toggle(look,788,0)
    panel.hudTotal:SetScript('OnClick',function(self)
        self:Paint();if ns.SessionHUD then ns.SessionHUD:SetTotalOnly(self:GetChecked() and true or false) end
    end)
    label(look,'Total only',836,-2,120,14)
    panel.hudTotal:SetScript('OnEnter',function(self) tooltip(self,'Total only',{'Full window: Kills and Total only. Items, Coins, Loot and the quality rows are hidden.'}) end)
    panel.hudTotal:SetScript('OnLeave',function() GameTooltip:Hide() end)
    -- 2.21: time to level on the collapsed bar (on by default, independent of Show XP/h).
    check('hudTTL','Show TTL in small layouts','',
        function(self) if ns.SessionHUD then ns.SessionHUD:SetShowTTL(self:GetChecked() and true or false) end end,
        {'Time to level at your XP/h, in the Vertical and Horizontal layouts. Hidden at max level.'})
    -- 2.24: Poor ... Legendary rows under Loot in the full session window (on by default).
    check('hudQuality','Show loot quality breakdown','',
        function(self) if ns.SessionHUD then ns.SessionHUD:SetShowQuality(self:GetChecked() and true or false) end end,
        {'Full window: pieces and value per quality (Poor ... Legendary) under Loot. Total only hides it.'})
    -- 3.12: the arrow in the session window steps Full window -> Vertical -> Horizontal -> Micro (right-click:
    -- back); each layout can be left out of that cycle (at least one stays). The full window always stays.
    local layoutRow=controls(32)
    label(layoutRow,'Arrow cycles through',0,-6,200,14)
    panel.layoutButtons={}
    local layoutTips={vertical='GP/H, Total, Kills and TTL one per line.',horizontal='Total, kills and TTL on one line.',
        micro='One small line: GP/H, session time and Reset.'}
    for i,entry in ipairs({{'vertical','Vertical'},{'horizontal','Horizontal'},{'micro','Micro'}}) do
        local b=button(layoutRow,entry[2],208+(i-1)*130,0,122,function()
            local H=ns.SessionHUD
            if H and H.SetCycleOn then H:SetCycleOn(entry[1],not H.CycleOn(entry[1])) end
            UI:RefreshOptions()
        end)
        b:SetScript('OnEnter',function(self) tooltip(self,entry[2],{layoutTips[entry[1]],'Click: in or out of the arrow\'s cycle.'}) end)
        b:SetScript('OnLeave',function() GameTooltip:Hide() end)
        panel.layoutButtons[entry[1]]=b
    end
    -- 2.22: the same setting as the eye in the session window's header (both stay in step).
    check('hudMouseover','Show session window on mouseover','',
        function(self) if ns.SessionHUD then ns.SessionHUD:SetMouseover(self:GetChecked() and true or false) end end,
        {'Hidden until you point at it. Same as the eye in its header.'})
    check('hudCombat','Hide in combat','',
        function(self) if ns.SessionHUD then ns.SessionHUD:SetHideInCombat(self:GetChecked() and true or false) end end,
        {'It comes back when combat ends. Tracking goes on.'})
    -- 3.4: one switch per installed module for its icon in the session window (above Total). The
    -- rows come from the module registry when the page is laid out (UI:LayoutShortcutOptions).
    heading('MODULE MENU')
    local shortcuts
    shortcuts=block(function(width) return UI:LayoutShortcutOptions(shortcuts,width) end)
    shortcuts.rows={}
    shortcuts.empty=dim(label(shortcuts,'No modules installed.',0,-4,600,12))   -- Farms is always listed (3.4.1)
    panel.shortcutBlock=shortcuts
    -- Session automation and warnings (each off unless noted).
    heading('WHILE YOU FARM')
    local _,idleRow=check('autoPause','Auto-pause when idle','Pause after inactivity (Passive keeps counting). Resume in combat.',
        function(self) NgcFarmDB.autoPause=self:GetChecked() and true or false end,
        {'No kills, loot or combat for the set minutes pauses the session. Idle time is not counted.'},170)
    panel.autoPauseMinutes=edit(idleRow,228,0,40);panel.autoPauseMinutes:SetMaxLetters(2)
    label(idleRow,'min',274,-4,40,14)
    local function applyIdle(self)
        local m=tonumber(self:GetText())
        if m and m>=1 and m<=30 then NgcFarmDB.autoPauseMinutes=math.floor(m) end
        self:SetText(tostring(ns.Watch and ns.Watch.IdleMinutes() or 3))
    end
    panel.autoPauseMinutes:SetScript('OnEnterPressed',function(self) self:ClearFocus();applyIdle(self) end)
    panel.autoPauseMinutes:SetScript('OnEditFocusLost',applyIdle)
    check('autoStart','Auto-start in the chosen farm','Starts a session when you fight inside the farm chosen for the map.',
        function(self) NgcFarmDB.autoStart=self:GetChecked() and true or false end)
    check('bagCheck','Bag space','Free bag slots in the session window, and a full-bags warning.',
        function(self) NgcFarmDB.bagCheck=self:GetChecked() and true or false
            if not NgcFarmDB.bagCheck and ns.Watch then ns.Watch.ResetBags() end
            refreshHUD() end,
        {'Backpack, regular bags and the Reagent Bag; never the bank.','Also estimates when your bags will be full at the current loot rate.'})
    check('crowdCheck','Players nearby','Other players near you, and a warning when the farm is crowded.',
        function(self) NgcFarmDB.crowdCheck=self:GetChecked() and true or false
            if not NgcFarmDB.crowdCheck and ns.Watch then ns.Watch.ResetCrowd() end
            refreshHUD() end,
        {'Counts other players and mobs tagged by others.'})
    check('sampleToast','Show sample grade-up notice','A short notice when a farm\'s sample reaches a higher grade.',
        function(self) if ns.SampleToast then ns.SampleToast:SetEnabled(self:GetChecked()) else NgcFarmDB.sampleToast=self:GetChecked() and true or false end end,
        {'While recording or farming a saved farm. No sound.',
            ns.Recorder and ns.Recorder.GradeThresholds and ('Grades (kills and minutes): '..ns.Recorder.GradeThresholds()..'.') or nil})
    -- 2.17: passive tracking (on by default). Off ends only the passive session: a farm session,
    -- a recording and the kill counts on nameplates go on.
    check('passive','Passive tracking','Counts kills, loot and time everywhere when no farm or recording runs.',
        function(self) if ns.Session and ns.Session.SetPassiveEnabled then ns.Session.SetPassiveEnabled(self:GetChecked() and true or false)
            else NgcFarmDB.passive=self:GetChecked() and true or false end
            refreshHUD() end,
        {'Off ends only the passive session. Farm sessions and recordings go on.'})

    panel.vendor:SetChecked(NgcFarmDB.vendorOnly==true)
    panel.fallback:SetChecked(NgcFarmDB.priceFallback~=false)
    panel.autoPause:SetChecked(NgcFarmDB.autoPause~=false)
    panel.autoStart:SetChecked(NgcFarmDB.autoStart==true)
    panel.crowdCheck:SetChecked(NgcFarmDB.crowdCheck==true)
    panel.bagCheck:SetChecked(NgcFarmDB.bagCheck==true)
    panel.autoPauseMinutes:SetText(tostring(ns.Watch and ns.Watch.IdleMinutes() or 3))
    panel.map:SetChecked(NgcFarmDB.mapOverlay==true)
    panel.minimap:SetChecked(NgcFarmDB.minimapRoute==true)
    panel.killPlates:SetChecked(NgcFarmDB.killPlates~=false)
    panel.sampleToast:SetChecked(NgcFarmDB.sampleToast~=false)
    panel.passive:SetChecked(NgcFarmDB.passive~=false)
    self:ShowOptionsPage(NgcFarmDB.optionsPage)
    root:Hide()
end

-- Options -> Session -> Module shortcuts (3.4): a switch per installed module (on: its icon is in the
-- session window's module menu, 3.7). Disabled modules: a dimmed switch marked Disabled, keeping the saved choice.
-- Hiding an icon never turns the module off. Returns the block's height.
UI.SHORTCUT_ROW=28
function UI:LayoutShortcutOptions(b,width)
    local M,H=ns.Modules,ns.SessionHUD
    local list=M and M.Shortcuts and M.Shortcuts() or {}
    for i,e in ipairs(list) do
        local row=b.rows[i]
        if not row then
            row=CreateFrame('Frame',nil,b);row:SetSize(900,UI.SHORTCUT_ROW-4)
            row.switch=toggle(row,0,-2)
            row.icon=row:CreateTexture(nil,'ARTWORK');row.icon:SetSize(18,18);row.icon:SetPoint('TOPLEFT',50,-3)
            row.name=label(row,'',76,-4,200,14)
            row.desc=label(row,'',UI.OPTION_DESC_X,-5,560,12);row.desc:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])
            row.switch:SetScript('OnClick',function(self)
                self:Paint()
                if row.entry and H and H.SetShortcutShown then H:SetShortcutShown(row.entry.id,self:GetChecked() and true or false) end
            end)
            local function enter(self)
                local e=row.entry
                if not e then return end
                if e.state=='disabled' then tooltip(self,e.label,{'Disabled in the AddOns list. Your choice here is kept.'})
                else tooltip(self,e.label..' — '..e.action,{'Shows this icon in the module menu.',not e.builtin and {'Hiding it does not turn the module off.',note=true} or nil}) end
            end
            local function leave() GameTooltip:Hide() end
            row.switch:SetScript('OnEnter',enter);row.switch:SetScript('OnLeave',leave)
            row.hover=CreateFrame('Frame',nil,row);row.hover:SetPoint('TOPLEFT',50,-2);row.hover:SetSize(240,20)
            row.hover:EnableMouse(true);row.hover:SetScript('OnEnter',enter);row.hover:SetScript('OnLeave',leave)
            if row.hover.SetMouseClickEnabled then pcall(row.hover.SetMouseClickEnabled,row.hover,false) end
            b.rows[i]=row
        end
        row.entry=e
        local off=e.state=='disabled'
        row.switch:SetChecked(H and H.ShortcutShown and H.ShortcutShown(e.id) or false)
        row.switch:SetEnabled(not off);try(row.switch,'SetAlpha',off and .45 or 1)
        try(row.icon,'SetTexture',e.icon or 'Interface\\Icons\\INV_Misc_QuestionMark');try(row.icon,'SetDesaturated',off);try(row.icon,'SetAlpha',off and .5 or 1)
        row.name:SetText(e.label..(off and '  |cff8a8a8e(Disabled)|r' or ''))
        if off then row.name:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3]) else row.name:SetTextColor(THEME.text[1],THEME.text[2],THEME.text[3]) end
        row.desc:SetText(off and 'Disabled' or (e.action..(e.state=='loadable' and ' (loads on the first click)' or '')))
        if width>=UI.OPTION_WIDE then place(row.desc,UI.OPTION_DESC_X,5) else place(row.desc,290,5) end
        place(row,0,(i-1)*UI.SHORTCUT_ROW);row:Show()
    end
    for i=#list+1,#b.rows do b.rows[i]:Hide();b.rows[i].entry=nil end
    if #list==0 then b.empty:Show();return 22+UI.OPTION_ROW_GAP end
    b.empty:Hide()
    return #list*UI.SHORTCUT_ROW+UI.OPTION_ROW_GAP
end

-- Options sub-page (remembered).
function UI:ShowOptionsPage(key)
    if not panel.optionPages or not panel.optionPages[key] then key='prices' end
    local changed=NgcFarmDB.optionsPage~=key
    NgcFarmDB.optionsPage=key
    for k,page in pairs(panel.optionPages) do if k==key then page:Show() else page:Hide() end end
    if changed and panel.optionScroll then try(panel.optionScroll,'SetVerticalScroll',0) end      -- another page starts at its top
    self:LayoutOptions()
    for k,b in pairs(panel.optionTabs) do
        b:SetText((k==key and '|cffd9a06b' or '|cffd0d0d0')..({prices='Prices',map='Map',session='Session',data='Your data'})[k]..'|r')
        UI.Skin(b,k==key and {.16,.11,.08,1} or THEME.control,k==key and {gold[1],gold[2],gold[3],1} or THEME.controlEdge)
    end
end

-- "Recorded: 5 kills • 1 NPC type" (Options -> Your data, under the nameplate switch).
function UI.KillSummary(total,types)
    total,types=math.floor(tonumber(total) or 0),math.floor(tonumber(types) or 0)
    return ('Recorded: %d %s • %d NPC %s'):format(total,total==1 and 'kill' or 'kills',types,types==1 and 'type' or 'types')
end

function UI:RefreshOptions()
    if not panel or not panel.options then return end
    if panel.recordingNote and ns.Recorder and ns.Recorder.StoreStats then
        local count,bytes=ns.Recorder.StoreStats()
        local archived=ns.Recorder.Archived and #ns.Recorder.Archived() or 0
        local saved=('Saved: %d farm%s (about %s)%s. Rec in the session window records a new one.'):format(count,count==1 and '' or 's',ns.Recorder.SizeText(bytes),
            archived>0 and (', '..archived..' archived') or '')
        if count>ns.Recorder.WARN_FARMS then saved='|cffffd27a'..saved..' Many farms make login and /reload slower; delete the ones you do not need on the Farms page.|r' end
        panel.recordingNote:SetText(saved)
    end
    if panel.migrationNote then
        local b=type(NgcFarmDB.backup30)=='table' and NgcFarmDB.backup30
        panel.migrationNote:SetText(b and ('Data from 2.x moved to 3.0 on '..stamp(b.at or 0)..'. A copy of what changed is kept (/ngc backup).') or '')
    end
    local current=ns.Prices.Source()
    for source,b in pairs(panel.sourceButtons) do
        local available=ns.Prices.SourceAvailable(source)
        b:SetText((source==current and '|cffd9a06b» ' or '|cffd0d0d0')..ns.Prices.SOURCE_NAMES[source]..(source==current and ' «' or '')..'|r')
        b.available=available
    end
    local parts={}
    for _,source in ipairs(ns.Prices.SOURCES) do
        parts[#parts+1]=ns.Prices.SOURCE_NAMES[source]..': '..(ns.Prices.SourceAvailable(source) and '|cff8bd5abavailable|r' or '|cffff8a7anot loaded|r')
    end
    panel.sourceNote:SetText(table.concat(parts,'   •   '))
    if panel.tsmPriceButton then
        local key=ns.Prices.TSMPrice()
        panel.tsmPriceButton:SetText('TSM price: '..ns.Prices.TSM_PRICE_NAMES[key])
        panel.tsmPriceButton:SetEnabled(current=='tsm')
    end
    if not panel.fee:HasFocus() then panel.fee:SetText(tostring(math.floor((NgcFarmDB.fee or .05)*100+.5))) end
    if panel.areaYards and not panel.areaYards:HasFocus() and ns.MapOverlay then panel.areaYards:SetText(tostring(ns.MapOverlay.Radius())) end
    local H=ns.SessionHUD
    -- Installed modules are read again each time this page is refreshed (Module shortcuts).
    if ns.Modules and ns.Modules.Invalidate then ns.Modules.Invalidate() end
    if H and panel.hudFont then
        local font,opacity=H.FontSize(),math.floor(H.Opacity()*100+.5)
        panel.hudFont:SetValueQuiet(font);panel.hudFontValue:SetText(font..' pt')
        panel.hudOpacity:SetValueQuiet(opacity);panel.hudOpacityValue:SetText(opacity..'%')
        panel.hudXP:SetChecked(H.ShowXP())
        panel.hudTotal:SetChecked(H.TotalOnly())
        if panel.hudTTL then panel.hudTTL:SetChecked(H.ShowTTL()) end
        if panel.hudQuality and H.ShowQuality then panel.hudQuality:SetChecked(H.ShowQuality()) end
        if panel.hudMouseover and H.Mouseover then panel.hudMouseover:SetChecked(H.Mouseover()) end
        if panel.hudCombat and H.HideInCombat then panel.hudCombat:SetChecked(H.HideInCombat()) end
        if panel.layoutButtons and H.CycleOn then
            for key,b in pairs(panel.layoutButtons) do
                local name=key=='vertical' and 'Vertical' or key=='micro' and 'Micro' or 'Horizontal'
                local on=H.CycleOn(key)
                b:SetText((on and '|cffd9a06b» ' or '|cff8a8a8e')..name..(on and ' «' or '')..'|r')
            end
        end
        if panel.passive then panel.passive:SetChecked(NgcFarmDB.passive~=false) end
    end
    if panel.styleButtons and ns.MapOverlay then
        local style=ns.MapOverlay.Style()
        for key,b in pairs(panel.styleButtons) do
            local name=key=='circles' and 'Circle per spawn' or 'Outline of the area'
            b:SetText((key==style and '|cffd9a06b» ' or '|cffd0d0d0')..name..(key==style and ' «' or '')..'|r')
        end
    end
    if panel.killNote and ns.Kills then
        panel.killNote:SetText(UI.KillSummary(ns.Kills.Summary()))
    end
    self:LayoutOptions()                 -- the notes above may have changed height
end

-- Mobs of a farm: a portrait (left-click: Wowhead Forever link), name and kills (saved, and this
-- session while it is continued); X (after a confirmation) deletes what the mob brought into this
-- farm. 3.2: there is no Restore and no row for a removed mob; it comes back only with new kills.
UI.REMOVE_MOB_TEXT='Remove this NPC and its recorded loot from this farm?'
UI.REMOVE_MOB_NOTE='Global kill counts will remain unchanged.'
function UI.RemoveMobNow(farmID,key)
    local ok,why=ns.Recorder.RemoveMob(farmID,key)
    if not ok and why and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r: '..why) end
    UI:Refresh()
    return ok
end
-- X on a mob: a short confirmation first (refused at once while the farm is being recorded).
function UI.ConfirmRemoveMob(farmID,key,name)
    local R=ns.Recorder
    local can,why=R.CanRemove(farmID)
    if not can then
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r: '..why) end
        return false
    end
    if type(StaticPopupDialogs)~='table' or type(StaticPopup_Show)~='function' then return false end
    StaticPopupDialogs.NGCFARM_REMOVE_MOB=StaticPopupDialogs.NGCFARM_REMOVE_MOB or {
        text='%s', button1='Remove', button2=CANCEL or 'Cancel', timeout=0, whileDead=true, hideOnEscape=true, showAlert=true,
        OnAccept=function(_,data) if type(data)=='table' then UI.RemoveMobNow(data.farmID,data.key) end end,
    }
    local text=(name and ('|cffececec'..tostring(name)..'|r\n\n') or '')..UI.REMOVE_MOB_TEXT..'\n'..UI.REMOVE_MOB_NOTE
    local dialog=StaticPopup_Show('NGCFARM_REMOVE_MOB',text,nil,{farmID=farmID,key=key})
    if dialog and type(dialog)=='table' then dialog.data={farmID=farmID,key=key} end
    return true
end
UI.MOB_ROW_H,UI.PORTRAIT=46,38
function UI:FillMembers(row,y)
    local group=panel.members
    group:Show();place(group,0,y)
    local offset=30
    local f=row.custom
    local names={}
    for _,member in ipairs(row.members or {}) do names[member.name or '?']=(names[member.name or '?'] or 0)+1 end
    local list={}
    for _,m in ipairs(row.members or {}) do list[#list+1]=m end
    for i,member in ipairs(list) do
        local b=group.rows[i]
        if not b then
            b=CreateFrame('Frame',nil,group);b:SetWidth(638)
            b.portrait=ns.Media.Button(b,UI.PORTRAIT);place(b.portrait,4,(UI.MOB_ROW_H-UI.PORTRAIT)/2)
            b.title=label(b,'',50,-6,296,14);try(b.title,'SetWordWrap',false);try(b.title,'SetMaxLines',1)
            b.value=label(b,'',354,-6,250,14);b.value:SetJustifyH('RIGHT')
            b.info=label(b,'',50,-26,560,12);b.info:SetTextColor(.58,.58,.6);try(b.info,'SetWordWrap',false)
            -- X deletes the mob's data from this farm (after a confirmation).
            b.remove=button(b,'X',614,-5,20,function(self)
                if self.farmID and self.key~=nil then UI.ConfirmRemoveMob(self.farmID,self.key,self.name) end
            end)
            b.remove:SetHeight(20);b.remove:Hide()
            b.remove:SetScript('OnEnter',function(self) tooltip(self,'Remove this mob',{'Deletes its kills, loot, coins and map points from this farm.',{'A later kill adds it again (new numbers only). K counts and other farms stay.',note=true,more=true}}) end)
            b.remove:SetScript('OnLeave',function() GameTooltip:Hide() end)
            group.rows[i]=b
        end
        b:Show();place(b,0,offset)
        do
            b.spot=member.spot or {id=member.id,name=member.name}
            ns.Media.SetNPC(b.portrait,member.id,b.spot.name)
            -- Two mobs with one name (different NPC ids) stay apart: the id is shown.
            local twin=(names[member.name or '?'] or 0)>1 and type(member.id)=='number' and member.id>0
            b.title:SetText(tostring(b.spot.name)..(twin and ('  |cff8f8f94#'..member.id..'|r') or ''))
            b.remove:Show();b.remove.farmID=f.id;b.remove.key=member.id and member.id~=0 and member.id or member.name;b.remove.name=b.spot.name
            b.value:SetWidth(250);place(b.value,354,6)
            -- My kills of this NPC (saved); while continuing this farm: saved + this session.
            local live=ns.Recorder.SessionKillsOf(f.id,b.remove.key)
            b.value:SetText(live>0 and string.format('%d saved + %d this session = |cffd9a06b%d|r',member.kills,live,member.kills+live)
                or ('|cff8f8f94my kills:|r '..member.kills))
            b.info:SetText(string.format('%.0f kills/h in the recording',member.kills*3600/math.max(f.seconds or 0,60))
                ..(member.seen and string.format('  •  seen %d',member.seen) or ''))
        end
        b:SetHeight(UI.MOB_ROW_H);offset=offset+UI.MOB_ROW_H
    end
    for i=#list+1,#group.rows do
        local r=group.rows[i]
        r:Hide();r.spot=nil;r.remove.key=nil;r.remove.name=nil;ns.Media.Clear(r.portrait)
    end
    group:SetHeight(offset)
    return y+offset+14
end

-- My drop of a farm: a short line over the loot table (how many sources), its sample in the
-- tooltip; only the notes that apply to this farm.
function UI.DropSample(f,row)
    local R=ns.Recorder
    if not f.drop then
        return {text='My drop: no loot observations yet',title='My drop',lines={'Not enough source data.','Continue recording to collect them.'}}
    end
    local t=R.DropTotals(f.drop)
    local lines={'Share of observed sources that had the item.','Your sample, not the official drop rate.'}
    if t.obs<(R.SMALL_SAMPLE or 20) then lines[#lines+1]={'Small sample.',warn=true} end
    if t.group>0 then lines[#lines+1]='Corpses looted in a group are not counted.' end
    local missing=(row.routeKills or 0)-t.kills
    if missing>0 then lines[#lines+1]=string.format('%d earlier kills have no loot observations.',missing) end
    return {text=string.format('My drop: %d source%s observed',t.obs,t.obs==1 and '' or 's')..(t.skin>0 and string.format('  •  %d skinned',t.skin) or ''),
        title='My drop',lines=lines}
end

-- Tooltip of the map points (farm details).
function UI.MapPointLines()
    return {string.format('Places where you killed or saw these mobs. Kills and sightings within %d yd count as one point.',ns.Recorder.SPAWN_MERGE),
        'A sighting is where you stood when the nameplate appeared, so points are approximate.'}
end

-- The cards grow with their longest caption (a long translation wraps inside the card instead
-- of running out of it); returns the height of the row of cards.
function UI:FitCards()
    local h=78
    for _,card in ipairs(panel.cards) do
        h=math.max(h,57+textHeight(card.caption,180)+9)
    end
    for _,card in ipairs(panel.cards) do card:SetHeight(h) end
    panel.stats:SetHeight(h)
    return h
end

-- Tooltips of the three cards of a farm (values from the row and the grade table).
function UI.CustomCardTips(row,f,live)
    local R=ns.Recorder
    local est={'Coins + Loot per recorded hour, at current prices.',
        {'Loot is an estimate, not gold sold.',note=true}}
    if (row.excludedCount or 0)>0 then est[#est+1]='Includes items removed from the list.' end
    if (row.missing or 0)>0 then est[#est+1]={row.missing..' item'..(row.missing==1 and '' or 's')..' without a price add nothing.',warn=true} end
    local kph={'Your kills divided by the recorded time.'}
    if (row.coinsPerHour or 0)>0 then kph[#kph+1]='Coins: '..money(row.coinsPerHour)..'/h' end
    local kills=live and (live.saved+live.session) or row.routeKills or 0
    local seconds=(f.seconds or 0)+(live and live.seconds or 0)
    local grade=live and R.Grade(kills,seconds) or row.grade
    local nextGrade=R.NextGrade and R.NextGrade(grade)
    local sample
    if nextGrade then
        sample={'Next: '..nextGrade.name,string.format('Kills: %d / %d',kills,nextGrade.kills),
            string.format('Time: %d / %d min',math.floor(seconds/60),nextGrade.minutes)}
    else sample={'Highest grade reached.'} end
    sample[#sample+1]={'Only your own recorded kills and time count.',note=true,more=true}
    if R.GradeThresholds then sample[#sample+1]={'Grades (kills and minutes): '..R.GradeThresholds()..'.',note=true,more=true} end
    return {
        function(self) tooltip(self,'Gold / hour',est) end,
        function(self) tooltip(self,'Kills / hour',kph) end,
        function(self) tooltip(self,'Sample: '..grade.name,sample) end,
    }
end

-- A farm: what was actually killed and looted, valued at current prices.
function UI:CustomDetails(row)
    local f=row.custom
    self:ShowWaypoint(row)
    panel.routeTitle:Show()
    local active=ns.Session and ns.Session.ActiveFarm and ns.Session.ActiveFarm()
    local isActive=active~=nil and active.key=='c'..f.id
    local y=flow(panel.routeTitle,ns.Recorder.GradeIcon(row.grade,18)..' '..f.name..' • farm'..(isActive and ' |cffd9a06b(active)|r' or ''),0,2)+10
    panel.detail:SetWidth(430)
    local detailY=y
    local lines={(f.zone or '?')..'   •   recorded '..stamp(f.started or 0)..'   •   '..duration(f.seconds)..' h',
        string.format('%d NPC types   •   %d kills   •   %d mobs seen',#row.members,row.routeKills,row.seenCount or 0)}
    if #row.members==0 then lines[#lines+1]='|cffd9a06bNo mobs on this farm now.|r Continue recording here to add new kills.' end
    local unsure=ns.Recorder.UncertainOf and ns.Recorder.UncertainOf(f)
    if unsure and (unsure.pieces>0 or unsure.coins>0 or xpShown()) then
        local parts={}
        if unsure.pieces>0 then parts[#parts+1]=string.format('%s item%s',thousands(unsure.pieces),unsure.pieces==1 and '' or 's') end
        if unsure.coins>0 then parts[#parts+1]=money(unsure.coins)..' coins' end
        if unsure.xp>0 and xpShown() then parts[#parts+1]=thousands(unsure.xp)..' XP' end
        lines[#lines+1]='|cff8f8f94Not counted: '..table.concat(parts,', ')..' of unknown source, from sessions with a removed mob.|r'
    end
    if type(f.legacy)=='table' and f.legacy.source=='import' then
        lines[#lines+1]=string.format('|cffffc470Imported numbers (not yours, not used): %d kills, %d min.|r',f.legacy.killCount or 0,math.floor((f.legacy.seconds or 0)/60))
    elseif type(f.legacy)=='table' and f.legacy.source=='observed' then
        lines[#lines+1]='|cff8f8f94Converted from an archived farm. Older drop data of its mobs is kept, not used.|r'
    end
    y=flow(panel.detail,table.concat(lines,'\n'),0,y)+10
    -- Points drawn on the map: a short count at the right, how they are made in its tooltip.
    panel.mapPoints:Show();panel.mapPointsHover:Show();place(panel.mapPoints,438,detailY+2)
    panel.mapPoints:SetText(string.format('%d point%s on the map',row.spawnCount or 0,(row.spawnCount or 0)==1 and '' or 's'))
    local w=try(panel.mapPoints,'GetStringWidth')
    panel.mapPointsHover:SetSize(math.min(204,math.max(40,(type(w)=='number' and w or 200)+4)),18)
    -- Farm name: edit and press Enter (or Rename).
    local box=panel.customName
    box:Show();place(box,0,y);box.farmID=f.id
    if not (box.edit.HasFocus and box.edit:HasFocus()) then box.edit:SetText(f.name) end
    y=y+38
    panel.stats:Show();place(panel.stats,0,y)
    local cards=panel.cards
    local mark=(row.missing or 0)>0 and ' |cffffc470*|r' or ''
    cards[1].title:SetText('GOLD / HOUR');cards[1].value:SetText(money(row.perHour)..mark)
    cards[1].caption:SetText('Coins + loot you recorded')
    cards[2].title:SetText('KILLS / HOUR');cards[2].value:SetText(string.format('%.0f',row.killsPerHour))
    cards[2].caption:SetText(xpShown() and (row.xpPerHour or 0)>0 and (thousands(row.xpPerHour)..' XP/h') or ((row.coinsPerHour or 0)>0 and ('coins '..money(row.coinsPerHour)..'/h') or ''))
    cards[3].title:SetText('SAMPLE');cards[3].value:SetText(ns.Recorder.GradeIcon(row.grade,16)..' '..row.grade.name)
    cards[3].caption:SetText(row.routeKills..' kills  •  '..math.floor((f.seconds or 0)/60)..' min')
    -- The active farm: saved + this session (added by itself when the session ends).
    local live=ns.Recorder.IsTracking and ns.Recorder.IsTracking(f.id) and ns.Recorder.KillStatus()
    if live then
        local g=ns.Recorder.Grade(live.saved+live.session,(f.seconds or 0)+(live.seconds or 0))
        cards[3].value:SetText(ns.Recorder.GradeIcon(g,16)..' '..g.name)
        cards[3].caption:SetText(string.format('%d kills  •  %d min',live.saved+live.session,math.floor(((f.seconds or 0)+(live.seconds or 0))/60)))
    end
    local tips=UI.CustomCardTips(row,f,live)
    for i=1,3 do cards[i].tip=tips[i] end
    y=y+UI:FitCards()+13
    -- Only what applies to this farm's data right now.
    local warnings={}
    if row.missing>0 then warnings[#warnings+1]='No price for '..row.missing..' item'..(row.missing==1 and '' or 's')..': the values are incomplete (*).' end
    if row.stale>0 then warnings[#warnings+1]='Outdated AH price for '..row.stale..' item'..(row.stale==1 and '' or 's')..'.' end
    if #warnings>0 then panel.warnings:Show();y=flow(panel.warnings,table.concat(warnings,'\n'),0,y)+10 end
    if #row.members>0 then y=self:FillMembers(row,y) else panel.members:Hide() end
    panel.split:Show()
    local split='Collected: Coins '..money(row.coins)..'  •  Loot '..money(row.lootValue)..mark..'  •  Total '..money(row.total)..mark
    y=flow(panel.split,split,0,y)+16
    -- My drop per item: raw counts of the farm's observed sources (Recorder.MyDrop).
    for _,d in ipairs(row.details) do d.drop=ns.Recorder.MyDrop(f,d.item.id) end
    local lootGroup=panel.groups.loot
    lootGroup.title:SetText('Loot  |cff8f8f94'..#row.details..' item'..(#row.details==1 and '' or 's')..'|r')
    y=self:FillGroup(lootGroup,row.details,row.listedValue,y,f.id,
        (row.excludedCount or 0)>0 and 'No items left on this farm\'s list.' or 'No items recorded on this farm yet.',
        UI.DropSample(f,row))
    local del=panel.customDelete
    del:Show()
    if del.farmID~=f.id then del.confirmAt=nil end
    del.farmID=f.id;UI.PaintDelete(del,'Delete this farm')
    panel.customExport:Show();panel.customExport.farmID=f.id
    local Rec=ns.Recorder
    panel.customContinue:Show();panel.customContinue.farmID=f.id
    panel.customContinue:SetEnabled((Rec.Enabled() and not Rec.IsRecording()) and true or false)
    UI.PlaceFarmFooter(y)
    -- A folded / opened category moves only these buttons and the page height (no redraw).
    lootGroup.onResize=UI.FarmLootResized
    y=y+37
    if ns.MobMarkers then
        local ids={}
        for _,m in ipairs(row.members) do if type(m.id)=='number' and m.id>0 then ids[#ids+1]=m.id end end
        table.sort(ids);ns.MobMarkers:SetRouteNPCs(ids)
    end
    panel.content:SetHeight(math.max(390,y+12))
end
-- The buttons under a farm's loot list at y, the page height after them; the scroll position is
-- clamped when the page got shorter (no empty space left at the bottom).
function UI.PlaceFarmFooter(y)
    place(panel.customDelete,0,y);place(panel.customExport,230,y);place(panel.customContinue,390,y)
    panel.content:SetHeight(math.max(390,y+37+12))
    local scroll=panel.scroll
    if scroll then
        local max=math.max(0,(panel.content:GetHeight() or 0)-(scroll:GetHeight() or 0))
        if (scroll:GetVerticalScroll() or 0)>max then scroll:SetVerticalScroll(max) end
    end
end
function UI.FarmLootResized(group,height) UI.PlaceFarmFooter(group.y0+height+18) end

-- Two clicks to delete (a farm or an archived farm): the first arms the button for a few seconds.
UI.DELETE_CONFIRM=5
function UI.PaintDelete(b,text)
    local now=type(GetTime)=='function' and GetTime() or 0
    local armed=b.confirmAt and now>=b.confirmAt and now-b.confirmAt<=UI.DELETE_CONFIRM
    if not armed then b.confirmAt=nil end
    b:SetText(armed and '|cffff8a7aClick again to delete|r' or text)
end
function UI.ConfirmDelete(b)
    local now=type(GetTime)=='function' and GetTime() or 0
    if b.confirmAt and now>=b.confirmAt and now-b.confirmAt<=UI.DELETE_CONFIRM then b.confirmAt=nil;return true end
    b.confirmAt=now
    return false
end

-- An archived farm (a farm of the removed 2.x generator that was chosen or active): its mobs and
-- zone only. Convert to farm makes a farm of yours from them (its sample starts at zero).
function UI:ArchiveDetails(row)
    local e=row.archived
    self:ShowWaypoint(nil)
    panel.routeTitle:Show()
    local y=flow(panel.routeTitle,tostring(e.name)..' • archived farm',0,2)+10
    panel.detail:SetWidth(638)
    local names={}
    for _,n in ipairs(e.npcs or {}) do names[#names+1]=(ns.Recorder.NPCName(n.id) or n.name or ('NPC '..tostring(n.id))) end
    local _,legacyKills=ns.Recorder.LegacyObserved(e.npcs)
    local lines={(e.zone or 'Zone unknown')..'   •   archived '..stamp(e.archivedAt or 0),
        'Mobs: '..(#names>0 and table.concat(names,', ') or '—'),
        '|cff8f8f94From the generated farm list of NgcFarm 2.x. Not your recording: no sample, no drop chance, no forecast.|r'}
    if legacyKills>0 then lines[#lines+1]=string.format('|cff8f8f94Older drop data of these mobs: %d looted kills (kept, not used).|r',legacyKills) end
    y=flow(panel.detail,table.concat(lines,'\n'),0,y)+16
    panel.archiveConvert:Show();place(panel.archiveConvert,0,y);panel.archiveConvert.archiveID=e.id
    local del=panel.archiveDelete
    del:Show();place(del,190,y)
    if del.archiveID~=e.id then del.confirmAt=nil end
    del.archiveID=e.id;UI.PaintDelete(del,'Delete')
    y=y+37
    panel.content:SetHeight(math.max(390,y+12))
end

function UI:Details(row,emptyMessage)
    if ns.MapOverlay and not (row and row.archived) then ns.MapOverlay:SetRow(row) end
    for _,widget in ipairs(panel.detailWidgets) do widget:Hide() end
    panel.detail:Show();panel.detail:SetWidth(638)
    for _,card in ipairs(panel.cards) do card.tip=nil end
    if row and row.archived then return self:ArchiveDetails(row) end
    if row and row.custom then return self:CustomDetails(row) end
    UI.tooltipCell=nil;GameTooltip:Hide()
    flow(panel.detail,emptyMessage or 'No farms yet.',0,12)
    panel.content:SetHeight(390)
    panel.scroll:SetVerticalScroll(0)
end

UI.EMPTY_FARMS='No saved farms yet.'
-- Farms page (3.0.2): the list of your farms (search, scroll, Record a farm, Import, the archive) or
-- one farm's details with Back to farms, in the same main area. panel.mode = 'list' | 'detail';
-- the search text, the list's scroll position and the farm last opened stay while you look at a
-- farm or another page. Looking never activates a farm, resets a session or starts a recording.
function UI:FarmsLayout(detail)
    for _,w in ipairs(panel.listWidgets) do if detail then w:Hide() else w:Show() end end
    if detail and panel.sortMenu then panel.sortMenu:Hide() end
    if detail then panel.backButton:Show();panel.scroll:Show() else panel.backButton:Hide();panel.scroll:Hide() end
    if detail then panel.archiveButton:Hide();panel.listEmpty:Hide() end      -- (the list shows them as needed)
end

-- Rows that match the search (name or zone, any case, plain text).
function UI.MatchesSearch(row,text)
    if type(text)~='string' or text=='' then return true end
    text=text:lower()
    local name=tostring(row.spot and row.spot.name or ''):lower()
    local zone=tostring(row.spot and row.spot.zone or ''):lower()
    return name:find(text,1,true)~=nil or zone:find(text,1,true)~=nil
end

-- 3.1: order of the farm list (NgcFarmDB.farmSort, kept over /reload). Gold / h is the value each
-- row shows (Recorder.Evaluate: the same prices, AH cut, exclusions and recorded time), compared as
-- numbers; farms without a computable gold/h go last in both directions; ties: name, then farm id.
-- Names: any case, the saved names are not changed. Search filters first, then the rows are sorted.
UI.FARM_SORTS={
    {key='gold_desc',text='Gold / h: High to low'},
    {key='gold_asc',text='Gold / h: Low to high'},
    {key='name_asc',text='Name: A–Z'},
    {key='name_desc',text='Name: Z–A'},
}
UI.DEFAULT_SORT='gold_desc'
function UI.FarmSort()
    local key=type(NgcFarmDB)=='table' and NgcFarmDB.farmSort
    for _,o in ipairs(UI.FARM_SORTS) do if o.key==key then return key,o.text end end
    return UI.DEFAULT_SORT,UI.FARM_SORTS[1].text
end
function UI.SetFarmSort(key)
    for _,o in ipairs(UI.FARM_SORTS) do
        if o.key==key then
            NgcFarmDB.farmSort=key
            if panel and panel.sortMenu then panel.sortMenu:Hide() end
            UI:Refresh()
            return true
        end
    end
    return false
end
function UI.SortFarmRows(rows,mode)
    mode=mode or UI.FarmSort()
    local byGold,desc=mode:find('^gold')~=nil,mode:find('_desc$')~=nil
    -- Values are prepared once, before sorting (no prices are read in the comparator).
    for _,r in ipairs(rows) do
        r.sortName=tostring(r.spot and r.spot.name or ''):lower()
        r.sortID=tonumber(r.custom and r.custom.id or r.archived and r.archived.id) or 0
        r.sortGold=r.custom and r.goldPerHour or nil
    end
    table.sort(rows,function(a,b)
        if byGold then
            local va,vb=a.sortGold,b.sortGold
            if va~=vb then
                if va==nil then return false end
                if vb==nil then return true end
                if desc then return va>vb end
                return va<vb
            end
            if a.sortName~=b.sortName then return a.sortName<b.sortName end
        elseif a.sortName~=b.sortName then
            if desc then return a.sortName>b.sortName end
            return a.sortName<b.sortName
        end
        return a.sortID<b.sortID
    end)
    return rows
end

function UI:Refresh()
    if not panel or not panel:IsShown() then return end
    UI.dirty=false
    if panel.tab=='history' then panel.dataStatus:SetText(self:DataStatusText());self:RefreshHistory();return end
    if panel.tab=='options' then panel.dataStatus:SetText(self:DataStatusText());self:RefreshOptions();return end
    if panel.tab=='toploot' then panel.dataStatus:SetText(self:DataStatusText());if ns.TopLootUI then ns.TopLootUI.Refresh() end;return end
    if panel.tab:find('^module:') then return end                 -- a module page is open
    panel.dataStatus:SetText(self:DataStatusText())
    local R=ns.Recorder
    local archivedList=R.Archived and R.Archived() or {}
    if #archivedList==0 then panel.view='farms' end
    local archive=panel.view=='archive'
    local farms=R.List()
    local options={fee=NgcFarmDB.fee,vendorOnly=panel.vendor:GetChecked() and true or false}
    NgcFarmDB.vendorOnly=options.vendorOnly
    local all={}
    if archive then
        for _,e in ipairs(archivedList) do all[#all+1]={archived=e,spot={id='a'..tostring(e.id),name=e.name,zone=e.zone or '?'}} end
    else
        for _,farm in ipairs(farms) do all[#all+1]=R.Evaluate(farm,options) end
    end
    if UI.pendingSelect then panel.selected,UI.pendingSelect=UI.pendingSelect,nil end   -- the farm just saved / imported
    local recording=R.IsRecording()
    -- A farm's details: the farm opened, while it still exists (deleted: back to the list).
    if panel.mode=='detail' then
        local row
        for _,r in ipairs(all) do if r.spot.id==panel.selected then row=r end end
        if row and not (recording and row.custom) then
            self:FarmsLayout(true)
            self:PaintSidebar()
            return self:Details(row)
        end
        panel.mode='list'
    end
    self:FarmsLayout(false)
    local text=panel.search and panel.search:GetText() or ''
    local rows={}
    for _,r in ipairs(all) do if UI.MatchesSearch(r,text) then rows[#rows+1]=r end end
    local sortKey,sortText=UI.FarmSort()
    UI.SortFarmRows(rows,sortKey)
    if panel.sortButton then panel.sortButton:SetText('Sort: '..sortText) end
    panel.listTitle:SetText(archive and 'ARCHIVED FARMS' or 'YOUR FARMS')
    panel.listHint:SetText(recording and not archive and '|cffff8a8aRecording a farm: farms open again after Stop.|r'
        or archive and 'Generated farms of 2.x: preview, convert or delete' or 'Click a farm for its details  •  right-click: map')
    panel.archiveButton:SetText(archive and 'Back to your farms' or ('Archived farms ('..#archivedList..')'))
    if #archivedList>0 or archive then panel.archiveButton:Show() else panel.archiveButton:Hide() end
    panel.recordButton:SetEnabled((R.Enabled() and not recording) and true or false)
    panel.status:SetText(string.format('%d farm%s  •  %s  •  AH cut %.0f%%%s',#farms,#farms==1 and '' or 's',
        ns.Prices.SOURCE_NAMES[ns.Prices.Source()] or '?',(NgcFarmDB.fee or .05)*100,options.vendorOnly and '  •  vendor prices only' or ''))
    if panel.searchHint then if text=='' then panel.searchHint:Show() else panel.searchHint:Hide() end end
    self:PaintSidebar()
    local shown=math.min(#rows,UI.MAX_LIST)
    for i=1,shown do self:ListRow(i) end
    for i,b in ipairs(panel.rows) do
        local row=i<=shown and rows[i] or nil
        if row then
            b:Show();b.row=row
            if row.archived then
                local n=#(row.archived.npcs or {})
                b.title:SetText('|cffb0b0b4'..tostring(row.spot.name)..'|r')
                b.subtitle:SetText(row.spot.zone)
                b.value:SetText(n..' mob'..(n==1 and '' or 's')..'  •  not your recording')
                b.avg:SetText('|cff8f8f94archived|r');b.kph:SetText('')
            else
                b.title:SetText(ns.Recorder.GradeIcon(row.grade,14)..' |cffececec'..row.spot.name..'|r')
                b.subtitle:SetText(row.spot.zone)
                b.value:SetText(row.grade.name..' sample  •  '..row.routeKills..' kills  •  '..duration(row.custom.seconds)..' h')
                b.avg:SetText(UI.AverageText(row)..(row.missing>0 and ' *' or ''))
                b.kph:SetText(string.format('%.0f kills/h',row.killsPerHour))
            end
            if row.spot.id==panel.selected then b.selected:Show() else b.selected:Hide() end
        else b:Hide();b.row=nil;b.selected:Hide() end
    end
    panel.listContent:SetHeight(math.max(panel.listScroll:GetHeight(),shown*UI.ROW_STEP))
    if #rows>shown then panel.listHint:SetText(string.format('First %d of %d  •  ',shown,#rows)..panel.listHint:GetText()) end
    -- The scroll position stays (only kept inside a shorter list).
    panel.listScroll:SetVerticalScroll(math.min(panel.listScroll:GetVerticalScroll(),math.max(0,panel.listContent:GetHeight()-panel.listScroll:GetHeight())))
    if #all==0 then
        panel.listEmpty:SetText(archive and 'The archive is empty.' or UI.EMPTY_FARMS
            ..'\n|cff8f8f94Record a farm above (or Rec in the session window), farm, then Stop and save.|r');panel.listEmpty:Show()
    elseif #rows==0 then panel.listEmpty:SetText('No farms match "'..text..'".');panel.listEmpty:Show()
    else panel.listEmpty:Hide() end
end

-- After saving a recording (or importing a farm): its details on the Farms page, drawn on the map.
-- A recording that saved nothing leaves the previous choice in place.
function UI:ShowRecorded(farm)
    if type(farm)~='table' or not farm.id then return end
    NgcFarmDB.mapSpot='c'..farm.id
    UI.pendingSelect='c'..farm.id
    if panel then panel.view,panel.mode='farms','detail' end
    if ns.MapOverlay then ns.MapOverlay.row=nil end      -- rebuilt from mapSpot until the window sets it
end

-- Gold per hour shown for each farm (coins + loot of the recording); "—" when it cannot be computed.
function UI.AverageText(row)
    local v=row.goldPerHour
    if row.custom and v==nil then return '|cff8f8f94— /h|r' end
    return v and (money(v)..'/h') or ''
end

UI.MAX_LIST,UI.LIST_W,UI.ROW_H,UI.ROW_STEP=200,960,46,48
-- One row of the farm list (created as needed): grade icon and name, zone, sample and kills, gold/h
-- and kills/h. Left-click opens the farm's details, right-click previews its area on the map.
function UI:ListRow(i)
    if panel.rows[i] then return panel.rows[i] end
    local listContent=panel.listContent
    local W,H=UI.LIST_W-24,UI.ROW_H
    local b=CreateFrame('Button',nil,listContent);b:SetPoint('TOPLEFT',0,-(i-1)*UI.ROW_STEP);b:SetSize(W,H)
    local bg=b:CreateTexture(nil,'BACKGROUND');bg:SetAllPoints();bg:SetColorTexture(.10,.10,.11,.9)
    b.selected=b:CreateTexture(nil,'ARTWORK');b.selected:SetAllPoints();b.selected:SetColorTexture(gold[1],gold[2],gold[3],.14);b.selected:Hide()
    local bar=b:CreateTexture(nil,'OVERLAY');bar:SetPoint('TOPLEFT');bar:SetSize(3,H);bar:SetColorTexture(gold[1],gold[2],gold[3],1)
    b.selected.bar=bar;bar:Hide()
    local show,hide=b.selected.Show,b.selected.Hide
    b.selected.Show=function(self) show(self);bar:Show() end
    b.selected.Hide=function(self) hide(self);bar:Hide() end
    b:SetHighlightTexture(WHITE)
    local hl=try(b,'GetHighlightTexture');if hl then try(hl,'SetVertexColor',1,1,1,.05) end
    b.title=label(b,'',12,-7,380,14);try(b.title,'SetWordWrap',false);try(b.title,'SetMaxLines',1)
    b.subtitle=label(b,'',12,-27,380,12);b.subtitle:SetTextColor(.58,.58,.6);try(b.subtitle,'SetWordWrap',false)
    b.value=label(b,'',404,-16,300,12);try(b.value,'SetWordWrap',false)
    b.avg=label(b,'',W-220,-7,208,13);b.avg:SetJustifyH('RIGHT');b.avg:SetTextColor(gold[1],gold[2],gold[3])
    b.kph=label(b,'',W-220,-27,208,12);b.kph:SetJustifyH('RIGHT');b.kph:SetTextColor(.58,.58,.6)
    try(b,'RegisterForClicks','LeftButtonUp','RightButtonUp')
    b:SetScript('OnClick',function(self,mouse)
        -- Right-click: preview the farm's area on the world map (the choice stays as it is).
        if mouse=='RightButton' then if self.row and self.row.custom and ns.MapOverlay then ns.MapOverlay:Preview(self.row) end return end
        if ns.Recorder and ns.Recorder.IsRecording() and not (self.row and self.row.archived) then return end   -- not while recording
        if self.row then panel.selected,panel.mode=self.row.spot.id,'detail';panel.scroll:SetVerticalScroll(0);UI:Refresh() end
    end)
    panel.rows[i]=b
    return b
end

-- Sidebar entry: full-width, text on the left, accent bar when active.
local function navButton(parent,text,y,fn)
    local b=CreateFrame('Button',nil,parent)
    b:SetPoint('TOPLEFT',0,y);b:SetSize(230,34)
    if type(b.CreateFontString)=='function' and type(b.SetFontString)=='function' then
        local fs=b:CreateFontString(nil,'OVERLAY','GameFontHighlight')
        fs:SetPoint('LEFT',28,0);try(fs,'SetFont',STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF',13);try(fs,'SetJustifyH','LEFT')
        b:SetFontString(fs)
    end
    b.bg=b:CreateTexture(nil,'BACKGROUND');b.bg:SetAllPoints();b.bg:SetColorTexture(gold[1],gold[2],gold[3],.13);b.bg:Hide()
    b.bar=b:CreateTexture(nil,'ARTWORK');b.bar:SetPoint('TOPLEFT');b.bar:SetSize(3,34);b.bar:SetColorTexture(gold[1],gold[2],gold[3],1);b.bar:Hide()
    b:SetHighlightTexture(WHITE)
    local hl=try(b,'GetHighlightTexture');if hl then try(hl,'SetVertexColor',1,1,1,.05) end
    b:SetText(text);b:SetScript('OnClick',fn)
    return b
end
local function setActive(b,on)
    if not b or not b.bg then return end
    if on then b.bg:Show();b.bar:Show() else b.bg:Hide();b.bar:Hide() end
end
UI.SetActive=setActive
UI.NavButton=navButton

UI.MIN_SCALE,UI.MAX_SCALE=.6,1.5
-- Window scale (header slider), on top of the fit-to-screen scale. Saved.
function UI:ApplyScale(value,save)
    if not panel then return end
    value=tonumber(value) or 1
    value=math.max(UI.MIN_SCALE,math.min(UI.MAX_SCALE,math.floor(value*20+.5)/20))
    local fit=math.min(1,UIParent:GetWidth()/1310,UIParent:GetHeight()/840)
    local old=try(panel,'GetScale') or 1
    local new=fit*value
    if panel.scalePct then panel.scalePct:SetText(string.format('%d%%',math.floor(value*100+.5))) end
    if save then NgcFarmDB.windowScale=value end
    if math.abs(new-old)<1e-6 then return value end
    -- Keep the top-left corner where it is (otherwise the window jumps).
    local left,top=try(panel,'GetLeft'),try(panel,'GetTop')
    panel:SetScale(new)
    if left and top then
        panel:ClearAllPoints();panel:SetPoint('TOPLEFT',UIParent,'BOTTOMLEFT',left*old/new,top*old/new)
        NgcFarmDB.window={'TOPLEFT','BOTTOMLEFT',left*old/new,top*old/new}
    end
    return value
end

function UI:CreatePanel()
    if panel then return end
    panel=CreateFrame('Frame','NgcFarmPanel',UIParent,'BackdropTemplate')
    panel:SetSize(1290,820);panel:SetPoint('CENTER');panel:SetFrameStrata('DIALOG')
    panel:SetClampedToScreen(true);panel:SetMovable(true);panel:EnableMouse(true);panel:RegisterForDrag('LeftButton')
    skin(panel,THEME.bg,THEME.line)
    panel:SetScript('OnDragStart',function(self) self:StartMoving() end)
    panel:SetScript('OnDragStop',function(self)
        self:StopMovingOrSizing()
        local p,_,rp,x,y=self:GetPoint();NgcFarmDB.window={p,rp,x,y}
    end)
    local saved=NgcFarmDB.window
    if type(saved)=='table' and type(saved[1])=='string' and type(saved[2])=='string' and type(saved[3])=='number' and type(saved[4])=='number' then
        local ok=pcall(function() panel:ClearAllPoints();panel:SetPoint(saved[1],UIParent,saved[2],saved[3],saved[4]) end)
        if not ok then panel:ClearAllPoints();panel:SetPoint('CENTER') end
    end

    -- Sidebar: logo, navigation (Farms, History, Settings), your farms, modules.
    local side=CreateFrame('Frame',nil,panel,'BackdropTemplate');side:SetPoint('TOPLEFT',1,-1);side:SetSize(230,818)
    skin(side,THEME.side,THEME.side)
    local edge=side:CreateTexture(nil,'ARTWORK');edge:SetPoint('TOPRIGHT');edge:SetSize(1,818);edge:SetColorTexture(THEME.line[1],THEME.line[2],THEME.line[3],1)
    panel.side=side
    panel.logo=side:CreateTexture(nil,'ARTWORK');panel.logo:SetSize(46,46);panel.logo:SetPoint('TOPLEFT',18,-20)
    try(panel.logo,'SetTexture',MEDIA..'logo.tga')
    panel.titleLabel=label(side,'NgcFarm',72,-24,150,25);panel.titleLabel:SetTextColor(gold[1],gold[2],gold[3])
    local tagline=label(side,'FARMING COMPANION',74,-54,150,9);tagline:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])
    local logoRule=side:CreateTexture(nil,'ARTWORK');logoRule:SetPoint('TOPLEFT',0,-90);logoRule:SetSize(229,1)
    logoRule:SetColorTexture(THEME.line[1],THEME.line[2],THEME.line[3],1)
    panel.tabs={}
    -- Farms is one button: its page lists your farms (the sidebar never grows with them).
    panel.tabs.farming=navButton(side,'Farms',-104,function() panel.view,panel.mode='farms','list';UI:SelectTab('farming') end)
    -- 3.3: Top loot (UI/TopLootPage.lua), the items worth farming from your own loot log.
    panel.tabs.toploot=navButton(side,'Top loot',-138,function() UI:SelectTab('toploot') end)
    panel.tabs.history=navButton(side,'History',-172,function() UI:SelectTab('history') end)
    panel.tabs.options=navButton(side,'Settings',-206,function() UI:SelectTab('options') end)
    local function section(text,y) local l=label(side,text,24,y,190,13);l:SetTextColor(gold[1],gold[2],gold[3]);return l end
    -- Modules: separate addons that add a page here (Modules.lua, NgcFarmAPI).
    panel.moduleTitle=section('Modules',UI.MODULES_Y)
    panel.moduleButtons={}
    panel.moduleEmpty=label(side,'No modules installed',28,UI.MODULES_Y-26,190,12);panel.moduleEmpty:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])
    panel.modulePages={}
    panel.version=label(side,'v'..(((C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata or function() end)(addon or 'NgcFarm','Version') or '3.0'),24,-792,190,11)
    panel.version:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])

    -- Header: page title, data status, window scale, close.
    panel.header=label(panel,'Farms',258,-22,600,30)
    panel.dataStatus=label(panel,'',260,-64,1000,12);panel.dataStatus:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])
    try(panel.dataStatus,'SetMaxLines',2)   -- the AH line; never runs into the content below
    -- Header tool: the session window button (the farm-area switch lives in Settings -> Map).
    panel.sessionButton=button(panel,'Session window',780,-22,150,function()
        if ns.SessionHUD then ns.SessionHUD:Toggle() end
        UI:PaintSidebar()
    end)
    panel.sessionButton:SetHeight(26)
    local scaleLabel=label(panel,'Window scale',948,-28,110,12);scaleLabel:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])
    local slider=slider(panel,1046,-31,120,UI.MIN_SCALE,UI.MAX_SCALE,.05)
    -- While the thumb is dragged only the percentage changes; the window is
    -- rescaled on release (rescaling under the cursor made it jump to the max).
    slider:SetScript('OnValueChanged',function(self,value)
        if self.quiet then return end
        self.pending=value
        local v=math.max(UI.MIN_SCALE,math.min(UI.MAX_SCALE,math.floor((tonumber(value) or 1)*20+.5)/20))
        if panel.scalePct then panel.scalePct:SetText(string.format('%d%%',math.floor(v*100+.5))) end
        if not (self.dragging or try(self,'IsDraggingThumb')) then UI:ApplyScale(value,true) end
    end)
    slider:SetScript('OnMouseDown',function(self) self.dragging=true end)
    slider:SetScript('OnMouseUp',function(self)
        self.dragging=false
        if self.pending then UI:ApplyScale(self.pending,true);self.pending=nil end
    end)
    panel.scaleSlider=slider
    panel.scalePct=label(panel,'100%',1176,-28,50,12)
    local close=button(panel,'X',1240,-18,30,function() panel:Hide() end);close:SetHeight(28)
    panel.closeButton=close
    local headRule=panel:CreateTexture(nil,'ARTWORK');headRule:SetPoint('TOPLEFT',231,-96);headRule:SetSize(1058,1)
    headRule:SetColorTexture(THEME.line[1],THEME.line[2],THEME.line[3],1)
    -- Footer: reload and close.
    local footRule=panel:CreateTexture(nil,'ARTWORK');footRule:SetPoint('TOPLEFT',231,-768);footRule:SetSize(1058,1)
    footRule:SetColorTexture(THEME.line[1],THEME.line[2],THEME.line[3],1)
    panel.reloadButton=button(panel,'Reload UI',258,-780,150,function() if type(ReloadUI)=='function' then ReloadUI() end end)
    panel.reloadButton:SetHeight(28)
    panel.footClose=button(panel,'Close',1100,-780,170,function() panel:Hide() end);panel.footClose:SetHeight(28)
    skin(panel.footClose,{.16,.11,.08,1},{gold[1],gold[2],gold[3],1})

    -- Body: the pages (positions below are relative to it).
    local body=CreateFrame('Frame',nil,panel);body:SetPoint('TOPLEFT',236,-30);body:SetSize(1040,740)
    panel.body=body

    -- Farms page, list: Record a farm / Import / the archive, search, a status line and your farms.
    panel.recordButton=button(body,'Record a farm',22,-85,150,function()
        local H=ns.SessionHUD
        if not H then return end
        H:SetVisible(true)
        H:RecClick()
        UI:Refresh()
    end)
    panel.recordButton:SetScript('OnEnter',function(self) tooltip(self,'Record a farm',{'Same as Rec in the session window: start a new recording, save the place you just farmed, or continue a farm here.'}) end)
    panel.recordButton:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.importButton=button(body,'Import',180,-85,90,function() UI:ImportFarm() end)
    panel.importButton:SetScript('OnEnter',function(self) tooltip(self,'Import a farm',{'Paste a farm code someone exported (NGCF1:...). Its numbers are kept apart: your sample starts at zero.'}) end)
    panel.importButton:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.archiveButton=button(body,'Archived farms',278,-85,190,function()
        panel.view=panel.view=='archive' and 'farms' or 'archive';panel.mode='list'
        panel.listScroll:SetVerticalScroll(0);UI:Refresh()
    end)
    panel.archiveButton:SetScript('OnEnter',function(self) tooltip(self,'Archived farms',{'Farms of the 2.x farm generator that you had chosen. Kept apart from your farms.'}) end)
    panel.archiveButton:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.archiveButton:Hide()
    panel.status=label(body,'',24,-157,980,13)
    panel.listTitle=label(body,'YOUR FARMS',24,-186,220,14);panel.listTitle:SetTextColor(unpack(gold))
    panel.listHint=label(body,'',24,-208,680,12);panel.listHint:SetTextColor(.58,.58,.6)
    -- Search: by name or zone; the text stays while you look at a farm or another page.
    local search=edit(body,UI.LIST_W-300,-85,300)
    try(search,'SetNumeric',false);try(search,'SetMaxLetters',40);try(search,'SetJustifyH','LEFT')
    search:SetScript('OnEnterPressed',function(self) self:ClearFocus() end)
    search:SetScript('OnTextChanged',function(_,user) if user then panel.listScroll:SetVerticalScroll(0);UI:Refresh() end end)
    panel.search=search
    panel.searchHint=label(body,'Search farms (name or zone)',UI.LIST_W-292,-89,284,12);panel.searchHint:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])
    -- Sort (beside the list heading): a compact button with its four choices below it.
    panel.sortButton=button(body,'Sort: '..UI.FARM_SORTS[1].text,UI.LIST_W-238,-182,238,function()
        if panel.sortMenu:IsShown() then panel.sortMenu:Hide() else panel.sortMenu:Show() end
    end)
    panel.sortButton:SetHeight(24)
    panel.sortButton:SetScript('OnEnter',function(self) tooltip(self,'Sort farms',{'Only this list. The order is kept.'}) end)
    panel.sortButton:SetScript('OnLeave',function() GameTooltip:Hide() end)
    local menu=CreateFrame('Frame',nil,body,'BackdropTemplate');menu:SetSize(238,4+#UI.FARM_SORTS*24)
    menu:SetPoint('TOPLEFT',UI.LIST_W-238,-207);skin(menu,THEME.side,THEME.controlEdge)
    try(menu,'SetFrameLevel',(body:GetFrameLevel() or 1)+40);try(menu,'EnableMouse',true)
    menu.options={}
    for i,o in ipairs(UI.FARM_SORTS) do
        local b=button(menu,o.text,2,-2-(i-1)*24,234,function() UI.SetFarmSort(o.key) end)
        b:SetHeight(24);skin(b,THEME.side,THEME.side);b.key=o.key
        menu.options[i]=b
    end
    menu:Hide()
    panel.sortMenu=menu

    panel.rows={}
    local listScroll=CreateFrame('ScrollFrame',nil,body,'UIPanelScrollFrameTemplate')
    listScroll:SetPoint('TOPLEFT',22,-234);listScroll:SetSize(UI.LIST_W,450)
    local listContent=CreateFrame('Frame',nil,listScroll);listContent:SetSize(UI.LIST_W,940)
    listScroll:SetScrollChild(listContent)
    panel.listScroll=listScroll;panel.listContent=listContent
    for i=1,10 do UI:ListRow(i) end
    panel.listEmpty=label(body,'',24,-240,960,14);panel.listEmpty:Hide()
    -- Everything of the list view (hidden while one farm's details are shown).
    panel.listWidgets={panel.recordButton,panel.importButton,panel.status,panel.listTitle,panel.listHint,panel.search,panel.searchHint,panel.sortButton,listScroll}
    -- Farms page, details: Back to farms, then the farm (or the archived farm) in the same area.
    panel.backButton=button(body,'< Back to farms',22,-85,160,function() UI:BackToFarms() end)
    panel.backButton:SetScript('OnEnter',function(self) tooltip(self,'Back to farms',{'The list as you left it: search, position and the farm you opened.'}) end)
    panel.backButton:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.backButton:Hide()

    panel.scroll=CreateFrame('ScrollFrame',nil,body,'UIPanelScrollFrameTemplate')
    panel.scroll:SetPoint('TOPLEFT',190,-125);panel.scroll:SetSize(638,560)
    panel.content=CreateFrame('Frame',nil,panel.scroll);panel.content:SetSize(638,498)
    panel.scroll:SetScrollChild(panel.content)
    panel.routeTitle=label(panel.content,'',0,-2,638,18);panel.routeTitle:SetTextColor(unpack(gold))
    panel.detail=label(panel.content,'',0,-42,638,15)
    panel.members=CreateFrame('Frame',nil,panel.content);panel.members:SetWidth(638);panel.members.rows={}
    label(panel.members,'MOBS',0,-2,638,14):SetTextColor(unpack(gold))

    panel.stats=CreateFrame('Frame',nil,panel.content);panel.stats:SetSize(638,78)
    panel.cards={}
    for i,title in ipairs({'GOLD / HOUR','KILLS / HOUR','SAMPLE'}) do
        local card=strip(panel.stats,204,78);place(card,(i-1)*217,0)
        card.title=label(card,title,12,-10,180,12);card.title:SetTextColor(.58,.58,.6)
        card.value=label(card,'',12,-31,180,19);card.value:SetTextColor(.95,.95,.95)
        card.caption=label(card,'',12,-57,180,12)
        -- card.tip(card): the card's own tooltip; nil = none.
        card:EnableMouse(true)
        card:SetScript('OnEnter',function(self) if self.tip then self.tip(self) end end)
        card:SetScript('OnLeave',function() GameTooltip:Hide() end)
        panel.cards[i]=card
    end
    -- The number of points drawn on the map, explained in its tooltip.
    panel.mapPoints=label(panel.content,'',0,0,200,13);panel.mapPoints:SetJustifyH('RIGHT')
    panel.mapPoints:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3]);try(panel.mapPoints,'SetWordWrap',false)
    panel.mapPointsHover=CreateFrame('Frame',nil,panel.content);panel.mapPointsHover:SetSize(200,18)
    panel.mapPointsHover:SetPoint('TOPRIGHT',panel.mapPoints,'TOPRIGHT',2,2);panel.mapPointsHover:EnableMouse(true)
    panel.mapPointsHover:SetScript('OnEnter',function(self) tooltip(self,'Map points',UI.MapPointLines()) end)
    panel.mapPointsHover:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.warnings=label(panel.content,'',0,0,638,14);panel.warnings:SetTextColor(1,.70,.48)
    panel.split=label(panel.content,'',0,0,638,14)
    panel.groups={}
    do
        local group=CreateFrame('Frame',nil,panel.content);group:SetWidth(638);group.rows={}
        group.title=label(group,'Loot',0,-2,300,17);group.title:SetTextColor(unpack(gold))
        group.total=label(group,'',330,-4,308,14);group.total:SetJustifyH('RIGHT')
        local columns=strip(group,638,26);place(columns,0,29);group.columns=columns
        group.sample=label(group,'',0,-25,638,12);group.sample:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3]);group.sample:Hide()
        local hover=CreateFrame('Frame',nil,group);hover:SetPoint('TOPLEFT',group.sample,'TOPLEFT',-2,1);hover:SetSize(300,16)
        hover:EnableMouse(true);hover:Hide();group.sampleHover=hover
        hover:SetScript('OnEnter',function(self) if self.title then tooltip(self,self.title,self.lines or {}) end end)
        hover:SetScript('OnLeave',function() GameTooltip:Hide() end)
        label(columns,'ITEM',8,-6,196,12)
        group.rateHeader=label(columns,'PIECES',212,-6,72,12)
        label(columns,'VENDOR / ITEM',290,-6,104,12):SetJustifyH('RIGHT')
        label(columns,'AH NET / ITEM',400,-6,104,12):SetJustifyH('RIGHT')
        group.valueHeader=label(columns,'VALUE',510,-6,120,12);group.valueHeader:SetJustifyH('RIGHT')
        group.empty=label(group,'',8,-67,622,13);group.empty:SetTextColor(.58,.58,.6);group.empty:Hide()
        panel.groups.loot=group
    end
    panel.customDelete=button(panel.content,'Delete this farm',0,0,220,function(self)
        if not self.farmID then return end
        if not UI.ConfirmDelete(self) then UI.PaintDelete(self,'Delete this farm');return end
        local id=self.farmID
        if ns.Recorder.Remove(id) then UI.ForgetLootGroups(id);panel.selected=nil;UI:Refresh() end
    end)
    panel.customDelete:SetScript('OnEnter',function(self) tooltip(self,'Delete this farm',{'Click twice. The farm and its statistics go; your history and K counts stay.'}) end)
    panel.customDelete:SetScript('OnLeave',function() GameTooltip:Hide() end)
    -- Archived farms: Convert to farm and Delete (click twice).
    panel.archiveConvert=button(panel.content,'Convert to farm',0,0,180,function(self)
        local farm=self.archiveID and ns.Recorder.ConvertArchived(self.archiveID)
        if farm then
            panel.view='farms';UI:ShowRecorded(farm);UI:Refresh()
            if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r: "'..farm.name..'" is now a farm of yours. Activate it or continue recording to build its sample.') end
        end
    end)
    panel.archiveConvert:SetScript('OnEnter',function(self) tooltip(self,'Convert to farm',{'Makes a farm of yours with these mobs and this zone. Its sample starts at zero: nothing generated becomes your statistics.'}) end)
    panel.archiveConvert:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.archiveDelete=button(panel.content,'Delete',0,0,180,function(self)
        if not self.archiveID then return end
        if not UI.ConfirmDelete(self) then UI.PaintDelete(self,'Delete');return end
        if ns.Recorder.RemoveArchived(self.archiveID) then panel.selected=nil;UI:Refresh() end
    end)
    panel.archiveDelete:SetScript('OnEnter',function(self) tooltip(self,'Delete',{'Click twice. Removes this archived farm.'}) end)
    panel.archiveDelete:SetScript('OnLeave',function() GameTooltip:Hide() end)
    -- Farm name: edit box + Rename, Enter saves too.
    local nameBox=CreateFrame('Frame',nil,panel.content);nameBox:SetSize(638,28)
    nameBox.caption=label(nameBox,'FARM NAME',0,-7,90,11);nameBox.caption:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])
    local nameEdit=CreateFrame('EditBox',nil,nameBox,'BackdropTemplate')
    skin(nameEdit,{.08,.08,.09,1},THEME.controlEdge)
    try(nameEdit,'SetFontObject','ChatFontNormal');try(nameEdit,'SetTextInsets',7,7,0,0)
    nameEdit:SetSize(330,24);nameEdit:SetPoint('TOPLEFT',92,-2);try(nameEdit,'SetAutoFocus',false);try(nameEdit,'SetMaxLetters',48)
    local function rename()
        local farm=nameBox.farmID and ns.Recorder.Rename(nameBox.farmID,nameEdit:GetText())
        try(nameEdit,'ClearFocus')
        if farm then nameEdit:SetText(farm.name) end
        UI:Refresh()
    end
    nameEdit:SetScript('OnEnterPressed',rename)
    nameEdit:SetScript('OnEscapePressed',function(self) self:ClearFocus();local farm=nameBox.farmID and ns.Recorder.Get(nameBox.farmID);if farm then self:SetText(farm.name) end end)
    nameBox.edit=nameEdit
    nameBox.save=button(nameBox,'Rename',432,-2,90,rename);nameBox.save:SetHeight(24)
    nameBox:Hide()
    panel.customName=nameBox
    panel.customExport=button(panel.content,'Export (share)',0,0,150,function(self) if self.farmID then UI:ExportFarm(self.farmID) end end)
    panel.customExport:SetScript('OnEnter',function(self) tooltip(self,'Export this farm',{'A text code to paste to a friend or your guild; they add it with Import on the Farms page.'}) end)
    panel.customExport:SetScript('OnLeave',function() GameTooltip:Hide() end)
    -- Continue recording this farm (a new session added to it on Save changes).
    panel.customContinue=button(panel.content,'Continue recording',0,0,180,function(self)
        local Rec=ns.Recorder
        if not self.farmID or not Rec then return end
        local out=DEFAULT_CHAT_FRAME
        if Rec.IsRecording() then return end
        if Rec.PendingDraft() then if ns.SessionHUD then ns.SessionHUD:ShowRecordSummary(Rec.PendingDraft()) end return end
        if Rec:Start(self.farmID) then
            if ns.SessionHUD then ns.SessionHUD:SetVisible(true) end
            UI:Refresh()
        end
    end)
    panel.customContinue:SetScript('OnEnter',function(self)
        local Rec=ns.Recorder
        local lines={'Record a new session of this farm. Save changes after Stop adds it.'}
        if Rec and Rec.IsRecording() then lines[2]={'A recording is already running.',warn=true} end
        tooltip(self,'Continue recording',lines)
    end)
    panel.customContinue:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.farmThis=button(panel.content,'Activate',0,0,118,function(self) if self.row and not self.active then UI:FarmThis(self.row) end end)
    panel.farmThis:SetHeight(24)
    panel.farmThis:SetScript('OnEnter',function(self)
        if self.active then tooltip(self,'Active farm',{'Kills and loot of this farm\'s mobs are added to it. Stop in the session window ends it.'})
        elseif ns.Recorder and ns.Recorder.IsRecording() then tooltip(self,'Activate',{{'Not while recording.',warn=true}})
        else tooltip(self,'Activate',{'Start a session for this farm. Kills and loot of its mobs are added to it.'}) end
    end)
    panel.farmThis:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.waypoint=button(panel.content,'TomTom arrow',0,0,118,function(self)
        local ok,msg=ns.MapOverlay:Waypoint(self.row)
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r: '..(ok and ('TomTom waypoint set ('..msg..').') or tostring(msg))) end
    end)
    panel.waypoint:SetHeight(24)
    panel.waypoint:SetScript('OnEnter',function(self) tooltip(self,'TomTom waypoint',{'An arrow to the middle of this farm\'s spawns.'}) end)
    panel.waypoint:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.detailWidgets={panel.farmThis,panel.waypoint,panel.customExport,panel.customContinue,panel.customName,panel.customDelete,panel.archiveConvert,panel.archiveDelete,
        panel.routeTitle,panel.members,panel.stats,panel.mapPoints,panel.mapPointsHover,panel.warnings,panel.split,panel.groups.loot}
    label(body,'Values: what you recorded, at current prices (an estimate, not gold sold). * an item has no price. My drop: your own observed sources only.',24,-706,990,13):SetTextColor(.58,.58,.6)
    -- An opaque layer over everything below the header; it takes the clicks too.
    local h=CreateFrame('Frame',nil,body);h:SetPoint('TOPLEFT',8,-76);h:SetSize(1024,656);h.rows={}
    h:SetFrameLevel(panel:GetFrameLevel()+50);h:EnableMouse(true)
    local cover=h:CreateTexture(nil,'BACKGROUND');cover:SetAllPoints();cover:SetColorTexture(THEME.bg[1],THEME.bg[2],THEME.bg[3],1)
    panel.history=h
    h=CreateFrame('Frame',nil,panel.history);h:SetPoint('TOPLEFT',14,-6);h:SetSize(996,620);h.rows={}
    panel.history.inner=h
    label(h,'SESSION HISTORY',0,-2,400,14):SetTextColor(unpack(gold))
    h.summary=label(h,'',0,-26,996,13)
    local columns=strip(h,960,26);place(columns,0,54);h.columns=columns
    for _,c in ipairs({{'DATE',34,110},{'TIME',148,56},{'SPOT / ZONE',208,290},{'LOOT VALUE',502,120,true},{'GOLD / H',628,110,true},{'XP',744,140,true}}) do
        local l=label(columns,c[1],c[2],-7,c[3],12);if c[4] then l:SetJustifyH('RIGHT') end
    end
    h.selected={}
    h.merge=button(h,'Merge selected (0)',650,0,180,function()
        local ids={}
        for id in pairs(h.selected) do ids[#ids+1]=id end
        table.sort(ids)
        if #ids>=2 and ns.History.Merge(ids) then h.selected={};panel.history.selected=h.selected;UI:RefreshHistory() end
    end)
    h.merge:SetScript('OnEnter',function(self) tooltip(self,'Merge sessions',{'Combine the ticked sessions into one record (times, loot and XP add up).',{'For one farm split by breaks or relogs.',note=true}}) end)
    h.merge:SetScript('OnLeave',function() GameTooltip:Hide() end)
    h.clear=button(h,'Clear selection',836,0,124,function() h.selected={};panel.history.selected=h.selected;UI:RefreshHistory() end)
    -- Views: the session list, a gold/hour chart of recent sessions, and farms compared.
    h.view='list';h.views={}
    for i,entry in ipairs({{'list','Sessions'},{'chart','Chart'},{'farms','Farms'}}) do
        h.views[entry[1]]=button(h,entry[2],300+(i-1)*94,0,90,function() panel.history.view=entry[1];UI:RefreshHistory() end)
    end
    h.chart=CreateFrame('Frame',nil,h);h.chart:SetPoint('TOPLEFT',0,-54);h.chart:SetSize(960,530);h.chart.bars={};h.chart.grid={};h.chart:Hide()
    h.chart.title=label(h.chart,'GOLD / HOUR OF YOUR LAST 30 SESSIONS',0,0,600,12);h.chart.title:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])
    h.chart.avg=h.chart:CreateTexture(nil,'ARTWORK');h.chart.avg:SetColorTexture(.55,.84,.67,.8);h.chart.avg:SetSize(880,1)
    h.chart.avgLabel=label(h.chart,'',0,0,300,11);h.chart.avgLabel:SetTextColor(.55,.84,.67)
    h.chart.empty=label(h.chart,'No sessions of a minute or longer yet.',0,-40,600,13)
    h.farms=CreateFrame('Frame',nil,h);h.farms:SetPoint('TOPLEFT',0,-54);h.farms:SetSize(960,530);h.farms.rows={};h.farms:Hide()
    local fcols=strip(h.farms,960,26);place(fcols,0,0)
    for _,c in ipairs({{'FARM',12,330},{'SESSIONS',350,80,true},{'TIME',440,80,true},{'AVG GOLD / H',530,140,true},{'BEST / H',680,130,true},{'KILLS / H',820,120,true}}) do
        local l=label(fcols,c[1],c[2],-7,c[3],12);if c[4] then l:SetJustifyH('RIGHT') end
    end
    h.farms.empty=label(h.farms,'No sessions of a minute or longer yet.',12,-40,600,13)
    h.farms.more=label(h.farms,'',12,-510,600,12);h.farms.more:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])
    h.scroll=CreateFrame('ScrollFrame',nil,h,'UIPanelScrollFrameTemplate')
    h.scroll:SetPoint('TOPLEFT',0,-84);h.scroll:SetSize(960,500)
    h.content=CreateFrame('Frame',nil,h.scroll);h.content:SetSize(960,500)
    h.scroll:SetScrollChild(h.content)
    h.empty=label(h.content,'Sessions are saved here when you press Stop in the Session window, start a new session, reset, or log out.',8,-10,940,13)
    label(h,'Value = coins looted + loot at AH/vendor prices when the session ended (an estimate, not gold sold). * some items had no price.',0,-596,996,12):SetTextColor(.58,.58,.6)
    panel.history.summary,panel.history.content,panel.history.scroll,panel.history.empty,panel.history.rows=h.summary,h.content,h.scroll,h.empty,h.rows
    panel.history.selected,panel.history.merge,panel.history.clear=h.selected,h.merge,h.clear
    panel.history.views,panel.history.chart,panel.history.farms,panel.history.columns=h.views,h.chart,h.farms,h.columns
    panel.history.view='list'
    panel.history:Hide()
    self:CreateOptions()
    panel.tab='farming'
    panel.view,panel.mode='farms','list'
    local scale=tonumber(NgcFarmDB.windowScale) or 1
    panel.scaleSlider:SetValueQuiet(scale)
    self:ApplyScale(scale)
    self:PaintSidebar()
    self:ModulesChanged()
    if ns.History then ns.History.OnChange(function() UI:RefreshHistory() end) end
    if ns.Recorder then ns.Recorder.OnChange(function() UI.dirty=true end) end

    UISpecialFrames=UISpecialFrames or {};table.insert(UISpecialFrames,'NgcFarmPanel')
    panel:SetScript('OnShow',function() UI:Refresh() end)
    panel:SetScript('OnHide',function()
        UI.tooltipCell=nil;GameTooltip:Hide()
        if panel.sortMenu then panel.sortMenu:Hide() end
        if ns.TopLootUI and ns.TopLootUI.Page() then ns.TopLootUI.Page().zoneMenu:Hide();ns.TopLootUI.Page().farmMenu:Hide() end
        if ns.Media and ns.Media.popup then ns.Media.popup:Hide() end
    end)
    panel:Hide()
    UI.panel=panel
end

function UI:Toggle()
    self:CreatePanel()
    if panel:IsShown() then panel:Hide() else panel:Show() end
end

-- 3.4.1: the Farms icon of the session window: the main window opened (or kept open) on the farm list.
function UI:OpenFarmList()
    self:CreatePanel()
    if not panel:IsShown() then panel:Show() end
    panel.view,panel.mode='farms','list'
    self:SelectTab('farming')
end

function UI:CreateMinimap()
    if launcher or not Minimap then return end
    launcher=CreateFrame('Button','NgcFarmMinimapButton',Minimap)
    launcher:SetSize(32,32);launcher:SetFrameStrata('MEDIUM');launcher:SetFrameLevel(Minimap:GetFrameLevel()+8)
    -- The addon icon (same as in the addon list); it has its own round border.
    local icon=launcher:CreateTexture(nil,'ARTWORK');icon:SetTexture(MEDIA..'icon.tga');icon:SetSize(30,30);icon:SetPoint('CENTER')
    launcher.icon=icon
    launcher:SetHighlightTexture('Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight')
    local function position(angle)
        launcher:ClearAllPoints()
        local r=math.rad(angle)
        launcher:SetPoint('CENTER',Minimap,'CENTER',math.cos(r)*(Minimap:GetWidth()/2+8),math.sin(r)*(Minimap:GetHeight()/2+8))
    end
    position(tonumber(NgcFarmDB.minimapAngle) or 220)
    launcher:RegisterForClicks('LeftButtonUp');launcher:RegisterForDrag('LeftButton')
    launcher:SetScript('OnClick',function() UI:Toggle() end)
    launcher:SetScript('OnEnter',function(self) tooltip(self,'NgcFarm',{'Click to open your farms.','Drag to move the icon around the minimap.'}) end)
    launcher:SetScript('OnLeave',function() GameTooltip:Hide() end)
    launcher:SetScript('OnDragStart',function(self)
        self:SetScript('OnUpdate',function()
            local x,y=GetCursorPosition();local cx,cy=Minimap:GetCenter();local scale=Minimap:GetEffectiveScale()
            if not cx or not cy then return end
            local angle=math.deg(math.atan2(y/scale-cy,x/scale-cx))
            NgcFarmDB.minimapAngle=angle;position(angle)
        end)
    end)
    launcher:SetScript('OnDragStop',function(self) self:SetScript('OnUpdate',nil) end)
    UI.launcher=launcher
end

local events=CreateFrame('Frame')
-- Item data (GET_ITEM_INFO_RECEIVED) is handled in Core.lua: it marks the window
-- dirty only for items that were valued before their data had loaded.
for _,event in ipairs({'PLAYER_LOGIN','SKILL_LINES_CHANGED','PLAYER_LEVEL_UP',
    'TRADE_SKILL_DATA_SOURCE_CHANGED','AUCTION_HOUSE_CLOSED'}) do pcall(events.RegisterEvent,events,event) end
events:SetScript('OnEvent',function(_,event)
    if event=='PLAYER_LOGIN' then UI:CreateMinimap() end
    UI.dirty=true
end)
-- Recalculate only after a relevant event (at most every 3 s) and once a minute
-- so live AH scans show up while the window is open.
local elapsed,sinceRefresh=0,0
events:SetScript('OnUpdate',function(_,dt)
    elapsed=elapsed+dt
    if elapsed<1 then return end
    sinceRefresh=sinceRefresh+elapsed;elapsed=0
    if not panel or not panel:IsShown() then return end
    -- Event bursts (item data, skill updates) refresh at most every 3 s; otherwise once a minute.
    if not ((UI.dirty and sinceRefresh>=3) or sinceRefresh>=60) then return end
    if (panel.customName and panel.customName.edit and panel.customName.edit:HasFocus()) or (panel.search and panel.search:HasFocus()) then return end
    if ns.TopLootUI and ns.TopLootUI.HasFocus() then return end
    sinceRefresh=0
    UI:Refresh()
end)

-- The NgcFarm look for module addons (NgcFarmAPI.UI): same colours, fonts and controls.
if type(_G.NgcFarmAPI) == 'table' then
    _G.NgcFarmAPI.UI = {THEME = THEME, GOLD = gold, label = label, button = button, toggle = toggle, skin = skin,
        tooltip = function(...) return tooltip(...) end, Money = ns.Money,
        edit = function(parent, x, y, width)                       -- a text box (the internal one is numeric)
            local e = edit(parent, x, y, width); try(e, 'SetNumeric', false); try(e, 'SetMaxLetters', 0); try(e, 'SetJustifyH', 'LEFT')
            e:SetScript('OnEnterPressed', function(self) self:ClearFocus() end)
            return e
        end}
end
