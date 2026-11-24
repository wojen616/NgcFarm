import unittest

import test_prices


class SpotIdentityTest(unittest.TestCase):
    def setUp(self):
        self.addon = test_prices.PricesTest()
        self.addon.setUp()
        self.lua = self.addon.lua

    def test_raw_hide_item_ids(self):
        self.lua.execute('''
            local expected = {
                ['Light Hide']=783, ['Medium Hide']=4232, ['Heavy Hide']=4235,
                ['Thick Hide']=8169, ['Rugged Hide']=8171,
            }
            local seen = {}
            for _,spot in ipairs(ns.Spots) do
                for _,item in ipairs(spot.skin) do
                    local id = expected[item.name]
                    if id then
                        assert(item.id == id, spot.name .. ': incorrect ID for ' .. item.name)
                        seen[item.name] = true
                    end
                end
            end
            for name in pairs(expected) do assert(seen[name], 'Missing raw hide: ' .. name) end
            for _,spot in ipairs(ns.Spots) do
                if spot.id == 547 or spot.id == 3256 or spot.id == 3824 then
                    local hasLightHide = false
                    for _,item in ipairs(spot.skin) do
                        if item.id == 783 then hasLightHide = true end
                    end
                    assert(hasLightHide, spot.name .. ': missing Light Hide skinning drop')
                end
            end
        ''')

    def test_skinning_excludes_cured_hides(self):
        self.lua.execute('''
            local cured = {[4231]=true, [4233]=true, [4236]=true, [8172]=true, [15407]=true}
            for _,spot in ipairs(ns.Spots) do
                for _,item in ipairs(spot.skin) do
                    assert(not cured[item.id], spot.name .. ': skinning cannot yield a cured hide')
                end
            end
        ''')


if __name__ == '__main__':
    unittest.main()
