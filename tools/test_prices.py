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
        for name in ('ImportedPrices.lua', 'Prices.lua', 'Migrate.lua', 'Core.lua'):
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

    def test_ui_lifecycle_and_interaction(self):
        """3.0 main window: Farms / History / Settings, your farms, one Loot, missing prices, mobs and archive."""
        self.lua.execute('''
            local M={}; M.__index=M
            function M:SetScript(k,v) self.scripts[k]=v end
            function M:GetScript(k) return self.scripts[k] end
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
            function M:SetEnabled(v) self.enabledState=v end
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
            local info=GetItemInfo
            function GetItemInfo(id) if id==999999 then return 'Odd Thing', nil, 1 end return info(id) end
        ''')
        for name in ('NpcNames.lua', 'History.lua', 'Recorder.lua', 'Media.lua'):
            self.lua.execute("assert(loadstring(...))('NgcFarm', ns)", source(name))
        self.lua.execute('''
            NgcFarmDB.customFarms={{id=1,name='Boars',zone='Elwynn Forest',started=1795280000,seconds=1800,killCount=24,coins=500,xp=0,map=0,
                kills={{id=113,name='Stonetusk Boar',x=1,y=2},{id=525,name='Mangy Wolf',x=40,y=2}},
                npcs={{id=113,name='Stonetusk Boar',count=20},{id=525,name='Mangy Wolf',count=4}},
                items={[8170]=10,[2318]=4,[999999]=1},spawns={{id=113,name='Stonetusk Boar',x=1,y=2,kills=20},{id=525,name='Mangy Wolf',x=40,y=2,kills=4}},
                mobLoot={[525]={items={[2318]=4},coins=100}},seen={},sightingCount=0,walked=0}}
            NgcFarmDB.customNextID=2
        ''')
        self.lua.execute("assert(loadstring(...))('NgcFarm', ns)", source('UI.lua'))
        self.lua.execute('''
            ns.UI:CreateMinimap()
            assert(NgcFarmMinimapButton and NgcFarmMinimapButton.point)
            NgcFarmMinimapButton.scripts.OnClick()
            local panel=ns.UI.panel
            assert(panel:IsShown() and panel.header:GetText()=='Farms', panel.header:GetText())
            -- Navigation: Farms, History, Settings; no modes, no generator inputs, no Skinning / Tailoring switches.
            assert(panel.tabs.farming:GetText():find('Farms',1,true) and panel.tabs.history:GetText():find('History',1,true)
                and panel.tabs.options:GetText():find('Settings',1,true))
            assert(panel.modeButtons==nil and panel.matButtons==nil and panel.listTabs==nil and panel.level==nil and panel.kph==nil)
            -- 3.0.2: Farms is one button; the farms are a list on its page, never in the sidebar.
            assert(panel.moduleTitle:GetText()=='Modules' and panel.sideFarms==nil and panel.tabs.farming.bar.shown)
            assert(panel.mode=='list' and not panel.scroll:IsShown() and not panel.backButton:IsShown() and panel.search:IsShown())
            local row=panel.rows[1].row
            assert(row.custom.id==1 and panel.rows[1].title:GetText():find('Boars',1,true) and panel.rows[1].subtitle:GetText()=='Elwynn Forest')
            assert(panel.rows[1].value:GetText():find('Bronze sample',1,true) and panel.rows[1].avg:GetText():find('/h',1,true) and panel.rows[1].kph:GetText():find('kills/h',1,true))
            -- A click opens its details in the same area (nothing is activated or started).
            panel.rows[1].scripts.OnClick(panel.rows[1],'LeftButton')
            assert(panel.mode=='detail' and panel.selected=='c1' and panel.scroll:IsShown() and panel.backButton:IsShown() and not panel.search:IsShown())
            assert(panel.tabs.farming.bar.shown and ns.Session.ActiveFarm()==nil, 'Farms stays marked; the farm is not activated')
            -- The farm: one Loot (every item received), coins apart, gold/h from the recorded time.
            local a, b = ns.Prices.Quote(8170,1,nil,.05).total*10, ns.Prices.Quote(2318,1,nil,.05).total*4
            assert(row.lootValue==a+b and row.total==500+a+b and math.abs(row.perHour-row.total*2)<1e-6, 'gold/h = (coins + loot) / 0.5 h')
            assert(row.missing==1 and row.itemCount==15, 'an item without a price is never valued as 0')
            assert(panel.cards[1].title:GetText()=='GOLD / HOUR' and panel.cards[1].value:GetText():find('*',1,true))
            assert(panel.cards[3].title:GetText()=='SAMPLE' and panel.cards[3].value:GetText():find('Bronze',1,true), panel.cards[3].value:GetText())
            assert(panel.split:GetText():find('Coins',1,true) and panel.split:GetText():find('Loot',1,true) and panel.split:GetText():find('Total',1,true))
            assert(panel.warnings:IsShown() and panel.warnings:GetText():find('No price for 1 item',1,true))
            assert(panel.farmThis:IsShown() and panel.farmThis:GetText()=='Activate')
            local group=panel.groups.loot
            assert(group:IsShown() and group.rows[3]:IsShown() and not (group.rows[4] and group.rows[4]:IsShown()))
            local odd
            for _,cell in ipairs(group.rows) do if cell.data and cell.data.item.id==999999 then odd=cell end end
            assert(odd and odd.value:GetText()=='—' and odd.route:GetText():find('No price',1,true) and odd.rate:GetText()=='1')
            local cell=group.rows[1]
            assert(cell.data and cell.name:GetText()==cell.data.item.name and cell.vendor:GetText()~='' and cell.value:GetText()~='')
            -- 3.1 short tooltips: the name is the game's item tooltip; the AH price says where it comes from.
            cell.nameHover.scripts.OnEnter(cell.nameHover)
            assert(GameTooltip:IsShown() and GameTooltip:GetText()==cell.data.item.name)
            cell.nameHover.scripts.OnLeave(cell.nameHover)
            assert(not GameTooltip:IsShown())
            local priced
            for _,c in ipairs(group.rows) do if c.data and c.data.quote and c.data.quote.auctionNet then priced=c end end
            GameTooltip.lines=nil;priced.ahHover.scripts.OnEnter(priced.ahHover)
            assert(GameTooltip:GetText()=='AH price' and GameTooltip.lines[#GameTooltip.lines]=='Estimated value.' and #GameTooltip.lines<=3, table.concat(GameTooltip.lines,' | '))
            -- No row has an old "copy link" text; My drop has the same place in every row.
            for _,c in ipairs(group.rows) do if c:IsShown() then assert(c.drop:IsShown() and c.drop:GetText():find('My drop: ',1,true)) end end
            -- Mobs: X (confirmed) deletes one with its loot. 3.2: the boars have no loot per corpse, so
            -- what has no source may be the wolf's: set aside, not left to the boars; no Restore.
            local wolf
            for _,b in ipairs(panel.members.rows) do if b:IsShown() and b.remove.key==525 then wolf=b end end
            assert(wolf and wolf.title:GetText():find('Mangy Wolf',1,true))
            local asked
            StaticPopupDialogs={}
            function StaticPopup_Show(which,text,_,data) asked={which=which,data=data};return {} end
            wolf.remove.scripts.OnClick(wolf.remove)
            assert(asked and asked.which=='NGCFARM_REMOVE_MOB')
            StaticPopupDialogs.NGCFARM_REMOVE_MOB.OnAccept({},asked.data)
            StaticPopup_Show,StaticPopupDialogs=nil,nil
            local farm=ns.Recorder.Get(1)
            assert(farm.killCount==20 and farm.items[2318]==nil and farm.items[8170]==nil and farm.coins==0 and #farm.npcs==1)
            assert(farm.uncertain.items[8170]==10 and farm.uncertain.coins==400 and farm.removedMobs==nil)
            for _,b in ipairs(panel.members.rows) do if b:IsShown() then assert(b.restore==nil and not b.title:GetText():find('removed',1,true)) end end
            assert(panel.detail:GetText():find('Not counted:',1,true),panel.detail:GetText())
            -- 3.1: the portrait opens the mob's Wowhead Forever link (no "[copy link]" in the names).
            local first
            for _,b in ipairs(panel.members.rows) do
                if b:IsShown() then assert(not b.title:GetText():find('copy link',1,true)) end
                if b:IsShown() and b.spot and not first then first=b end
            end
            first.portrait.scripts.OnClick(first.portrait,'LeftButton')
            assert(ns.Media.popup:IsShown() and ns.Media.popup.box:GetText()=='https://www.wowhead.com/forever/npc='..first.spot.id)
            ns.Media.popup.box.scripts.OnEscapePressed()
            assert(not ns.Media.popup:IsShown())
            -- Delete asks with a second click.
            panel.customDelete.scripts.OnClick(panel.customDelete)
            assert(ns.Recorder.Get(1) and panel.customDelete:GetText():find('Click again',1,true))
            -- The archive (generator farms of 2.x): its own section, preview, Convert to farm.
            NgcFarmDB.archivedFarms={{id=1,key=113,kind='single',name='Stonetusk Boar',zone='Elwynn Forest',archivedAt=1795280000,
                npcs={{id=113,name='Stonetusk Boar'}},source='generator',migrated=true}}
            panel.backButton.scripts.OnClick(panel.backButton)
            assert(panel.mode=='list' and panel.archiveButton:IsShown() and panel.archiveButton:GetText():find('(1)',1,true), 'the archive is reached from the Farms page')
            assert(#ns.Recorder.List()==1 and not panel.rows[2]:IsShown(), 'archived farms are not mixed with your farms')
            panel.archiveButton.scripts.OnClick(panel.archiveButton)
            assert(panel.view=='archive' and panel.listTitle:GetText()=='ARCHIVED FARMS' and panel.rows[1].row.archived)
            panel.rows[1].scripts.OnClick(panel.rows[1],'LeftButton')
            assert(panel.routeTitle:GetText():find('archived farm',1,true) and panel.archiveConvert:IsShown() and panel.archiveDelete:IsShown())
            assert(not panel.stats:IsShown() and not panel.groups.loot:IsShown(), 'nothing forecast for an archived farm')
            panel.archiveConvert.scripts.OnClick(panel.archiveConvert)
            local converted=ns.Recorder.List()[1]
            assert(#ns.Recorder.List()==2 and converted.name=='Stonetusk Boar', converted.name)
            assert(converted.killCount==0 and converted.seconds==0 and converted.npcs[1].id==113 and converted.converted.key==113)
            assert(#ns.Recorder.Archived()==0 and panel.view=='farms' and panel.mode=='detail' and panel.selected=='c'..converted.id)

            NgcFarmMinimapButton.scripts.OnClick()
            assert(not panel:IsShown())
            SlashCmdList.NGCFARM('show')
            assert(panel:IsShown())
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
