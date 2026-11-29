local _, ns = ...
local M = {npcIDs={}, spots={}, active={}}
ns.MobMarkers = M
for _,spot in ipairs(ns.Spots) do M.npcIDs[spot.id]=true;M.spots[spot.id]=spot end

-- Farm mobs get a small gold X beside their name (nameplate and tooltip).
M.MARK = '|TInterface\\AddOns\\NgcFarm\\Media\\mark.tga:0|t'
local TAG = ' ' .. M.MARK
local overlays = setmetatable({}, {__mode='k'})
local watchedNames = setmetatable({}, {__mode='k'})

local function public(value)
    return not (type(issecretvalue)=='function' and issecretvalue(value))
end

-- Markers exist only while a farming session is running (not during passive tracking).
local function active()
    local S = ns.Session
    if not (S and S.IsRunning and S.IsRunning()) then return false end
    return not (S.IsPassive and S.IsPassive())
end

function M:NPCID(guid)
    if not public(guid) or type(guid)~='string' then return nil end
    local kind, id = guid:match('^(%a+)%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-')
    if kind=='Creature' or kind=='Vehicle' then return tonumber(id) end
end

-- In Ultimate mode the extra NPCs of the selected route are marked too.
function M:SetRouteNPCs(ids)
    if type(NgcFarmDB)~='table' then return end
    local saved={}
    for _,id in ipairs(ids or {}) do if type(id)=='number' then saved[#saved+1]=id end end
    local old=NgcFarmDB.routeNPCs
    local same=type(old)=='table' and #old==#saved
    if same then for i,id in ipairs(saved) do if old[i]~=id then same=false break end end end
    if same then return end
    NgcFarmDB.routeNPCs=saved
    self:RefreshPlates()
end

-- Extended Farm: the farm you are standing in, worked out from your position
-- (nearest route centre on this continent) with your saved settings. This marks
-- its extra NPCs even when the main window shows another spot or was not opened.
local nearby={ids={},at=-math.huge}
function M:NearbyRoute(force)
    local now=type(GetTime)=='function' and GetTime() or 0
    if not force and now>=nearby.at and now-nearby.at<10 then return nearby.ids,nearby.spot end
    nearby.at,nearby.ids,nearby.spot=now,{},nil
    local data=ns.RouteData and ns.RouteData.routes
    if not (data and ns.Routes and ns.MapOverlay and ns.Recommendations) then return nearby.ids end
    local x,y,instance=ns.MapOverlay.PlayerWorld()
    local best,bestDistance
    if x then
        local limit=(ns.RouteData.candidateRadius or 800)+200
        local farmType=ns.Recommendations.FarmType()
        for _,spot in ipairs(ns.Spots or {}) do
            local r=ns.Recommendations.Matches(spot,farmType) and data[spot.id]
            if r and r.map==instance then
                local d=math.sqrt((r.x-x)^2+(r.y-y)^2)
                if d<=limit and (not bestDistance or d<bestDistance) then best,bestDistance=spot,d end
            end
        end
    else
        -- Position hidden by the client: fall back to the farm in the current zone.
        local fn=GetRealZoneText or GetZoneText
        local ok,zone=pcall(fn or function() end)
        if ok and public(zone) and type(zone)=='string' then
            for _,spot in ipairs(ns.Spots or {}) do if spot.zone==zone then best=spot;break end end
        end
    end
    if best then
        local db=type(NgcFarmDB)=='table' and NgcFarmDB or {}
        local profile=ns.Recommendations.Profile()
        local options={fee=db.fee,killsPerHour=ns.Tracker and ns.Tracker.KillsPerHour('ultimate') or db.killsPerHour or 60,
            mode='ultimate',vendorOnly=db.vendorOnly==true,noSkinning=ns.Recommendations.NoSkinning(),observed=db.useObserved==true,farmType=ns.Recommendations.FarmType()}
        -- The same farm with the same settings: reuse the members (a farm costs milliseconds to build).
        local key=table.concat({best.id,tostring(profile.level),tostring(profile.skill),tostring(options.fee),tostring(options.killsPerHour),
            tostring(options.vendorOnly),tostring(options.noSkinning),tostring(options.observed),tostring(db.priceSource),tostring(options.farmType)},':')
        if key==nearby.key and nearby.cached and now-nearby.built<600 then
            nearby.ids,nearby.spot=nearby.cached,best
            return nearby.ids,nearby.spot
        end
        local ok,row=pcall(ns.Routes.Evaluate,best,profile,options)
        if ok and type(row)=='table' then
            for _,m in ipairs(row.members or {}) do nearby.ids[m.id]=true end
            nearby.spot=best
            nearby.key,nearby.cached,nearby.built=key,nearby.ids,now
        end
    end
    return nearby.ids,nearby.spot
end

-- Extended Farm list: every NPC of every route the main window lists for your
-- character and settings (the same Routes.Rank call). Recomputed when the
-- inputs change (checked at most every 5 s) and every 10 minutes, in the background.
local listed={ids={},key=nil,checked=-math.huge,built=-math.huge}
function M:InvalidateList() listed.checked=-math.huge end -- re-check inputs now; rebuilds only if they changed

function M:ListedRouteNPCs()
    local now=type(GetTime)=='function' and GetTime() or 0
    if now>=listed.checked and now-listed.checked<5 then return listed.ids end
    listed.checked=now
    if not (ns.Routes and ns.Recommendations) then return listed.ids end
    local db=type(NgcFarmDB)=='table' and NgcFarmDB or {}
    local okProfile,profile=pcall(ns.Recommendations.Profile)
    if not okProfile or type(profile)~='table' then return listed.ids end
    local options={fee=db.fee,killsPerHour=ns.Tracker and ns.Tracker.KillsPerHour('ultimate') or db.killsPerHour or 60,mode='ultimate',vendorOnly=db.vendorOnly==true,
        noSkinning=ns.Recommendations.NoSkinning(),showLocked=db.showLocked==true,observed=db.useObserved==true,farmType=ns.Recommendations.FarmType()}
    local key=table.concat({tostring(profile.level),tostring(profile.skill),tostring(profile.faction),tostring(options.fee),
        tostring(options.killsPerHour),tostring(options.vendorOnly),tostring(options.noSkinning),tostring(options.showLocked),
        tostring(db.priceSource),tostring(options.observed),tostring(options.farmType)},':')
    if key==listed.key and now>=listed.built and now-listed.built<600 then return listed.ids end
    if listed.pending==key then return listed.ids end
    -- Built in the background (spread over frames); the old list stays until then.
    listed.pending=key
    local waiting=false
    local ok=pcall(ns.Routes.RankAsync,profile,options,function(rows)
        local ids={}
        for _,row in ipairs(rows) do for _,m in ipairs(row.members or {}) do ids[m.id]=true end end
        local changed=listed.key~=key
        listed.ids,listed.key,listed.built,listed.pending=ids,key,type(GetTime)=='function' and GetTime() or 0,nil
        if changed and waiting then M:RefreshPlates() end    -- finished later, in the background
    end)
    waiting=true
    if not ok then listed.pending=nil end
    return listed.ids
end

function M:IsMarked(id)
    if not id then return false end
    -- While recording a custom farm no chosen farm applies: nothing is marked.
    if ns.Recorder and ns.Recorder.IsRecording() then return false end
    -- A chosen custom farm marks only its own recorded mobs (no database or nearby farms).
    local db0=NgcFarmDB
    if type(db0)=='table' and type(db0.mapSpot)=='string' and db0.mapSpot:match('^c%d+$') then
        for _,routeID in ipairs(type(db0.routeNPCs)=='table' and db0.routeNPCs or {}) do if routeID==id then return true end end
        return false
    end
    -- Farm mobs of the chosen farm type (Skinning / Cloth / both).
    local spot=self.spots[id]
    if spot and (not ns.Recommendations or ns.Recommendations.Matches(spot)) then return true end
    local db=NgcFarmDB
    if type(db)~='table' or db.mode~='ultimate' then return false end
    if type(db.routeNPCs)=='table' then
        for _,routeID in ipairs(db.routeNPCs) do if routeID==id then return true end end
    end
    return self:ListedRouteNPCs()[id]==true or self:NearbyRoute()[id]==true
end

-- For /ngc map: which extra NPCs get the farm marker and why.
function M:Describe()
    local db=type(NgcFarmDB)=='table' and NgcFarmDB or {}
    if db.mode~='ultimate' then
        local target=''
        if type(UnitExists)=='function' and UnitExists('target') then
            local id,how=self:UnitNPCID('target')
            target=' | target recognised: '..(id and (tostring(id)..' by '..how) or 'no')..', marker '..(self:IsMarked(id) and 'yes' or 'no')
        end
        return 'Farm markers: Single Mob mode (only the database NPCs, only while the farm runs).'..target
    end
    local names={}
    local function name(id)
        for _,spot in ipairs(ns.Spots or {}) do if spot.id==id then return spot.name end end
        local npc=ns.RouteData and ns.RouteData.npcs and ns.RouteData.npcs[id]
        return npc and npc.name or tostring(id)
    end
    for _,id in ipairs(type(db.routeNPCs)=='table' and db.routeNPCs or {}) do names[#names+1]=name(id) end
    local ids,spot=self:NearbyRoute(true)
    local here={}
    for id in pairs(ids) do here[#here+1]=name(id) end
    table.sort(here)
    local target=''
    if type(UnitExists)=='function' and UnitExists('target') then
        local id,how=self:UnitNPCID('target')
        local ok,guid=pcall(UnitGUID or function() end,'target')
        target=string.format(' | target: GUID %s, recognised %s, marker %s',ok and public(guid) and guid and 'readable' or 'HIDDEN',
            id and (name(id)..' by '..how) or 'no',self:IsMarked(id) and 'yes' or 'no')
    end
    local listedNames={}
    for lid in pairs(self:ListedRouteNPCs()) do listedNames[#listedNames+1]=name(lid) end
    table.sort(listedNames)
    return 'Farm markers (Extended Farm, only while the farm runs): all listed routes: '..(#listedNames>0 and table.concat(listedNames,', ') or 'none')
        ..' | selected route: '..(#names>0 and table.concat(names,', ') or 'none')
        ..' | farm here: '..(spot and (spot.name..' -> '..table.concat(here,', ')) or 'none (no route within reach or position hidden)')..target
end

-- Known NPC names (database spots and route NPCs). The client can hide unit
-- GUIDs as secret values (typically in combat); names stay readable, so they
-- are the fallback for recognising a mob.
local byName
local function nameIndex()
    if byName then return byName end
    byName={}
    for _,spot in ipairs(ns.Spots or {}) do byName[spot.name]=spot.id end
    for id,npc in pairs(ns.RouteData and ns.RouteData.npcs or {}) do
        if type(npc)=='table' and type(npc.name)=='string' and not byName[npc.name] then byName[npc.name]=id end
    end
    return byName
end

function M:IDByName(name)
    if type(name)~='string' or not public(name) then return nil end
    return nameIndex()[name]
end

-- NPC id of a unit: from its GUID, or from its name when the GUID is hidden.
function M:UnitNPCID(unit)
    if type(UnitGUID)=='function' then
        local ok,guid=pcall(UnitGUID,unit)
        -- A readable GUID is authoritative (players, pets, other creatures stay unmarked).
        if ok and type(guid)=='string' and public(guid) then
            local id=self:NPCID(guid)
            return id,id and 'guid' or nil
        end
    end
    if type(UnitIsPlayer)=='function' then
        local ok,isPlayer=pcall(UnitIsPlayer,unit)
        if ok and public(isPlayer) and isPlayer then return nil end
    end
    if type(UnitName)=='function' then
        local ok,name=pcall(UnitName,unit)
        local id=ok and self:IDByName(name)
        if id then return id,'name' end
    end
end

function M:MatchesUnit(unit)
    return self:IsMarked((self:UnitNPCID(unit)))
end

function M:UpdateTooltip(tooltip,data)
    if tooltip~=GameTooltip then return end
    local guid=data and data.guid
    if not guid and type(tooltip.GetUnit)=='function' then
        local _,unit=tooltip:GetUnit()
        if unit and type(UnitGUID)=='function' then
            local ok,value=pcall(UnitGUID,unit)
            if ok then guid=value end
        end
    end
    local title=GameTooltipTextLeft1
    if not title then return end
    local text=title:GetText()
    if not public(text) or type(text)~='string' then return end
    -- Remove only our exact suffix; never rebuild the rest of the tooltip.
    local clean=text
    if clean:sub(-#TAG)==TAG then clean=clean:sub(1,-#TAG-1) end
    local id=self:NPCID(guid)
    if not id and type(tooltip.GetUnit)=='function' then
        local _,unit=tooltip:GetUnit()
        if public(unit) and unit then id=self:UnitNPCID(unit) end
    end
    if not id then id=self:IDByName(clean) end
    local updated=clean..(active() and self:IsMarked(id) and TAG or '')
    if updated~=text then title:SetText(updated) end
end

local function nameAnchor(base,unit)
    -- Ellesmere replaces and hides Blizzard's UnitFrame. Its visible name
    -- lives on a separate pooled plate; do not change either name string.
    local eui=_G.EllesmereNameplates_NS
    local custom=eui and eui.plates and eui.plates[unit]
    if custom and custom.unit==unit and custom.name then return custom.name end
    local frame=base.UnitFrame
    return frame and frame.name
end

local function watchName(name,unit,base)
    local record=watchedNames[name]
    if not record then
        record={};watchedNames[name]=record
        if type(hooksecurefunc)=='function' then
            local function changed()
                local current=record.unit
                if M.active[current]==record.base and nameAnchor(record.base,current)==name then
                    M:UpdatePlate(current,true)
                end
            end
            -- Pooled nameplates can change text and hide just the name, leaving
            -- its parent visible. Follow those changes without a polling loop.
            for _,method in ipairs({'Show','Hide','SetShown','SetText','SetFormattedText',
                'SetParent','SetPoint','SetWidth','SetFont','SetFontObject'}) do
                if type(name[method])=='function' then hooksecurefunc(name,method,changed) end
            end
        end
    end
    record.unit=unit;record.base=base
end

-- light: called from the name hooks (nameplate addons move/re-text names
-- often); reuses the marker decision from the last second instead of redoing it.
local memo=setmetatable({},{__mode='k'})
function M:UpdatePlate(unit,light)
    local base=self.active[unit]
    if not base then return end
    local overlay=overlays[base]
    if overlay then overlay:Hide() end
    if not active() then return end
    local now=type(GetTime)=='function' and GetTime() or 0
    local m=memo[base]
    local tagged
    if light and m and m.unit==unit and now>=m.at and now-m.at<1 then
        tagged=m.tagged
    else
        local ok,id=pcall(self.UnitNPCID,self,unit)
        if not ok then id=nil end
        tagged=self:IsMarked(id)
        memo[base]={unit=unit,at=now,tagged=tagged}
    end
    if not tagged then return end
    if base.IsForbidden and base:IsForbidden() then return end
    local name=nameAnchor(base,unit)
    if not name then return end
    watchName(name,unit,base)
    if not name:IsShown() then return end
    local host=name:GetParent()
    if not host or (host.IsForbidden and host:IsForbidden()) then return end
    if not overlay then
        overlay=CreateFrame('Frame',nil,host)
        overlay:SetSize(1,1)
        overlay.text=overlay:CreateFontString(nil,'OVERLAY','GameFontNormalSmall')
        overlay.text:SetPoint('LEFT',overlay,'LEFT')
        overlay.text:SetText(M.MARK)
        overlays[base]=overlay
    elseif overlay:GetParent()~=host then
        overlay:SetParent(host)
    end
    if overlay.shownText~=M.MARK then overlay.text:SetText(M.MARK);overlay.shownText=M.MARK end
    overlay:SetFrameLevel(host:GetFrameLevel()+1)
    local font,size,flags=name:GetFont()
    if font and (overlay.font~=font or overlay.size~=size or overlay.flags~=flags) then
        overlay.text:SetFont(font,size or 12,flags or '');overlay.font,overlay.size,overlay.flags=font,size,flags
    end
    -- A name FontString can be wider than its text. Anchor beside the actual
    -- text according to its alignment, including Ellesmere's fixed-width slots.
    local width=name:GetStringWidth()
    local available=name:GetWidth()
    if available>0 then width=math.min(width,available) end
    local align=name:GetJustifyH()
    local anchor,offset='RIGHT',3
    if align=='LEFT' then anchor,offset='LEFT',width+3
    elseif align=='CENTER' then anchor,offset='CENTER',width/2+3 end
    overlay:ClearAllPoints();overlay:SetPoint('LEFT',name,anchor,offset,0)
    overlay:Show()
end

function M:AddUnit(unit)
    local api=C_NamePlate
    if not api or type(api.GetNamePlateForUnit)~='function' then return end
    local base=api.GetNamePlateForUnit(unit)
    if not base then return end
    self.active[unit]=base
    self:UpdatePlate(unit)
    -- Let other nameplate addons finish acquiring their pooled frames first.
    if C_Timer and type(C_Timer.After)=='function' then
        C_Timer.After(0,function()
            if self.active[unit]==base then self:UpdatePlate(unit) end
        end)
    end
end

function M:RemoveUnit(unit)
    local base=self.active[unit]
    if base and overlays[base] then overlays[base]:Hide() end
    self.active[unit]=nil
end

function M:RefreshPlates()
    for unit in pairs(self.active) do self:UpdatePlate(unit) end
end

function M:InstallTooltip()
    if self.tooltipInstalled or not GameTooltip then return end
    local processor=TooltipDataProcessor
    local unitType=Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit
    if processor and type(processor.AddTooltipPostCall)=='function' and unitType then
        processor.AddTooltipPostCall(unitType,function(tooltip,data) M:UpdateTooltip(tooltip,data) end)
        self.tooltipInstalled=true
    elseif type(GameTooltip.HookScript)=='function' then
        self.tooltipInstalled=pcall(GameTooltip.HookScript,GameTooltip,'OnTooltipSetUnit',function(tooltip) M:UpdateTooltip(tooltip) end)
    end
end

local ticker=CreateFrame('Frame')
local tick=0
ticker:SetScript('OnUpdate',function(_,dt)
    tick=tick+dt
    if tick<10 then return end
    tick=0
    if active() and type(NgcFarmDB)=='table' and NgcFarmDB.mode=='ultimate' then M:RefreshPlates() end
end)

local events=CreateFrame('Frame')
for _,event in ipairs({'PLAYER_LOGIN','PLAYER_ENTERING_WORLD','NAME_PLATE_UNIT_ADDED',
    'NAME_PLATE_UNIT_REMOVED','UNIT_NAME_UPDATE','PLAYER_TARGET_CHANGED'}) do
    events:RegisterEvent(event)
end
events:SetScript('OnEvent',function(_,event,unit)
    if event=='PLAYER_LOGIN' or event=='PLAYER_ENTERING_WORLD' then
        M:InstallTooltip()
        if C_NamePlate and type(C_NamePlate.GetNamePlates)=='function' then
            for _,base in ipairs(C_NamePlate.GetNamePlates()) do
                if base.namePlateUnitToken then M:AddUnit(base.namePlateUnitToken) end
            end
        end
        M:RefreshPlates()
    elseif event=='NAME_PLATE_UNIT_ADDED' then M:AddUnit(unit)
    elseif event=='NAME_PLATE_UNIT_REMOVED' then M:RemoveUnit(unit)
    elseif event=='UNIT_NAME_UPDATE' then M:UpdatePlate(unit)
    elseif event=='PLAYER_TARGET_CHANGED' then M:RefreshPlates() end
end)
