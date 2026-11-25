import sys
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent / '.deps'))
from lupa.lua51 import LuaRuntime
from import_prices import parse_saved, extract

ROOT = Path(__file__).resolve().parents[1]


def source(name):
    """An addon Lua file by name, from Core/, Data/ or UI/."""
    path = next((ROOT / d / name for d in ('Core', 'Data', 'UI') if (ROOT / d / name).exists()), ROOT / name)
    return path.read_text(encoding='utf-8')


class PricesTest(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute('''
            ns = {}; clock = 1000; messages = {}; SlashCmdList = {}
            function time() return 1795284500 end
            function GetTime() return clock end
            function GetRealmName() return 'CAMWOW EU5 Realm 6 PvP' end
            function UnitFactionGroup() return 'Horde' end
            function GetItemInfo(id) return 'Item', nil, id == 7072 and 0 or 1, nil, nil, nil, nil, nil, nil, nil, 50 end
            function CreateFrame() return {RegisterEvent=function() end, SetScript=function(self, _, fn) self.event=fn; frame=self end} end
            DEFAULT_CHAT_FRAME = {AddMessage=function(_, m) messages[#messages+1]=m end}
            LOOT_ITEM_SELF = 'You receive loot: %s.'
            LOOT_ITEM_SELF_MULTIPLE = 'You receive loot: %sx%d.'
        ''')
        for name in ('ImportedPrices.lua', 'Prices.lua', 'SpotsExtra.lua', 'Recommendations.lua', 'Core.lua'):
            self.lua.execute("assert(loadstring(...))('NgcFarm', ns)", source(name))
        self.lua.execute("frame.event(frame, 'ADDON_LOADED', 'NgcFarm')")

    def test_real_import(self):
        self.lua.execute('''
            local price, meta = ns.Prices.Market(2318)
            assert(price == 102 and meta.field == 'market' and not meta.stale)
            assert(ns.Prices.Market(8170) == 1976)
            assert(ns.Prices.Vendor(7072) == 150)
            assert(ns.Prices.Quote(7072, 3, 0).total == 450)
            assert(ns.Prices.Quote(8170, 10, 1).auctionNet == 18772)
        ''')

    def test_live_newer_and_no_mutation(self):
        self.lua.execute('''
            BlackthornesTSDB = {prices={['CAMWOW EU5 Realm 6 PvP-Horde']={[2318]={market=200,seen=1795284600}}},vendorPaid={[7072]={pay=160,at=2000000000}}}
            assert(ns.Prices.Market(2318) == 200)
            assert(ns.Prices.Vendor(7072) == 160)
            BlackthornesTSDB.prices['CAMWOW EU5 Realm 6 PvP-Horde'][2318].seen = 1
            assert(ns.Prices.Market(2318) == 102)
            assert(BlackthornesTSDB.prices['CAMWOW EU5 Realm 6 PvP-Horde'][2318].market == 200)
        ''')

    def test_no_wrong_realm_or_missing_zero(self):
        self.lua.execute('''
            function UnitFactionGroup() return 'Alliance' end
            assert(ns.Prices.Market(2318) == nil)
            function GetRealmName() return '' end
            assert(ns.Prices.Market(2318) == nil)
            GetItemInfo = nil
            local q = ns.Prices.Quote(999999, 1, 0)
            assert(q.total == nil and q.vendorTotal == nil)
            local b = ns.Prices.Basket({[999999]=5}, 10)
            assert(b.unknown == 5 and b.total == 0)
        ''')

    def test_zero_vendor_and_invalid_inputs(self):
        self.lua.execute('''
            BlackthornesTSDB={vendorPaid={[7072]={pay=0,at=2000000000}}}
            assert(ns.Prices.Vendor(7072) == 0)
            assert(ns.Prices.Quote(7072, 3, 0).total == 0)
            assert(ns.Prices.ItemID('item:2318:0:0') == 2318)
            assert(ns.Prices.ItemID(-1) == nil)
            assert(ns.Prices.Quote(2318, -2) == nil)
            assert(ns.Prices.Quote(2318, 2, 1, 1.5) == nil)
            assert(ns.Prices.Basket({}, 0) == nil)
        ''')

    def test_session_loot_and_hourly_rate(self):
        self.lua.execute('''
            SlashCmdList.NGCFARM('start')
            frame.event(frame,'CHAT_MSG_LOOT','Other receives loot: |Hitem:8170:0|h[Rugged Leather]|h.')
            frame.event(frame,'CHAT_MSG_LOOT','You receive loot: |Hitem:8170:0|h[Rugged Leather]|hx10.')
            clock=1600
            SlashCmdList.NGCFARM('stop')
            local all=table.concat(messages,'\\n')
            assert(all:find('1|TInterface\\\\MoneyFrame\\\\UI-GoldIcon:0:0:2:0|t 87|TInterface\\\\MoneyFrame\\\\UI-SilverIcon:0:0:2:0|t 72|TInterface\\\\MoneyFrame\\\\UI-CopperIcon:0:0:2:0|t',1,true))
            assert(all:find('11|TInterface\\\\MoneyFrame\\\\UI-GoldIcon:0:0:2:0|t 26|TInterface\\\\MoneyFrame\\\\UI-SilverIcon:0:0:2:0|t 32|TInterface\\\\MoneyFrame\\\\UI-CopperIcon:0:0:2:0|t/h',1,true))
            local count=#messages
            frame.event(frame,'CHAT_MSG_LOOT','You receive loot: |Hitem:8170:0|h[Rugged Leather]|h.')
            SlashCmdList.NGCFARM('report')
            assert(messages[count+1]:find('1|TInterface\\\\MoneyFrame\\\\UI-GoldIcon:0:0:2:0|t 87|TInterface\\\\MoneyFrame\\\\UI-SilverIcon:0:0:2:0|t 72|TInterface\\\\MoneyFrame\\\\UI-CopperIcon:0:0:2:0|t',1,true))
        ''')

    def test_scan_fallback_and_staleness(self):
        self.lua.execute('''
            BlackthornesTSDB={prices={['CAMWOW EU5 Realm 6 PvP-Horde']={[99999]={min=321,seen=100}}}}
            local p,m=ns.Prices.Market(99999)
            assert(p==321 and m.field=='min' and m.stale)
            BlackthornesTSDB.prices['CAMWOW EU5 Realm 6 PvP-Horde'][99999].min=math.huge
            assert(ns.Prices.Market(99999)==nil)
        ''')

    def test_recommendation_requirements_and_rank(self):
        self.lua.execute('''
            local r=ns.Recommendations
            assert(r.RequiredSkill(10)==1 and r.RequiredSkill(11)==10)
            assert(r.RequiredSkill(20)==100 and r.RequiredSkill(21)==105)
            assert(r.RequiredSkill(60)==300)
            local rows=r.Rank({level=38,skill=185,faction='Horde'}, {})
            assert(#rows>0)
            local previous=math.huge
            for _,row in ipairs(rows) do
                assert(row.eligible and row.required<=185 and row.spot.max<=40)
                assert(row.score<=previous);previous=row.score
                assert(row.spot.side~='Alliance')
            end
            assert(#r.Rank({level=38,skill=0,faction='Horde'}, {})==0)
            assert(#r.Rank({level=38,skill=nil,faction='Horde'}, {})==0)
            local locked=r.Rank({level=38,skill=0,faction='Horde'}, {showLocked=true})
            assert(#locked>0, 'farms within reach (+75 Skinning, +10 levels)')
            for _,row in ipairs(locked) do assert(not row.eligible and row.required<=75 and row.reason) end
        ''')

    def test_expected_loot_separate_skin_and_vendor_only(self):
        self.lua.execute('''
            local spot={id=1,min=5,max=6,loot={{id=7072,quality=0,chance=.5,quantity=2}},
                skin={{id=8170,quality=1,chance=.5,quantity=1}}}
            local p={level=20,skill=100}
            local r=ns.Recommendations.Evaluate(spot,p,{killsPerHour=120})
            assert(r.loot==150)
            assert(r.skin==ns.Prices.Quote(8170,1,1).total*.5)
            assert(r.total==r.loot+r.skin and r.total==r.vendor+r.auction)
            assert(r.perHour==r.total*120)
            ns.Prices.Vendor=function() return nil end; ns.Prices.InvalidateQuotes()
            r=ns.Recommendations.Evaluate(spot,p,{vendorOnly=true})
            assert(r.total==0 and r.missing==2 and r.auction==0)
        ''')

    def test_forever_skill_line_detection(self):
        self.lua.execute('''
            function UnitLevel() return 38 end
            C_TradeSkillUI={GetProfessionInfoBySkillLineID=function(id)
                if id==2947 then return {skillLevel=185,maxSkillLevel=225} end
                return {skillLevel=0,maxSkillLevel=0}
            end}
            local p=ns.Recommendations.Profile()
            assert(p.level==38 and p.skill==185 and p.faction=='Horde')
            C_TradeSkillUI=nil
            assert(ns.Recommendations.Profile().skill==nil)
            function GetProfessions() return nil,2 end
            function GetProfessionInfo(i) return 'Localized',nil,190,300,nil,nil,393 end
            assert(ns.Recommendations.Profile().skill==190)
        ''')

    def test_spot_data_integrity(self):
        self.lua.execute('''
            local ids,hand={},0
            for _,s in ipairs(ns.Spots) do
                if ({[113]=1,[3099]=1,[547]=1,[3256]=1,[3824]=1,[2408]=1,[767]=1,[5425]=1,[2505]=1,[7458]=1})[s.id] then hand=hand+1 end
                assert(not ids[s.id]);ids[s.id]=true
                assert(s.min<=s.max and s.min>0 and s.max<=60)
                assert(#s.loot>0 and (#s.skin>0 or s.cloth), s.name)
                for _,group in ipairs({s.loot,s.skin}) do
                    for _,i in ipairs(group) do
                        assert(ns.Prices.ItemID(i.id) and i.chance>0 and i.chance<=1 and i.quantity>=1, s.name)
                    end
                end
            end
            assert(hand==10, 'the ten original farms are always generated: '..hand)
        ''')

    def test_spawn_weight_boundaries(self):
        self.lua.execute('''
            local r=ns.Recommendations
            assert(r.SpawnWeight(0)==0)
            assert(r.SpawnWeight(5)==.25)
            assert(r.SpawnWeight(15)==.5)
            assert(r.SpawnWeight(45)==.75)
            local prev=0
            for n=0,1000 do local w,k=r.SpawnWeight(n);assert(k and w>=prev and w<1);prev=w end
            for _,v in ipairs({-1,1.5,math.huge,'5',0/0}) do
                local w,k=r.SpawnWeight(v);assert(w==.5 and not k)
            end
            local w,k=r.SpawnWeight(nil);assert(w==.5 and not k)
        ''')

    def test_spawn_counts_come_from_questie_for_every_spot(self):
        self.lua.execute('''
            local r=ns.Recommendations
            assert(ns.SpawnCounts==nil, 'the old Wowhead snapshot is gone')
            local byId={}
            for _,s in ipairs(ns.Spots) do byId[s.id]=s end
            assert(r.SpawnAvailability(byId[3099])==116 and r.SpawnAvailability(byId[547])==30)
            local n,w,known=r.SpawnAvailability({id=547,zone='Unknown'})
            assert(n==nil and w==.5 and not known)
            for _,s in ipairs(ns.Spots) do local n,w,k=r.SpawnAvailability(s);assert(k and n>0) end
        ''')

    def test_fewer_spawns_lower_rank_without_changing_loot(self):
        self.lua.execute('''
            local r=ns.Recommendations
            local function s(id,quantity,spawns) return {id=id,min=5,max=6,zone='Test',spawnCount=spawns,
                loot={{id=7072,quality=0,chance=1,quantity=quantity}},skin={},cloth=true} end
            ns.Spots={s(1,2,5),s(2,1,45)}
            local p={level=20,skill=100}
            local rows=r.Rank(p,{killsPerHour=60,farmType='cloth'})
            assert(rows[1].spot.id==2) -- abundant mob beats the twice-valued rare one
            assert(rows[2].total==300 and rows[2].perHour==18000 and rows[2].score==75)
            ns.Spots[1].spawnCount=0
            rows=r.Rank(p,{farmType='cloth'})
            assert(rows[2].score==0 and rows[2].total==300)
            assert(#r.Rank(p,{farmType='skin'})==0, 'cloth-only mobs are not Skinning farms')
        ''')

    def test_ui_lifecycle_and_interaction(self):
        self.lua.execute('''
            local M={}; M.__index=M
            function M:SetScript(k,v) self.scripts[k]=v end
            function M:RegisterEvent(k) self.events[k]=true end
            function M:SetText(v) self.text=tostring(v) end
            function M:GetText() return self.text or '' end
            function M:SetSize(w,h) self.width=w;self.height=h end
            function M:SetWidth(w) self.width=w end
            function M:SetHeight(h) self.height=h end
            function M:GetWidth() return self.width or 1400 end
            function M:GetHeight() return self.height or 900 end
            function M:GetStringHeight() local _,n=(self.text or ''):gsub('\\n','');return (n+1)*15 end
            function M:IsShown() return self.shown end
            function M:Hide() self.shown=false end
            function M:Show() self.shown=true;if self.scripts.OnShow then self.scripts.OnShow(self) end end
            function M:GetChecked() return self.checked end
            function M:SetChecked(v) self.checked=v end
            function M:HasFocus() return false end
            function M:SetFocus() self.focused=true end
            function M:HighlightText(a,b) self.highlight={a,b} end
            function M:GetFrameLevel() return 1 end
            function M:GetEffectiveScale() return 1 end
            function M:GetCenter() return 0,0 end
            function M:GetPoint() return 'CENTER',nil,'CENTER',0,0 end
            function M:SetPoint(...) self.point={...} end
            function M:SetScrollChild(c) self.child=c end
            function M:SetVerticalScroll(v) self.scroll=v end
            function M:GetVerticalScroll() return self.scroll or 0 end
            function M:SetOwner() end
            function M:AddLine(line) self.lines=self.lines or {};self.lines[#self.lines+1]=line end
            local noop=function() end
            for _,k in ipairs({'SetJustifyH','SetJustifyV','SetFont','SetFontObject','SetTextColor',
                'SetAutoFocus','SetNumeric','SetMaxLetters','ClearFocus','SetAllPoints','SetColorTexture',
                'SetHighlightTexture','SetFrameStrata','SetFrameLevel','SetClampedToScreen','SetMovable',
                'EnableMouse','RegisterForDrag','RegisterForClicks','SetBackdrop','SetBackdropColor',
                'SetBackdropBorderColor','StartMoving','StopMovingOrSizing','ClearAllPoints','SetScale','SetTexture'}) do M[k]=noop end
            function CreateFrame(kind,name,parent,template)
                local f=setmetatable({scripts={},events={},shown=true},M)
                if name then _G[name]=f end
                return f
            end
            function M:CreateFontString() return CreateFrame() end
            function M:CreateTexture() return CreateFrame() end
            UIParent=CreateFrame();Minimap=CreateFrame();Minimap:SetSize(140,140);GameTooltip=CreateFrame()
            function UnitLevel() return 38 end
            C_TradeSkillUI={GetProfessionInfoBySkillLineID=function(id) if id==393 or id==2947 then return {skillLevel=185,maxSkillLevel=225} end return {skillLevel=0,maxSkillLevel=0} end}
        ''')
        self.lua.execute("assert(loadstring(...))('NgcFarm', ns)", source('UI.lua'))
        self.lua.execute('''
            ns.UI:CreateMinimap()
            assert(NgcFarmMinimapButton and NgcFarmMinimapButton.point)
            NgcFarmMinimapButton.scripts.OnClick()
            assert(ns.UI.panel:IsShown() and ns.UI.panel.cards[1].value:GetText()~='')
            local panel=ns.UI.panel
            assert(panel.groups.loot:IsShown() and panel.groups.skin:IsShown())
            assert(not panel.notes:IsShown())
            local closedHeight=panel.content:GetHeight()
            panel.notesButton.scripts.OnClick()
            assert(panel.notes:IsShown() and panel.content:GetHeight()>closedHeight)
            panel.scroll:SetVerticalScroll(120)
            ns.UI:Refresh()
            assert(panel.notes:IsShown() and panel.scroll:GetVerticalScroll()==120)
            panel.notesButton.scripts.OnClick()
            assert(not panel.notes:IsShown() and panel.content:GetHeight()==closedHeight)
            local cell=panel.groups.loot.rows[1]
            assert(cell.data and cell.name:GetText()==cell.data.item.name)
            assert(cell.vendor:GetText()~='' and cell.value:GetText()~='')
            cell.scripts.OnEnter(cell)
            assert(GameTooltip:IsShown() and GameTooltip:GetText()==cell.data.item.name)
            cell.scripts.OnLeave(cell)
            assert(not GameTooltip:IsShown())
            panel.mobLink.scripts.OnClick(panel.mobLink)
            local popup=ns.UI.linkPopup
            assert(popup:IsShown() and popup.box.focused)
            assert(popup.box:GetText()=='https://bindonforever.com/npc/'..panel.selected)
            assert(popup.box.highlight[1]==0 and popup.box.highlight[2]==-1)
            popup.box.scripts.OnEscapePressed()
            assert(not popup:IsShown())
            panel.manual=true;panel.skill:SetText('0');ns.UI:Refresh()
            assert(panel.detail:GetText():find('No available farming spots',1,true))
            assert(panel.scroll:GetVerticalScroll()==0)
            assert(not panel.stats:IsShown() and not panel.groups.loot:IsShown() and not panel.notesButton:IsShown())
            panel.locked:SetChecked(true);ns.UI:Refresh()
            assert(panel.warnings:IsShown() and panel.warnings:GetText():find('Unavailable',1,true))
            panel.rows[2].scripts.OnClick(panel.rows[2])
            assert(panel.selected==panel.rows[2].row.spot.id)
            panel.mobLink.scripts.OnClick(panel.mobLink)
            assert(popup.box:GetText()=='https://bindonforever.com/npc/'..panel.selected)
            local profile={level=60,skill=300,faction='Horde'}
            local function byID(id) for _,s in ipairs(ns.Spots) do if s.id==id then return s end end end
            local large=ns.Recommendations.Evaluate(byID(547),profile,{})   -- Great Goretusk: 7+ loot rows
            local small=ns.Recommendations.Evaluate(byID(113),profile,{})   -- Stonetusk Boar: 3
            ns.UI:Details(large)
            assert(panel.groups.loot.rows[7]:IsShown())
            ns.UI:Details(small)
            assert(not panel.groups.loot.rows[7]:IsShown() and panel.groups.loot.rows[7].data==nil)
            small.details[1].price=nil;small.details[1].expected=nil;small.missing=1
            ns.UI:Details(small)
            assert(panel.groups.loot.rows[1].value:GetText()=='—')
            assert(panel.groups.loot.rows[1].route:GetText():find('Missing price',1,true))
            assert(panel.warnings:IsShown())
            NgcFarmMinimapButton.scripts.OnClick()
            assert(not panel:IsShown())
            SlashCmdList.NGCFARM('show')
            assert(panel:IsShown())
            panel.manual=false;panel.locked:SetChecked(true);ns.UI:Refresh()
            panel.listScroll:SetVerticalScroll(999999)
            panel.locked:SetChecked(false);ns.UI:Refresh()
            local maxScroll=math.max(0,panel.listContent:GetHeight()-panel.listScroll:GetHeight())
            assert(panel.listContent:GetHeight()>=panel.listScroll:GetHeight() and panel.listScroll:GetVerticalScroll()<=maxScroll, 'scroll kept inside the list')
            panel.locked.scripts.OnClick()
            assert(panel.listScroll:GetVerticalScroll()==0)
            panel.manual=true;panel.skill:SetText('0');panel.kph:SetText('');ns.UI:Refresh()
            assert(not panel.stats:IsShown() and not panel.rows[1]:IsShown())
            assert(panel.rows[1].row==nil and panel.detail:GetText():find('Results paused',1,true))
            panel.skill:SetText('185');panel.kph:SetText('60');ns.UI:Refresh()
            assert(panel.stats:IsShown() and panel.rows[1]:IsShown())
        ''')

class ParserTest(unittest.TestCase):
    def test_data_and_escapes(self):
        db = parse_saved('BlackthornesTSDB = {["prices"] = {["A-Horde"] = {[2318] = {["market"] = 102}}}, ["name"]="a\\n\\065"}')
        self.assertEqual(db['name'], 'a\nA')
        self.assertEqual(extract(db)['prices']['A-Horde'][2318]['market'], 102)

    def test_reject_code_and_bad_price(self):
        for text in ('BlackthornesTSDB = os.execute("bad")', 'BlackthornesTSDB = {} evil = {}', 'BlackthornesTSDB = { [1] = function() end }'):
            with self.assertRaises(ValueError): parse_saved(text)
        db = {'prices': {'A-Horde': {1: {'market': -1}, 2: {'market': True}, 3: {'market': 999999999999}}}}
        self.assertEqual(extract(db)['prices'], {})

if __name__ == '__main__': unittest.main()
