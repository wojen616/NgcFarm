"""Session/HUD behavior with mocked WoW APIs; actual client layout needs visual QA."""
import sys
import unittest

sys.dont_write_bytecode = True
import test_prices


class SessionHUDTest(unittest.TestCase):
    def setUp(self):
        fixture = test_prices.PricesTest()
        fixture.setUp()
        self.lua = fixture.lua
        self.lua.execute('coreFrame = frame')

    def load_hud(self):
        self.lua.execute('''
            local M = {}; M.__index = M
            frames = {}
            function M:SetScript(k, v) self.scripts[k] = v end
            function M:RegisterEvent(k) self.events[k] = true end
            function M:SetText(v) self.text = tostring(v) end
            function M:GetText() return self.text or '' end
            function M:SetSize(w, h) self.width, self.height = w, h end
            function M:IsShown() return self.shown end
            function M:Hide()
                local was = self.shown; self.shown = false
                if was and self.scripts.OnHide then self.scripts.OnHide(self) end
            end
            function M:Show()
                local was = self.shown; self.shown = true
                if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
            end
            function M:SetPoint(...) self.point = {...} end
            function M:GetPoint() return unpack(self.point) end
            function M:StartMoving() self.moving = true end
            function M:StopMovingOrSizing() self.moving = false end
            function M:AddLine(text) self.lines = self.lines or {}; self.lines[#self.lines+1] = text end
            for _, k in ipairs({'SetWidth', 'SetJustifyH', 'SetFont', 'SetTextColor',
                'SetFrameStrata', 'SetClampedToScreen', 'SetMovable', 'EnableMouse',
                'RegisterForDrag', 'SetBackdrop', 'SetBackdropColor', 'SetBackdropBorderColor', 'SetOwner', 'SetEnabled', 'SetNormalTexture', 'SetPushedTexture', 'SetHighlightTexture', 'RegisterForClicks', 'SetFrameLevel'}) do
                M[k] = function() end
            end
            function CreateFrame(kind, name)
                local f = setmetatable({scripts={}, events={}, shown=true}, M)
                frames[#frames+1] = f
                if name then _G[name] = f end
                return f
            end
            function M:CreateFontString() return CreateFrame() end
            function M:GetFrameLevel() return 1 end
            function M:SetScale(v) self.scale = v end
            function M:GetScale() return self.scale or 1 end
            function M:GetWidth() return self.width or 0 end
            function M:GetHeight() return self.height or 0 end
            function M:GetLeft() return self.left end
            function M:GetTop() return self.top end
            function M:ClearAllPoints() self.point = nil end
            UIParent = CreateFrame(); GameTooltip = CreateFrame()
        ''')
        self.lua.execute("assert(loadstring(...))('NgcFarm', ns)", test_prices.source('SessionHUD.lua'))
        self.lua.execute('hudEvents = frames[#frames]')

    def test_session_start_stop_resume_and_reset(self):
        self.lua.execute('''
            local S = ns.Session
            assert(not S.GetReport().active)
            S.Start()
            coreFrame.event(coreFrame, 'CHAT_MSG_LOOT', 'Other receives loot: |Hitem:8170:0|h[Rugged Leather]|hx10.')
            coreFrame.event(coreFrame, 'CHAT_MSG_LOOT', 'You receive loot: |Hitem:8170:0|h[Rugged Leather]|hx10.')
            clock = 1600
            local r = S.GetReport()
            assert(r.running and r.active and r.elapsed == 600 and r.total == 18772 and r.perHour == 112632)
            S.Stop(); clock = 2000
            coreFrame.event(coreFrame, 'CHAT_MSG_LOOT', 'You receive loot: |Hitem:8170:0|h[Rugged Leather]|hx10.')
            r = S.GetReport()
            assert(not r.running and r.elapsed == 600 and r.total == 18772)
            S.Start(false); clock = 2100
            r = S.GetReport()
            assert(r.running and r.elapsed == 700 and r.total == 18772)
            S.Reset(); r = S.GetReport()
            assert(r.running and r.active and r.elapsed == 0 and r.total == 0 and r.perHour == 0)
        ''')

    def test_slash_manual_duration_and_start_still_clears_sample(self):
        self.lua.execute('''
            SlashCmdList.NGCFARM('add 7072 10')
            SlashCmdList.NGCFARM('minutes 15')
            local r = ns.Session.GetReport()
            assert(r.active and not r.running and r.elapsed == 900 and r.total == 1500 and r.perHour == 6000)
            SlashCmdList.NGCFARM('add 7072 2')
            r = ns.Session.GetReport()
            assert(not r.running and r.total == 1800 and r.elapsed == 900)
            SlashCmdList.NGCFARM('start')
            r = ns.Session.GetReport()
            assert(r.running and r.total == 0)
        ''')

    def test_cache_updates_for_loot_fee_item_data_and_live_prices(self):
        self.lua.execute('''
            local original = ns.Prices.Basket
            local calls = 0
            ns.Prices.Basket = function(...) calls = calls + 1; return original(...) end
            SlashCmdList.NGCFARM('add 8170 10')
            clock = 1100
            local r = ns.Session.GetReport(); assert(calls == 1)
            r.total = -1
            clock = 1101
            assert(ns.Session.GetReport().total == 18772 and calls == 1)
            assert(ns.Session.GetReport().elapsed == 101)
            SlashCmdList.NGCFARM('add 8170 1')
            assert(ns.Session.GetReport().total > 18772 and calls == 2)
            NgcFarmDB.fee = .10
            ns.Session.GetReport(); assert(calls == 3)
            coreFrame.event(coreFrame, 'GET_ITEM_INFO_RECEIVED', 8170)
            ns.Session.GetReport(); assert(calls == 4)
            -- Item data for an item that is not in the session and was never waited for: nothing to redo.
            coreFrame.event(coreFrame, 'GET_ITEM_INFO_RECEIVED', 2589)
            ns.Session.GetReport(); assert(calls == 4)
            BlackthornesTSDB = {prices={['CAMWOW EU5 Realm 6 PvP-Horde']={[8170]={market=3000,seen=time()+1}}}}
            clock = 1106
            assert(ns.Session.GetReport().total == 29700 and calls == 5)
        ''')

    def test_uncached_quality_is_counted_until_item_data_arrives(self):
        self.lua.execute('''
            local original = GetItemInfo
            GetItemInfo = function() return nil end
            SlashCmdList.NGCFARM('add 7072 2')
            local r = ns.Session.GetReport()
            assert(r.unknown == 2 and r.total == 0)
            GetItemInfo = original
            coreFrame.event(coreFrame, 'GET_ITEM_INFO_RECEIVED', 7072)
            r = ns.Session.GetReport()
            assert(r.unknown == 0 and r.total == 300)
        ''')

    def test_hud_controls_visibility_timing_and_position(self):
        self.load_hud()
        self.lua.execute('''
            -- First ever start: the session window opens once by default.
            hudEvents.scripts.OnEvent(hudEvents, 'PLAYER_LOGIN')
            local f = ns.SessionHUD.frame
            assert(f and f:IsShown() and NgcFarmDB.hud.visible == true)
            SlashCmdList.NGCFARM('hud')
            assert(not f:IsShown() and NgcFarmDB.hud.visible == false)
            hudEvents.scripts.OnEvent(hudEvents, 'PLAYER_LOGIN')
            assert(not f:IsShown(), 'closed by the player: stays closed')
            SlashCmdList.NGCFARM('hud')
            assert(f:IsShown() and NgcFarmDB.hud.visible)
            assert(not ns.Session.GetReport().active and f.startStop:GetText() == 'Start')
            assert(f.statRows.total.name:GetText() == 'Total' and f.statRows.perHour.name:GetText() == 'Gold / h')
            f.startStop.scripts.OnClick()
            assert(ns.Session.GetReport().running and f.startStop:GetText() == 'Pause')
            coreFrame.event(coreFrame, 'CHAT_MSG_LOOT', 'You receive loot: |Hitem:8170:0|h[Rugged Leather]|hx10.')
            clock = 1600
            f.scripts.OnUpdate(f, .5)
            assert(f.statRows.perHour.value:GetText() == '0|TInterface\\\\MoneyFrame\\\\UI-CopperIcon:0:0:2:0|t')
            f.scripts.OnUpdate(f, .5)
            assert(f.statRows.perHour.value:GetText() == '11|TInterface\\\\MoneyFrame\\\\UI-GoldIcon:0:0:2:0|t 26|TInterface\\\\MoneyFrame\\\\UI-SilverIcon:0:0:2:0|t 32|TInterface\\\\MoneyFrame\\\\UI-CopperIcon:0:0:2:0|t' and f.state:GetText():find('10:00', 1, true))
            f.scripts.OnDragStart(f); assert(f.moving)
            f:SetPoint('TOPLEFT', UIParent, 'TOPLEFT', 40, -50)
            f.scripts.OnDragStop(f)
            assert(not f.moving and NgcFarmDB.hud.x == 40 and NgcFarmDB.hud.y == -50)
            f.close.scripts.OnClick()
            assert(not f:IsShown() and not NgcFarmDB.hud.visible and f.scripts.OnUpdate == nil)
            assert(ns.Session.GetReport().running)
            ns.SessionHUD:Toggle()
            f.startStop.scripts.OnClick()
            assert(not ns.Session.GetReport().running and ns.Session.GetReport().paused and f.startStop:GetText() == 'Resume')
            f.reset.scripts.OnClick()
            assert(ns.Session.GetReport().running and f.statRows.perHour.value:GetText() == '0|TInterface\\\\MoneyFrame\\\\UI-CopperIcon:0:0:2:0|t')
        ''')

    def test_persisted_visible_hud_restores_without_starting_session(self):
        self.load_hud()
        self.lua.execute('''
            NgcFarmDB.hud = {visible=true, point='TOPRIGHT', relativePoint='TOPRIGHT', x=-40, y=-50}
            hudEvents.scripts.OnEvent(hudEvents, 'PLAYER_LOGIN')
            local f = ns.SessionHUD.frame
            assert(f:IsShown() and f.point[1] == 'TOPRIGHT' and f.point[4] == -40)
            assert(not ns.Session.GetReport().active)
            -- No tooltip over the whole panel: the header explains moving / hiding.
            assert(f.scripts.OnEnter == nil, 'no panel-wide tooltip')
            GameTooltip.lines = nil
            f.head.scripts.OnEnter(f.head)
            assert(GameTooltip:IsShown() and GameTooltip.text == 'Session' and #GameTooltip.lines == 1
                and GameTooltip.lines[1] == 'Drag to move. Hiding this window does not stop tracking.')
            assert(f.head.scripts.OnDragStart, 'the header moves the window')
            -- Each statistic and button has its own short tooltip (title + one or two lines).
            local seen = {}
            for _, h in ipairs(f.hovers) do
                GameTooltip.lines, GameTooltip.text = nil, nil
                h.scripts.OnEnter(h)
                if GameTooltip.text then
                    seen[h.key] = GameTooltip.text
                    assert(#GameTooltip.lines <= 2, h.key .. ': ' .. #GameTooltip.lines .. ' lines')
                    assert(h.scripts.OnDragStart, h.key .. ' hover area moves the window too')
                end
            end
            assert(seen.stat_perHour == 'Gold / hour' and seen.stat_total == 'Total' and seen.stat_items == 'Items' and seen.xp == 'XP / hour', tostring(seen.stat_perHour))
            for key, title in pairs({startStop = 'Start', stop = 'Stop', reset = 'Reset'}) do
                GameTooltip.lines, GameTooltip.text = nil, nil
                f[key].scripts.OnEnter(f[key])
                assert(GameTooltip.text == title and #GameTooltip.lines == 1, key .. ': ' .. tostring(GameTooltip.text))
            end
            GameTooltip.lines = nil; f.startStop.scripts.OnEnter(f.startStop)
            assert(GameTooltip.lines[1] == 'Start a new session.')
            f.startStop.scripts.OnClick()
            GameTooltip.lines = nil; f.startStop.scripts.OnEnter(f.startStop)
            assert(GameTooltip.text == 'Pause' and GameTooltip.lines[1] == 'Pause this session.')
            f.startStop.scripts.OnClick()
            GameTooltip.lines = nil; f.startStop.scripts.OnEnter(f.startStop)
            assert(GameTooltip.text == 'Resume' and GameTooltip.lines[1] == 'Resume this session.')
            GameTooltip.lines = nil; f.stop.scripts.OnEnter(f.stop)
            assert(GameTooltip.lines[1] == 'End the session and print its summary in chat.')
        ''')


if __name__ == '__main__':
    unittest.main()
