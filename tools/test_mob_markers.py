"""Creature marker behavior with native and Ellesmere nameplate lifecycles."""
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools' / '.deps'))
from lupa.lua51 import LuaRuntime


class MobMarkersTest(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute('''
            ns={};frames={};plates={};guids={};pending={}
            local F={};F.__index=F
            function F:SetScript(k,v) self.scripts[k]=v end
            function F:HookScript(k,v) self.hooks[k]=v end
            function F:RegisterEvent(k) self.events[k]=true end
            function F:GetParent() return self.parent end
            function F:SetParent(p) self.parent=p end
            function F:SetSize(w,h) self.width=w;self.height=h end
            function F:SetWidth(w) self.width=w end
            function F:GetWidth() return self.width or 150 end
            function F:GetStringWidth() return #(self.text or '')*7 end
            function F:GetJustifyH() return self.justify or 'CENTER' end
            function F:GetFrameLevel() return self.level or 5 end
            function F:SetFrameLevel(v) self.level=v end
            function F:GetFont() return 'Fonts/Test.ttf',12,'OUTLINE' end
            function F:SetFont(...) self.font={...} end
            function F:SetText(v) self.text=v end
            function F:GetText() return self.text end
            function F:SetTextColor(...) self.color={...} end
            function F:SetPoint(...) self.point={...} end
            function F:ClearAllPoints() self.point=nil end
            function F:Show() self.shown=true end
            function F:Hide() self.shown=false end
            function F:SetShown(v) self.shown=v end
            function F:IsShown() return self.shown end
            function F:IsForbidden() return self.forbidden or false end
            function F:CreateFontString() return CreateFrame('FontString',nil,self) end
            function CreateFrame(kind,name,parent)
                local f=setmetatable({kind=kind,parent=parent,shown=true,scripts={},events={},hooks={}},F)
                frames[#frames+1]=f
                return f
            end
            function NewPlate(unit,id)
                local p=CreateFrame('Frame');p.namePlateUnitToken=unit
                p.UnitFrame=CreateFrame('Frame',nil,p)
                p.UnitFrame.name=p.UnitFrame:CreateFontString()
                p.UnitFrame.name:SetText('Farming Creature')
                plates[unit]=p
                guids[unit]='Creature-0-1-2-3-'..id..'-012345'
                return p
            end
            function UnitGUID(unit) return guids[unit] end
            function hooksecurefunc(object,key,callback)
                local original=object[key]
                object[key]=function(...) original(...);callback(...) end
            end
            function RunDeferred()
                local callbacks=pending;pending={}
                for _,callback in ipairs(callbacks) do callback() end
            end
            function FindMarker(host)
                for _,f in ipairs(frames) do
                    if f.kind=='Frame' and f.parent==host and f.text and type(f.text)=='table' and f.text:GetText()==ns.MobMarkers.MARK then return f end
                end
            end
            C_NamePlate={GetNamePlateForUnit=function(u) return plates[u] end,
                GetNamePlates=function() local t={};for _,p in pairs(plates) do t[#t+1]=p end;return t end}
            C_Timer={After=function(_,fn) pending[#pending+1]=fn end}
            GameTooltip=CreateFrame('GameTooltip')
            function GameTooltip:GetUnit() return 'Creature',self.unit end
            GameTooltipTextLeft1=GameTooltip:CreateFontString()
            GameTooltipTextLeft2=GameTooltip:CreateFontString();GameTooltipTextLeft2:SetText('Level 10 Beast')
            Enum={TooltipDataType={Unit=2}}
            sessionRunning=true
            -- 3.0: the active farm's mobs get the X (your own farm, by NPC id).
            activeFarm={key='c1',name='Test farm',npcs={113,767,7458}}
            ns.Session={IsRunning=function() return sessionRunning end,ActiveFarm=function() return activeFarm end}
            tooltipHooks=0
            TooltipDataProcessor={AddTooltipPostCall=function(kind,fn)
                assert(kind==2);tooltipHooks=tooltipHooks+1;tooltipCallback=fn
            end}
        ''')
        for folder, file in (('Data', 'NpcNames.lua'), ('UI', 'MobMarkers.lua')):
            self.lua.execute("assert(loadstring(...))('NgcFarm',ns)", (ROOT / folder / file).read_text(encoding='utf-8'))
        self.lua.execute("for _,f in ipairs(frames) do if f.events.PLAYER_LOGIN then markerEvents=f end end")

    def test_farm_creatures_match_by_id_not_name_or_selection(self):
        self.lua.execute('''
            ns.UI={panel={selected=113}}
            for _,id in ipairs(activeFarm.npcs) do
                guids.mouseover='Creature-0-1-2-3-'..id..'-0001'
                assert(ns.MobMarkers:MatchesUnit('mouseover'),id)
            end
            for _,guid in ipairs({'Creature-0-1-2-3-999999-0001','Creature-0-1-2-3-30-0001','Player-0-1-2-3-113-0001','invalid'}) do
                guids.mouseover=guid;assert(not ns.MobMarkers:MatchesUnit('mouseover'))
            end
            guids.mouseover=nil;assert(not ns.MobMarkers:MatchesUnit('mouseover'))
            -- No active farm and no chosen farm: nothing is marked (no database farms any more).
            activeFarm=nil
            guids.mouseover='Creature-0-1-2-3-113-0001';assert(not ns.MobMarkers:MatchesUnit('mouseover'))
            assert(ns.Spots==nil and ns.RouteData==nil)
        ''')


    def test_tooltip_adds_once_preserves_lines_and_cleans_reused_title(self):
        self.lua.execute('''
            markerEvents.scripts.OnEvent(nil,'PLAYER_LOGIN')
            markerEvents.scripts.OnEvent(nil,'PLAYER_ENTERING_WORLD')
            assert(tooltipHooks==1)
            GameTooltipTextLeft1:SetText('Swamp Jaguar')
            local data={guid='Creature-0-1-2-3-767-0001'}
            tooltipCallback(GameTooltip,data);tooltipCallback(GameTooltip,data)
            assert(GameTooltipTextLeft1:GetText()=='Swamp Jaguar '..ns.MobMarkers.MARK)
            assert(GameTooltipTextLeft2:GetText()=='Level 10 Beast')
            tooltipCallback(GameTooltip,{guid='Creature-0-1-2-3-999999-0001'})
            assert(GameTooltipTextLeft1:GetText()=='Swamp Jaguar')
            tooltipCallback(CreateFrame('GameTooltip'),data)
            assert(GameTooltipTextLeft1:GetText()=='Swamp Jaguar')
        ''')

    def test_legacy_tooltip_and_unavailable_optional_apis(self):
        self.lua.execute('''
            TooltipDataProcessor=nil;Enum=nil;C_NamePlate=nil
            markerEvents.scripts.OnEvent(nil,'PLAYER_LOGIN')
            GameTooltip.unit='mouseover';guids.mouseover='Creature-0-1-2-3-113-0001'
            GameTooltipTextLeft1:SetText('Stonetusk Boar')
            GameTooltip.hooks.OnTooltipSetUnit(GameTooltip)
            assert(GameTooltipTextLeft1:GetText():find(ns.MobMarkers.MARK,1,true))
            ns.MobMarkers:AddUnit('nameplate1')
        ''')

    def test_native_plate_removal_and_pool_reuse(self):
        self.lua.execute('''
            local p=NewPlate('nameplate1',767)
            ns.MobMarkers:AddUnit('nameplate1');RunDeferred()
            local marker=FindMarker(p.UnitFrame)
            assert(marker and marker:IsShown() and marker.point[2]==p.UnitFrame.name)
            assert(p.UnitFrame.name:GetText()=='Farming Creature')
            ns.MobMarkers:RemoveUnit('nameplate1');assert(not marker:IsShown())
            guids.nameplate1='Creature-0-1-2-3-999999-0001'
            ns.MobMarkers:AddUnit('nameplate1');RunDeferred();assert(not marker:IsShown())
            guids.nameplate1='Creature-0-1-2-3-7458-0001'
            ns.MobMarkers:AddUnit('nameplate1');RunDeferred()
            assert(FindMarker(p.UnitFrame)==marker and marker:IsShown())
        ''')

    def test_delayed_ellesmere_acquisition_and_cancelled_callback(self):
        self.lua.execute('''
            local p=NewPlate('nameplate1',767)
            ns.MobMarkers:AddUnit('nameplate1')
            local nativeMarker=FindMarker(p.UnitFrame)
            local custom=CreateFrame('Frame',nil,p);custom.unit='nameplate1'
            custom.name=custom:CreateFontString();custom.name:SetText('Jaguar')
            EllesmereNameplates_NS={plates={nameplate1=custom}}
            RunDeferred()
            local marker=FindMarker(custom)
            assert(marker==nativeMarker and marker:IsShown() and marker.point[2]==custom.name)
            assert(custom.name:GetText()=='Jaguar')
            ns.MobMarkers:AddUnit('nameplate1');ns.MobMarkers:RemoveUnit('nameplate1')
            RunDeferred();assert(not marker:IsShown())
        ''')

    def test_login_initializes_existing_plates_and_hidden_names_stay_unmarked(self):
        self.lua.execute('''
            local p=NewPlate('nameplate1',113)
            markerEvents.scripts.OnEvent(nil,'PLAYER_LOGIN');RunDeferred()
            local marker=FindMarker(p.UnitFrame);assert(marker and marker:IsShown())
            p.UnitFrame.name:Hide();markerEvents.scripts.OnEvent(nil,'UNIT_NAME_UPDATE','nameplate1')
            assert(not marker:IsShown())
            p.UnitFrame.name:Show()
            assert(marker:IsShown())
            assert(not markerEvents.scripts.OnUpdate)
        ''')

    def test_ellesmere_name_visibility_and_deferred_text_changes(self):
        self.lua.execute('''
            local p=NewPlate('nameplate1',113)
            local custom=CreateFrame('Frame',nil,p);custom.unit='nameplate1'
            custom.name=custom:CreateFontString();custom.name:SetText('Old');custom.name:Hide()
            EllesmereNameplates_NS={plates={nameplate1=custom}}
            ns.MobMarkers:AddUnit('nameplate1');RunDeferred()
            assert(not FindMarker(custom))
            custom.name:Show()
            local marker=FindMarker(custom);assert(marker and marker:IsShown())
            custom.name:SetShown(false);assert(not marker:IsShown())
            custom.name:SetShown(true);assert(marker:IsShown())
            local oldOffset=marker.point[4]
            custom.name:SetText('Stonetusk Boar')
            assert(marker.point[4]>oldOffset)
            ns.MobMarkers:RemoveUnit('nameplate1')
            custom.name:SetText('Another NPC');custom.name:Show()
            assert(not marker:IsShown())
        ''')


    def test_markers_and_tags_disappear_when_the_farm_is_inactive(self):
        self.lua.execute('''
            markerEvents.scripts.OnEvent(nil,'PLAYER_LOGIN')
            NewPlate('nameplate1',113)
            markerEvents.scripts.OnEvent(markerEvents,'NAME_PLATE_UNIT_ADDED','nameplate1')
            local host=plates.nameplate1.UnitFrame
            assert(FindMarker(host):IsShown())
            sessionRunning=false;ns.MobMarkers:RefreshPlates()
            assert(not FindMarker(host):IsShown())
            GameTooltip.unit='nameplate1';GameTooltipTextLeft1:SetText('Stonetusk Boar '..ns.MobMarkers.MARK)
            tooltipCallback(GameTooltip,{guid=guids.nameplate1})
            assert(GameTooltipTextLeft1:GetText()=='Stonetusk Boar','stale tag must be removed')
            sessionRunning=true;ns.MobMarkers:RefreshPlates()
            assert(FindMarker(host):IsShown())
            tooltipCallback(GameTooltip,{guid=guids.nameplate1})
            assert(GameTooltipTextLeft1:GetText()=='Stonetusk Boar '..ns.MobMarkers.MARK)
        ''')


if __name__ == '__main__':
    unittest.main()
