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
local modes={{'single','Single Mob'},{'ultimate','Extended Farm'}}
local modeNames={single='Single Mob',ultimate='Extended Farm'}
local function currentMode()
    local mode=NgcFarmDB.mode
    -- Full was merged into Ultimate; migrate the saved choice.
    if mode=='full' then mode='ultimate';NgcFarmDB.mode=mode end
    return mode=='ultimate' and mode or 'single'
end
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

function UI:ItemTooltip(cell)
    local d=cell.data
    if not d then return end
    UI.tooltipCell=cell
    local q=d.quote
    local perLoop=d.expectedQuantity~=nil
    local amount=perLoop and string.format('Item ID: %d | expected quantity / loop: %.2f',d.item.id,d.expectedQuantity)
        or string.format('Item ID: %d | chance %.2f%% | average quantity %.2f',d.item.id,(d.item.baseChance or d.item.chance)*100,d.item.baseQuantity or d.item.quantity)
    local lines={amount}
    if not perLoop and ns.Tracker then
        local rate,trials,qty=ns.Tracker.ObservedRate(d.npc,d.item.id,d.section)
        if rate then
            lines[#lines+1]=string.format('|cff8bd5abYour drops: %.1f%% of %d %s%s|r',rate*100,trials,d.section=='skin' and 'skins' or 'kills',
                qty and string.format(', average quantity %.2f',qty) or '')
        end
        if d.item.observed then
            lines[#lines+1]=string.format('|cff8bd5abValue uses the blend: %.1f%% x %.2f (Options → Use my drop rates)|r',d.item.chance*100,d.item.quantity)
        end
    end
    for _,line in ipairs({'Selected price / item: '..money(d.price),
        (perLoop and 'Expected value / loop: ' or 'Average value / kill: ')..money(d.expected)}) do lines[#lines+1]=line end
    if q then
        lines[#lines+1]='Vendor / item: '..money(q.vendorUnit)
        lines[#lines+1]='AH gross / item: '..money(q.marketUnit)
        lines[#lines+1]='AH net / item: '..money(q.auctionNet)
        for _,key in ipairs({'vendorMeta','marketMeta'}) do
            local m=q[key]
            if type(m)=='table' then
                lines[#lines+1]=(key=='vendorMeta' and 'Vendor: ' or 'AH: ')..m.source
                if m.days then lines[#lines+1]=string.format('AH price age: %d day(s)',m.days)
                elseif m.age then lines[#lines+1]=string.format('AH scan age: %.1f hours',m.age/3600) end
            end
        end
    end
    if d.stale then lines[#lines+1]='Outdated AH price: over 48 hours old or no timestamp.' end
    if d.price==nil then lines[#lines+1]='Missing price — item excluded from the total.' end
    for _,line in ipairs(d.dropLines or {}) do lines[#lines+1]=line end
    tooltip(cell,d.item.name,lines)
end

-- farmID (custom farms): a red X on each item takes it off that farm's list; emptyText: shown
-- when no item is listed.
-- sample: {text=, title=, lines=} a short line under the title with its own tooltip.
function UI:FillGroup(group,details,section,total,y,perLoop,unit,farmID,emptyText,sample)
    unit=unit or (perLoop and 'loop' or 'kill')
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
    group.total:SetText(money(total)..' / '..unit)
    group.rateHeader:SetText(perLoop and ('QTY / '..unit:upper()) or 'DROP')
    group.valueHeader:SetText('VALUE / '..unit:upper())
    local count,offset=0,59+top
    for _,d in ipairs(details) do
        if d.section==section then
            count=count+1
            local cell=group.rows[count]
            if not cell then
                cell=CreateFrame('Button',nil,group);cell:SetWidth(638)
                local bg=cell:CreateTexture(nil,'BACKGROUND');bg:SetAllPoints()
                bg:SetColorTexture(.12,.12,.13,count%2==1 and .7 or .3)
                cell:SetHighlightTexture(WHITE);do local hl=try(cell,'GetHighlightTexture');if hl then try(hl,'SetVertexColor',1,1,1,.05) end end
                cell.name=label(cell,'',8,-8,196,14)
                cell.route=label(cell,'',8,-28,196,12)
                cell.rate=label(cell,'',212,-8,72,14)
                cell.vendor=label(cell,'',290,-8,104,14);cell.vendor:SetJustifyH('RIGHT')
                cell.ah=label(cell,'',400,-8,104,14);cell.ah:SetJustifyH('RIGHT')
                cell.value=label(cell,'',510,-8,120,14);cell.value:SetJustifyH('RIGHT')
                cell:SetScript('OnEnter',function(self) UI:ItemTooltip(self) end)
                cell:SetScript('OnLeave',function() UI.tooltipCell=nil;GameTooltip:Hide() end)
                -- Custom farms: red X = take the item off this farm's list (own tooltip and click).
                cell.remove=button(cell,'|cffff4d4dX|r',612,-6,20,function(self)
                    if self.farmID and self.itemID then UI:ExcludeItem(self.farmID,self.itemID,true) end
                end)
                cell.remove:SetHeight(20);cell.remove:Hide()
                cell.remove:SetScript('OnEnter',function(self)
                    UI.tooltipCell=nil
                    tooltip(self,'Remove the item from this farm\'s list',{'Not from your bags and not from other farms. Kills and the drop chances of other items do not change; this item\'s statistics are kept.',
                        'Removed items (below) brings it back.'})
                end)
                cell.remove:SetScript('OnLeave',function() GameTooltip:Hide() end)
                group.rows[count]=cell
            end
            cell.data=d;cell:Show();place(cell,0,offset)
            cell.name:SetText(d.item.name);cell.name:SetHeight(0)
            local nameHeight=cell.name:GetStringHeight()
            cell.name:SetHeight(nameHeight+2)
            place(cell.route,8,nameHeight+12)
            local route=d.route=='auction' and 'AH' or 'Vendor'
            cell.route:SetText(d.price==nil and '|cffffa18aMissing price|r' or
                ((d.route=='auction' and '|cff8bd5ab' or '|cffd9a06b')..route..'|r'..(d.stale and ' |cffffc470outdated price|r' or ''))
                ..(d.myDrop and ('  '..d.myDrop) or ''))
            local mine,trials
            if not perLoop and ns.Tracker then mine,trials=ns.Tracker.ObservedRate(d.npc,d.item.id,d.section) end
            cell.rate:SetText(perLoop and string.format('%.2f',d.expectedQuantity or 0)
                or (d.item.observedOnly and '—' or string.format('%.1f%%\nx %.2f',(d.item.baseChance or d.item.chance)*100,d.item.baseQuantity or d.item.quantity))
                ..(mine and string.format('\n|cff8bd5abyou %.0f%% (%d)|r',mine*100,trials) or ''))
            cell.vendor:SetText(money(d.quote and d.quote.vendorUnit))
            cell.ah:SetText(d.item.quality==0 and '—' or money(d.quote and d.quote.auctionNet))
            cell.value:SetText(money(d.expected))
            cell.value:SetTextColor(.55,.85,.67)
            if farmID then cell.remove:Show();cell.remove.farmID,cell.remove.itemID=farmID,d.item.id;cell.value:SetWidth(96)
            else cell.remove:Hide();cell.remove.farmID,cell.remove.itemID=nil,nil;cell.value:SetWidth(120) end
            cell.vendor:SetTextColor(.6,.6,.62);cell.ah:SetTextColor(.6,.6,.62)
            if d.price~=nil then
                (d.route=='auction' and cell.ah or cell.vendor):SetTextColor(1,.85,.53)
            end
            local height=math.max(mine and 60 or 52,nameHeight+34)
            cell:SetHeight(height);offset=offset+height
            if UI.tooltipCell==cell then UI:ItemTooltip(cell) end
        end
    end
    for i=count+1,#group.rows do
        if UI.tooltipCell==group.rows[i] then UI.tooltipCell=nil;GameTooltip:Hide() end
        group.rows[i]:Hide();group.rows[i].data=nil
        if group.rows[i].remove then group.rows[i].remove.farmID,group.rows[i].remove.itemID=nil,nil end
    end
    if count==0 and emptyText then
        group.empty:Show();group.empty:SetText(emptyText);place(group.empty,8,offset+8)
        offset=offset+group.empty:GetStringHeight()+16
    else group.empty:Hide() end
    group:SetHeight(offset)
    return y+offset+18
end

-- Removed items of a custom farm (taken off its list): name, pieces, Restore.
function UI:FillRemoved(row,y)
    local box=panel.removed
    local hidden=row.hidden or {}
    if #hidden==0 then box:Hide();return y end
    box:Show();place(box,0,y)
    box.title:SetText('Removed items  |cff8f8f94'..#hidden..' not on this farm\'s list|r')
    local offset=30
    for i,d in ipairs(hidden) do
        local r=box.rows[i]
        if not r then
            r=CreateFrame('Frame',nil,box);r:SetSize(638,28)
            local bg=r:CreateTexture(nil,'BACKGROUND');bg:SetAllPoints();bg:SetColorTexture(.12,.12,.13,i%2==1 and .5 or .25)
            r.name=label(r,'',8,-7,330,13);r.name:SetTextColor(.7,.7,.72)
            r.count=label(r,'',344,-7,180,12);r.count:SetJustifyH('RIGHT');r.count:SetTextColor(.58,.58,.6)
            r.restore=button(r,'Restore',540,-2,92,function(self)
                if self.farmID and self.itemID then UI:ExcludeItem(self.farmID,self.itemID,false) end
            end)
            r.restore:SetHeight(24)
            r.restore:SetScript('OnEnter',function(self) tooltip(self,'Restore',{'Puts the item back on this farm\'s list with all its statistics, including drops recorded while it was removed.'}) end)
            r.restore:SetScript('OnLeave',function() GameTooltip:Hide() end)
            box.rows[i]=r
        end
        r:Show();place(r,0,offset)
        r.name:SetText(d.item.name)
        local n=row.custom.items and row.custom.items[d.item.id] or 0
        r.count:SetText(n>0 and ('×'..(n%1==0 and tostring(n) or string.format('%.1f',n))..' received') or 'no pieces')
        r.restore.farmID,r.restore.itemID=row.custom.id,d.item.id
        offset=offset+30
    end
    for i=#hidden+1,#box.rows do box.rows[i]:Hide();box.rows[i].restore.farmID,box.rows[i].restore.itemID=nil,nil end
    box:SetHeight(offset)
    return y+offset+14
end

-- X / Restore on a stored custom farm: saved at once, every open view redraws, the scroll
-- position stays (only clamped when the page got shorter).
function UI:ExcludeItem(farmID,itemID,on)
    local scroll=panel and panel.scroll and panel.scroll:GetVerticalScroll() or 0
    UI.tooltipCell=nil;GameTooltip:Hide()
    local ok=ns.Recorder and ns.Recorder.SetExcluded(farmID,itemID,on)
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

-- Title + short lines. A line {text, warn=true} is a warning (the only other colour).
UI.TIP_TEXT,UI.TIP_WARN={1,1,1},{1,.77,.44}
tooltip = function(self,title,lines)
    GameTooltip:SetOwner(self,'ANCHOR_RIGHT');GameTooltip:SetText(title)
    for _,line in ipairs(lines) do
        local text,color=line,UI.TIP_TEXT
        if type(line)=='table' then text,color=line[1],line.warn and UI.TIP_WARN or UI.TIP_TEXT end
        GameTooltip:AddLine(text,color[1],color[2],color[3],true)
    end
    GameTooltip:Show()
end
UI.Tooltip=function(...) return tooltip(...) end

function UI:CopyMobLink(spot)
    if not spot then return end
    if not self.linkPopup then
        local f=CreateFrame('Frame','NgcFarmLinkPopup',UIParent,'BackdropTemplate')
        f:SetSize(600,145);f:SetPoint('CENTER');f:SetFrameStrata('FULLSCREEN_DIALOG');f:SetClampedToScreen(true)
        skin(f,THEME.bg,THEME.line)
        f.title=label(f,'',20,-18,550,16)
        label(f,'Press Ctrl+C to copy the link, then paste it into your browser (Ctrl+V).',20,-48,550,13)
        f.box=CreateFrame('EditBox',nil,f,'BackdropTemplate');skin(f.box,{.08,.08,.09,1},THEME.controlEdge)
        try(f.box,'SetFontObject','ChatFontNormal');try(f.box,'SetTextInsets',7,7,0,0)
        f.box:SetPoint('TOPLEFT',24,-78);f.box:SetSize(552,28);f.box:SetAutoFocus(false)
        f.box:SetScript('OnEscapePressed',function() f:Hide() end)
        f.box:SetScript('OnEnterPressed',function() f:Hide() end)
        f:SetScript('OnHide',function() f.box:ClearFocus() end)
        local close=button(f,'X',566,-6,28,function() f:Hide() end)
        UISpecialFrames=UISpecialFrames or {};table.insert(UISpecialFrames,'NgcFarmLinkPopup')
        self.linkPopup=f
    end
    local f=self.linkPopup
    f.title:SetText(spot.name..' - Bind on Forever')
    f:Show();f.box:SetText('https://bindonforever.com/npc/'..spot.id)
    f.box:SetFocus();f.box:HighlightText(0,-1)
end

local function ago(seconds)
    if seconds < 3600 then return math.floor(seconds / 60) .. ' min ago' end
    if seconds < 172800 then return string.format('%.0f h ago', seconds / 3600) end
    return string.format('%.0f days ago', seconds / 86400)
end
local function stamp(t)
    return type(date) == 'function' and date('%d.%m %H:%M', t) or tostring(t)
end

-- 'YYYY-MM-DD HH:MMZ' (UTC, from tools/update_data.py) -> local '23.11 20:58' and its age in days.
local function checkedStamp(text)
    local y,m,d,h,mi,z = tostring(text or ''):match('^(%d+)-(%d+)-(%d+)%s*(%d*):?(%d*)(Z?)')
    if not y then return nil end
    local label = d..'.'..m..(h ~= '' and (' '..h..':'..mi) or '')
    if type(time) ~= 'function' then return label end
    local ok, t = pcall(time, {year=tonumber(y), month=tonumber(m), day=tonumber(d), hour=tonumber(h) or 12, min=tonumber(mi) or 0})
    local okNow, now = pcall(time)
    if not (ok and okNow and type(t) == 'number' and type(now) == 'number') then return label end
    if z == 'Z' and type(date) == 'function' then
        -- time() read the UTC fields as local time: shift by the local UTC offset.
        local okL, here = pcall(date, '*t', now)
        local okU, utc = pcall(date, '!*t', now)
        if okL and okU and type(here) == 'table' and type(utc) == 'table' then
            here.isdst = false
            t = t + (time(here) - time(utc))
            local okF, localLabel = pcall(date, '%d.%m %H:%M', t)
            if okF and type(localLabel) == 'string' then label = localLabel end
        end
    end
    return label, (now - t) / 86400
end

-- Second header line: where the drop and spawn data come from and when they were
-- last compared with the source (kept short enough for one line of the header).
function UI:DataBaseText()
    local rd = ns.RouteData or {}
    local spawns, spawnAge = checkedStamp(rd.spawnsChecked)
    local loot, lootAge = checkedStamp(rd.lootChecked)
    local tool = checkedStamp(rd.toolUpdated)      -- written by NgcFarm Downloader after each update
    local source = 'Data (wowforeverfriends.org, Classic baseline): '
    local parts
    if not spawns and not loot then
        parts = source..'checked '..tostring(rd.checked or '?')
    elseif tool and spawns == tool then
        parts = source..'updated '..tool..' by NgcFarm Downloader'..((loot and loot ~= tool) and (', loot '..loot) or '')
    else
        parts = source..'spawns '..(spawns or '?')..', loot '..(loot or '?')..(tool and (', NgcFarm Downloader '..tool) or '')
    end
    local age = math.max(spawnAge or 0, lootAge or 0)
    if (not spawns and not loot) or age > 30 then
        return '\n|cffffd27a'..parts..' — update with NgcFarm Downloader|r'
    end
    return '\n|cff8f8f94'..parts..'|r'
end

-- One line telling whether the AH prices are fresh enough or a new scan is due.
function UI:DataStatusText()
    local d = ns.Prices.DataStatus()
    local baseline0 = self:DataBaseText()
    if d.source == 'tsm' then
        local name='AH prices (TSM '..(ns.Prices.TSM_PRICE_NAMES[d.key] or d.key or '?')..')'
        if d.unavailable then return '|cffff8a7a'..name..': TradeSkillMaster not loaded — enable it or pick another source in Options.|r'..baseline0 end
        if (d.priced or 0)==0 then return '|cffff8a7a'..name..': no prices for farming items — sync the TSM app (TSM_AppHelper).|r'..baseline0 end
        if not d.age then return '|cffffd27a'..name..': '..d.priced..'/'..d.tracked..' farming items priced (data age unknown)|r'..baseline0 end
        local color,advice='|cff8bd5ab',''
        if d.age>=172800 then color,advice='|cffff8a7a',' — outdated, sync the TSM app'
        elseif d.age>=43200 then color,advice='|cffffd27a',' — consider syncing the TSM app' end
        return color..name..': app data '..ago(d.age)..advice..' ('..d.priced..'/'..d.tracked..' farming items priced)|r'..baseline0
    end
    if d.source == 'auctionator' then
        if d.unavailable then return '|cffff8a7aAH prices (Auctionator): addon not loaded — enable it or pick Blackthornes TS in Options.|r'..baseline0 end
        if not d.days then return '|cffff8a7aAH prices (Auctionator): none for farming items — run a scan in Auctionator.|r'..baseline0 end
        local color, when = '|cff8bd5ab', 'scanned today'
        if d.days >= 2 then color, when = '|cffff8a7a', d.days..' days old — outdated, scan the AH'
        elseif d.days >= 1 then color, when = '|cffffd27a', '1 day old — consider a new AH scan' end
        return color..'AH prices (Auctionator): newest '..when..' ('..d.priced..'/'..d.tracked..' farming items priced)|r'..baseline0
    end
    local baseline = self:DataBaseText()
    if not d.realm then return '|cffff8a7aAH prices: realm/faction unavailable.|r'..baseline end
    if not d.newest or not d.age then
        return '|cffff8a7aAH prices: none for '..d.realm..' — scan the Auction House with Blackthornes TS.|r'..baseline
    end
    local color, advice = '|cff8bd5ab', ''
    if d.age >= 172800 then color, advice = '|cffff8a7a', ' — outdated, scan the AH'
    elseif d.age >= 43200 then color, advice = '|cffffd27a', ' — consider a new AH scan' end
    local text = color..'AH prices: '..stamp(d.newest)..' ('..ago(d.age)..', '..(d.source == 'live' and 'live Blackthornes scan' or 'imported snapshot')..')'..advice..'|r'
    return text..baseline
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
                local lines = {'Total: ' .. money(e.total) .. ' (coins looted + item value)'}
                if e.coins or e.skinValue or e.lootValue then
                    lines[#lines + 1] = 'Coins: ' .. money(e.coins or 0) .. '  •  Loot: ' .. money(e.lootValue or 0)
                        .. ((e.skinValue or 0) > 0 and ('  •  Skins: ' .. money(e.skinValue)) or '')
                        .. ((e.clothValue or 0) > 0 and ('  •  Cloth: ' .. money(e.clothValue)) or '')
                else lines[#lines + 1] = 'Saved before 1.1.0: item value only, no coin/skin split.' end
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
        local place = e.spot and (e.spot .. (e.mode == 'ultimate' and ' (area)' or '')) or e.zone or '—'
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
-- Farm this (2.17) left of it: the shown farm becomes the active farm.
function UI:ShowWaypoint(row)
    local tt=ns.MapOverlay and ns.MapOverlay.TomTom and ns.MapOverlay.TomTom()
    local farmThis=row~=nil and panel.farmThis~=nil
    local width=638-(tt and 128 or 0)-(farmThis and 128 or 0)
    panel.routeTitle:SetWidth(width);panel.mobLink:SetWidth(width)
    if tt then panel.waypoint:Show();place(panel.waypoint,520,0);panel.waypoint.row=row else panel.waypoint:Hide() end
    if farmThis then
        panel.farmThis:Show();place(panel.farmThis,tt and 392 or 520,0);panel.farmThis.row=row
        self:PaintFarmThis()
    elseif panel.farmThis then panel.farmThis:Hide() end
end

-- The farm of a list/detail row as Session.ActivateFarm takes it: {key, name, npcs}.
-- key: the id NgcFarmDB.mapSpot holds ('c<id>' for a custom farm). npcs: the custom farm's
-- recorded mobs, the route members (Extended Farm) or the farm's own NPC (Single Mob).
function UI.FarmOf(row)
    if not row or not row.spot then return nil end
    local npcs={}
    if row.custom then
        for _,n in ipairs(row.custom.npcs or {}) do if type(n.id)=='number' and n.id>0 then npcs[#npcs+1]=n.id end end
        return {key='c'..row.custom.id,name=row.custom.name,npcs=npcs}
    end
    if type(row.spot.id)=='number' then npcs[1]=row.spot.id end
    if row.mode=='ultimate' then
        for _,m in ipairs(row.members or {}) do if type(m.id)=='number' and m.id~=row.spot.id then npcs[#npcs+1]=m.id end end
    end
    return {key=row.spot.id,name=row.spot.name,npcs=npcs}
end

function UI:PaintFarmThis()
    local b=panel and panel.farmThis
    if not b or not b.row then return end
    local farm=UI.FarmOf(b.row)
    local active=ns.Session and ns.Session.ActiveFarm and ns.Session.ActiveFarm()
    local recording=ns.Recorder and ns.Recorder.IsRecording()
    b.active=active~=nil and farm~=nil and active.key==farm.key
    b:SetText(b.active and '|cffd9a06bActive farm|r' or 'Farm this')
    if b.SetEnabled then b:SetEnabled(not recording and true or false) end
end

-- Farm this: only this button makes a farm active (looking at a farm never does). The farm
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
    if code then self:TextDialog('Export "'..farm.name..'"',code,'Press Ctrl+C to copy the code, then paste it to a friend. They use Import on the Custom tab.') end
end

function UI:ImportFarm()
    self:TextDialog('Import a custom farm','','Paste a farm code (NGCF1:...) with Ctrl+V and press Import.',function(text)
        local farm,err=ns.Recorder.Import(text)
        if not farm then panel.textDialog.note:SetText('|cffff8a7a'..tostring(err)..'|r');return end
        panel.textDialog:Hide()
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r: imported custom farm "'..farm.name..'".') end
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

-- Skinning / Tailoring switches above the list (hidden on the Custom tab: custom farms count both).
function UI:PaintMaterials(custom)
    if panel.importButton then if custom then panel.importButton:Show() else panel.importButton:Hide() end end
    local skinOn,clothOn=ns.Recommendations.Wants()
    for key,b in pairs(panel.matButtons or {}) do
        if custom then b:Hide() else
            b:Show()
            local on=key=='skin' and skinOn or key=='cloth' and clothOn
            b.on=on
            if b.icon then
                try(b.icon,'SetDesaturated',not on)
                try(b.icon,'SetVertexColor',on and 1 or .45,on and 1 or .45,on and 1 or .45,on and 1 or .8)
            end
            UI.Skin(b,on and {.16,.11,.08,1} or THEME.control,on and {gold[1],gold[2],gold[3],1} or THEME.controlEdge)
        end
    end
end

-- After a Skinning / Tailoring switch: new list, markers, session window.
function UI:FarmTypeChanged()
    panel.selected=nil
    if ns.MobMarkers then ns.MobMarkers:InvalidateList();ns.MobMarkers:NearbyRoute(true);ns.MobMarkers:RefreshPlates() end
    if ns.Session and ns.Session.Invalidate then ns.Session.Invalidate() end
    if ns.SessionHUD then ns.SessionHUD:Refresh() end
    panel.scroll:SetVerticalScroll(0);panel.listScroll:SetVerticalScroll(0);UI:Refresh()
end

-- Sidebar buttons for the registered modules (rebuilt when one registers later).
function UI:ModulesChanged()
    if not panel or not panel.moduleButtons or not ns.Modules then return end
    local list = ns.Modules.List()
    for i, m in ipairs(list) do
        local b = panel.moduleButtons[i]
        if not b then
            b = UI.NavButton(panel.side, '', -356 - (i - 1) * 34, function(self) if self.moduleID then UI:SelectTab('module:' .. self.moduleID) end end)
            b:SetScript('OnEnter', function(self)
                local mod = self.moduleID and ns.Modules.Get(self.moduleID)
                if mod then tooltip(self, mod.name, {mod.description or 'NgcFarm module'}) end
            end)
            b:SetScript('OnLeave', function() GameTooltip:Hide() end)
            panel.moduleButtons[i] = b
        end
        b.moduleID = m.id
        b:SetText((m.icon and ('|T' .. m.icon .. ':16:16:0:0|t  ') or '') .. m.name)
        b:Show()
    end
    for i = #list + 1, #panel.moduleButtons do panel.moduleButtons[i]:Hide(); panel.moduleButtons[i].moduleID = nil end
    if #list == 0 then panel.moduleEmpty:Show() else panel.moduleEmpty:Hide() end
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

function UI:PaintSidebar()
    if not panel or not panel.tabs then return end
    for key, b in pairs(panel.tabs) do UI.SetActive(b, key == (panel.tab or 'farming')) end
    for _, b in ipairs(panel.moduleButtons or {}) do UI.SetActive(b, b.moduleID ~= nil and panel.tab == 'module:' .. b.moduleID) end
    local mode = currentMode()
    for key, b in pairs(panel.modeButtons or {}) do UI.SetActive(b, key == mode) end
    if panel.sessionButton then
        -- Open counts, also while a fight or Show on mouseover keeps it out of sight.
        local H = ns.SessionHUD
        local shown = H and H.frame and (H.IsOpen and H.IsOpen() or H.frame:IsShown()) and true or false
        UI.Skin(panel.sessionButton, shown and {.16, .11, .08, 1} or THEME.control, shown and {gold[1], gold[2], gold[3], 1} or THEME.controlEdge)
    end
end

function UI:SelectTab(name)
    if not panel then return end
    local moduleID = type(name) == 'string' and name:match('^module:(.+)$')
    local module = moduleID and ns.Modules and ns.Modules.Get(moduleID)
    panel.tab = module and name or (name == 'history' or name == 'options') and name or 'farming'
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
        for key, b in pairs(panel.tabs) do b:SetText('|cffd0d0d0' .. ({farming = 'Farming', history = 'History', options = 'Options'})[key] .. '|r') end
        if panel.header then panel.header:SetText(module.name) end
        self:PaintSidebar()
        return
    end
    local names = {farming = 'Farming', history = 'History', options = 'Options'}
    for key, b in pairs(panel.tabs) do
        b:SetText((key == panel.tab and '|cffd9a06b' or '|cffd0d0d0') .. names[key] .. '|r')
    end
    local titles = {farming = 'Farming', history = 'Session History', options = 'Options'}
    if panel.header then panel.header:SetText(titles[panel.tab]) end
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

function UI:LayoutOptions()
    if not panel or not panel.optionPages then return end
    local width=math.max(320,(try(panel.options,'GetWidth') or 1024)-44)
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
end

function UI:CreateOptions()
    local o=CreateFrame('Frame',nil,panel.body);o:SetPoint('TOPLEFT',8,-76);o:SetSize(1024,662)
    o:SetFrameLevel(panel:GetFrameLevel()+50);o:EnableMouse(true)
    local cover=o:CreateTexture(nil,'BACKGROUND');cover:SetAllPoints();cover:SetColorTexture(THEME.bg[1],THEME.bg[2],THEME.bg[3],1)
    panel.options=o
    -- Sub-pages: Prices, Map, Session, Your data, right under the page buttons.
    local root=o
    panel.optionPages,panel.optionTabs={},{}
    for i,entry in ipairs({{'prices','Prices & results'},{'map','Map'},{'session','Session'},{'data','Your data'}}) do
        local page=CreateFrame('Frame',nil,root);page:SetSize(1024,600);page.blocks={}
        page:SetPoint('TOPLEFT',root,'TOPLEFT',0,-44)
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
            if ns.Routes and ns.Routes.ClearCache then ns.Routes.ClearCache() end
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
        if ns.Routes and ns.Routes.ClearCache then ns.Routes.ClearCache() end
        UI.dirty=true;UI:RefreshOptions()
    end)
    panel.tsmPriceButton:SetScript('OnEnter',function(self) tooltip(self,'TSM price source',{'Click to switch: DBMarket (default), DBMinBuyout, DBRecent or DBRegionMarketAvg.'}) end)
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
    check('vendor','Vendor prices only','Value items at vendor sell prices.')

    heading('RESULTS')
    check('locked','Show unavailable','Also list farms you cannot use yet.',nil,{'Each shows why it is unavailable.'})
    check('fallback','Price fallback','Use another price source when the chosen one has no price.',
        function(self) NgcFarmDB.priceFallback=self:GetChecked() and true or false;if ns.Prices.InvalidateQuotes then ns.Prices.InvalidateQuotes() end;if ns.Session then ns.Session.Invalidate() end;UI.dirty=true end,
        {'Order: TradeSkillMaster, Auctionator, Blackthornes TS, then the vendor price.'})

    page=panel.optionPages.map
    heading('MAP DRAWING')
    check('map','World map / OpenMap','Shade the selected farm\'s area on the world map.',
        function(self) if ns.MapOverlay then ns.MapOverlay:SetEnabled(self:GetChecked()) end;UI:PaintSidebar() end,
        {'Also in OpenMap\'s menu. The area comes from database spawns, not live mobs.'})
    check('minimap','Minimap','Shade the same area on the minimap.',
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
    heading('YOUR DATA')
    check('measuredKPH','Use my kill rate','Rank farms with the kill rate from your sessions.',
        function(self) NgcFarmDB.useMeasuredKPH=self:GetChecked() and true or false;UI.dirty=true;UI:RefreshOptions() end,
        {'Replaces the Kills/h you typed once your sessions have 20+ kills.'})
    check('observedDrops','Use my drop rates','Blend your own drops into the database values.',
        function(self) NgcFarmDB.useObserved=self:GetChecked() and true or false;UI.dirty=true;UI:RefreshOptions() end,
        {'Used from 5 kills of an NPC. The database values count as 10 kills.'})
    panel.calibrationNote=note(50)

    heading('EXPERIMENTAL')
    check('recording','Record custom farms','Show a Rec button in the session window.',
        function(self) NgcFarmDB.recording=self:GetChecked() and true or false
            if not NgcFarmDB.recording and ns.Recorder and ns.Recorder.IsRecording() then ns.Recorder:Stop() end
            refreshHUD() end,
        {'Rec records your kills, loot, coins and time; Stop saves them as a custom farm.','Saved farms are never deleted automatically.'})
    panel.recordingNote=note(50)

    heading('NAMEPLATES')
    check('killPlates','Show kill counts on nameplates','Show your recorded kills beside enemy nameplates.',
        function(self) if ns.KillPlates then ns.KillPlates:SetEnabled(self:GetChecked()) else NgcFarmDB.killPlates=self:GetChecked() and true or false end;UI:RefreshOptions() end,
        {'K: your recorded kills of this NPC.','Counts are saved per character. Turning this off does not stop counting.'})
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
    panel.hudTotal=toggle(look,788,0)
    panel.hudTotal:SetScript('OnClick',function(self)
        self:Paint();if ns.SessionHUD then ns.SessionHUD:SetTotalOnly(self:GetChecked() and true or false) end
    end)
    label(look,'Total only',836,-2,120,14)
    -- 2.21: time to level on the collapsed bar (on by default, independent of Show XP/h).
    check('hudTTL','Show time to level when collapsed','',
        function(self) if ns.SessionHUD then ns.SessionHUD:SetShowTTL(self:GetChecked() and true or false) end end,
        {'Show TTL on the collapsed session bar.'})
    -- 2.24: Poor ... Legendary rows under Loot in the full session window (on by default).
    check('hudQuality','Show loot quality breakdown','',
        function(self) if ns.SessionHUD then ns.SessionHUD:SetShowQuality(self:GetChecked() and true or false) end end,
        {'Item count and value per quality under Loot. Total only hides it.'})
    -- 2.23: the collapsed window as one wide bar (default) or a narrow column; the full window stays.
    local layoutRow=controls(32)
    label(layoutRow,'Collapsed layout',0,-6,200,14)
    panel.layoutButtons={}
    for i,entry in ipairs({{'horizontal','Horizontal'},{'vertical','Vertical'}}) do
        local b=button(layoutRow,entry[2],208+(i-1)*130,0,122,function()
            if ns.SessionHUD then ns.SessionHUD:SetCollapsedLayout(entry[1]) end
            UI:RefreshOptions()
        end)
        b:SetScript('OnEnter',function(self) tooltip(self,entry[2],{entry[1]=='vertical' and 'Title, buttons, then Total, Kills and TTL, one per line.'
            or 'Title and buttons, then Total, kills and TTL on one line (default).'}) end)
        b:SetScript('OnLeave',function() GameTooltip:Hide() end)
        panel.layoutButtons[entry[1]]=b
    end
    -- 2.22: the same setting as the eye in the session window's header (both stay in step).
    check('hudMouseover','Show session window on mouseover','',
        function(self) if ns.SessionHUD then ns.SessionHUD:SetMouseover(self:GetChecked() and true or false) end end,
        {'Hidden until you point at it. The eye in its header does the same.'})
    check('hudCombat','Hide in combat','',
        function(self) if ns.SessionHUD then ns.SessionHUD:SetHideInCombat(self:GetChecked() and true or false) end end,
        {'Hide the session window during combat.'})
    -- Session automation and warnings (each off unless noted).
    heading('WHILE YOU FARM')
    local _,idleRow=check('autoPause','Auto-pause when idle','Pause after inactivity. Resume when combat starts.',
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
    check('autoStart','Auto-start in the chosen farm','Start a session when you fight in the selected farm.',
        function(self) NgcFarmDB.autoStart=self:GetChecked() and true or false end)
    check('bagCheck','Bag space','Show free bag slots and a full-bag warning.',
        function(self) NgcFarmDB.bagCheck=self:GetChecked() and true or false
            if not NgcFarmDB.bagCheck and ns.Watch then ns.Watch.ResetBags() end
            refreshHUD() end,
        {'Also estimates when your bags will be full at the current loot rate.'})
    check('crowdCheck','Players nearby','Show nearby activity and crowding.',
        function(self) NgcFarmDB.crowdCheck=self:GetChecked() and true or false
            if not NgcFarmDB.crowdCheck and ns.Watch then ns.Watch.ResetCrowd() end
            refreshHUD() end,
        {'Counts other players and mobs tapped by others. When the farm is crowded, it suggests another one.'})
    check('sampleToast','Show sample grade-up notice','Show a brief notice when your sample reaches a higher grade.',
        function(self) if ns.SampleToast then ns.SampleToast:SetEnabled(self:GetChecked()) else NgcFarmDB.sampleToast=self:GetChecked() and true or false end end,
        {'While recording or farming a custom farm. No sound.',
            ns.Recorder and ns.Recorder.GradeThresholds and ('Grades (kills and minutes): '..ns.Recorder.GradeThresholds()..'.') or nil})
    -- 2.17: passive tracking (on by default). Off ends only the passive session: a farm session,
    -- a recording and the kill counts on nameplates go on.
    check('passive','Passive tracking','Track activity in every location when no farm or recording runs.',
        function(self) if ns.Session and ns.Session.SetPassiveEnabled then ns.Session.SetPassiveEnabled(self:GetChecked() and true or false)
            else NgcFarmDB.passive=self:GetChecked() and true or false end
            refreshHUD() end,
        {'Turning it off ends only the passive session. Farm sessions and recordings go on.'})

    panel.vendor:SetChecked(NgcFarmDB.vendorOnly==true)
    panel.locked:SetChecked(NgcFarmDB.showLocked==true)
    panel.fallback:SetChecked(NgcFarmDB.priceFallback~=false)
    panel.autoPause:SetChecked(NgcFarmDB.autoPause~=false)
    panel.autoStart:SetChecked(NgcFarmDB.autoStart==true)
    panel.crowdCheck:SetChecked(NgcFarmDB.crowdCheck==true)
    panel.bagCheck:SetChecked(NgcFarmDB.bagCheck==true)
    panel.autoPauseMinutes:SetText(tostring(ns.Watch and ns.Watch.IdleMinutes() or 3))
    panel.map:SetChecked(NgcFarmDB.mapOverlay==true)
    panel.minimap:SetChecked(NgcFarmDB.minimapRoute==true)
    panel.recording:SetChecked(NgcFarmDB.recording==true)
    panel.measuredKPH:SetChecked(NgcFarmDB.useMeasuredKPH==true)
    panel.observedDrops:SetChecked(NgcFarmDB.useObserved==true)
    panel.killPlates:SetChecked(NgcFarmDB.killPlates~=false)
    panel.sampleToast:SetChecked(NgcFarmDB.sampleToast~=false)
    panel.passive:SetChecked(NgcFarmDB.passive~=false)
    self:ShowOptionsPage(NgcFarmDB.optionsPage)
    root:Hide()
end

-- Options sub-page (remembered).
function UI:ShowOptionsPage(key)
    if not panel.optionPages or not panel.optionPages[key] then key='prices' end
    NgcFarmDB.optionsPage=key
    for k,page in pairs(panel.optionPages) do if k==key then page:Show() else page:Hide() end end
    self:LayoutOptions()
    for k,b in pairs(panel.optionTabs) do
        b:SetText((k==key and '|cffd9a06b' or '|cffd0d0d0')..({prices='Prices & results',map='Map',session='Session',data='Your data'})[k]..'|r')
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
        local saved=('Saved: %d custom farm%s (about %s).'):format(count,count==1 and '' or 's',ns.Recorder.SizeText(bytes))
        if count>ns.Recorder.WARN_FARMS then saved='|cffffd27a'..saved..' Many farms make login and /reload slower; delete the ones you do not need on the Custom tab.|r' end
        panel.recordingNote:SetText(saved)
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
        if panel.layoutButtons and H.CollapsedLayout then
            local layout=H.CollapsedLayout()
            for key,b in pairs(panel.layoutButtons) do
                local name=key=='vertical' and 'Vertical' or 'Horizontal'
                b:SetText((key==layout and '|cffd9a06b» ' or '|cffd0d0d0')..name..(key==layout and ' «' or '')..'|r')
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
    if panel.calibrationNote and ns.Tracker then
        local c=ns.Tracker.Calibration()
        local npcs,kills=0,0
        for _,o in pairs(type(NgcFarmDB.observed)=='table' and NgcFarmDB.observed or {}) do
            if type(o)=='table' then npcs=npcs+1;kills=kills+(tonumber(o.kills) or 0) end
        end
        panel.calibrationNote:SetText(string.format('Measured: %s, %s in Single Mob (%d sessions, %d kills). Drops seen: %d kills of %d NPC types.',
            c.base and string.format('%.0f kills/h',c.base) or 'not enough data',c.single and string.format('%.0f kills/h',c.single) or 'not enough data',
            c.sessions,c.kills,kills,npcs))
    end
    self:LayoutOptions()                 -- the notes above may have changed height
end

function UI:Profile()
    local p=ns.Recommendations.Profile()
    if panel.manual then
        p.level=tonumber(panel.level:GetText())
        p.skill=tonumber(panel.skill:GetText())
    else
        panel.level:SetText(p.level or '')
        panel.skill:SetText(p.skill or '')
    end
    if p.level and (p.level<1 or p.level>60) then p.level=nil end
    if p.skill and (p.skill<0 or p.skill>400) then p.skill=nil end
    return p
end

function UI:FillMembers(row,y)
    local group=panel.members
    group:Show();place(group,0,y)
    local offset=30
    local names={}
    for _,member in ipairs(row.members or {}) do names[member.name or '?']=(names[member.name or '?'] or 0)+1 end
    for i,member in ipairs(row.members or {}) do
        local b=group.rows[i]
        if not b then
            b=CreateFrame('Button',nil,group);b:SetWidth(638)
            b:SetHighlightTexture(WHITE);do local hl=try(b,'GetHighlightTexture');if hl then try(hl,'SetVertexColor',1,1,1,.05) end end
            b.title=label(b,'',8,-6,340,14)
            b.value=label(b,'',354,-6,276,14);b.value:SetJustifyH('RIGHT')
            b.info=label(b,'',8,-26,622,12);b.info:SetTextColor(.58,.58,.6)
            b:SetScript('OnClick',function(self) UI:CopyMobLink(self.spot) end)
            -- Custom farms: X takes the mob out of the recording (the estimate is recalculated).
            b.remove=button(b,'X',614,-5,20,function(self)
                local farm=self.farmID and ns.Recorder.Get(self.farmID)
                if farm and ns.Recorder.RemoveNPC(farm,self.key) then UI:Refresh() end
            end)
            b.remove:SetHeight(20);b.remove:Hide()
            b.remove:SetScript('OnEnter',function(self) tooltip(self,'Remove this mob',{'Takes its kills, spawn points and its share of loot, coins and XP out of this farm.'}) end)
            b.remove:SetScript('OnLeave',function() GameTooltip:Hide() end)
            group.rows[i]=b
        end
        b.spot=member.spot or {id=member.id,name=member.name}
        b:Show();place(b,0,offset)
        -- Two mobs with one name (different NPC ids) stay apart: the id is shown.
        local twin=row.custom and (names[member.name or '?'] or 0)>1 and type(member.id)=='number' and member.id>0
        b.title:SetText(b.spot.name..(twin and ('  |cff8f8f94#'..member.id..'|r') or '')..'  [copy link]');b.title:SetHeight(0)
        local height=b.title:GetStringHeight()
        b.title:SetHeight(height+2);place(b.info,8,height+10)
        if row.custom then
            b.remove:Show();b.remove.farmID=row.custom.id;b.remove.key=member.id and member.id~=0 and member.id or member.name
            b.value:SetWidth(250)
            -- My kills of this NPC (saved); while continuing this farm: saved + this session.
            local live=ns.Recorder.SessionKillsOf(row.custom.id,b.remove.key)
            b.value:SetText(live>0 and string.format('%d saved + %d this session = |cffd9a06b%d|r',member.kills,live,member.kills+live)
                or ('|cff8f8f94my kills:|r '..member.kills))
            b.info:SetText(string.format('%.0f kills/h in the recording',member.kills*3600/math.max(row.custom.seconds or 0,60))
                ..(member.seen and string.format('  •  seen %d',member.seen) or ''))
        else
        b.remove:Hide();b.value:SetWidth(276)
        b.value:SetText(money(member.contribution)..' / loop')
        local level=b.spot.min and b.spot.max and string.format('Level %d–%d  •  ',b.spot.min,b.spot.max) or ''
        b.info:SetText(level..tostring(member.locationCount or 0)..' spawns in this farm'
            ..(member.skinBlocked and not row.noSkinning and ('  •  |cffffc470loot only (Skinning '..member.requiredSkill..')|r') or ''))
        end
        local rowHeight=math.max(46,height+28)
        b:SetHeight(rowHeight);offset=offset+rowHeight
    end
    for i=#(row.members or {})+1,#group.rows do group.rows[i]:Hide();group.rows[i].spot=nil end
    group:SetHeight(offset)
    return y+offset+14
end


-- Drop chances of a custom farm: a short line over the loot table, what they are based on
-- (and their limits) in its tooltip.
function UI.DropSample(f,row)
    local R=ns.Recorder
    if not f.drop then
        return {text='Drop chances: not recorded for this farm',title='Drop chances',
            lines={'This farm was recorded without loot observations. Continue recording to collect them.'}}
    end
    local t=R.DropTotals(f.drop)
    local small=t.obs<(R.SMALL_SAMPLE or 20)
    local lines={'Share of the corpses you looted that had the item. Your own sample, not the official drop rate.'}
    if small then lines[#lines+1]={'Small sample: under '..(R.SMALL_SAMPLE or 20)..' corpses, a rough hint only.',warn=true} end
    if t.empty>0 then lines[#lines+1]=t.empty..' of them had nothing to loot.' end
    if t.group>0 then lines[#lines+1]=t.group..' corpses opened in a group are not counted.' end
    local missing=(row.routeKills or 0)-t.kills
    if missing>0 then lines[#lines+1]=string.format('%d earlier kills have no loot observations (observed since %s).',missing,stamp(f.drop.since or 0)) end
    return {text=string.format('Drop chances: %d corpse%s observed',t.obs,t.obs==1 and '' or 's')..(small and '  •  |cffffc470small sample|r' or ''),
        title='Drop chances',lines=lines}
end

-- Tooltip of the map points (custom farm details).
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

-- Tooltips of the three cards of a custom farm (values from the row and the grade table).
function UI.CustomCardTips(row,f,live)
    local R=ns.Recorder
    local share=row.recordedShare or 1
    local est={'Value of the items per hour at current prices. Coins are not included.'}
    if row.modelPerHour and share<1 then
        est[#est+1]=string.format('Your recording %d%%, loot tables %d%% (database drops of these mobs at your kill rate).',
            math.floor(share*100+.5),math.floor((1-share)*100+.5))
    else est[#est+1]='From your recording only.' end
    if (row.excludedCount or 0)>0 then
        est[#est+1]=string.format('%d removed item%s left out (recorded loot with %s: %s/h).',row.excludedCount,row.excludedCount==1 and '' or 's',
            row.excludedCount==1 and 'it' or 'them',money(row.allRecordedPerHour or 0))
    end
    if (row.missing or 0)>0 then est[#est+1]={row.missing..' item'..(row.missing==1 and '' or 's')..' without a price add nothing.',warn=true} end
    local hours=math.max(f.seconds or 0,60)/3600
    local kph={'Your kills divided by the recorded time.'}
    if (row.coinsPerHour or 0)>0 then kph[#kph+1]='Coins: '..money(row.coinsPerHour)..'/h' end
    local kills=live and (live.saved+live.session) or row.routeKills or 0
    local seconds=(f.seconds or 0)+(live and live.seconds or 0)
    local grade=live and R.Grade(kills,seconds) or row.grade
    local nextGrade=R.NextGrade and R.NextGrade(grade)
    local sample
    if nextGrade then
        sample={'Next: '..nextGrade.name,string.format('Kills: %d / %d',kills,nextGrade.kills),
            string.format('Time: %d / %d min',math.floor(seconds/60),nextGrade.minutes),
            'A higher grade gives your recording more weight in the estimate.'}
    else sample={'Highest grade reached.','The estimate relies mostly on your recording.'} end
    if R.GradeThresholds then sample[#sample+1]='Grades (kills and minutes): '..R.GradeThresholds()..'.' end
    return {
        function(self) tooltip(self,'Est. / hour',est) end,
        function(self) tooltip(self,'Kills / hour',kph) end,
        function(self) tooltip(self,'Sample: '..grade.name,sample) end,
    }
end

-- A recorded custom farm: what was actually killed and looted, valued at current prices.
function UI:CustomDetails(row)
    local f=row.custom
    self:ShowWaypoint(row)
    panel.routeTitle:Show()
    local y=flow(panel.routeTitle,ns.Recorder.GradeIcon(row.grade,18)..' '..f.name..' • custom farm (recorded)',0,2)+10
    panel.detail:SetWidth(430)
    local detailY=y
    y=flow(panel.detail,(f.zone or '?')..'   •   recorded '..stamp(f.started or 0)..'   •   '..duration(f.seconds)..' h'
        ..string.format('\n%d NPC types   •   %d kills   •   %d mobs seen',#row.members,row.routeKills,row.seenCount or 0)
        ..((f.removedNPCs and #f.removedNPCs>0) and ('\nRemoved: '..table.concat(f.removedNPCs,', ')) or ''),0,y)+10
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
    -- Main value, one short caption each; the details are in the cards' tooltips.
    local share=row.recordedShare or 1
    cards[1].title:SetText('EST. / HOUR');cards[1].value:SetText(money(row.perHour)..((row.missing or 0)>0 and ' |cffffc470*|r' or ''))
    cards[1].caption:SetText((row.modelPerHour and share<1) and 'Recording + loot tables' or 'From your recording')
    cards[2].title:SetText('KILLS / HOUR');cards[2].value:SetText(string.format('%.0f',row.killsPerHour))
    cards[2].caption:SetText((row.xpPerHour or 0)>0 and (thousands(row.xpPerHour)..' XP/h') or ((row.coinsPerHour or 0)>0 and ('coins '..money(row.coinsPerHour)..'/h') or ''))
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
    if row.missing>0 then warnings[#warnings+1]='No price for '..row.missing..' item'..(row.missing==1 and '' or 's')..': the estimate is incomplete.' end
    if row.stale>0 then warnings[#warnings+1]='Outdated AH price for '..row.stale..' item'..(row.stale==1 and '' or 's')..'.' end
    if #warnings>0 then panel.warnings:Show();y=flow(panel.warnings,table.concat(warnings,'\n'),0,y)+10 end
    if #row.members>0 then y=self:FillMembers(row,y) end
    panel.split:Show()
    y=flow(panel.split,'Value / hour: Vendor '..money(row.vendor)..'  •  AH net '..money(row.auction),0,y)+16
    -- My drop chance per item (raw counts of the observed corpses; see Recorder.DropTexts).
    for _,d in ipairs(row.details) do
        local info=ns.Recorder.DropTexts(d.item.id,f.drop,f,f.items and f.items[d.item.id])
        d.myDrop=info.short
        d.dropLines={}
        for _,line in ipairs(info.lines) do
            d.dropLines[#d.dropLines+1]=string.format('|cff%02x%02x%02x%s|r',math.floor(line[2]*255),math.floor(line[3]*255),math.floor(line[4]*255),line[1])
        end
    end
    local lootGroup=panel.groups.loot
    lootGroup.title:SetText('Loot  |cff8f8f94'..#row.details..' item'..(#row.details==1 and '' or 's')..' listed'
        ..((row.excludedCount or 0)>0 and ('  •  '..row.excludedCount..' removed') or '')..'|r')
    y=self:FillGroup(lootGroup,row.details,'loot',row.loot,y,true,'hour',f.id,
        (row.excludedCount or 0)>0 and 'No items on this farm\'s list: every item was removed. Restore them under Removed items.' or 'No items recorded on this farm.',
        UI.DropSample(f,row))
    y=self:FillRemoved(row,y)
    panel.customDelete:Show();place(panel.customDelete,0,y);panel.customDelete.farmID=f.id
    panel.customExport:Show();place(panel.customExport,230,y);panel.customExport.farmID=f.id
    local Rec=ns.Recorder
    panel.customContinue:Show();place(panel.customContinue,390,y);panel.customContinue.farmID=f.id
    panel.customContinue:SetEnabled((Rec.Enabled() and not Rec.IsRecording()) and true or false)
    y=y+37
    if ns.MobMarkers then
        local ids={}
        for _,m in ipairs(row.members) do if type(m.id)=='number' and m.id>0 then ids[#ids+1]=m.id end end
        table.sort(ids);ns.MobMarkers:SetRouteNPCs(ids)
    end
    panel.content:SetHeight(math.max(390,y+12))
end

function UI:Details(row,emptyMessage)
    if ns.MapOverlay then ns.MapOverlay:SetRow(row) end
    for _,widget in ipairs(panel.detailWidgets) do widget:Hide() end
    panel.detail:Show();panel.detail:SetWidth(638)
    for _,card in ipairs(panel.cards) do card.tip=nil end
    if row and row.custom then return self:CustomDetails(row) end
    if not row then
        UI.tooltipCell=nil;GameTooltip:Hide()
        flow(panel.detail,emptyMessage or 'No available farming spots.\n\nCheck your level and Skinning skill, or enable "Show unavailable".\n\nThe database currently includes '..#ns.Spots..' farming spots.',0,12)
        panel.content:SetHeight(390)
        panel.scroll:SetVerticalScroll(0)
        return
    end
    local s=row.spot
    self:ShowWaypoint(row)
    local perLoop=row.mode=='ultimate'
    local location=s.zone
    if s.x>0 then location=location..string.format('  •  %.1f, %.1f',s.x,s.y) end
    local y
    if perLoop then
        panel.routeTitle:Show()
        y=flow(panel.routeTitle,s.name..' • farm area',0,2)+10
        y=flow(panel.detail,location..string.format('\n%d NPC types   •   ',#(row.members or {}))..(row.noSkinning and 'Loot only (no Skinning)' or 'Skinning '..row.required),0,y)+14
    else
        panel.mobLink:Show();panel.mobLink.spot=s
        panel.mobLink:SetText(s.name..'   [copy link]')
        y=flow(panel.detail,location..string.format('\nLevel %d–%d   •   ',s.min,s.max)..(row.noSkinning and 'Loot only (no Skinning)' or 'Skinning '..row.required),0,40)+14
    end

    panel.stats:Show();place(panel.stats,0,y)
    panel.cards[1].title:SetText(perLoop and 'VALUE / LOOP' or 'VALUE / KILL')
    panel.cards[3].title:SetText(perLoop and 'FARM AREA' or 'FARM SCORE')
    panel.cards[1].value:SetText(money(perLoop and row.routeValue or row.total))
    panel.cards[2].value:SetText(money(row.perHour))
    panel.cards[3].value:SetText(perLoop and string.format('%d spawns',row.routeKills or 0) or string.format('%.1f pts',row.score))
    panel.cards[1].caption:SetText(perLoop and tostring(row.routeKills or 0)..' locations / loop' or (row.noSkinning and 'Loot only' or 'Loot + Skinning'))
    panel.cards[2].caption:SetText(perLoop and 'Includes travel + waiting' or panel.kph:GetText()..' kills/h • '..(panel.kphMeasured and 'measured' or 'estimate'))
    panel.cards[3].caption:SetText(perLoop and string.format('%d NPC types on the map',#(row.members or {})) or string.format('Spawn weight: %.0f%%',row.spawnWeight*100))
    y=y+UI:FitCards()+13

    local availability
    if perLoop then
        availability=string.format('%d spawn points of %d NPC types  •  %.1f min to clear the area',
            row.routeKills or 0,#(row.members or {}),(row.cycleSeconds or 0)/60)
    else
        availability=row.spawnKnown and string.format('Classic DB (Questie): %d spawns in this zone',row.spawnCount)
            or 'Classic DB: spawn count unavailable • assumed weight 50%'
    end
    panel.availability:Show()
    y=flow(panel.availability,availability,0,y)+8

    local warnings={}
    if not row.eligible then warnings[#warnings+1]='Unavailable: '..row.reason..(perLoop and '.' or '. Value assumes requirements are met.') end
    if row.missing>0 then warnings[#warnings+1]='Incomplete total: missing prices for '..row.missing..' items.' end
    if row.stale>0 then warnings[#warnings+1]='Outdated AH prices: '..row.stale..' items (over 48 hours old or no timestamp).' end
    if #warnings>0 then
        panel.warnings:Show()
        y=flow(panel.warnings,table.concat(warnings,'\n'),0,y)+10
    end

    if perLoop and #(row.members or {})>0 then y=self:FillMembers(row,y) end
    if ns.MobMarkers then
        local ids={}
        if perLoop then for _,m in ipairs(row.members or {}) do ids[#ids+1]=m.id end;table.sort(ids) end
        ns.MobMarkers:SetRouteNPCs(ids)
    end
    panel.split:Show()
    y=flow(panel.split,(perLoop and 'Value / loop: Vendor ' or 'Value / kill: Vendor ')..money(row.vendor)..'  •  AH net '..money(row.auction),0,y)+16
    panel.groups.loot.title:SetText('Loot')
    y=self:FillGroup(panel.groups.loot,row.details,'loot',row.loot,y,perLoop)
    if not row.noSkinning then y=self:FillGroup(panel.groups.skin,row.details,'skin',row.skin,y,perLoop) end

    panel.spotNote:Show()
    y=flow(panel.spotNote,perLoop and 'Approximate farm area from Classic spawn points (about 10 m around each), not live mobs. Competition and terrain can slow you down.' or s.note,0,y)+14
    panel.notesButton:Show();place(panel.notesButton,0,y)
    panel.notesButton:SetText(panel.notesExpanded and 'Hide method and sources' or 'Method and sources')
    y=y+37
    if panel.notesExpanded then
        local slug=s.name:lower():gsub(' ','-')
        local text=perLoop and {
            '|cffd9a06bReading the farm|r',
            'One loop clears every selected spawn point once. Value / loop is expected loot plus Skinning materials across all participating mobs. Quantity / loop sums drop chance × average quantity across those locations; it is not a guaranteed drop count.',
            'Vendor and AH net prices are per item. Gold highlights the selected price. Poor quality (gray) items use vendor prices; other items use the higher of vendor and AH after the auction house cut.',
            '',
            '|cffd9a06bTravel and hourly estimate|r',
            'Kills/h (base) includes fighting, looting, and Skinning. The estimate adds a rough walking time between spawn points (7 yards/second, straight lines). Respawn times are not modeled: every spawn is assumed to be up when you get there. The map shows the area only, not a path to follow.',
            'Extended Farm starts with the example NPC\'s locations in the 300-yard core, then adds locations of any eligible NPC within 800 yards (more of the example NPC or nearby mobs worth killing) only when modeled gold/hour improves, up to '..ns.Routes.MAX_NODES..' locations. It is never worse than clearing every eligible mob in the 300-yard core. Greedy selection does not guarantee the best possible farm.',
            row.assumptions or '',
            '',
            '|cffd9a06bData coverage and sources|r',
            'Coordinates and drop rates use a Classic baseline. Live availability, competition, and terrain are unknown. Coins, rare equipment, repairs, and lost auction deposits are excluded.',
            row.source or '',
            'Click any NPC name above to copy its Bind on Forever link.',
        } or {
            '|cffd9a06bReading the table|r',
            'Vendor and net Auction House prices are per item. Gold highlights the selected price. Value / kill = drop chance × average quantity × selected price. A quantity of 1–2 uses an average of 1.5.',
            'Poor quality (gray) items use the vendor sell price. Other items use the higher of the vendor price and the AH price after the auction house cut. A dash means a missing price or an unused AH price for a gray item.',
            '',
            '|cffd9a06bRanking and kill rate|r',
            'Score = loot value per kill in copper × N/(N+15). N is the number of spawns in this zone (Questie): 5 gives 25%, 15 gives 50%, and 45 gives 75%. Locations do not represent the number of creatures alive at once or a measured respawn rate.',
            'The hourly estimate uses the entered kill rate. Spawn weight affects the ranking; loot prices stay the same. Competition, travel time, and DPS are not measured.',
            '',
            '|cffd9a06bData coverage|r',
            'Drop rates use a Classic baseline and have not been verified on Forever; while a session runs, your own drops are counted per NPC (green "you" in the DROP column, Options → Use my drop rates). Totals include selected loot and Skinning materials. Coins, rare equipment, repairs, and lost auction deposits are excluded. Clam contents are not valued separately.',
            '',
            '|cffd9a06bSources • NPC '..s.id..'|r',
            'Loot / location: https://bindonforever.com/npc/'..s.id,
            'Spawns: Questie database (spawn count in this zone) and wowforeverfriends.org (positions)',
            'Skinning:\nhttps://www.wowforeverfriends.org/npcs/'..s.id..'/'..slug..'/',
        }
        panel.notes:Show()
        y=flow(panel.notes,table.concat(text,'\n'),0,y)+12
    end
    panel.content:SetHeight(math.max(390,y+12))
    panel.scroll:SetVerticalScroll(math.min(panel.scroll:GetVerticalScroll(),math.max(0,panel.content:GetHeight()-panel.scroll:GetHeight())))
end

function UI:Refresh(background)
    if not panel or not panel:IsShown() then return end
    UI.dirty=false
    if panel.tab=='history' then panel.dataStatus:SetText(self:DataStatusText());self:RefreshHistory();return end
    if panel.tab=='options' then panel.dataStatus:SetText(self:DataStatusText());self:RefreshOptions();return end
    if panel.tab:find('^module:') then return end                 -- a module page is open
    local mode=currentMode()
    local perLoop=mode~='single'
    panel.kphLabel:SetText(perLoop and 'Kills/h (base)' or 'Kills/h (est.)')
    local custom=perLoop and NgcFarmDB.listTab=='custom' and ns.Recorder~=nil
    panel.listTitle:SetText(perLoop and 'FARM AREAS' or 'FARMING SPOTS')
    if perLoop then panel.listTitle:Hide();panel.listTabs.routes:Show();panel.listTabs.custom:Show()
    else panel.listTitle:Show();panel.listTabs.routes:Hide();panel.listTabs.custom:Hide() end
    self:PaintMaterials(custom)
    panel.listTabs.routes:SetText((custom and '|cffd0d0d0' or '|cffd9a06b')..'Farm areas|r')
    panel.listTabs.custom:SetText((custom and '|cffd9a06b' or '|cffd0d0d0')..'Custom ('..#(ns.Recorder and ns.Recorder.List() or {})..')|r')
    panel.listHint:SetText((custom and 'Recorded farms, current prices' or perLoop and 'Expected gold/hour per area' or 'Loot value × availability')..'  •  right-click: map')
    for _,entry in ipairs(modes) do
        panel.modeButtons[entry[1]]:SetText((mode==entry[1] and '|cffd9a06b' or '|cffd0d0d0')..entry[2]..'|r')
    end
    self:PaintSidebar()
    panel.dataStatus:SetText(self:DataStatusText())
    local profile=self:Profile()
    local measuredKPH,measured
    if ns.Tracker then measuredKPH,measured=ns.Tracker.KillsPerHour(mode) end
    if measured then panel.kph:SetText(tostring(measuredKPH));panel.kphLabel:SetText('Kills/h (yours)')
    else
        if panel.kphMeasured then panel.kph:SetText(tostring(NgcFarmDB.killsPerHour or 60)) end
    end
    panel.kphMeasured=measured
    local kph=tonumber(panel.kph:GetText())
    if not kph or kph<1 or kph>1000 then
        panel.status:SetText('Enter a kill rate between 1 and 1,000 kills per hour.')
        for _,b in ipairs(panel.rows) do b:Hide();b.row=nil;b.selected:Hide() end
        panel.listContent:SetHeight(panel.listScroll:GetHeight())
        panel.listScroll:SetVerticalScroll(0)
        self:Details(nil,'Results paused.\n\nEnter a kill rate between 1 and 1,000 kills per hour to calculate farming values.')
        return
    end
    if not measured then NgcFarmDB.killsPerHour=kph end
    local options={fee=NgcFarmDB.fee,killsPerHour=kph,mode=mode,observed=NgcFarmDB.useObserved==true,farmType=ns.Recommendations.FarmType(),
        vendorOnly=panel.vendor:GetChecked() and true or false,showLocked=panel.locked:GetChecked() and true or false,
        noSkinning=ns.Recommendations.NoSkinning()}
    NgcFarmDB.vendorOnly,NgcFarmDB.showLocked=options.vendorOnly,options.showLocked
    if ns.MobMarkers and ns.MobMarkers.InvalidateList then ns.MobMarkers:InvalidateList() end
    local rows
    if custom then
        rows={}
        for _,farm in ipairs(ns.Recorder.List()) do rows[#rows+1]=ns.Recorder.Evaluate(farm,options) end
    elseif perLoop and background and not ns.Routes.Cached(profile,options) then
        -- Timer refresh: rank the farm areas in the background (no frame hitch) and
        -- redraw when that finishes; the current list stays until then.
        if not UI.ranking then
            UI.ranking=true
            ns.Routes.RankAsync(profile,options,function() UI.ranking=false;if panel:IsShown() then UI:Refresh(true) end end)
        end
        return
    else rows=perLoop and ns.Routes.Rank(profile,options) or ns.Recommendations.Rank(profile,options) end
    local modeName=modeNames[mode]
    local locked=0
    for _,r in ipairs(rows) do if not r.eligible then locked=locked+1 end end
    panel.status:SetText(string.format('%s | %s | %s • %s%s | %d %s%s | AH cut %.0f%%',
        panel.manual and 'Manual profile' or 'Your character',profile.faction or '?',modeName,ns.Recommendations.FarmLabel(),
        '',#rows-locked,custom and 'custom farms' or perLoop and 'routes' or 'spots',
        options.showLocked and string.format(' + %d unavailable',locked) or '',NgcFarmDB.fee*100))
    if profile.skill==nil and not options.noSkinning and options.farmType~='cloth' then panel.status:SetText('Skinning skill unavailable. Enter it manually (0 = profession not learned).') end
    local selected
    -- The list shows the best MAX_LIST farms (frames are created only for those).
    local shown=math.min(#rows,UI.MAX_LIST)
    for i=1,shown do self:ListRow(i) end
    for i,b in ipairs(panel.rows) do
        local row=i<=shown and rows[i] or nil
        if row then
            b:Show();b.row=row
            b.title:SetText((row.grade and (ns.Recorder.GradeIcon(row.grade,14)..' ') or '')..(row.eligible and '|cffececec' or '|cff999999')..row.spot.name..'|r')
            if b.delete then if row.custom then b.delete:Show();b.delete.farmID=row.custom.id else b.delete:Hide() end end
            b.value:SetWidth(row.custom and 252 or 276)   -- keep clear of the X
            b.avg:SetText(UI.AverageText(row))
            if row.custom then
                b.subtitle:SetText(row.spot.zone..'\n'..row.grade.name..' sample  •  '..row.routeKills..' kills  •  '..duration(row.custom.seconds)..' h')
                b.value:SetText(string.format('%.0f kills/h  •  %d spawn%s',row.killsPerHour,row.spawnCount or 0,(row.spawnCount or 0)==1 and '' or 's')..(row.missing>0 and ' *' or ''))
            elseif perLoop then
                b.subtitle:SetText(row.spot.zone..string.format('\n%d NPC types  •  %d spawns',#(row.members or {}),row.routeKills or 0))
                b.value:SetText(row.eligible and (string.format('%.1f min to clear  •  avg %s/kill',(row.cycleSeconds or 0)/60,money(UI.AverageValue(row) or 0))..(row.missing>0 and ' *' or '')) or ('|cffffa18a'..row.reason..'|r'))
            else
                b.subtitle:SetText(row.spot.zone..'\nLevel '..row.spot.min..'–'..row.spot.max..'  •  '..(row.noSkinning and 'Loot only' or 'Skinning '..row.required))
                b.value:SetText(row.eligible and (string.format('%.1f pts  •  %s locations',row.score,
                    row.spawnKnown and tostring(row.spawnCount) or '?')..(row.missing>0 and ' *' or '')) or ('|cffffa18a'..row.reason..'|r'))
            end
            if row.spot.id==panel.selected then selected=row end
        else b:Hide();b.row=nil end
    end
    panel.listContent:SetHeight(math.max(panel.listScroll:GetHeight(),shown*94))
    if #rows>shown then panel.listHint:SetText(string.format('Top %d of %d  •  ',shown,#rows)..panel.listHint:GetText()) end
    panel.listScroll:SetVerticalScroll(math.min(panel.listScroll:GetVerticalScroll(),math.max(0,panel.listContent:GetHeight()-panel.listScroll:GetHeight())))
    -- Recording a custom farm: no farm is selected or used (the choice comes back after Stop).
    if ns.Recorder and ns.Recorder.IsRecording() then
        if panel.selected then panel.selectedBeforeRec=panel.selected end
        panel.selected=nil
        for _,b in ipairs(panel.rows) do b.selected:Hide() end
        self:Details(nil,'Recording a custom farm.\n\nNo farm is selected while recording: the session, the map and the nameplate marks follow only the mobs you kill now. Press Stop in the Session window to save the recording and choose a farm again.')
        return
    end
    if UI.pendingSelect then
        panel.selected,UI.pendingSelect,panel.selectedBeforeRec=UI.pendingSelect,nil,nil   -- the farm just recorded / imported
        selected=nil
    elseif panel.selectedBeforeRec then panel.selected,panel.selectedBeforeRec=panel.selectedBeforeRec,nil end
    if not selected and panel.selected then
        for _,row in ipairs(rows) do if row.spot.id==panel.selected then selected=row;break end end
    end
    selected=selected or rows[1]
    panel.selected=selected and selected.spot.id
    for _,b in ipairs(panel.rows) do
        if b.row and b.row.spot.id==panel.selected then b.selected:Show() else b.selected:Hide() end
    end
    if custom and not selected then
        self:Details(nil,'No recorded farms yet.\n\nTurn on Options → Experimental → "Record custom farms", then press Rec in the Session window, farm, and press Stop to save the farm here.')
        return
    end
    self:Details(selected,perLoop and 'No available farm areas.\n\nCheck your level and Skinning skill, or enable "Show unavailable" to see why a farm cannot be calculated.' or nil)
end


-- After Stop: show the farm that was just recorded (Extended Farm -> Custom) and draw it
-- on the map. A recording that saved nothing leaves the previous choice in place.
function UI:ShowRecorded(farm)
    if type(farm)~='table' or not farm.id then return end
    NgcFarmDB.mode,NgcFarmDB.listTab='ultimate','custom'
    NgcFarmDB.mapSpot='c'..farm.id
    UI.pendingSelect='c'..farm.id
    if ns.MapOverlay then ns.MapOverlay.row=nil end      -- rebuilt from mapSpot until the window sets it
    if panel then panel.listScroll:SetVerticalScroll(0) end
end

-- Average value of one kill on this farm (loot + Skinning), for the list.
function UI.AverageValue(row)
    if row.custom then return (row.killsPerHour or 0)>0 and row.perHour/row.killsPerHour or nil end
    if row.mode=='ultimate' then return (row.routeKills or 0)>0 and (row.routeValue or 0)/row.routeKills or nil end
    return row.total
end
-- Estimated gold per hour shown beside each farm name.
function UI.AverageText(row)
    local v=row.perHour
    return v and (money(v)..'/h') or ''
end

UI.MAX_LIST=100
-- One row of the left list; rows are created as needed (hundreds of spots).
function UI:ListRow(i)
    if panel.rows[i] then return panel.rows[i] end
    local listContent=panel.listContent
    local b=CreateFrame('Button',nil,listContent);b:SetPoint('TOPLEFT',0,-(i-1)*94);b:SetSize(296,91)
    local bg=b:CreateTexture(nil,'BACKGROUND');bg:SetAllPoints();bg:SetColorTexture(.10,.10,.11,.9)
    b.selected=b:CreateTexture(nil,'ARTWORK');b.selected:SetAllPoints();b.selected:SetColorTexture(gold[1],gold[2],gold[3],.14);b.selected:Hide()
    local bar=b:CreateTexture(nil,'OVERLAY');bar:SetPoint('TOPLEFT');bar:SetSize(3,91);bar:SetColorTexture(gold[1],gold[2],gold[3],1)
    b.selected.bar=bar;bar:Hide()
    local show,hide=b.selected.Show,b.selected.Hide
    b.selected.Show=function(self) show(self);bar:Show() end
    b.selected.Hide=function(self) hide(self);bar:Hide() end
    b:SetHighlightTexture(WHITE)
    local hl=try(b,'GetHighlightTexture');if hl then try(hl,'SetVertexColor',1,1,1,.05) end
    b.title=label(b,'',10,-8,170,14);b.subtitle=label(b,'',10,-31,276,13)
    try(b.title,'SetWordWrap',false);try(b.title,'SetMaxLines',1)
    b.avg=label(b,'',150,-9,136,12);b.avg:SetJustifyH('RIGHT');b.avg:SetTextColor(gold[1],gold[2],gold[3])
    -- Custom farms: X removes the recording.
    b.delete=button(b,'X',270,-64,20,function(self)
        if self.farmID and ns.Recorder and ns.Recorder.Remove(self.farmID) then panel.selected=nil;UI:Refresh() end
    end)
    b.delete:SetHeight(20);b.delete:Hide()
    b.delete:SetScript('OnEnter',function(self) tooltip(self,'Delete this custom farm',{'Removes the recording from the list.'}) end)
    b.delete:SetScript('OnLeave',function() GameTooltip:Hide() end)
    b.value=label(b,'',10,-70,276,13)
    try(b,'RegisterForClicks','LeftButtonUp','RightButtonUp')
    b:SetScript('OnClick',function(self,mouse)
        -- Right-click: preview the farm's area on the world map (the choice stays as it is).
        if mouse=='RightButton' then if self.row and ns.MapOverlay then ns.MapOverlay:Preview(self.row) end return end
        if ns.Recorder and ns.Recorder.IsRecording() then return end   -- no farm can be chosen while recording
        if self.row then panel.selected=self.row.spot.id;panel.scroll:SetVerticalScroll(0);UI:Refresh() end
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

    -- Sidebar: logo, navigation, modes, tools.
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
    panel.tabs.farming=navButton(side,'Farming',-104,function() UI:SelectTab('farming') end)
    panel.tabs.history=navButton(side,'History',-138,function() UI:SelectTab('history') end)
    panel.tabs.options=navButton(side,'Options',-172,function() UI:SelectTab('options') end)
    local function section(text,y) local l=label(side,text,24,y,190,13);l:SetTextColor(gold[1],gold[2],gold[3]);return l end
    section('Modes',-226)
    panel.modeButtons={}
    for i,entry in ipairs(modes) do
        local mode,name=entry[1],entry[2]
        local b=navButton(side,name,-246-(i-1)*34,function()
            NgcFarmDB.mode=mode;panel.selected=nil
            if panel.tab~='farming' then UI:SelectTab('farming') end
            if ns.MobMarkers then ns.MobMarkers:RefreshPlates() end
            panel.scroll:SetVerticalScroll(0);panel.listScroll:SetVerticalScroll(0);UI:Refresh()
        end)
        b:SetScript('OnEnter',function(self)
            local description=mode=='single' and 'Compare one NPC type using loot value and spawn availability.'
                or 'Farm area: the example NPC plus nearby mobs worth killing, added only when modeled gold/hour improves (walking included; respawn times are not modeled).'
            tooltip(self,name,{description})
        end)
        b:SetScript('OnLeave',function() GameTooltip:Hide() end)
        panel.modeButtons[mode]=b
    end
    -- Modules: separate addons that add a page here (Modules.lua, NgcFarmAPI).
    section('Modules',-336)
    panel.moduleButtons={}
    panel.moduleEmpty=label(side,'No modules installed',28,-362,190,12);panel.moduleEmpty:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])
    panel.modulePages={}
    panel.version=label(side,'v'..(((C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata or function() end)(addon or 'NgcFarm','Version') or '2.0'),24,-792,190,11)
    panel.version:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])

    -- Header: page title, data status, window scale, close.
    panel.header=label(panel,'Farming',258,-22,600,30)
    panel.dataStatus=label(panel,'',260,-64,1000,12);panel.dataStatus:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])
    try(panel.dataStatus,'SetMaxLines',2)   -- AH line + data line; never runs into the content below
    -- Header tool: the session window button (the farm-area switch lives in Options -> Map).
    panel.sessionButton=button(panel,'Session window',780,-22,150,function()
        if ns.SessionHUD then ns.SessionHUD:Toggle() end
        UI:PaintSidebar()
    end)
    panel.sessionButton:SetHeight(26)
    local scaleLabel=label(panel,'Window Scale',948,-28,110,12);scaleLabel:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3])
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

    label(body,'Level',24,-89,60);panel.level=edit(body,80,-85,45)
    label(body,'Skinning',148,-89,75);panel.skill=edit(body,226,-85,55)
    panel.kphLabel=label(body,'Kills/h (est.)',306,-89,126);panel.kph=edit(body,441,-85,60)
    panel.kph:SetText(NgcFarmDB.killsPerHour or 60)
    for _,e in ipairs({panel.level,panel.skill}) do
        e:SetScript('OnTextChanged',function(_,user) if user then panel.manual=true end end)
    end
    button(body,'My Character',536,-85,128,function() panel.manual=false;UI:Refresh() end)
    button(body,'Calculate',678,-85,108,function() UI:Refresh() end)
    panel.status=label(body,'',24,-157,980,13)
    panel.listTitle=label(body,'FARMING SPOTS',24,-186,220,14);panel.listTitle:SetTextColor(unpack(gold))
    panel.listTabs={}
    panel.listTabs.routes=button(body,'Farm areas',22,-180,112,function()
        NgcFarmDB.listTab='routes';panel.selected=nil;panel.listScroll:SetVerticalScroll(0);UI:Refresh()
    end)
    panel.listTabs.custom=button(body,'Custom (0)',138,-180,112,function()
        NgcFarmDB.listTab='custom';panel.selected=nil;panel.listScroll:SetVerticalScroll(0);UI:Refresh()
    end)
    panel.listTabs.custom:SetScript('OnEnter',function(self) tooltip(self,'Custom farms',{'Farms you recorded yourself (Options → Experimental).'}) end)
    panel.listTabs.custom:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.listHint=label(body,'Loot value × availability',24,-208,296,12);panel.listHint:SetTextColor(.58,.58,.6)
    -- Skinning / Tailoring switches: coloured = counted, grey = off. Left-click toggles,
    -- right-click goes back to automatic (detected from your professions).
    panel.matButtons={}
    for i,entry in ipairs({{'skin','useSkinning','Interface\\Icons\\INV_Misc_Pelt_Wolf_01','Skinning',
            'Skinnable farms with Skinning materials.','Off: Skinning farms are hidden and every farm is valued as corpse loot only.'},
        {'cloth','useCloth','Interface\\Icons\\Trade_Tailoring','Tailoring (cloth)',
            'Humanoid farms that drop cloth (corpse loot).','Off: cloth farms are hidden.'}}) do
        local key,field=entry[1],entry[2]
        local b=CreateFrame('Button',nil,body,'BackdropTemplate')
        b:SetSize(26,25);b:SetPoint('TOPLEFT',258+(i-1)*31,-180)
        skin(b,THEME.control,THEME.controlEdge)
        if type(b.CreateTexture)=='function' then
            b.icon=b:CreateTexture(nil,'ARTWORK');b.icon:SetPoint('TOPLEFT',3,-3);b.icon:SetPoint('BOTTOMRIGHT',-3,3)
            try(b.icon,'SetTexture',entry[3]);try(b.icon,'SetTexCoord',.08,.92,.08,.92)
        end
        try(b,'RegisterForClicks','LeftButtonUp','RightButtonUp')
        b:SetScript('OnClick',function(self,mouse)
            if mouse=='RightButton' then NgcFarmDB[field]=nil
            else
                local skinOn,clothOn=ns.Recommendations.Wants()
                NgcFarmDB[field]=not (key=='skin' and skinOn or key=='cloth' and clothOn)
            end
            UI:FarmTypeChanged()
            if try(self,'IsMouseOver') then local fn=try(self,'GetScript','OnEnter');if fn then fn(self) end end
        end)
        b:SetScript('OnEnter',function(self)
            local skinOn,clothOn=ns.Recommendations.Wants()
            local on=key=='skin' and skinOn or key=='cloth' and clothOn
            local p=ns.Recommendations.Professions()
            local learned=key=='skin' and p.skinning or p.tailoring
            tooltip(self,entry[4]..(on and ' |cff8bd5ab(on)|r' or ' |cff8f8f94(off)|r'),{entry[5],entry[6],
                (NgcFarmDB[field]==nil and 'Automatic: ' or 'Set by you (right-click: automatic). Detected: ')
                    ..(learned and learned>0 and ('learned, '..learned) or learned==0 and 'not learned' or (key=='skin' and 'unknown (on)' or 'not learned')),
                'Custom farms always count both.'})
        end)
        b:SetScript('OnLeave',function() GameTooltip:Hide() end)
        panel.matButtons[key]=b
    end
    panel.importButton=button(body,'Import',258,-180,58,function() UI:ImportFarm() end)
    panel.importButton:SetScript('OnEnter',function(self) tooltip(self,'Import a custom farm',{'Paste a farm code someone exported (NGCF1:...).'}) end)
    panel.importButton:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.importButton:Hide()

    panel.rows={}
    local listScroll=CreateFrame('ScrollFrame',nil,body,'UIPanelScrollFrameTemplate')
    listScroll:SetPoint('TOPLEFT',22,-234);listScroll:SetSize(296,450)
    local listContent=CreateFrame('Frame',nil,listScroll);listContent:SetSize(296,940)
    listScroll:SetScrollChild(listContent)
    panel.listScroll=listScroll;panel.listContent=listContent
    for i=1,10 do UI:ListRow(i) end

    panel.scroll=CreateFrame('ScrollFrame',nil,body,'UIPanelScrollFrameTemplate')
    panel.scroll:SetPoint('TOPLEFT',358,-186);panel.scroll:SetSize(638,498)
    panel.content=CreateFrame('Frame',nil,panel.scroll);panel.content:SetSize(638,498)
    panel.scroll:SetScrollChild(panel.content)
    panel.mobLink=button(panel.content,'',0,-2,638,function(self) UI:CopyMobLink(self.spot) end)
    panel.mobLink:SetHeight(30)
    panel.routeTitle=label(panel.content,'',0,-2,638,18);panel.routeTitle:SetTextColor(unpack(gold))
    panel.detail=label(panel.content,'',0,-42,638,15)
    panel.members=CreateFrame('Frame',nil,panel.content);panel.members:SetWidth(638);panel.members.rows={}
    label(panel.members,'MOBS IN THIS ROUTE',0,-2,638,14):SetTextColor(unpack(gold))

    panel.stats=CreateFrame('Frame',nil,panel.content);panel.stats:SetSize(638,78)
    panel.cards={}
    for i,title in ipairs({'VALUE / KILL','EST. / HOUR','FARM SCORE'}) do
        local card=strip(panel.stats,204,78);place(card,(i-1)*217,0)
        card.title=label(card,title,12,-10,180,12);card.title:SetTextColor(.58,.58,.6)
        card.value=label(card,'',12,-31,180,19);card.value:SetTextColor(.95,.95,.95)
        card.caption=label(card,'',12,-57,180,12)
        -- card.tip(card): the card's own tooltip (custom farms); nil = none.
        card:EnableMouse(true)
        card:SetScript('OnEnter',function(self) if self.tip then self.tip(self) end end)
        card:SetScript('OnLeave',function() GameTooltip:Hide() end)
        panel.cards[i]=card
    end
    panel.availability=label(panel.content,'',0,0,638,13)
    -- Custom farm: the number of points drawn on the map, explained in its tooltip.
    panel.mapPoints=label(panel.content,'',0,0,200,13);panel.mapPoints:SetJustifyH('RIGHT')
    panel.mapPoints:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3]);try(panel.mapPoints,'SetWordWrap',false)
    panel.mapPointsHover=CreateFrame('Frame',nil,panel.content);panel.mapPointsHover:SetSize(200,18)
    panel.mapPointsHover:SetPoint('TOPRIGHT',panel.mapPoints,'TOPRIGHT',2,2);panel.mapPointsHover:EnableMouse(true)
    panel.mapPointsHover:SetScript('OnEnter',function(self) tooltip(self,'Map points',UI.MapPointLines()) end)
    panel.mapPointsHover:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.warnings=label(panel.content,'',0,0,638,14);panel.warnings:SetTextColor(1,.70,.48)
    panel.split=label(panel.content,'',0,0,638,14)
    panel.groups={}
    for _,section in ipairs({'loot','skin'}) do
        local group=CreateFrame('Frame',nil,panel.content);group:SetWidth(638);group.rows={}
        local title=section=='loot' and 'Loot' or 'Skinning'
        group.title=label(group,title,0,-2,300,17);group.title:SetTextColor(unpack(gold))
        group.total=label(group,'',330,-4,308,14);group.total:SetJustifyH('RIGHT')
        local columns=strip(group,638,26);place(columns,0,29);group.columns=columns
        group.sample=label(group,'',0,-25,638,12);group.sample:SetTextColor(THEME.dim[1],THEME.dim[2],THEME.dim[3]);group.sample:Hide()
        local hover=CreateFrame('Frame',nil,group);hover:SetPoint('TOPLEFT',group.sample,'TOPLEFT',-2,1);hover:SetSize(300,16)
        hover:EnableMouse(true);hover:Hide();group.sampleHover=hover
        hover:SetScript('OnEnter',function(self) if self.title then tooltip(self,self.title,self.lines or {}) end end)
        hover:SetScript('OnLeave',function() GameTooltip:Hide() end)
        label(columns,'ITEM',8,-6,196,12)
        group.rateHeader=label(columns,'DROP',212,-6,72,12)
        label(columns,'VENDOR / ITEM',290,-6,104,12):SetJustifyH('RIGHT')
        label(columns,'AH NET / ITEM',400,-6,104,12):SetJustifyH('RIGHT')
        group.valueHeader=label(columns,'VALUE / KILL',510,-6,120,12);group.valueHeader:SetJustifyH('RIGHT')
        group.empty=label(group,'',8,-67,622,13);group.empty:SetTextColor(.58,.58,.6);group.empty:Hide()
        panel.groups[section]=group
    end
    -- Custom farms: items taken off the list, each with Restore.
    panel.removed=CreateFrame('Frame',nil,panel.content);panel.removed:SetWidth(638);panel.removed.rows={}
    panel.removed.title=label(panel.removed,'Removed items',0,-2,638,15);panel.removed.title:SetTextColor(unpack(gold))
    panel.spotNote=label(panel.content,'',0,0,638,14)
    panel.notes=label(panel.content,'',0,0,638,14)
    panel.notesButton=button(panel.content,'Method and sources',0,0,220,function()
        panel.notesExpanded=not panel.notesExpanded
        UI:Refresh()
        panel.scroll:SetVerticalScroll(math.min(panel.scroll:GetVerticalScroll(),math.max(0,panel.content:GetHeight()-panel.scroll:GetHeight())))
    end)
    panel.customDelete=button(panel.content,'Delete this custom farm',0,0,220,function(self)
        if self.farmID and ns.Recorder.Remove(self.farmID) then panel.selected=nil;UI:Refresh() end
    end)
    -- Custom farm name (Custom tab): edit box + Rename, Enter saves too.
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
    panel.customExport:SetScript('OnEnter',function(self) tooltip(self,'Export this farm',{'A text code to paste to a friend or your guild; they add it with Import on the Custom tab.'}) end)
    panel.customExport:SetScript('OnLeave',function() GameTooltip:Hide() end)
    -- Continue recording this farm (a new session added to it on Save changes).
    panel.customContinue=button(panel.content,'Continue recording',0,0,180,function(self)
        local Rec=ns.Recorder
        if not self.farmID or not Rec then return end
        local out=DEFAULT_CHAT_FRAME
        if not Rec.Enabled() then if out then out:AddMessage('|cffd9a06bNgcFarm|r: turn on Options → Your data → Record custom farms first.') end return end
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
        if Rec and not Rec.Enabled() then lines[2]={'Turn on Options → Your data → Record custom farms first.',warn=true}
        elseif Rec and Rec.IsRecording() then lines[2]={'A recording is already running.',warn=true} end
        tooltip(self,'Continue recording',lines)
    end)
    panel.customContinue:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.farmThis=button(panel.content,'Farm this',0,0,118,function(self) if self.row and not self.active then UI:FarmThis(self.row) end end)
    panel.farmThis:SetHeight(24)
    panel.farmThis:SetScript('OnEnter',function(self)
        if self.active then tooltip(self,'Active farm',{'Kills and loot of this farm\'s mobs are added to it. Stop in the session window ends it.'})
        elseif ns.Recorder and ns.Recorder.IsRecording() then tooltip(self,'Farm this',{{'Not while recording.',warn=true}})
        else tooltip(self,'Farm this',{'Start a session for this farm. Kills and loot of its mobs are added to it.'}) end
    end)
    panel.farmThis:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.waypoint=button(panel.content,'TomTom arrow',0,0,118,function(self)
        local ok,msg=ns.MapOverlay:Waypoint(self.row)
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bNgcFarm|r: '..(ok and ('TomTom waypoint set ('..msg..').') or tostring(msg))) end
    end)
    panel.waypoint:SetHeight(24)
    panel.waypoint:SetScript('OnEnter',function(self) tooltip(self,'TomTom waypoint',{'An arrow to the middle of this farm\'s spawns.'}) end)
    panel.waypoint:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel.detailWidgets={panel.farmThis,panel.waypoint,panel.customExport,panel.customContinue,panel.customName,panel.customDelete,panel.mobLink,panel.routeTitle,panel.members,panel.stats,panel.availability,panel.mapPoints,panel.mapPointsHover,panel.warnings,panel.split,
        panel.groups.loot,panel.groups.skin,panel.removed,panel.spotNote,panel.notesButton,panel.notes}
    label(body,'* Incomplete value. Drop rates: Classic baseline; |cff8bd5abgreen "you"|r = your own drops. Hover over an item for details.',24,-706,990,13):SetTextColor(.58,.58,.6)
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
    h.merge:SetScript('OnEnter',function(self) tooltip(self,'Merge sessions',{'Combine the ticked sessions into one record: times, loot value and XP add up; the date is the earliest one.','Use it for one farm split by breaks or relogs.'}) end)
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
    label(h,'Loot value is estimated from AH/vendor prices at the time of the session, not coins received. * some items had no price.',0,-596,996,12):SetTextColor(.58,.58,.6)
    panel.history.summary,panel.history.content,panel.history.scroll,panel.history.empty,panel.history.rows=h.summary,h.content,h.scroll,h.empty,h.rows
    panel.history.selected,panel.history.merge,panel.history.clear=h.selected,h.merge,h.clear
    panel.history.views,panel.history.chart,panel.history.farms,panel.history.columns=h.views,h.chart,h.farms,h.columns
    panel.history.view='list'
    panel.history:Hide()
    self:CreateOptions()
    panel.tab='farming'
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
        if UI.linkPopup then UI.linkPopup:Hide() end
    end)
    panel:Hide()
    UI.panel=panel
end

function UI:Toggle()
    self:CreatePanel()
    if panel:IsShown() then panel:Hide() else panel:Show() end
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
    launcher:SetScript('OnEnter',function(self) tooltip(self,'NgcFarm',{'Click to view farming spots.','Drag to move the icon around the minimap.'}) end)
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
    if panel.level:HasFocus() or panel.skill:HasFocus() or panel.kph:HasFocus() then return end
    sinceRefresh=0
    UI:Refresh(true)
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
