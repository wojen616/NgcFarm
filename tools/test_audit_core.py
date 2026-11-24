"""Regression checks for vendor fallback and /sg price argument parsing."""
import sys
import unittest

sys.dont_write_bytecode = True
import test_prices


class AuditCoreTest(unittest.TestCase):
    def setUp(self):
        fixture = test_prices.PricesTest()
        fixture.setUp()
        self.lua = fixture.lua

    def test_forever_tooltip_overrides_classic_item_info(self):
        self.lua.execute('''
            C_Item = {GetItemInfo = function()
                return 'Greater Magic Wand', nil, 2, nil, nil, nil, nil, nil, nil, nil, 1535
            end}
            C_TooltipInfo = {GetItemByID = function(id)
                assert(id == 11288)
                return {lines = {{type = 11, price = 1}}}
            end}
            local value, meta = ns.Prices.Vendor(11288)
            assert(value == 1 and meta.source == 'WoW item tooltip')
            assert(meta.field == 'tooltipSellPrice')
            assert(ns.Prices.Quote(11288, 20, 0).total == 20)
        ''')

    def test_observed_vendor_price_still_has_priority(self):
        self.lua.execute('''
            local tooltipCalls = 0
            C_TooltipInfo = {GetItemByID = function()
                tooltipCalls = tooltipCalls + 1
                return {lines = {{type = 11, price = 999}}}
            end}
            local value, meta = ns.Prices.Vendor(7072)
            assert(value == 150 and meta.field == 'vendorPaid.pay')
            BlackthornesTSDB = {vendorPaid = {[7072] = {pay = 0, at = time() + 1}}}
            value, meta = ns.Prices.Vendor(7072)
            assert(value == 0 and meta.source == 'Blackthornes: live DB')
            assert(tooltipCalls == 0)
        ''')

    def test_tooltip_enum_legacy_args_and_zero_price(self):
        self.lua.execute('''
            Enum = {TooltipDataLineType = {SellPrice = 77}}
            C_TooltipInfo = {GetItemByID = function()
                return {lines = {
                    {type = 11, price = 999},
                    {args = {{field = 'type', intVal = 77}, {field = 'price', intVal = 0}}}
                }}
            end}
            local value, meta = ns.Prices.Vendor(11288)
            assert(value == 0 and meta.source == 'WoW item tooltip')
        ''')

    def test_unavailable_or_invalid_tooltip_uses_labelled_fallback(self):
        self.lua.execute('''
            local function check()
                local value, meta = ns.Prices.Vendor(11288)
                assert(value == 50 and meta.source == 'WoW item info (fallback)')
                assert(meta.field == 'sellPrice')
            end
            check()
            C_TooltipInfo = {GetItemByID = function() error('Not ready') end}
            check()
            C_TooltipInfo.GetItemByID = function() return {lines = {}} end
            check()
            C_TooltipInfo.GetItemByID = function()
                return {lines = {{type = 11, price = -1}, {type = 11, price = math.huge}}}
            end
            check()
            local requests = 0
            C_Item = {
                GetItemInfo = function() return nil end,
                RequestLoadItemDataByID = function(id) assert(id == 11288); requests = requests + 1 end
            }
            assert(ns.Prices.Vendor(11288) == nil and requests == 1)
        ''')

    def test_price_command_preserves_ids_and_pasted_links(self):
        cases = [
            ('price 8170', 1),
            ('price 8170 20', 20),
            ('price item:8170:0 20', 20),
            ('price |Hitem:8170:0|h[Rugged Leather]|h', 1),
            ('price |Hitem:8170:0|h[Rugged Leather]|h 20', 20),
            ('price |cffffffff|Hitem:8170:0|h[Rugged Leather]|h|r 20', 20),
            ('price |cnIQ1:|Hitem:8170:0|h[Rugged Leather]|h|r 20', 20),
        ]
        for command, count in cases:
            with self.subTest(command=command):
                self.lua.execute('messages = {}')
                self.lua.globals().SlashCmdList.NGCFARM(command)
                self.assertIn(f'Item 8170 x{count} |', self.lua.eval('messages[1]'))

    def test_price_command_rejects_invalid_explicit_quantities(self):
        items = ['8170', '|cffffffff|Hitem:8170:0|h[Rugged Leather]|h|r']
        for item in items:
            for quantity in ('-20', '1.5', 'nonsense', '20 extra', '0', '2147483648', '1e3'):
                command = f'price {item} {quantity}'
                with self.subTest(command=command):
                    self.lua.execute('messages = {}')
                    self.lua.globals().SlashCmdList.NGCFARM(command)
                    self.assertIn('COUNT must be a positive whole number', self.lua.eval('messages[1]'))
                    self.assertEqual(self.lua.eval('#messages'), 1)


if __name__ == '__main__':
    unittest.main()
