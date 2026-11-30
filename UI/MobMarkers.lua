local _, ns = ...
-- Farm mobs get a small gold X beside their name (nameplate and tooltip) while a farming session
-- runs (3.0): the active farm's own mobs, otherwise the mobs of the farm chosen on the Farms page
-- (NgcFarmDB.routeNPCs, set when its details are shown). Nothing while recording (no chosen farm
-- then) or during passive tracking. Mobs are matched by NPC id, never by name alone - names are
-- only the fallback when the client hides a GUID (secret values).
local M = {active={}, MAX_LEARNED=600}
ns.MobMarkers = M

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

-- The mobs of the farm shown on the Farms page (its NPC ids, sorted).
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

-- Names seen this login (readable GUID and name at the same time): NPC id <-> name, bounded.
local learnedName, learnedID, learnedCount = {}, {}, 0
function M:Learn(id, name)
    if type(id)~='number' or type(name)~='string' or name=='' or not public(name) then return end
    if learnedName[id]==name then return end
    if learnedCount>=M.MAX_LEARNED then learnedName, learnedID, learnedCount = {}, {}, 0 end
    if not learnedName[id] then learnedCount=learnedCount+1 end
    learnedName[id]=name
    learnedID[name]=learnedID[name] or id
end
function M:LearnedName(id) return learnedName[id] end

-- The farm mobs that get the marker now: {[npcID] = true}, and the active farm's name. The set is
-- rebuilt only when its source list changes (the active farm's NPC list or a new routeNPCs table).
local marked={ids={}}
function M:MarkedIDs()
    local S=ns.Session
    local farm=S and S.ActiveFarm and S.ActiveFarm()
    local db=type(NgcFarmDB)=='table' and NgcFarmDB or {}
    local src
    if farm then src=farm.npcs
    elseif type(db.mapSpot)=='string' and db.mapSpot:match('^c%d+$') and type(db.routeNPCs)=='table' then src=db.routeNPCs end
    local n=type(src)=='table' and #src or 0
    if marked.src~=src or marked.n~=n then
        local out={}
        for _,id in ipairs(type(src)=='table' and src or {}) do out[id]=true end
        marked={src=src,n=n,ids=out}
    end
    return marked.ids,farm and farm.name or nil
end

function M:IsMarked(id)
    if not id then return false end
    -- While recording no chosen farm applies: nothing is marked.
    if ns.Recorder and ns.Recorder.IsRecording() then return false end
    return self:MarkedIDs()[id]==true
end

-- For /ngc map: which mobs get the farm marker and why.
function M:Describe()
    local ids,farmName=self:MarkedIDs()
    local names={}
    for id in pairs(ids) do names[#names+1]=(ns.Recorder and ns.Recorder.NPCName and ns.Recorder.NPCName(id)) or tostring(id) end
    table.sort(names)
    local target=''
    if type(UnitExists)=='function' and UnitExists('target') then
        local id,how=self:UnitNPCID('target')
        local ok,guid=pcall(UnitGUID or function() end,'target')
        target=string.format(' | target: GUID %s, recognised %s, marker %s',ok and public(guid) and guid and 'readable' or 'HIDDEN',
            id and (tostring(id)..' by '..how) or 'no',self:IsMarked(id) and 'yes' or 'no')
    end
    return 'Farm markers (only while a farm session runs): '..(farmName and ('active farm '..farmName) or 'chosen farm')..': '
        ..(#names>0 and table.concat(names,', ') or 'none')..target
end

-- NPC id by name, for a mob whose GUID the client hides: a name seen this login, then your farms'
-- mobs, then the kept NPC names (Data/NpcNames.lua). nil when the name is unknown.
local byName,byNameCount
local function nameIndex()
    local names=ns.NpcNames
    local n=0
    if type(names)=='table' then for _ in pairs(names) do n=n+1 end end
    if byName and byNameCount==n then return byName end
    byName,byNameCount={},n
    for id,name in pairs(type(names)=='table' and names or {}) do if type(name)=='string' and not byName[name] then byName[name]=id end end
    return byName
end

function M:IDByName(name)
    if type(name)~='string' or not public(name) then return nil end
    if learnedID[name] then return learnedID[name] end
    for _,f in ipairs(type(NgcFarmDB)=='table' and type(NgcFarmDB.customFarms)=='table' and NgcFarmDB.customFarms or {}) do
        for _,n in ipairs(type(f)=='table' and type(f.npcs)=='table' and f.npcs or {}) do
            if n.name==name and type(n.id)=='number' and n.id>0 then return n.id end
        end
    end
    return nameIndex()[name]
end

-- NPC id of a unit: from its GUID, or from its name when the GUID is hidden.
function M:UnitNPCID(unit)
    if type(UnitGUID)=='function' then
        local ok,guid=pcall(UnitGUID,unit)
        -- A readable GUID is authoritative (players, pets, other creatures stay unmarked).
        if ok and type(guid)=='string' and public(guid) then
            local id=self:NPCID(guid)
            if id and type(UnitName)=='function' then
                local okName,name=pcall(UnitName,unit)
                if okName then self:Learn(id,name) end
            end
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
