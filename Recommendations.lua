local _, ns = ...
local R = {}
ns.Recommendations = R

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok,a,b,c,d,e,f,g = pcall(fn,...)
    if ok then return a,b,c,d,e,f,g end
end
local function valid(n) return type(n)=='number' and n==n and n>=0 and n<10000 end

function R.Profile()
    local level = call(UnitLevel,'player')
    local rank, detected = 0, false
    -- Forever has a parent skill line and an expansion line. Only learned
    -- records count; take the populated rank, never assume missing API = 300.
    local trade = C_TradeSkillUI
    if trade and type(trade.GetProfessionInfoBySkillLineID)=='function' then
        for _,id in ipairs({393,2947}) do
            local info = call(trade.GetProfessionInfoBySkillLineID,id)
            if type(info)=='table' and valid(info.skillLevel) and valid(info.maxSkillLevel) then
                detected=true
                if info.maxSkillLevel>0 then rank=math.max(rank,info.skillLevel + (tonumber(info.skillModifier) or 0)) end
            end
        end
    end
    if type(GetProfessions)=='function' and type(GetProfessionInfo)=='function' then
        local a,b,c,d,e,f = call(GetProfessions)
        for _,index in pairs({a,b,c,d,e,f}) do
            local _,_,skill,_,_,_,id = call(GetProfessionInfo,index)
            if (id==393 or id==2947) and valid(skill) then rank=math.max(rank,skill);detected=true end
        end
    end
    -- Older clients expose only the skill list, localized by the spell name.
    local spellName = C_Spell and call(C_Spell.GetSpellName,8613) or call(GetSpellInfo,8613)
    local count = call(GetNumSkillLines)
    if valid(count) and type(GetSkillLineInfo)=='function' then
        for i=1,count do
            local name,header,_,skill,_,bonus = call(GetSkillLineInfo,i)
            if not header and (name==spellName or name=='Skinning') and valid(skill) then
                rank=math.max(rank,skill+(tonumber(bonus) or 0));detected=true
            end
        end
    end
    return {level=valid(level) and level>0 and level or nil,skill=detected and rank or nil,
        faction=call(UnitFactionGroup,'player')}
end

-- Tailoring rank of the character (nil: not learned or not detectable).
local function tailoringRank()
    local rank, detected = 0, false
    local trade = C_TradeSkillUI
    if trade and type(trade.GetProfessionInfoBySkillLineID)=='function' then
        local info = call(trade.GetProfessionInfoBySkillLineID,197)
        if type(info)=='table' and valid(info.skillLevel) and valid(info.maxSkillLevel) and info.maxSkillLevel>0 then
            rank=math.max(rank,info.skillLevel);detected=true
        end
    end
    if type(GetProfessions)=='function' and type(GetProfessionInfo)=='function' then
        local a,b,c,d,e,f = call(GetProfessions)
        for _,index in pairs({a,b,c,d,e,f}) do
            local _,_,skill,_,_,_,id = call(GetProfessionInfo,index)
            if id==197 and valid(skill) then rank=math.max(rank,skill);detected=true end
        end
    end
    local spellName = C_Spell and call(C_Spell.GetSpellName,3908) or call(GetSpellInfo,3908)
    local count = call(GetNumSkillLines)
    if valid(count) and type(GetSkillLineInfo)=='function' then
        for i=1,count do
            local name,header,_,skill = call(GetSkillLineInfo,i)
            if not header and (name==spellName or name=='Tailoring') and valid(skill) then rank=math.max(rank,skill);detected=true end
        end
    end
    return detected and rank>0 and rank or nil
end

-- Professions of the character (cached 10 s). skinning: rank, 0 = known not learned,
-- nil = not detectable; tailoring: rank or nil.
local professions, professionsAt = nil, -math.huge
function R.Professions()
    local now = call(GetTime) or 0
    if professions and now>=professionsAt and now-professionsAt<10 then return professions end
    local skill = R.Profile().skill
    professions = {skinning=skill, tailoring=tailoringRank()}
    professionsAt = now
    return professions
end
function R.ResetProfessions() professions = nil end

-- Which materials count, from the Skinning / Tailoring switches above the farm list.
-- nil (default) = detected from the character: Skinning on when learned (or when the
-- client does not tell), Tailoring (cloth farms) on when learned.
function R.Wants()
    local db = type(NgcFarmDB)=='table' and NgcFarmDB or {}
    local skin, cloth = db.useSkinning, db.useCloth
    if skin==nil or cloth==nil then
        local p = R.Professions()
        if skin==nil then skin = p.skinning==nil or p.skinning>0 end
        if cloth==nil then cloth = p.tailoring~=nil end
    end
    return skin and true or false, cloth and true or false
end

-- Farm type: 'skin' Skinning farms, 'cloth' cloth farms, 'both' either. With both
-- switches off every farm is listed, valued as corpse loot only.
R.FARM_TYPES = {'skin', 'cloth', 'both'}
R.FARM_TYPE_NAMES = {skin = 'Skinning', cloth = 'Cloth', both = 'Cloth + Skinning'}
function R.FarmType(options)
    local t = options and options.farmType
    if R.FARM_TYPE_NAMES[t] then return t end
    local skin, cloth = R.Wants()
    return skin and cloth and 'both' or skin and 'skin' or cloth and 'cloth' or 'both'
end
function R.NoSkinning() local skin = R.Wants(); return not skin end
function R.FarmLabel()
    local skin, cloth = R.Wants()
    return skin and cloth and 'Skinning + Cloth' or skin and 'Skinning' or cloth and 'Cloth' or 'All farms, loot only'
end
function R.Skinnable(spot) return type(spot.skin) == 'table' and #spot.skin > 0 end
function R.Matches(spot, farmType)
    farmType = farmType or R.FarmType()
    local skin, cloth = R.Skinnable(spot), spot.cloth == true
    if farmType == 'cloth' then return cloth end
    if farmType == 'both' then return skin or cloth or R.NoSkinning() end
    return skin
end
-- Skinning materials count unless switched off, cloth-only farming, or not skinnable.
function R.CountsSkinning(spot, options)
    options = options or {}
    local noSkin = options.noSkinning
    if noSkin == nil then noSkin = R.NoSkinning() end
    return noSkin ~= true and R.FarmType(options) ~= 'cloth' and (spot == nil or R.Skinnable(spot))
end

function R.RequiredSkill(level)
    if level<=10 then return 1 end
    if level<=20 then return (level-10)*10 end
    return level*5
end

-- Diminishing returns: 5 points -> .25, 15 -> .50, 45 -> .75.
-- A ranking heuristic only. Never change actual item values or measured gold/h.
function R.SpawnWeight(count)
    if type(count)~='number' or count~=count or count<0 or count==math.huge or count~=math.floor(count) then
        return .5, false -- explicit neutral assumption when evidence is missing
    end
    return count/(count+15), true
end

-- Spawns of the mob in its farm zone (Questie database, the same source for
-- every farm: hand-picked and generated).
function R.SpawnAvailability(spot)
    local count=spot.spawnCount
    local weight,known=R.SpawnWeight(count)
    return known and count or nil,weight,known
end

function R.Evaluate(spot, profile, options)
    options=options or {}
    -- noSkinning: loot only, no Skinning materials and no Skinning requirement.
    local noSkin=not R.CountsSkinning(spot,options)
    local need=R.RequiredSkill(spot.max)
    local reason
    if not profile.level then reason='Character level unavailable'
    elseif spot.max>profile.level+2 then reason='More than 2 levels above you'
    elseif not noSkin and profile.skill==nil then reason='Skinning skill unavailable'
    elseif not noSkin and profile.skill<need then reason='Requires Skinning '..need
    elseif spot.side and profile.faction and spot.side~=profile.faction then reason='Zone recommended for the other faction' end
    local row={spot=spot,required=need,noSkinning=noSkin,eligible=not reason,reason=reason,loot=0,skin=0,
        total=0,vendor=0,auction=0,missing=0,stale=0,details={}}
    local fee=options.fee or .05
    for _,section in ipairs(noSkin and {'loot'} or {'loot','skin'}) do
        local list=spot[section]
        if options.observed and ns.Tracker then list=ns.Tracker.Blend(spot.id,list,section) end
        for _,item in ipairs(list) do
            local q=ns.Prices.Quote(item.id,1,item.quality,fee)
            local price=q and q.total
            if options.vendorOnly then price=q and q.vendorUnit end
            local route=options.vendorOnly and 'vendor' or q and q.route
            local amount=item.chance*item.quantity
            local value=price and price*amount or nil
            local stale=q and route=='auction' and type(q.marketMeta)=='table' and q.marketMeta.stale
            if value then
                row[section]=row[section]+value
                row[route]=row[route]+value
            else row.missing=row.missing+1 end
            if stale then row.stale=row.stale+1 end
            row.details[#row.details+1]={item=item,npc=spot.id,section=section,price=price,expected=value,
                route=route,quote=q,stale=stale}
        end
    end
    row.total=row.loot+row.skin
    row.perHour=row.total*(options.killsPerHour or 60)
    row.spawnCount,row.spawnWeight,row.spawnKnown=R.SpawnAvailability(spot)
    row.score=row.total*row.spawnWeight
    return row
end

-- "Show unavailable" lists farms you can reach soon (up to 10 levels / 75 Skinning
-- points ahead), mixed into the ranking by value so they are actually visible.
R.REACH_LEVELS,R.REACH_SKILL=10,75
function R.InReach(row,profile)
    if row.eligible then return true end
    local level=profile.level or 0
    if row.spot.max>level+2+R.REACH_LEVELS then return false end
    if not row.noSkinning and (profile.skill or 0)+R.REACH_SKILL<row.required then return false end
    return true
end

function R.Rank(profile,options)
    local rows={}
    local farmType=R.FarmType(options)
    for _,spot in ipairs(ns.Spots) do
        if R.Matches(spot,farmType) then
            local row=R.Evaluate(spot,profile,options)
            if row.eligible or (options and options.showLocked and R.InReach(row,profile)) then rows[#rows+1]=row end
        end
    end
    local mixed=options and options.showLocked
    table.sort(rows,function(a,b)
        if not mixed and a.eligible~=b.eligible then return a.eligible end
        if a.score~=b.score then return a.score>b.score end
        if a.total~=b.total then return a.total>b.total end
        return a.spot.id<b.spot.id
    end)
    return rows
end
